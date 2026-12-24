unit frmLoggingWindow;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, StdCtrls, ExtCtrls;

type
  TfrmLogWindow = class(TForm)
    Memo1: TMemo;
    chkMonMouse: TCheckBox;
    Panel1: TPanel;
    procedure FormCreate(Sender: TObject);
  private
    { Private declarations }
  public
    { Public declarations }
  end;

var
  frmLogWindow: TfrmLogWindow;

implementation

uses
  Main;

{$R *.dfm}

procedure TfrmLogWindow.FormCreate(Sender: TObject);
var
  i: Integer;
begin
  for i := 0 to Screen.MonitorCount - 1 do
  begin
    Memo1.Lines.Add(IntToStr(Screen.Monitors[i].BoundsRect.Left) + 'x' +
    IntToStr(Screen.Monitors[i].BoundsRect.Top) + ':' +
    IntToStr(Screen.Monitors[i].BoundsRect.Right-Screen.Monitors[i].BoundsRect.Left) + 'x' +
    IntToStr(Screen.Monitors[i].BoundsRect.Bottom-Screen.Monitors[i].BoundsRect.Top));
  end;
end;

end.
