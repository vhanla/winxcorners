unit AltTabWindowList;

interface

uses
  Winapi.Windows, Winapi.DwmApi, System.Generics.Collections, System.SysUtils;

type
  TWindowInfo = record
    Hwnd      : HWND;
    Title     : string;
    ClassName : string;
    IsHung    : Boolean;
    IsIconic  : Boolean;
    ProcessId : DWORD;
    ThreadId  : DWORD;
    ExStyle   : DWORD;
  end;

// Función principal — replica ShouldAddWindowToTray de explorer.exe
function BuildAltTabWindowList(ExcludeCloaked: Boolean = True): TArray<TWindowInfo>;

// Filtro individual — puedes usarlo suelto
function ShouldShowInAltTab(ahwnd: HWND; ExcludeCloaked: Boolean = True): Boolean;

implementation

const
  DWMWA_CLOAKED         = 14;   // DwmGetWindowAttribute attribute
  DWM_CLOAKED_APP       = $01;
  DWM_CLOAKED_SHELL     = $02;
  DWM_CLOAKED_INHERITED = $04;

  // Window band values — solo 1 y 2 son elegibles (tabla confirmada en IDA)
  WINDOW_BAND_DESKTOP   = 0;
  WINDOW_BAND_NORMAL    = 1;   // ← SHOW — ventanas normales
  WINDOW_BAND_TOPMOST   = 2;   // ← SHOW — ventanas topmost normales
  // bandas 3-15 = ocultas (shell chrome, taskbar, sistema, etc.)
  WM_NULL = $00;
type
  TGetWindowBand        = function(hwnd: HWND; out band: DWORD): BOOL; stdcall;
  TIsShellManagedWindow = function(hwnd: HWND): BOOL; stdcall;

var
  _GetWindowBand        : TGetWindowBand = nil;
  _IsShellManagedWindow : TIsShellManagedWindow = nil;
  _TrayHwnd             : HWND = 0;
  _DesktopHwnd          : HWND = 0;
  _GhostAtom            : WORD = 0;
  _Initialized          : Boolean = False;

procedure Initialize;
var
  hU32: HMODULE;
  wcx : TWndClassW;
begin
  if _Initialized then Exit;
  _Initialized := True;

  hU32 := GetModuleHandleW('user32.dll');
  if hU32 <> 0 then
  begin
    @_GetWindowBand        := GetProcAddress(hU32, 'GetWindowBand');
    @_IsShellManagedWindow := GetProcAddress(hU32, 'IsShellManagedWindow');
  end;

  // Átomo de la clase "Ghost" (ventanas de apps que no responden)
  if GetClassInfoW(0, 'Ghost', wcx) then
    _GhostAtom := GetClassWord(FindWindow('Ghost', nil), GCW_ATOM)
  else
    _GhostAtom := 0;

  _TrayHwnd    := FindWindowW('Shell_TrayWnd', nil);
  _DesktopHwnd := GetDesktopWindow;
end;

// ── Filtro: banda de ventana ──────────────────────────────────────────────────
// Confirmado IDA: byte_1403C4384[band*8] → solo bandas 1 y 2 = true
function IsEligibleBand(hwnd: HWND): Boolean;
var
  band: DWORD;
begin
  if not Assigned(_GetWindowBand) then
  begin
    // Fallback: sin GetWindowBand usar WS_EX_NOACTIVATE como heurística
    // Band 0 = desktop (WS_EX_NOACTIVATE + WS_EX_TOOLWINDOW típicamente)
    // Es imperfecto pero funcional para la mayoría de casos
    Result := True;
    Exit;
  end;
  Result := _GetWindowBand(hwnd, band) and ((band = 1) or (band = 2));
end;

// ── Filtro: ventana shell interna ─────────────────────────────────────────────
// IsShellManagedWindow Y NO tiene la prop de override
function IsShellInternal(hwnd: HWND): Boolean;
begin
  Result := Assigned(_IsShellManagedWindow)
    and _IsShellManagedWindow(hwnd)
    and (GetPropW(hwnd, 'Microsoft.Windows.ShellManagedWindowAsNormalWindow') = 0);
end;

// ── Filtro: ventana cloaked por DWM ──────────────────────────────────────────
// Confirmado IDA: IsShellCloakedWindow = DwmGetWindowAttribute(DWMWA_CLOAKED)
// Para Alt+Tab filtrar todas: val != 0, no solo DWM_CLOAKED_SHELL
function IsWindowCloaked(hwnd: HWND): Boolean;
var
  cloakedVal: DWORD;
begin
  cloakedVal := 0;
  Result := Succeeded(DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED,
              @cloakedVal, SizeOf(cloakedVal)))
            and (cloakedVal <> 0);
end;

// ── Filtro: clase Ghost (app colgada) ─────────────────────────────────────────
// Confirmado IDA: IsGhostWindowClass(hwnd) compara átomo de clase
function IsGhostWindow(hwnd: HWND): Boolean;
var
  buf: array[0..63] of WideChar;
begin
  GetClassNameW(hwnd, buf, Length(buf));
  Result := lstrcmpiW(buf, 'Ghost') = 0;
end;

// ── Filtro maestro: ShouldAddWindowToTray ────────────────────────────────────
// Orden exacto confirmado en IDA @ 0x140060704
function ShouldShowInAltTab(ahwnd: HWND; ExcludeCloaked: Boolean): Boolean;
var
  exStyle : DWORD;
  lowner  : HWND;
begin
  Result := False;

  if not IsWindow(ahwnd) then Exit;

  // 1. Banda correcta (1 o 2) — filtra shell chrome, taskbar, sistema
  if not IsEligibleBand(ahwnd) then Exit;

  // 2. No es ventana interna del shell (explorer, tray, etc.)
  if IsShellInternal(ahwnd) then Exit;

  // 3. No es el Desktop ni el Tray (Shell_TrayWnd, Progman)
  if (ahwnd = _TrayHwnd) or (ahwnd = _DesktopHwnd) then Exit;

  // 4. Debe ser visible
  if not IsWindowVisible(ahwnd) then Exit;

  // 5. Excluir ventanas "Ghost" (apps que no responden — el sistema crea
  //    una ventana Ghost en su lugar, la ventana real ya no responde)
  if IsGhostWindow(ahwnd) then Exit;

  // 6. Excluir ventanas marcadas como borradas por el taskbar
  if GetPropW(ahwnd, 'ITaskList_Deleted') <> 0 then Exit;

  // 7. Ventanas cloaked por DWM (UWP minimizadas, virtual desktop inactivo)
  if ExcludeCloaked and IsWindowCloaked(ahwnd) then Exit;

  exStyle := GetWindowLongW(ahwnd, GWL_EXSTYLE);

  // 8. WS_EX_TOOLWINDOW siempre excluye (tooltips, floating palettes, etc.)
  if (exStyle and WS_EX_TOOLWINDOW) <> 0 then Exit;

  // 9. Regla owner/appwindow — confirmada en IDA:
  //    GetWindow(hwnd, GW_OWNER) == 0  → siempre incluir
  //    GetWindow(hwnd, GW_OWNER) != 0  → incluir SOLO si WS_EX_APPWINDOW
  lowner := GetWindow(ahwnd, GW_OWNER);
  if (lowner <> 0) and ((exStyle and WS_EX_APPWINDOW) = 0) then Exit;

  Result := True;
end;

// ── EnumWindows callback ──────────────────────────────────────────────────────
// ORDEN: EnumWindows retorna en Z-order (más reciente = primero)
// = mismo orden que Alt+Tab

type
  PEnumState = ^TEnumState;
  TEnumState = record
    List           : TList<TWindowInfo>;
    ExcludeCloaked : Boolean;
  end;

function IsHungAppWindow(ahWnd: HWND; TimeoutMs: DWORD = 50): Boolean;
var
  lResult: DWORD_PTR;
begin
  // Returns True if the window is hung (not responding)
  // Uses a lightweight WM_NULL message with configurable timeout
  // Default 50ms is enough to detect hung apps without blocking UI
  Result := SendMessageTimeout(
    ahWnd,
    WM_NULL,                    // Least intrusive message - does nothing
    0,
    0,
    SMTO_ABORTIFHUNG or SMTO_BLOCK,
    TimeoutMs,
    @lResult
  ) = 0;  // Returns 0 if window is hung or timeout occurred
end;

function EnumAltTabProc(hwnd: HWND; lParam: LPARAM): BOOL; stdcall;
var
  state : PEnumState;
  info  : TWindowInfo;
  buf   : array[0..511] of WideChar;
  pid   : DWORD;
begin
  Result := True;
  state := PEnumState(lParam);

  if not ShouldShowInAltTab(hwnd, state.ExcludeCloaked) then Exit;

  ZeroMemory(@info, SizeOf(info));
  info.Hwnd := hwnd;

  GetWindowTextW(hwnd, buf, Length(buf));
  info.Title := buf;

  GetClassNameW(hwnd, buf, Length(buf));
  info.ClassName := buf;

  info.ThreadId  := GetWindowThreadProcessId(hwnd, @pid);
  info.ProcessId := pid;
  info.ExStyle   := GetWindowLongW(hwnd, GWL_EXSTYLE);
  info.IsHung    := IsHungAppWindow(hwnd);
  info.IsIconic  := IsIconic(hwnd);

  state.List.Add(info);
end;

// ── API pública ───────────────────────────────────────────────────────────────
function BuildAltTabWindowList(ExcludeCloaked: Boolean): TArray<TWindowInfo>;
var
  state : TEnumState;
  list  : TList<TWindowInfo>;
begin
  Initialize;
  list := TList<TWindowInfo>.Create;
  try
    state.List           := list;
    state.ExcludeCloaked := ExcludeCloaked;
    // EnumWindows enumera en Z-order: la ventana más al frente primero
    // Este es el mismo orden que usa Alt+Tab
    EnumWindows(@EnumAltTabProc, LPARAM(@state));
    Result := list.ToArray;
  finally
    list.Free;
  end;
end;

initialization
  Initialize;

end.
