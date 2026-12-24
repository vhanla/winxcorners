unit LivePreviewHelper;

interface
uses Winapi.Windows, Winapi.DwmApi, System.SysUtils;

// Firma definitiva — reconciliada entre PowerToys, IDA, y explorer.exe
type
  LIVEPREVIEW_TRIGGER = (
    LPT_HOVER       = 1,   // Show Desktop hover timer
    LPT_PEEKDESKTOP = 2,   // Desktop peek / AltTab / also used for disable
    LPT_SUPERBAR    = 3,   // Taskbar thumbnail hover — el que queremos
    LPT_ACTIVATING  = 5,   // Activating/Alt+Tab style
    LPT_TOUCH       = 6    // Touch input
  );

  TDwmpActivateLivePreview = function(
    fActivate       : BOOL;
    hWndExclude     : HWND;    // ventana a resaltar (target)
    hWndInsertBefore: HWND;    // ventana a perdonar del fade (tu form o taskbar)
    lpt             : LIVEPREVIEW_TRIGGER;
    prcFinalRect    : PRect    // nil para Win32
  ): HRESULT; stdcall;

var
  DwmpActivateLivePreview: TDwmpActivateLivePreview = nil;

function InitLivePreview: Boolean;

// targetHwnd = la ventana a previsualizar
// spareHwnd  = tu form (para que no se desvanezca) o 0 para usar el taskbar
function EnableLivePreview(targetHwnd: HWND; spareHwnd: HWND = 0): HRESULT;
function DisableLivePreview: HRESULT;

function RegisterLiveThumbnail(hwndDest   : HWND;
    hwndSource : HWND;
    out hThumb : HTHUMBNAIL
): HRESULT;
const
  DWMWA_CLOAK = 13;

implementation

var
  _hDwmApi: HMODULE = 0;

function InitLivePreview: Boolean;
begin
  Result := False;
  if _hDwmApi <> 0 then begin Result := Assigned(DwmpActivateLivePreview); Exit; end;

  _hDwmApi := LoadLibraryW('dwmapi.dll');
  if _hDwmApi = 0 then Exit;

  // PowerToys usa ordinal #113 — más compatible que por nombre
  @DwmpActivateLivePreview := GetProcAddress(_hDwmApi, PAnsiChar(113));
  // Fallback: por nombre (explorer.exe lo importa así en Win10+)
  if not Assigned(DwmpActivateLivePreview) then
    @DwmpActivateLivePreview := GetProcAddress(_hDwmApi, 'DwmpActivateLivePreview');

  Result := Assigned(DwmpActivateLivePreview);
end;

function EnableLivePreview(targetHwnd: HWND; spareHwnd: HWND = 0): HRESULT;
var
  Cloak: BOOL;
  effectiveSpare: HWND;
begin
  Result := E_NOTIMPL;
  if not Assigned(DwmpActivateLivePreview) then Exit;
  if not IsWindow(targetHwnd) then Exit;

  // Si no se especifica ventana a perdonar, usar el taskbar (como hace explorer)
  effectiveSpare := spareHwnd;
  if effectiveSpare = 0 then
    effectiveSpare := FindWindow('Shell_TrayWnd', nil);

  // Descloakear si está minimizada/cloaked para que DWM tenga superficie viva
  Cloak := FALSE;
  DwmSetWindowAttribute(targetHwnd, DWMWA_CLOAK, @Cloak, SizeOf(Cloak));

  // LPT_SUPERBAR = 3: el trigger de hover normal de taskbar
  // hWndExclude     = la ventana target (se queda opaca)
  // hWndInsertBefore= la ventana a perdonar (taskbar o tu form)
  Result := DwmpActivateLivePreview(
    TRUE,
    targetHwnd,
    effectiveSpare,
    LPT_SUPERBAR,
    nil
  );
end;

function DisableLivePreview: HRESULT;
begin
  Result := E_NOTIMPL;
  if not Assigned(DwmpActivateLivePreview) then Exit;
  // PowerToys usa LPT_PEEKDESKTOP (2) para desactivar — igual que explorer
  Result := DwmpActivateLivePreview(FALSE, 0, 0, LPT_PEEKDESKTOP, nil);
end;

///////////////////////////////
type
  // 5 argumentos — el 5to es el output del HTHUMBNAIL
  TDwmpRegisterThumbnail = function(
    hwndDestination : HWND;
    hwndSource      : HWND;
    pUnknown        : Pointer;    // siempre nil
    dwFlags         : DWORD;      // 1 = live update, 0 = estático (= DwmRegisterThumbnail normal)
    phThumbnail     : PHTHUMBNAIL // OUTPUT: dirección de tu variable HTHUMBNAIL
  ): HRESULT; stdcall;

  TDwmpQueryThumbnailType = function(
    hThumbnail : HTHUMBNAIL;
    pType      : PDWORD
  ): HRESULT; stdcall;

const
  // Ordinales confirmados leyendo la PE header del binario
  DWMP_REG_THUMBNAIL_ORDINAL     = 124;
  DWMP_QUERY_THUMBNAIL_ORDINAL   = 114;
  // dwFlags para DwmpRegisterThumbnail
  DWMP_THUMBNAIL_LIVE            = 1;  // surface permanece viva aunque esté minimizada
  DWMP_THUMBNAIL_STATIC          = 0;  // = comportamiento de DwmRegisterThumbnail normal
  // Tipos devueltos por DwmpQueryThumbnailType
  THUMBNAIL_TYPE_STATIC          = 1;  // congelado — lo que veías antes
  THUMBNAIL_TYPE_LIVE_DCOMP      = 2;  // live via DirectComposition
  THUMBNAIL_TYPE_LIVE_DWM        = 3;  // fully live — lo que queremos

var
  _DwmpRegisterThumbnail  : TDwmpRegisterThumbnail  = nil;
  _DwmpQueryThumbnailType : TDwmpQueryThumbnailType = nil;

procedure InitDwmUndocumented;
var h: HMODULE;
begin
  h := GetModuleHandleW('dwmapi.dll');
  if h = 0 then h := LoadLibraryW('dwmapi.dll');
  if h = 0 then Exit;
  @_DwmpRegisterThumbnail  := GetProcAddress(h, PAnsiChar(DWMP_REG_THUMBNAIL_ORDINAL));
  @_DwmpQueryThumbnailType := GetProcAddress(h, PAnsiChar(DWMP_QUERY_THUMBNAIL_ORDINAL));
end;


// Reemplaza tu DwmRegisterThumbnail actual por esta función
function RegisterLiveThumbnail(
    hwndDest   : HWND;
    hwndSource : HWND;
    out hThumb : HTHUMBNAIL
): HRESULT;
var
  Props : TDwmThumbnailProperties;
begin
  hThumb := 0;
  Result := E_NOTIMPL;

  if not Assigned(_DwmpRegisterThumbnail) then Exit;

//  EnableLivePreview(hwndSource); // works in 64 bit enabling the hover live preview effect, we won't like it jajajjaaj

  // Registrar con flag live=1 — el 5to argumento es @hThumb
  Result := _DwmpRegisterThumbnail(
    hwndDest,    // tu form
    hwndSource,  // la ventana a capturar
    nil,         // NULL siempre
    DWMP_THUMBNAIL_LIVE,  // 1 = mantiene la surface viva
    @hThumb      // OUTPUT — aquí escribe el HTHUMBNAIL
  );

//  if Failed(Result) or (hThumb = 0) then Exit;

//  // Configurar propiedades igual que antes — DwmUpdateThumbnailProperties
//  // funciona con el handle de DwmpRegisterThumbnail igual que con el de Dwm*
//  ZeroMemory(@Props, SizeOf(Props));
//  Props.dwFlags  := DWM_TNP_VISIBLE or DWM_TNP_OPACITY or DWM_TNP_RECTDESTINATION;
//  Props.fVisible := True;
//  Props.opacity  := 255;
//  // Props.rcDestination := ... tu rect como antes
//
//  Result := DwmUpdateThumbnailProperties(hThumb, Props);
end;

// Verificar si el thumbnail está realmente en modo live
function IsThumbnailLive(hThumb: HTHUMBNAIL): Boolean;
var
  ThumbType: DWORD;
begin
  Result := False;
  if not Assigned(_DwmpQueryThumbnailType) then Exit;
  if Succeeded(_DwmpQueryThumbnailType(hThumb, @ThumbType)) then
    Result := ThumbType >= THUMBNAIL_TYPE_LIVE_DCOMP; // 2 o 3 = live
end;

initialization
  InitLivePreview;
  InitDwmUndocumented;

finalization
  if _hDwmApi <> 0 then FreeLibrary(_hDwmApi);


end.
