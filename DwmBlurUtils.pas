unit DwmBlurUtils;

interface

uses
  Windows, SysUtils {$IF CompilerVersion > 21}, UITypes{$IFEND};

procedure MakeWindowTransparent2(Handle: HWND; EnableBlur: Boolean);
procedure EnableBlur2(Wnd: HWND; Enable: Boolean = True);
procedure EnableMicaOrBlur(hWnd: HWND; UseMica: Boolean);
procedure EnableBlur3(hwndHandle: HWND; WithBlur: Boolean);

implementation

const
  // DWM blur flags
  DWM_BB_ENABLE               = $00000001;
  DWM_BB_BLURREGION           = $00000002;
  DWM_BB_TRANSITIONONMAXIMIZED = $00000004;

  // property name to store HRGN on window (to manage lifetime)
  PROP_DWM_BLUR_REGION = 'Delphi_DwmBlurRegion';

  // Window composition accents (undocumented API values used by SetWindowCompositionAttribute)
  ACCENT_DISABLED                          = 0;
  ACCENT_ENABLE_GRADIENT                   = 1;
  ACCENT_ENABLE_TRANSPARENTGRADIENT        = 2;
  ACCENT_ENABLE_BLURBEHIND                 = 3;
  ACCENT_ENABLE_ACRYLICBLURBEHIND          = 4;
  // Accents flags could be used to tweak behavior (we use borders)
  DRAW_LEFT_BORDER   = $20;
  DRAW_TOP_BORDER    = $40;
  DRAW_RIGHT_BORDER  = $80;
  DRAW_BOTTOM_BORDER = $100;

  // Window composition attribute index
  WCA_ACCENT_POLICY = 19;

{$IF CompilerVersion < 22} // Delphi XE (2010) is version 22
type
  TAlphaColor = Cardinal;
  PAlphaColor = ^TAlphaColor;
{$IFEND}


type
  // DWM_BLURBEHIND as in Windows SDK
  TDWMBlurBehind = record
    dwFlags: DWORD;
    fEnable: BOOL;
    hRgnBlur: HRGN;
    fTransitionOnMaximized: BOOL;
  end;
  PDWMBlurBehind = ^TDWMBlurBehind;

  // Accent policy (undocumented structure)
  TAccentPolicy = packed record
    AccentState: Integer;
    AccentFlags: Integer;
    GradientColor: DWORD; // 0xAARRGGBB
    AnimationId: Integer;
  end;

  // Window composition attribute data (undocumented)
  TWindowCompositionAttributeData = packed record
    Attribute: Integer;
    Data: Pointer;
    SizeOfData: NativeUInt;
  end;

  AccentPolicy = packed record
    AccentState   : Integer;
    AccentFlags   : Integer;
    GradientColor : Integer;
    AnimationId   : Integer;
  end;

  WindowCompositionAttributeData = packed record
    Attribute  : Cardinal;
    Data       : Pointer;
    SizeOfData : Integer;
  end;

var
  // function pointers for APIs (explicit external declarations below)
  // none needed here; we call externals declared below.

  SetWindowCompositionAttribute: function(hwnd: HWND; var Data: WindowCompositionAttributeData): Integer; stdcall;

{ External declarations }

function DwmEnableBlurBehindWindow(hWnd: HWND; const pBlurBehind: TDWMBlurBehind): HRESULT; stdcall;
  external 'dwmapi.dll' name 'DwmEnableBlurBehindWindow';
function DwmIsCompositionEnabled(out pfEnabled: BOOL): HRESULT; stdcall;
  external 'dwmapi.dll' name 'DwmIsCompositionEnabled';
function DwmSetWindowAttribute(hWnd: HWND; dwAttribute: DWORD; pvAttribute: Pointer; cbAttribute: DWORD): HRESULT; stdcall;
  external 'dwmapi.dll' name 'DwmSetWindowAttribute';

// undocumented: SetWindowCompositionAttribute (user32)
function MySetWindowCompositionAttribute(hWnd: HWND; var data: TWindowCompositionAttributeData): BOOL; stdcall;
  external 'user32.dll' name 'SetWindowCompositionAttribute';

{ Helper: check if acrylic is supported (Windows 10 RS4 / build 17134 or later recommended) }
function IsAcrylicSupported: Boolean;
var
  info: TOSVersionInfo;
begin
  // Use RtlGetVersion-style call via TOSVersionInfo if available
  ZeroMemory(@info, SizeOf(info));
  info.dwOSVersionInfoSize := SizeOf(info);
  // TOSVersion / GetVersionEx may be affected by manifest/compat flags.
  // We do a best-effort check based on GetVersionEx here:
  if GetVersionEx(info) then
  begin
    // Windows 10 has major = 10. Build 17134 is RS4 which introduced Acrylic APIs widely.
    Result := (info.dwMajorVersion > 10) or
              ((info.dwMajorVersion = 10) and (info.dwBuildNumber >= 17134));
  end
  else
    Result := False;
end;

{ Utility: ensure WS_EX_LAYERED set when using SetLayeredWindowAttributes }
procedure EnsureLayeredStyle(Wnd: HWND);
var
  ex: LongInt;
begin
  ex := GetWindowLong(Wnd, GWL_EXSTYLE);
  if (ex and WS_EX_LAYERED) = 0 then
    SetWindowLong(Wnd, GWL_EXSTYLE, ex or WS_EX_LAYERED);
end;

{ Internal: delete stored region prop and free HRGN if present }
procedure RemoveStoredBlurRegion(Wnd: HWND);
var
  lhRgn: HRGN;
begin
  lhRgn := HRGN(GetProp(Wnd, PROP_DWM_BLUR_REGION));
  if lhRgn <> 0 then
  begin
    RemoveProp(Wnd, PROP_DWM_BLUR_REGION);
    DeleteObject(lhRgn); // free the region we created earlier
  end;
end;

{ Create and store region for the window (client rect sized) - returns HRGN }
function CreateAndStoreBlurRegion(Wnd: HWND): HRGN;
var
  rc: TRect;
  w, h: Integer;
  lhRgn: HRGN;
begin
  // Get client size
  if GetClientRect(Wnd, rc) then
  begin
    w := rc.Right - rc.Left;
    h := rc.Bottom - rc.Top;
    if (w <= 0) or (h <= 0) then
    begin
      Result := 0;
      Exit;
    end;
    lhRgn := CreateRectRgn(0, 0, w, h);
    if lhRgn = 0 then
    begin
      Result := 0;
      Exit;
    end;
    // If there is already a stored region, delete it and replace it
    RemoveStoredBlurRegion(Wnd);
    SetProp(Wnd, PROP_DWM_BLUR_REGION, (lhRgn));
    Result := lhRgn;
  end
  else
    Result := 0;
end;

{ MakeWindowTransparent: manages DWM blurbehind and region lifetime }
procedure MakeWindowTransparent2(Handle: HWND; EnableBlur: Boolean);
var
  compEnabled: BOOL;
  bb: TDWMBlurBehind;
  hr: HRESULT;
  lhRgn: HRGN;
begin
  // Check composition (Aero / DWM)
  hr := DwmIsCompositionEnabled(compEnabled);
  if FAILED(hr) or (compEnabled = False) then
    Exit; // DWM not available

  // Zero-init the struct
  ZeroMemory(@bb, SizeOf(bb));

  // Default: disable
  bb.dwFlags := DWM_BB_ENABLE;
  bb.fEnable := False;
  bb.hRgnBlur := 0;
  bb.fTransitionOnMaximized := False;

  if EnableBlur then
  begin
    // Create a region sized to the client area and store it on the window so we can delete it later
    lhRgn := CreateAndStoreBlurRegion(Handle);
    if lhRgn <> 0 then
    begin
      bb.dwFlags := bb.dwFlags or DWM_BB_BLURREGION;
      bb.fEnable := True;
      bb.hRgnBlur := lhRgn;
    end
    else
    begin
      // If region creation failed, just enable full-window blur (no region)
      bb.fEnable := True;
      bb.hRgnBlur := 0;
    end;
  end
  else
  begin
    // disabling: remove stored region (if any). DwmEnableBlurBehindWindow will be asked to disable.
    RemoveStoredBlurRegion(Handle);
  end;

  // Apply blur behind
  DwmEnableBlurBehindWindow(Handle, bb);
end;

{ EnableBlur: sets layered attributes and uses SetWindowCompositionAttribute for accent (blur/aero/acrylic) }
procedure EnableBlur2(Wnd: HWND; Enable: Boolean = True);
var
  accent: TAccentPolicy;
  data: TWindowCompositionAttributeData;
  attrParam: BOOL;
  accentState: Integer;
  success: BOOL;
begin
  // Manage DWM blurbehind region
  MakeWindowTransparent2(Wnd, Enable);

  // Ensure WS_EX_LAYERED before calling SetLayeredWindowAttributes
  EnsureLayeredStyle(Wnd);

  // Optionally set a layered attribute; we use alpha = 255 (opaque) here,
  // but call is mainly to ensure layered style is active.
  SetLayeredWindowAttributes(Wnd, 0, 255, LWA_ALPHA);

  // Decide which accent to use
  if Enable then
  begin
    if IsAcrylicSupported then
      accentState := ACCENT_ENABLE_ACRYLICBLURBEHIND
    else
      accentState := ACCENT_ENABLE_BLURBEHIND;
  end
  else
    accentState := ACCENT_DISABLED; // transparent gradient or disabled

  ZeroMemory(@accent, SizeOf(accent));
  accent.AccentState := accentState;
  accent.AccentFlags := DRAW_LEFT_BORDER or DRAW_TOP_BORDER or DRAW_RIGHT_BORDER or DRAW_BOTTOM_BORDER;
  // accent.GradientColor := $00FFFFFF; // optional: ABGR form; keep 0 by default

  ZeroMemory(@data, SizeOf(data));
  data.Attribute := WCA_ACCENT_POLICY;
  data.Data := @accent;
  data.SizeOfData := SizeOf(accent);

  // Set the accent via the undocumented API. This may fail on older OS; ignore result.
  success := MySetWindowCompositionAttribute(Wnd, data);

  // Exclude from Peek (optional); set to TRUE to exclude
  attrParam := True;
  DwmSetWindowAttribute(Wnd, 12 {DWMWA_EXCLUDED_FROM_PEEK}, @attrParam, SizeOf(attrParam));
end;

procedure EnableMicaOrBlur(hWnd: HWND; UseMica: Boolean);
const
  DWMWA_SYSTEMBACKDROP_TYPE = 38;
  DWMSBT_MAINWINDOW   = 2; // Mica
  DWMSBT_TABBEDWINDOW = 3; // Mica Alt
var
  backdrop: Integer;
begin
  if UseMica then
  begin
    backdrop := DWMSBT_MAINWINDOW;
    DwmSetWindowAttribute(hWnd, DWMWA_SYSTEMBACKDROP_TYPE, @backdrop, SizeOf(backdrop));
  end
  else
  begin
    // fallback: classic blur (Win10 only)
    EnableBlur2(hWnd);
  end;
end;

function ARGBtoABGR(a_clColor: TAlphaColor): Cardinal;
var
  bA, bR, bG, bB: Byte;
begin
  bA := (a_clColor shr 24) and $FF;
  bR := (a_clColor shr 16) and $FF;
  bG := (a_clColor shr 8)  and $FF;
  bB :=  a_clColor and $FF;

  Result := (bA shl 24) or (bB shl 16) or (bG shl 8) or bR;
end;

procedure EnableBlur3(hwndHandle: HWND; WithBlur: Boolean);
const
  WCA_ACCENT_POLICY                 = 19;
  ACCENT_ENABLE_GRADIENT            = 1;
  ACCENT_ENABLE_TRANSPARENTGRADIENT = 2;
  ACCENT_ENABLE_BLURBEHIND          = 3;
  ACCENT_ENABLE_ACRYLICBLURBEHIND   = 4;
var
  DWM10      : THandle;
  Data       : WindowCompositionAttributeData;
  Accent     : AccentPolicy;
  nMode      : Integer;

  m_clBlurColor   : TAlphaColor; // blur color
begin
  if not WithBlur
    then nMode := ACCENT_ENABLE_GRADIENT
    else nMode := ACCENT_ENABLE_ACRYLICBLURBEHIND;

  DWM10 := LoadLibrary('user32.dll');

  try
    @SetWindowCompositionAttribute := GetProcAddress(DWM10, 'SetWindowCompositionAttribute');
    if @SetWindowCompositionAttribute <> nil then
    begin
      Accent.AccentState   := nMode;
      Accent.AccentFlags   := 2;
      m_clBlurColor := 0;
      Accent.GradientColor := ARGBtoABGR(m_clBlurColor);

      Data.Attribute  := WCA_ACCENT_POLICY;
      Data.SizeOfData := SizeOf(Accent);
      Data.Data       := @Accent;

      SetWindowCompositionAttribute(hwndHandle, Data);
    end
    else
    begin
//      ShowMessage
//        ('Not found Windows 10 SetWindowCompositionAttribute in user32.dll');
    end;
  finally
    FreeLibrary(DWM10);
    //Repaint;
  end;
end;

end.

