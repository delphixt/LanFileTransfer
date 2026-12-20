program LanFileTransfer;

{ 网驿 · 局域网高速加密传输工具（V0.8）
  Embarcadero Delphi 13.2 (Studio 37.0)
  发送端 + 接收端 + 断点续传 + AES-GCM 加密 + 网页端(Web Bridge)
  全部可视化控件均在 DFM 设计期布置，代码中不创建任何 UI 控件。

  编译：用 Delphi 13.2 IDE 打开 LanFileTransfer.dproj 直接生成。
  输出目录：工程目录下 Win32\Debug 或 Win64\Debug
}

uses
  Vcl.Forms,
  System.SysUtils,
  MainForm in 'src\MainForm.pas' {FrmMain: TMainForm},
  uModels in 'src\uModels.pas',
  uLog in 'src\uLog.pas',
  uCrypto in 'src\uCrypto.pas',
  uProtocol in 'src\uProtocol.pas',
  uReceiver in 'src\uReceiver.pas',
  uSender in 'src\uSender.pas',
  uWebBridge in 'src\uWebBridge.pas',
  uToast in 'src\uToast.pas',
  uTaskbarProgress in 'src\uTaskbarProgress.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := APP_NAME + ' ' + APP_VERSION;
  Application.CreateForm(TMainForm, FrmMain);
  Application.Run;
end.
