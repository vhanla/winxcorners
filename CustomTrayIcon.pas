unit CustomTrayIcon;

interface

uses
  Windows, Messages, SysUtils, Graphics, Controls, Forms, Menus, ShellApi, Registry, Classes;

  function GetSystemUsesLightTheme: Boolean;
type
  TCustomTrayIcon = class(TComponent)
  private
    FData: TNotifyIconData;
    FWnd: HWND;
    FVisible: Boolean;
    FGrayed: Boolean;
    FIconLight: TIcon;
    FIconDark: TIcon;
    FIconGrayedLight: TIcon;
    FIconGrayedDark: TIcon;
    FHint: string;
    FPopupMenu: TPopupMenu;
    FOnLButtonUp: TNotifyEvent;
    FOnRButtonUp: TNotifyEvent;
    FOnThemeChange: TNotifyEvent;
    FwmTaskbarRestartMsg: Cardinal;
    FLastThemeIsLight: Boolean;
    FCurrentIconHandle: HICON;

    procedure SetVisible(const Value: Boolean);
    procedure SetIconProperty(const AIcon: TIcon; const Value: TIcon);
    procedure SetIconLight(const Value: TIcon);
    procedure SetIconDark(const Value: TIcon);
    procedure SetIconGrayedLight(const Value: TIcon);
    procedure SetIconGrayedDark(const Value: TIcon);
    procedure SetHint(const Value: string);
    procedure SetGrayed(const Value: Boolean);

    procedure UpdateTray(Add: Boolean);
    procedure SelectAndUpdateIcon(ReCreate: Boolean = False);
    procedure WindowProc(var Message: TMessage);
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

  public
    constructor Create(AOwner: TComponent); //override;
    destructor Destroy; override;

    property Visible: Boolean read FVisible write SetVisible default False;
    property Grayed: Boolean read FGrayed write SetGrayed default False;
    property Hint: string read FHint write SetHint;
    property PopupMenu: TPopupMenu read FPopupMenu write FPopupMenu;

    // Assign your icons for different states and themes
    property IconLight: TIcon read FIconLight write SetIconLight;
    property IconDark: TIcon read FIconDark write SetIconDark;
    property IconGrayedLight: TIcon read FIconGrayedLight write SetIconGrayedLight;
    property IconGrayedDark: TIcon read FIconGrayedDark write SetIconGrayedDark;

    // Events
    property OnLButtonUp: TNotifyEvent read FOnLButtonUp write FOnLButtonUp;
    property OnRButtonUp: TNotifyEvent read FOnRButtonUp write FOnRButtonUp;
    property OnThemeChange: TNotifyEvent read FOnThemeChange write FOnThemeChange;
  end;

implementation

uses
  Types;

function GetSystemUsesLightTheme: Boolean;
var
  Reg: TRegistry;
begin
  // Default to light theme on error, which was the classic theme for ages.
  Result := True;
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') then
    begin
      try
        // This value indicates if apps should use the light theme.
        if Reg.ValueExists('AppsUseLightTheme') then
          Result := Reg.ReadInteger('AppsuseLightTheme') <> 0;
      finally
        Reg.CloseKey;
      end;
    end;
  finally
    Reg.Free;
  end;
end;

{ TCustomTrayIcon }

constructor TCustomTrayIcon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // Create a dedicated hidden window to receive tray icon messages
  FWnd := AllocateHWnd(WindowProc);
  FwmTaskbarRestartMsg := RegisterWindowMessage('TaskbarCreated'); // to handle explorer restarts

  // Initialize icon containers
  FIconLight := TIcon.Create;
  FIconDark := TIcon.Create;
  FIconGrayedLight := TIcon.Create;
  FIconGrayedDark := TIcon.Create;

  FVisible := False;
  FGrayed := False;
  FHint := Application.Title;

  // Initialize the NOTIFYICONDATA structure
  FillChar(FData, SizeOf(FData), 0);
  FData.cbSize := SizeOf(TNotifyIconData);
  FData.Wnd := FWnd;
  FData.uID := UINT(Self); // Unique ID for the icon
  FData.uCallbackMessage := WM_USER + $7F; // A custom message for tray notification
end;

destructor TCustomTrayIcon.Destroy;
begin
  Visible := False; // This will call Shell_NotifyIcon(NIM_DELETE, ...)
  DeallocateHWnd(FWnd);
  FIconLight.Free;
  FIconDark.Free;
  FIconGrayedLight.Free;
  FIconGrayedDark.Free;
  inherited Destroy;
end;

procedure TCustomTrayIcon.Loaded;
begin
  inherited;

  if not (csDesigning in ComponentState) then
  begin
    FLastThemeIsLight := GetSystemUsesLightTheme;
    SelectAndUpdateIcon;
  end;
end;

procedure TCustomTrayIcon.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if (Operation = opRemove) and (AComponent = FPopupMenu) then
    FPopupMenu := nil;
end;

procedure TCustomTrayIcon.SelectAndUpdateIcon(ReCreate: Boolean);
var
  isLightTheme: Boolean;
  selectedIcon: TIcon;
  newIconHandle: HICON;
begin
  isLightTheme := GetSystemUsesLightTheme;
  selectedIcon := nil;
  newIconHandle := 0;

  // Determine which icon to use based on state and theme
  if FGrayed then
    if isLightTheme then
      selectedIcon := FIconGrayedLight
    else
      selectedIcon := FIconGrayedDark
   else
    if isLightTheme then
      selectedIcon := FIconLight
    else
      selectedIcon := FIconDark;

   // Fallback to a default icon if the preferred one is not set
   if (selectedIcon = nil) or (selectedIcon.Handle = 0) then
    if isLightTheme then
      selectedIcon := FIconLight
    else
      selectedIcon := FIconDark;
   if (selectedIcon = nil) or (selectedIcon.Handle = 0) then
      selectedIcon := FIconLight;

   if selectedIcon <> nil then
    newIconHandle := selectedIcon.Handle;

   // Only update if the icon has actually changed
   if (FCurrentIconHandle <> newIconHandle) or ReCreate then
   begin
     FCurrentIconHandle := newIconHandle;
     if Visible then
      UpdateTray(False); // Modify the existing icon
   end;

   // Trigger theme change event if the theme has changed
   if FLastThemeIsLight <> isLightTheme then
   begin
     FLastThemeIsLight := isLightTheme;
     if Assigned(FOnThemeChange) then
        FOnThemeChange(Self);
   end;
end;

procedure TCustomTrayIcon.SetGrayed(const Value: Boolean);
begin
  if FGrayed <> Value then
  begin
    FGrayed := Value;
    SelectAndUpdateIcon;
  end;
end;

procedure TCustomTrayIcon.SetHint(const Value: string);
begin
  if FHint <> Value then
  begin
    FHint := Value;
    if Visible then
    begin
      // Update the tooltip if the icon is visible
      FData.uFlags := NIF_TIP;
      StrLCopy(FData.szTip, PChar(FHint), SizeOf(FData.szTip));
      Shell_NotifyIcon(NIM_MODIFY, @FData);
    end;
  end;
end;

procedure TCustomTrayIcon.SetIconDark(const Value: TIcon);
begin
  SetIconProperty(FIconDark, Value);
end;

procedure TCustomTrayIcon.SetIconGrayedDark(const Value: TIcon);
begin
  SetIconProperty(FIconGrayedDark, Value);
end;

procedure TCustomTrayIcon.SetIconGrayedLight(const Value: TIcon);
begin
  SetIconProperty(FIconGrayedLight, Value);
end;

procedure TCustomTrayIcon.SetIconLight(const Value: TIcon);
begin
  SetIconProperty(FIconLight, Value);
end;

procedure TCustomTrayIcon.SetIconProperty(const AIcon, Value: TIcon);
begin
  AIcon.Assign(Value);
  SelectAndUpdateIcon;
end;

procedure TCustomTrayIcon.SetVisible(const Value: Boolean);
begin
  if FVisible <> Value then
  begin
    if Value then
    begin
      UpdateTray(True); // Add the icon
    end
    else
    begin
      if FVisible then
      begin
        // Remove the icon
        FData.uFlags := 0;
        if Shell_NotifyIcon(NIM_DELETE, @FData) then
          FVisible := False;
      end;
    end;
  end;
end;

procedure TCustomTrayIcon.UpdateTray(Add: Boolean);
var
  action: DWORD;
begin
  if Add then
    action := NIM_ADD
  else
    action := NIM_MODIFY;

  FData.uFlags := NIF_MESSAGE + NIF_ICON + NIF_TIP;
  FData.hIcon := FCurrentIconHandle;
  StrLCopy(FData.szTip, PChar(FHint), SizeOf(FData.szTip));

  if Shell_NotifyIcon(action, @FData) then
  begin
    if Add then FVisible := True;
  end
  else if Add then
  begin
    // If adding failed, ensure visible is false
    FVisible := False;
  end;
end;

procedure TCustomTrayIcon.WindowProc(var Message: TMessage);
var
  P: TPoint;
begin
  case Message.Msg of
    WM_DESTROY:
      // Window is being destroyed, do nothing special, destructor handles cleanup
      ;
    WM_SETTINGCHANGE:
      begin
        // System settings have changed, check if it's a theme change
        if (Message.LParam <> 0) and
          (lstrcmpi(PChar(Message.LParam), 'ImmersiveColorSet') = 0) then
        begin
          SelectAndUpdateIcon;
        end;
      end;
    else
      if Message.Msg = FData.uCallbackMessage then
      begin
        // A message from the tray icon itself (e.g., mouse click)
        case Message.LParam of
          WM_LBUTTONUP:
            if Assigned(FOnLButtonUp) then FOnLButtonUp(Self);
          WM_RBUTTONUP:
          begin
            if Assigned(FOnRButtonUp) then FOnRButtonUp(Self);

            if Assigned(FPopupMenu) then
            begin
              GetCursorPos(P);
              // This is the required "magic dance" to make a popup menu show correctly from a tray icon.
              SetForegroundWindow(Application.Handle);
              FPopupMenu.Popup(P.X, P.Y);
              PostMessage(Application.Handle, WM_NULL, 0, 0);
            end;
          end;
        end;
      end
      else if Message.Msg = FwmTaskbarRestartMsg then
      begin
        // Explorer has restarted, we need to re-add our icon
        if FVisible then
        begin
          FVisible := False; // Force a re-add instead of modify
          UpdateTray(True);
        end;
      end
      else
        // For any other messages, use the default window procedure
        Message.Result := DefWindowProc(FWnd, Message.Msg, Message.WParam, Message.LParam);
  end;
end;

end.
