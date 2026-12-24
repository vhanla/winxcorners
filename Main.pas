unit Main;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics,
  Controls, Forms, Dialogs, ExtCtrls, ShellApi, Menus, {$IFDEF VER200}Registry{$ELSE}Win.Registry{$ENDIF}, //System.Generics.Collections,
  VirtualDesktopManager, MultiMon, Generics.Collections,
  actionsHandler, settingsHelper, MouseHook
  ;

const
  WM_DPICHANGED = $02E0;

type
  THotArea = (haNone, haLeft, haTopLeft, haTop, haTopRight, haRight, haBottomRight, haBottom, haBottomLeft);
var
  GHotActions: TDictionary<string, THotActionDefinition>; // Global dictionary

type
  // to check those keys state
  TModifier = (mkCtrl, mkAlt, mkShift, mkWin);
  TModifierSet = set of TModifier;

type
  TfrmMain = class(TForm)
    PopupMenu1: TPopupMenu;
    Exit1: TMenuItem;
    mnuAutorun: TMenuItem;
    N1: TMenuItem;
    About1: TMenuItem;
    tmrDelay: TTimer;
    Advanced1: TMenuItem;
    tmFullScreen: TMenuItem;
    tmLine2: TMenuItem;
    LogWindow1: TMenuItem;
    mniEnabled: TMenuItem;
    DesktopClick1: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure Exit1Click(Sender: TObject);
    procedure About1Click(Sender: TObject);
    procedure mnuAutorunClick(Sender: TObject);
    procedure tmrDelayTimer(Sender: TObject);
    procedure Advanced1Click(Sender: TObject);
    procedure tmFullScreenClick(Sender: TObject);
    procedure LogWindow1Click(Sender: TObject);
    procedure mniEnabledClick(Sender: TObject);
    procedure DesktopClick1Click(Sender: TObject);
  private
    { Private declarations }
    iconData: TNotifyIconData;
    SystrayIcon: TIcon;
    OnHotSpot: Boolean;
    hotActionStr: string;
    hotActionDelay: Integer;
    hotActionDelayCounter: Integer;
    FRegisteredSessionNotification: Boolean;

    procedure Iconito(var Msg: TMessage); message WM_USER + 1;
    procedure HotAction(hAction: string);
    procedure AutoStartState;
    procedure RegAutoStart(registerasrun: boolean = true);
    procedure WMDpiChanged(var Message: TMessage); message WM_DPICHANGED;
    procedure RegisterRawInput;
    procedure ProcessRawInput(var Message: TMessage);
  protected
    procedure WndProc(var Msg: TMessage); override;
    procedure HotSpotAction(MPos: TPoint);

    procedure CurrentDesktopChanged(Sender: TObject; OldDesktop, NewDesktop: TVirtualDesktop);
    procedure CurrentDesktopChangedW11(Sender: TObject; OldDesktop, NewDesktop: TVirtualDesktopW11);

  private
    procedure MouseDesktopClicked(Sender: TObject);
    procedure MouseTaskbarClicked(Sender: TObject);
  public
    { Public declarations }
    procedure CreateParams(var Params: TCreateParams); override;
    procedure UpdateTrayIcon(grayed: boolean = False; recreate: Boolean = False);
    procedure Log(const Msg: string; StrictLog: Boolean = False);
    function GetTaskViewTitleFromMUI: string;

    procedure RegisterHotActions; // Method to register all built-in actions
    procedure UnregisterHotActions;
  end;

var
  frmMain: TfrmMain;
  CurrentForegroundHwnd: HWND;
  wmTaskbarRestartMsg: Cardinal;
  taskViewTitle: string;
  Settings: TAppSettings;
  Hook: TMouseHook;

implementation

uses
  functions, frmSettings, osdgui, frmAdvanced, Types, hotkeyhelper, frmLoggingWindow, XCombobox;
{$R *.dfm}

function GetCurrentModifiers: TModifierSet;
begin
  Result := [];
  if (GetAsyncKeyState(VK_CONTROL) and $8000) <> 0 then Include(Result, mkCtrl);
  if (GetAsyncKeyState(VK_MENU) and $8000) <> 0 then Include(Result, mkAlt);
  if (GetAsyncKeyState(VK_SHIFT) and $8000) <> 0 then Include(Result, mkShift);
  if ((GetAsyncKeyState(VK_LWIN) and $8000) <> 0) or
     ((GetAsyncKeyState(VK_RWIN) and $8000) <> 0) then
    Include(Result, mkWin);
end;

function GetRequiredModifiers(ACombo: TXCombobox): TModifierSet;
begin
  Result := [];
  if ACombo.ShowCtrlKey then Include(Result, mkCtrl);
  if ACombo.ShowAltKey then Include(Result, mkAlt);
  if ACombo.ShowShiftKey then Include(Result, mkShift);
  if ACombo.ShowWinKey then Include(Result, mkWin);
end;

function MatchModifiers(ACombo: TXCombobox; Strict: Boolean): Boolean;
var
  Required, Current: TModifierSet;
begin
  Required := GetRequiredModifiers(ACombo);
  Current := GetCurrentModifiers;

  if Strict then
    Result := (Current = Required) // exact match
  else
    Result := Required <= Current; // subset: all required keys are pressed
end;

procedure TfrmMain.Exit1Click(Sender: TObject);
begin
  frmTrayPopup.fCloseAllowed := True;
  Close;
end;

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  if not isWindows10 then
  begin
    MessageDlg('Error. You need Windows 10 build 10240 or newer', mtError, [mbOK], 0);
    Application.Terminate;
  end;

  // Initialize our global dictionary in order to handle actions
  GHotActions := TDictionary<string, THotActionDefinition>.Create;
  RegisterHotActions;

  RegisterRawInput;

  SetPriorityClass(GetCurrentProcess, ABOVE_NORMAL_PRIORITY_CLASS); // make it a little bit responsive

  taskViewTitle := GetTaskViewTitleFromMUI;

  wmTaskbarRestartMsg := RegisterWindowMessage('TaskbarCreated');

  UpdateTrayIcon();


  FormStyle := fsStayOnTop;
  AutoStartState;

  if Win32MajorVersion > 10 then
  begin
    if Win32BuildNumber >= 22000 then
      DesktopManagerW11.OnCurrentDesktopChanged := CurrentDesktopChangedW11
    else
      DesktopManager.OnCurrentDesktopChanged := CurrentDesktopChanged;
  end;

  if not SystemUsesLightTheme then
  begin
    AllowDarkModeForWindow(Handle, True);
    AllowDarkModeForApp(True);
    SetPreferredAppMode(1);
    DarkMode;
  end;

  Settings := TAppSettings.Create;
  LoadSettings(Settings);


end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  Settings.Free;

  UnregisterHotActions;
  GHotActions.Free;
  GHotActions := nil;

  if iconData.Wnd <> 0 then
    Shell_NotifyIcon(NIM_DELETE, @iconData);

  SystrayIcon.Free;
end;

function TfrmMain.GetTaskViewTitleFromMUI: string;
const
  TASKVIEWID = 900; // this one is located in the explorer.exe.mui strings
var
  lLocale: string;
  lWindowsPath: string;
begin
  Result := 'Task View'; // en-US default title
  lLocale := GetPreferredUILanguages;
  lWindowsPath := GetWindowsPath;
  Result := LoadMUIString(lWindowsPath + '\' + lLocale + '\explorer.exe.mui', TASKVIEWID);
end;

procedure TfrmMain.HotAction(hAction: string);
var
  actionDef: THotActionDefinition;
  name: array[0..255] of Char;
  namesz: Integer;
  taskViewVisible: Boolean;



begin
  if frmTrayPopup.tempDisabled then
    Exit;

  if ((Win32BuildNumber >= 22000) and (GetForegroundWindow = FindWindow('XamlExplorerHostIslandWindow', PChar(taskViewTitle))))
  or ((Win32BuildNumber < 22000) and (GetForegroundWindow = FindWindow('Windows.UI.Core.CoreWindow', PChar(taskViewTitle)))) then
    taskViewVisible := True
  else
    taskViewVisible := False;

  if frmAdvSettings.chkFullScreen.Checked then
  begin
    if DetectFullScreen3D or DetectFullScreenApp then
    begin
      Log('Full Screen hot action blocked');
      if not taskViewVisible then
        Exit;
    end;
  end;

  if frmLogWindow.Visible then
  begin
    Log('HotAction event.');

    namesz := GetWindowTextLength(GetForegroundWindow); ///!!!!!!!!!!!!
    if namesz > 0 then
    begin
      GetWindowText(GetForegroundWindow, name, namesz + 1);
      Log('Current Window: ' + name);
    end;
  end;

  if Assigned(GHotActions) and GHotActions.TryGetValue(hAction, actionDef) and Assigned(actionDef.Proc) then
  begin
    try
      if frmLogWindow.Visible then
        Log('Execution action: ' + hAction);
      actionDef.Proc(hAction); // Execute the associated procedure
    except
      on E: Exception do
      begin
        Log('Error executing action "' + hAction + '": ' + E.Message);
        // showmessage? maybe too annoying
      end;
    end;
  end
  else
  begin
    // no actions Log ?
  end;

  Exit;

  //customaction
      begin
        if frmAdvSettings.chkCustom.Checked then
        begin
          RunCommand(cmdcli[3], cmdarg[3], not frmAdvSettings.chkHidden.Checked);
        end;
      end;

end;

procedure TfrmMain.HotSpotAction(MPos: TPoint);
const
  HOTAREA = 10;
var
  Monitor: TMonitor;
  lMonitor: HMONITOR;
  MonitorInfo: TMonitorInfo;
  Screen1: TRect;
  I: Integer;
  HotActionDelayEnabled: Boolean;

  function GetHotArea: THotArea;
  begin
    Result := haNone;
    if (MPos.X >= Screen1.Left) and (MPos.X < Screen1.Left + HOTAREA)
      and (MPos.Y >= Screen1.Top) and (MPos.Y < Screen1.Top + HOTAREA) then
        Result := haTopLeft
    else if (MPos.X > Screen1.Right - HotArea) and (MPos.X <= Screen1.Right - 1)
      and (MPos.Y >= Screen1.Top) and (MPos.Y < Screen1.Top + HotArea) then
        Result := haTopRight
    else if (MPos.X >= Screen1.Left) and (MPos.X < Screen1.Left + HotArea)
      and (MPos.Y <= Screen1.Bottom - 1) and (MPos.Y > Screen1.Bottom - HotArea) then
        Result := haBottomLeft
    else if (MPos.X <= Screen1.Right - 1) and (MPos.X > Screen1.Right - HotArea)
      and (MPos.Y <= Screen1.Bottom - 1) and (MPos.Y > Screen1.Bottom - HotArea) then
        Result := haBottomRight;
  end;

  procedure ApplyCorner(ACombo: TXCombobox; ACornerDelayChecked,
    ACornerDelayEnabled: Boolean; ADelayIndex, ALeft, ATop: Integer);
  begin
    if not MatchModifiers(ACombo, False) then Exit;
    hotActionStr := ACombo.Caption;
    HotActionDelayEnabled := frmAdvSettings.chkDelayGlobal.Checked or ACornerDelayChecked;
    if ACornerDelayEnabled then
      hotActionDelay := ADelayIndex + 1;
    frmOSD.Left := ALeft;
    frmOSD.Top := ATop;
  end;
begin
  HotActionDelayEnabled := False;
  lMonitor := MonitorFromPoint(MPos, MONITOR_DEFAULTTONEAREST);
  Monitor := nil;
  for I := 0 to Screen.MonitorCount - 1 do
  begin
    if Screen.Monitors[I].Handle = lMonitor then
    begin
      Monitor := Screen.Monitors[I];
      Break;
    end;
  end;

  if Monitor = nil then
    Exit;


  Screen1 := Monitor.BoundsRect; //Screen.Monitors[I].BoundsRect;
  hotActionStr := '-- nothing --'; // by default do nothing
  hotActionDelay := frmAdvSettings.cbValDelayGlobal.ItemIndex + 1; // start from 1 loop, since 0 would be disabled
  case GetHotArea() of
    haTopLeft:
      ApplyCorner(frmTrayPopup.XCombobox1,
        frmAdvSettings.chkDelayTopLeft.Checked, frmAdvSettings.chkDelayTopLeft.Enabled,
        frmAdvSettings.cbValDelayTopLeft.ItemIndex, Screen1.Left, Screen1.Top);
    haTopRight:
      ApplyCorner(frmTrayPopup.XCombobox2,
        frmAdvSettings.chkDelayTopRight.Checked, frmAdvSettings.chkDelayTopRight.Enabled,
        frmAdvSettings.cbValDelayTopRight.ItemIndex, Screen1.Right - frmOSD.Width, Screen1.Top);
    haBottomLeft:
      ApplyCorner(frmTrayPopup.XCombobox3,
        frmAdvSettings.chkDelayBotLeft.Checked, frmAdvSettings.chkDelayBotLeft.Enabled,
        frmAdvSettings.cbValDelayBotLeft.ItemIndex, Screen1.Left, Screen1.Bottom - frmOSD.Height);
    haBottomRight:
      ApplyCorner(frmTrayPopup.XCombobox4,
        frmAdvSettings.chkDelayBotRight.Checked, frmAdvSettings.chkDelayBotRight.Enabled,
        frmAdvSettings.cbValDelayBotRight.ItemIndex, Screen1.Right - frmOSD.Width, Screen1.Bottom - frmOSD.Height);
    else
    begin
      OnHotSpot := False;
      frmOSD.Hide;
      Exit; // not in hot area
    end;
  end;

  if not OnHotSpot then
  begin
    OnHotSpot := True;
    if Trim(hotActionStr) = '' then Exit;
//    if not frmTrayPopup.EsSwitch1.Checked then Exit;
    if not mniEnabled.Checked then Exit;

    { TODO : If All Windows switcher, allow mouse dragging, otherwise not, need improvement }
    if hotActionStr <> 'All Windows' then
      if (GetKeyState(VK_LBUTTON) < 0)
        or (GetKeyState(VK_MBUTTON) < 0)
        or (GetKeyState(VK_RBUTTON) < 0)
        then
          Exit;




    // let's stop if -- nothing -- is to be done
    if hotActionStr = '-- nothing --' then
      Exit;

    CurrentForegroundHwnd := GetForegroundWindow;

    if HotActionDelayEnabled then
      begin
        hotActionDelayCounter := 0;
        tmrDelay.Enabled := True;
        if frmAdvSettings.chkShowCount.Checked then
        begin
          frmOSD.DrawBubble(IntToStr(hotActionDelay - hotActionDelayCounter));
          if frmAdvSettings.chkFullScreen.Checked then
          begin
            if not DetectFullScreenApp then
              frmOSD.Show;
          end
          else
            frmOSD.Show;
        end;
      end
      else
        HotAction(hotActionStr);
    end;

end;

procedure TfrmMain.Iconito(var Msg: TMessage);
var
  coord: TPoint;
begin
  if Msg.LParam = WM_RBUTTONUP then
  begin
    GetCursorPos(coord);
    frmTrayPopup.tmrFormFocus.Enabled := False; // this will fix twice clicks on popup menu if form2 is visble
    frmTrayPopup.Close;
    SetForegroundWindow(Handle); // Important as Windows explicitly asks to popup a menu by having the form focused, otherwise it will show but if not clicked remains visible
    PopupMenu1.Popup(coord.X, coord.Y);
    PostMessage(Handle, WM_NULL, 0, 0);
  end
  else if Msg.LParam = WM_LBUTTONUP then
  begin
//    if not IsWindowVisible(frmTrayPopup.Handle) then
//      frmTrayPopup.Show
//    else
//      frmTrayPopup.Close
    if frmTrayPopup.Visible and (frmTrayPopup.fAnimationProgress = 1.0) then
      frmTrayPopup.HideFormAnimated
    else if not frmTrayPopup.Visible and (frmTrayPopup.fAnimationProgress = 0.0) then
      frmTrayPopup.ShowFormAnimated
    else // Reverse Animation
    begin
      frmTrayPopup.fIsShowing := not frmTrayPopup.fIsShowing;
      frmTrayPopup.tmrAnimate.Enabled := True;
    end;


  end;


end;

procedure TfrmMain.Log(const Msg: string; StrictLog: Boolean = False);
var
  TimeStamp: string;
begin
  if not Assigned(frmLogWindow) then Exit;

  if StrictLog then
  begin
     if not frmLogWindow.Visible or not frmLogWindow.chkMonMouse.Checked then
      Exit;
  end;

  if frmLogWindow.Visible then
  begin
    TimeStamp := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now);

    if frmLogWindow.Memo1.Lines.Count > 500 then
      frmLogWindow.Memo1.Lines.Clear;

    frmLogWindow.Memo1.Lines.Add(Format('[%s] %s', [TimeStamp, Msg]));
  end;
end;

procedure TfrmMain.LogWindow1Click(Sender: TObject);
begin
  frmLogWindow.Show;
end;

procedure TfrmMain.ProcessRawInput(var Message: TMessage);
var
  DataSize: UINT;
  lRawInput: Pointer;
  lRaw: ^RAWINPUT;
  Header: RAWINPUTHEADER;
  Mouse: RAWMOUSE;

  Cur: THandle;
  MPos: TPoint;

begin
  if GetRawInputData(HRAWINPUT(Message.lParam), RID_INPUT, nil, DataSize, SizeOf(Header)) = 0 then
  begin
    GetMem(lRawInput, DataSize);
    try
      if GetRawInputData(HRAWINPUT(Message.LParam), RID_INPUT, lRawInput, DataSize, SizeOf(Header)) <> UINT(-1) then
      begin
        lRaw := lRawInput;
        if lRaw^.Header.dwType = RIM_TYPEMOUSE then
        begin
          Mouse := lRaw^.mouse;

          Cur := 0;
          try
            if not Windows.GetCursorPos(MPos) then
              MPos := Point(120, 120);
            Cur := GetForegroundWindow; // it will likely fail on windows locked (Win+L)
            Log(Format('Current Foreground: %d', [Cur]), True);
          except
            Cur := 0;
          end;

          if Cur <> 0 then
          begin
            HotSpotAction(MPos);
          end;

          if Assigned(frmLogWindow) and frmLogWindow.Visible and frmLogWindow.chkMonMouse.Checked then
            Log(Format('X:%d, Y:%d',[MPos.X, MPos.Y]));

//          frmLogWindow.Memo1.Lines.Add(Format('Mouse Delta: X=%d, Y=%d', [Mouse.lLastX, Mouse.lLastY]));
        end;

      end;
    finally
      FreeMem(lRawInput);
    end;
  end;
end;

procedure TfrmMain.RegAutoStart(registerasrun: boolean);
var
  reg: TRegistry;
begin
  reg := TRegistry.Create;
  try
    reg.RootKey := HKEY_CURRENT_USER;
    reg.OpenKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Run', False);
    try
      if not registerasrun then
        reg.DeleteValue('WinXCorners')
      else
        reg.WriteString('WinXCorners', ParamStr(0));
    except
    end;
    reg.CloseKey;
  finally
    reg.Free;
  end;
end;

procedure TfrmMain.RegisterHotActions;
var
  actionDef: THotActionDefinition;
begin
  if Assigned(GHotActions) then
    GHotActions.Clear
  else
    Exit;

  actionDef.Name := 'All Windows';
  actionDef.Proc := actAllWindows;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := 'Desktop';
  actionDef.Proc := actShowDesktop;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := 'Screen Saver';
  actionDef.Proc := actRunScreenSaver;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := 'Monitor Off';
  actionDef.Proc := actTurnMonitorOff;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := 'Action Center';
  actionDef.Proc := actActionCenter;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := 'Start Menu';
  actionDef.Proc := actInvokeStartMenu;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := 'Hide Windows';
  actionDef.Proc := actToggleOtherWindows;
  GHotActions.Add(actionDef.Name, actionDef);

  actionDef.Name := '-- nothing --';
  actionDef.Proc := nil;
  GHotActions.Add(actionDef.Name, actionDef);
end;

procedure TfrmMain.RegisterRawInput;
var
  Rid: RAWINPUTDEVICE;
begin
  Rid.usUsagePage := HID_USAGE_PAGE_GENERIC; // Generic Desktop Controls
  Rid.usUsage := HID_USAGE_GENERIC_MOUSE; // Mouse
  Rid.dwFlags := RIDEV_INPUTSINK; // Receive input even if not focused
  Rid.hwndTarget := Handle; // Target this window

  if not RegisterRawInputDevices(@Rid, 1, SizeOf(RAWINPUTDEVICE)) then
    raise Exception.Create('Failed to register raw input.');

end;

procedure TfrmMain.tmFullScreenClick(Sender: TObject);
begin
  tmFullScreen.Checked := not tmFullScreen.Checked;
  frmAdvSettings.chkFullScreen.Checked := tmFullScreen.Checked;
  frmAdvSettings.SaveAdvancedIni;
end;

procedure TfrmMain.tmrDelayTimer(Sender: TObject);
begin
  Inc(hotActionDelayCounter);
  if hotActionDelay = hotActionDelayCounter then
  begin
    if OnHotSpot then
      HotAction(hotActionStr);
    frmOSD.Hide;
    tmrDelay.Enabled := False;
  end;
  frmOSD.DrawBubble(IntToStr(hotActionDelay - hotActionDelayCounter));
end;

procedure TfrmMain.UnregisterHotActions;
begin
  if Assigned(GHotActions) then
    GHotActions.Clear;
end;

procedure TfrmMain.UpdateTrayIcon(grayed: boolean = False; recreate: Boolean = False);
var
  toUpdate: Boolean;
  usesLightTheme: Boolean;
begin
  if SystrayIcon = nil then
    SystrayIcon := TIcon.Create;

  usesLightTheme := SystemUsesLightTheme;

  if grayed then
    if usesLightTheme then
      SystrayIcon.Handle := LoadIcon(HInstance, 'Icon_1')
    else
      SystrayIcon.Handle := LoadIcon(HInstance, 'Icon_2')
  else
    if usesLightTheme then
      SystrayIcon.Handle := LoadIcon(HInstance, 'Icon_3')
    else
      SystrayIcon.Handle := LoadIcon(HInstance, 'Icon_1');

  toUpdate := False;
  
  if (iconData.Wnd <> 0) and not recreate then
    toUpdate := True;

  with iconData do
  begin
    {$ifdef ver370}
    cbSize := iconData.SizeOf;
    {$else}
    cbSize := SizeOf(iconData);
    {$endif}
    Wnd := Handle;
    uID := 100;
    uFlags := NIF_MESSAGE + NIF_ICON + NIF_TIP;
    uCallbackMessage := WM_USER + 1;
    hIcon := SysTrayIcon.Handle;
    StrCopy(szTip, 'WinXCorners');
  end;

  if toUpdate then
    Shell_NotifyIcon(NIM_MODIFY, @iconData)
  else
    Shell_NotifyIcon(NIM_ADD, @iconData);
end;

{-$DEFINE DELPHI_STYLE_SCALING}

procedure TfrmMain.WMDpiChanged(var Message: TMessage);
{$IFDEF DELPHI_STYLE_SCALING}
  function FontHeightAtDpi(aDPI, aFontSize: integer): integer;
  var
    tmpCanvas: TCanvas;
  begin
    tmpCanvas := TCanvas.Create;
    try
      tmpCanvas.Handle := GetDC(0);
      tmpCanvas.Font.Assign(Self.Font);
      tmpCanvas.Font.PixelsPerInch := aDPI; // must be set before SIZE
      tmpCanvas.Font.Size := aFontSize;
      result := tmpCanvas.TextHeight('0');
    finally
      tmpCanvas.Free;
    end;
  end;
{$ENDIF}
begin
  inherited;
{$IFDEF DELPHI_STYLE_SCALING}
  ChangeScale(FontHeightAtDpi(LOWORD(Message.wParam), self.Font.Size), FontHeightAtDpi(self.PixelsPerInch, self.Font.Size));
{$ELSE}
  ChangeScale(LOWORD(Message.wParam), self.PixelsPerInch);
{$ENDIF}
  Self.PixelsPerInch := LOWORD(Message.WParam);
end;

procedure TfrmMain.WndProc(var Msg: TMessage);
begin
  if Msg.Msg = WM_DISPLAYCHANGE then
  begin
    Log('WM_DISPLAYCHANGE - re caching monitors info', True);
    // Refresh monitor's handles for Hot Action to work again on new monitors
    Screen.MonitorCount;
    Screen.MonitorFromWindow(0);
  end;


  if Msg.Msg = wmTaskbarRestartMsg then
  begin
    UpdateTrayIcon(False, True);
  end
  else if Msg.Msg = WM_SETTINGCHANGE then
  begin
    if Msg.WParam = WPARAM(SPI_SETFLATMENU) then // menues change coloring on light theme or dark theme
    begin
      UpdateTrayIcon();
      if not SystemUsesLightTheme then
      begin
        AllowDarkModeForWindow(Handle, True);
        AllowDarkModeForApp(True);
        SetPreferredAppMode(1);
        DarkMode;
      end
      else
      begin
        AllowDarkModeForWindow(Handle, False);
        AllowDarkModeForApp(False);
        SetPreferredAppMode(0);
        DarkMode;
      end;
    end;

  end;

  if Msg.Msg = WM_INPUT then
    ProcessRawInput(Msg);

  if Msg.Msg = WM_WTSSESSION_CHANGE then
  begin
    {TODO -oOwner -cGeneral : Improve enabling it after unlock if was manually disabled before lock}
    case Msg.WParam of
      WTS_SESSION_LOCK:
        begin
          if not frmTrayPopup.tempDisabled then
            frmTrayPopup.tempDisabled := True;
        end;
      WTS_SESSION_UNLOCK:
        begin
          frmTrayPopup.tempDisabled := False;
        end;
    end;
  end;

//  if Msg.Msg = WM_DEVICECHANGE then
//  begin
//    RegisterRawInput; // re-register to continue tracking if for some reason it stopped on multimonitor changes
//  end;

  inherited WndProc(Msg);
end;

procedure TfrmMain.About1Click(Sender: TObject);
begin
  MessageDlg('WinXCorners 1.3.2'#13#10'Author: vhanla'#13#10'https://apps.codigobit.info', mtInformation, [mbok], 0);
end;

procedure TfrmMain.Advanced1Click(Sender: TObject);
begin
  frmAdvSettings.Show;
end;

procedure TfrmMain.AutoStartState;
var
  reg: TRegistry;
begin
  reg := TRegistry.Create;
  try
    reg.RootKey := HKEY_CURRENT_USER;
    reg.OpenKeyReadOnly('SOFTWARE\Microsoft\Windows\CurrentVersion\Run');
    try
      if reg.ReadString('WinXCorners') <> '' then
        mnuAutorun.Checked := True;
    except
    end;
    reg.CloseKey;
  finally
    reg.Free;
  end;
end;

procedure TfrmMain.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.WinClassName := 'WinXCorners';
end;

procedure TfrmMain.CurrentDesktopChanged(Sender: TObject; OldDesktop,
  NewDesktop: TVirtualDesktop);
begin
  DesktopManager.MoveWindowToDesktop(Handle, NewDesktop);
end;

procedure TfrmMain.CurrentDesktopChangedW11(Sender: TObject; OldDesktop,
  NewDesktop: TVirtualDesktopW11);
begin
  DesktopManagerW11.MoveWindowToDesktop(Handle, NewDesktop);
end;

procedure TfrmMain.DesktopClick1Click(Sender: TObject);
begin
  DesktopClick1.Checked := not DesktopClick1.Checked;
  if DesktopClick1.Checked then
  begin
    if not Assigned(Hook) then
      Hook := TMouseHook.Create;
    Hook.RequireDoubleClick := False;

    Hook.OnDesktopClicked := MouseDesktopClicked;
//    Hook.OnTaskbarBlankClicked := MouseTaskbarClicked;
    Hook.Install;
  end
  else
  begin
    if Assigned(Hook) then
      Hook.Uninstall;
  end;
end;

procedure TfrmMain.mniEnabledClick(Sender: TObject);
begin
  if Assigned(frmTrayPopup) then
  begin
    mniEnabled.Checked := not mniEnabled.Checked;
    frmTrayPopup.tempDisabled := not mniEnabled.Checked;
    if frmTrayPopup.tempDisabled then
    begin
      SetAlphaColorPicture(GetAccentColor, 75, frmTrayPopup.imgScreenShape.Picture);
      UpdateTrayIcon(True);
    end
    else
    begin
      SetAlphaColorPicture(GetAccentColor, 250, frmTrayPopup.imgScreenShape.Picture);
      UpdateTrayIcon();
    end;
  end;
end;

procedure TfrmMain.mnuAutorunClick(Sender: TObject);
begin
  if mnuAutorun.Checked then
    RegAutoStart(False)
  else
    RegAutoStart;

  mnuAutorun.Checked := not mnuAutorun.Checked;
end;

procedure TfrmMain.MouseDesktopClicked(Sender: TObject);
begin
  if DetectFullScreen3D or DetectFullScreenApp then
    Exit;

  if IsDesktopShown then
  begin
    SetDesktopShowState(False);
    Sleep(100);
    SwitchToThisWindowEx(CurrentForegroundHwnd, True);
  end
  else
    SetDesktopShowState(True);

end;

procedure TfrmMain.MouseTaskbarClicked(Sender: TObject);
begin
  if IsDesktopShown then
  begin
    SetDesktopShowState(False);
    Sleep(100);
    SwitchToThisWindowEx(CurrentForegroundHwnd, True);
  end
  else
    SetDesktopShowState(True);

end;

end.

