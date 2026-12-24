unit taskbarHelper;

interface

uses
  Windows, Multimon, Forms;

type
  TTaskbarPosition = (tpBottom, tpRight, tpTop, tpLeft); // using the taskbar position as guide
function GetTaskbarMonitorRect: TRect;

implementation

function GetTaskbarMonitorRect: TRect;
var
  I: Integer;
  Shell_TrayWnd: HWND;
  Shell_TrayWndRect: TRect;
begin
  FillChar(Result, SizeOf(Result), 0);
  Shell_TrayWnd := FindWindow('Shell_TrayWnd', nil);
  if Shell_TrayWnd = 0 then Exit;

  for I := 0 to Screen.MonitorCount -1 do
  begin
    Result := Screen.Monitors[I].BoundsRect;

    GetWindowRect(Shell_TrayWnd, Shell_TrayWndRect);

    if (Result.Left <= Shell_TrayWndRect.Left)
    and (Result.Right >= Shell_TrayWndRect.Right)
    and (Result.Top <= Shell_TrayWndRect.Top)
    and (Result.Bottom >= Shell_TrayWndRect.Bottom)
    then
      Break;
  end;
end;

end.
