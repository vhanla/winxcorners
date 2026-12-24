object frmMain: TfrmMain
  Left = 0
  Top = 0
  Margins.Left = 2
  Margins.Top = 2
  Margins.Right = 2
  Margins.Bottom = 2
  Caption = 'frmMain'
  ClientHeight = 217
  ClientWidth = 346
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -7
  Font.Name = 'Tahoma'
  Font.Style = []
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 8
  object PopupMenu1: TPopupMenu
    Left = 96
    Top = 24
    object About1: TMenuItem
      Caption = '&About'
      OnClick = About1Click
    end
    object mnuAutorun: TMenuItem
      Caption = '&Start with Windows'
      OnClick = mnuAutorunClick
    end
    object Advanced1: TMenuItem
      Caption = 'Ad&vanced'
      OnClick = Advanced1Click
    end
    object N1: TMenuItem
      Caption = '-'
    end
    object DesktopClick1: TMenuItem
      Caption = 'Peek Desktop on click'
      OnClick = DesktopClick1Click
    end
    object mniEnabled: TMenuItem
      Caption = 'Enabled'
      Checked = True
      OnClick = mniEnabledClick
    end
    object tmFullScreen: TMenuItem
      Caption = 'Do Nothing on Full Screen '
      OnClick = tmFullScreenClick
    end
    object LogWindow1: TMenuItem
      Caption = 'Log Window'
      OnClick = LogWindow1Click
    end
    object tmLine2: TMenuItem
      Caption = '-'
    end
    object Exit1: TMenuItem
      Caption = 'E&xit'
      OnClick = Exit1Click
    end
  end
  object tmrDelay: TTimer
    Enabled = False
    Interval = 250
    OnTimer = tmrDelayTimer
    Left = 184
    Top = 24
  end
end
