object frmAppsSwitcher: TfrmAppsSwitcher
  Left = 0
  Top = 0
  Caption = 'AppsList'
  ClientHeight = 383
  ClientWidth = 540
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  FormStyle = fsStayOnTop
  KeyPreview = True
  OnClick = FormClick
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnMouseMove = FormMouseMove
  OnMouseUp = FormMouseUp
  OnMouseWheel = FormMouseWheel
  OnPaint = FormPaint
  OnShow = FormShow
  TextHeight = 13
  object Memo1: TMemo
    Left = 0
    Top = 152
    Width = 540
    Height = 231
    Align = alBottom
    Lines.Strings = (
      'Memo1')
    TabOrder = 0
    Visible = False
  end
  object RefreshTimer: TTimer
    OnTimer = RefreshTimerTimer
    Left = 352
    Top = 208
  end
  object popupAppsTweaks: TPopupMenu
    OnPopup = popupAppsTweaksPopup
    Left = 328
    Top = 48
    object mniCenter: TMenuItem
      Caption = 'Center'
      OnClick = mniCenterClick
    end
    object mniTopmost: TMenuItem
      Caption = 'Topmost'
      OnClick = mniTopmostClick
    end
    object mniAudioState: TMenuItem
      Caption = 'Audio State'
      OnClick = mniAudioStateClick
    end
    object UnMaximizeall1: TMenuItem
      Caption = 'Un/Maximize all'
      OnClick = UnMaximizeall1Click
    end
    object Resizeto1: TMenuItem
      Caption = 'Resize all to...'
      object N901: TMenuItem
        Tag = 90
        Caption = '90%'
        OnClick = RestoreToPercentage
      end
      object N801: TMenuItem
        Tag = 80
        Caption = '80%'
        OnClick = RestoreToPercentage
      end
      object N701: TMenuItem
        Tag = 70
        Caption = '70%'
        OnClick = RestoreToPercentage
      end
      object N601: TMenuItem
        Tag = 60
        Caption = '60%'
        OnClick = RestoreToPercentage
      end
      object N501: TMenuItem
        Tag = 50
        Caption = '50%'
        OnClick = RestoreToPercentage
      end
    end
    object N1: TMenuItem
      Caption = '-'
    end
    object LocateExe1: TMenuItem
      Caption = 'Locate Executable'
      OnClick = LocateExe1Click
    end
    object mniN1: TMenuItem
      Caption = '-'
    end
    object mniClose: TMenuItem
      Caption = 'Close'
      OnClick = mniCloseClick
    end
    object mniForceClose: TMenuItem
      Caption = 'Force Close'
      OnClick = mniForceCloseClick
    end
  end
  object DropFileTarget1: TDropFileTarget
    DragTypes = [dtCopy, dtLink]
    OnDragOver = DropFileTarget1DragOver
    OnDrop = DropFileTarget1Drop
    Target = Owner
    AutoRegister = False
    OptimizedMove = True
    AllowAsyncTransfer = True
    Left = 216
    Top = 104
  end
  object DataFormatAdapter1: TDataFormatAdapter
    DragDropComponent = DropFileTarget1
    DataFormatName = 'TFileDataFormat'
    Left = 136
    Top = 48
  end
  object tmrDragging: TTimer
    Enabled = False
    Interval = 250
    OnTimer = tmrDraggingTimer
    Left = 168
    Top = 216
  end
end
