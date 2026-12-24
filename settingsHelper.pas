unit settingsHelper;

interface

uses
  Classes, JsonDataObjects, Generics.Collections;

{.$M+} // or {$TYPEINFO ON}
type
  TCustomCommand = record
    CommandLine: string;
    Parameters: string;
    Hidden: Boolean;
  end;

  TAppSettings = class
  private
    procedure SetDefaults;
  public
    // Hot Corners
    TopLeft: string;
    TopRight: string;
    BotLeft: string;
    BotRight: string;
    // Advanced
    GlobalDelay: Boolean;
    GlobalDelayVal: Integer;
    TopLeftDelay: Boolean;
    TopLeftVal: Integer;
    TopRightDelay: Boolean;
    TopRightVal: Integer;
    BotLeftDelay: Boolean;
    BotLeftVal: Integer;
    BotRightDelay: Boolean;
    BotRightVal: Integer;

    ShowCountDown: Boolean;
    IgnoreFullScreen: Boolean;

    CustomCommandsEnabled: Boolean;
    CustomCommands: TList<TCustomCommand>;

    constructor Create;
    destructor Destroy; override;
  end;

{.$M-}

function GetSettingsFilePath: string;
procedure LoadSettings(Settings: TAppSettings);
procedure SaveSettings(const Settings: TAppSettings);

implementation

uses
  Windows, StrUtils, SysUtils;

function GetSettingsFilePath: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'settings.json';
end;

procedure LoadSettings(Settings: TAppSettings);
var
  JsonRoot, GralSettings, AdvSettings, CmdObj: TJsonObject;
  CommandsArray: TJsonArray;
  SettingsFile: string;
  I: Integer;
  Cmd: TCustomCommand;
begin
  if not Assigned(Settings) then
    Exit;

  Settings.SetDefaults;

  SettingsFile := GetSettingsFilePath;
  if not FileExists(SettingsFile) then
    Exit;

  try
    JsonRoot := TJsonObject.ParseFromFile(SettingsFile) as TJsonObject;
    if not Assigned(JsonRoot) then
      Exit;

    try
      GralSettings := JsonRoot.O['General'];
      if not Assigned(GralSettings) then
        Exit;
      Settings.TopLeft := GralSettings.S['TopLeft'];
      Settings.TopRight := GralSettings.S['TopRight'];
      Settings.BotLeft := GralSettings.S['BotLeft'];
      Settings.BotRight := GralSettings.S['BotRight'];

      AdvSettings := JsonRoot.O['Advanced'];
      if not Assigned(AdvSettings) then
        Exit;

      Settings.GlobalDelay := AdvSettings.B['GlobalDelay'];
      Settings.GlobalDelayVal := AdvSettings.I['GlobalDelayVal'];
      Settings.TopLeftDelay := AdvSettings.B['TopLeftDelay'];
      Settings.TopLeftVal := AdvSettings.I['TopLeftVal'];
      Settings.TopRightDelay := AdvSettings.B['TopRightDelay'];
      Settings.TopRightVal := AdvSettings.I['TopRightVal'];
      Settings.BotLeftDelay := AdvSettings.B['BotLeftDelay'];
      Settings.BotLeftVal := AdvSettings.I['BotLeftVal'];
      Settings.BotRightDelay := AdvSettings.B['BotRightDelay'];
      Settings.BotRightVal := AdvSettings.I['BotRightVal'];
      Settings.ShowCountDown := AdvSettings.B['ShowCountDown'];
      Settings.IgnoreFullScreen := AdvSettings.B['IgnoreFullScreen'];
      Settings.CustomCommandsEnabled := AdvSettings.B['CustomCommand'];

      CommandsArray := AdvSettings.A['CustomCommands'];
      if Assigned(CommandsArray) and (CommandsArray.Count > 0) then
      begin
        Settings.CustomCommands.Clear;
        for I := 0 to CommandsArray.Count - 1 do
        begin
          CmdObj := CommandsArray.O[I];
          if Assigned(CmdObj) then
          begin
            Cmd.CommandLine := CmdObj.S['commandline'];
            Cmd.Parameters := CmdObj.S['parameters'];
            Cmd.Hidden := CmdObj.B['hidden'];
            Settings.CustomCommands.Add(Cmd);
          end;
        end;
      end;
    finally
      JsonRoot.Free;
    end;

  except
    // Gracefully handle errors, falling back to defaults
  end;
end;

procedure SaveSettings(const Settings: TAppSettings);
var
  JsonRoot, GralSettings, AdvSettings: TJsonObject;
  CommandsArray: TJsonArray;
  Command: TCustomCommand;
begin
  if not Assigned(Settings) then Exit;

  JsonRoot := TJsonObject.Create;
  try
    GralSettings := JsonRoot.O['General'];
    GralSettings.S['TopLeft'] := Settings.TopLeft;
    GralSettings.S['TopRight'] := Settings.TopRight;
    GralSettings.S['BotLeft'] := Settings.BotLeft;
    GralSettings.S['BotRight'] := Settings.BotRight;

    AdvSettings := JsonRoot.O['Advanced'];
    AdvSettings.B['GlobalDelay'] := Settings.GlobalDelay;
    AdvSettings.I['GlobalDelayVal'] := Settings.GlobalDelayVal;
    AdvSettings.B['TopLeftDelay'] := Settings.TopLeftDelay;
    AdvSettings.I['TopLeftVal'] := Settings.TopLeftVal;
    AdvSettings.B['TopRightDelay'] := Settings.TopRightDelay;
    AdvSettings.I['TopRightVal'] := Settings.TopRightVal;
    AdvSettings.B['BotLeftDelay'] := Settings.BotLeftDelay;
    AdvSettings.I['BotLeftVal'] := Settings.BotLeftVal;
    AdvSettings.B['BotRightDelay'] := Settings.BotRightDelay;
    AdvSettings.I['BotRightVal'] := Settings.BotRightVal;
    AdvSettings.B['ShowCountDown'] := Settings.ShowCountDown;
    AdvSettings.B['IgnoreFullScreen'] := Settings.IgnoreFullScreen;
    AdvSettings.B['CustomCommand'] := Settings.CustomCommandsEnabled;

    CommandsArray := AdvSettings.A['CustomCommands'];

    for Command in Settings.CustomCommands do
    begin
      with CommandsArray.AddObject do
      begin
        S['commandline'] := Command.CommandLine;
        S['parameters'] := Command.Parameters;
        B['hidden'] := Command.Hidden;
      end;
    end;

    JsonRoot.SaveToFile(GetSettingsFilePath, False);
  finally
    JsonRoot.Free;
  end;
end;

{ TAppSettings }

constructor TAppSettings.Create;
begin
  inherited;
  CustomCommands := TList<TCustomCommand>.Create;
  SetDefaults;
end;

destructor TAppSettings.Destroy;
begin
  CustomCommands.Free;
  inherited;
end;

procedure TAppSettings.SetDefaults;
begin
  TopLeft := '';
  TopRight := '';
  BotLeft := '';
  BotRight := '';
  GlobalDelay := False;
  GlobalDelayVal := 0;
  TopLeftDelay := False;
  TopLeftVal := 0;
  TopRightDelay := False;
  TopRightVal := 0;
  BotLeftDelay := False;
  BotLeftVal := 0;
  BotRightDelay := False;
  BotRightVal := 0;
  ShowCountDown := True;
  IgnoreFullScreen := False;
  CustomCommandsEnabled := False;

  CustomCommands.Clear;

//  Cmd.CommandLine := '';
//  Cmd.Parameters := '';
//  Cmd.Hidden := False;
//
//  for I := 1 to 4 do
//  begin
//    CustomCommands.Add(Cmd);
//  end;

end;

end.
