unit MouseHook;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  DesktopDetector;

type
//  TDesktopClickTarget = (dctDesktopBackground, dctDesktopIcon, dctOther);

  TMouseHook = class
  private
    FHook: HHOOK;
    FRequireDoubleClick: Boolean;

    // Double-click detection
    FLastClickTick: UInt64;
    FLastClickPoint: TPoint;

    // Pending click state
    FHasPendingClick: Boolean;
    FPendingDownPoint: TPoint;
    FPendingDownWnd: HWND; // we need to capture the hwnd in order to avoid click event on titlebar restore double click

    // Events
    FOnDesktopClicked: TNotifyEvent;
    FOnDesktopIconClicked: TNotifyEvent;
    FOnNonDesktopClicked: TNotifyEvent;
    FOnTaskbarBlankClicked: TNotifyEvent;

    class var FInstance: TMouseHook;

    class function HookProc(nCode: Integer; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall; static;

    procedure HandleMouseClick(aWnd: HWND; const Pt: TPoint);
    function HasExceededDragThreshold(const FromPt, ToPt: TPoint): Boolean;

  public
    constructor Create;
    destructor Destroy; override;

    procedure Install;
    procedure Uninstall;

    property RequireDoubleClick: Boolean read FRequireDoubleClick write FRequireDoubleClick;

    property OnDesktopClicked: TNotifyEvent read FOnDesktopClicked write FOnDesktopClicked;
    property OnDesktopIconClicked: TNotifyEvent read FOnDesktopIconClicked write FOnDesktopIconClicked;
    property OnNonDesktopClicked: TNotifyEvent read FOnNonDesktopClicked write FOnNonDesktopClicked;
    property OnTaskbarBlankClicked: TNotifyEvent read FOnTaskbarBlankClicked write FOnTaskbarBlankClicked;
  end;

implementation

{ TMouseHook }
type
   tagMSLLHOOKSTRUCT = record
      pt: TPoint;
      mouseData: DWORD;
      flags: DWORD;
      time: DWORD;
      dwExtraInfo: ULONG_PTR;
    end;
    MSLLHOOKSTRUCT = tagMSLLHOOKSTRUCT;
    PMSLLHOOKSTRUCT = ^MSLLHOOKSTRUCT;
    LPMSLLHOOKSTRUCT = ^MSLLHOOKSTRUCT;

constructor TMouseHook.Create;
begin
  inherited;
  FHook := 0;
end;

destructor TMouseHook.Destroy;
begin
  Uninstall;
  inherited;
end;

procedure TMouseHook.Install;
begin
  if FHook <> 0 then
    Exit;

  FInstance := Self;

  FHook := SetWindowsHookEx(WH_MOUSE_LL, @HookProc, HInstance, 0);
  if FHook = 0 then
    RaiseLastOSError;
end;

//procedure TMouseHook.Uninstall;
//begin
//  if FHook <> 0 then
//  begin
//    UnhookWindowsHookEx(FHook);
//    FHook := 0;
//    FInstance := nil;
//  end;
//end;
procedure TMouseHook.Uninstall;
begin
  if FHook <> 0 then
  begin
    UnhookWindowsHookEx(FHook);
    FHook := 0;
    FInstance := nil;

    // Reset internal state machine to guarantee a clean slate upon restart
    FHasPendingClick := False;
    FLastClickTick := 0;
    FPendingDownWnd := 0;
    FPendingDownPoint := Default(TPoint);
    FLastClickPoint := Default(TPoint);
  end;
end;

class function TMouseHook.HookProc(nCode: Integer; wParam: WPARAM; lParam: LPARAM): LRESULT;
var
  Hook: TMouseHook;
  Msg: Integer;
  Data: PMSLLHOOKSTRUCT;
  Pt: TPoint;
  NowTick: UInt64;
  DoubleClickTime: UINT;
  cxThreshold, cyThreshold: Integer;
  WithinTime, WithinDistance: Boolean;
begin
  Result := CallNextHookEx(0, nCode, wParam, lParam);

  if nCode < 0 then
    Exit;

  Hook := FInstance;
  if Hook = nil then
    Exit;

  Msg := wParam;
  Data := PMSLLHOOKSTRUCT(lParam);
  Pt := Data^.pt;

  case Msg of
    WM_LBUTTONDOWN:
      begin
        if Hook.FRequireDoubleClick then
        begin
          NowTick := GetTickCount64;
          DoubleClickTime := GetDoubleClickTime;

          cxThreshold := GetSystemMetrics(SM_CXDOUBLECLK) div 2;
          cyThreshold := GetSystemMetrics(SM_CYDOUBLECLK) div 2;

          WithinTime := (NowTick - Hook.FLastClickTick) <= DoubleClickTime;
          WithinDistance :=
            (Abs(Pt.X - Hook.FLastClickPoint.X) <= cxThreshold) and
            (Abs(Pt.Y - Hook.FLastClickPoint.Y) <= cyThreshold);

          Hook.FLastClickTick := NowTick;
          Hook.FLastClickPoint := Pt;

          if not (WithinTime and WithinDistance) then
          begin
            Hook.FHasPendingClick := False;
            Exit;
          end;

          Hook.FLastClickTick := 0;
        end;

        Hook.FHasPendingClick := True;
        Hook.FPendingDownPoint := Pt;
        // Capture the window exactly when and where the mouse went down
        Hook.FPendingDownWnd := //WindowFromPoint(Pt);
          DesktopDetector.GetRealWindowFromPoint(Pt);
      end;

    WM_MOUSEMOVE:
      begin
        if Hook.FHasPendingClick then
        begin
          if Hook.HasExceededDragThreshold(Hook.FPendingDownPoint, Pt) then
            Hook.FHasPendingClick := False;
        end;
      end;

    WM_LBUTTONUP:
      begin
        if Hook.FHasPendingClick then
        begin
          Hook.FHasPendingClick := False;

          if not Hook.HasExceededDragThreshold(Hook.FPendingDownPoint, Pt) then
          begin
            // Use original down point and cached HWND
            Pt := Hook.FPendingDownPoint;

            var hWnd := Hook.FPendingDownWnd; //WindowFromPoint(Pt);

            // Ensure UI thread execution and prevent AV on application shutdown
            TThread.Queue(nil,
              procedure
              begin
                // Use the static class reference to check if instance survived
                if Assigned(FInstance) then
                  FInstance.HandleMouseClick(hWnd, Pt);
              end);
          end;
        end;
      end;
  end;
end;

function TMouseHook.HasExceededDragThreshold(const FromPt, ToPt: TPoint): Boolean;
var
  cxDrag, cyDrag: Integer;
begin
  cxDrag := GetSystemMetrics(SM_CXDRAG);
  cyDrag := GetSystemMetrics(SM_CYDRAG);

  Result :=
    (Abs(ToPt.X - FromPt.X) > cxDrag) or
    (Abs(ToPt.Y - FromPt.Y) > cyDrag);
end;

procedure TMouseHook.HandleMouseClick(aWnd: HWND; const Pt: TPoint);
var
  ClickTarget: TDesktopClickTarget;
begin
  ClickTarget := DesktopDetector.GetClickTarget(aWnd, Pt);

  case ClickTarget of

    dctDesktopBackground:
      if Assigned(FOnDesktopClicked) then
        FOnDesktopClicked(Self);

    dctDesktopIcon:
      if Assigned(FOnDesktopIconClicked) then
        FOnDesktopIconClicked(Self);

    dctNonDesktop:
      if Assigned(FOnNonDesktopClicked) then
        FOnNonDesktopClicked(Self);

    dctTaskbarBlank:
      if Assigned(FOnTaskbarBlankClicked) then
        FOnTaskbarBlankClicked(Self);
  end;
end;

end.
