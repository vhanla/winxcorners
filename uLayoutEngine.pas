unit uLayoutEngine;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, Vcl.Forms, Vcl.Menus,
  mormot.core.base, mormot.core.json, mormot.core.text, mormot.core.unicode;

type
  TAnchorMode = (
    amCenter,
    amTopLeft, amTopRight, amBottomLeft, amBottomRight,
    amLeftHalf, amRightHalf, amTopHalf, amBottomHalf,
    amPreservePosition
  );

  PAppLayoutRule = ^TAppLayoutRule;
  TAppLayoutRule = packed record
    PresetName: string;       // e.g. "Zen Mode", "Standard Coding", "Media Layout"
    ProcessName: string;      // e.g. "notepad.exe" (Empty for global rule)
    ClassName: string;        // e.g. "Notepad" (Empty for matches by process name only)
    WidthPercent: Single;     // Width relative to workarea (e.g. 50.0)
    HeightPercent: Single;    // Height relative to workarea (e.g. 100.0)
    Anchor: TAnchorMode;      // Snap/Anchor position
    KeepAspectRatio: Boolean; // Preserve aspect ratio during calculations
  end;


  TAppLayoutPresets = array of TAppLayoutRule;

  TAppLayoutConfig = packed record
    Rules: TAppLayoutPresets;
  end;

  TLayoutEngine = class
  private
    FConfig: TAppLayoutConfig;
    FConfigPath: string;
  public
    constructor Create(const AConfigPath: string);
    procedure Load;
    procedure Save;

    // Core engine functions
    function FindMatchingRule(const APresetName, AProcess: string; const AClassName: string): PAppLayoutRule;
    procedure ApplyRule(HWND: HWND; const ARule: TAppLayoutRule);
    procedure ApplyPresetToWindow(HWND: HWND; const APresetName: string);

    // Retrieve list of unique presets (Zen Mode, Detailed, etc.)
    function GetUniquePresetNames: TArray<string>;

    property Config: TAppLayoutConfig read FConfig write FConfig;
  end;

// Helper to determine window class and process
function GetWindowProcessAndClass(HWND: HWND; out AProcess, AClass: string): Boolean;

implementation

uses
  frmAppsList; // To access IsHungAppWindow2

{$IF NOT DECLARED(PROCESS_QUERY_LIMITED_INFORMATION)}
const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;
{$IFEND}

function QueryFullProcessImageNameW(
  hProcess   : THandle;
  dwFlags    : DWORD;
  lpExeName  : PWideChar;
  var dwSize : DWORD
): BOOL; stdcall; external 'kernel32' name 'QueryFullProcessImageNameW';

function StringFromFile(const FileName: TFileName): RawByteString;
var
  F: THandle;
  Size: Integer;
begin
  Result := '';
  if FileName = '' then Exit;

  // Open file with shared read access
  F := FileOpen(FileName, fmOpenRead or fmShareDenyNone);
  if F <> INVALID_HANDLE_VALUE then
  try
    // Get file size
    Size := GetFileSize(F, nil);
    if Size > 0 then
    begin
      SetLength(Result, Size);
      // Read raw bytes directly into the string buffer
      if FileRead(F, Pointer(Result)^, Size) <> Size then
        Result := ''; // Read error
    end;
  finally
    FileClose(F);
  end;
end;

function FileFromString(const Content: RawByteString; const FileName: TFileName): boolean;
var
  F: THandle;
  Size: PtrInt;
begin
  result := false;
  if FileName = '' then
    exit;
  F := FileCreate(FileName);
  if F <> INVALID_HANDLE_VALUE then
  try
    Size := length(Content);
    if Size = 0 then
      result := true // create an empty file
    else
      result := FileWrite(F, Pointer(Content)^, Size) = Size;
  finally
    FileClose(F);
  end;
end;

function GetWindowProcessAndClass(HWND: HWND; out AProcess, AClass: string): Boolean;
var
  PID: DWORD;
  hProcess: THandle;
  Buffer: array[0..MAX_PATH] of WChar;
  Size: DWORD;
begin
  Result := False;
  AProcess := '';
  AClass := '';
  if HWND = 0 then Exit;

  // 1. Get Class Name
  if GetClassNameW(HWND, Buffer, Length(Buffer)) > 0 then
    AClass := string(Buffer);

  // 2. Get Process Name
  GetWindowThreadProcessId(HWND, @PID);
  if PID <> 0 then
  begin
    hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, PID);
    if hProcess <> 0 then
    try
      Size := MAX_PATH;
      if QueryFullProcessImageNameW(hProcess, 0, Buffer, Size) then
      begin
        AProcess := ExtractFileName(string(Buffer));
        Result := True;
      end;
    finally
      CloseHandle(hProcess);
    end;
  end;
end;

{ TLayoutEngine }

constructor TLayoutEngine.Create(const AConfigPath: string);
begin
  inherited Create;
  FConfigPath := AConfigPath;
  Load;
end;

procedure TLayoutEngine.Load;
var
  JSON: RawUTF8;
begin
  if not FileExists(FConfigPath) then
  begin
    // Create a default structural setup if the file doesn't exist
    SetLength(FConfig.Rules, 2);
    FConfig.Rules[0].PresetName := 'Zen Mode';
    FConfig.Rules[0].ProcessName := ''; // Global
    FConfig.Rules[0].ClassName := '';
    FConfig.Rules[0].WidthPercent := 60.0;
    FConfig.Rules[0].HeightPercent := 85.0;
    FConfig.Rules[0].Anchor := amCenter;
    FConfig.Rules[0].KeepAspectRatio := True;

    FConfig.Rules[1].PresetName := 'Detailed Coding';
    FConfig.Rules[1].ProcessName := 'bds.exe'; // Rad Studio IDE
    FConfig.Rules[1].ClassName := '';
    FConfig.Rules[1].WidthPercent := 100.0;
    FConfig.Rules[1].HeightPercent := 100.0;
    FConfig.Rules[1].Anchor := amLeftHalf;
    FConfig.Rules[1].KeepAspectRatio := False;

    Save;
    Exit;
  end;

  JSON := StringFromFile(FConfigPath);
  // Extremely fast record deserialization using mORMot 2
  RecordLoadJson(FConfig, JSON, TypeInfo(TAppLayoutConfig));
end;

procedure TLayoutEngine.Save;
var
  JSON: RawUTF8;
begin
  // Fast serialization using mORMot 2 RTTI
  JSON := RecordSaveJson(FConfig, TypeInfo(TAppLayoutConfig));
  // Format for standard human readability
  JSON := JsonReformat(JSON, jsonHumanReadable);
  FileFromString(JSON, FConfigPath);
end;

function TLayoutEngine.FindMatchingRule(const APresetName, AProcess: string; const AClassName: string): PAppLayoutRule;
var
  I: Integer;
  BestMatch: PAppLayoutRule;
begin
  BestMatch := nil;
  for I := 0 to High(FConfig.Rules) do
  begin
    if SameText(FConfig.Rules[I].PresetName, APresetName) then
    begin
      // 1. Check exact Class + Process Match (Highest Priority)
      if (FConfig.Rules[I].ProcessName <> '') and (FConfig.Rules[I].ClassName <> '') then
      begin
        if SameText(FConfig.Rules[I].ProcessName, AProcess) and SameText(FConfig.Rules[I].ClassName, AClassName) then
          Exit(@FConfig.Rules[I]);
      end
      // 2. Process only matches (Medium Priority)
      else if (FConfig.Rules[I].ProcessName <> '') and (FConfig.Rules[I].ClassName = '') then
      begin
        if SameText(FConfig.Rules[I].ProcessName, AProcess) then
          BestMatch := @FConfig.Rules[I];
      end
      // 3. Global rule match (Lowest Priority fallback)
      else if (FConfig.Rules[I].ProcessName = '') and (FConfig.Rules[I].ClassName = '') then
      begin
        if BestMatch = nil then
          BestMatch := @FConfig.Rules[I];
      end;
    end;
  end;
  Result := BestMatch;
end;

procedure TLayoutEngine.ApplyRule(HWND: HWND; const ARule: TAppLayoutRule);
var
  Monitor: TMonitor;
  MonRect: TRect;
  MonW, MonH, NewW, NewH, NewX, NewY: Integer;
  Placement: TWindowPlacement;
  NormalW, NormalH: Integer;
  WindowAspect, TargetW, TargetH: Double;
begin
  if HWND = 0 then Exit;

  Monitor := Screen.MonitorFromWindow(HWND);
  if Monitor = nil then Exit;
  MonRect := Monitor.WorkareaRect; // Prevent overlapping the taskbar [11]
  MonW := MonRect.Width;
  MonH := MonRect.Height;

  if (MonW <= 0) or (MonH <= 0) then Exit;

  Placement.Length := SizeOf(TWindowPlacement);
  if not GetWindowPlacement(HWND, @Placement) then Exit;

  NormalW := Placement.rcNormalPosition.Width;
  NormalH := Placement.rcNormalPosition.Height;

  // Aspect Ratio calculations
  if ARule.KeepAspectRatio and (NormalW > 0) and (NormalH > 0) then
  begin
    WindowAspect := NormalW / NormalH;
    TargetW := MonW * (ARule.WidthPercent / 100.0);
    TargetH := MonH * (ARule.HeightPercent / 100.0);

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
    NewW := Round(MonW * (ARule.WidthPercent / 100.0));
    NewH := Round(MonH * (ARule.HeightPercent / 100.0));
  end;

  // Layout snap calculations (Anchor Positioning)
  case ARule.Anchor of
    amCenter:
      begin
        NewX := MonRect.Left + (MonW - NewW) div 2;
        NewY := MonRect.Top + (MonH - NewH) div 2;
      end;
    amTopLeft:
      begin
        NewX := MonRect.Left;
        NewY := MonRect.Top;
      end;
    amTopRight:
      begin
        NewX := MonRect.Right - NewW;
        NewY := MonRect.Top;
      end;
    amBottomLeft:
      begin
        NewX := MonRect.Left;
        NewY := MonRect.Bottom - NewH;
      end;
    amBottomRight:
      begin
        NewX := MonRect.Right - NewW;
        NewY := MonRect.Bottom - NewH;
      end;
    amLeftHalf:
      begin
        NewX := MonRect.Left;
        NewY := MonRect.Top;
        NewW := MonW div 2;
        NewH := MonH;
      end;
    amRightHalf:
      begin
        NewX := MonRect.Left + MonW div 2;
        NewY := MonRect.Top;
        NewW := MonW div 2;
        NewH := MonH;
      end;
    amTopHalf:
      begin
        NewX := MonRect.Left;
        NewY := MonRect.Top;
        NewW := MonW;
        NewH := MonH div 2;
      end;
    amBottomHalf:
      begin
        NewX := MonRect.Left;
        NewY := MonRect.Top + MonH div 2;
        NewW := MonW;
        NewH := MonH div 2;
      end;
  else
    begin
      NewX := Placement.rcNormalPosition.Left;
      NewY := Placement.rcNormalPosition.Top;
    end;
  end;

  Placement.rcNormalPosition := Rect(NewX, NewY, NewX + NewW, NewY + NewH);
  Placement.showCmd := SW_SHOWNORMAL;
  SetWindowPlacement(HWND, @Placement);
end;

procedure TLayoutEngine.ApplyPresetToWindow(HWND: HWND; const APresetName: string);
var
  ProcessName, ClassName: string;
  Rule: PAppLayoutRule;
begin
  if GetWindowProcessAndClass(HWND, ProcessName, ClassName) then
  begin
    Rule := FindMatchingRule(APresetName, ProcessName, ClassName);
    if Rule <> nil then
      ApplyRule(HWND, Rule^);
  end;
end;

function TLayoutEngine.GetUniquePresetNames: TArray<string>;
var
  I: Integer;
  List: TStringList;
begin
  List := TStringList.Create;
  try
    List.Sorted := True;
    List.Duplicates := dupIgnore;
    for I := 0 to High(FConfig.Rules) do
    begin
      if FConfig.Rules[I].PresetName <> '' then
        List.Add(FConfig.Rules[I].PresetName);
    end;
    Result := List.ToStringArray;
  finally
    List.Free;
  end;
end;

end.
