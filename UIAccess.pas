unit UIAccess;

interface

uses
  {$IFDEF VER370}
  Winapi.Windows;
  {$ELSE}
  Windows;
  {$ENDIF}

function PrepareForUIAccess(out fUIAccess: Boolean): DWORD;

implementation

uses
{$IFDEF VER370}
  System.SysUtils,
  Winapi.TlHelp32,
  Winapi.WTSApi32;
{$ELSE}
  SysUtils,
  TlHelp32;
{$ENDIF}

const
  ERROR_NOT_FOUND = 2;
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

function DuplicateWinloginToken(dwSessionId: DWORD; dwDesiredAccess: DWORD; out phToken: THandle): DWORD;
var
  ps: TPrivilegeSet;
  luid: TLargeInteger;
  hSnapshot: THandle;
  pe: TProcessEntry32;
  bCont, bFound: Boolean;
  hProcess, hToken: THandle;
  dwRetLen, sid: DWORD;
  fTcb: BOOL;
const
  SE_TCB_NAME = 'SeTcbPrivilege'; //defined in Winapi.Windows on newer delphi
begin
  Result := GetLastError;
  phToken := 0;

  if not LookupPrivilegeValue(nil, SE_TCB_NAME, luid) then
    Exit;

  ps.PrivilegeCount := 1;
  ps.Control := PRIVILEGE_SET_ALL_NECESSARY;
  ps.Privilege[0].Luid := luid;
  ps.Privilege[0].Attributes := 0;

  hSnapshot := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if hSnapshot = INVALID_HANDLE_VALUE then
    Exit;

  try
    pe.dwSize := SizeOf(TProcessEntry32);
    Result := ERROR_FILE_NOT_FOUND; //ERROR_NOT_FOUND
    bFound := False;

    bCont := Process32First(hSnapshot, pe);
    while bCont do
    begin
      if CompareText(pe.szExeFile, 'winlogon.exe') = 0 then
      begin
        hProcess := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pe.th32ProcessID);
        if hProcess <> 0 then
        try
          if OpenProcessToken(hProcess, TOKEN_QUERY or TOKEN_DUPLICATE, hToken) then
          try
            if PrivilegeCheck(hToken, ps, fTcb) and fTcb then
            begin
              if GetTokenInformation(hToken, TokenSessionId, @sid, SizeOf(sid), dwRetLen) and (sid = dwSessionId) then
              begin
                bFound := True;
                if DuplicateTokenEx(hToken, dwDesiredAccess, nil, SecurityImpersonation, TokenImpersonation, phToken) then
                  Result := ERROR_SUCCESS
                else
                  Result := GetLastError;
              end;
            end;
          finally
            CloseHandle(hToken);
          end;
        finally
          CloseHandle(hProcess);
        end;
      end;

      if bFound then
        Break;

      bCont := Process32Next(hSnapshot, pe);
    end;
  finally
    CloseHandle(hSnapshot);
  end;
end;

function CreateUIAccessToken(out phToken: THandle): DWORD;
var
  hTokenSelf, hTokenSystem: THandle;
  dwSessionId, dwRetLen: DWORD;
  bUIAccess: BOOL;
begin
  Result := GetLastError;
  phToken := 0;

  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY or TOKEN_DUPLICATE, hTokenSelf) then
    Exit;

  try
    if GetTokenInformation(hTokenSelf, TokenSessionId, @dwSessionId, SizeOf(dwSessionId), dwRetLen) then
    begin
      Result := DuplicateWinloginToken(dwSessionId, TOKEN_IMPERSONATE, hTokenSystem);
      if Result = ERROR_SUCCESS then
      try
        if SetThreadToken(nil, hTokenSystem) then
        begin
          try
            if DuplicateTokenEx(hTokenSelf, TOKEN_QUERY or TOKEN_DUPLICATE or TOKEN_ASSIGN_PRIMARY or TOKEN_ADJUST_DEFAULT,
              nil, SecurityAnonymous, TokenPrimary, phToken) then
            begin
              bUIAccess := True;
              if not SetTokenInformation(phToken, TokenUIAccess, @bUIAccess, SizeOf(bUIAccess)) then
              begin
                Result := GetLastError;
                CloseHandle(phToken);
                phToken := 0;
              end;
            end
            else
              Result := GetLastError;
          finally
            RevertToSelf;
          end;
        end
        else
          Result := GetLastError;
      finally
        CloseHandle(hTokenSystem);
      end;
    end
    else
      Result := GetLastError;
  finally
    CloseHandle(hTokenSelf);
  end;
end;

function CheckForUIAccess(out dwErr: DWORD; out pfUIAccess: Boolean): Boolean;
var
  hToken: THandle;
  dwRetLen: DWORD;
  fUIAccessValue: DWORD;
begin
  Result := False;
  pfUIAccess := False;
  dwErr := 0;

  if OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, hToken) then
  try
    if GetTokenInformation(hToken, TokenUIAccess, @fUIAccessValue, SizeOf(fUIAccessValue), dwRetLen) then
    begin
      pfUIAccess := (fUIAccessValue <> 0);
      Result := True;
    end
    else
      dwErr := GetLastError;
  finally
    CloseHandle(hToken);
  end
  else
    dwErr := GetLastError;
end;

function PrepareForUIAccess(out fUIAccess: Boolean): DWORD;
var
  hTokenUIAccess: THandle;
  si: TStartupInfo;
  pi: TProcessInformation;
begin
  fUIAccess := False;
  Result := ERROR_GEN_FAILURE;

  if CheckForUIAccess(Result, fUIAccess) then
  begin
    if fUIAccess then
    begin
      Result := ERROR_SUCCESS;
    end
    else
    begin
      Result := CreateUIAccessToken(hTokenUIAccess);
      if Result = ERROR_SUCCESS then
      try
        FillChar(si, SizeOf(si), 0);
        si.cb := SizeOf(si);
        GetStartupInfo(si);

        if CreateProcessAsUser(hTokenUIAccess, nil, PChar(GetCommandLine), nil, nil, False, 0, nil, nil, si, pi) then
        begin
          CloseHandle(pi.hProcess);
          CloseHandle(pi.hThread);
          Halt(0); // Exit current process the new one will take over
        end
        else
        begin
          Result := GetLastError;
        end;
      finally
        CloseHandle(hTokenUIAccess);
      end;
    end;
  end;
end;

end.

