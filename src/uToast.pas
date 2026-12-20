unit uToast;

{ ============================================================================
  uToast —— 通用 Toast 轻提示单元（可直接移植到任意 VCL 工程）

  设计约束：
    1. 界面全部在设计期 DFM（uToast.dfm）中布置，使用 VCL 自带 TPanel / TLabel；
       代码里不创建任何控件，也不在代码中写字体、颜色、尺寸等外观属性。
       四种提示仅用四个预置 TLabel 的文字颜色区分，无左侧色条。
    2. 位置：当前活动窗口正中间靠下方（水平居中、垂直约 2/3 处）。
    3. 两种显示方式：
       - 临时提示（默认）：淡入 -> 停留 -> 淡出，自动消失，鼠标穿透，不抢焦点。
       - 常驻提示（V0.8，行业里叫 "Toast Notification / Snackbar"）：
         不自动消失，必须用户点击提示框才关闭。V0.8.1 优化：取消 Esc 关闭，
         因为无焦点窗口收不到键盘，只能挂全局 Application.OnMessage 钩子，
         跨单元侵入主窗体且需维护全局 Toast 链表；改为「点击提示条任意处关闭」——
         DFM 把铺满客户区的 pnlBg 设为 Enabled=False，鼠标消息自然穿透到窗体
         WndProc，零全局钩子、零链表、零跨单元耦合，资源开销最低。
         借鉴 Soft4You FMX Toast 的 "Duration=0 常驻、点击关闭" 理念，
         但不引入其队列/动画引擎（那是 FMX 且体积大），保持本单元轻量。
    4. 定时器用 WinAPI SetTimer/KillTimer + override WndProc，不用 VCL TTimer。
    5. 仅用于普通提示；重要警告/错误确认仍用 MessageDlg。
  ============================================================================ }

interface

uses
  System.Classes, System.SysUtils,
  Winapi.Windows, Winapi.Messages,
  Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls;

type
  TToastKind = (tkInfo, tkSuccess, tkWarning, tkError);

  TToastForm = class(TForm)
    pnlBg: TPanel;
    lblInfo: TLabel;
    lblSuccess: TLabel;
    lblWarning: TLabel;
    lblError: TLabel;
    lblDismiss: TLabel;
  private
    FDuration: Integer;
    FPhase: Integer;  // 0=fade in, 1=hold, 2=fade out
    FPhaseStart: Cardinal;
    FTimerID: UINT_PTR;
    FPersistent: Boolean;
    procedure DoTick;
    procedure CloseNow;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure WndProc(var Msg: TMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Popup(const AMsg: string; AKind: TToastKind; ADurationMS: Integer;
      APersistent: Boolean = False);
    property Persistent: Boolean read FPersistent;
  end;

{ 临时提示：ADurationMS 后自动消失 }
procedure ToastShow(const AMsg: string; AKind: TToastKind = tkInfo;
  ADurationMS: Integer = 2400);
procedure ToastInfo(const AMsg: string; ADurationMS: Integer = 2400);
procedure ToastSuccess(const AMsg: string; ADurationMS: Integer = 2400);
procedure ToastWarning(const AMsg: string; ADurationMS: Integer = 2400);
procedure ToastError(const AMsg: string; ADurationMS: Integer = 2400);

{ 常驻提示（V0.8）：不自动消失，点击提示框任意处关闭 }
procedure ToastPersistent(const AMsg: string; AKind: TToastKind = tkInfo);

implementation

{$R *.dfm}

const
  TOAST_FADE_MS  = 220;
  TOAST_ALPHA    = 235;
  TOAST_TIMER_ID = 1;

function ClampAlpha(AValue: Integer): Integer;
begin
  if AValue < 0 then Result := 0
  else if AValue > TOAST_ALPHA then Result := TOAST_ALPHA
  else Result := AValue;
end;

constructor TToastForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);   // DFM 资源已存在，正常加载设计期控件
  FTimerID := 0;
  FPersistent := False;
end;

destructor TToastForm.Destroy;
begin
  if (FTimerID <> 0) and HandleAllocated then
  begin
    KillTimer(Handle, FTimerID);
    FTimerID := 0;
  end;
  inherited Destroy;
end;

procedure TToastForm.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := Params.Style and not (WS_BORDER or WS_DLGFRAME or
    WS_THICKFRAME or WS_SYSMENU or WS_CAPTION);
  Params.ExStyle := Params.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW;
end;

procedure TToastForm.CloseNow;
begin
  if (FTimerID <> 0) and HandleAllocated then
  begin
    KillTimer(Handle, FTimerID);
    FTimerID := 0;
  end;
  Release;
end;

procedure TToastForm.WndProc(var Msg: TMessage);
begin
  { 常驻提示：点击提示条任意处即关闭。
    DFM 将铺满客户区的 pnlBg 设为 Enabled=False，鼠标消息穿透到窗体 WndProc；
    WS_EX_NOACTIVATE 保证点击不抢主窗口焦点，无需全局钩子、无需坐标判断。 }
  if FPersistent and (Msg.Msg = WM_LBUTTONDOWN) then
  begin
    CloseNow;
    Msg.Result := 0;
    Exit;
  end;
  if (Msg.Msg = WM_TIMER) and (Msg.wParam = TOAST_TIMER_ID) then
  begin
    DoTick;
    Msg.Result := 0;
    Exit;
  end;
  inherited WndProc(Msg);
end;

procedure TToastForm.DoTick;
var
  Elapsed: Cardinal;
  Pct: Integer;
begin
  Elapsed := GetTickCount - FPhaseStart;
  case FPhase of
    0:
      begin
        if Elapsed >= TOAST_FADE_MS then
        begin
          Pct := TOAST_ALPHA;
          FPhase := 1;
          FPhaseStart := GetTickCount;
        end
        else
          Pct := Round(TOAST_ALPHA * (Elapsed / TOAST_FADE_MS));
        AlphaBlendValue := ClampAlpha(Pct);
      end;
    1:
      begin
        AlphaBlendValue := TOAST_ALPHA;
        if Elapsed >= Cardinal(FDuration) then
        begin
          FPhase := 2;
          FPhaseStart := GetTickCount;
        end;
      end;
    2:
      begin
        if Elapsed >= TOAST_FADE_MS then
        begin
          CloseNow;
          AlphaBlendValue := 0;
          Exit;
        end;
        Pct := Round(TOAST_ALPHA * (1 - Elapsed / TOAST_FADE_MS));
        AlphaBlendValue := ClampAlpha(Pct);
      end;
  end;
end;

procedure TToastForm.Popup(const AMsg: string; AKind: TToastKind;
  ADurationMS: Integer; APersistent: Boolean);
var
  X, Y: Integer;
  FgR: TRect;
  Ref: TCustomForm;
  S: string;
begin
  FDuration := ADurationMS;
  if FDuration < 300 then FDuration := 2400;
  FPersistent := APersistent;
  S := StringReplace(AMsg, '|', sLineBreak, [rfReplaceAll]);

  { 四个预置 TLabel 共用同一段文本；只显示与类型对应的那个。
    文字颜色、字体、尺寸全部由 DFM 设计期设定，代码不创建控件、不改外观属性。 }
  lblInfo.Caption := S;
  lblSuccess.Caption := S;
  lblWarning.Caption := S;
  lblError.Caption := S;
  lblInfo.Visible := AKind = tkInfo;
  lblSuccess.Visible := AKind = tkSuccess;
  lblWarning.Visible := AKind = tkWarning;
  lblError.Visible := AKind = tkError;
  lblDismiss.Visible := FPersistent;   // 常驻时显示关闭方法提示

  SetWindowRgn(Handle, CreateRoundRectRgn(0, 0, Width + 1, Height + 1, 14, 14), True);

  { 当前窗口正中间靠下方：水平居中，垂直 2/3 处。
    Show 之后再用 SetWindowPos 落位，避免 PopupParent / Left/Top 被重置。 }
  Ref := Screen.ActiveCustomForm;
  if (Ref = nil) or (Ref = Self) then Ref := Application.MainForm;
  if Ref <> nil then
  begin
    X := Ref.Left + (Ref.Width - Width) div 2;
    Y := Ref.Top + (Ref.Height * 2 div 3) - (Height div 2);
  end
  else
  begin
    if (GetForegroundWindow <> 0) and GetWindowRect(GetForegroundWindow, FgR) then
    begin
      X := FgR.Left + (((FgR.Right - FgR.Left) - Width) div 2);
      Y := FgR.Top + (((FgR.Bottom - FgR.Top) * 2 div 3) - (Height div 2));
    end
    else
    begin
      X := (Screen.Width - Width) div 2;
      Y := Screen.Height * 2 div 3;
    end;
  end;

  AlphaBlendValue := 0;
  FPhase := 0;
  FPhaseStart := GetTickCount;
  { 常驻提示需要接收鼠标点击（Enabled=False 的窗体收不到 WM_LBUTTONDOWN）；
    WS_EX_NOACTIVATE 仍在，点击不会把焦点从主窗口抢走。 }
  Enabled := FPersistent;
  Show;
  SetWindowPos(Handle, 0, X, Y, 0, 0,
    SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  { 常驻提示不启动淡出定时器，只做淡入；用户点击才关闭 }
  if FPersistent then
  begin
    AlphaBlendValue := TOAST_ALPHA;
    FPhase := 1;
    FDuration := High(Integer);
  end;
  FTimerID := SetTimer(Handle, TOAST_TIMER_ID, 30, nil);
end;

procedure ToastShow(const AMsg: string; AKind: TToastKind; ADurationMS: Integer);
var
  F: TToastForm;
begin
  if Trim(AMsg) = '' then Exit;
  F := TToastForm.Create(nil);
  F.Popup(AMsg, AKind, ADurationMS, False);
end;

procedure ToastPersistent(const AMsg: string; AKind: TToastKind);
var
  F: TToastForm;
begin
  if Trim(AMsg) = '' then Exit;
  F := TToastForm.Create(nil);
  F.Popup(AMsg, AKind, 0, True);
end;

procedure ToastInfo(const AMsg: string; ADurationMS: Integer);
begin
  ToastShow(AMsg, tkInfo, ADurationMS);
end;

procedure ToastSuccess(const AMsg: string; ADurationMS: Integer);
begin
  ToastShow(AMsg, tkSuccess, ADurationMS);
end;

procedure ToastWarning(const AMsg: string; ADurationMS: Integer);
begin
  ToastShow(AMsg, tkWarning, ADurationMS);
end;

procedure ToastError(const AMsg: string; ADurationMS: Integer);
begin
  ToastShow(AMsg, tkError, ADurationMS);
end;

end.
