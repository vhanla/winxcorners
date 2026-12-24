{******************************************************************************
  WallpaperRenderer.pas

  Reverse-engineered desktop-wallpaper rendering algorithm cloned from
  shell32.dll (Windows 10/11 x64, class CWallpaperRenderer).

  Analysed with IDA Pro + ida-pro-mcp.  Key functions decompiled:
    0x1800d21d4  ReadWallpaperStyleFromReg
    0x1800d5a94  ReadPolicyForWallpaper
    0x1800386ec  CWallpaperRenderer::s_GetWallpaperHelper
    0x1800386b4  CWallpaperRenderer::s_SetWallpaperHelper
    0x1805054cc  CWallpaperRenderer::_DetermineImageScale
    0x180505a4c  CWallpaperRenderer::_GetOffsetAndTileMode
    0x180504c84  CWallpaperRenderer::_CreateBitmapOfDesktopWallpaper
    0x1800c11b8  CWallpaperRenderer::PaintWallpaper
    0x1800c0de8  CWallpaperRenderer::PaintMonitor

  Registry keys (HKCU\Control Panel\Desktop):
    Wallpaper        REG_SZ  – full path to the image file
    TileWallpaper    REG_SZ  – "0" | "1"
    WallpaperStyle   REG_SZ  – "0" | "2" | "6" | "10" | "22"
      0  = Center   (DWPOS_CENTER)
      2  = Stretch  (DWPOS_STRETCH)
      6  = Fit      (DWPOS_FIT)
     10  = Fill     (DWPOS_FILL)
     22  = Span     (DWPOS_SPAN)
    TileWallpaper=1 overrides WallpaperStyle → Tile (DWPOS_TILE)

  Policy / MDM override keys (higher priority than Control Panel\Desktop):
    HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System\Wallpaper
    HKLM\Software\Microsoft\Windows\CurrentVersion\PersonalizationCSP\DesktopImagePath

  Compiler: Delphi 10.4+ (Sydney / Athens)
  Requires: Vcl.Graphics, Vcl.Imaging.pngimage, Vcl.Imaging.jpeg
******************************************************************************}

unit WallpaperRenderer;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Math,
  System.Win.Registry,
  Vcl.Graphics,
  Vcl.Imaging.pngimage,   // PNG support
  Vcl.Imaging.jpeg;       // JPEG support

{ ============================================================================
  Public types
  ============================================================================ }

type
  /// <summary>
  ///   Direct mirror of DESKTOP_WALLPAPER_POSITION (ShObjIdl.h).
  ///   Values are the internal enum ordinals used inside shell32.
  /// </summary>
  TDesktopWallpaperPosition = (
    dwpCenter  = 0,   // WallpaperStyle=0,  TileWallpaper=0  → centred, no scale
    dwpTile    = 1,   // TileWallpaper=1                      → tiled, no scale
    dwpStretch = 2,   // WallpaperStyle=2,  TileWallpaper=0  → stretched to fill
    dwpFit     = 3,   // WallpaperStyle=6,  TileWallpaper=0  → fit inside (letterbox)
    dwpFill    = 4,   // WallpaperStyle=10, TileWallpaper=0  → fill (crop edges)
    dwpSpan    = 5    // WallpaperStyle=22, TileWallpaper=0  → span all monitors
  );

{ ============================================================================
  Registry I/O
  ============================================================================ }

/// <summary>
///   Reads the current wallpaper position from
///   HKCU\Control Panel\Desktop (TileWallpaper + WallpaperStyle).
///   Faithful port of ReadWallpaperStyleFromReg @ 0x1800d21d4.
/// </summary>
function  ReadWallpaperPositionFromReg: TDesktopWallpaperPosition;

/// <summary>
///   Writes the wallpaper position back to
///   HKCU\Control Panel\Desktop.
/// </summary>
procedure WriteWallpaperPositionToReg(APosition: TDesktopWallpaperPosition);

/// <summary>
///   Returns the current wallpaper file path.
///   Tries SPI_GETDESKWALLPAPER first, falls back to the registry value.
///   Port of CWallpaperRenderer::s_GetWallpaperHelper @ 0x1800386ec.
/// </summary>
function  GetCurrentWallpaperPath: string;

/// <summary>
///   Checks Group Policy and MDM overrides for the wallpaper path.
///   Port of ReadPolicyForWallpaper @ 0x1800d5a94.
///   Returns True and sets APath if a policy/MDM override is active.
/// </summary>
function  ReadPolicyWallpaperPath(out APath: string): Boolean;

{ ============================================================================
  Rendering helpers (low-level, mirrors of private CWallpaperRenderer methods)
  ============================================================================ }

/// <summary>
///   Computes the scaled image dimensions for a given position and monitor.
///   Port of CWallpaperRenderer::_DetermineImageScale @ 0x1805054cc.
///
///   Input:  AMonitorRect  – monitor rectangle in screen coords
///           APosition     – rendering mode
///           AWidth/Height – natural image dimensions (in/out)
///   Output: AWidth/Height – target render dimensions
/// </summary>
procedure DetermineImageScale(
  const AMonitorRect: TRect;
  APosition: TDesktopWallpaperPosition;
  var AWidth, AHeight: Integer);

/// <summary>
///   Computes where (top-left, in monitor-relative coords) to place
///   the scaled image on the canvas.
///   Port of CWallpaperRenderer::_GetOffsetAndTileMode @ 0x180505a4c.
///
///   For TILE mode the returned offset is the top-left of the first
///   tile, which may be negative (off-screen to the left/above) so
///   that the tile pattern aligns across monitors.
/// </summary>
procedure GetWallpaperOffset(
  const AMonitorRect: TRect;
  AImgWidth, AImgHeight: Integer;
  APosition: TDesktopWallpaperPosition;
  out AOffsetX, AOffsetY: Integer);

{ ============================================================================
  Main rendering entry points
  ============================================================================ }

/// <summary>
///   Creates an HBITMAP (monitor-sized) with the wallpaper rendered into it.
///   Port of CWallpaperRenderer::_CreateBitmapOfDesktopWallpaper @ 0x180504c84.
///
///   ASourceBitmap – unscaled source image (HBITMAP, any size)
///   AMonitorRect  – target monitor rectangle in screen coords
///   APosition     – rendering mode
///
///   Returns an HBITMAP the caller must DeleteObject().
///   Returns 0 on failure (fills caller's DC with background colour).
/// </summary>
function  CreateWallpaperBitmap(
  ASourceBitmap: HBITMAP;
  const AMonitorRect: TRect;
  APosition: TDesktopWallpaperPosition): HBITMAP;

/// <summary>
///   Paints the wallpaper for a given monitor into ADestDC, clipped to
///   AUpdateRect.
///   Port of CWallpaperRenderer::PaintWallpaper @ 0x1800c11b8 /
///            CWallpaperRenderer::PaintMonitor   @ 0x1800c0de8.
/// </summary>
procedure PaintWallpaper(
  ADestDC        : HDC;
  const AMonitorRect : TRect;
  const AUpdateRect  : TRect;
  const AWallpaperPath: string;
  APosition      : TDesktopWallpaperPosition);

/// <summary>
///   Convenience wrapper: reads all settings from the registry (including
///   policy overrides) and paints onto ADestDC for the given monitor rect.
/// </summary>
procedure PaintCurrentWallpaper(
  ADestDC       : HDC;
  const AMonitorRect: TRect);

/// <summary>
///   Sets the desktop wallpaper via SystemParametersInfo and updates the
///   registry style keys atomically.
///   Port of CWallpaperRenderer::s_SetWallpaperHelper @ 0x1800386b4
///          + WriteWallpaperPositionToReg.
///
///   AUpdateIni – pass SPIF_UPDATEINIFILE (persists across sessions)
///   ANotify    – pass SPIF_SENDCHANGE   (broadcasts WM_SETTINGCHANGE)
/// </summary>
function  SetDesktopWallpaper(
  const APath: string;
  APosition  : TDesktopWallpaperPosition;
  AUpdateIni : Boolean = True;
  ANotify    : Boolean = True): Boolean;

implementation

{ ============================================================================
  Internal constants
  ============================================================================ }

const
  { Registry sub-keys }
  REG_DESKTOP     = 'Control Panel\Desktop';
  REG_POLICY_SYS  = 'Software\Microsoft\Windows\CurrentVersion\Policies\System';
  REG_PERS_CSP    = 'Software\Microsoft\Windows\CurrentVersion\PersonalizationCSP';

  {
    WallpaperStyle values (stored as REG_SZ strings).

    Bit decomposition (from IDA pseudocode @ 0x1800d21d4):
      bit 1 ($02) – scaling is active
      bit 2 ($04) – FIT  (scale-down mode)
      bit 3 ($08) – FILL (scale-up/crop mode)
      bit 4 ($10) – SPAN (multi-monitor)

    Combinations:
      0         → CENTER  (no bit 1 → special zero case)
      2 ($02)   → STRETCH (bit1, no bit2/3/4)
      6 ($06)   → FIT     (bit1 + bit2)
     10 ($0A)   → FILL    (bit1 + bit3)
     22 ($16)   → SPAN    (bit1 + bit4)
  }
  WALLPAPER_STYLE_CENTER  =  0;
  WALLPAPER_STYLE_STRETCH =  2;
  WALLPAPER_STYLE_FIT     =  6;
  WALLPAPER_STYLE_FILL    = 10;
  WALLPAPER_STYLE_SPAN    = 22;

  { SystemParametersInfo action codes }
  SPI_SETDESKWALLPAPER = $0014;
  SPI_GETDESKWALLPAPER = $0073;

{ ============================================================================
  Private registry helpers
  ============================================================================ }

function RegReadStr(
  ARootKey   : HKEY;
  const ASubKey: string;
  const AName: string;
  const ADefault: string): string;
var
  R: TRegistry;
begin
  Result := ADefault;
  R := TRegistry.Create(KEY_READ);
  try
    R.RootKey := ARootKey;
    if R.OpenKeyReadOnly(ASubKey) then
    try
      if R.ValueExists(AName) then
        Result := R.ReadString(AName);
    finally
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
end;

procedure RegWriteStr(
  ARootKey   : HKEY;
  const ASubKey: string;
  const AName: string;
  const AValue: string);
var
  R: TRegistry;
begin
  R := TRegistry.Create(KEY_WRITE);
  try
    R.RootKey := ARootKey;
    if R.OpenKey(ASubKey, {CanCreate=}True) then
    try
      R.WriteString(AName, AValue);
    finally
      R.CloseKey;
    end;
  finally
    R.Free;
  end;
end;

{ ============================================================================
  ReadWallpaperPositionFromReg
  Port of ReadWallpaperStyleFromReg @ 0x1800d21d4

  IDA pseudocode logic (simplified):
    if TileWallpaper = "1":
        return TILE
    wstyle := int(WallpaperStyle, default=10)
    if wstyle = 0:
        return CENTER
    if (wstyle AND $02) <> 0:
        if   (wstyle AND $10) <> 0: return SPAN
        elif (wstyle AND $08) <> 0: return FILL
        else:
            // shell formula: (wstyle AND $04 OR $08) SHR 2
            //   wstyle=2 → ( 0 OR 8) SHR 2 = 2 → STRETCH
            //   wstyle=6 → ( 4 OR 8) SHR 2 = 3 → FIT
            return TDesktopWallpaperPosition((wstyle AND $04 OR $08) SHR 2)
    else:
        return FIT   // fallback for non-zero values without bit-1
  ============================================================================ }

function ReadWallpaperPositionFromReg: TDesktopWallpaperPosition;
var
  sTile  : string;
  sStyle : string;
  wstyle : Integer;
begin
  { 1. Tile takes absolute priority }
  sTile := RegReadStr(HKEY_CURRENT_USER, REG_DESKTOP, 'TileWallpaper', '0');
  if sTile = '1' then
  begin
    Result := dwpTile;
    Exit;
  end;

  { 2. WallpaperStyle (default 10 = FILL, matching the shell default) }
  sStyle := RegReadStr(HKEY_CURRENT_USER, REG_DESKTOP, 'WallpaperStyle', '10');
  wstyle := StrToIntDef(sStyle, WALLPAPER_STYLE_FILL);

  if wstyle = 0 then
    Result := dwpCenter
  else if (wstyle and $02) <> 0 then
  begin
    { Bit 1 set → some form of scaling }
    if   (wstyle and $10) <> 0 then Result := dwpSpan
    else if (wstyle and $08) <> 0 then Result := dwpFill
    else
      { Shell formula: (wstyle AND $04 OR $08) SHR 2
          wstyle=2 (STRETCH) → (0 OR 8) SHR 2 = 2
          wstyle=6 (FIT)     → (4 OR 8) SHR 2 = 3                       }
      Result := TDesktopWallpaperPosition((wstyle and $04 or $08) shr 2)
  end
  else
    Result := dwpFit;  // fallback: non-zero value without bit-1
end;

{ ============================================================================
  WriteWallpaperPositionToReg
  Reverse of the above; sets TileWallpaper + WallpaperStyle.
  ============================================================================ }

procedure WriteWallpaperPositionToReg(APosition: TDesktopWallpaperPosition);
const
  { Lookup: position → WallpaperStyle string }
  STYLE_STR: array[TDesktopWallpaperPosition] of string = (
    '0',   // dwpCenter
    '0',   // dwpTile   (TileWallpaper=1 is the real signal)
    '2',   // dwpStretch
    '6',   // dwpFit
    '10',  // dwpFill
    '22'   // dwpSpan
  );
begin
  if APosition = dwpTile then
  begin
    RegWriteStr(HKEY_CURRENT_USER, REG_DESKTOP, 'TileWallpaper',  '1');
    RegWriteStr(HKEY_CURRENT_USER, REG_DESKTOP, 'WallpaperStyle', '0');
  end
  else
  begin
    RegWriteStr(HKEY_CURRENT_USER, REG_DESKTOP, 'TileWallpaper',  '0');
    RegWriteStr(HKEY_CURRENT_USER, REG_DESKTOP, 'WallpaperStyle', STYLE_STR[APosition]);
  end;
end;

{ ============================================================================
  GetCurrentWallpaperPath
  Port of CWallpaperRenderer::s_GetWallpaperHelper @ 0x1800386ec
  Uses SPI_GETDESKWALLPAPER (0x73), expands env-vars, falls back to registry.
  ============================================================================ }

function GetCurrentWallpaperPath: string;
var
  buf: array[0..MAX_PATH - 1] of WideChar;
begin
  FillChar(buf, SizeOf(buf), 0);
  { SPI_GETDESKWALLPAPER already returns the expanded path }
  if SystemParametersInfoW(SPI_GETDESKWALLPAPER, MAX_PATH, @buf, 0) then
    Result := buf
  else
    Result := RegReadStr(HKEY_CURRENT_USER, REG_DESKTOP, 'Wallpaper', '');
end;

{ ============================================================================
  ReadPolicyWallpaperPath
  Port of ReadPolicyForWallpaper @ 0x1800d5a94

  Priority (highest first):
    1. HKCU\...\Policies\System\Wallpaper
    2. HKCU\...\PersonalizationCSP\DesktopImagePath   (MDM)
    3. HKLM\...\PersonalizationCSP\DesktopImagePath   (MDM machine-wide)
  ============================================================================ }

function ReadPolicyWallpaperPath(out APath: string): Boolean;
var
  s: string;
begin
  Result := False;
  APath  := '';

  { 1. Group Policy (user hive) }
  s := RegReadStr(HKEY_CURRENT_USER, REG_POLICY_SYS, 'Wallpaper', '');
  if s <> '' then
  begin
    APath  := ExpandUNCFileName(s);   // PathExpandEnvStringsWrap equivalent
    Result := True;
    Exit;
  end;

  { 2. MDM / PersonalizationCSP – user hive }
  s := RegReadStr(HKEY_CURRENT_USER, REG_PERS_CSP, 'DesktopImagePath', '');

  { 3. MDM / PersonalizationCSP – machine hive }
  if s = '' then
    s := RegReadStr(HKEY_LOCAL_MACHINE, REG_PERS_CSP, 'DesktopImagePath', '');

  if s <> '' then
  begin
    APath  := s;
    Result := True;
  end;
end;

{ ============================================================================
  DetermineImageScale
  Port of CWallpaperRenderer::_DetermineImageScale @ 0x1805054cc

  Scales AWidth/AHeight IN-PLACE to the dimensions the renderer will request
  from the image loader.

  CENTER / TILE  → unchanged (natural size)
  STRETCH        → AWidth=monW, AHeight=monH  (exact fit, aspect ignored)
  FIT            → uniform scale so image fits inside monitor (fmin)
  FILL           → uniform scale so image fills monitor (fmax, crops edges)
  SPAN           → uniform scale to fill the virtual screen (fmax)
  ============================================================================ }

procedure DetermineImageScale(
  const AMonitorRect: TRect;
  APosition: TDesktopWallpaperPosition;
  var AWidth, AHeight: Integer);
var
  targetW, targetH: Integer;
  scaleX, scaleY, scale: Double;
begin
  if (AWidth <= 0) or (AHeight <= 0) then Exit;

  targetW := AMonitorRect.Right  - AMonitorRect.Left;
  targetH := AMonitorRect.Bottom - AMonitorRect.Top;

  case APosition of

    dwpCenter, dwpTile:
      { Natural size – shell does not resize for these modes }
      ;

    dwpStretch:
      begin
        { Map exactly to monitor dimensions; aspect ratio is not preserved.
          IDA: *a5 = SystemMetrics(monW), *a6 = monH (LABEL_14) }
        AWidth  := targetW;
        AHeight := targetH;
      end;

    dwpFit:
      begin
        { Scale so the whole image fits inside the monitor (letterbox/pillarbox).
          IDA: v14 = fminf(scaleX, scaleY)                                    }
        scaleX := targetW / AWidth;
        scaleY := targetH / AHeight;
        scale  := Min(scaleX, scaleY);
        AWidth  := Round(AWidth  * scale + 0.5);
        AHeight := Round(AHeight * scale + 0.5);
      end;

    dwpFill:
      begin
        { Scale so the image covers the whole monitor (crop allowed).
          IDA: v14 = fmaxf(scaleX, scaleY)                                    }
        scaleX := targetW / AWidth;
        scaleY := targetH / AHeight;
        scale  := Max(scaleX, scaleY);
        AWidth  := Round(AWidth  * scale + 0.5);
        AHeight := Round(AHeight * scale + 0.5);
      end;

    dwpSpan:
      begin
        { Target is the full virtual screen (all monitors combined).
          IDA: GetSystemMetrics(SM_CXVIRTUALSCREEN/SM_CYVIRTUALSCREEN)
          Then fmaxf like FILL (must cover entire virtual screen)             }
        targetW := GetSystemMetrics(SM_CXVIRTUALSCREEN);
        targetH := GetSystemMetrics(SM_CYVIRTUALSCREEN);
        scaleX  := targetW / AWidth;
        scaleY  := targetH / AHeight;
        scale   := Max(scaleX, scaleY);
        AWidth  := Round(AWidth  * scale + 0.5);
        AHeight := Round(AHeight * scale + 0.5);
      end;

  end; { case }
end;

{ ============================================================================
  GetWallpaperOffset
  Port of CWallpaperRenderer::_GetOffsetAndTileMode @ 0x180505a4c

  Returns the position (monitor-relative) of the image's top-left corner on
  the canvas.  The caller clips to monitor bounds as needed.

  Mode notes (from IDA):
    CENTER  → ( (monW-imgW)/2,  (monH-imgH)/2 )
    TILE    → first-tile origin, may be negative (aligns to virtual screen)
    STRETCH → (0, 0)  — image already sized to monitor
    FIT     → ( (monW-imgW)/2,  (monH-imgH)/2 )  — centred with bars
    FILL    → ( (monW-imgW)/2,  (monH-imgH)/3 )  — slightly above centre (IDA /3)
    SPAN    → centred on virtual screen then translated by vscreen origin
  ============================================================================ }

procedure GetWallpaperOffset(
  const AMonitorRect: TRect;
  AImgWidth, AImgHeight: Integer;
  APosition: TDesktopWallpaperPosition;
  out AOffsetX, AOffsetY: Integer);
var
  monW, monH: Integer;
  vscreenX, vscreenY, vscreenW, vscreenH: Integer;
begin
  monW := AMonitorRect.Right  - AMonitorRect.Left;
  monH := AMonitorRect.Bottom - AMonitorRect.Top;
  AOffsetX := 0;
  AOffsetY := 0;

  case APosition of

    dwpCenter:
      begin
        { Centred on the monitor, no scaling }
        AOffsetX := (monW - AImgWidth)  div 2;
        AOffsetY := (monH - AImgHeight) div 2;
      end;

    dwpTile:
      begin
        { The tile pattern is anchored to the virtual screen origin so that
          tiles are seamless across multiple monitors.
          IDA uses GetSystemMetrics(76/77) = SM_XVIRTUALSCREEN / SM_YVIRTUALSCREEN
          to compute the modulo offset.                                        }
        vscreenX := GetSystemMetrics(SM_XVIRTUALSCREEN);
        vscreenY := GetSystemMetrics(SM_YVIRTUALSCREEN);
        if AImgWidth  > 0 then
          AOffsetX := AMonitorRect.Left
                    - ((AMonitorRect.Left - vscreenX) mod AImgWidth)
        else
          AOffsetX := 0;
        if AImgHeight > 0 then
          AOffsetY := AMonitorRect.Top
                    - ((AMonitorRect.Top  - vscreenY) mod AImgHeight)
        else
          AOffsetY := 0;
      end;

    dwpStretch:
      begin
        { Image already fills the monitor exactly after DetermineImageScale }
        AOffsetX := 0;
        AOffsetY := 0;
      end;

    dwpFit:
      begin
        { Centred with letterbox / pillarbox bars }
        AOffsetX := (monW - AImgWidth)  div 2;
        AOffsetY := (monH - AImgHeight) div 2;
      end;

    dwpFill:
      begin
        { IDA pseudocode uses /3 for Y (not /2), placing the image
          slightly above the mathematical centre — a deliberate aesthetic
          choice matching the shell's behaviour.                               }
        AOffsetX := (monW - AImgWidth)  div 2;
        AOffsetY := (monH - AImgHeight) div 3;
      end;

    dwpSpan:
      begin
        { Centre the (virtual-screen-sized) image on the virtual screen,
          then express that as a monitor-relative offset.
          IDA LABEL_10 / LABEL_15 with SM_XVIRTUALSCREEN/SM_YVIRTUALSCREEN   }
        vscreenX := GetSystemMetrics(SM_XVIRTUALSCREEN);
        vscreenY := GetSystemMetrics(SM_YVIRTUALSCREEN);
        vscreenW := GetSystemMetrics(SM_CXVIRTUALSCREEN);
        vscreenH := GetSystemMetrics(SM_CYVIRTUALSCREEN);

        { Absolute top-left of image in screen coords }
        AOffsetX := vscreenX + (vscreenW - AImgWidth)  div 2;
        AOffsetY := vscreenY + (vscreenH - AImgHeight) div 2;

        { Convert to monitor-relative (the BitBlt dst is monitor-relative) }
        Dec(AOffsetX, AMonitorRect.Left);
        Dec(AOffsetY, AMonitorRect.Top);
      end;

  end; { case }
end;

{ ============================================================================
  Private: ScaleBitmapHighQuality
  Uses StretchBlt HALFTONE to approximate WIC bilinear interpolation that
  the real shell32 uses via CMemoryCachedImage::CreateScaledDIB.
  ============================================================================ }

function ScaleBitmapHighQuality(
  ABitmap: HBITMAP;
  ASrcW, ASrcH, ADstW, ADstH: Integer): HBITMAP;
var
  hdcSrc, hdcDst: HDC;
  hOldSrc, hOldDst: HGDIOBJ;
  hDeskDC: HDC;
begin
  Result := 0;
  if (ADstW <= 0) or (ADstH <= 0) then Exit;

  hDeskDC := GetDC(GetDesktopWindow());
  hdcSrc  := CreateCompatibleDC(hDeskDC);
  hdcDst  := CreateCompatibleDC(hDeskDC);
  try
    if (hdcSrc = 0) or (hdcDst = 0) then Exit;

    Result := CreateCompatibleBitmap(hDeskDC, ADstW, ADstH);
    if Result = 0 then Exit;

    hOldSrc := SelectObject(hdcSrc, ABitmap);
    hOldDst := SelectObject(hdcDst, Result);
    try
      SetStretchBltMode(hdcDst, HALFTONE);
      SetBrushOrgEx(hdcDst, 0, 0, nil);
      if not StretchBlt(hdcDst, 0, 0, ADstW, ADstH,
                        hdcSrc, 0, 0, ASrcW, ASrcH, SRCCOPY) then
      begin
        DeleteObject(Result);
        Result := 0;
      end;
    finally
      SelectObject(hdcSrc, hOldSrc);
      SelectObject(hdcDst, hOldDst);
    end;
  finally
    DeleteDC(hdcSrc);
    DeleteDC(hdcDst);
    ReleaseDC(GetDesktopWindow(), hDeskDC);
  end;
end;

{ ============================================================================
  CreateWallpaperBitmap
  Port of CWallpaperRenderer::_CreateBitmapOfDesktopWallpaper @ 0x180504c84

  Steps (matching the IDA pseudocode):
    1. Get natural image size via GetObject.
    2. Call DetermineImageScale → compute scaled dimensions.
    3. Scale the source bitmap (StretchBlt HALFTONE ≈ WIC linear).
    4. Create a monitor-sized canvas bitmap.
    5. FillRect with COLOR_BACKGROUND (brush #2, IDA: FillRect …, (HBRUSH)2).
    6. Dispatch to mode-specific BitBlt path:
         TILE   – tile loop anchored to virtual screen
         SPAN   – single BitBlt with computed clip from virtual-screen offset
         others – single BitBlt with clip rect derived from offset (x,y)
  ============================================================================ }

function CreateWallpaperBitmap(
  ASourceBitmap: HBITMAP;
  const AMonitorRect: TRect;
  APosition: TDesktopWallpaperPosition): HBITMAP;
var
  monW, monH: Integer;
  bmpData: tagBITMAP;
  imgW, imgH: Integer;     // scaled render dimensions
  scaledBmp: HBITMAP;      // may equal ASourceBitmap if no scale needed
  hDeskDC: HDC;
  hdcCanvas, hdcImg: HDC;
  hOldCanvas, hOldImg: HGDIOBJ;
  bgBrush: HBRUSH;
  LfillRect: TRect;
  offX, offY: Integer;
  { for non-tile/non-span: clipping variables }
  srcX, srcY: Integer;     // first source pixel to copy
  dstX, dstY: Integer;     // first dest   pixel to receive
  drawW, drawH: Integer;   // pixels to copy in each dimension
  { for tile: }
  curX, curY: Integer;
begin
  Result := 0;
  if ASourceBitmap = 0 then Exit;

  monW := AMonitorRect.Right  - AMonitorRect.Left;
  monH := AMonitorRect.Bottom - AMonitorRect.Top;
  if (monW <= 0) or (monH <= 0) then Exit;

  { ---- 1. Natural image dimensions ---------------------------------------- }
  FillChar(bmpData, SizeOf(bmpData), 0);
  if GetObject(ASourceBitmap, SizeOf(bmpData), @bmpData) <> SizeOf(bmpData) then
    Exit;
  imgW := bmpData.bmWidth;
  imgH := bmpData.bmHeight;
  if (imgW <= 0) or (imgH <= 0) then Exit;

  { ---- 2. Scaled dimensions ----------------------------------------------- }
  DetermineImageScale(AMonitorRect, APosition, imgW, imgH);

  { ---- 3. Scale the source bitmap ----------------------------------------- }
  if (imgW <> bmpData.bmWidth) or (imgH <> bmpData.bmHeight) then
    scaledBmp := ScaleBitmapHighQuality(
                   ASourceBitmap,
                   bmpData.bmWidth, bmpData.bmHeight,
                   imgW, imgH)
  else
    scaledBmp := ASourceBitmap;  // no rescaling required

  if scaledBmp = 0 then Exit;

  { ---- 4. Create monitor-sized canvas ------------------------------------- }
  hDeskDC   := GetDC(GetDesktopWindow());
  hdcCanvas := CreateCompatibleDC(hDeskDC);
  hdcImg    := CreateCompatibleDC(hDeskDC);
  try
    if (hdcCanvas = 0) or (hdcImg = 0) then Exit;

    Result := CreateCompatibleBitmap(hDeskDC, monW, monH);
    if Result = 0 then Exit;

    hOldCanvas := SelectObject(hdcCanvas, Result);
    hOldImg    := SelectObject(hdcImg,    scaledBmp);
    try
      { ---- 5. Fill background with COLOR_BACKGROUND ----------------------- }
      { IDA: FillRect(v16, &rc, (HBRUSH)2)
             HBRUSH(2) = GetStockObject stock-brush for system background     }
      LfillRect.Left := 0;
      LfillRect.Top := 0;
      LfillRect.Width := monW;
      LfillRect.Height := monH;
      bgBrush  := GetSysColorBrush(COLOR_BACKGROUND);
      FillRect(hdcCanvas, LfillRect, bgBrush);

      { ---- 6. Compute placement offset ------------------------------------ }
      GetWallpaperOffset(AMonitorRect, imgW, imgH, APosition, offX, offY);

      { ---- 7. Mode-specific BitBlt ---------------------------------------- }
      case APosition of

        { -------------------------------------------------------------------- }
        { TILE: loop that stamps tiles across the canvas.                      }
        { IDA tile loop @ line containing:                                     }
        {   for i := top - (top-v21) % imgH  while i < monBottom              }
        {     do  BitBlt(dst, tileX-monLeft, i-monTop, imgW, imgH, src,0,0)   }
        { -------------------------------------------------------------------- }
        dwpTile:
          begin
            { offX/offY already hold the first-tile top-left (monitor-relative)
              from GetWallpaperOffset; may be negative.                        }
            curY := offY;
            while curY < monH do
            begin
              curX := offX;
              while curX < monW do
              begin
                BitBlt(hdcCanvas,
                  curX, curY, imgW, imgH,
                  hdcImg, 0, 0, SRCCOPY);
                Inc(curX, imgW);
              end;
              Inc(curY, imgH);
            end;
          end;

        { -------------------------------------------------------------------- }
        { SPAN: single BitBlt; offX/offY are monitor-relative.                }
        { IDA `else if v14 == 5` branch:                                       }
        {   BitBlt(dst, x-left, y-top, imgW, imgH, src, 0, 0)                }
        { Because DetermineImageScale + GetWallpaperOffset already translated  }
        { everything to monitor-relative coords, we only need to clip.        }
        { -------------------------------------------------------------------- }
        dwpSpan:
          begin
            { Source pixel to start from (if image hangs off the left/top) }
            srcX := Max(0, -offX);
            srcY := Max(0, -offY);
            { Destination pixel (clamped to canvas bounds) }
            dstX := Max(0,  offX);
            dstY := Max(0,  offY);
            { How many pixels fit }
            drawW := Min(imgW - srcX, monW - dstX);
            drawH := Min(imgH - srcY, monH - dstY);
            if (drawW > 0) and (drawH > 0) then
              BitBlt(hdcCanvas, dstX, dstY, drawW, drawH,
                     hdcImg, srcX, srcY, SRCCOPY);
          end;

        { -------------------------------------------------------------------- }
        { CENTER / STRETCH / FIT / FILL                                        }
        { IDA else-branch with the v32/v37 clip calculation:                   }
        {   srcX = if x<0 then -x else 0                                       }
        {   srcY = if y<0 then -y else 0                                       }
        {   dstX = max(0, x),  dstY = max(0, y)                               }
        {   drawW = min( imgW - max(0,-x),  monW - max(0,x) )                 }
        {   drawH = min( imgH - max(0,-y),  monH - max(0,y) )                 }
        { -------------------------------------------------------------------- }
        else
          begin
            srcX  := Max(0, -offX);
            srcY  := Max(0, -offY);
            dstX  := Max(0,  offX);
            dstY  := Max(0,  offY);
            drawW := Min(imgW - Max(0, -offX), monW - Max(0, offX));
            drawH := Min(imgH - Max(0, -offY), monH - Max(0, offY));
            if (drawW > 0) and (drawH > 0) then
              BitBlt(hdcCanvas, dstX, dstY, drawW, drawH,
                     hdcImg, srcX, srcY, SRCCOPY);
          end;

      end; { case APosition }

      SelectObject(hdcCanvas, hOldCanvas);
      SelectObject(hdcImg,    hOldImg);

    except
      { On exception release the result bitmap to avoid a handle leak }
      SelectObject(hdcCanvas, hOldCanvas);
      SelectObject(hdcImg,    hOldImg);
      DeleteObject(Result);
      Result := 0;
      raise;
    end;

  finally
    DeleteDC(hdcCanvas);
    DeleteDC(hdcImg);
    ReleaseDC(GetDesktopWindow(), hDeskDC);
    if (scaledBmp <> ASourceBitmap) and (scaledBmp <> 0) then
      DeleteObject(scaledBmp);
  end;
end;

{ ============================================================================
  Private: LoadSourceBitmapFromFile
  Loads any image format Delphi supports (BMP, PNG, JPEG, GIF …) into an
  HBITMAP.  Returns 0 on failure.
  ============================================================================ }

function LoadSourceBitmapFromFile(const APath: string): HBITMAP;
var
  pic: TPicture;
  bmp: TBitmap;
begin
  Result := 0;
  if not FileExists(APath) then Exit;

  pic := TPicture.Create;
  bmp := TBitmap.Create;
  try
    try
      pic.LoadFromFile(APath);
      bmp.PixelFormat := pf32bit;
      bmp.Width  := pic.Width;
      bmp.Height := pic.Height;
      bmp.Canvas.Draw(0, 0, pic.Graphic);
      Result := bmp.Handle;
      bmp.ReleaseHandle;   // caller owns the HBITMAP now
    except
      { Swallow load errors; Result remains 0 }
    end;
  finally
    bmp.Free;
    pic.Free;
  end;
end;

{ ============================================================================
  PaintWallpaper
  Port of CWallpaperRenderer::PaintWallpaper @ 0x1800c11b8
             CWallpaperRenderer::PaintMonitor  @ 0x1800c0de8

  Paints AMonitorRect's portion of the wallpaper into ADestDC, clipped to
  AUpdateRect (the dirty region).  Fills with background colour when no
  image is available.
  ============================================================================ }

procedure PaintWallpaper(
  ADestDC        : HDC;
  const AMonitorRect : TRect;
  const AUpdateRect  : TRect;
  const AWallpaperPath: string;
  APosition      : TDesktopWallpaperPosition);
var
  hbmpSrc, hbmpWall: HBITMAP;
  hdcWall: HDC;
  hOld: HGDIOBJ;
  bgBrush: HBRUSH;
begin
  if ADestDC = 0 then Exit;

  { No wallpaper → plain background }
  if AWallpaperPath = '' then
  begin
    bgBrush := GetSysColorBrush(COLOR_BACKGROUND);
    FillRect(ADestDC, AUpdateRect, bgBrush);
    Exit;
  end;

  hbmpSrc := LoadSourceBitmapFromFile(AWallpaperPath);
  if hbmpSrc = 0 then
  begin
    bgBrush := GetSysColorBrush(COLOR_BACKGROUND);
    FillRect(ADestDC, AUpdateRect, bgBrush);
    Exit;
  end;
  try
    hbmpWall := CreateWallpaperBitmap(hbmpSrc, AMonitorRect, APosition);
  finally
    DeleteObject(hbmpSrc);
  end;

  if hbmpWall = 0 then
  begin
    bgBrush := GetSysColorBrush(COLOR_BACKGROUND);
    FillRect(ADestDC, AUpdateRect, bgBrush);
    Exit;
  end;
  try
    hdcWall := CreateCompatibleDC(0);
    if hdcWall <> 0 then
    try
      hOld := SelectObject(hdcWall, hbmpWall);
      { IDA: BitBlt(hdc, clip.left, clip.top, clipW, clipH,
                    hdcSrc, clip.left-mon.left, clip.top-mon.top, SRCCOPY) }
      BitBlt(ADestDC,
        AUpdateRect.Left,
        AUpdateRect.Top,
        AUpdateRect.Right  - AUpdateRect.Left,
        AUpdateRect.Bottom - AUpdateRect.Top,
        hdcWall,
        AUpdateRect.Left - AMonitorRect.Left,
        AUpdateRect.Top  - AMonitorRect.Top,
        SRCCOPY);
      SelectObject(hdcWall, hOld);
    finally
      DeleteDC(hdcWall);
    end;
  finally
    DeleteObject(hbmpWall);
  end;
end;

{ ============================================================================
  PaintCurrentWallpaper
  Convenience wrapper: reads everything from the registry and paints.
  ============================================================================ }

procedure PaintCurrentWallpaper(
  ADestDC       : HDC;
  const AMonitorRect: TRect);
var
  sPath: string;
  pos  : TDesktopWallpaperPosition;
begin
  { Policy / MDM overrides take precedence over user settings }
  if not ReadPolicyWallpaperPath(sPath) then
    sPath := GetCurrentWallpaperPath;

  pos := ReadWallpaperPositionFromReg;
  PaintWallpaper(ADestDC, AMonitorRect, AMonitorRect, sPath, pos);
end;

{ ============================================================================
  SetDesktopWallpaper
  Port of CWallpaperRenderer::s_SetWallpaperHelper @ 0x1800386b4
         + WriteWallpaperPositionToReg (our own inverse of the read function)

  SPI_SETDESKWALLPAPER (0x14) notifies Explorer and DWM to redraw.
  ============================================================================ }

function SetDesktopWallpaper(
  const APath: string;
  APosition  : TDesktopWallpaperPosition;
  AUpdateIni : Boolean;
  ANotify    : Boolean): Boolean;
var
  fWinIni: UINT;
  wsPath : WideString;
begin
  { 1. Write style keys so the setting survives across Explorer restarts }
  WriteWallpaperPositionToReg(APosition);
  RegWriteStr(HKEY_CURRENT_USER, REG_DESKTOP, 'Wallpaper', APath);

  { 2. Build fWinIni flags }
  fWinIni := 0;
  if AUpdateIni then fWinIni := fWinIni or SPIF_UPDATEINIFILE;
  if ANotify    then fWinIni := fWinIni or SPIF_SENDCHANGE;

  { 3. Notify the system — SPI_SETDESKWALLPAPER = 0x0014
        pvParam = PWideChar path (shell32 reads this and redraws desktop)    }
  wsPath := APath;
  Result := SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0,
                                  PWideChar(wsPath), fWinIni);
end;

end.
