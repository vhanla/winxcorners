unit frmSettings;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics,
  Controls, Forms, Dialogs, ExtCtrls, StdCtrls, Menus,
  XMenu, XGraphics, PNGimage, GDIPApi, GDIPObj,  XCheckbox ,XCombobox ,
  {$IFDEF VER200}Registry{$ELSE}Win.Registry{$ENDIF}, DateUtils,
  Math, jpeg,
  taskbarHelper;
const
  WM_DWMCOLORIZATIONCOLORCHANGED = 800;


type
  TfrmTrayPopup = class(TForm)
    imgScreenShape: TImage;
    Label1: TLabel;
    tmrFormFocus: TTimer;
    tmrAnimate: TTimer;
    popupAdvanced: TPopupMenu;
    mniMonitors: TMenuItem;
    mniDisabled: TMenuItem;
    mniCtrlKey: TMenuItem;
    mniShiftKey: TMenuItem;
    mniAltKey: TMenuItem;
    mniWinKey: TMenuItem;
    mniN1: TMenuItem;
    XCombobox1: TXCombobox;
    XCombobox2: TXCombobox;
    XCombobox3: TXCombobox;
    XCombobox4: TXCombobox;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure XMenuItemClick(Sender: TObject);
    procedure OnCornerOptionEnter(Sender: TObject);
    procedure OnCornerOptionLeave(Sender: TObject);
    procedure OnCornerOptionClick(Sender: TObject);
    procedure FormPaint(Sender: TObject);
    procedure OnCheckBoxClick(Sender: TObject);
    procedure tmrFormFocusTimer(Sender: TObject);
    procedure FormClick(Sender: TObject);
    procedure tmrAnimateTimer(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure popupAdvancedPopup(Sender: TObject);
    procedure mniCtrlKeyClick(Sender: TObject);
    procedure mniShiftKeyClick(Sender: TObject);
    procedure mniAltKeyClick(Sender: TObject);
    procedure mniWinKeyClick(Sender: TObject);
  private
    { Private declarations }
    CornerOption : TXCombobox;

    fShowTargetRect: TRect;
    fHideTargetRect: TRect;
    fTaskbarRect: TRect;
    fTaskbarEdge: integer;

    procedure CalculateTargetRects;
    procedure UpdateFormPositionAndAlpha;

    procedure WMSettingChange(var Message: TMessage); message WM_SETTINGCHANGE;
    procedure CloseApp(Sender: TObject);
    procedure UpdateColorization;

    procedure PopupMenuPopup(Sender: TObject);
    procedure InitCustomComponents;

//    procedure OnCornerOptionMouseUp(Sender: TObject; Button: TMouseButton;
//  Shift: TShiftState; X, Y: Integer);

  protected
    { Like private but accessible from subclasses}
    procedure WndProc(var Msg: TMessage); override;
  public
    { Public declarations }
    fCloseAllowed: Boolean;
    fAnimationProgress: Single;
    fIsShowing: Boolean;

    tempDisabled: Boolean;
    XPopupMenu: TXPopupMenu;
//    XCombo1,XCombo2,XCombo3,XCombo4: TXCombobox;
    easeT, easeB, easeC, easeD: LongInt;

    procedure ShowFormAnimated;
    procedure HideFormAnimated;

    procedure SaveINI;
    procedure LoadINI;
    procedure UpdateXCombos;
    procedure PopulateBuiltinPopupMenu;


  end;

var
  frmTrayPopup: TfrmTrayPopup;
  Shell_TrayWnd: HWND;
  Shell_TrayWndRect: TRect;
  TaskbarRect: TRect;


  function GetTickCount64: UInt64; stdcall;
    external kernel32 name 'GetTickCount64'; // 6.0
implementation

uses
  functions, main, Types, actionsHandler, Generics.Collections, settingsHelper, ShellAPI;
{$R *.dfm}


procedure TfrmTrayPopup.CalculateTargetRects;
const FORMGAP = 8;
var
  AppBarData: TAppBarData;
  traywnd: HWND;
  m: TMonitor;
  offsetX, offsetY: Integer;
begin

  // Get Taskbar Position
  AppBarData.cbSize := SizeOf(TAppBarData);
  traywnd := FindWindow('Shell_TrayWnd', nil);
  AppBarData.hWnd := traywnd;
  if SHAppBarMessage(ABM_GETTASKBARPOS, AppBarData) <> 0 then
  begin
    fTaskbarRect := AppBarData.rc;
    fTaskbarEdge := AppBarData.uEdge;
  end
  else
  begin
    // Fallback if SHAppBarMessage fails
    fTaskbarRect := Rect(0, Screen.Height - 30, Screen.Width, Screen.Height);
    fTaskbarEdge := ABE_BOTTOM;
  end;


  begin

    m := Screen.MonitorFromWindow(traywnd);
    case fTaskbarEdge of
      ABE_TOP:
        fShowTargetRect := Rect(Screen.Width - Width - FORMGAP, fTaskbarRect.Bottom + FORMGAP, Screen.Width - FORMGAP, fTaskbarRect.Bottom + FORMGAP + Height);
      ABE_BOTTOM:
        fShowTargetRect := Rect(Screen.Width - Width - FORMGAP, fTaskbarRect.Top - Height - FORMGAP, Screen.Width - FORMGAP, fTaskbarRect.Top - FORMGAP);
      ABE_LEFT:
        fShowTargetRect := Rect(fTaskbarRect.Right + FORMGAP, Screen.Height - Height - FORMGAP, fTaskbarRect.Right + FORMGAP + Width, Screen.Height - FORMGAP);
      ABE_RIGHT:
        fShowTargetRect := Rect(fTaskbarRect.Left - Width - FORMGAP, Screen.Height - Height - FORMGAP, fTaskbarRect.Left - FORMGAP, Screen.Height - FORMGAP);
    end;
    if Assigned(m) then
    begin
      offsetX := 0;
      if fShowTargetRect.Right > m.WorkareaRect.Right then
        offsetX := m.WorkareaRect.Right - fShowTargetRect.Right
      else if fShowTargetRect.Left < m.WorkareaRect.Left then
        offsetX := m.WorkareaRect.Left - fShowTargetRect.Left;

      offsetY := 0;
      if fShowTargetRect.Bottom > m.WorkareaRect.Bottom then
        offsetY := m.WorkareaRect.Bottom - fShowTargetRect.Bottom
      else if fShowTargetRect.Top < m.WorkareaRect.Top then
        offsetY := m.WorkareaRect.Top - fShowTargetRect.Top;

      if (offsetX <> 0) or (offsetY <> 0) then
        OffsetRect(fShowTargetRect, offsetX, offsetY);

    end;
  end;

  // Calculate Hide Position
  case fTaskbarEdge of
    ABE_TOP:
      fHideTargetRect := Rect(fShowTargetRect.Left, -Height, fShowTargetRect.Right, 0);
    ABE_BOTTOM:
      fHideTargetRect := Rect(fShowTargetRect.Left, Screen.Height, fShowTargetRect.Right, Screen.Height + Height);
    ABE_LEFT:
      fHideTargetRect := Rect(-Width, fShowTargetRect.Top, 0, fShowTargetRect.Bottom);
    ABE_RIGHT:
      fHideTargetRect := Rect(Screen.Width, fShowTargetRect.Top, Screen.Width + Width, fShowTargetRect.Bottom);
  end;
end;

procedure TfrmTrayPopup.CloseApp(Sender: TObject);
begin
  XPopupMenu.Hide;
  if GetForegroundWindow = FindWindow('Shell_TrayWnd',nil) then
  begin
    //start timer that will look if user  get's a different foregound
    tmrFormFocus.Enabled := True;
  end
  else
    Close;
end;

procedure TfrmTrayPopup.FormClick(Sender: TObject);
begin
  XPopupMenu.Hide;
end;

procedure TfrmTrayPopup.FormClose(Sender: TObject; var Action: TCloseAction);
begin
//  Action := caNone;
end;

procedure TfrmTrayPopup.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := fCloseAllowed;
  HideFormAnimated;
end;

procedure TfrmTrayPopup.FormCreate(Sender: TObject);
begin
//  if not SystemUsesLightTheme then
//    UseImmersiveDarkMode(Handle, True);

  EnableNCShadow(Handle);

  // initialize the custom components before using them, it will be destroyed on OnDestroy
  InitCustomComponents;

  DoubleBuffered := True;
  Color := clBlack;
  BorderStyle := bsNone;

  imgScreenShape.Stretch := True;
  // set the correct colorization settings as well as blur aero
  UpdateColorization;

  SetWindowLong(Handle, GWL_EXSTYLE, GetWindowLong(Handle, GWL_EXSTYLE) or WS_EX_TOOLWINDOW);

  Application.OnDeactivate := CloseApp;

  // Create the popup menu to select the hot corner's behavior
  XPopupMenu := TXPopupMenu.Create(nil);
  XPopupMenu.OnPopup := PopupMenuPopup;

  PopulateBuiltinPopupMenu;

  LoadINI;

  tempDisabled := False;



  // fading animation
  AlphaBlend := True;
  AlphaBlendValue := 0;

end;

procedure TfrmTrayPopup.FormDestroy(Sender: TObject);
begin
  XPopupMenu.Free;
//  XCombo1.Free;
//  XCombo2.Free;
//  XCombo3.Free;
//  XCombo4.Free;
end;

procedure TfrmTrayPopup.FormPaint(Sender: TObject);
begin
  if TaskbarAccented then
  begin
    Canvas.Brush.Handle := CreateSolidBrushWithAlpha(BlendColors(GetAccentColor, clBlack,50), 200);
  end
  else
  begin
    if SystemUsesLightTheme then
      Canvas.Brush.Handle := CreateSolidBrushWithAlpha($dddddd, 200)
    else
    begin
      if isWindows11 then
        Canvas.Brush.Handle := CreateSolidBrushWithAlpha(BlendColors($2d2d2d, clBlack,25), 200)
      else
        Canvas.Brush.Handle := CreateSolidBrushWithAlpha($222222, 200);
    end;
  end;
  Canvas.FillRect(Rect(0,0,Width,Height));
end;

procedure TfrmTrayPopup.FormShow(Sender: TObject);
var
  TaskbarRect: TRect;
begin
  FormStyle := fsNormal;
  TaskbarRect := GetTaskbarMonitorRect;
  imgScreenShape.Height := HighDpi(96);
  imgScreenShape.Width := HighDpi(Trunc((TaskbarRect.Right - TaskbarRect.Left) / (TaskbarRect.Bottom - TaskbarRect.Top) * 96));
  imgScreenShape.Left := (Width - imgScreenShape.Width) div 2;
  imgScreenShape.Top := (Height - imgScreenShape.Height) div 2;

  Label1.Left := (Self.Width - Label1.Width) div 2;
  Label1.Top := (Self.Height - Label1.Height) div 2;

  UpdateColorization;

  SwitchToThisWindow(Handle, True);

  ShowWindow(Application.Handle, SW_HIDE);
end;

procedure TfrmTrayPopup.HideFormAnimated;
begin
  fIsShowing := False;
  tmrAnimate.Enabled := True;
end;

procedure TfrmTrayPopup.InitCustomComponents;
begin
  with XCombobox1 do
  begin
    Color := GetAccentColor;
    PopupMenu := popupAdvanced;
    DisabledColor := $dddddd;
    OnClick := OnCornerOptionClick;
    ShortcutPosition := spLeft;
  end;
    with XCombobox2 do
  begin
    Color := GetAccentColor;
    PopupMenu := popupAdvanced;
    DisabledColor := $dddddd;
    OnClick := OnCornerOptionClick;
    ShortcutPosition := spLeft;
  end;
    with XCombobox3 do
  begin
    Color := GetAccentColor;
    PopupMenu := popupAdvanced;
    DisabledColor := $dddddd;
    OnClick := OnCornerOptionClick;
    ShortcutPosition := spLeft;
  end;
    with XCombobox4 do
  begin
    Color := GetAccentColor;
    PopupMenu := popupAdvanced;
    DisabledColor := $dddddd;
    OnClick := OnCornerOptionClick;
    ShortcutPosition := spLeft;
  end;

//  XCombo1 := TXCombobox.Create(Self);
//  with XCombo1 do
//  begin
//    Parent := Self;
//    Caption := 'All Windows';
//    ControlState := [];
//    Font.Name := 'Segoe UI';
////    Font.Size := 9;
//    Color := GetAccentColor;
//    DisabledColor := $dddddd;
//    Left := 14;//HighDpi(14);
//    Top := 35;//HighDpi(35);
//    Font.Name := Self.Font.Name;
//    OnClick := OnCornerOptionClick;
//    PopupMenu := popupAdvanced;
//    ShortcutPosition := spLeft;
////    OnMouseUp := OnCornerOptionMouseUp;
//  end;
//
//  XCombo2 := TXCombobox.Create(Self);
//  with XCombo2 do
//  begin
//    Parent := Self;
//    Caption := 'All Windows';
//    ControlState := [];
//    Font.Name := 'Segoe UI';
////    Font.Size := 9;
//    Color := GetAccentColor;
//    DisabledColor := $dddddd;
//    //Left := Self.Width - 167 - 14;
//    Left := Self.Width - Width - 14;// HighDpi(14);
//    Top := 35;//HighDpi(35);
//    Font.Name := Self.Font.Name;
//    OnClick := OnCornerOptionClick;
//    PopupMenu := popupAdvanced;
//    ShortcutPosition := spLeft;
//  end;
//
//  XCombo3 := TXCombobox.Create(Self);
//  with XCombo3 do
//  begin
//    Parent := Self;
//    Caption := 'All Windows';
//    ControlState := [];
//    Font.Name := 'Segoe UI';
////    Font.Size := 9;
//    Color := GetAccentColor;
//    DisabledColor := $dddddd;
//    Left := 14;//HighDpi(14);
//    Top := Self.Height - 70;//HighDpi(70);
//    Font.Name := Self.Font.Name;
//    OnClick := OnCornerOptionClick;
//    PopupMenu := popupAdvanced;
//    ShortcutPosition := spLeft;
//  end;
//
//  XCombo4 := TXCombobox.Create(Self);
//  with XCombo4 do
//  begin
//    Parent := Self;
//    Caption := 'All Windows';
//    ControlState := [];
//    Font.Name := 'Segoe UI';
////    Font.Size := 9;
//    Color := GetAccentColor;
//    DisabledColor := $dddddd;
//    //Left := Self.Width - 167 - 14;
//    Left := Self.Width - Width - 14;//HighDpi(14);
//    Top := Self.Height - 70;//HighDpi(70);
//    Font.Name := Self.Font.Name;
//    OnClick := OnCornerOptionClick;
//    PopupMenu := popupAdvanced;
//    ShortcutPosition := spLeft;
//  end;

//  XComboAsLabel := TXCombobox.Create(Self);
//  with XComboAsLabel do
//  begin
//    Parent := Self;
//    Caption := 'Hot corners enabled';
//    ControlState := [];
//    Color := GetAccentColor;
//    DisabledColor := $dddddd;
//    Enabled:= False;
//    Width := HighDpi(167);
//    Height := 31;//HighDpi(31);//44;
//    Left := XCheckbox1.Left + XCheckbox1.Width;
//    Top := Self.Height - 36;//HighDpi(36);
//    Font.Name := Self.Font.Name;
//  end;

  // Adjusting
//  XCheckbox1.Left := (frmTrayPopup.Width - (XCheckbox1.Width + XCheckbox1.LabelSpacing + XCheckbox1.LabelWidth)) div 2;

//  if (XCombo3.Top + XCombo3.Height > XComboAsLabel.Top) then
//    XCombo3.Top := XComboAsLabel.Top - XCombo3.Height;
//  if (XCombo4.Top + XCombo4.Height > XComboAsLabel.Top) then
//    XCombo4.Top := XComboAsLabel.Top - XCombo4.Height;
end;

procedure TfrmTrayPopup.LoadINI;
begin
  if Assigned(Settings) then
  try
    XCombobox1.Caption := Settings.TopLeft;
    XCombobox2.Caption := Settings.TopRight;
    XCombobox3.Caption := Settings.BotLeft;
    XCombobox4.Caption := Settings.BotRight;
  finally

  end;
end;

procedure TfrmTrayPopup.mniAltKeyClick(Sender: TObject);
begin
  if popupAdvanced.PopupComponent is TXCombobox then
  begin
    mniAltKey.Checked := not mniAltKey.Checked;
    TXCombobox(popupAdvanced.PopupComponent).ShowAltKey := mniAltKey.Checked;
  end;
end;

procedure TfrmTrayPopup.mniCtrlKeyClick(Sender: TObject);
begin
//  if Assigned(CornerOption) then
//  begin
//    mniCtrlKey.Checked := not mniCtrlKey.Checked;
//    CornerOption.ShowCtrlKey := mniCtrlKey.Checked;
//  end;
  if popupAdvanced.PopupComponent is TXCombobox then
  begin
    mniCtrlKey.Checked := not mniCtrlKey.Checked;
    TXCombobox(popupAdvanced.PopupComponent).ShowCtrlKey := mniCtrlKey.Checked;
  end;
end;

procedure TfrmTrayPopup.mniShiftKeyClick(Sender: TObject);
begin
  if popupAdvanced.PopupComponent is TXCombobox then
  begin
    mniShiftKey.Checked := not mniShiftKey.Checked;
    TXCombobox(popupAdvanced.PopupComponent).ShowShiftKey := mniShiftKey.Checked;
  end;
end;

procedure TfrmTrayPopup.OnCheckBoxClick(Sender: TObject);
begin
//  if (Sender is TXCheckbox) then
//  begin
//    if (Sender = XCheckbox1) then
//    begin
//      tempDisabled := not TXCheckbox(Sender).Checked;
//      if tempDisabled then
//      begin
////        XComboAsLabel.Caption := 'Temporary disabled';
//        XCheckbox1.Caption := 'Temporary disabled';
//        SetAlphaColorPicture(GetAccentColor, 75, imgScreenShape.Picture);
//        //update trayicon
//        frmMain.UpdateTrayIcon(True);
//      end
//      else
//      begin
////        XComboAsLabel.Caption := 'Hot corners enabled';
//        XCheckbox1.Caption := 'Hot corners enabled';
//        SetAlphaColorPicture(GetAccentColor, 250, imgScreenShape.Picture);
//        frmMain.UpdateTrayIcon();
//      end;
//
//    end;
//
//  end;

end;

procedure TfrmTrayPopup.OnCornerOptionClick(Sender: TObject);
//const
//  MENUHEIGHT = 44; //* 5; //6 - 1 items each 44 in height
//var
//  x,y: Integer;
//  totalMenuHeight: Integer;
//begin
//  if sender is TXCombobox then
//  begin
//    totalMenuHeight := XPopupMenu.Items.VisibleCount * MENUHEIGHT;
//    x := Self.Left + (Sender as TXCombobox).Left;
//    //y := Self.Top + TXCombobox(Sender).Top - 110;
//
//    if TXCombobox(Sender).Top < 100 then
//    begin
//      y := Self.Top + TXCombobox(Sender).Top - 11;
//    end
//    else
//    begin
//      y := Self.Top + TXCombobox(Sender).Top - totalMenuHeight - 4;
//    end;
////      y := HighDpi(y);
//    CornerOption := TXCombobox(Sender);
//    XPopupMenu.Popup(x-1, y);
//  end;
var
  Combo: TXCombobox;
  PopupPoint: TPoint;
begin
  if Sender is TXCombobox then
  begin
    Combo := Sender as TXCombobox;
    CornerOption := Combo; // Keep track of which combo was clicked

    PopupPoint := Combo.ClientToScreen(Point(0, Combo.Height));

    XPopupMenu.Popup(PopupPoint.X, PopupPoint.Y, Combo.Width);
//    XPopupMenu.Popup(0, 0, Combo.Width, Combo);
  end;


end;

procedure TfrmTrayPopup.OnCornerOptionEnter(Sender: TObject);
begin
  if Sender is TLabel then
    TLabel(Sender).Transparent := False;
end;

procedure TfrmTrayPopup.OnCornerOptionLeave(Sender: TObject);
begin
  if Sender is TLabel then
    TLabel(Sender).Transparent := True;
end;

//procedure TfrmTrayPopup.OnCornerOptionMouseUp(Sender: TObject;
//  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
//var
//  relPos: TPoint;
//begin
//  if Button = mbRight then
//  begin
//    CornerOption := Sender as TXCombobox;
//
//    relPos := ClientToScreen(Point(X, Y));
//    popupAdvanced.Popup(relPos.X, relPos.Y);
//  end;
//end;

procedure TfrmTrayPopup.PopulateBuiltinPopupMenu;
var
  actionEnumerator: TDictionary<string, THotActionDefinition>.TPairEnumerator;
  actionPair: TPair<string, THotActionDefinition>;
  menuItem: TXMenuItem;
  separatorAdded: Boolean;
begin
  if not Assigned(XPopupMenu) then Exit;
  if not Assigned(GHotActions) then Exit;

  XPopupMenu.Items.Clear;
  separatorAdded := False;

  actionEnumerator := GHotActions.GetEnumerator;
  try
    while actionEnumerator.MoveNext do
    begin
      actionPair := actionEnumerator.Current;

      if (not separatorAdded) and (Pos('Custom', actionPair.Key) > 0 ) then
      begin
        menuItem := XPopupMenu.Items.Add;
        menuItem.Name := 'Sep_CustomCmds';
        menuItem.Text := ''; // empty for separator
        menuItem.OnClick := nil;
        separatorAdded := True;
      end;
      
      menuItem := XPopupMenu.Items.Add;
      menuItem.Name := 'MI_' + StringReplace(actionPair.Key, ' ', '_', [rfReplaceAll]); // sanitize name
      menuItem.Text := actionPair.Key;
      menuItem.OnClick := XMenuItemClick;
    end;
    
  finally
    actionEnumerator.Free; // since D.2009 doesn't support for..in this has to be done manually
  end;

end;

procedure TfrmTrayPopup.popupAdvancedPopup(Sender: TObject);
var
  Combo: TXCombobox;
begin
  if popupAdvanced.PopupComponent is TXCombobox then
  begin
    Combo := TXComboBox(popupAdvanced.PopupComponent);
  // update the current combobox shortcut keys
    mniCtrlKey.Checked := Combo.ShowCtrlKey;
    mniWinKey.Checked := Combo.ShowWinKey;
    mniAltKey.Checked := Combo.ShowAltKey;
    mniShiftKey.Checked := Combo.ShowShiftKey;
  end;
end;

procedure TfrmTrayPopup.PopupMenuPopup(Sender: TObject);
begin

end;



procedure TfrmTrayPopup.SaveINI;
begin
  if Assigned(Settings) then
  try
    Settings.TopLeft := XCombobox1.Caption;
    Settings.TopRight := XCombobox2.Caption;
    Settings.BotLeft := XCombobox3.Caption;
    Settings.BotRight := XCombobox4.Caption;
  finally
    SaveSettings(Settings);
  end;
end;

procedure TfrmTrayPopup.ShowFormAnimated;
begin
  CalculateTargetRects;
  fIsShowing := True;
  AlphaBlend := True;
  UpdateFormPositionAndAlpha;
  Show;
  tmrAnimate.Enabled := True;
end;

//function Clamp(const Value, MinValue, MaxValue: Integer): Integer;
//begin
//  if Value < MinValue then
//    Result := MinValue
//  else if Value > MaxValue then
//    Result := MaxValue
//  else
//    Result := Value;
//end;

//first timer set as enabled by default (======??????))))
procedure TfrmTrayPopup.tmrFormFocusTimer(Sender: TObject);
begin
  if GetForegroundWindow = frmTrayPopup.Handle then
  begin
    tmrFormFocus.Enabled := False;
  end;

  if (GetForegroundWindow <> FindWindow('Shell_TrayWnd',nil))
  and (GetForegroundWindow <> frmTrayPopup.Handle) then
  begin
    tmrFormFocus.Enabled := False;
    Close;
  end;

end;


procedure TfrmTrayPopup.tmrAnimateTimer(Sender: TObject);
const
  AnimationStep = 0.09;
begin
  if fIsShowing then
  begin
    fAnimationProgress := fAnimationProgress + AnimationStep;
    if fAnimationProgress >= 1.0 then
    begin
      fAnimationProgress := 1.0;
      tmrAnimate.Enabled := False;
      FormStyle := fsStayOnTop;
      SetForegroundWindow(Handle);
    end;
  end
  else
  begin
    fAnimationProgress := fAnimationProgress - AnimationStep;
    if fAnimationProgress <= 0.0 then
    begin
      fAnimationProgress := 0.0;
      tmrAnimate.Enabled := False;
      if fCloseAllowed then
        Close
      else
      Hide;
      FormStyle := fsNormal;
    end;
  end;

  UpdateFormPositionAndAlpha;
end;

procedure TfrmTrayPopup.UpdateColorization;
begin
  if TaskbarTranslucent then
    EnableBlur(Handle)
  else
    EnableBlur(Handle, False);
  // force window to repaint
  FormPaint(imgScreenShape);

  // update checkbox color
//  XCheckbox1.Color := GetAccentColor;
  // update scrren
  if tempDisabled then
    SetAlphaColorPicture(GetAccentColor, 75, imgScreenShape.Picture)
  else
    SetAlphaColorPicture(GetAccentColor, 250, imgScreenShape.Picture);
end;

procedure TfrmTrayPopup.UpdateFormPositionAndAlpha;
var
  EasedProgress: Single;
begin
  // Simple Ease-Out Easing Function
  EasedProgress := 1 - Power(1 - fAnimationProgress, 3);

  Left := Round(fHideTargetRect.Left + (fShowTargetRect.Left - fHideTargetRect.Left) * EasedProgress);
  Top := Round(fHideTargetRect.Top + (fShowTargetRect.Top - fHideTargetRect.Top) * EasedProgress);

  AlphaBlendValue := Round(255 * EasedProgress);
end;

// It will update values
procedure TfrmTrayPopup.UpdateXCombos;
begin
  if not XPopupMenu.Items[6].Visible
  then
  begin
    if XCombobox1.Caption = 'Custom Command 1' then XCombobox1.Caption := '';
    if XCombobox2.Caption = 'Custom Command 1' then XCombobox2.Caption := '';
    if XCombobox3.Caption = 'Custom Command 1' then XCombobox3.Caption := '';
    if XCombobox4.Caption = 'Custom Command 1' then XCombobox4.Caption := '';

    if XCombobox1.Caption = 'Custom Command 2' then XCombobox1.Caption := '';
    if XCombobox2.Caption = 'Custom Command 2' then XCombobox2.Caption := '';
    if XCombobox3.Caption = 'Custom Command 2' then XCombobox3.Caption := '';
    if XCombobox4.Caption = 'Custom Command 2' then XCombobox4.Caption := '';

    if XCombobox1.Caption = 'Custom Command 3' then XCombobox1.Caption := '';
    if XCombobox2.Caption = 'Custom Command 3' then XCombobox2.Caption := '';
    if XCombobox3.Caption = 'Custom Command 3' then XCombobox3.Caption := '';
    if XCombobox4.Caption = 'Custom Command 3' then XCombobox4.Caption := '';

    if XCombobox1.Caption = 'Custom Command 4' then XCombobox1.Caption := '';
    if XCombobox2.Caption = 'Custom Command 4' then XCombobox2.Caption := '';
    if XCombobox3.Caption = 'Custom Command 4' then XCombobox3.Caption := '';
    if XCombobox4.Caption = 'Custom Command 4' then XCombobox4.Caption := '';

  end;
end;

procedure TfrmTrayPopup.WMSettingChange(var Message: TMessage);
begin
  inherited;

  if (Message.WParam = SPI_SETWORKAREA) and (Self.Visible) and (fAnimationProgress = 1.0) then
  begin
    CalculateTargetRects;
    Self.BoundsRect := fShowTargetRect;
  end;
end;

procedure TfrmTrayPopup.WndProc(var Msg: TMessage);
begin
  if Msg.Msg = WM_DWMCOLORIZATIONCOLORCHANGED then
  begin
    UpdateColorization;
  end;

  if Msg.Msg = WM_DISPLAYCHANGE then
  begin
    Self.Width := XCombobox2.Left + XCombobox2.Width + 14;
    Self.Width := HighDpi(Self.Width);
  end;


  inherited WndProc(Msg);
end;

procedure TfrmTrayPopup.XMenuItemClick(Sender: TObject);
begin
  if Sender <> nil then
  begin
    CornerOption.Caption := ''+TXMenuItem(Sender).Text;
    if TXMenuItem(Sender).Text = 'Start Screen Saver' then
    CornerOption.Caption := 'Screen Saver';

    if TXMenuItem(Sender).Text = 'Hide Other Windows' then
    CornerOption.Caption := 'Hide Windows';

    SaveINI;
  end;
end;

procedure TfrmTrayPopup.mniWinKeyClick(Sender: TObject);
begin
  if popupAdvanced.PopupComponent is TXCombobox then
  begin
    mniWinKey.Checked := not mniWinKey.Checked;
    TXCombobox(popupAdvanced.PopupComponent).ShowWinKey := mniWinKey.Checked;
  end;
end;

end.
