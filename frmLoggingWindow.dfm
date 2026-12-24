object frmLogWindow: TfrmLogWindow
  Left = 0
  Top = 0
  BorderStyle = bsSizeToolWin
  Caption = 'Log Window'
  ClientHeight = 321
  ClientWidth = 678
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  FormStyle = fsStayOnTop
  OldCreateOrder = False
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 13
  object Memo1: TMemo
    Left = 0
    Top = 35
    Width = 678
    Height = 286
    Align = alClient
    Lines.Strings = (
      'Logging Events:')
    TabOrder = 0
  end
  object Panel1: TPanel
    Left = 0
    Top = 0
    Width = 678
    Height = 35
    Align = alTop
    Caption = 'Panel1'
    ShowCaption = False
    TabOrder = 1
    object chkMonMouse: TCheckBox
      Left = 8
      Top = 10
      Width = 145
      Height = 17
      Caption = 'Log Mouse Coordinates.'
      TabOrder = 0
    end
  end
end
