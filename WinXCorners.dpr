program WinXCorners;
{$WEAKLINKRTTI ON}
{$RTTI EXPLICIT METHODS([]) PROPERTIES([]) FIELDS([])}
{.$R *.dres}

uses
  {$IFDEF VER370}
  Vcl.Forms,
  {$ELSE}
  Forms,
  {$ENDIF }
  Windows,
  ActiveX,
  Main in 'Main.pas' {frmMain},
  frmSettings in 'frmSettings.pas' {frmTrayPopup},
  osdgui in 'osdgui.pas' {frmOSD},
  frmAdvanced in 'frmAdvanced.pas' {frmAdvSettings},
  functions in 'functions.pas',
  hotkeyhelper in 'hotkeyhelper.pas',
  settingsHelper in 'settingsHelper.pas',
  conditionsHelper in 'conditionsHelper.pas',
  frmFastDesktop in 'frmFastDesktop.pas' {frmShowDesktopIcons},
  frmLoggingWindow in 'frmLoggingWindow.pas' {frmLogWindow},
  actionsHandler in 'actionsHandler.pas',
  taskbarHelper in 'taskbarHelper.pas',
  frmAppsList in 'frmAppsList.pas' {frmAppsSwitcher},
  UIAccess in 'UIAccess.pas',
  AudioSessionService in 'AudioSessionService.pas',
  DwmBlurUtils in 'DwmBlurUtils.pas',
  LivePreviewHelper in 'LivePreviewHelper.pas',
  MouseHook in 'MouseHook.pas',
  DesktopDetector in 'DesktopDetector.pas',
  WallpaperRenderer in 'WallpaperRenderer.pas',
  uLayoutEngine in 'uLayoutEngine.pas';

{.$R *.res}
{$R WinXCorners.res}

{$R PNGIMAGE_1.res}
{$R PNGIMAGE_2.res}
{$R ICON_1.res}
{$R ICON_2.res}
{$R ICON_3.res}
{$R SNDVOL_MUTED.res}
{$R SNDVOL_ZERO.res}
{$R SNDVOL_ONE.res}
{$R SNDVOL_TWO.res}
{$R SNDVOL_THREE.res}

var
  AppHandle: HWND;
  dwErr: DWORD;
  fHasUIAccess: Boolean;

begin
  ReportMemoryLeaksOnShutdown := True;

  AppHandle := FindWindow('WinXCorners', nil);
  if AppHandle > 0 then
  begin
//    Application.Terminate;
    Exit;
  end;

  CoInitializeEx(nil, COINIT_APARTMENTTHREADED or COINIT_DISABLE_OLE1DDE);
  try
    dwErr := PrepareForUIAccess(fHasUIAccess);
    if dwErr <> ERROR_SUCCESS then
    begin
      // failed, do something
      //MessageBox(0, PChar('requires admin'), PChar(''), 0);
    end;

    Application.Initialize;
    Application.ShowMainForm := False;
  //  Application.MainFormOnTaskbar := False;
    Application.Title := 'WinXCorners';
    Application.CreateForm(TfrmMain, frmMain);
  Application.CreateForm(TfrmTrayPopup, frmTrayPopup);
  Application.CreateForm(TfrmOSD, frmOSD);
  Application.CreateForm(TfrmAppsSwitcher, frmAppsSwitcher);
  Application.CreateForm(TfrmAdvSettings, frmAdvSettings);
  Application.CreateForm(TfrmShowDesktopIcons, frmShowDesktopIcons);
  Application.CreateForm(TfrmLogWindow, frmLogWindow);
  Application.Run;
  finally
    CoUninitialize;
  end;

end.
