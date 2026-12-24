unit WindowIconResolver;

interface

uses
  Windows, Messages, SysUtils, ActiveX, ShlObj, ShellAPI;

type
  TIconResult = record
    Icon: HICON;
    Owned: Boolean; // True => caller must DestroyIcon
  end;

  TWindowIconResolver = class
  private
    class function PngToIcon(const FileName: string): HICON;
  public
    class function GetIcon(hWnd: HWND; TimeoutMs: Cardinal = 200): TIconResult;
  end;

implementation

uses
  pngimage, graphics;

type
  {$IFDEF VER200} //Delphi 2009
  // from Winapi.ShellAPI on modern Delphi
  SHSTOCKICONID = Integer;
  SHSTOCKICONINFO = record
    cbSize: DWORD;
    hIcon: HICON;
    iSysImageIndex: Integer;
    iIcon: Integer;
    szPath: packed array[0..MAX_PATH-1] of WCHAR;
  end;
  TSHStockIconInfo = SHSTOCKICONINFO;
  {$ENDIF}
  PROPERTYKEY = record
    fmtid: TGUID;
    pid: DWORD;
  end;

  TQueryFullProcessImageNameW = function(hProcess: THandle; dwFlags: DWORD;
    lpExeName: LPWSTR; var lpdwSize: DWORD): BOOL; stdcall;

  {$IFDEF VER200} // from Winapi.ShellAPI
  function SHGetStockIconInfo(siid: SHSTOCKICONID; uFlags: UINT;
  var psii: TSHStockIconInfo): HResult; stdcall;
    external shell32 name 'SHGetStockIconInfo';
  {$ENDIF}

const
  {$IFDEF VER200} // Winapi.ShellAPI
    SIID_APPLICATION       = 2;     // generic application with no custom icon
    SHGSI_ICON = SHGFI_ICON;
    SHGSI_LARGEICON = SHGFI_LARGEICON;
  {$ENDIF}

  // System.AppUserModel.RelaunchIconResource
  PKEY_AppUserModel_RelaunchIconResource: _tagpropertykey =
    (fmtid: '{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}'; pid: 3);
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

function SHGetPropertyStoreForWindow(hwnd: HWND; const riid: TGUID;
  out ppv): HRESULT; stdcall; external 'shell32.dll' name 'SHGetPropertyStoreForWindow';

//function SHLoadIndirectString(pszSource: LPCWSTR; pszOutBuf: LPWSTR;
//  cchOutBuf: UINT; var ppvReserved): HRESULT; stdcall;
//  external 'shlwapi.dll' name 'SHLoadIndirectString';

function SHLoadIndirectString(pszSource, pszOutBuf: PWideChar; cchOutBuf: UINT; ppvReserved: Pointer): HResult;
  stdcall; external 'shlwapi.dll' name 'SHLoadIndirectString' {$IFDEF VER370} delayed{$ENDIF};

function PropVariantClear(var pv: PROPVARIANT): HRESULT; stdcall;
  external 'ole32.dll' name 'PropVariantClear';

function SafeSendMessageTimeout(hWnd: HWND; Msg: UINT; wParam: WPARAM;
  lParam: LPARAM; uTimeoutMs: Cardinal): LRESULT;
var
  dwRes: ULONG_PTR;
begin
  Result := 0;
  if SendMessageTimeout(hWnd, Msg, wParam, lParam,
    SMTO_ABORTIFHUNG or SMTO_NOTIMEOUTIFNOTHUNG,
    uTimeoutMs, @dwRes) <> 0 then
    Result := LRESULT(dwRes);
end;

function TryGetRelaunchIconResource(hWnd: HWND; out outStr: string): Boolean;
var
  pStore: IPropertyStore;
  pv: PROPVARIANT;
  hr: HRESULT;
  raw: WideString;
  buf: array[0..MAX_PATH-1] of WideChar;
//  pnil: Pointer;
begin
  Result := False;
  outStr := '';
  pStore := nil;
  hr := SHGetPropertyStoreForWindow(hWnd, IPropertyStore, Pointer(pStore));
  if Failed(hr) or (pStore = nil) then Exit;

  ZeroMemory(@pv, SizeOf(pv));
  hr := pStore.GetValue(PKEY_AppUserModel_RelaunchIconResource, pv);
  if Failed(hr) then Exit;

  try
    if (pv.vt = VT_LPWSTR) and (pv.pwszVal <> nil) then
      raw := pv.pwszVal
    else if (pv.vt = VT_BSTR) and (pv.bstrVal <> nil) then
      raw := pv.bstrVal
    else
      Exit;

    raw := Trim(raw);
    if raw = '' then Exit;

    if (Pos('ms-resource:', LowerCase(raw)) = 1) or (Pos('@', raw) > 0) then
    begin
      ZeroMemory(@buf, SizeOf(buf));
      hr := SHLoadIndirectString(PWideChar(raw), buf, Length(buf), nil);
      if Succeeded(hr) then
      begin
        outStr := buf;
        Result := outStr <> '';
        Exit;
      end;
    end;

    outStr := raw;
    Result := True;
  finally
    PropVariantClear(pv);
  end;
end;

procedure ParseModuleAndIndex(const s: string; out modulePath: string; out idx: Integer);
var
  p: Integer;
begin
  modulePath := s;
  idx := 0;
  p := LastDelimiter(',', s);
  if (p > 0) and (p < Length(s)) then
  begin
    modulePath := Trim(Copy(s, 1, p - 1));
    idx := StrToIntDef(Trim(Copy(s, p + 1, MaxInt)), 0);
  end;
end;

function GetIconFromModuleSpec(const spec: string): HICON;
var
  modulePath: string;
  idx: Integer;
  hBig, hSmall: HICON;
begin
  Result := 0;
  ParseModuleAndIndex(spec, modulePath, idx);
  if modulePath = '' then Exit;
  hBig := 0; hSmall := 0;
  ExtractIconEx(PChar(modulePath), idx, hBig, hSmall, 1);
  if hBig <> 0 then
    Result := hBig
  else
    Result := hSmall;
end;

class function TWindowIconResolver.GetIcon(hWnd: HWND; TimeoutMs: Cardinal): TIconResult;
var
  lIcon: HICON;
  spec: string;
  pid: DWORD;
  buf: array[0..MAX_PATH-1] of Char;
  hProc: THandle;
  size: DWORD;
  sii: SHSTOCKICONINFO;
  hKernel32: HMODULE;
  QueryFullProcessImageName: TQueryFullProcessImageNameW;
begin
  Result.Icon := 0;
  Result.Owned := False;

  hKernel32 := GetModuleHandle('kernel32.dll');
  @QueryFullProcessImageName := GetProcAddress(hKernel32, 'QueryFullProcessImageNameW');

  // 1) WM_GETICON (safe)
  lIcon := HICON(SafeSendMessageTimeout(hWnd, WM_GETICON, ICON_BIG, 0, TimeoutMs));
  if lIcon = 0 then
    lIcon := HICON(SafeSendMessageTimeout(hWnd, WM_GETICON, ICON_SMALL, 0, TimeoutMs));
  if lIcon <> 0 then
  begin
    Result.Icon := lIcon;
    Exit;
  end;

  // 2) Class icons
  {$IFDEF WIN64}
  lIcon := HICON(GetClassLongPtr(hWnd, GCL_HICON));
  if lIcon = 0 then
    lIcon := HICON(GetClassLongPtr(hWnd, GCL_HICONSM));
  {$ELSE}
  lIcon := HICON(GetClassLong(hWnd, GCL_HICON));
  if lIcon = 0 then
    lIcon := HICON(GetClassLong(hWnd, GCL_HICONSM));
  {$ENDIF}
  if lIcon <> 0 then
  begin
    Result.Icon := lIcon;
    Exit;
  end;

  // 3) RelaunchIconResource (UWP)
  if TryGetRelaunchIconResource(hWnd, spec) then
  begin
    if SameText(ExtractFileExt(spec), '.png') then
    begin
      lIcon := PngToIcon(spec);
      if lIcon <> 0 then
      begin
        Result.Icon := lIcon;
        Result.Owned := True;
        Exit;
      end;
    end
    else
    begin
      lIcon := GetIconFromModuleSpec(spec);
      if lIcon <> 0 then
      begin
        Result.Icon := lIcon;
        Result.Owned := True;
        Exit;
      end;
    end;
  end;

  // 4) Process exe path
  if GetWindowThreadProcessId(hWnd, @pid) <> 0 then
  begin
    hProc := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid);
    if hProc <> 0 then
    try
      size := MAX_PATH;
      if QueryFullProcessImageName(hProc, 0, buf, size) then
      begin
        lIcon := GetIconFromModuleSpec(string(buf) + ',0');
        if lIcon <> 0 then
        begin
          Result.Icon := lIcon;
          Result.Owned := True;
          Exit;
        end;
      end;
    finally
      CloseHandle(hProc);
    end;
  end;

  // 5) Stock fallback
  ZeroMemory(@sii, SizeOf(sii));
  sii.cbSize := SizeOf(sii);
  if SHGetStockIconInfo(SIID_APPLICATION, SHGSI_ICON or SHGSI_LARGEICON, sii) = S_OK then
    Result.Icon := sii.hIcon;
end;

class function TWindowIconResolver.PngToIcon(const FileName: string): HICON;
var
  lpng: TPngImage;
  lbmp: TBitmap;
  liconInfo: ICONINFO;
begin
  Result := 0;
  if not FileExists(FileName) then Exit;

  lpng := TPngImage.Create;
  try
    lpng.LoadFromFile(FileName);

    lbmp := TBitmap.Create;
    try
      lbmp.PixelFormat := pf32Bit;
      lbmp.SetSize(lpng.Width, lpng.Height);
      lbmp.Canvas.Draw(0, 0, lpng);

      ZeroMemory(@liconinfo, SizeOf(liconinfo));
      liconinfo.fIcon := True;
      liconInfo.hbmColor := lbmp.Handle;
      liconInfo.hbmMask := lbmp.Handle; // allow alpha

      Result := CreateIconIndirect(liconinfo);
    finally
      lbmp.Free;
    end;
  finally
    lpng.Free;
  end;
end;

end.

