unit frmAppsList;

interface

uses
  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,
  Dialogs, ExtCtrls, DragDrop, DropTarget, DragDropFile, StdCtrls, DwmApi,
  Generics.Collections, Math, AudioSessionService, ShellApi, StrUtils,
  WallpaperRenderer, Winapi.MultiMon, System.Threading, Winapi.ActiveX, uLayoutEngine,
  {$IFDEF VER370}
  Vcl.Menus, Vcl.Imaging.jpeg
  {$ELSE}
  Menus
  {$ENDIF}
  ;

type
  TTitlePosition = (tpBelow, tpAbove);
  TThumbnailAlignment = (taLeft, taCenter, taRight);
  TVerticalAlignment = (vaTop, vaCenter, vaBottom);
  TAudioState = (asNone, asMuted, asUnMuted, asMixed);

  TWindowFilterMode = (wfmAll, wfmForegroundProcess, wfmSpecificProcess);

  // Record to hold information about each application window
  TAppWindowInfo = record
    HWND: THandle;
    Thumbnail: HTHUMBNAIL;
    Title: string;
    DestinationRect: TRect;
    SourceSize: TSize;
    Icon: HICON;
    AudioState: TAudioState;
    Volume: Single;
  end;

  TGrid = record
    Columns: Integer;
    Rows: Integer;
    HorizontalMargin: Integer;
    VerticalMargin: Integer;
  end;

  TRowInfo = record
    TotalWidth: Integer;
    ThumbnailIndices: TList<Integer>;
  end;

  TfrmAppsSwitcher = class(TForm)
    RefreshTimer: TTimer;
    Memo1: TMemo;
    popupAppsTweaks: TPopupMenu;
    mniClose: TMenuItem;
    mniForceClose: TMenuItem;
    mniCenter: TMenuItem;
    mniTopmost: TMenuItem;
    mniAudioState: TMenuItem;
    mniN1: TMenuItem;
    DropFileTarget1: TDropFileTarget;
    DataFormatAdapter1: TDataFormatAdapter;
    tmrDragging: TTimer;
    LocateExe1: TMenuItem;
    N1: TMenuItem;
    UnMaximizeall1: TMenuItem;
    Resizeto1: TMenuItem;
    N901: TMenuItem;
    N801: TMenuItem;
    N701: TMenuItem;
    N601: TMenuItem;
    N501: TMenuItem;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure RefreshTimerTimer(Sender: TObject);
    procedure FormMouseWheel(Sender: TObject; Shift: TShiftState;
      WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormClick(Sender: TObject);
    procedure FormMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseUp(Sender: TObject; Button: TMouseButton; Shift:
        TShiftState; X, Y: Integer);
    procedure FormPaint(Sender: TObject);
    procedure mniAudioStateClick(Sender: TObject);
    procedure mniCenterClick(Sender: TObject);
    procedure mniCloseClick(Sender: TObject);
    procedure mniForceCloseClick(Sender: TObject);
    procedure mniTopmostClick(Sender: TObject);
    procedure popupAppsTweaksPopup(Sender: TObject);
    procedure DropFileTarget1Drop(Sender: TObject; ShiftState: TShiftState;
      APoint: TPoint; var Effect: LongInt);
    procedure DropFileTarget1DragOver(Sender: TObject; ShiftState: TShiftState;
      APoint: TPoint; var Effect: LongInt);
    procedure tmrDraggingTimer(Sender: TObject);
    procedure LocateExe1Click(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure UnMaximizeall1Click(Sender: TObject);
    procedure RestoreToPercentage(Sender: TObject);
  private
    { Private declarations }
    ThumbDesktop, ThumbTaskbar: HTHUMBNAIL;
    FAlignment: TThumbnailAlignment;
    FVerticalAlignment: TVerticalAlignment;
    FAppWindows: TList<TAppWindowInfo>;
    FVisibleThumbnails: TList<Integer>; // List of indices from FAppWindows that are visible
    FScrollOffset: Integer;
    FThumbSize: TSize;
    FGrid: TGrid;
    FShowProcessWindowsOnly: Boolean;
    FForceRefresh: Boolean;

    prevCursorPos: TPoint;
    draggingTimeout: Integer;

    // audio
    FAudioSessionService: TAudioSessionService;
    FAudioSessions: TListSessions;

    // volume handler
    FSpeakerIconHovered: Boolean;
    FIconMuted: hIcon;
    FIconVolZero: hIcon;
    FIconVolOne: hIcon;
    FIconVolTwo: hIcon;
    FIconVolThree: hIcon;

    // close button tracker
    FCloseButtonHovered: Boolean;

    // menu
    FSelectedAppIndex: Integer;
    FHoveredAppIndex: Integer;
    FTitlePosition: TTitlePosition;


    // listmodes
    FFilterMode: TWindowFilterMode;
    FTargetWindowHandle: HWND;  // Specific window to filter by
    FTargetExecutablePath: string;  // Cached executable path

    // caching
    FPathCache: TDictionary<HWND, string>;
    FIconCache: TDictionary<HWND, HICON>;

    // shell hooking
    FShellHookMsg: UINT;

    FLastAudioRefresh: DWORD;

    // layouting
    FLayoutEngine: TLayoutEngine;
    procedure ApplyPresetMenuClick(Sender: TObject);

    procedure SetShowProcessWindowsOnly(const Value: Boolean);
    procedure EnumerateAndListApps(Force: Boolean = False);
    procedure RefreshAppInfo;
    procedure UpdateThumbnailLayout;
    procedure ClearThumbnails;
    procedure CleanupCaches;
    procedure SwitchToApp(const AppInfo: TAppWindowInfo);

    procedure UpdateColorization;

    procedure DrawDesktop;

    function GetSpeakerRectForApp(Index: Integer): TRect;
    function GetCloseButtonRectForApp(Index: Integer): TRect;
    procedure ToggleAppMute(Index: Integer);
    procedure CloseApp(Index: Integer);
    procedure OpenWindowExecutable(HWND: HWND);
    // list windows modes
    procedure SetFilterMode(const Value: TWindowFilterMode);
    procedure SetTargetWindow(HWND: HWND);
    function GetTargetExecutablePath(HWND: HWND): string;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure WndProc(var Message: TMessage); override;
    procedure Resize; override;
  private
    FMonitorRect: TRect;
    FPreviewBitmap: TBitmap;
    procedure BuildPreview;

  public
    { Public declarations }
    procedure ShowSiblingsOf(HWND: HWND);
    procedure ShowWindowsOfExecutable(const ExecutablePath: string);
    procedure RestoreWindowToMonitorPercentage(HWND: HWND; Percentage: Single; KeepWindowAspectRatio: Boolean; CenterWindow: Boolean; ClampToWorkArea: Boolean = True);
    procedure RestoreAllVisibleToPercentage(Percentage: Single; KeepWindowAspectRatio: Boolean; CenterWindow: Boolean; ClampToWorkArea: Boolean = True);


    property ShowProcessWindowsOnly: Boolean read FShowProcessWindowsOnly write SetShowProcessWindowsOnly;
    property Alignment: TThumbnailAlignment read FAlignment write FAlignment;
    property VerticalAlignment: TVerticalAlignment read FVerticalAlignment write FVerticalAlignment;
    property TitlePosition: TTitlePosition read FTitlePosition write FTitlePosition;

    property FilterMode: TWindowFilterMode read FFilterMode write SetFilterMode;

  end;

var
  frmAppsSwitcher: TfrmAppsSwitcher;
  AudioSession: TAudioSessionService;
  AudioSessions: TListSessions;

implementation

uses
  functions, uxtheme, themes, dwmblurutils, LivePreviewHelper;

const
  ICON_SIZE = 24;
  ICON_TEXT_MARGIN = 8;
  TITLE_AREA_TOTAL_HEIGHT = 28;
  TITLE_TEXT_HEIGHT =24;

// unused types removed

{$R *.dfm}

// External function to bring a window to the foreground
function RegisterShellHookWindow(hWnd: HWND): BOOL; stdcall; external 'user32.dll' name 'RegisterShellHookWindow';
function DeregisterShellHookWindow(hWnd: HWND): BOOL; stdcall; external 'user32.dll' name 'DeregisterShellHookWindow';

const
  HSHELL_WINDOWCREATED   = 1;
  HSHELL_WINDOWDESTROYED = 2;
  HSHELL_WINDOWACTIVATED = 4;
//procedure SwitchToThisWindow(hWnd: HWND; fAltTab: BOOL); stdcall; external 'user32.dll';
function DwmFlush: HRESULT; stdcall; external 'dwmapi.dll';

function IsHungAppWindow(hWnd: HWND): BOOL; stdcall; external user32;

function IsHungAppWindow2(hWnd: HWND; TimeoutMs: DWORD = 50): Boolean;
var
  lResult: DWORD_PTR;
begin
  if IsHungAppWindow(hWnd) then
  begin
    Result :=True;
    Exit;
  end;
  Result := False;

//  // Returns True if the window is hung (not responding)
//  // Uses a lightweight WM_NULL message with configurable timeout
//  // Default 50ms is enough to detect hung apps without blocking UI
//  Result := SendMessageTimeout(
//    hWnd,
//    WM_NULL,                    // Least intrusive message - does nothing
//    0,
//    0,
//    SMTO_ABORTIFHUNG or SMTO_BLOCK,
//    TimeoutMs,
//    @lResult
//  ) = 0;  // Returns 0 if window is hung or timeout occurred
end;

//////// responsivish helpers
function SafeDwmRegisterThumbnail(hwndDestination: HWND; hwndSource: HWND;
  out phThumbnailId: HTHUMBNAIL): HRESULT;
begin
  // Check if source window is responsive before calling DWM
  if IsHungAppWindow2(hwndSource, 30) then
  begin
    phThumbnailId := 0;
    Result := E_FAIL;
    Exit;
  end;

  {$IFDEF VER370}
//  Result := DwmRegisterThumbnail(hwndDestination, hwndSource, @phThumbnailId);
  Result := RegisterLiveThumbnail(hwndDestination, hwndSource, phThumbnailId);
  {$ELSE}
  Result := DwmRegisterThumbnail(hwndDestination, hwndSource, phThumbnailId);
  {$ENDIF}
end;

function SafeDwmQueryThumbnailSourceSize(hThumbnail: HTHUMBNAIL;
  out pSize: SIZE): HRESULT;
begin
  // DwmQueryThumbnailSourceSize can hang - wrap in try-except
  try
    Result := DwmQueryThumbnailSourceSize(hThumbnail, @pSize);
  except
    pSize.cx := 0;
    pSize.cy := 0;
    Result := E_FAIL;
  end;
end;

function SafeDwmGetWindowAttribute(hwnd: HWND; dwAttribute: DWORD;
  pvAttribute: Pointer; cbAttribute: DWORD): HRESULT;
begin
  // Quick check before calling DWM
  if IsHungAppWindow2(hwnd, 20) then
  begin
    Result := E_FAIL;
    Exit;
  end;

  Result := DwmGetWindowAttribute(hwnd, dwAttribute, pvAttribute, cbAttribute);
end;

// QueryFullProcessImageNameW - can block on terminating processes
function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD;
    lpExeName: LPWSTR; var lpdwSize: DWORD): BOOL; stdcall;
  external kernel32;

function SafeGetProcessImageName(hProcess: THandle; out ImagePath: string): Boolean;
var
  buffer: array[0..MAX_PATH] of WChar;
  size: DWORD;
  StartTime: DWORD;
begin
  Result := False;
  ImagePath := '';

  if hProcess = 0 then Exit;

  size := MAX_PATH;
  StartTime := GetTickCount;

  // QueryFullProcessImageNameW can hang on terminating processes
  // If it takes more than 100ms, something is wrong
  try
    if QueryFullProcessImageNameW(hProcess, 0, buffer, size) then
    begin
      ImagePath := buffer;
      Result := True;
    end;

    // Sanity check - if this took too long, the process might be dying
    if GetTickCount - StartTime > 100 then
      Result := False;
  except
    Result := False;
  end;
end;

//  OpenProcess - can be slow
function SafeOpenProcess(dwDesiredAccess: DWORD; bInheritHandle: BOOL;
  dwProcessId: DWORD; TimeoutMs: DWORD = 50): THandle;
var
  StartTime: DWORD;
begin
  if dwProcessId = 0 then
  begin
    Result := 0;
    Exit;
  end;

  StartTime := GetTickCount;
  Result := OpenProcess(dwDesiredAccess, bInheritHandle, dwProcessId);

  // If OpenProcess took too long, the process might be in a bad state
  // Close the handle and return 0
  if (Result <> 0) and (GetTickCount - StartTime > TimeoutMs) then
  begin
    CloseHandle(Result);
    Result := 0;
  end;
end;
////////


function GetWindowIcon(AHandle: HWND): HICON;
var
  lIcon: HICON;
  lResult: DWORD_PTR;
begin
  // The best method is to ask the window for its icon directly.
  // We prioritize the big icon for better quality.
  if SendMessageTimeout(AHandle, WM_GETICON, ICON_BIG, 0, SMTO_ABORTIFHUNG or SMTO_BLOCK, 80, @lResult) <> 0 then
    lIcon := HICON(lResult)
  else
    lIcon := 0;
  if lIcon = 0 then
  begin
    // Fallback 1: Try the small icon.
    if SendMessageTimeout(AHandle, WM_GETICON, ICON_SMALL, 0, SMTO_ABORTIFHUNG or SMTO_BLOCK, 50, @lResult) <> 0 then
      lIcon := HICON(lResult);
  end;
  if lIcon = 0 then
  begin
    // Fallback 2: Get the icon from the window's class.
    // Use GetClassLongPtr for 32/64-bit compatibility.
    lIcon := GetClassLongPtr(AHandle, GCL_HICON);
  end;
  if lIcon = 0 then
  begin
    // Fallback 3: Try the small icon from the window's class.
    lIcon := GetClassLongPtr(AHandle, GCL_HICONSM);
  end;

  Result := lIcon;
  // IMPORTANT: We do NOT destroy this icon handle. It is a shared resource
  // managed by the application that owns the window.
end;

procedure TfrmAppsSwitcher.FormCreate(Sender: TObject);
var
  attrParam: Boolean;
const
  DWMWA_EXCLUDED_FROM_PEEK             = 12; // [set] LivePreview exclusion information
begin
//  EnableNCShadow(Handle);
  // Initialize lists and variables
  FAppWindows := TList<TAppWindowInfo>.Create;
  FVisibleThumbnails := TList<Integer>.Create;
  FScrollOffset := 0;
  FShowProcessWindowsOnly := False;

  FFilterMode := wfmAll;
  FTargetWindowHandle := 0;
  FTargetExecutablePath := '';

  FAlignment := taCenter;
  FVerticalAlignment := vaCenter;

  FSelectedAppIndex := -1;
  FHoveredAppIndex := -1;
  FTitlePosition := tpAbove;

//  FInitialized := False;

  // Set form properties for a TaskView-like appearance
  BorderStyle := bsNone;
//  WindowState := wsMaximized;
  Color := clBlack;
  DoubleBuffered := True;
  KeyPreview := True;

  FPathCache := TDictionary<HWND, string>.Create;
  FIconCache := TDictionary<HWND, HICON>.Create;

  FShellHookMsg := RegisterWindowMessage('SHELLHOOK');
  if FShellHookMsg <> 0 then
    RegisterShellHookWindow(Handle);


  // Set window styles to make it a tool window (hidden from standard Alt+Tab)
//  SetWindowLong(Handle, GWL_EXSTYLE, GetWindowLong(Handle, GWL_EXSTYLE) or WS_EX_TOOLWINDOW);
//  SetWindowPos(Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);

  // Al crear tu Form (antes de que sea visible):
  SetWindowLongPtr(Handle, GWL_EXSTYLE, GetWindowLongPtr(Handle, GWL_EXSTYLE) or WS_EX_LAYERED or WS_EX_TOOLWINDOW);
  SetLayeredWindowAttributes(Handle, 0, 255, LWA_ALPHA);  // alpha=0, DWM se encarga
  var DisableTransitions: BOOL := True;
  // Disables DWM window transition animations (show/hide, minimize, restore) for this window
  DwmSetWindowAttribute(Handle, 12 {DWMWA_TRANSITIONS_FORCEDISABLED}, @DisableTransitions, SizeOf(DisableTransitions){4});

    EnableNCShadow(Handle);
  UpdateColorization;

  FAudioSessionService := TAudioSessionService.Create;
  FAudioSessions := TListSessions.Create;

  attrparam := True;
  DwmSetWindowAttribute(Handle, DWMWA_EXCLUDED_FROM_PEEK, @attrparam , SizeOf(BOOL) );

  // Load volume icons
  // Load volume icons from resources, specifying the exact size we want to draw.
  const DesiredIconSize = 24;
  FIconMuted    := LoadImage(HInstance, 'SNDVOL-MUTED',  IMAGE_ICON, DesiredIconSize, DesiredIconSize, LR_DEFAULTCOLOR);
  FIconVolZero  := LoadImage(HInstance, 'SNDVOL-ZERO', IMAGE_ICON, DesiredIconSize, DesiredIconSize, LR_DEFAULTCOLOR);
  FIconVolOne   := LoadImage(HInstance, 'SNDVOL-ONE',  IMAGE_ICON, DesiredIconSize, DesiredIconSize, LR_DEFAULTCOLOR);
  FIconVolTwo   := LoadImage(HInstance, 'SNDVOL-TWO',  IMAGE_ICON, DesiredIconSize, DesiredIconSize, LR_DEFAULTCOLOR);
  FIconVolThree := LoadImage(HInstance, 'SNDVOL-THREE',IMAGE_ICON, DesiredIconSize, DesiredIconSize, LR_DEFAULTCOLOR);

  FSpeakerIconHovered := False;

  { Use the primary monitor rectangle for the preview }
  FMonitorRect := Rect(
    GetSystemMetrics(SM_XVIRTUALSCREEN),
    GetSystemMetrics(SM_YVIRTUALSCREEN),
    GetSystemMetrics(SM_XVIRTUALSCREEN) + GetSystemMetrics(SM_CXSCREEN),
    GetSystemMetrics(SM_YVIRTUALSCREEN) + GetSystemMetrics(SM_CYSCREEN));

  // Set the path to layout database configuration file
  FLayoutEngine := TLayoutEngine.Create(ExtractFilePath(Application.ExeName) + 'layouts.json');

  BuildPreview;
end;

procedure TfrmAppsSwitcher.FormDestroy(Sender: TObject);
begin
  if FShellHookMsg <> 0 then
    DeregisterShellHookWindow(Handle);

  { Prevent memory and GDI handle leaks when closing the app }
  FPreviewBitmap.Free;

  ClearThumbnails;
  FAppWindows.Free;
  FVisibleThumbnails.Free;

  // Iconos cacheados son compartidos/prestados (WM_GETICON, GetClassLongPtr,
  // LoadIcon IDI_APPLICATION): nunca DestroyIcon sobre handles ajenos.
  FPathCache.Free;
  FIconCache.Free;

  DestroyIcon(FIconMuted);
  DestroyIcon(FIconVolZero);
  DestroyIcon(FIconVolOne);
  DestroyIcon(FIconVolTwo);
  DestroyIcon(FIconVolThree);

  if FAudioSessions <> nil then
    FAudioSessions.Free;
  if FAudioSessionService <> nil then
    FAudioSessionService.Free;

  FLayoutEngine.Free;
end;

function LoadSourceBitmapFromFile(const APath: string): HBITMAP;
var
  wic: TWICImage;
  bmp: TBitmap;
  LComInit: HRESULT;
begin
  Result := 0;
  if not FileExists(APath) then Exit;

  { 1. Initialize COM for the current thread (required by TWICImage).
       This prevents CO_E_NOTINITIALIZED (0x800401F0) in background threads. }
  LComInit := CoInitialize(nil);
  try
    wic := TWICImage.Create;
    try
      try
        wic.LoadFromFile(APath);

        bmp := TBitmap.Create;
        try
          bmp.PixelFormat := pf32bit;
          bmp.Assign(wic);

          Result := bmp.Handle;
          bmp.ReleaseHandle;
        finally
          bmp.Free;
        end;
      except
        { Silently fail on unsupported/corrupted images to avoid thread crashes }
      end;
    finally
      wic.Free;
    end;
  finally
    { 2. Clean up COM only if this call initialized it (S_OK).
         S_FALSE means already initialized by the caller: do not uninitialize. }
    if LComInit = S_OK then
      CoUninitialize;
  end;
end;

procedure TfrmAppsSwitcher.ApplyPresetMenuClick(Sender: TObject);
var
  TargetHWND: HWND;
  PresetName: string;
  I: Integer;
begin
  if not (Sender is TMenuItem) then Exit;
  PresetName := TMenuItem(Sender).Caption;

  // If we clicked an item from the specific thumbnail context:
  if FSelectedAppIndex <> -1 then
  begin
    TargetHWND := FAppWindows[FSelectedAppIndex].HWND;
    FLayoutEngine.ApplyPresetToWindow(TargetHWND, PresetName);
  end
  else
  begin
    // Global layout change option: Apply layout to all currently visible windows
    for I := 0 to FVisibleThumbnails.Count - 1 do
    begin
      TargetHWND := FAppWindows[FVisibleThumbnails[I]].HWND;
      FLayoutEngine.ApplyPresetToWindow(TargetHWND, PresetName);
    end;
  end;

  Hide;
end;

procedure TfrmAppsSwitcher.BuildPreview;
var
  LMonitorRect: TRect;
begin
  { 1. Correctly get the primary monitor rectangle.
       SM_CXSCREEN/CYSCREEN represent the primary monitor, which always starts at (0, 0).
       Calling this in the main thread avoids potential thread-safety issues with Screen.PrimaryMonitor }
  LMonitorRect := Rect(0, 0, GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN));

  { 2. Offload work to a background task to prevent UI freezing }
  TTask.Run(
    procedure
//    const
//      PREVIEW_W = 854;  // 16:9 preview dimensions
//      PREVIEW_H = 480;
    var
     PREVIEW_W, PREVIEW_H: Integer;
      wallPath: string;
      position: TDesktopWallpaperPosition;
      hbmpRaw, hbmpFull, hbmpPreview: HBITMAP;
      hScreenDC, hdcSrc, hdcPrev: HDC;
      hOldSrc, hOldPrev: HGDIOBJ;
    begin
    { Dynamically size the cache to 50% of the screen.
        Provides a high-res texture for the OnPaint StretchDraw to work with. }
      PREVIEW_W := LMonitorRect.Width; // Max(854, LMonitorRect.Width div 2);
      PREVIEW_H := LMonitorRect.Height;//Max(480, LMonitorRect.Height div 2);

      { 3. Query actual position dynamically from the registry }
      position := ReadWallpaperPositionFromReg;

      if not ReadPolicyWallpaperPath(wallPath) then
        wallPath := GetCurrentWallpaperPath;

//      if wallPath = '' then
//      begin
//        TThread.Queue(nil, procedure
//        begin
//          if not Application.Terminated and Assigned(imgPreview) then
//            imgPreview.Picture.Assign(nil);
//        end);
//        Exit;
//      end;

      { 4. Load + create wallpaper bitmap at full monitor resolution }
      hbmpRaw := LoadSourceBitmapFromFile(wallPath);
      if hbmpRaw = 0 then Exit;
      try
        hbmpFull := CreateWallpaperBitmap(hbmpRaw, LMonitorRect, position);
      finally
        DeleteObject(hbmpRaw);
      end;

      if hbmpFull = 0 then Exit;

      { 5. Scale the full-res result down using GDI }
      hbmpPreview := 0;
      try
        hScreenDC := GetDC(0);
        try
          { Fix DC Leak: The Device Context is now cleanly released }
          hbmpPreview := CreateCompatibleBitmap(hScreenDC, PREVIEW_W, PREVIEW_H);
        finally
          ReleaseDC(0, hScreenDC);
        end;

        if hbmpPreview <> 0 then
        begin
          hdcSrc  := CreateCompatibleDC(0);
          hdcPrev := CreateCompatibleDC(0);
          try
            hOldSrc  := SelectObject(hdcSrc,  hbmpFull);
            hOldPrev := SelectObject(hdcPrev, hbmpPreview);

            SetStretchBltMode(hdcPrev, HALFTONE);
            SetBrushOrgEx(hdcPrev, 0, 0, nil);

            StretchBlt(hdcPrev, 0, 0, PREVIEW_W, PREVIEW_H,
                       hdcSrc, 0, 0, LMonitorRect.Width, LMonitorRect.Height, SRCCOPY);

            SelectObject(hdcSrc,  hOldSrc);
            SelectObject(hdcPrev, hOldPrev);
          finally
            DeleteDC(hdcSrc);
            DeleteDC(hdcPrev);
          end;

          { 6. Update UI safely in the main thread }
          TThread.Queue(nil,
            procedure
            begin
              { Safeguard against leaks if the app closes before Queue runs }
              if Application.Terminated then
              begin
                DeleteObject(hbmpPreview);
                Exit;
              end;

              { Initialize our form-level cache bitmap if it doesn't exist yet }
              if not Assigned(FPreviewBitmap) then
                FPreviewBitmap := TBitmap.Create;

              try
                { Steal the GDI handle to update our cached bitmap efficiently }
                FPreviewBitmap.Handle := hbmpPreview;

                { Force the form to fire its OnPaint event to display the new image }
                Invalidate;
              except
                DeleteObject(hbmpPreview); // Fallback cleanup if Handle assignment fails
              end;
            end);
        end;
      finally
        DeleteObject(hbmpFull);
      end;
    end);

end;

procedure TfrmAppsSwitcher.CleanupCaches;
var
  Key: HWND;
  KeysToPrune: TArray<HWND>;
begin
  // 1. Depurar el caché de rutas ejecutables
  KeysToPrune := FPathCache.Keys.ToArray;
  for Key in KeysToPrune do
  begin
    if not IsWindow(Key) then
      FPathCache.Remove(Key);
  end;

  // 2. Depurar el caché de iconos (sin destruir el HICON compartido)
  KeysToPrune := FIconCache.Keys.ToArray;
  for Key in KeysToPrune do
  begin
    if not IsWindow(Key) then
      FIconCache.Remove(Key);
  end;
end;

procedure TfrmAppsSwitcher.ClearThumbnails;
var
  i: Integer;
  AppInfo: TAppWindowInfo;
begin
//  for i in FVisibleThumbnails do
  for i := 0 to FAppWindows.Count - 1 do
  begin
    AppInfo := FAppWindows[i];
    if AppInfo.Thumbnail <> 0 then
    begin
      DwmUnregisterThumbnail(AppInfo.Thumbnail);
      AppInfo.Thumbnail := 0;
      FAppWindows[i] := AppInfo;
    end;
  end;
  FVisibleThumbnails.Clear;
end;

//procedure TfrmAppsSwitcher.FormShow(Sender: TObject);
//var
//  WorkArea: TRect;
//begin
//  // Hide the main application icon from the taskbar
//  ShowWindow(Application.Handle, SW_HIDE);
//
////  Self.BoundsRect := Screen.MonitorFromWindow(Handle).WorkareaRect;
//  WorkArea := Screen.MonitorFromWindow(Handle).BoundsRect;
//  SetBounds(WorkArea.Left, WorkArea.Top, WorkArea.Width, WorkArea.Height);
//
////  if not FInitialized then
////  begin
//    FScrollOffset := 0;
////    DisableLivePreview;
////    EnableLivePreview(GetForegroundWindow);
//    EnumerateAndListApps;
////    FInitialized := True;
////  end
////  else
////  begin
////    UpdateThumbnailLayout;
////  end;
//
//  RefreshTimer.Enabled := True;
//  UpdateColorization;
//end;
procedure TfrmAppsSwitcher.FormShow(Sender: TObject);
var
  TargetArea: TRect;
begin
////  DwmpActivateLivePreview(True, 0, GetDesktopWindow, LPT_SUPERBAR, 0); jajajja esto muestra el escritorio persistentemente
  // Hide the main application icon from the taskbar
  ShowWindow(Application.Handle, SW_HIDE);

  UpdateColorization;

  // 1. Obtener el área objetivo (BoundsRect = FullScreen, WorkareaRect = sin barra de tareas)
  TargetArea := Screen.MonitorFromWindow(Handle).BoundsRect;

  // 2. Anular cualquier maximizado previo que retrase el resize
  WindowState := wsNormal;

  // 3. Posicionar el form
  SetBounds(TargetArea.Left, TargetArea.Top, TargetArea.Width, TargetArea.Height);

  // 4. FORZAR LA ACTUALIZACIÓN SÍNCRONA DE LAS DIMENSIONES
  Self.ClientWidth := TargetArea.Width;
  Self.ClientHeight := TargetArea.Height;

  FScrollOffset := 0;

  // Activamos el refresco para listado inicial
  FForceRefresh := True;

  // Ahora el layout se calculará usando (ej. 2560x1440) en lugar de (556x422)
  EnumerateAndListApps(True);

  RefreshTimer.Enabled := True;

FMonitorRect := Rect(
GetSystemMetrics(SM_XVIRTUALSCREEN),
GetSystemMetrics(SM_YVIRTUALSCREEN),
GetSystemMetrics(SM_XVIRTUALSCREEN) + GetSystemMetrics(SM_CXSCREEN),
GetSystemMetrics(SM_YVIRTUALSCREEN) + GetSystemMetrics(SM_CYSCREEN));
  BuildPreview;
end;

function TfrmAppsSwitcher.GetCloseButtonRectForApp(Index: Integer): TRect;
var
  AppInfo: TAppWindowInfo;
  TitleTopY: Integer;
begin
  Result := Rect(0,0,0,0);
  if (Index < 0) or (Index >= FAppWindows.Count) then Exit;

  AppInfo := FAppWindows[Index];

  if FTitlePosition = tpBelow then
    TitleTopY := AppInfo.DestinationRect.Bottom + (TITLE_AREA_TOTAL_HEIGHT - TITLE_TEXT_HEIGHT)
  else
    TitleTopY := AppInfo.DestinationRect.Top - TITLE_AREA_TOTAL_HEIGHT + (TITLE_AREA_TOTAL_HEIGHT - TITLE_TEXT_HEIGHT);

  Result.Top := TitleTopY;
  Result.Bottom := Result.Top + TITLE_TEXT_HEIGHT;
  Result.Right := AppInfo.DestinationRect.Right;
  Result.Left := Result.Right - TITLE_TEXT_HEIGHT;
end;

function TfrmAppsSwitcher.GetSpeakerRectForApp(Index: Integer): TRect;
var
  AppInfo: TAppWindowInfo;
  TitleTopY: Integer;
  CurrentDrawX: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (Index < 0) or (Index >= FAppWindows.Count) then Exit;

  AppInfo := FAppWindows[Index];
  if AppInfo.AudioState = asNone then Exit;

  if FTitlePosition = tpBelow then
    TitleTopY := AppInfo.DestinationRect.Bottom + (TITLE_AREA_TOTAL_HEIGHT - TITLE_TEXT_HEIGHT)
  else
    TitleTopY := AppInfo.DestinationRect.Top - TITLE_AREA_TOTAL_HEIGHT + (TITLE_AREA_TOTAL_HEIGHT - TITLE_TEXT_HEIGHT);

  CurrentDrawX := AppInfo.DestinationRect.Left;

  if AppInfo.Icon <> 0 then
  begin
    CurrentDrawX := CurrentDrawX + ICON_SIZE + ICON_TEXT_MARGIN;
  end;

  Result.Left := CurrentDrawX;
  Result.Top := TitleTopY;
  Result.Right := Result.Left + TITLE_TEXT_HEIGHT;
  Result.Bottom := Result.Top + TITLE_TEXT_HEIGHT;
end;

function TfrmAppsSwitcher.GetTargetExecutablePath(HWND: HWND): string;
var
  ProcessID: DWORD;
  hProcess: THandle;
begin
  Result := '';
  if HWND = 0 then Exit;

  GetWindowThreadProcessId(HWND, @ProcessID);
  if ProcessID = 0 then Exit;

  hProcess := SafeOpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ProcessID);
  if hProcess <> 0 then
  try
    SafeGetProcessImageName(hProcess, Result);
  finally
    CloseHandle(hProcess);
  end;
end;

procedure TfrmAppsSwitcher.LocateExe1Click(Sender: TObject);
begin
  Hide;
  if FSelectedAppIndex = -1 then Exit;
  OpenWindowExecutable(FAppWindows[FSelectedAppIndex].HWND);

end;

procedure TfrmAppsSwitcher.CloseApp(Index: Integer);
var
  TargetHWND: HWND;
begin
  if (Index < 0) or (Index >= FAppWindows.Count) then Exit;
  TargetHWND := FAppWindows[Index].HWND;
  Hide;
  SwitchToThisWindowEx(TargetHWND);
  // PostMessage is generally safer as it doesn't wait for the target app to respond.
  PostMessage(TargetHWND, WM_CLOSE, 0, 0);

  // The main timer will eventually detect the closed window and refresh the list.
  // We can force an earlier check if desired, but it's not strictly necessary.
  // EnumerateAndListApps;

end;

procedure TfrmAppsSwitcher.CreateParams(var Params: TCreateParams);
begin
   inherited;
  // Use a unique class name to avoid conflicts
  Params.WinClassName := 'TaskViewCloneForm';
  // Prevent the form from showing up in the Alt+Tab menu
  Params.ExStyle := Params.ExStyle or WS_EX_TOOLWINDOW;
end;

procedure TfrmAppsSwitcher.DrawDesktop;
var
  ThumbProps: DWM_THUMBNAIL_PROPERTIES;
  ThumbSize: SIZE;
  LHDesktop: HWND;
begin
  LHDesktop := GetShellWindow;

  if ThumbDesktop <> 0 then
    DwmUnregisterThumbnail(ThumbDesktop);

  {$IFDEF VER370}
  if Succeeded(DwmRegisterThumbnail(Handle, LHDesktop, @ThumbDesktop)) then
  {$ELSE}
  if Succeeded(DwmRegisterThumbnail(Handle, LHDesktop, ThumbDesktop)) then
  {$ENDIF}
  begin
    DwmQueryThumbnailSourceSize(ThumbDesktop, @ThumbSize);
    if (ThumbSize.cx <> 0) and (ThumbSize.cy <> 0) then
    begin
      ThumbProps.dwFlags := DWM_TNP_SOURCECLIENTAREAONLY
                            or DWM_TNP_VISIBLE
                            or DWM_TNP_OPACITY
                            or DWM_TNP_RECTDESTINATION;
      ThumbProps.fSourceClientAreaOnly := False;
      ThumbProps.fVisible := True;
      ThumbProps.opacity := 255;
      ThumbProps.rcDestination := BoundsRect;

      DwmUpdateThumbnailProperties(ThumbDesktop, ThumbProps);
    end;
  end;
end;

procedure TfrmAppsSwitcher.DropFileTarget1DragOver(Sender: TObject;
  ShiftState: TShiftState; APoint: TPoint; var Effect: LongInt);
begin
  if Visible then
    tmrDragging.Enabled := True;
  FormMouseMove(Sender, ShiftState, APoint.X, APoint.Y);
end;

procedure TfrmAppsSwitcher.DropFileTarget1Drop(Sender: TObject;
  ShiftState: TShiftState; APoint: TPoint; var Effect: LongInt);
begin
  tmrDragging.Enabled := False;
  MessageDlg('Sorry, files can''t be dropped here!'#13#13'You have to stop moving the mouse and wait until it switches to that application, then you can drop there.',mtInformation,[mbOK],0);
end;


//// new helpers
//function IsValidTaskSwitcherWindow(hWnd: HWND; const Title: string; Icon: HICON;
//  const SourceSize: TSize): Boolean;
//var
//  ClassName: array[0..255] of Char;
//begin
//  Result := False;
//
//  // Must have a non-empty title
//  if Trim(Title) = '' then Exit;
//
//  // Must have an icon (apps without icons are usually system/background windows)
//  if Icon = 0 then Exit;
//
//  // Must have valid thumbnail dimensions
//  if (SourceSize.cx <= 0) or (SourceSize.cy <= 0) then Exit;
//
//  // Exclude extremely small windows (likely hidden UI elements)
//  if (SourceSize.cx < 100) or (SourceSize.cy < 50) then Exit;
//
//  // OPTIONAL: Exclude certain window classes known to be problematic
//  if GetClassName(hWnd, ClassName, Length(ClassName)) > 0 then
//  begin
//    var ClsName := string(ClassName);
//    // Exclude Windows shell elements, tooltips, etc.
//    if SameText(ClsName, 'Windows.UI.Core.CoreWindow') or
//       SameText(ClsName, 'tooltips_class32') or
//       SameText(ClsName, 'SysShadow') or
//       SameText(ClsName, 'Shell_TrayWnd') or
//       StartsText('IME', ClsName) then
//      Exit;
//  end;
//
//  Result := True;
//end;

const
  DWMWA_CLOAKED         = 14;   // DwmGetWindowAttribute attribute
  DWM_CLOAKED_APP       = $01;
  DWM_CLOAKED_SHELL     = $02;
  DWM_CLOAKED_INHERITED = $04;

  WINDOW_BAND_DESKTOP   = 0;
  WINDOW_BAND_NORMAL    = 1;
  WINDOW_BAND_TOPMOST   = 2;
  WM_NULL = $00;

type
  TGetWindowBand        = function(hwnd: HWND; out band: DWORD): BOOL; stdcall;
  TIsShellManagedWindow = function(hwnd: HWND): BOOL; stdcall;

var
  _GetWindowBand        : TGetWindowBand = nil;
  _IsShellManagedWindow : TIsShellManagedWindow = nil;
  _TrayHwnd             : HWND = 0;
  _DesktopHwnd          : HWND = 0;
  _GhostAtom            : WORD = 0;
  _AltTabInitialized    : Boolean = False;

procedure InitAltTabSettings;
var
  hU32: HMODULE;
  wcx : TWndClassW;
begin
  if _AltTabInitialized then Exit;
  _AltTabInitialized := True;

  hU32 := GetModuleHandleW('user32.dll');
  if hU32 <> 0 then
  begin
    @_GetWindowBand        := GetProcAddress(hU32, 'GetWindowBand');
    @_IsShellManagedWindow := GetProcAddress(hU32, 'IsShellManagedWindow');
  end;

  if GetClassInfoW(0, 'Ghost', wcx) then
    _GhostAtom := GetClassWord(FindWindow('Ghost', nil), GCW_ATOM)
  else
    _GhostAtom := 0;

  _TrayHwnd    := FindWindowW('Shell_TrayWnd', nil);
  _DesktopHwnd := GetDesktopWindow;
end;

function IsEligibleBand(hwnd: HWND): Boolean;
var
  band: DWORD;
begin
  if not Assigned(_GetWindowBand) then
  begin
    Result := True;
    Exit;
  end;
  Result := _GetWindowBand(hwnd, band) and ((band = 1) or (band = 2));
end;

function IsShellInternal(hwnd: HWND): Boolean;
begin
  Result := Assigned(_IsShellManagedWindow)
    and _IsShellManagedWindow(hwnd)
    and (GetPropW(hwnd, 'Microsoft.Windows.ShellManagedWindowAsNormalWindow') = 0);
end;
  
function IsGhostWindow(hwnd: HWND): Boolean;
var
  buf: array[0..63] of WideChar;
begin
  GetClassNameW(hwnd, buf, Length(buf));
  Result := lstrcmpiW(buf, 'Ghost') = 0;
end;

function IsWindowCloaked(hwnd: HWND): Boolean;
var
  cloakedVal: DWORD;
begin
  cloakedVal := 0;
  Result := Succeeded(SafeDwmGetWindowAttribute(hwnd, DWMWA_CLOAKED,
              @cloakedVal, SizeOf(cloakedVal)))
            and (cloakedVal <> 0);
end;

function ShouldShowInAltTab(ahwnd: HWND; ExcludeCloaked: Boolean): Boolean;
var
  exStyle : DWORD;
  lowner  : HWND;
begin
  Result := False;

  if not IsWindow(ahwnd) then Exit;
  if not IsEligibleBand(ahwnd) then Exit;
  if IsShellInternal(ahwnd) then Exit;
  if (ahwnd = _TrayHwnd) or (ahwnd = _DesktopHwnd) then Exit;
  if not IsWindowVisible(ahwnd) then Exit;
  if IsGhostWindow(ahwnd) then Exit;
  if GetPropW(ahwnd, 'ITaskList_Deleted') <> 0 then Exit;
  if ExcludeCloaked and IsWindowCloaked(ahwnd) then Exit;

  exStyle := GetWindowLongW(ahwnd, GWL_EXSTYLE);
  if (exStyle and WS_EX_TOOLWINDOW) <> 0 then Exit;

  lowner := GetWindow(ahwnd, GW_OWNER);
  if (lowner <> 0) and ((exStyle and WS_EX_APPWINDOW) = 0) then Exit;

  Result := True;
end;

type
  PEnumState = ^TEnumState;
  TEnumState = record
    List           : TList<HWND>;
    ExcludeCloaked : Boolean;
  end;

function EnumAltTabProc(hwnd: HWND; lParam: LPARAM): BOOL; stdcall;
var
  state : PEnumState;
begin
  Result := True;
  state := PEnumState(lParam);

  if not ShouldShowInAltTab(hwnd, state.ExcludeCloaked) then Exit;

  state.List.Add(hwnd);
end;

procedure TfrmAppsSwitcher.EnumerateAndListApps(Force: Boolean);
const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;
var
  NewWindowHandles: TList<HWND>;
  FilteredHandles: TList<HWND>;
  ForegroundWindow: HWND;
  TargetImagePath, WindowExePath: string;
  i, j, k: Integer;
  ForegroundIndex: Integer;
  ForegroundHwndToMove: HWND;
  HasChanged: Boolean;

  MatchingSessions: TList<PAudioSession>;
  foundMuted, foundUnmuted: Boolean;

  AppInfo: TAppWindowInfo;
  WindowText: array[0..512] of Char;
  lResult: INT_PTR;

  state: TEnumState;
  hProcess: THandle;
  CurrentProcessID: DWORD;

  function ShouldIncludeWindow(HWND: HWND): Boolean;
  var
    CurrentPID: DWORD;
    hProc: THandle;
    CurrentExePath: string;
  begin
    Result := False;
    case FFilterMode of
      wfmAll:
        Result := True;
      wfmForegroundProcess:
        begin
          if TargetImagePath = '' then Exit;
          GetWindowThreadProcessId(HWND, @CurrentPID);
          hProc := SafeOpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, CurrentPID);
          if hProc <> 0 then
          try
            if SafeGetProcessImageName(hProc, CurrentExePath) then
              Result := SameText(CurrentExePath, TargetImagePath);
          finally
            CloseHandle(hProc);
          end;
        end;
      wfmSpecificProcess:
        begin
          if FTargetExecutablePath = '' then Exit;
          GetWindowThreadProcessId(HWND, @CurrentPID);
          hProc := SafeOpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, CurrentPID);
          if hProc <> 0 then
          try
            if SafeGetProcessImageName(hProc, CurrentExePath) then
              Result := SameText(CurrentExePath, FTargetExecutablePath);
          finally
            CloseHandle(hProc);
          end;
        end;
    end;
  end;

  // Resolución optimizada de la ruta del ejecutable
  function GetCachedExecutablePath(A_HWND: HWND): string;
  begin
    if not FPathCache.TryGetValue(A_HWND, Result) then
    begin
      Result := GetTargetExecutablePath(A_HWND); // Extrae usando OpenProcess (una sola vez)
      if Result <> '' then
        FPathCache.Add(A_HWND, Result);
    end;
  end;

  // Obtención optimizada del Icono de la ventana
  function GetCachedWindowIcon(A_HWND: HWND): HICON;
  begin
    if not FIconCache.TryGetValue(A_HWND, Result) then
    begin
      Result := GetWindowIcon(A_HWND);
      // Si no se pudo obtener ningún icono, usamos uno genérico de la aplicación
      if Result = 0 then
        Result := LoadIcon(0, IDI_APPLICATION);

      FIconCache.Add(A_HWND, Result);
    end;
  end;

begin
  FAudioSessionService.RefreshAudioSessions;
  FAudioSessions.ClearAndFree;
  FAudioSessionService.GetAudioSessions(FAudioSessions);

  TargetImagePath := '';
  ForegroundWindow := GetForegroundWindow();
  
  if FFilterMode = wfmForegroundProcess then
  begin
    if (ForegroundWindow <> 0) and (ForegroundWindow <> Self.Handle) then
      TargetImagePath := GetCachedExecutablePath(ForegroundWindow); //GetTargetExecutablePath(ForegroundWindow);

    if TargetImagePath  = '' then
    begin
      ClearThumbnails;
      FAppWindows.Clear;
      UpdateThumbnailLayout;
      Hide;
      Exit;
    end;
  end
  else if FFilterMode = wfmSpecificProcess then
  begin
    if FTargetExecutablePath = '' then
    begin
      if FTargetWindowHandle <> 0 then
        FTargetExecutablePath := GetCachedExecutablePath(FTargetWindowHandle); //GetTargetExecutablePath(FTargetWindowHandle);

      if FTargetExecutablePath = '' then
      begin
        ClearThumbnails;
        FAppWindows.Clear;
        UpdateThumbnailLayout;
        Hide;
        Exit;
      end;
    end;
  end;

  NewWindowHandles := TList<HWND>.Create;
  try
    InitAltTabSettings;

    state.List := NewWindowHandles;
    state.ExcludeCloaked := True;

    EnumWindows(@EnumAltTabProc, LPARAM(@state));

    // Reordenar ventana en primer plano
    ForegroundIndex := NewWindowHandles.IndexOf(ForegroundWindow);
    if ForegroundIndex > 0 then
    begin
      ForegroundHwndToMove := NewWindowHandles[ForegroundIndex];
      NewWindowHandles.Delete(ForegroundIndex);
      NewWindowHandles.Insert(0, ForegroundHwndToMove);
    end;

    FilteredHandles := TList<HWND>.Create;
    FilteredHandles.Capacity := NewWindowHandles.Count;
    try
      for i := 0 to NewWindowHandles.Count - 1 do
      begin
        if ShouldIncludeWindow(NewWindowHandles[i]) then
          FilteredHandles.Add(NewWindowHandles[i]);
      end;

      if FilteredHandles.Count = 0 then
      begin
        if FAppWindows.Count > 0 then
        begin
          ClearThumbnails;
          FAppWindows.Clear;
          UpdateThumbnailLayout;
        end;
        Hide;
        Exit;
      end;

      HasChanged := False;
      if FilteredHandles.Count <> FAppWindows.Count then
        HasChanged := True
      else
      begin
        for i := 0 to FAppWindows.Count - 1 do
        begin
          if FAppWindows[i].HWND <> FilteredHandles[i] then
          begin
            HasChanged := True;
            Break;
          end;
        end;
      end;

      // MODIFICACIÓN AQUÍ: Si "Force" es True, ignoramos el caché de "HasChanged" y reconstruimos
      if (not HasChanged) and (not Force) then Exit;

      ClearThumbnails;
      FAppWindows.Clear;
      MatchingSessions := TList<PAudioSession>.Create;
      try
        for i := 0 to FilteredHandles.Count - 1 do
        begin
          FillChar(AppInfo, SizeOf(TAppWindowInfo), 0);
          AppInfo.HWND := FilteredHandles[i];
          
          var isHungApp: Boolean := IsHungAppWindow2(AppInfo.HWND, 10);
          
          if isHungApp then
          begin
            AppInfo.Title := '[Not Responding]';
            AppInfo.Icon := GetClassLongPtr(AppInfo.HWND, GCL_HICON);
            if AppInfo.Icon = 0 then
              AppInfo.Icon := GetClassLongPtr(AppInfo.HWND, GCL_HICONSM);
            if AppInfo.Icon = 0 then
              AppInfo.Icon := LoadIcon(0, IDI_APPLICATION);
            
            AppInfo.Thumbnail := 0;
            AppInfo.SourceSize.cx := 800; // Fake size to pass valid checks
            AppInfo.SourceSize.cy := 600;
          end
          else
          begin
            lResult := 0;
            //if SendMessageTimeout(AppInfo.HWND, WM_GETTEXT, Length(WindowText), LPARAM(@WindowText),
//               SMTO_ABORTIFHUNG or SMTO_BLOCK, 50, @lResult) = 0 then
            if GetWindowText(AppInfo.HWND, WindowText, Length(WindowText)) > 0 then
              AppInfo.Title := WindowText
            else if IsHungAppWindow(AppInfo.HWND) then
              AppInfo.Title := '[Not Responding] ' + IntToHex(AppInfo.HWND, 8)
            else
              AppInfo.Title := '';

            AppInfo.Icon := GetCachedWindowIcon(AppInfo.HWND);

            var hr := SafeDwmRegisterThumbnail(Self.Handle, AppInfo.HWND, AppInfo.Thumbnail);
            if Succeeded(hr) then
            begin
              SafeDwmQueryThumbnailSourceSize(AppInfo.Thumbnail, AppInfo.SourceSize);
            end;
          end;

//          if not IsValidTaskSwitcherWindow(AppInfo.HWND, AppInfo.Title, AppInfo.Icon, AppInfo.SourceSize) then
//          begin
//            if AppInfo.Thumbnail <> 0 then
//              DwmUnregisterThumbnail(AppInfo.Thumbnail);
//            Continue;
//          end;

        MatchingSessions.Clear;
        GetWindowThreadProcessId(AppInfo.HWND, @CurrentProcessID);
        hProcess := SafeOpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, CurrentProcessID);
        if hProcess <> 0 then
        try
          if SafeGetProcessImageName(hProcess, WindowExePath) then
          begin
            for j := 0 to FAudioSessions.Count - 1 do
            begin
              if SameText(WindowExePath, FAudioSessions[j].ExecutablePath) then
              begin
                MatchingSessions.Add(FAudioSessions[j]);
              end;
            end;
          end;
        finally
          CloseHandle(hProcess);
        end;

        if MatchingSessions.Count = 0 then
        begin
          AppInfo.AudioState := asNone;
          AppInfo.Volume := 0.0;
        end
        else
        begin
          foundMuted := False;
          foundUnmuted := False;
          AppInfo.Volume := 0.0;
          for k := 0 to MatchingSessions.Count - 1 do
          begin
            if MatchingSessions[k].IsMuted then
              foundMuted := True
            else
            begin
              foundUnmuted := True;
              if AppInfo.Volume = 0.0 then
                AppInfo.Volume := MatchingSessions[k].Volume;
            end;
          end;

          if foundMuted and foundUnmuted then
            AppInfo.AudioState := asMixed
          else if foundMuted then
            AppInfo.AudioState := asMuted
          else
            AppInfo.AudioState := asUnmuted;
        end;

        FAppWindows.Add(AppInfo);
      end;
    finally
      MatchingSessions.Free;
    end;
    
    finally
      FilteredHandles.Free;
    end;

  finally
    NewWindowHandles.Free;
  end;

  UpdateThumbnailLayout;
end;


procedure TfrmAppsSwitcher.UpdateThumbnailLayout;
const
  MIN_HEIGHT_PERCENTAGE = 0.12;
  HORIZONTAL_MARGIN = 20;
  VERTICAL_MARGIN = 20;
  TITLE_AREA_HEIGHT = 28;
var
  i, j: Integer; // Variables for the main procedure's loops
  ThumbProps: DWM_THUMBNAIL_PROPERTIES;
  AppInfo: TAppWindowInfo;
  MinThumbHeight, TargetThumbHeight, BestFitHeight: Integer;
  CurrentX, CurrentY: Integer;
  hr: HRESULT;

  TotalContentHeight: Integer;
  StartY: Integer;
  VisibleRowCount: Integer;


  // --- Helper Procedures ---
  procedure Log(const Msg: string);
  begin
    if Assigned(Memo1) and Memo1.Visible then
      Memo1.Lines.Add(Msg);
  end;

  procedure CalculateLayout(AHeight: Integer; Rows: TList<TRowInfo>);
  var
    i: Integer;
    CurrentRow: TRowInfo;
    ThumbWidth: Integer;
    TempAppInfo: TAppWindowInfo;
  begin
    for i := 0 to Rows.Count - 1 do
      Rows[i].ThumbnailIndices.Free;
    Rows.Clear;

    if FAppWindows.Count = 0 then Exit;

    CurrentRow.ThumbnailIndices := TList<Integer>.Create;
    CurrentX := HORIZONTAL_MARGIN;

    for i := 0 to FAppWindows.Count - 1 do
    begin
      TempAppInfo := FAppWindows[i];
      if TempAppInfo.SourceSize.cy > 0 then
      begin
        ThumbWidth := Round(AHeight * (TempAppInfo.SourceSize.cx / TempAppInfo.SourceSize.cy));
        if (CurrentX + ThumbWidth > ClientWidth - HORIZONTAL_MARGIN) and (CurrentX > HORIZONTAL_MARGIN) then
        begin
          CurrentRow.TotalWidth := CurrentX - HORIZONTAL_MARGIN * 2;
          Rows.Add(CurrentRow);
          CurrentRow.ThumbnailIndices := TList<Integer>.Create;
          CurrentX := HORIZONTAL_MARGIN;
        end;
        CurrentRow.ThumbnailIndices.Add(i);
        CurrentX := CurrentX + ThumbWidth + HORIZONTAL_MARGIN;
      end;
    end;
    CurrentRow.TotalWidth := CurrentX - HORIZONTAL_MARGIN * 2;
    Rows.Add(CurrentRow);
  end;

var
  LayoutRows: TList<TRowInfo>;
  NumRowsForLayout: Integer;
  ThumbWidth, RowOffsetX: Integer;
  PagingIsNeeded: Boolean;
  AppIndex: Integer;
  ThumbTop: Integer;
begin
  ClearThumbnails;

//  DrawDesktop;

  if Assigned(Memo1) and Memo1.Visible then
    Memo1.Clear;

  Log('--- UpdateThumbnailLayout Starting ---');
  Log(Format('Found %d windows to process.', [FAppWindows.Count]));

  if FAppWindows.Count = 0 then
  begin
    Log('No windows. Exiting.');
    Invalidate;
    Exit;
  end;

// --- FIX 2: PRE-PROCESSING STEP ---
  // Ensure all thumbnails are registered and have their sizes before any calculations.
  Log('--- Pre-processing: Registering thumbnails and getting sizes ---');
  for i := 0 to FAppWindows.Count - 1 do
  begin
    AppInfo := FAppWindows[i];

    if IsHungAppWindow2(AppInfo.HWND) then
    begin
      Log(Format('Skipping unresponsive window "%s"', [AppInfo.Title]));
      Continue;
    end;

    if AppInfo.Thumbnail = 0 then
    begin
      Log(Format('Missing thumbnail for "%s", re-registering', [AppInfo.Title]));
      hr := SafeDwmRegisterThumbnail(Self.Handle, AppInfo.HWND, AppInfo.Thumbnail);
      if Succeeded(hr) then
        SafeDwmQueryThumbnailSourceSize(AppInfo.Thumbnail, AppInfo.SourceSize);
    end
    else if (AppInfo.SourceSize.cx = 0) or (AppInfo.SourceSize.cy = 0) then
    begin
      // Re-query: DWM pudo no tener el tamaño listo en el último tick
      SafeDwmQueryThumbnailSourceSize(AppInfo.Thumbnail, AppInfo.SourceSize);
    end;

    // Fallback provisorio para que el motor de renderizado y el Layout Grid
    // no descarten la ventana ni fallen por división entre 0.
    if (AppInfo.SourceSize.cx = 0) or (AppInfo.SourceSize.cy = 0) then
    begin
      AppInfo.SourceSize.cx := 800;
      AppInfo.SourceSize.cy := 600;
    end;

    FAppWindows[i] := AppInfo;
    Log(Format('Thumbnail for "%s": Size %dx%d', [AppInfo.Title, AppInfo.SourceSize.cx, AppInfo.SourceSize.cy]));
  end;
  Log('--- Pre-processing Finished ---');

  LayoutRows := TList<TRowInfo>.Create;
  try
    Log(Format('Form ClientSize: %d x %d', [ClientWidth, ClientHeight]));

    MinThumbHeight := Round(Screen.Height * MIN_HEIGHT_PERCENTAGE);
    Log(Format('Calculated MinThumbHeight: %dpx', [MinThumbHeight]));

    BestFitHeight := 0;
    PagingIsNeeded := True;

    for i := 1 to FAppWindows.Count do
    begin
      TargetThumbHeight := (ClientHeight - (i * TITLE_AREA_HEIGHT) - (i + 1) * VERTICAL_MARGIN) div i;
      if TargetThumbHeight < MinThumbHeight then
      begin
        Log(Format('Sizing loop stopped: TargetHeight %d < MinHeight %d', [TargetThumbHeight, MinThumbHeight]));
        Break;
      end;
      CalculateLayout(TargetThumbHeight, LayoutRows);
      NumRowsForLayout := LayoutRows.Count;
      if NumRowsForLayout <= i then
      begin
        BestFitHeight := TargetThumbHeight;
        PagingIsNeeded := False;
        Log(Format('Found single-page BestFitHeight: %dpx for %d rows', [BestFitHeight, NumRowsForLayout]));
        Break;
      end;
    end;

    if PagingIsNeeded then
    begin
      if FAppWindows.Count < 6 then TargetThumbHeight := Round(Screen.Height * 0.40)
      else if FAppWindows.Count < 12 then TargetThumbHeight := Round(Screen.Height * 0.25)
      else TargetThumbHeight := Round(Screen.Height * 0.18);
      BestFitHeight := Max(TargetThumbHeight, MinThumbHeight);
      Log(Format('Paging needed. Using heuristic height: %dpx', [BestFitHeight]));
    end;

    TargetThumbHeight := BestFitHeight;
    CalculateLayout(TargetThumbHeight, LayoutRows);
    Log(Format('Final layout calculated with %d rows.', [LayoutRows.Count]));

    VisibleRowCount := 0;
    TotalContentHeight := 0;

     for i := 0 to LayoutRows.Count - 1 do
    begin
      // Skip rows before scroll offset
      if (LayoutRows[i].ThumbnailIndices.Count > 0) and
         (LayoutRows[i].ThumbnailIndices[0] < FScrollOffset) then
        Continue;

      // Check if this row would fit
      if TotalContentHeight + TargetThumbHeight + TITLE_AREA_HEIGHT + VERTICAL_MARGIN > ClientHeight then
        Break;

      VisibleRowCount := VisibleRowCount + 1;
      TotalContentHeight := TotalContentHeight + TargetThumbHeight + TITLE_AREA_HEIGHT + VERTICAL_MARGIN;
    end;

    // Add initial margin
    TotalContentHeight := TotalContentHeight + VERTICAL_MARGIN;

    // Determine starting Y based on vertical alignment
    case FVerticalAlignment of
      vaTop:
        StartY := VERTICAL_MARGIN;
      vaCenter:
        StartY := Max(VERTICAL_MARGIN, (ClientHeight - TotalContentHeight) div 2);
      vaBottom:
        StartY := Max(VERTICAL_MARGIN, ClientHeight - TotalContentHeight - VERTICAL_MARGIN);
    end;

    Log(Format('Vertical alignment: TotalHeight=%d, StartY=%d, VisibleRows=%d',
      [TotalContentHeight, StartY, VisibleRowCount]));

    // CHANGED: Start from calculated StartY instead of fixed VERTICAL_MARGIN
    CurrentY := StartY;
//    CurrentY := VERTICAL_MARGIN;
    for i := 0 to LayoutRows.Count - 1 do
    begin
      if (LayoutRows[i].ThumbnailIndices.Count > 0) and (LayoutRows[i].ThumbnailIndices[0] < FScrollOffset) then
        Continue;
      if CurrentY + TargetThumbHeight + TITLE_AREA_HEIGHT > ClientHeight then Break;

      Log(Format('-- Processing Row %d --', [i]));
      case FAlignment of
        taLeft: RowOffsetX := HORIZONTAL_MARGIN;
        taCenter: RowOffsetX := (ClientWidth - LayoutRows[i].TotalWidth) div 2;
        taRight: RowOffsetX := ClientWidth - LayoutRows[i].TotalWidth - HORIZONTAL_MARGIN;
      else RowOffsetX := HORIZONTAL_MARGIN;
      end;
      CurrentX := RowOffsetX;

      for j := 0 to LayoutRows[i].ThumbnailIndices.Count - 1 do
      begin
        AppIndex := LayoutRows[i].ThumbnailIndices[j];
        FVisibleThumbnails.Add(AppIndex);
        AppInfo := FAppWindows[AppIndex];

        if (AppInfo.Thumbnail <> 0) and (AppInfo.SourceSize.cy > 0) then
        begin
          ThumbWidth := Round(TargetThumbHeight * (AppInfo.SourceSize.cx / AppInfo.SourceSize.cy));

          if FTitlePosition = tpAbove then
            ThumbTop := CurrentY + TITLE_AREA_HEIGHT
          else
            ThumbTop := CurrentY;

          AppInfo.DestinationRect := Rect(CurrentX, ThumbTop, CurrentX + ThumbWidth, ThumbTop + TargetThumbHeight);
          FAppWindows[AppIndex] := AppInfo;
          Log(Format('  Thumb %d ("%s") DestRect: (%d,%d,%d,%d)', [AppIndex, AppInfo.Title, AppInfo.DestinationRect.Left, AppInfo.DestinationRect.Top, AppInfo.DestinationRect.Right, AppInfo.DestinationRect.Bottom]));

          ThumbProps.dwFlags := DWM_TNP_RECTDESTINATION or DWM_TNP_OPACITY;
// NO DWM_TNP_VISIBLE, NO DWM_TNP_SOURCECLIENTAREAONLY en el update //////DWM_TNP_RECTDESTINATION or DWM_TNP_VISIBLE or DWM_TNP_OPACITY or DWM_TNP_SOURCECLIENTAREAONLY;
          ThumbProps.fSourceClientAreaOnly := False;
          ThumbProps.fVisible := True;
          ThumbProps.opacity := 255;
          ThumbProps.rcDestination := AppInfo.DestinationRect;
          hr := DwmUpdateThumbnailProperties(AppInfo.Thumbnail, ThumbProps);
          if not Succeeded(hr) then
            Log(Format('    DwmUpdateThumbnailProperties: FAILED (HRESULT: %x)', [hr]));
          CurrentX := CurrentX + ThumbWidth + HORIZONTAL_MARGIN;
        end
        else
          Log(Format('  Thumb %d ("%s") SKIPPED RENDER (Invalid thumbnail or source size)',[AppIndex, AppInfo.Title]));
      end;
      CurrentY := CurrentY + TargetThumbHeight + TITLE_AREA_HEIGHT + VERTICAL_MARGIN;
    end;

    Log('--- DWM Update and Flush ---');
    Invalidate;
    UpdateWindow(Self.Handle);
    DwmFlush;
    Log('--- UpdateThumbnailLayout Finished ---');
  finally
    for i := 0 to LayoutRows.Count - 1 do
      LayoutRows[i].ThumbnailIndices.Free;
    LayoutRows.Free;
  end;
end;

procedure TfrmAppsSwitcher.WndProc(var Message: TMessage);
begin
  // Interceptar mensajes del Shell Hook
  if (FShellHookMsg <> 0) and (Message.Msg = FShellHookMsg) then
  begin
    case Message.WParam of
      HSHELL_WINDOWCREATED:
        begin
          // Una nueva ventana se ha creado. Forzar actualización inmediata.
          EnumerateAndListApps(True);
        end;

      HSHELL_WINDOWDESTROYED:
        begin
          var DeadHWND := HWND(Message.LParam);

          // 1. Limpieza instantánea y dirigida del caché
          FPathCache.Remove(DeadHWND);
          FIconCache.Remove(DeadHWND);

          // 2. Actualizar el listado y el layout del switcher al instante
          EnumerateAndListApps(True);
        end;
    end;
  end;

  inherited WndProc(Message);

  { Detect system wallpaper change broadcast }
  if Message.Msg = WM_SETTINGCHANGE then
  begin
    { SPI_SETDESKWALLPAPER = $0014 (20) }
    if Message.WParam = SPI_SETDESKWALLPAPER then
      BuildPreview;
  end;
end;

procedure TfrmAppsSwitcher.RefreshAppInfo;
var
  i, j, k: Integer;
  AppInfo: TAppWindowInfo;
  currentProcessID: DWORD;
  hProcess: THandle;
  WindowExePath: string;
  buffer: array[0..MAX_PATH] of WCHAR;
  size: DWORD;
  MatchingSessions: TList<PAudioSession>;
  foundMuted, foundUnmuted: Boolean;
begin
 // This procedure is a lightweight version of EnumerateAndListApps.
  // It doesn't find new windows; it only updates the state (like audio) of existing ones.

  // No refrescar las sesiones de audio si han pasado menos de 500ms
  if GetTickCount - FLastAudioRefresh < 500 then Exit;
  FLastAudioRefresh := GetTickCount;


  // 1. Get a fresh list of audio sessions.
  FAudioSessionService.RefreshAudioSessions;
  FAudioSessions.ClearAndFree;
  FAudioSessionService.GetAudioSessions(FAudioSessions);

  MatchingSessions := TList<PAudioSession>.Create;
  try
    // 3. Loop through our existing list and update the audio state.
    for i := 0 to FAppWindows.Count - 1 do
    begin
      AppInfo := FAppWindows[i];
      if IsHungAppWindow2(AppInfo.HWND) then Continue;

//      AppInfo.HasAudioSession := False; // Reset state
//      AppInfo.IsMuted := False;

      MatchingSessions.Clear;

      GetWindowThreadProcessId(AppInfo.HWND, @CurrentProcessID);
      hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, CurrentProcessID);
      if hProcess <> 0 then
      try
        size := MAX_PATH;
        if QueryFullProcessImageNameW(hProcess, 0, buffer, size) then
        begin
          WindowExePath := buffer;
          for j := 0 to FAudioSessions.Count - 1 do
          begin
            if SameText(WindowExePath, FAudioSessions[j].ExecutablePath) then
            begin
              MatchingSessions.Add(FAudioSessions[j]);
//              AppInfo.HasAudioSession := True;
//              AppInfo.IsMuted := FAudioSessions[j].IsMuted;
//              Break;
            end;
          end;
        end;
      finally
        CloseHandle(hProcess);
      end;

      if MatchingSessions.Count = 0 then
      begin
        AppInfo.AudioState := asNone;
        AppInfo.Volume := 0.0;
      end
      else
      begin
        foundMuted := False;
        foundUnmuted := False;
        AppInfo.Volume := 0.0;
        for k := 0 to MatchingSessions.Count - 1 do
        begin
          if MatchingSessions[k].IsMuted then
            foundMuted := True
          else
          begin
            foundUnmuted := True;
            if AppInfo.Volume = 0.0 then
              AppInfo.Volume := MatchingSessions[k].Volume;
          end;
        end;

        if foundMuted and foundUnmuted then
          AppInfo.AudioState := asMixed
        else if foundMuted then
          AppInfo.AudioState := asMuted
        else
          AppInfo.AudioState := asUnMuted;
      end;
      // Store the updated info back into the main list
      FAppWindows[i] := AppInfo;
    end;
  finally
    MatchingSessions.Free;
  end;
end;

procedure TfrmAppsSwitcher.RefreshTimerTimer(Sender: TObject);
begin
    // Periodically check for new or closed windows
  // Si FForceRefresh es True, obligará a registrar y renderizar correctamente los thumbnails
  EnumerateAndListApps(FForceRefresh);

  // Consumimos la bandera para restaurar el comportamiento optimizado estándar
  FForceRefresh := False;
end;

procedure TfrmAppsSwitcher.Resize;
begin
 inherited Resize;

  { Force the form to redraw its canvas whenever the user resizes it }
  Invalidate;
end;

procedure TfrmAppsSwitcher.RestoreAllVisibleToPercentage(Percentage: Single; KeepWindowAspectRatio: Boolean; CenterWindow: Boolean; ClampToWorkArea: Boolean = True);
var
  I: Integer;
  AppIdx: Integer;
  TargetHWND: HWND;
begin
  for I := 0 to FVisibleThumbnails.Count - 1 do
  begin
    AppIdx := FVisibleThumbnails[I];
    TargetHWND := FAppWindows[AppIdx].HWND;

    if IsWindow(TargetHWND) then
    begin
      RestoreWindowToMonitorPercentage(TargetHWND, Percentage, KeepWindowAspectRatio, CenterWindow, ClampToWorkArea);
    end;
  end;

  Hide;
end;

procedure TfrmAppsSwitcher.RestoreToPercentage(Sender: TObject);
begin
  if Sender is TMenuItem then
  begin
    // Retrieves the percentage dynamically from the clicked menu item's Tag property!
    RestoreAllVisibleToPercentage(TMenuItem(Sender).Tag, True, False);
  end;
end;

procedure TfrmAppsSwitcher.RestoreWindowToMonitorPercentage(HWND: HWND; Percentage: Single; KeepWindowAspectRatio: Boolean; CenterWindow: Boolean; ClampToWorkArea: Boolean = True);
var
  Placement: TWindowPlacement;
  Monitor: TMonitor;
  MonRect: TRect;
  MonW, MonH: Integer;
  TargetW, TargetH: Double;
  NewW, NewH, NewX, NewY: Integer;
  NormalW, NormalH: Integer;
  WindowAspect: Double;
  Fraction: Single;
begin
  if HWND = 0 then Exit;

  // Protect the main thread from blocking on frozen target applications
  if IsHungAppWindow2(HWND, 50) then Exit;

  // 1. Identify the monitor currently containing the window
  Monitor := Screen.MonitorFromWindow(HWND);
  if Monitor = nil then Exit;

  // Use WorkareaRect to prevent covering the Taskbar
  MonRect := Monitor.WorkareaRect; //[11]
  MonW := MonRect.Width;
  MonH := MonRect.Height;

  if (MonW <= 0) or (MonH <= 0) then Exit;

  // Clamp the percentage to safe ranges (10% to 100%)
  if Percentage < 10.0 then Percentage := 10.0;
  if Percentage > 100.0 then Percentage := 100.0;
  Fraction := Percentage / 100.0;

  // 2. Query the window's true normal (restored) placement bounds
  Placement.Length := SizeOf(TWindowPlacement);
  if not GetWindowPlacement(HWND, @Placement) then Exit;

  NormalW := Placement.rcNormalPosition.Width;
  NormalH := Placement.rcNormalPosition.Height;

  // 3. Calculate target dimensions (Width and Height)
  if KeepWindowAspectRatio and (NormalW > 0) and (NormalH > 0) then
  begin
    WindowAspect := NormalW / NormalH;
    TargetW := MonW * Fraction;
    TargetH := MonH * Fraction;

    // Aspect ratio fit within the target bounding percentage
    if (TargetW / TargetH) > WindowAspect then
    begin
      NewH := Round(TargetH);
      NewW := Round(NewH * WindowAspect);
    end
    else
    begin
      NewW := Round(TargetW);
      NewH := Round(NewW / WindowAspect);
    end;
  end
  else
  begin
    // Fallback/Direct option: Use the monitor's aspect ratio
    NewW := Round(MonW * Fraction);
    NewH := Round(MonH * Fraction);
  end;

  // 4. Determine coordinates: center or preserve original X, Y
  if CenterWindow then
  begin
    NewX := MonRect.Left + (MonW - NewW) div 2;
    NewY := MonRect.Top + (MonH - NewH) div 2;
  end
  else
  begin
    NewX := Placement.rcNormalPosition.Left;
    NewY := Placement.rcNormalPosition.Top;

    if ClampToWorkArea then
    begin
      // Si el borde derecho calculado se sale de la pantalla, empuja la ventana a la izquierda
      if NewX + NewW > MonRect.Right then
        NewX := MonRect.Right - NewW;

      // Si el borde inferior calculado se sale de la pantalla, empuja la ventana hacia arriba
      if NewY + NewH > MonRect.Bottom then
        NewY := MonRect.Bottom - NewH;

      // Salvaguarda extrema: asegurarse de que el ajuste no la empuje fuera por arriba o la izquierda
      if NewX < MonRect.Left then
        NewX := MonRect.Left;
      if NewY < MonRect.Top then
        NewY := MonRect.Top;
    end;
  end;

  // 5. Apply the new normal positioning and force state transition to Restored (Normal)
  Placement.rcNormalPosition := Rect(NewX, NewY, NewX + NewW, NewY + NewH);
  Placement.showCmd := SW_SHOWNORMAL;

  SetWindowPlacement(HWND, @Placement);
end;

procedure TfrmAppsSwitcher.SwitchToApp(const AppInfo: TAppWindowInfo);
begin
    if IsWindow(AppInfo.HWND) then
  begin
    SwitchToThisWindow(AppInfo.HWND, True);
    RefreshTimer.Enabled := False;
    Hide;
  end;
end;

procedure TfrmAppsSwitcher.tmrDraggingTimer(Sender: TObject);
var
  curPos: TPoint;
  I: Integer;
  AppInfo: TAppWindowInfo;
  DropPoint: TPoint;
  lDraggingOnApp: Boolean;
begin
  try
    curPos := Mouse.CursorPos;
    if curPos <> prevCursorPos then
    begin
      prevCursorPos := curPos;
      draggingTimeout := 2 ;
    end
    else // mouse cursor stopped and timing out
    begin
      // only count down if mouse is above any thumbnail
      DropPoint := ScreenToClient(curPos);
      lDraggingOnApp := False;
      for I in FVisibleThumbnails do
      begin
        lDraggingOnApp := False;
        AppInfo := FAppWindows[I];
        if PtInRect(AppInfo.DestinationRect, DropPoint) then
        begin
          lDraggingOnApp := True;
          Break;
        end;
      end;

      if lDraggingOnApp then
      begin
        if draggingTimeout > 0 then
          Dec(draggingTimeout) // counting down
        else
        begin
          draggingTimeout := 2;
          tmrDragging.Enabled := False;
          SwitchToApp(AppInfo);
        end;
      end;

    end;

  except

  end;
end;

procedure TfrmAppsSwitcher.ToggleAppMute(Index: Integer);
var
  TargetHWND: HWND;
  WindowExePath: string;
  hProcess: THandle;
  size: DWORD;
  buffer: array[0..MAX_PATH] of WCHAR;
  ProcessID: DWORD;
  i: Integer;
  SelectedAppInfo: TAppWindowInfo;
  MatchingSessions: TList<PAudioSession>;
  shouldMute: Boolean;
begin
  if (Index < 0) or (Index >= FAppWindows.Count) then Exit;

  SelectedAppInfo := FAppWindows[Index];
  if SelectedAppInfo.AudioState = asNone then Exit;

  // If currently muted, we unmute. Otherwise (unmuted or mixed), we mute all.
  shouldMute := (SelectedAppInfo.AudioState <> asMuted);

  MatchingSessions := TList<PAudioSession>.Create;
  try
    TargetHWND := SelectedAppInfo.HWND;
    GetWindowThreadProcessId(TargetHWND, @ProcessID);
    hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ProcessID);
    if hProcess <> 0 then
    try
      size := MAX_PATH;
      if QueryFullProcessImageNameW(hProcess, 0, buffer, size) then
        WindowExePath := buffer;
    finally
      CloseHandle(hProcess);
    end;

    // The FAudioSessions list could be stale, so refresh it before acting.
    FAudioSessionService.RefreshAudioSessions;
    FAudioSessions.ClearAndFree;
    FAudioSessionService.GetAudioSessions(FAudioSessions);

    for I := 0 to FAudioSessions.Count - 1 do
    begin
      if SameText(WindowExePath, FAudioSessions[I].ExecutablePath) then
        MatchingSessions.Add(FAudioSessions[I]);
    end;

    for I := 0 to MatchingSessions.Count - 1 do
    begin
      FAudioSessionService.SetAudioSessionMute(MatchingSessions[I].SessionId, shouldMute);
    end;
  finally
    MatchingSessions.Free;
  end;

  // Refresh app info to get the new audio state and force a repaint.
  RefreshAppInfo;
  Invalidate;

end;

procedure TfrmAppsSwitcher.FormMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
var
  NewScrollOffset: Integer;
  ScrollAmount: Integer;
begin
  if FAppWindows.Count = 0 then Exit;

  ScrollAmount := FVisibleThumbnails.Count;
  if ScrollAmount = 0 then ScrollAmount := 4;

  if WheelDelta < 0 then // Scroll Down
  begin
    NewScrollOffset := FScrollOffset + ScrollAmount;
    if NewScrollOffset < FAppWindows.Count then
    begin
      FScrollOffset := NewScrollOffset;
      UpdateThumbnailLayout;
    end;
  end
  else // Scroll Up
  begin
    if FScrollOffset > 0 then
    begin
      NewScrollOffset := FScrollOffset - ScrollAmount;
      if NewScrollOffset < 0 then NewScrollOffset := 0;
      FScrollOffset := NewScrollOffset;
      UpdateThumbnailLayout;
    end;
  end;
  Handled := True;
end;

procedure TfrmAppsSwitcher.FormKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Handled: Boolean;
begin
  // Example: Toggle mode with the F1 key
  if Key = VK_F1 then
  begin
//    ShowProcessWindowsOnly := not ShowProcessWindowsOnly;
    case FFilterMode of
      wfmAll: FilterMode := wfmForegroundProcess;
      wfmForegroundProcess: FilterMode := wfmAll;
      wfmSpecificProcess: FilterMode := wfmAll;
    end;
  end;

  Handled := False;
  case Key of
    VK_ESCAPE:
      Hide;
    VK_NEXT: // Page Down
      FormMouseWheel(Self, [], -120, Point(0,0), Handled);
    VK_PRIOR: // Page Up
      FormMouseWheel(Self, [], 120, Point(0,0), Handled);
  end;
end;

procedure TfrmAppsSwitcher.FormClick(Sender: TObject);
var
  i: Integer;
  AppInfo: TAppWindowInfo;
  ClickPoint: TPoint;
begin
  ClickPoint := ScreenToClient(Mouse.CursorPos);
  for i in FVisibleThumbnails do
  begin
    AppInfo := FAppWindows[i];

    if (i = FHoveredAppIndex) and (PtInRect(GetCloseButtonRectForApp(i), ClickPoint)) then
    begin
      CloseApp(i);
      Break;
    end;

    if (AppInfo.AudioState <> asNone) and (PtInRect(GetSpeakerRectForApp(i), ClickPoint)) then
    begin
        ToggleAppMute(i);
        Break; // Action handled, no need to switch app
    end;

    // Define the total clickable area including the thumbnail and its caption area.
    var TotalThumbArea := AppInfo.DestinationRect;
    if FTitlePosition = tpAbove then
      TotalThumbArea.Top := TotalThumbArea.Top - TITLE_AREA_TOTAL_HEIGHT
    else
      TotalThumbArea.Bottom := TotalThumbArea.Bottom + TITLE_AREA_TOTAL_HEIGHT;

    // If the click is within this total area (and wasn't on a specific button), switch to the app.
    if PtInRect(TotalThumbArea, ClickPoint) then
    begin
      SwitchToApp(AppInfo);
      Exit; // Action handled
    end;
  end;
end;

procedure TfrmAppsSwitcher.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  DisableLivePreview;
end;

procedure TfrmAppsSwitcher.FormMouseUp(Sender: TObject; Button: TMouseButton;
    Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  AppInfo: TAppWindowInfo;
  ClickPoint: TPoint;
begin
  if Button = mbRight then
  begin
    FSelectedAppIndex := -1; // reset
    ClickPoint := Point(X, Y);

    for I in FVisibleThumbnails do
    begin
      AppInfo := FAppWindows[I];
      if PtInRect(AppInfo.DestinationRect, ClickPoint) then
      begin
        FSelectedAppIndex := I;
        Break;
      end;
    end;

    if FSelectedAppIndex <> -1 then
    begin
      popupAppsTweaks.Popup(Mouse.CursorPos.X, Mouse.CursorPos.Y);
    end;
  end;
end;


//procedure DrawGlassText(Canvas: TCanvas; const Text: string; TextRect: TRect;
//  UseEllipsis: Boolean);
//var
//  lTheme: HTHEME;
//  hMemDC: HDC;
//  hBmp, hOldBmp: HBITMAP;
//  MemRect: TRect;
//  lDTTOpts: DTTOPTS;
//  OldFont: HFONT;
//  PaintSize: TSize;
//  Flags: Cardinal;
//begin
//  if not DwmCompositionEnabled then
//  begin
//    // fallback to classic GDI
//    Flags := DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX;
//    if UseEllipsis then
//      Flags := Flags or DT_END_ELLIPSIS;
//
//    DrawText(Canvas.Handle, PChar(Text), -1, TextRect, Flags);
//    Exit;
//  end;
//
//  lTheme := OpenThemeData(0, 'WINDOW');
//  if lTheme = 0 then Exit;
//
//  MemRect := TextRect;
//  PaintSize.cx := MemRect.Right - MemRect.Left;
//  PaintSize.cy := MemRect.Bottom - MemRect.Top;
//
//  hMemDC := CreateCompatibleDC(Canvas.Handle);
//  hBmp := CreateCompatibleBitmap(Canvas.Handle, PaintSize.cx, PaintSize.cy);
//  hOldBmp := SelectObject(hMemDC, hBmp);
//
//  PatBlt(hMemDC, 0, 0, PaintSize.cx, PaintSize.cy, BLACKNESS);
//
//  FillChar(lDTTOpts, SizeOf(DTTOpts), 0);
//  lDTTOpts.dwSize := SizeOf(DTTOpts);
//  lDTTOpts.dwFlags := DTT_COMPOSITED or DTT_TEXTCOLOR;
//  lDTTOpts.crText := RGB(255, 255, 255); // White text with glow
//
//  OldFont := SelectObject(hMemDC, Canvas.Font.Handle);
//
//  OffsetRect(MemRect, -MemRect.Left, -MemRect.Top);
//
//  Flags := DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX;
//  if UseEllipsis then
//    Flags := Flags or DT_END_ELLIPSIS;
//
//  DrawThemeTextEx(lTheme, hMemDC, 0, 0, PChar(Text), Length(Text),
//    Flags, @MemRect, lDTTOpts);
//
//  BitBlt(Canvas.Handle, TextRect.Left, TextRect.Top, PaintSize.cx, PaintSize.cy,
//    hMemDC, 0, 0, SRCCOPY);
//
//  SelectObject(hMemDC, OldFont);
//  SelectObject(hMemDC, hOldBmp);
//  DeleteObject(hBmp);
//  DeleteDC(hMemDC);
//  CloseThemeData(lTheme);
//end;

procedure DrawGlassText(Canvas: TCanvas; const Text: string; TextRect: TRect;
  UseEllipsis: Boolean);
var
  lTheme: HTHEME;
  hMemDC: HDC;
  hBmp, hOldBmp: HBITMAP;
  MemRect: TRect;
  lDTTOpts: DTTOPTS;
  OldFont: HFONT;
  PaintSize: TSize;
  Flags: Cardinal;
  bi: BITMAPINFO;
  Bits: Pointer;
begin
  if not DwmCompositionEnabled then
  begin
    // fallback to classic GDI
    Flags := DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX;
    if UseEllipsis then
      Flags := Flags or DT_END_ELLIPSIS;

    DrawText(Canvas.Handle, PChar(Text), -1, TextRect, Flags);
    Exit;
  end;

  lTheme := OpenThemeData(0, 'WINDOW');
  if lTheme = 0 then Exit;
  try
    MemRect := TextRect;
    PaintSize.cx := MemRect.Right - MemRect.Left;
    PaintSize.cy := MemRect.Bottom - MemRect.Top;

    hMemDC := CreateCompatibleDC(Canvas.Handle);
    try
      // create 32-bit top-down DIB
      ZeroMemory(@bi, SizeOf(bi));
      bi.bmiHeader.biSize := SizeOf(BITMAPINFOHEADER);
      bi.bmiHeader.biWidth := PaintSize.cx;
      bi.bmiHeader.biHeight := -PaintSize.cy; // negative = top-down
      bi.bmiHeader.biPlanes := 1;
      bi.bmiHeader.biBitCount := 32;
      bi.bmiHeader.biCompression := BI_RGB;

      hBmp := CreateDIBSection(hMemDC, bi, DIB_RGB_COLORS, Bits, 0, 0);
      try
        hOldBmp := SelectObject(hMemDC, hBmp);

        FillChar(lDTTOpts, SizeOf(lDTTOpts), 0);
        lDTTOpts.dwSize := SizeOf(lDTTOpts);
        lDTTOpts.dwFlags := DTT_COMPOSITED or DTT_TEXTCOLOR;
        lDTTOpts.crText := RGB(255, 255, 255);

        OldFont := SelectObject(hMemDC, Canvas.Font.Handle);

        OffsetRect(MemRect, -MemRect.Left, -MemRect.Top);

        Flags := DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX;
        if UseEllipsis then
          Flags := Flags or DT_END_ELLIPSIS;

        // copy precomputed glass aware background
//        hBmp := CreateDIBSection(hMemDC, bi, DIB_RGB_COLORS, Bits, 0, 0);
//        hOldBmp := SelectObject(hMemDC, hBmp);

        BitBlt(hMemDC, 0, 0, PaintSize.cx, PaintSize.cy,
          Canvas.Handle, TextRect.Left, TextRect.Top, SRCCOPY);

        DrawThemeTextEx(lTheme, hMemDC, 0, 0, PChar(Text), Length(Text),
          Flags, @MemRect, lDTTOpts);

        BitBlt(Canvas.Handle, TextRect.Left, TextRect.Top, PaintSize.cx, PaintSize.cy,
          hMemDC, 0, 0, SRCCOPY);

        SelectObject(hMemDC, OldFont);
        SelectObject(hMemDC, hOldBmp);
      finally
        DeleteObject(hBmp);
      end;
    finally
      DeleteDC(hMemDC);
    end;
  finally
    CloseThemeData(lTheme);
  end;
end;


procedure TfrmAppsSwitcher.FormMouseMove(Sender: TObject; Shift: TShiftState;
    X, Y: Integer);
var
  i: Integer;
  AppInfo: TAppWindowInfo;
  FoundIndex: Integer;
  MousePoint: TPoint;
  IsOverSpeaker, IsOverCloseButton: Boolean;
begin
  FoundIndex := -1;
  IsOverSpeaker := False;
  IsOverCloseButton := False;
  MousePoint := Point(X, Y);

  // Check if the mouse is over any visible thumbnail
  for i in FVisibleThumbnails do
  begin
    AppInfo := FAppWindows[i];
    var TotalThumbArea := AppInfo.DestinationRect;
    if FTitlePosition = tpAbove then
      TotalThumbArea.Top := TotalThumbArea.Top - TITLE_AREA_TOTAL_HEIGHT
    else
      TotalThumbArea.Bottom := TotalThumbArea.Bottom + TITLE_AREA_TOTAL_HEIGHT;

    if PtInRect(TotalThumbArea, MousePoint) then
    begin
      FoundIndex := i;
      if PtInRect(GetCloseButtonRectForApp(i), MousePoint) then
        IsOverCloseButton := True
      else
      if AppInfo.AudioState <> asNone then
      begin
        if PtInRect(GetSpeakerRectForApp(i), MousePoint) then
        begin
          IsOverSpeaker := True;
        end;
      end;
      Break;
    end;
  end;

  if IsOverSpeaker then
    Screen.Cursor := crHandPoint
  else
    Screen.Cursor := crDefault;

  // If the hovered thumbnail has changed, update the state and invalidate the form to force a repaint
  if (FHoveredAppIndex <> FoundIndex) or
     (FSpeakerIconHovered <> IsOverSpeaker) or
     (FCloseButtonHovered <> IsOverCloseButton) then
  begin
    FHoveredAppIndex := FoundIndex;
    FSpeakerIconHovered := IsOverSpeaker;
    FCloseButtonHovered := IsOverCloseButton;
    Invalidate;
  end;
end;

procedure TfrmAppsSwitcher.FormPaint(Sender: TObject);
//const
//  ICON_SIZE = 24;
//  ICON_TEXT_MARGIN = 8;
//  TITLE_AREA_TOTAL_HEIGHT = 28;
//  TITLE_TEXT_HEIGHT =24;
var
  i: Integer;
  AppInfo: TAppWindowInfo;
  IconRect, SpeakerRect, TextRect: TRect;
  TitleTopY: Integer;
//  TextYOffset: Integer;
  CurrentDrawX: Integer;
  SpeakerEmoji: string;
  OriginalFontName: string;
  BackgroundBrush: HBRUSH;

  LDrawRect: TRect;
  LMargin, LDrawW, LDrawH: Integer;
  LAspect: Double;
begin
  BackgroundBrush := 0;
  if TaskbarAccented then
  begin
    BackgroundBrush := CreateSolidBrushWithAlpha(BlendColors(GetAccentColor, clBlack,50), 200);
  end
  else if SystemUsesLightTheme then
    BackgroundBrush := CreateSolidBrushWithAlpha($dddddd, 200)
  else if isWindows11 then
    BackgroundBrush := CreateSolidBrushWithAlpha(BlendColors($2d2d2d, clBlack,25), 200)
  else
    BackgroundBrush := CreateSolidBrushWithAlpha($222222, 200);

  try
    Windows.FillRect(Canvas.Handle, ClientRect, BackgroundBrush);
  finally
    if BackgroundBrush <> 0 then
      DeleteObject(BackgroundBrush);
  end;
//  Canvas.FillRect(Rect(0,0,Width,Height));

///////
    if Assigned(FPreviewBitmap) and not FPreviewBitmap.Empty then
  begin
    { 1. High DPI aware margin: 20 pixels scaled to the current monitor's DPI }
    LMargin := 0; //MulDiv(20, CurrentPPI, 96);

    { 2. Calculate aspect ratio of the generated preview }
    LAspect := FPreviewBitmap.Width / FPreviewBitmap.Height;

    { 3. Calculate maximum available space in the form }
    LDrawW := ClientWidth - (LMargin * 2);
    LDrawH := ClientHeight - (LMargin * 2);

    if (LDrawW <= 0) or (LDrawH <= 0) then Exit;

    { 4. Fit the image proportionally into the available space (Letterboxing) }
    if (LDrawW / LDrawH) > LAspect then
      LDrawW := Round(LDrawH * LAspect)   { Space is wider, clamp width }
    else
      LDrawH := Round(LDrawW / LAspect);  { Space is taller, clamp height }

    { 5. Center the drawing rectangle }
    LDrawRect.Left := (ClientWidth - LDrawW) div 2;
    LDrawRect.Top := (ClientHeight - LDrawH) div 2;
    LDrawRect.Width := LDrawW;
    LDrawRect.Height := LDrawH;

    { 6. Apply High-Quality GDI stretching mode to the form's canvas }
    SetStretchBltMode(Canvas.Handle, HALFTONE);
    SetBrushOrgEx(Canvas.Handle, 0, 0, nil);

    { 7. Draw scaled relative to the form's current bounds }
    Canvas.StretchDraw(LDrawRect, FPreviewBitmap);
  end;
  //////////////////////////

  // Set canvas properties for drawing text
  Canvas.Font.Color := clWhite;
  Canvas.Font.Name := 'Segoe UI';
  Canvas.Font.Size := 10;
  Canvas.Brush.Style := bsClear;

//  TextYOffset := 4;

  // Draw the title for each visible thumbnail
  for i in FVisibleThumbnails do
  begin
    AppInfo := FAppWindows[i];

    if i = FHoveredAppIndex then
    begin
      Canvas.Pen.Color := clHighlight;
      Canvas.Pen.Width := 3;
      Canvas.Brush.Style := bsClear;
      Canvas.Rectangle(AppInfo.DestinationRect);
      Canvas.Pen.Width := 1;
    end;

    if FTitlePosition = tpBelow then
      TitleTopY := AppInfo.DestinationRect.Bottom + (TITLE_AREA_TOTAL_HEIGHT - TITLE_TEXT_HEIGHT)
    else
      TitleTopY := AppInfo.DestinationRect.Top - TITLE_AREA_TOTAL_HEIGHT + (TITLE_AREA_TOTAL_HEIGHT - TITLE_TEXT_HEIGHT);

    CurrentDrawX := AppInfo.DestinationRect.Left;

    if AppInfo.Icon <> 0 then
    begin
      IconRect.Left := CurrentDrawX; // AppInfo.DestinationRect.Left;
//      IconRect.Top := AppInfo.DestinationRect.Bottom + TextYOffset + ((ICON_SIZE + 4 - Canvas.TextHeight('Wg')) div 2) - 2;
      IconRect.Top := TitleTopY + ((TITLE_TEXT_HEIGHT - ICON_SIZE) div 2);
      IconRect.Right := IconRect.Left + ICON_SIZE;
      IconRect.Bottom := IconRect.Top + ICON_SIZE;

      DrawIconEx(Canvas.Handle, IconRect.Left, IconRect.Top, AppInfo.Icon,
        ICON_SIZE, ICON_SIZE, 0, 0, DI_NORMAL);

      CurrentDrawX := IconRect.Right + ICON_TEXT_MARGIN;
//    end
//    else
//    begin
//      IconRect := Rect(AppInfo.DestinationRect.Left, AppInfo.DestinationRect.Bottom + TextYOffset,
//                       AppInfo.DestinationRect.Left, AppInfo.DestinationRect.Bottom + TextYOffset);
    end;

    if AppInfo.AudioState <> asNone then
    begin
      SpeakerRect := GetSpeakerRectForApp(i);

      var IconToDraw: hIcon := 0;
      if AppInfo.AudioState = asMuted then
        IconToDraw := FIconMuted
      else
      begin
        if AppInfo.Volume = 0.0 then
          IconToDraw := FIconVolZero
        else if AppInfo.Volume < 0.3 then
          IconToDraw := FIconVolOne
        else if AppInfo.Volume < 0.75 then
          IconToDraw := FIconVolTwo
        else
          IconToDraw := FIconVolThree;
      end;

      if IconToDraw <> 0 then
      begin
        DrawIconEx(Canvas.Handle, SpeakerRect.Left, SpeakerRect.Top, IconToDraw,
          SpeakerRect.Width, SpeakerRect.Height, 0, 0, DI_NORMAL);
      end;


//      case AppInfo.AudioState of
//        asMuted: SpeakerEmoji := '🔇';
//        asUnMuted: SpeakerEmoji := '🔊';
//        asMixed: SpeakerEmoji := '🎚';
//      end;

//      OriginalFontName := Canvas.Font.Name;
//      Canvas.Font.Name := 'Segoe UI Emoji';
//      Canvas.Font.Size := 12;

//      SpeakerRect.Left := CurrentDrawX;
//      SpeakerRect.Top := TitleTopY; // AppInfo.DestinationRect.Bottom + TextYOffset;
//      SpeakerRect.Right := SpeakerRect.Left + TITLE_TEXT_HEIGHT; // 24
//      SpeakerRect.Bottom := SpeakerRect.Top + TITLE_TEXT_HEIGHT; // 24

//      Canvas.Font.Size := 8;
//      if TaskbarTranslucent then
//      begin
//        DrawGlassText(Canvas, SpeakerEmoji, SpeakerRect, False);
//      end
//      else
//        DrawText(Canvas.Handle, PChar(SpeakerEmoji), -1, SpeakerRect, DT_CENTER or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX);

//      Canvas.Font.Name := OriginalFontName;
//      Canvas.Font.Size := 10;

      CurrentDrawX := SpeakerRect.Right + ICON_TEXT_MARGIN;
    end;

    TextRect.Left := CurrentDrawX; // IconRect.Right + ICON_TEXT_MARGIN;
    TextRect.Top := TitleTopY; //AppInfo.DestinationRect.Bottom + TextYOffset;
    TextRect.Right := AppInfo.DestinationRect.Right - TITLE_TEXT_HEIGHT*2;
    TextRect.Bottom := TextRect.Top + TITLE_TEXT_HEIGHT;//24;

    if TaskbarTranslucent then
      DrawGlassText(Canvas, AppInfo.Title, TextRect, True)
    else
      DrawText(Canvas.Handle, PChar(AppInfo.Title), -1, TextRect, DT_LEFT or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS);

    // Close button
    if i = FHoveredAppIndex then
    begin
      var CloseRect := GetCloseButtonRectForApp(i);
      if FCloseButtonHovered then
      begin
        BackgroundBrush := CreateSolidBrushWithAlpha($003921B9, 200);
        try
          Windows.FillRect(Canvas.Handle, CloseRect, BackgroundBrush);
        finally
          DeleteObject(BackgroundBrush);
        end;
      end;

      // Draw the 'X'
      const Padding = 6;
      var XRect: TRect;
      Canvas.Pen.Color := clWhite;
      Canvas.Pen.Width := 1;

      // Define the inner rectangle for the 'X' to ensure symmetry
      XRect := CloseRect;
      InflateRect(XRect, -Padding, -Padding);

      // Top-left to bottom-right diagonal
      Canvas.MoveTo(XRect.Left, XRect.Top);
      Canvas.LineTo(XRect.Right - 1, XRect.Bottom - 1);

      // Bottom-left to top-right diagonal
      Canvas.MoveTo(XRect.Left, XRect.Bottom - 2);
      Canvas.LineTo(XRect.Right - 1, XRect.Top - 1);
    end;

  end;
end;

procedure TfrmAppsSwitcher.mniAudioStateClick(Sender: TObject);
var
  TargetHWND: HWND;
  WindowExePath, AppSessionPath: string;
  hProcess: THandle;
  size: DWORD;
  buffer: array[0..MAX_PATH] of WCHAR;
  ProcessID: DWORD;
  i: Integer;
//  FoundAudioSession: PAudioSession;
  SelectedAppInfo: TAppWindowInfo;
  MatchingSessions: TList<PAudioSession>;
  shouldMute: Boolean;
begin
  if FSelectedAppIndex = -1 then Exit;

  SelectedAppInfo := FAppWindows[FSelectedAppIndex];
  if SelectedAppInfo.AudioState = asNone then Exit;

  shouldMute := (SelectedAppInfo.AudioState <> asMuted);

  // The FAudioSessions list is already fresh because OnPopup was just called.
  // We just need to find the matching session again to get its SessionId.
  TargetHWND := FAppWindows[FSelectedAppIndex].HWND;
//  FoundAudioSession := nil;

//  GetWindowThreadProcessId(TargetHWND, @ProcessID);
//  hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ProcessID);
//  if hProcess <> 0 then
//  try
//    size := MAX_PATH;
//    if QueryFullProcessImageNameW(hProcess, 0, buffer, size) then
//    begin
//      WindowExePath := buffer;
//      for i := 0 to FAudioSessions.Count - 1 do
//      begin
//        AppSessionPath := FAudioSessions[i].ExecutablePath;
//        if SameText(WindowExePath, AppSessionPath) then
//        begin
//          FoundAudioSession := FAudioSessions[i];
//          Break;
//        end;
//      end;
//    end;
//  finally
//    CloseHandle(hProcess);
//  end;

//  // If we found the session, toggle its mute state
//  if FoundAudioSession <> nil then
//  begin
//    FAudioSessionService.SetAudioSessionMute(FoundAudioSession.SessionId, not FoundAudioSession.IsMuted);
//    RefreshAppInfo;
//    // Optional: Force a repaint to update the emoji in the UI immediately
//    UpdateThumbnailLayout;
//  end;

  MatchingSessions := TList<PAudioSession>.Create;
  try
    TargetHWND := SelectedAppInfo.HWND;

    GetWindowThreadProcessId(TargetHWND, @ProcessID);
    hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ProcessID);
    if hProcess <> 0 then
    try
      size := MAX_PATH;
      if QueryFullProcessImageNameW(hProcess, 0, buffer, size) then
      begin
        WindowExePath := buffer;
      end;
    finally
      CloseHandle(hProcess);
    end;

    for I := 0 to FAudioSessions.Count - 1 do
    begin
      if SameText(WindowExePath, FAudioSessions[I].ExecutablePath) then
        MatchingSessions.Add(FAudioSessions[I]);
    end;

    for I := 0 to MatchingSessions.Count - 1 do
    begin
      FAudioSessionService.SetAudioSessionMute(MatchingSessions[I].SessionId, shouldMute);
    end;
  finally
    MatchingSessions.Free;
  end;

  EnumerateAndListApps(True); // Forzar
//  Hide;
end;

procedure TfrmAppsSwitcher.mniCenterClick(Sender: TObject);
var
  TargetHWND: HWND;
  Monitor: TMonitor;
  WorkArea: TRect;
  WindowRect: TRect;
  LWidth, LHeight, NewX, NewY: Integer;

  _R: TRect;
  _M: TMonitor;
  NewPos: TPoint;
begin
  if FSelectedAppIndex = -1 then Exit;
  TargetHWND := FAppWindows[FSelectedAppIndex].HWND;
  if IsZoomed(TargetHWND) then Exit;

//  Monitor := Screen.MonitorFromWindow(TargetHWND);
//  WorkArea := Monitor.WorkareaRect;
//
//  GetWindowRect(TargetHWND, WindowRect);
//  LWidth := WindowRect.Right - WindowRect.Left;
//  LHeight := WindowRect.Bottom - WindowRect.Top;
//
//  NewX := WorkArea.Left + (WorkArea.Width - Width) div 2;
//  NewY := WorkArea.Top + (WorkArea.Height - Height) div 2;
//
//  SetWindowPos(TargetHWND, 0, NewX, NewY, 0, 0, SWP_NOSIZE or SWP_NOZORDER);
//
//    Hide;
  GetWindowRect(TargetHWND, _R);
  _M := Screen.MonitorFromRect(_R);
  if ((_R.Right - _R.Left) > 0) and ((_R.Bottom - _R.Top) > 0)  then
  begin
    NewPos.X := _M.Left + (_M.Width - (_R.Right - _R.Left)) div 2;
    NewPos.Y := _M.Top + (_M.Height - (_R.Bottom - _R.Top)) div 2;
    MoveWindow(TargetHWND, NewPos.X, NewPos.Y, (_R.Right - _R.Left), (_R.Bottom - _R.Top), True);
  end;

  Hide;

  SwitchToThisWindowEx(TargetHWND);
end;

procedure TfrmAppsSwitcher.mniCloseClick(Sender: TObject);
var
  TargetHWND: HWND;
begin
  if FSelectedAppIndex = -1 then Exit;
  TargetHWND := FAppWindows[FSelectedAppIndex].HWND;

  Hide;
  SwitchToThisWindowEx(TargetHWND);
  PostMessage(TargetHWND, WM_CLOSE, 0, 0);
end;

procedure TfrmAppsSwitcher.mniForceCloseClick(Sender: TObject);
var
  TargetHWND: HWND;
  ProcessID: DWORD;
  hProcess: THandle;
  AppName: string;
begin
  if FSelectedAppIndex = -1 then Exit;
  TargetHWND := FAppWindows[FSelectedAppIndex].HWND;
  AppName := FAppWindows[FSelectedAppIndex].Title;

  if MessageDlg(Format('Are you sure you want to forcibly terminate "%s"? '#13#10'Unsaved data will be lost.', [AppName]),
    mtWarning, [mbYes, mbNo], 0) = mrYes then
  begin
    GetWindowThreadProcessId(TargetHWND, @ProcessID);

    if ProcessID <> 0 then
    begin
      // Open process with rights to terminate it
      hProcess := OpenProcess(PROCESS_TERMINATE, False, ProcessID);
      if hProcess <> 0 then
      begin
        try
          TerminateProcess(hProcess, 0);
        finally
          CloseHandle(hProcess);
        end;
      end;
    end;
  end;

    Hide;
end;

procedure TfrmAppsSwitcher.mniTopmostClick(Sender: TObject);
var
  TargetHWND: HWND;
  ExStyle: DWORD;
  IsTopMost: Boolean;
begin
  if FSelectedAppIndex = -1 then Exit;
  TargetHWND := FAppWindows[FSelectedAppIndex].HWND;

  ExStyle := GetWindowLong(TargetHWND, GWL_EXSTYLE);
  IsTopMost := (ExStyle and WS_EX_TOPMOST) = WS_EX_TOPMOST;

  if IsTopMost then
  begin
    SetWindowPos(TargetHWND, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE);
  end
  else
  begin
    SetWindowPos(TargetHWND, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE);
  end;

    Hide;
end;

procedure TfrmAppsSwitcher.OpenWindowExecutable(HWND: HWND);
var
  PID: DWORD;
  hProcess: THandle;
  ExePath: string;
  Size: DWORD;
begin
  if HWND = 0 then Exit;

  GetWindowThreadProcessId(HWND, @PID);
  if PID = 0 then Exit;

  hProcess := OpenProcess(
    PROCESS_QUERY_LIMITED_INFORMATION,
    False,
    PID
  );
  if hProcess = 0 then Exit;

  try
    // Allocate buffer
    SetLength(ExePath, MAX_PATH);
    Size := Length(ExePath);

    if QueryFullProcessImageNameW(
      hProcess,
      0,
      PWideChar(ExePath),
      Size
    ) then
    begin
      // Trim to actual length returned
      SetLength(ExePath, Size);

      ShellExecute(
        0,
        'open',
        'explorer.exe',
        PChar('/select,"' + ExePath + '"'),
        nil,
        SW_SHOWNORMAL
      );
    end;
  finally
    CloseHandle(hProcess);
  end;
end;


procedure TfrmAppsSwitcher.popupAppsTweaksPopup(Sender: TObject);
var
  TargetHWND: HWND;
  ExStyle: DWORD;
  IsTopMost: Boolean;

  WindowExePath, AppSessionPath: string;
  hProcess: THandle;
  size: DWORD;
  buffer: array[0..MAX_PATH] of WCHAR;
  ProcessID: DWORD;
  I: Integer;
//  FoundAudioSession: PAudioSession;
  SelectedAppInfo: TAppWindowInfo;
  MaximizedCount, EligibleCount: Integer;
  StyleAll: DWORD;
  TargetHWNDAll: HWND;

  PresetNames: TArray<string>;
  PresetSubitem, NewItem: TMenuItem;
begin

  // let's use up to date info
//  FAudioSessionService.RefreshAudioSessions;
//  FAudioSessions.ClearAndFree;
//  FAudioSessionService.GetAudioSessions(FAudioSessions);

  mniAudioState.Visible := False;

  if FSelectedAppIndex <> -1 then
  begin
    SelectedAppInfo := FAppWindows[FSelectedAppIndex];
    TargetHWND := FAppWindows[FSelectedAppIndex].HWND;

    ExStyle := GetWindowLong(TargetHWND, GWL_EXSTYLE);
    IsTopMost := (ExStyle and WS_EX_TOPMOST) = WS_EX_TOPMOST;

    mniTopmost.Checked := IsTopMost;

    mniCenter.Visible := not IsZoomed(TargetHWND);

//    FoundAudioSession := nil;
//    GetWindowThreadProcessId(TargetHWND, @ProcessID);
//    hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ProcessID);
//    if hProcess <> 0 then
//    try
//      size := MAX_PATH;
//      if QueryFullProcessImageNameW(hProcess, 0, buffer, size) then
//      begin
//        WindowExePath := buffer;
//        for I := 0 to FAudioSessions.Count - 1 do
//        begin
//          AppSessionPath := FAudioSessions[I].ExecutablePath;
//          if SameText(WindowExePath, AppSessionPath) then
//          begin
//            FoundAudioSession := FAudioSessions[I];
//            Break;
//          end;
//        end;
//      end;
//    finally
//      CloseHandle(hProcess);
//    end;
//
//    if FoundAudioSession <> nil then
//    begin
//      mniAudioState.Visible := True;
//      if FoundAudioSession.IsMuted then
//        mniAudioState.Caption := 'Unmute 🔈'
//      else
//        mniAudioState.Caption := 'Mute 🔊';
//    end;

    mniAudioState.Visible := SelectedAppInfo.AudioState <> asNone;

    if mniAudioState.Visible then
    begin
      case SelectedAppInfo.AudioState of
        asMuted:
          mniAudioState.Caption := 'Unmute 🔇';
        asUnMuted, asMixed:
          mniAudioState.Caption := 'Mute 🔊';
      end;
    end;

    mniTopmost.Enabled := True;
    mniCenter.Enabled := True;
    mniClose.Enabled := True;
    mniForceClose.Enabled := True;
  end
  else
  begin
    mniTopmost.Enabled := False;
    mniCenter.Enabled := False;
    mniClose.Enabled := False;
    mniForceClose.Enabled := False;
  end;

  // Calculate overall state for Maximize/Restore All
  MaximizedCount := 0;
  EligibleCount := 0;
  for I := 0 to FVisibleThumbnails.Count - 1 do
  begin
    TargetHWNDAll := FAppWindows[FVisibleThumbnails[I]].HWND;
    if IsWindow(TargetHWNDAll) then
    begin
      StyleAll := GetWindowLong(TargetHWNDAll, GWL_STYLE);
      if (StyleAll and WS_MAXIMIZEBOX) <> 0 then
      begin
        Inc(EligibleCount);
        if IsZoomed(TargetHWNDAll) then
          Inc(MaximizedCount);
      end;
    end;
  end;

  if EligibleCount > 0 then
  begin
    UnMaximizeall1.Enabled := True;
    if MaximizedCount > (EligibleCount div 2) then
      UnMaximizeall1.Caption := 'Restore All'
    else
      UnMaximizeall1.Caption := 'Maximize All';
  end
  else
  begin
    UnMaximizeall1.Enabled := False;
    UnMaximizeall1.Caption := 'Maximize/Restore All';
  end;

  // --- Dynamic Presets Sub-Menu Generation ---
  // Look for any existing custom preset menu and delete it to prevent menu leakage
  PresetSubitem := popupAppsTweaks.Items.Find('Layout Presets');
  if PresetSubitem <> nil then
    PresetSubitem.Free;

  PresetNames := FLayoutEngine.GetUniquePresetNames;
  if Length(PresetNames) > 0 then
  begin
    PresetSubitem := TMenuItem.Create(Self);
    PresetSubitem.Caption := 'Layout Presets';
    PresetSubitem.Name := 'mniLayoutPresets';

    for I := 0 to High(PresetNames) do
    begin
      NewItem := TMenuItem.Create(Self);
      NewItem.Caption := PresetNames[I];
      NewItem.OnClick := ApplyPresetMenuClick;
      PresetSubitem.Add(NewItem);
    end;
    popupAppsTweaks.Items.Add(PresetSubitem);
  end;
end;

procedure TfrmAppsSwitcher.UnMaximizeall1Click(Sender: TObject);
var
  I: Integer;
  AppIdx: Integer;
  TargetHWND: HWND;
  Style: DWORD;
  MaximizedCount, EligibleCount: Integer;
  ShouldRestore: Boolean;
  Cmd: Integer;
begin
  MaximizedCount := 0;
  EligibleCount := 0;

  // 1. Determine state across visible windows
  for I := 0 to FVisibleThumbnails.Count - 1 do
  begin
    AppIdx := FVisibleThumbnails[I];
    TargetHWND := FAppWindows[AppIdx].HWND;
    if IsWindow(TargetHWND) then
    begin
      Style := GetWindowLong(TargetHWND, GWL_STYLE);
      if (Style and WS_MAXIMIZEBOX) <> 0 then
      begin
        Inc(EligibleCount);
        if IsZoomed(TargetHWND) then
          Inc(MaximizedCount);
      end;
    end;
  end;

  if EligibleCount = 0 then Exit;

  // If the majority are maximized, restore them. Otherwise, maximize them.
  ShouldRestore := MaximizedCount > (EligibleCount div 2);
  if ShouldRestore then
    Cmd := SW_RESTORE
  else
    Cmd := SW_MAXIMIZE;

  // 2. Apply command safely to avoid hanging the switcher thread
  for I := 0 to FVisibleThumbnails.Count - 1 do
  begin
    AppIdx := FVisibleThumbnails[I];
    TargetHWND := FAppWindows[AppIdx].HWND;
    if IsWindow(TargetHWND) then
    begin
      Style := GetWindowLong(TargetHWND, GWL_STYLE);
      if (Style and WS_MAXIMIZEBOX) <> 0 then
      begin
        // Prevent blocking on unresponsive windows
        if not IsHungAppWindow2(TargetHWND, 30) then
        begin
          ShowWindow(TargetHWND, Cmd);
        end;
      end;
    end;
  end;

  Hide;
end;

procedure TfrmAppsSwitcher.UpdateColorization;
begin
  if TaskbarTranslucent then
    EnableBlur3(Handle, True)
  else
    EnableBlur3(Handle, False);
end;

procedure TfrmAppsSwitcher.SetFilterMode(const Value: TWindowFilterMode);
begin
  if FFilterMode <> Value then
  begin
    FFilterMode := Value;
    FScrollOffset := 0;

    // Clear target when switching to "All" mode
    if FFilterMode = wfmAll then
    begin
      FTargetWindowHandle := 0;
      FTargetExecutablePath := '';
    end;

    EnumerateAndListApps(True);
  end;
end;

procedure TfrmAppsSwitcher.SetShowProcessWindowsOnly(const Value: Boolean);
begin
//  if FShowProcessWindowsOnly <> Value then
//  begin
//    FShowProcessWindowsOnly := Value;
//    FScrollOffset := 0;
//    EnumerateAndListApps;
//  end;
  if Value then
    FilterMode := wfmForegroundProcess
  else
    FilterMode := wfmAll;
end;

procedure TfrmAppsSwitcher.SetTargetWindow(HWND: HWND);
begin
  FTargetWindowHandle := HWND; //???
end;

procedure TfrmAppsSwitcher.ShowSiblingsOf(HWND: HWND);
begin
  FTargetWindowHandle := HWND;
  FTargetExecutablePath := GetTargetExecutablePath(HWND);
  FFilterMode := wfmSpecificProcess;
  FScrollOffset := 0;

  if Visible then
    EnumerateAndListApps(True); // Forzar
end;

procedure TfrmAppsSwitcher.ShowWindowsOfExecutable(
  const ExecutablePath: string);
begin
  FTargetWindowHandle := 0;
  FTargetExecutablePath := ExecutablePath;
  FFilterMode := wfmSpecificProcess;
  FScrollOffset := 0;

  if Visible then
    EnumerateAndListApps(True); // Forzar
end;

end.
