unit actionsHandler;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics,
  Controls, Forms, Dialogs, ExtCtrls, ShellApi, Menus, {$IFDEF VER200}Registry{$ELSE}Win.Registry{$ENDIF},
  VirtualDesktopManager, MultiMon, Generics.Collections;

type
  THotActionProc = reference to procedure(const ActionName: string);

  THotActionDefinition = record
    Name: string;
    Proc: THotActionProc;
//    constructor Create(const AName: string; AProc: THotActionProc);
  end;

  procedure actAllWindows(const ActionName: string);
  procedure actShowDesktop(const ActionName: string);
  procedure actActionCenter(const ActionName: string);
  procedure actHotkeyAction(const HotkeySequence: string);
  procedure actCustomCommand(const Index: Integer);
  procedure actToggleOtherWindows(const ActionName: string);
  procedure actRunScreenSaver(const ActionName: string);
  procedure actTurnMonitorOff(const ActionName: string);
  procedure actInvokeStartMenu(const ActionName: string);

  // public helpers
  function IsDesktopShown: Boolean;
  procedure SetDesktopShowState(AShow: Boolean);

implementation

uses
  Main, hotkeyhelper, functions, frmAdvanced, frmAppsList, Winapi.ActiveX;

const
  CLSID_ImmersiveShell: TGUID   = '{C2F03A33-21F5-47FA-B4BB-156362A2F239}';
  IID_IServiceProvider: TGUID   = '{6D5140C1-7436-11CE-8034-00AA006009FA}';
  SID_AllUpView: TGUID = '{3826629A-4771-4C5E-BA99-282D9A8CFB40}';
  IID_IAllUpView: TGUID = '{E053969D-E07D-482D-AE3B-17D1F01BF1AD}';
const
  RPC_C_AUTHN_LEVEL_DEFAULT = 0;
  RPC_C_IMP_LEVEL_IMPERSONATE = 3;
  RPC_C_AUTHN_WINNT = 10;
  RPC_C_AUTHZ_NONE = 0;
  EOAC_NONE = 0;
type
  IAllUpView = interface(IUnknown)
     ['{E053969D-E07D-482D-AE3B-17D1F01BF1AD}']
     // Re-verified: Explorer uses only 2 args + this
     // Arg 1: Monitor Handle
     // Arg 2: Boolean (Visibility/Toggle)
     function Toggle(hMonitor: HMONITOR; bToggle: BOOL): HRESULT; stdcall;
  end;
const
  { Private Shell_TrayWnd Messages }
  WM_TRAY_RAISEDESKTOP    = $0579;
  WM_TRAY_ISDESKTOPRAISED = $05C6;
  WM_TRAY_SHAKE_TRIGGER      = $04F2;
  WM_TRAY_SHAKE_QUERY        = $04F3;
  WM_TRAY_MINIMIZEALL_DONE   = $0564;

  { RaiseDesktop wParam Values }
  TRAY_SHOWDESKTOP    = 3; // Show Desktop + Save window positions
  TRAY_RESTOREDESKTOP = 2; // Restore previous window positions

function CoAllowSetForegroundWindow(pUnk: IUnknown; lpvReserved: Pointer): HResult; stdcall;
  external 'ole32.dll';

function IsKeyDown(VK: Integer): Boolean;
begin
  Result := (GetAsyncKeyState(VK) and $8000) <> 0;
end;

function AnyModifierPressed: Boolean;
begin
  Result :=
    IsKeyDown(VK_SHIFT) or
    IsKeyDown(VK_CONTROL) or
    IsKeyDown(VK_MENU) or   // Alt
    IsKeyDown(VK_LWIN) or
    IsKeyDown(VK_RWIN);
end;

procedure ShowTaskView; // funciona !!!!
var
 pSP: IServiceProvider;
 pAllUpView: IAllUpView;
 hr: HRESULT;
begin
 // 1. Initialize COM with STA
 hr := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
 if Failed(hr) then Exit;

 try
   // 2. IMPORTANT: Set COM security to allow Impersonation
   // This is often why standalone apps get 80070005
   CoInitializeSecurity(nil, -1, nil, nil,
     RPC_C_AUTHN_LEVEL_DEFAULT,
     RPC_C_IMP_LEVEL_IMPERSONATE,
     nil, EOAC_NONE, nil);

   if Succeeded(CoCreateInstance(CLSID_ImmersiveShell, nil, CLSCTX_LOCAL_SERVER, IServiceProvider, pSP)) then
   begin
     // 3. Tell the shell we are allowed to set foreground
     // (Requires passing the interface or nil to allow the next call)
     CoAllowSetForegroundWindow(pSP, nil);

     if Succeeded(pSP.QueryService(SID_AllUpView, IID_IAllUpView, pAllUpView)) then
     begin
       // 4. Final attempt: Use a real monitor handle and ensure we are "active"
       // Try calling SetForegroundWindow on your app handle first if you have one.
       pAllUpView.Toggle(MonitorFromWindow(0, MONITOR_DEFAULTTOPRIMARY), True);
     end;
   end;
 finally
   pAllUpView := nil;
   pSP := nil;
   if hr = S_OK then CoUninitialize;
 end;
end;

function GetTrayWnd: HWND;
begin
  Result := FindWindow('Shell_TrayWnd', nil);
end;

function IsDesktopShown: Boolean;
var
  H: HWND;
begin
  H := GetTrayWnd;
  if H <> 0 then
    // Returns 1 if raised, 0 otherwise
    Result := SendMessage(H, WM_TRAY_ISDESKTOPRAISED, 0, 0) <> 0
  else
    Result := False;
end;

procedure SetDesktopShowState(AShow: Boolean);
var
  H: HWND;
  awParam: WPARAM;
begin
  H := GetTrayWnd;
  if H <> 0 then
  begin
    if AShow then
      aWParam := TRAY_SHOWDESKTOP
    else
      aWParam := TRAY_RESTOREDESKTOP;

    { PostMessage is used to avoid blocking the caller while windows minimize/restore }
    PostMessage(H, WM_TRAY_RAISEDESKTOP, aWParam, 0);
  end;
end;

procedure ToggleDesktop;
begin
  { Mimics the exact logic of the TrayShowDesktopButton click }
  SetDesktopShowState(not IsDesktopShown);
end;

function IsShakeActiveForWindow(aWnd: HWND): Boolean;
var
  H: HWND;
begin
  // msg 0x4F3 case 1267 in v_WndProc:
  //   if (lParam != 0 && lParam != *(this+65*8)) clear shake hwnd
  //   return (*(this+65*8) == 0) ? 1 : 0
  // → returns 0 when shake IS active for this hwnd
  H := GetTrayWnd;
  Result := (H <> 0) and
    (SendMessage(H, WM_TRAY_SHAKE_QUERY, 0, LPARAM(aWnd)) = 0);
end;

procedure TriggerWinHome(aWnd: HWND);
var
  H: HWND;
begin
  // msg 0x4F2 case 1266 in v_WndProc:
  //   _ShakeTriggered(this, flag=2, lParam=hwnd)
  // flag=2 marks this as a shake (vs. flag=1 for show-desktop path).
  // If hWnd == current shake root owner → restores. Else → minimizes all except hWnd.
  H := GetTrayWnd;
  if H <> 0 then
    SendMessage(H, WM_TRAY_SHAKE_TRIGGER, 0, LPARAM(aWnd));
end;

procedure actAllWindows(const ActionName: string);
var
  taskViewVisible: Boolean;
begin
//  ShowTaskView;
//  Exit;
  // Specific logic for 'All Windows' (Task View)
  taskViewVisible := ((Win32BuildNumber >= 22000) and (GetForegroundWindow = FindWindow('XamlExplorerHostIslandWindow', PChar(taskViewTitle))))
                     or ((Win32BuildNumber < 22000) and (GetForegroundWindow = FindWindow('Windows.UI.Core.CoreWindow', PChar(taskViewTitle))));

  if taskViewVisible or frmAppsList.frmAppsSwitcher.Visible then
  begin
    frmMain.Log('Task View found in foreground, let''s close it!');
    if not AnyModifierPressed then
    THotkeyInvoker.Instance.InvokeHotKey('escape');

    frmAppsList.frmAppsSwitcher.Hide;
  end
  else
  begin
    //restore win+d / win+home
    if IsShakeActiveForWindow(CurrentForegroundHwnd) then
      TriggerWinHome(CurrentForegroundHwnd);
    if IsDesktopShown then
      SetDesktopShowState(False);


    SwitchToThisWindowEx(Application.Handle, True);
//    if not AnyModifierPressed then
//      THotkeyInvoker.Instance.InvokeHotKey('_win+tab')
//    else
//      ShellExecute(0, 'open', 'explorer.exe', PChar('shell:::{3080F90E-D7AD-11D9-BD98-0000947B0257}'), nil, SW_SHOWNORMAL);
    frmAppsList.frmAppsSwitcher.ShowProcessWindowsOnly := False;

  if (GetAsyncKeyState(VK_CONTROL) and $8000) <> 0 then
//  if (GetAsyncKeyState(VK_MENU) and $8000) <> 0 then Include(Result, mkAlt);
//  if (GetAsyncKeyState(VK_SHIFT) and $8000) <> 0 then Include(Result, mkShift);
    frmAppsList.frmAppsSwitcher.ShowSiblingsOf(CurrentForegroundHwnd);
    frmAppsList.frmAppsSwitcher.Show;
  end;
end;

procedure actShowDesktop(const ActionName: string);
begin
//  SwitchToThisWindowEx(Application.Handle, True);
//  THotkeyInvoker.Instance.InvokeHotKey('_win+d');
//  ToggleDesktop;
  if IsDesktopShown then
  begin
    SetDesktopShowState(False);
    Sleep(100);
    SwitchToThisWindowEx(CurrentForegroundHwnd, True);
  end
  else
    SetDesktopShowState(True);
end;

procedure actActionCenter(const ActionName: string);
begin
  THotkeyInvoker.Instance.InvokeHotKey('_win+a');
end;

procedure actHotkeyAction(const HotkeySequence: string);
begin
  SwitchToThisWindow(Application.Handle, True); // Ensure app is active for hotkey
  THotkeyInvoker.Instance.InvokeHotKey(HotkeySequence);
end;

procedure actCustomCommand(const Index: Integer);
var
  cli, arg: string;
begin
  if (Index > 0) and (Index < 4) and frmAdvSettings.chkCustom.Checked then
  begin
    // Assuming cmdcli and cmdarg are global arrays accessible here
    cli := cmdcli[Index];
    arg := cmdarg[Index];
    RunCommand(cli, arg, not frmAdvSettings.chkHidden.Checked);
  end;
end;

procedure actToggleOtherWindows(const ActionName: string);
begin
//  keybd_event(VK_LWIN, MapVirtualKey(VK_LWIN, 0), 0, 0);
//  Sleep(10);
//  keybd_event(VK_HOME, MapVirtualKey(VK_HOME, 0), 0, 0);
//  Sleep(10);
//  keybd_event(VK_HOME, MapVirtualKey(VK_HOME, 0), KEYEVENTF_KEYUP, 0);
//  Sleep(100);
//  keybd_event(VK_LWIN, MapVirtualKey(VK_LWIN, 0), KEYEVENTF_KEYUP, 0);
//  Sleep(100);
  if IsShakeActiveForWindow(CurrentForegroundHwnd) then
  begin
      TriggerWinHome(CurrentForegroundHwnd);
      Sleep(10);
      SwitchToThisWindowEx(CurrentForegroundHwnd, True);
  end
  else
    TriggerWinHome(CurrentForegroundHwnd);

end;

procedure actRunScreenSaver(const ActionName: string);
begin
  SendMessage(Application.Handle, WM_SYSCOMMAND, SC_SCREENSAVE, 0);
end;

procedure actTurnMonitorOff(const ActionName: string);
begin
  SendMessage(Application.Handle, WM_SYSCOMMAND, SC_MONITORPOWER, 2);
end;

procedure actInvokeStartMenu(const ActionName: string);
begin
  PostMessage(Application.Handle, WM_SYSCOMMAND, SC_TASKLIST, 0);
end;

end.
