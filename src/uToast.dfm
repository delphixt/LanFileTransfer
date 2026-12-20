object TToastForm: TToastForm
  Left = 0
  Top = 0
  Width = 420
  Height = 92
  AlphaBlend = True
  AlphaBlendValue = 0
  BorderStyle = bsNone
  Caption = ''
  Color = clWhite
  Enabled = False
  FormStyle = fsNormal
  Position = poDesigned
  ShowInTaskBar = False
  object pnlBg: TPanel
    Left = 0
    Top = 0
    Width = 420
    Height = 92
    Align = alClient
    BevelOuter = bvNone
    Color = 3156518
    ParentBackground = False
    TabOrder = 0
    object lblInfo: TLabel
      Left = 18
      Top = 12
      Width = 384
      Height = 68
      AutoSize = False
      Alignment = taCenter
      Layout = tlCenter
      WordWrap = True
      Transparent = True
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWhite
      Font.Height = -16
      Font.Name = 'Microsoft YaHei UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblSuccess: TLabel
      Left = 18
      Top = 12
      Width = 384
      Height = 68
      AutoSize = False
      Alignment = taCenter
      Layout = tlCenter
      WordWrap = True
      Transparent = True
      Visible = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 7915608
      Font.Height = -16
      Font.Name = 'Microsoft YaHei UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblWarning: TLabel
      Left = 18
      Top = 12
      Width = 384
      Height = 68
      AutoSize = False
      Alignment = taCenter
      Layout = tlCenter
      WordWrap = True
      Transparent = True
      Visible = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 3649525
      Font.Height = -16
      Font.Name = 'Microsoft YaHei UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object lblError: TLabel
      Left = 18
      Top = 12
      Width = 384
      Height = 68
      AutoSize = False
      Alignment = taCenter
      Layout = tlCenter
      WordWrap = True
      Transparent = True
      Visible = False
      Caption = ''
      Font.Charset = DEFAULT_CHARSET
      Font.Color = 5263595
      Font.Height = -16
      Font.Name = 'Microsoft YaHei UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
  end
end
