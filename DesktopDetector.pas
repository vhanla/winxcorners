unit DesktopDetector;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils;

type
  TDesktopClickTarget = (dctNonDesktop, dctDesktopBackground, dctDesktopIcon, dctTaskbarBlank);

function GetClickTarget(aWnd: HWND; const Pt: TPoint): TDesktopClickTarget;
function GetRealWindowFromPoint(const Pt: TPoint): HWND;

implementation

type
  TLVHitTestInfo = record
    pt: TPoint;
    flags: UINT;
    iItem: Integer;
    iSubItem: Integer;
    iGroup: Integer; // to match native LVHITTESTINFO size perfectly
  end;

const
  LVM_FIRST = $1000;
  LVM_HITTEST = LVM_FIRST + 18;

function SafeListViewHitTest(ListView: HWND; const ScreenPt: TPoint): Boolean;
var
  ClientPt: TPoint;
  Hit: TLVHitTestInfo;
  Res: LRESULT;
begin
  Result := False;

  ClientPt := ScreenPt;
  ScreenToClient(ListView, ClientPt);

  ZeroMemory(@Hit, SizeOf(Hit));
  Hit.pt := ClientPt;

  if SendMessageTimeout(
      ListView,
      LVM_HITTEST,
      0,
      LPARAM(@Hit),
      SMTO_ABORTIFHUNG or SMTO_BLOCK,
      50,
      PDWORD_PTR(@Res)
    ) <> 0 then
  begin
    Result := Hit.iItem <> -1;
  end;
end;

function GetClassNameStr(hWnd: HWND): string;
var
  Buf: array[0..255] of Char;
begin
  GetClassName(hWnd, Buf, Length(Buf));
  Result := Buf;
end;

//function IsDesktopRelatedWindow(aWnd: HWND): Boolean;
//var
//  Current: HWND;
//  ClassName: string;
//begin
//  Result := False;
//  Current := aWnd;
//
//  while Current <> 0 do
//  begin
//    ClassName := GetClassNameStr(Current);
//
//    if SameText(ClassName, 'Progman') then
//      Exit(True);
//
//    if SameText(ClassName, 'WorkerW') then
//    begin
//      if FindWindowEx(Current, 0, 'SHELLDLL_DefView', nil) <> 0 then
//        Exit(True);
//    end;
//
//    Current := GetParent(Current);
//  end;
//end;
function IsDesktopRelatedWindow(aWnd: HWND): Boolean;
var
  Current: HWND;
  Buf: array[0..255] of Char;
begin
  Result := False;
  Current := aWnd;

  while Current <> 0 do
  begin
    if GetClassName(Current, Buf, Length(Buf)) > 0 then
    begin
      // 1. Instantly reject popups, context menus, and tooltips.
      // This prevents them from being falsely identified as the Desktop
      // just because the Desktop window "owns" them.
      if (StrIComp(Buf, '#32768') = 0) or                 // Classic Win32 Context Menu
         (StrIComp(Buf, 'Xaml_WindowedPopupClass') = 0) or // Windows 11 Modern Context Menu
         (StrIComp(Buf, 'SysShadow') = 0) or               // Menu Drop Shadows
         (StrIComp(Buf, 'tooltips_class32') = 0) then      // Tooltips
        Exit(False);

      // 2. Accept any core Shell desktop class
      if (StrIComp(Buf, 'Progman') = 0) or
         (StrIComp(Buf, 'WorkerW') = 0) or
         (StrIComp(Buf, 'SysListView32') = 0) or
         (StrIComp(Buf, 'SHELLDLL_DefView') = 0) then
        Exit(True);
    end;

    Current := GetParent(Current);
  end;
end;

function FindDesktopListView: HWND;
var
  Progman, ShellView: HWND;
begin
  Result := 0;

  Progman := FindWindow('Progman', nil);
  if Progman <> 0 then
  begin
    ShellView := FindWindowEx(Progman, 0, 'SHELLDLL_DefView', nil);
    if ShellView <> 0 then
    begin
      Result := FindWindowEx(ShellView, 0, 'SysListView32', 'FolderView');
      if Result <> 0 then
        Exit;
    end;
  end;

  // fallback: WorkerW
  var Worker := FindWindowEx(0, 0, 'WorkerW', nil);
  while Worker <> 0 do
  begin
    ShellView := FindWindowEx(Worker, 0, 'SHELLDLL_DefView', nil);
    if ShellView <> 0 then
    begin
      Result := FindWindowEx(ShellView, 0, 'SysListView32', 'FolderView');
      if Result <> 0 then
        Exit;
    end;

    Worker := FindWindowEx(0, Worker, 'WorkerW', nil);
  end;
end;

//function IsPointOnDesktopIcon(ListView: HWND; const ScreenPt: TPoint): Boolean;
//var
//  ClientPt: TPoint;
//  Hit: TLVHitTestInfo;
//begin
//  Result := False;
//
//  ClientPt := ScreenPt;
//  ScreenToClient(ListView, ClientPt);
//
//  ZeroMemory(@Hit, SizeOf(Hit));
//  Hit.pt := ClientPt;
//
//if SendMessageTimeout(
//     ListView,
//     LVM_HITTEST,
//     0,
//     LPARAM(@Hit),
//     SMTO_ABORTIFHUNG or SMTO_BLOCK,
//     50,
//     nil
//   ) <> 0 then
//    Result := Hit.iItem <> -1;
//end;
function IsPointOnDesktopIcon(ListView: HWND; const ScreenPt: TPoint): Boolean;
var
  ClientPt: TPoint;
  Hit: TLVHitTestInfo;
  ProcId: DWORD;
  hProcess: THandle;
  pRemoteHit: Pointer;
  BytesReadWrite: SIZE_T;
  Res: DWORD_PTR;
begin
  Result := False;

  ClientPt := ScreenPt;
  ScreenToClient(ListView, ClientPt);

  GetWindowThreadProcessId(ListView, @ProcId);
  if ProcId = 0 then
    Exit;

  // Request required access rights to Explorer's process
  hProcess := OpenProcess(PROCESS_VM_OPERATION or PROCESS_VM_READ or PROCESS_VM_WRITE, False, ProcId);
  if hProcess = 0 then
    Exit;

  try
    pRemoteHit := VirtualAllocEx(hProcess, nil, SizeOf(TLVHitTestInfo), MEM_COMMIT or MEM_RESERVE, PAGE_READWRITE);
    if not Assigned(pRemoteHit) then
      Exit;

    try
      ZeroMemory(@Hit, SizeOf(Hit));
      Hit.pt := ClientPt;

      // Write structure to explorer.exe memory
      if WriteProcessMemory(hProcess, pRemoteHit, @Hit, SizeOf(Hit), BytesReadWrite) then
      begin
        if SendMessageTimeout(ListView, LVM_HITTEST, 0, LPARAM(pRemoteHit),
             SMTO_ABORTIFHUNG or SMTO_BLOCK, 50, @Res) <> 0 then
        begin
          // Read back to get hit test results
          if ReadProcessMemory(hProcess, pRemoteHit, @Hit, SizeOf(Hit), BytesReadWrite) then
            Result := Hit.iItem <> -1;
        end;
      end;
    finally
      VirtualFreeEx(hProcess, pRemoteHit, 0, MEM_RELEASE);
    end;
  finally
    CloseHandle(hProcess);
  end;
end;

function IsDesktopIconWindow(aWnd: HWND): Boolean;
var
  Current: HWND;
begin
  Result := False;
  Current := aWnd;

  while Current <> 0 do
  begin
    if SameText(GetClassNameStr(Current), 'SysListView32') then
      Exit(True);

    Current := GetParent(Current);
  end;
end;

//function IsTaskbarWindow(hWnd: HWND): Boolean;
//var
//  ClassName: string;
//begin
//  ClassName := GetClassNameStr(hWnd);
//
//  Result :=
//    SameText(ClassName, 'Shell_TrayWnd') or
//    SameText(ClassName, 'Shell_SecondaryTrayWnd');
//end;
//function IsTaskbarWindow(hWnd: HWND): Boolean;
//var
//  Buf: array[0..255] of Char;
//begin
//  if GetClassName(hWnd, Buf, Length(Buf)) > 0 then
//    Result := (StrIComp(Buf, 'Shell_TrayWnd') = 0) or
//              (StrIComp(Buf, 'Shell_SecondaryTrayWnd') = 0)
//  else
//    Result := False;
//end;
function IsTaskbarBlankAreaWindow(aWnd: HWND; const ScreenPt: TPoint): Boolean;
var
  Buf: array[0..255] of Char;
  ClientPt: TPoint;
  ChildWnd: HWND;
begin
  Result := False;

  if GetClassName(aWnd, Buf, Length(Buf)) = 0 then
    Exit;

  if (StrIComp(Buf, 'Shell_TrayWnd') <> 0) and
     (StrIComp(Buf, 'Shell_SecondaryTrayWnd') <> 0) then
    Exit;

  ClientPt := ScreenPt;
  ScreenToClient(aWnd, ClientPt);

  // 1. Skip invisible, disabled, and transparent child windows
  ChildWnd := ChildWindowFromPointEx(aWnd, ClientPt,
    CWP_SKIPINVISIBLE or CWP_SKIPDISABLED or CWP_SKIPTRANSPARENT);

  if (ChildWnd = 0) or (ChildWnd = aWnd) then
    ChildWnd := RealChildWindowFromPoint(aWnd, ClientPt);

  // 2. If no interactable child is under the cursor, it is an empty blank area
  if (ChildWnd = 0) or (ChildWnd = aWnd) then
    Exit(True);

  // 3. Handle Windows 11 Transparent Composition Overlays (XAML Taskbar)
  if GetClassName(ChildWnd, Buf, Length(Buf)) > 0 then
  begin
    // StrLIComp compares up to N characters (ignoring case), avoiding string allocations
    if (StrLIComp(Buf, 'Windows.UI.Composition', 22) = 0) or
       (StrLIComp(Buf, 'Windows.UI.Input', 16) = 0) then
    begin
      // FAST HEURISTIC: Instead of blocking the UI thread with slow COM UIAutomation,
      // we assume that clicking the raw XAML overlay background means it's a blank area.
      Exit(True);
    end;
  end;
end;

function GetClickTarget(aWnd: HWND; const Pt: TPoint): TDesktopClickTarget;
var
  ListView: HWND;
begin
  Result := dctNonDesktop;

  if aWnd = 0 then
    Exit;

  // Taskbar = NOT desktop (simplified vs your C# version)
//  if IsTaskbarWindow(aWnd) then
  if IsTaskbarBlankAreaWindow(aWnd, Pt) then
    Exit(dctTaskbarBlank);

  if not IsDesktopRelatedWindow(aWnd) then
    Exit(dctNonDesktop);

//  ListView := FindDesktopListView;
//
//  if ListView <> 0 then
//  begin
//    if IsPointOnDesktopIcon(ListView, Pt) then
//      Exit(dctDesktopIcon)
//    else
//      Exit(dctDesktopBackground);
//  end;
//
//  Result := dctDesktopBackground;
ListView := FindDesktopListView;

  if ListView <> 0 then
  begin
    // FAST PATH: If desktop icons are hidden, skip cross-process hit testing entirely
    if not IsWindowVisible(ListView) then
      Exit(dctDesktopBackground);

    if IsPointOnDesktopIcon(ListView, Pt) then
      Exit(dctDesktopIcon)
    else
      Exit(dctDesktopBackground);
  end;

  Result := dctDesktopBackground;

end;

function GetRealWindowFromPoint(const Pt: TPoint): HWND;
var
  Res: HWND;
  Buf: array[0..255] of Char;
  CurrentWnd: HWND;
  R: TRect;
begin
  Res := WindowFromPoint(Pt);

  // UIPI Fallback: If WindowFromPoint returns the shell desktop (Progman/WorkerW),
  // it could be that UIPI blocked a non-elevated process from identifying an elevated window.
  // We fall back to walking the Z-order to find the true topmost window. [1.4, 1.6]
  if Res <> 0 then
  begin
    if (GetClassName(Res, Buf, Length(Buf)) > 0) and
       ((StrIComp(Buf, 'Progman') = 0) or (StrIComp(Buf, 'WorkerW') = 0)) then
    begin
      CurrentWnd := GetTopWindow(0); // Top of the Z-order
      while CurrentWnd <> 0 do
      begin
        if IsWindowVisible(CurrentWnd) then
        begin
          GetWindowRect(CurrentWnd, R);
          if PtInRect(R, Pt) then
          begin
            // Check if the topmost window at this point isn't the desktop itself
            if GetClassName(CurrentWnd, Buf, Length(Buf)) > 0 then
            begin
              if (StrIComp(Buf, 'Progman') <> 0) and (StrIComp(Buf, 'WorkerW') <> 0) then
                Exit(CurrentWnd); // Found an elevated or other top-level window!
            end;
            Exit(Res); // It really is the desktop
          end;
        end;
        CurrentWnd := GetWindow(CurrentWnd, GW_HWNDNEXT);
      end;
    end;
  end;

  Result := Res;
end;

end.
