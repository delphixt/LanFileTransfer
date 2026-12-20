object MainForm: TMainForm
  Left = 120
  Top = 80
  Hint = #23616#22495#32593#25991#20214#20256#36755#24037#20855#20027#31383#21475#65307#39029#31614#20381#27425#20026#21457#36865#31471#12289#25509#25910#31471#12289#36816#34892#26085#24535#12289#36895#24230#26354#32447#12289#35774#32622#12290
  ClientHeight = 641
  ClientWidth = 1000
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Microsoft YaHei UI'
  Font.Style = []
  Position = poScreenCenter
  ShowHint = True
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnShow = FormShow
  TextHeight = 17
  object pgcMain: TPageControl
    Left = 0
    Top = 0
    Width = 1000
    Height = 620
    Hint = #20027#21151#33021#39029#31614#65306#21457#36865#31471#12289#25509#25910#31471#12289#36816#34892#26085#24535#12289#36895#24230#26354#32447#12289#35774#32622#65288#35774#32622#22266#23450#26368#21518#65289#12290
    ActivePage = tsSend
    Align = alClient
    TabOrder = 0
    OnChange = pgcMainChange
    object tsSend: TTabSheet
      Hint = #21457#36865#31471#65306#36873#25321#30446#26631#12289#28155#21152#25991#20214'/'#25991#20214#22841#12289#26597#30475#21457#36865#26641#19982#36827#24230#12290
      Caption = #21457#36865#31471
      object pnlSendTop: TPanel
        Left = 0
        Top = 0
        Width = 992
        Height = 76
        Hint = #21457#36865#30446#26631#19982#21152#23494#35774#32622#21306#12290
        Align = alTop
        BevelOuter = bvNone
        TabOrder = 0
        object lblTarget: TLabel
          Left = 12
          Top = 12
          Width = 104
          Height = 17
          Hint = #30446#26631#25509#25910#31471#65306#36755#20837#25110#36873#25321#23545#26041' IP/'#20027#26426#21517#12290
          Caption = #25509#25910#31471' IP/'#20027#26426#21517#65306
        end
        object lblTargetPort: TLabel
          Left = 316
          Top = 12
          Width = 36
          Height = 17
          Hint = #25509#25910#31471' TCP '#31471#21475#65292#40664#35748' 7878'#12290
          Caption = #31471#21475#65306
        end
        object lblSendHint: TLabel
          Left = 12
          Top = 46
          Width = 586
          Height = 17
          Hint = #25552#31034#65306#25302#25341#25991#20214'/'#25991#20214#22841#21040#31383#21475#21363#21487#28155#21152#65307#22833#36133#33258#21160#26029#28857#32493#20256#37325#35797#12290
          Caption = #25552#31034#65306#23558#25991#20214#25110#25991#20214#22841#25302#25341#21040#31383#21475#21363#21487#28155#21152#65307#21457#36865#22833#36133#33258#21160#26029#28857#32493#20256#37325#35797#65292#20063#21487#25163#21160#37325#35797'/'#36339#36807'/'#23548#20986#22833#36133#28165#21333#12290
        end
        object cbxTarget: TComboBox
          Left = 128
          Top = 8
          Width = 172
          Height = 25
          Hint = #36755#20837#25110#36873#25321#25509#25910#31471' IP/'#20027#26426#21517#65307#21487#20174#21382#21490#35760#24405#36873#25321#12290
          TabOrder = 0
          TextHint = '192.168.1.100'
        end
        object edtTargetPort: TEdit
          Left = 360
          Top = 8
          Width = 56
          Height = 25
          Hint = #25509#25910#31471' TCP '#31471#21475#21495#65307#40664#35748' 7878'#65292#38656#19982#25509#25910#31471#19968#33268#12290
          NumbersOnly = True
          TabOrder = 1
          Text = '7878'
        end
        object lblCryptoHint: TLabel
          Left = 424
          Top = 12
          Width = 268
          Height = 17
          Hint = #21152#23494#20256#36755#30001#35774#32622#39029#32479#19968#25511#21046#65292#21457#36865#31471#19981#20877#21333#29420#35774#32622#12290
          Caption = #21152#23494#20256#36755#30001#35774#32622#39029#32479#19968#37197#32622
        end
        object btnSend: TButton
          Left = 700
          Top = 6
          Width = 90
          Height = 27
          Hint = #24320#22987#21457#36865#24403#21069#38431#21015#65307#21457#36865#32447#31243#19982#25509#25910#26381#21153#30456#20114#29420#31435#12290
          Caption = #24320#22987#21457#36865
          TabOrder = 5
          OnClick = btnSendClick
        end
        object btnStop: TButton
          Left = 800
          Top = 6
          Width = 60
          Height = 27
          Hint = #20572#27490#21457#36865#65307#24050#21457#36865#37096#20998#20445#30041#26029#28857#65292#19979#27425#21487#32493#20256#12290
          Caption = #20572#27490
          TabOrder = 6
          OnClick = btnStopClick
        end
      end
      object pnlSendBtns: TPanel
        Left = 0
        Top = 548
        Width = 992
        Height = 40
        Hint = #21457#36865#38431#21015#25805#20316#25353#38062#21306#12290
        Align = alBottom
        BevelOuter = bvNone
        TabOrder = 1
        object btnAddFiles: TButton
          Left = 8
          Top = 7
          Width = 80
          Height = 26
          Hint = #28155#21152#19968#20010#25110#22810#20010#25991#20214#21040#21457#36865#38431#21015#12290
          Caption = #28155#21152#25991#20214
          TabOrder = 0
          OnClick = btnAddFilesClick
        end
        object btnAddFolder: TButton
          Left = 96
          Top = 7
          Width = 90
          Height = 26
          Hint = #28155#21152#25972#20010#25991#20214#22841#65288#21547#31354#23376#25991#20214#22841#65289#21040#21457#36865#38431#21015#12290
          Caption = #28155#21152#25991#20214#22841
          TabOrder = 1
          OnClick = btnAddFolderClick
        end
        object btnRemoveSelected: TButton
          Left = 194
          Top = 7
          Width = 80
          Height = 26
          Hint = #20174#21457#36865#38431#21015#31227#38500#36873#20013#30340#25991#20214'/'#25991#20214#22841#33410#28857#12290
          Caption = #31227#38500#36873#20013
          TabOrder = 2
          OnClick = btnRemoveSelectedClick
        end
        object btnClearAll: TButton
          Left = 282
          Top = 7
          Width = 80
          Height = 26
          Hint = #28165#31354#21457#36865#38431#21015#65288#19981#21024#38500#30913#30424#25991#20214#65289#12290
          Caption = #28165#31354#21015#34920
          TabOrder = 3
          OnClick = btnClearAllClick
        end
        object btnRetryFail: TButton
          Left = 370
          Top = 7
          Width = 90
          Height = 26
          Hint = #25226#25152#26377#22833#36133#39033#37325#26032#21152#20837#21457#36865#38431#21015#24182#37325#35797#12290
          Caption = #37325#35797#22833#36133#39033
          TabOrder = 4
          OnClick = btnRetryFailClick
        end
        object btnSkipFail: TButton
          Left = 468
          Top = 7
          Width = 90
          Height = 26
          Hint = #25226#22833#36133#39033#26631#35760#20026#36339#36807#65292#19981#20877#37325#35797#12290
          Caption = #36339#36807#22833#36133#39033
          TabOrder = 5
          OnClick = btnSkipFailClick
        end
        object btnExportFailed: TButton
          Left = 566
          Top = 7
          Width = 100
          Height = 26
          Hint = #25226#22833#36133#28165#21333#23548#20986#20026' CSV '#25991#20214#12290
          Caption = #23548#20986#22833#36133#28165#21333
          TabOrder = 6
          OnClick = btnExportFailedClick
        end
        object pgbSend: TProgressBar
          Left = 690
          Top = 6
          Width = 292
          Height = 18
          Max = 1000
          TabOrder = 7
          object lblSendPct: TLabel
            Left = 116
            Top = 0
            Width = 60
            Height = 18
            Alignment = taCenter
            AutoSize = False
            Caption = '0%'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = clWindowText
            Font.Height = -12
            Font.Name = 'Microsoft YaHei UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
        end
      end
      object pnlSendBody: TPanel
        Left = 0
        Top = 76
        Width = 992
        Height = 472
        Hint = #21457#36865#30446#24405#26641#21306#22495#12290
        Align = alClient
        BevelOuter = bvNone
        TabOrder = 2
        object lblSendCols: TLabel
          Left = 0
          Top = 0
          Width = 992
          Height = 17
          Hint = #21457#36865#26641#21015#35828#26126#65306#25991#20214#21517#12289#22823#23567#12289#29366#24577#12289#36827#24230'/'#36895#24230#12290
          Align = alTop
          Caption = #21457#36865#38431#21015#65306#25353#21407#25991#20214#22841#32467#26500#20998#25903#37197#21015#65292#21452#20987#25110#28857#20987#21152#20943#21495#21487#25240#21472#23637#24320
          Layout = tlCenter
          ExplicitWidth = 360
        end
        object tvSend: TTreeView
          Left = 0
          Top = 17
          Width = 992
          Height = 455
          Hint = #21457#36865#30446#24405#26641#65307#25991#20214#22841#21487#25240#21472#65292#25991#20214#33410#28857#26411#23614#26174#31034#36827#24230#21644#31561#24453#26657#39564#30334#20998#27604#12290
          Align = alClient
          HideSelection = False
          Indent = 20
          PopupMenu = pmSend
          ReadOnly = True
          RowSelect = True
          TabOrder = 0
          OnCollapsed = tvSendCollapsed
          OnDblClick = tvSendDblClick
          OnExpanded = tvSendExpanded
        end
      end
    end
    object tsRecv: TTabSheet
      Hint = #25509#25910#31471#65306#26381#21153#24320#20851#12289#20445#23384#30446#24405#12289#32593#39029#31471#12289#25509#25910#21015#34920#19982#30446#24405#26641#12290
      Caption = #25509#25910#31471
      object splRecv: TSplitter
        Left = 0
        Top = 316
        Width = 992
        Height = 6
        Cursor = crVSplit
        Hint = #25509#25910#21015#34920#19982#30446#24405#26641#30340#20998#38548#26465#65307#21452#20987#21487#25240#21472'/'#24674#22797#30446#24405#26641#12290
        Align = alTop
      end
      object pnlRecvTop: TPanel
        Left = 0
        Top = 0
        Width = 992
        Height = 100
        Hint = #25509#25910#26381#21153#19982#20445#23384#20301#32622#35774#32622#21306#12290
        Align = alTop
        BevelOuter = bvNone
        TabOrder = 0
        object lblSaveDir: TLabel
          Left = 140
          Top = 12
          Width = 84
          Height = 17
          Hint = #25509#25910#25991#20214#20445#23384#30446#24405#12290
          Caption = #25509#25910#20445#23384#30446#24405#65306
        end
        object lblWebInfo: TLabel
          Left = 160
          Top = 46
          Width = 72
          Height = 17
          Hint = #26174#31034#32593#39029#31471#35775#38382#22320#22336#19982#29366#24577#12290
          Caption = #32593#39029#31471#22320#22336#65306
        end
        object chkEnableRecv: TCheckBox
          Left = 12
          Top = 10
          Width = 110
          Height = 17
          Hint = #24320#21551'/'#20851#38381#20869#32622' TCP '#25509#25910#26381#21153#65307#21457#36865#19982#25509#25910#21487#21516#26102#36827#34892#12290
          Caption = #21551#29992#25509#25910#26381#21153
          Checked = False
          State = cbUnchecked
          TabOrder = 0
          OnClick = chkEnableRecvClick
        end
        object edtSaveDir: TEdit
          Left = 244
          Top = 8
          Width = 490
          Height = 25
          Hint = #25509#25910#25991#20214#20445#23384#26681#30446#24405#65307#30456#23545#36335#24452#20250#20445#30041#21457#36865#31471#30446#24405#32467#26500#12290
          TabOrder = 1
        end
        object btnChooseDir: TButton
          Left = 744
          Top = 6
          Width = 70
          Height = 26
          Hint = #36873#25321#25509#25910#25991#20214#20445#23384#30446#24405#12290
          Caption = #27983#35272'...'
          TabOrder = 2
          OnClick = btnChooseDirClick
        end
        object chkEnableWeb: TCheckBox
          Left = 12
          Top = 44
          Width = 140
          Height = 17
          Hint = #24320#21551'/'#20851#38381#27983#35272#22120#32593#39029#19978#20256'/'#19979#36733#26381#21153#12290
          Caption = #21551#29992#32593#39029#31471#65288#27983#35272#22120#65289
          Checked = False
          State = cbUnchecked
          TabOrder = 3
          OnClick = chkEnableWebClick
        end
        object pgbRecv: TProgressBar
          Left = 12
          Top = 69
          Width = 960
          Height = 18
          Max = 1000
          TabOrder = 4
          object lblRecvPct: TLabel
            Left = 450
            Top = 0
            Width = 60
            Height = 18
            Alignment = taCenter
            AutoSize = False
            Caption = '0%'
            Font.Charset = DEFAULT_CHARSET
            Font.Color = clWindowText
            Font.Height = -12
            Font.Name = 'Microsoft YaHei UI'
            Font.Style = [fsBold]
            ParentFont = False
            Transparent = True
          end
        end
      end
      object lvRecv: TListView
        Left = 0
        Top = 100
        Width = 992
        Height = 216
        Hint = #25509#25910#20250#35805#21015#34920#65307#29366#24577#21015#26174#31034#25509#25910#20013'/'#26657#39564#20013#30334#20998#27604'/'#24050#20013#26029'/'#23436#25104#12290
        Align = alTop
        Columns = <
          item
            Caption = #20250#35805
            Width = 110
          end
          item
            Caption = #23545#31471#22320#22336
            Width = 120
          end
          item
            Caption = #24403#21069#25991#20214
            Width = 250
          end
          item
            Caption = #36895#24230
            Width = 90
          end
          item
            Caption = #36827#24230
            Width = 150
          end
          item
            Caption = #29366#24577
            Width = 250
          end>
        GridLines = True
        HideSelection = False
        ReadOnly = True
        RowSelect = True
        PopupMenu = pmRecv
        TabOrder = 1
        ViewStyle = vsReport
        OnSelectItem = lvRecvSelectItem
      end
      object pnlRecvTree: TPanel
        Left = 0
        Top = 322
        Width = 992
        Height = 266
        Hint = #25509#25910#30446#24405#26641#23481#22120#12290
        Align = alClient
        BevelOuter = bvNone
        TabOrder = 2
        object lblRecvTree: TLabel
          Left = 0
          Top = 0
          Width = 992
          Height = 17
          Hint = #25509#25910#30446#24405#26641#26631#39064#12290
          Align = alTop
          Caption = #25509#25910#30446#24405#32467#26500#65288#19982#21457#36865#31471#19968#33268#65292#36873#20013#19978#26041#20250#35805#21487#20999#25442#65307#21491#38190#21487#25171#24320'/'#31227#38500#65289
          Layout = tlCenter
          ExplicitWidth = 389
        end
        object tvRecv: TTreeView
          Left = 0
          Top = 17
          Width = 992
          Height = 249
          Hint = #25509#25910#30446#24405#26641#65307#26174#31034#19982#21457#36865#31471#19968#33268#30340#30446#24405#32467#26500#21644#27599#20010#26465#30446#30340#29366#24577#12290
          Align = alClient
          HideSelection = False
          Indent = 20
          PopupMenu = pmRecv
          ReadOnly = True
          RowSelect = True
          TabOrder = 0
          OnDblClick = tvRecvDblClick
        end
      end
    end
    object tsLog: TTabSheet
      Hint = #36816#34892#26085#24535#65306#25353#34892#26174#31034#20256#36755#12289#26657#39564#12289#38169#35823#31561#32467#26500#21270#26085#24535#12290
      Caption = #36816#34892#26085#24535
      object pnlLogTop: TPanel
        Left = 0
        Top = 0
        Width = 992
        Height = 40
        Hint = #26085#24535#25805#20316#21306#12290
        Align = alTop
        BevelOuter = bvNone
        TabOrder = 0
        object lblLogHint: TLabel
          Left = 130
          Top = 12
          Width = 597
          Height = 17
          Hint = #26085#24535#25552#31034#65306#21487#21491#38190#22797#21046#21333#34892#25110#20840#37096#65307#26085#24535#21516#26102#20889#20837' CSV'#12290
          Caption = #35814#32454#26085#24535#65288'CSV'#65292#21547#26102#38388'/'#21704#24076'/'#21152#23494'/'#21327#35758'/'#20250#35805'/'#36335#24452'/'#36895#24230#31561'15'#23383#27573#65289#25353#22825#23384#20110#26085#24535#30446#24405#65292#27492#22788#20165#23637#31034#26368#36817'80'#26465#12290
        end
        object btnOpenLogDir2: TButton
          Left = 8
          Top = 7
          Width = 110
          Height = 26
          Hint = #25171#24320#26085#24535#25991#20214#25152#22312#30446#24405#12290
          Caption = #25171#24320#26085#24535#30446#24405
          TabOrder = 0
          OnClick = btnOpenLogDir2Click
        end
      end
      object lvLog: TListView
        Left = 0
        Top = 40
        Width = 992
        Height = 548
        Hint = #36816#34892#26085#24535#21015#34920#65307#25903#25345#21491#38190#22797#21046#12290
        Align = alClient
        Columns = <
          item
            Caption = #26102#38388
            Width = 90
          end
          item
            Caption = #32423#21035
          end
          item
            Caption = #21327#35758'/'#20107#20214
            Width = 120
          end
          item
            Caption = #25991#20214'/'#25991#20214#22841
            Width = 200
          end
          item
            Caption = #32467#26524
            Width = 130
          end
          item
            Caption = #36827#24230'/'#36895#24230'/'#35814#24773
            Width = 360
          end>
        GridLines = True
        HideSelection = False
        ReadOnly = True
        RowSelect = True
        PopupMenu = pmLog
        TabOrder = 1
        ViewStyle = vsReport
      end
    end
    object tsChart: TTabSheet
      Hint = #36895#24230#26354#32447#65306#40664#35748#20851#38381#65292#28857#20987#8220#24320#22987#23454#26102#26354#32447#8221#21518#25165#37319#26679#12290
      Caption = #36895#24230#26354#32447
      object imgChart: TImage
        Left = 0
        Top = 40
        Width = 992
        Height = 548
        Align = alClient
        ExplicitHeight = 536
      end
      object pbChart: TPaintBox
        Left = 0
        Top = 40
        Width = 992
        Height = 548
        Hint = #21457#36865'/'#25509#25910#36895#24230#26354#32447#30011#24067#65307#40664#35748#19981#37319#26679#12290
        Align = alClient
        Visible = False
        OnPaint = pbChartPaint
        ExplicitHeight = 536
      end
      object pnlChartTop: TPanel
        Left = 0
        Top = 0
        Width = 992
        Height = 40
        Hint = #36895#24230#26354#32447#25805#20316#21306#12290
        Align = alTop
        BevelOuter = bvNone
        TabOrder = 0
        object lblChartHint: TLabel
          Left = 148
          Top = 12
          Width = 543
          Height = 17
          Hint = #26354#32447#35828#26126#65306#21457#36865'/'#25509#25910#21452#33394#65292#27178#36724#26368#36817' 60 '#31186#12290
          Caption = #32418#33394'='#21457#36865#36895#24230#65292#34013#33394'='#25509#25910#36895#24230#65307#32437#36724' MB/s'#65292#37319#26679#25345#32493#21040#28857#20987#8220#20572#27490#23454#26102#26354#32447#8221#65292#20999#25442#39029#31614#20063#32487#32493#35760#24405
        end
        object btnShowChart: TButton
          Left = 8
          Top = 7
          Width = 130
          Height = 26
          Hint = #24320#22987'/'#20572#27490#23454#26102#26354#32447#65307#40664#35748#20851#38381#20197#33410#30465#36164#28304#65292#20999#25442#39029#31614#20063#32487#32493#37319#26679#12290
          Caption = #26174#31034#23454#26102#26354#32447
          TabOrder = 0
          OnClick = btnShowChartClick
        end
      end
    end
    object tsSettings: TTabSheet
      Hint = #35774#32622#39029#65288#22266#23450#25918#22312#26368#21518#65289#65306#32593#32476#31471#21475#12289#20256#36755#21442#25968#12289#23433#20840#12289#24102#23485#38480#21046#12289#20851#20110#12290
      Caption = #35774#32622
      object grpNet: TGroupBox
        Left = 8
        Top = 8
        Width = 470
        Height = 90
        Hint = #32593#32476#31471#21475#35774#32622#12290
        Caption = #32593#32476#31471#21475
        TabOrder = 0
        object lblTcpPort: TLabel
          Left = 16
          Top = 32
          Width = 84
          Height = 17
          Hint = 'TCP '#25509#25910#31471#21475#65307#20462#25913#21518#38656#37325#21551#25509#25910#26381#21153#12290
          Caption = #25509#25910#26381#21153#31471#21475#65306
        end
        object lblWebPort: TLabel
          Left = 250
          Top = 32
          Width = 72
          Height = 17
          Hint = #32593#39029#31471' HTTP '#31471#21475#65307#40664#35748' 8090'#12290
          Caption = #32593#39029#31471#31471#21475#65306
        end
        object edtTcpPort: TEdit
          Left = 132
          Top = 28
          Width = 70
          Height = 25
          Hint = 'TCP '#25509#25910#31471#21475#21495#12290
          NumbersOnly = True
          TabOrder = 0
          Text = '7878'
        end
        object edtWebPort: TEdit
          Left = 342
          Top = 28
          Width = 70
          Height = 25
          Hint = #32593#39029#31471' HTTP '#31471#21475#21495#12290
          NumbersOnly = True
          TabOrder = 1
          Text = '8090'
        end
      end
      object grpTransfer: TGroupBox
        Left = 8
        Top = 104
        Width = 470
        Height = 90
        Hint = #20256#36755#21442#25968#35774#32622#12290
        Caption = #20256#36755#21442#25968
        TabOrder = 1
        object lblChunkSize: TLabel
          Left = 16
          Top = 32
          Width = 100
          Height = 17
          Hint = #25968#25454#20998#22359#22823#23567#65288#23383#33410#65289#12290
          Caption = #20998#22359#22823#23567#65288'KB'#65289#65306
        end
        object lblRetryCount: TLabel
          Left = 250
          Top = 32
          Width = 60
          Height = 17
          Hint = #22833#36133#33258#21160#37325#35797#27425#25968#12290
          Caption = #33258#21160#37325#35797#65306
        end
        object lblChunkHint: TLabel
          Left = 16
          Top = 56
          Width = 385
          Height = 17
          Hint = #20998#22359#19982#37325#35797#35828#26126#12290
          Caption = #27599#22359' 1024 KB'#65307#22359#36234#22823#21534#21520#36234#39640#12289#20869#23384#19982#37325#20256#20195#20215#36234#22823#65288'64KB-32MB'#65289
        end
        object edtChunkSize: TEdit
          Left = 132
          Top = 28
          Width = 70
          Height = 25
          Hint = #27599#20010' DATA '#24103#30340#20998#22359#23383#33410#25968#65307#36234#22823#21534#21520#36234#39640#20294#20869#23384#21344#29992#22686#21152#12290
          NumbersOnly = True
          TabOrder = 0
          Text = '1024'
        end
        object edtRetryCount: TEdit
          Left = 342
          Top = 28
          Width = 70
          Height = 25
          Hint = #22833#36133#21518#33258#21160#37325#35797#27425#25968#65307#37197#21512#26029#28857#32493#20256#12290
          NumbersOnly = True
          TabOrder = 1
          Text = '2'
        end
      end
      object grpSecurity: TGroupBox
        Left = 8
        Top = 200
        Width = 470
        Height = 90
        Hint = #23433#20840#35774#32622#12290
        Caption = #23433#20840#35774#32622
        TabOrder = 2
        object lblPasswordDefault: TLabel
          Left = 16
          Top = 56
          Width = 96
          Height = 17
          Hint = #40664#35748#21152#23494#23494#30721#12290
          Caption = #20256#36755#23494#30721#65288#21152#23494#65289
        end
        object btnSetShowPwd: TSpeedButton
          Left = 418
          Top = 51
          Width = 23
          Height = 22
          Hint = #28857#20987#26174#31034'/'#38544#34255#23494#30721#12290
          Caption = 'V'
          OnClick = btnSetShowPwdClick
        end
        object chkCryptoDefault: TCheckBox
          Left = 16
          Top = 28
          Width = 220
          Height = 17
          Hint = #40664#35748#21551#29992#21152#23494#20256#36755#12290
          Caption = #40664#35748#21551#29992#21152#23494#20256#36755
          TabOrder = 0
          OnClick = chkCryptoDefaultClick
        end
        object edtPasswordDefault: TEdit
          Left = 132
          Top = 52
          Width = 280
          Height = 25
          Hint = #40664#35748#21152#23494#23494#30721#65307#20004#31471#38656#19968#33268#12290
          PasswordChar = '*'
          TabOrder = 1
        end
      end
      object grpBandwidth: TGroupBox
        Left = 488
        Top = 8
        Width = 470
        Height = 138
        Hint = #24102#23485#38480#21046#35774#32622#12290
        Caption = #24102#23485#38480#21046#65288'0 '#25110#30041#31354' = '#19981#38480#36895#65289
        TabOrder = 6
        object lblSendLimit: TLabel
          Left = 142
          Top = 30
          Width = 111
          Height = 17
          Hint = #21457#36865#38480#36895#65288'KB/s'#65289#12290
          Caption = #21457#36865#19978#38480#65288'KB/s'#65289#65306
        end
        object lblRecvLimit: TLabel
          Left = 142
          Top = 60
          Width = 111
          Height = 17
          Hint = #25509#25910#38480#36895#65288'KB/s'#65289#12290
          Caption = #25509#25910#19978#38480#65288'KB/s'#65289#65306
        end
        object lblBandwidthHint: TLabel
          Left = 16
          Top = 92
          Width = 440
          Height = 34
          Hint = #38480#36895#35828#26126#65306#21482#24433#21709#26412#26426#65292#19981#24433#21709#23545#31471#12290
          AutoSize = False
          Caption = #21457#36865#31471#19982#25509#25910#31471#21508#33258#29420#31435#38480#36895#65307#22635' 0 '#34920#31034#19981#38480#36895#12290#38480#36895#20250#25289#38271#20256#36755#26102#38388#65292#20294#21487#36991#20813#21344#28385#25972#26465#38142#36335#24433#21709' FTP '#31561#20854#20182#36719#20214#12290
          WordWrap = True
        end
        object chkLimitSend: TCheckBox
          Left = 16
          Top = 28
          Width = 120
          Height = 17
          Hint = #38480#21046#21457#36865#36895#29575#12290
          Caption = #38480#21046#21457#36865#36895#24230
          TabOrder = 0
          OnClick = chkLimitClick
        end
        object edtSendLimit: TEdit
          Left = 268
          Top = 26
          Width = 70
          Height = 25
          Hint = #21457#36865#38480#36895#20540#65292#21333#20301' KB/s'#65307'0 '#34920#31034#19981#38480#12290
          NumbersOnly = True
          TabOrder = 1
          Text = '0'
        end
        object chkLimitRecv: TCheckBox
          Left = 16
          Top = 58
          Width = 120
          Height = 17
          Hint = #38480#21046#25509#25910#36895#29575#12290
          Caption = #38480#21046#25509#25910#36895#24230
          TabOrder = 2
          OnClick = chkLimitClick
        end
        object edtRecvLimit: TEdit
          Left = 268
          Top = 56
          Width = 70
          Height = 25
          Hint = #25509#25910#38480#36895#20540#65292#21333#20301' KB/s'#65307'0 '#34920#31034#19981#38480#12290
          NumbersOnly = True
          TabOrder = 3
          Text = '0'
        end
      end
      object grpAbout: TGroupBox
        Left = 8
        Top = 296
        Width = 470
        Height = 220
        Hint = #29256#26412#19982#25216#26415#35828#26126
        Caption = #20851#20110
        TabOrder = 3
        object lblAboutName: TLabel
          Left = 16
          Top = 24
          Width = 438
          Height = 26
          AutoSize = False
          Font.Charset = DEFAULT_CHARSET
          Font.Color = 14662926
          Font.Height = -18
          Font.Name = 'Microsoft YaHei UI'
          Font.Style = [fsBold]
          ParentFont = False
        end
        object lblAboutLine1: TLabel
          Left = 16
          Top = 56
          Width = 438
          Height = 34
          AutoSize = False
          Caption = #28857#23545#28857#20256#36755#25991#20214'/'#25991#20214#22841#65306'AES-256-GCM '#21152#23494#12289#26029#28857#32493#20256#12289'SHA-256 '#26657#39564
          WordWrap = True
        end
        object lblAboutLine2: TLabel
          Left = 16
          Top = 96
          Width = 438
          Height = 34
          AutoSize = False
          Caption = #21327#35758' LANTCP v1.0 over TCP'#65288'Indy'#65289#65307#25509#25910#31471#20445#30041#21407#30446#24405#32467#26500
          WordWrap = True
        end
        object lblAboutAuthor: TLabel
          Left = 16
          Top = 138
          Width = 438
          Height = 20
          AutoSize = False
          Caption = #20316#32773#65306#23547#26376
        end
        object lblAboutSource: TLabel
          Left = 16
          Top = 162
          Width = 438
          Height = 20
          AutoSize = False
          Caption = #28304#30721#22320#22336#65306'github.com'
        end
        object btnHelpDoc2: TButton
          Left = 16
          Top = 188
          Width = 130
          Height = 26
          Hint = #25171#24320#24110#21161#25991#26723
          Caption = #25171#24320#24110#21161#25991#26723
          TabOrder = 0
          OnClick = miHelpDocClick
        end
      end
      object btnSaveSettings: TButton
        Left = 96
        Top = 532
        Width = 120
        Height = 30
        Hint = #20445#23384#24403#21069#35774#32622#21040#37197#32622#25991#20214#12290
        Caption = #20445#23384#35774#32622#24182#29983#25928
        TabOrder = 4
        OnClick = btnSaveSettingsClick
      end
      object btnExitApp: TButton
        Left = 224
        Top = 532
        Width = 120
        Height = 30
        Hint = #36864#20986#31243#24207#65307#33509#26377#20219#21153#36816#34892#20250#20808#30830#35748#12290
        Caption = #36864#20986#31243#24207
        TabOrder = 5
        OnClick = btnExitAppClick
      end
      object grpInfo: TGroupBox
        Left = 488
        Top = 152
        Width = 470
        Height = 401
        Hint = 
          #26412#26426#20449#24687#13#10#21151#33021#65306#35745#31639#26426#21517#12289#25805#20316#31995#32479#12289#24403#21069#29992#25143#12289#22788#29702#22120#12289#29289#29702#20869#23384#12289#26412#26426' IP'#12289'MAC '#22320#22336#12289#23376#32593#25513#30721#12289#40664#35748#32593#20851#12289#30417#21548#31471#21475#12289#32593#39029#22320 +
          #22336#65307#20840#37096#21482#35835#65292#21487#21333#20987#36873#20013#21518' Ctrl+C '#22797#21046
        Caption = #26412#26426#20449#24687#65288#21482#35835#21487#22797#21046#65307#24748#20572#26597#30475#35814#24773#19982#24403#21069#20540#65289
        TabOrder = 7
        object lblHostNameCap: TLabel
          Left = 12
          Top = 24
          Width = 60
          Height = 17
          Hint = #35745#31639#26426#21517#13#10#21151#33021#65306#26412#26426#22312#32593#32476#20013#30340#26631#35782#21517#31216#65292#25509#25910#31471#21487#29992#23427#23450#20301#26412#26426
          Caption = #35745#31639#26426#21517#65306
        end
        object lblOSCap: TLabel
          Left = 12
          Top = 54
          Width = 60
          Height = 17
          Hint = #25805#20316#31995#32479#13#10#21151#33021#65306#26412#26426' Windows '#29256#26412#12289#20869#37096#29256#26412#21495#19982#31995#32479#26550#26500
          Caption = #25805#20316#31995#32479#65306
        end
        object lblUserCap: TLabel
          Left = 12
          Top = 84
          Width = 60
          Height = 17
          Hint = #24403#21069#29992#25143#13#10#21151#33021#65306#24403#21069#30331#24405' Windows '#30340#36134#25143#21517#31216
          Caption = #24403#21069#29992#25143#65306
        end
        object lblCPUCap: TLabel
          Left = 12
          Top = 114
          Width = 48
          Height = 17
          Hint = #22788#29702#22120#13#10#21151#33021#65306'CPU '#22411#21495#19982#26680#24515#25968#37327#65307#21516#22411#21495#22810#26680#24050#21512#24182#65292#23637#24320#19979#25289#26597#30475#20840#37096
          Caption = #22788#29702#22120#65306
        end
        object lblMemCap: TLabel
          Left = 12
          Top = 144
          Width = 60
          Height = 17
          Hint = #29289#29702#20869#23384#13#10#21151#33021#65306#26412#26426#24050#23433#35013#20869#23384#65288'RAM'#65289#24635#23481#37327
          Caption = #29289#29702#20869#23384#65306
        end
        object lblIPCap: TLabel
          Left = 12
          Top = 174
          Width = 51
          Height = 17
          Hint = #26412#26426' IP'#13#10#21151#33021#65306#25152#26377#27963#21160#32593#21345#30340' IPv4 '#22320#22336#65307#22810#32593#21345#23637#24320#19979#25289#26597#30475#20840#37096
          Caption = #26412#26426' IP'#65306
          OnDblClick = lblIPCapDblClick
        end
        object lblMACCap: TLabel
          Left = 12
          Top = 204
          Width = 68
          Height = 17
          Hint = 'MAC '#22320#22336#13#10#21151#33021#65306#21508#32593#21345#30340#29289#29702#30828#20214#22320#22336#65307#22810#32593#21345#23637#24320#19979#25289#26597#30475#20840#37096
          Caption = 'MAC '#22320#22336#65306
        end
        object lblMaskCap: TLabel
          Left = 12
          Top = 234
          Width = 60
          Height = 17
          Hint = #23376#32593#25513#30721#13#10#21151#33021#65306#21508#32593#21345' IPv4 '#22320#22336#23545#24212#30340#23376#32593#25513#30721
          Caption = #23376#32593#25513#30721#65306
        end
        object lblGatewayCap: TLabel
          Left = 12
          Top = 264
          Width = 60
          Height = 17
          Hint = #40664#35748#32593#20851#13#10#21151#33021#65306#21508#32593#21345#37197#32622#30340#40664#35748#32593#20851#22320#22336
          Caption = #40664#35748#32593#20851#65306
        end
        object lblListenCap: TLabel
          Left = 12
          Top = 294
          Width = 60
          Height = 17
          Hint = #30417#21548#31471#21475#13#10#21151#33021#65306#25509#25910#26381#21153' TCP '#31471#21475#19982#32593#39029#26725#25509' HTTP '#31471#21475
          Caption = #30417#21548#31471#21475#65306
        end
        object lblWebUrlCap: TLabel
          Left = 12
          Top = 324
          Width = 60
          Height = 17
          Hint = #32593#39029#22320#22336#13#10#21151#33021#65306#27983#35272#22120#25171#24320#27492#22320#22336#21487#35775#38382#32593#39029#31471#65288#38656#21551#29992#32593#39029#26725#25509#65289
          Caption = #32593#39029#22320#22336#65306
        end
        object edtHostName: TEdit
          Left = 108
          Top = 21
          Width = 350
          Height = 25
          Hint = #35745#31639#26426#21517#13#10#21151#33021#65306#26412#26426#22312#32593#32476#20013#30340#26631#35782#21517#31216#65292#25509#25910#31471#21487#29992#23427#23450#20301#26412#26426
          ReadOnly = True
          TabOrder = 0
          OnClick = edtInfoClick
        end
        object edtOS: TEdit
          Left = 108
          Top = 51
          Width = 350
          Height = 25
          Hint = #25805#20316#31995#32479#13#10#21151#33021#65306#26412#26426' Windows '#29256#26412#12289#20869#37096#29256#26412#21495#19982#31995#32479#26550#26500
          ReadOnly = True
          TabOrder = 1
          OnClick = edtInfoClick
        end
        object edtUser: TEdit
          Left = 108
          Top = 81
          Width = 350
          Height = 25
          Hint = #24403#21069#29992#25143#13#10#21151#33021#65306#24403#21069#30331#24405' Windows '#30340#36134#25143#21517#31216
          ReadOnly = True
          TabOrder = 2
          OnClick = edtInfoClick
        end
        object cbxCPU: TComboBox
          Left = 108
          Top = 111
          Width = 350
          Height = 25
          Hint = #22788#29702#22120#13#10#21151#33021#65306'CPU '#22411#21495#19982#26680#24515#25968#37327#65307#21516#22411#21495#22810#26680#24050#21512#24182#65292#23637#24320#19979#25289#26597#30475#20840#37096
          DropDownCount = 12
          PopupMenu = pmInfoCopy
          TabOrder = 3
          OnClick = edtInfoClick
          OnKeyDown = cbxInfoKeyDown
        end
        object edtMem: TEdit
          Left = 108
          Top = 141
          Width = 350
          Height = 25
          Hint = #29289#29702#20869#23384#13#10#21151#33021#65306#26412#26426#24050#23433#35013#20869#23384#65288'RAM'#65289#24635#23481#37327
          ReadOnly = True
          TabOrder = 4
          OnClick = edtInfoClick
        end
        object cbxIP: TComboBox
          Left = 108
          Top = 171
          Width = 350
          Height = 25
          Hint = #26412#26426' IP'#13#10#21151#33021#65306#25152#26377#27963#21160#32593#21345#30340' IPv4 '#22320#22336#65307#22810#32593#21345#23637#24320#19979#25289#26597#30475#20840#37096
          DropDownCount = 12
          PopupMenu = pmInfoCopy
          TabOrder = 5
          OnClick = edtInfoClick
          OnKeyDown = cbxInfoKeyDown
        end
        object cbxMAC: TComboBox
          Left = 108
          Top = 201
          Width = 350
          Height = 25
          Hint = 'MAC '#22320#22336#13#10#21151#33021#65306#21508#32593#21345#30340#29289#29702#30828#20214#22320#22336#65307#22810#32593#21345#23637#24320#19979#25289#26597#30475#20840#37096
          DropDownCount = 12
          PopupMenu = pmInfoCopy
          TabOrder = 6
          OnClick = edtInfoClick
          OnKeyDown = cbxInfoKeyDown
        end
        object cbxMask: TComboBox
          Left = 108
          Top = 231
          Width = 350
          Height = 25
          Hint = #23376#32593#25513#30721#13#10#21151#33021#65306#21508#32593#21345' IPv4 '#22320#22336#23545#24212#30340#23376#32593#25513#30721
          DropDownCount = 12
          PopupMenu = pmInfoCopy
          TabOrder = 7
          OnClick = edtInfoClick
          OnKeyDown = cbxInfoKeyDown
        end
        object cbxGateway: TComboBox
          Left = 108
          Top = 261
          Width = 350
          Height = 25
          Hint = #40664#35748#32593#20851#13#10#21151#33021#65306#21508#32593#21345#37197#32622#30340#40664#35748#32593#20851#22320#22336
          DropDownCount = 12
          PopupMenu = pmInfoCopy
          TabOrder = 8
          OnClick = edtInfoClick
          OnKeyDown = cbxInfoKeyDown
        end
        object edtListen: TEdit
          Left = 108
          Top = 291
          Width = 350
          Height = 25
          Hint = #30417#21548#31471#21475#13#10#21151#33021#65306#25509#25910#26381#21153' TCP '#31471#21475#19982#32593#39029#26725#25509' HTTP '#31471#21475
          ReadOnly = True
          TabOrder = 9
          OnClick = edtInfoClick
        end
        object edtWebUrl: TEdit
          Left = 108
          Top = 321
          Width = 350
          Height = 25
          Hint = #32593#39029#22320#22336#13#10#21151#33021#65306#27983#35272#22120#25171#24320#27492#22320#22336#21487#35775#38382#32593#39029#31471#65288#38656#21551#29992#32593#39029#26725#25509#65289
          ReadOnly = True
          TabOrder = 10
          OnClick = edtInfoClick
        end
        object btnCopyAllInfo: TButton
          Left = 276
          Top = 360
          Width = 180
          Height = 26
          Hint = #22797#21046#20840#37096#26412#26426#20449#24687#13#10#21151#33021#65306#19968#38190#22797#21046#20840#37096' 11 '#39033#21040#21098#36148#26495#65292#21253#21547#25152#26377#32593#21345#19982' CPU '#30340#27599#19968#39033#20540
          Caption = #22797#21046#20840#37096#26412#26426#20449#24687
          TabOrder = 11
          OnClick = btnCopyAllInfoClick
        end
      end
      object chkTaskbarProgress: TCheckBox
        Left = 488
        Top = 560
        Width = 460
        Height = 22
        Hint = #24320#21551#21518#32#87#105#110#100#111#119#115#32#20219#21153#26639#22270#26631#19978#26174#31034#21457#36865#47#25509#25910#24635#36827#24230#65307#20851#38381#21017#19981#26174#31034#12290
        Caption = #22312#20219#21153#26639#22270#26631#26174#31034#20256#36755#36827#24230
        TabOrder = 12
      end
      object grpDonePrompt: TGroupBox
        Left = 488
        Top = 505
        Width = 460
        Height = 52
        Caption = #23436#25104#20219#21153#25552#31034
        TabOrder = 13
        object rbPromptToast: TRadioButton
          Left = 14
          Top = 22
          Width = 210
          Height = 22
          Hint = #84#111#97#115#116#32#36731#25552#31034#65288#28857#20987#25110#25353#32#69#115#99#32#20851#38381#65289#65306#38750#24120#39547#65292#24517#39045#28857#20987#25110#25353#32#69#115#99#32#25165#20851#38381#12290
          Caption = #84#111#97#115#116#32#36731#25552#31034
          Checked = True
          TabOrder = 0
        end
        object rbPromptDialog: TRadioButton
          Left = 232
          Top = 22
          Width = 215
          Height = 22
          Hint = #24377#31383#25552#31034#65288#77#101#115#115#97#103#101#66#111#120#65289#65306#38656#25163#21160#28857#20987#30830#23450#20851#38381#12290
          Caption = #24377#31383#25552#31034
          TabOrder = 1
        end
      end
    end
  end
  object sbMain: TStatusBar
    Left = 0
    Top = 620
    Width = 1000
    Height = 21
    Hint = #29366#24577#26639#65306#24038#20391#29366#24577#12289#21457#36865#36895#24230#12289#25509#25910#36895#24230#12289#24635#36827#24230#12289#25509#25910#26381#21153#12289#32593#39029#31471#12290
    Panels = <
      item
        Width = 170
      end
      item
        Width = 150
      end
      item
        Width = 140
      end
      item
        Width = 250
      end
      item
        Width = 135
      end
      item
        Width = 135
      end>
  end
  object mmMain: TMainMenu
    Left = 680
    Top = 8
    object miFile: TMenuItem
      Caption = #25991#20214'(&F)'
      object miExit: TMenuItem
        Caption = #36864#20986'(&X)'
        OnClick = miExitClick
      end
    end
    object miTools: TMenuItem
      Caption = #24037#20855'(&T)'
      object miOpenSaveDir: TMenuItem
        Caption = #25171#24320#25509#25910#20445#23384#30446#24405
        OnClick = miOpenSaveDirClick
      end
      object miOpenLogDir: TMenuItem
        Caption = #25171#24320#26085#24535#30446#24405
        OnClick = miOpenLogDirClick
      end
    end
    object miHelpMenu: TMenuItem
      Caption = #24110#21161'(&H)'
      object miHelpDoc: TMenuItem
        Caption = #24110#21161#25991#26723
        OnClick = miHelpDocClick
      end
    end
  end
  object pmSend: TPopupMenu
    OnPopup = pmSendPopup
    Left = 960
    Top = 8
    object miSendOpen: TMenuItem
      Caption = #25171#24320
      OnClick = miSendOpenClick
    end
    object miSendOpenDir: TMenuItem
      Caption = #25171#24320#30446#24405
      OnClick = miSendOpenDirClick
    end
    object miSendSep: TMenuItem
      Caption = '-'
    end
    object miSendRemove: TMenuItem
      Caption = #31227#38500
      OnClick = miSendRemoveClick
    end
    object miSendClear: TMenuItem
      Caption = #28165#31354
      OnClick = miSendClearClick
    end
  end
  object pmRecv: TPopupMenu
    OnPopup = pmRecvPopup
    Left = 960
    Top = 40
    object miRecvOpen: TMenuItem
      Caption = #25171#24320
      OnClick = miRecvOpenClick
    end
    object miRecvOpenDir: TMenuItem
      Caption = #25171#24320#30446#24405
      OnClick = miRecvOpenDirClick
    end
    object miRecvSep: TMenuItem
      Caption = '-'
    end
    object miRecvRemove: TMenuItem
      Caption = #31227#38500
      OnClick = miRecvRemoveClick
    end
    object miRecvClear: TMenuItem
      Caption = #28165#31354
      OnClick = miRecvClearClick
    end
  end
  object pmInfoCopy: TPopupMenu
    Left = 960
    Top = 72
    object miCopyInfoItem: TMenuItem
      Caption = #22797#21046#24403#21069#39033
      OnClick = miCopyInfoItemClick
    end
    object miCopyInfoAll: TMenuItem
      Caption = #22797#21046#20840#37096#39033
      OnClick = miCopyInfoAllClick
    end
  end
  object pmLog: TPopupMenu
    Left = 960
    Top = 72
    object miLogCopyRow: TMenuItem
      Caption = #22797#21046#36873#20013#34892
      OnClick = miLogCopyRowClick
    end
    object miLogCopyAll: TMenuItem
      Caption = #22797#21046#20840#37096#26085#24535
      OnClick = miLogCopyAllClick
    end
  end
  object tmrChart: TTimer
    Interval = 500
    OnTimer = tmrChartTimer
    Left = 888
    Top = 72
  end
  object tmrRefresh: TTimer
    Interval = 200
    OnTimer = tmrRefreshTimer
    Left = 920
    Top = 8
  end
  object tcpReceiver: TIdTCPServer
    Bindings = <>
    DefaultPort = 0
    OnExecute = tcpReceiverExecute
    Left = 880
    Top = 8
  end
  object httpWeb: TIdHTTPServer
    Bindings = <>
    OnCommandGet = httpWebCommandGet
    Left = 840
    Top = 8
  end
  object dlgOpenFiles: TFileOpenDialog
    FavoriteLinks = <>
    FileTypes = <>
    Options = [fdoAllowMultiSelect]
    Left = 800
    Top = 8
  end
  object dlgOpenFolder: TFileOpenDialog
    FavoriteLinks = <>
    FileTypes = <>
    Options = [fdoPickFolders]
    Left = 760
    Top = 8
  end
  object dlgSaveCsv: TSaveDialog
    DefaultExt = 'csv'
    Filter = 'CSV '#25991#20214'|*.csv'
    Left = 720
    Top = 8
  end
end
