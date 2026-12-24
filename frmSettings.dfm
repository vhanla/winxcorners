object frmTrayPopup: TfrmTrayPopup
  Left = 0
  Top = 0
  Caption = 'frmTrayPopup'
  ClientHeight = 271
  ClientWidth = 489
  Color = 16744448
  Font.Charset = ANSI_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  FormStyle = fsStayOnTop
  OnClick = FormClick
  OnClose = FormClose
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnPaint = FormPaint
  OnShow = FormShow
  DesignSize = (
    489
    271)
  TextHeight = 21
  object imgScreenShape: TImage
    Left = 195
    Top = 93
    Width = 96
    Height = 96
    Margins.Left = 2
    Margins.Top = 2
    Margins.Right = 2
    Margins.Bottom = 2
    OnClick = FormClick
  end
  object Label1: TLabel
    Left = 232
    Top = 93
    Width = 23
    Height = 87
    Margins.Left = 2
    Margins.Top = 2
    Margins.Right = 2
    Margins.Bottom = 2
    Caption = '1'
    Font.Charset = ANSI_CHARSET
    Font.Color = clWhite
    Font.Height = -65
    Font.Name = 'Segoe UI Light'
    Font.Style = []
    ParentFont = False
    OnClick = FormClick
  end
  object XCombobox1: TXCombobox
    Left = 16
    Top = 16
    Width = 189
    Height = 39
    Caption = 'XCombobox1'
    Color = clOlive
    DisabledColor = clBlack
    PressedColor = 6710886
    Checked = False
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWhite
    Font.Height = -23
    Font.Name = 'Segoe UI'
    Font.Style = []
    ShortcutSpacing = 0
  end
  object XCombobox2: TXCombobox
    Left = 284
    Top = 16
    Width = 189
    Height = 39
    Caption = 'XCombobox1'
    Color = clOlive
    DisabledColor = clBlack
    PressedColor = 6710886
    Checked = False
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWhite
    Font.Height = -23
    Font.Name = 'Segoe UI'
    Font.Style = []
    ShortcutSpacing = 0
    Anchors = [akTop, akRight]
  end
  object XCombobox3: TXCombobox
    Left = 16
    Top = 213
    Width = 189
    Height = 39
    Caption = 'XCombobox1'
    Color = clOlive
    DisabledColor = clBlack
    PressedColor = 6710886
    Checked = False
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWhite
    Font.Height = -23
    Font.Name = 'Segoe UI'
    Font.Style = []
    ShortcutSpacing = 0
    Anchors = [akLeft, akBottom]
  end
  object XCombobox4: TXCombobox
    Left = 284
    Top = 213
    Width = 189
    Height = 39
    Caption = 'XCombobox1'
    Color = clOlive
    DisabledColor = clBlack
    PressedColor = 6710886
    Checked = False
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWhite
    Font.Height = -23
    Font.Name = 'Segoe UI'
    Font.Style = []
    ShortcutSpacing = 0
    Anchors = [akRight, akBottom]
  end
  object tmrFormFocus: TTimer
    Enabled = False
    Interval = 100
    OnTimer = tmrFormFocusTimer
    Left = 200
    Top = 120
  end
  object tmrAnimate: TTimer
    Enabled = False
    Interval = 10
    OnTimer = tmrAnimateTimer
    Left = 280
    Top = 80
  end
  object popupAdvanced: TPopupMenu
    OnPopup = popupAdvancedPopup
    Left = 80
    Top = 128
    object mniMonitors: TMenuItem
      Caption = 'Monitor'
    end
    object mniDisabled: TMenuItem
      Caption = 'Disabled'
    end
    object mniN1: TMenuItem
      Caption = '-'
    end
    object mniCtrlKey: TMenuItem
      Caption = 'Ctrl'
      OnClick = mniCtrlKeyClick
    end
    object mniShiftKey: TMenuItem
      Caption = 'Shift'
      OnClick = mniShiftKeyClick
    end
    object mniAltKey: TMenuItem
      Caption = 'Alt'
      OnClick = mniAltKeyClick
    end
    object mniWinKey: TMenuItem
      Caption = 'Win'
      OnClick = mniWinKeyClick
    end
  end
end
