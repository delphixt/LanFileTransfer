unit uModels;

{ 数据模型与全局共享状态
  - 发送任务项（TSendItem）
  - 接收会话（TRecvSession）
  - 应用设置（TAppSettings，INI 持久化）
  - 线程安全快照容器，供主线程 TTimer 轮询刷新 UI（避免跨线程操作控件）
}

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.IniFiles,
  System.Generics.Collections, System.IOUtils;

const
  { 版本与协议常量 }
  APP_NAME       = '网驿 · 局域网高速加密传输工具';
  APP_VERSION    = 'V0.8';
  PROTO_VERSION  = '1.0';
  DEF_TCP_PORT   = 7878;   // 原生 TCP 协议端口
  DEF_WEB_PORT   = 8090;   // 网页桥接端口（HTTP）
  DEF_CHUNK_SIZE = 1024 * 1024; // 1MB 分块：吞吐 / 内存折中
  DEF_RETRY      = 2;      // 单文件失败自动重试次数
  SPEED_WINDOW   = 8;      // 速度滑动窗口采样数
  MAX_HOST_HISTORY = 12;   // 发送端地址历史条数上限

type
  TItemState = (
    istPending,    // 排队等待
    istSending,    // 传输中
    istPaused,     // 已暂停
    istDone,       // 成功
    istFailed,     // 失败（可重试）
    istSkipped,    // 已跳过
    istVerifying,  // 已收完，正在做 SHA-256 终验（V0.4）
    istInterrupted // 传输中断，等待续传（区别于失败/校验中）
  );

  TSendItem = class
  public
    SourcePath: string;       // 客户端（发送端）完整路径
    RelPath: string;          // 相对路径（保留文件夹结构）
    DisplayName: string;      // 文件/文件夹显示名
    IsDir: Boolean;           // True=目录条目（只建目录，不传数据）
    Size: Int64;              // 字节数（目录恒为 0）
    Sha256: string;           // 小写十六进制（发送前计算）
    State: TItemState;
    BytesDone: Int64;         // 已发送字节数
    Verifying: Boolean;       // 已发完，正等待对端 SHA-256 终验（V0.4）
    Hashing: Boolean;         // 续传前在本地计算已有数据 SHA-256（V0.4）
    VerifyDone: Int64;        // 对端已校验字节数（来自 VERIFY 帧）
    VerifyPct: Integer;       // 对端校验百分比 0..100（来自 VERIFY 帧）
    SpeedBps: Double;         // 最近速度 B/s
    ErrorMsg: string;         // 失败原因
    Retried: Integer;         // 已重试次数
    StartTime: TDateTime;
    EndTime: TDateTime;
    SessionId: string;        // 所属会话
    RunSeq: Int64;            // 所属发送批次序号（进度只统计当前批次，避免旧任务干扰）
    Encrypted: Boolean;       // 本次是否加密
    SpeedSamples: array[0..SPEED_WINDOW-1] of Double; // 滑动窗口
    SamplePos: Integer;
    SampleCount: Integer;
    LastSampleTicks: Cardinal;
    LastSampleBytes: Int64;
    constructor Create(const AFullPath, ARelPath: string; AIsDir: Boolean = False);
    procedure AddSpeedSample;                  // 由发送线程按块调用
    function ProgressPct: Double;
    function SpeedText: string;
  end;

  TRecvSession = class
  public
    SessionId: string;
    Peer: string;              // 对端 IP:port
    CurrentFile: string;       // 当前接收文件相对路径
    TotalBytes: Int64;
    DoneBytes: Int64;
    Encrypted: Boolean;
    Active: Boolean;
    LastUpdate: TDateTime;
    LastError: string;
    { V1.2：接收列表增强 —— 速度、累计进度、条目计数 }
    SpeedBps: Double;         // 最近速度 B/s（接收线程按 300ms 采样）
    GrandTotal: Int64;        // 本会话全部文件字节合计（含续传偏移）
    GrandDone: Int64;         // 本会话已接收字节合计
    StartedAt: TDateTime;
    FinishedAt: TDateTime;
    ItemCount: Integer;       // 收到的条目数（含目录）
    DoneCount: Integer;       // 成功条目数
    FailedCount: Integer;     // 失败条目数
    HasPlan: Boolean;         // 已收到 PLAN 全量清单（不再重复累加 GrandTotal）
    Verifying: Boolean;       // 正在做整文件 SHA-256 终验（UI 显示"校验中"）
    VerifyDone: Int64;        // 已校验字节数
    VerifyPct: Integer;       // 已校验百分比 0..100
    TaskId: string;           // 批次任务 ID（发送端每次发送任务生成，用于识别重连）
    SupportsVerify: Boolean;  // 对端 HELLO 带 task，支持 VERIFY 进度帧（V0.4）
    Interrupted: Boolean;     // 连接被新连接接管或中途断开，记录保留、可续传
    PlanDone: Int64;          // PLAN 清单中已完成字节（含历史已完成文件）
  end;

  { 接收条目：接收端"目录结构树"的数据源，一条 = 一个文件或目录 }
  TRecvEntry = class
  public
    SessionId: string;
    RelPath: string;
    DisplayName: string;
    IsDir: Boolean;
    Size: Int64;
    BytesDone: Int64;
    State: TItemState;
    constructor Create;
  end;

  { 接收条目快照（跨线程安全的只读拷贝，UI 用） }
  TRecvEntryInfo = record
    Key: string;
    RelPath: string;
    DisplayName: string;
    IsDir: Boolean;
    Size: Int64;
    BytesDone: Int64;
    State: TItemState;
  end;

  TAppSettings = record
    TcpPort: Integer;
    WebPort: Integer;
    ChunkSize: Integer;
    RetryCount: Integer;
    SaveDir: string;          // 接收保存目录（同时是网页下载共享目录）
    Password: string;         // 传输密码（同时用于 AES 密钥派生）
    EnableCrypto: Boolean;    // 默认是否加密
    EnableWeb: Boolean;       // 是否启用网页桥接
    LogDir: string;
    HostHistory: string;      // 历史接收端地址（'|' 分隔，最近在前）
    SendLimitKB: Integer;     // 发送限速 KB/s，0 = 不限速
    RecvLimitKB: Integer;     // 接收限速 KB/s，0 = 不限速
    TaskbarProgress: Boolean; // 任务栏图标显示传输进度
    DonePromptMode: Integer;  // 完成任务提示：0=Toast 常驻轻提示，1=弹窗(MessageBox)
    function Validate(out AErr: string): Boolean;
  end;

var
  GSettings: TAppSettings;

{ ---- 线程安全共享状态（发送任务列表 / 接收会话列表） ---- }
function GSendLock: TCriticalSection;
function GSendItems: TObjectList<TSendItem>;
function GRecvLock: TCriticalSection;
function GRecvSessions: TObjectList<TRecvSession>;
{ 批次序号：每次启动发送任务递增，条目在开始发送时打上当前序号 }
function GSendRunSeq: Int64;
procedure NextSendRun;

{ 接收条目（接收端目录树的数据源） }
function RecvEntryKey(const ASess, ARel: string): string;
function RecvEntryBegin(const ASess, ARel: string; AIsDir: Boolean;
  ASize: Int64): TRecvEntry;
procedure RecvEntrySetState(const ASess, ARel: string; AState: TItemState;
  ABytesDone: Int64 = -1);
function RecvSnapshot(const ASess: string): TArray<TRecvEntryInfo>;
procedure RecvRemoveSession(const ASess: string);
procedure RecvClearEntries;

procedure LoadSettings;
procedure SaveSettings;

{ 工具函数 }
function FormatBytes(const ASize: Int64): string;
function FormatSpeed(const ABps: Double): string;
function ItemStateText(const AState: TItemState): string;
function NewSessionId: string;
function SafeFileName(const AName: string): string; // 防目录穿越清洗
function LocalHostName: string;
function BoolToCn(const B: Boolean): string;
procedure AddHostHistory(const AHost: string);   // 记录历史接收端地址（最多 12 条）
function MaxI64(const A, B: Int64): Int64;
{ 线程安全的目录枚举：串行化，规避 System.Masks 掩码缓存的并发竞态。
  不带掩码参数，用无掩码重载列出全部条目。 }
function SafeGetFiles(const ADir: string; ARecursive: Boolean): TArray<string>;
function SafeGetDirs(const ADir: string): TArray<string>;

implementation

uses
  Winapi.Windows;

var
  FSendLock: TCriticalSection = nil;
  FSendItems: TObjectList<TSendItem> = nil;
  FSendRunSeq: Int64 = 0;
  FRecvLock: TCriticalSection = nil;
  FRecvSessions: TObjectList<TRecvSession> = nil;
  GRecvEntryList: TObjectList<TRecvEntry> = nil;
  GRecvEntryMap: TDictionary<string, TRecvEntry> = nil;
  GSessionSeq: Integer = 0;
  GSessionLock: TCriticalSection = nil;
  GDirEnumLock: TCriticalSection = nil; { 目录枚举串行锁：规避 System.Masks 并发竞态 }

function GSendLock: TCriticalSection;
begin
  if FSendLock = nil then FSendLock := TCriticalSection.Create;
  Result := FSendLock;
end;

function GSendItems: TObjectList<TSendItem>;
begin
  if FSendItems = nil then
    FSendItems := TObjectList<TSendItem>.Create(True);
  Result := FSendItems;
end;

function GSendRunSeq: Int64;
begin
  Result := FSendRunSeq;
end;

procedure NextSendRun;
begin
  Inc(FSendRunSeq);
end;

function GRecvLock: TCriticalSection;
begin
  if FRecvLock = nil then FRecvLock := TCriticalSection.Create;
  Result := FRecvLock;
end;

function GRecvSessions: TObjectList<TRecvSession>;
begin
  if FRecvSessions = nil then
    FRecvSessions := TObjectList<TRecvSession>.Create(True);
  Result := FRecvSessions;
end;


{ ---------- TSendItem ---------- }

constructor TSendItem.Create(const AFullPath, ARelPath: string; AIsDir: Boolean);
begin
  inherited Create;
  SourcePath := AFullPath;
  RelPath := ARelPath;
  IsDir := AIsDir;
  DisplayName := TPath.GetFileName(AFullPath);
  if DisplayName = '' then DisplayName := AFullPath;
  if AIsDir then
    Size := 0
  else
    Size := TFile.GetSize(AFullPath);
  State := istPending;
  RunSeq := 0;
  Verifying := False;
  Hashing := False;
  VerifyDone := 0;
  VerifyPct := 0;
end;

procedure TSendItem.AddSpeedSample;
var
  NT: Cardinal;
  Elapsed: Double;
  DiffBytes: Int64;
  I: Integer;
begin
  NT := TThread.GetTickCount;
  if LastSampleTicks = 0 then
  begin
    LastSampleTicks := NT;
    LastSampleBytes := BytesDone;
    Exit;
  end;
  if NT - LastSampleTicks < 100 then Exit; // 至少 100ms 采样一次
  Elapsed := (NT - LastSampleTicks) / 1000.0;
  DiffBytes := BytesDone - LastSampleBytes;
  if Elapsed > 0 then
  begin
    SpeedSamples[SamplePos] := DiffBytes / Elapsed;
    SamplePos := (SamplePos + 1) mod SPEED_WINDOW;
    if SampleCount < SPEED_WINDOW then Inc(SampleCount);
    SpeedBps := 0;
    for I := 0 to SampleCount - 1 do
      SpeedBps := SpeedBps + SpeedSamples[I];
    SpeedBps := SpeedBps / SampleCount;
  end;
  LastSampleTicks := NT;
  LastSampleBytes := BytesDone;
end;

function TSendItem.ProgressPct: Double;
begin
  if Size <= 0 then
    Result := 100.0
  else
    Result := BytesDone * 100.0 / Size;
  if Result > 100.0 then Result := 100.0;
end;

function TSendItem.SpeedText: string;
begin
  if State <> istSending then
    Result := '-'
  else
    Result := FormatSpeed(SpeedBps);
end;

{ ---------- 接收条目（目录结构树） ---------- }

constructor TRecvEntry.Create;
begin
  inherited Create;
  State := istPending;
end;

function RecvEntryKey(const ASess, ARel: string): string;
begin
  Result := ASess + #1 + ARel;
end;

function RecvEntriesInit: TObjectList<TRecvEntry>;
begin
  if GRecvEntryList = nil then
  begin
    GRecvEntryList := TObjectList<TRecvEntry>.Create(True);
    GRecvEntryMap := TDictionary<string, TRecvEntry>.Create;
  end;
  Result := GRecvEntryList;
end;

function RecvEntryBegin(const ASess, ARel: string; AIsDir: Boolean;
  ASize: Int64): TRecvEntry;
var
  K: string;
begin
  RecvEntriesInit;
  Result := nil;
  K := RecvEntryKey(ASess, ARel);
  GRecvLock.Enter;
  try
    if GRecvEntryMap.TryGetValue(K, Result) then
    begin
      Result.Size := ASize;
      Result.IsDir := AIsDir;
      Exit;
    end;
    Result := TRecvEntry.Create;
    Result.SessionId := ASess;
    Result.RelPath := ARel;
    Result.DisplayName := TPath.GetFileName(ARel);
    if Result.DisplayName = '' then Result.DisplayName := ARel;
    Result.IsDir := AIsDir;
    Result.Size := ASize;
    Result.BytesDone := 0;
    Result.State := istPending;
    GRecvEntryList.Add(Result);
    GRecvEntryMap.Add(K, Result);
  finally
    GRecvLock.Leave;
  end;
end;

procedure RecvEntrySetState(const ASess, ARel: string; AState: TItemState;
  ABytesDone: Int64);
var
  E: TRecvEntry;
begin
  if GRecvEntryMap = nil then Exit;
  GRecvLock.Enter;
  try
    if GRecvEntryMap.TryGetValue(RecvEntryKey(ASess, ARel), E) then
    begin
      E.State := AState;
      if ABytesDone >= 0 then E.BytesDone := ABytesDone;
    end;
  finally
    GRecvLock.Leave;
  end;
end;

function RecvSnapshot(const ASess: string): TArray<TRecvEntryInfo>;
var
  I, N: Integer;
  E: TRecvEntry;
begin
  SetLength(Result, 0);
  if GRecvEntryList = nil then Exit;
  N := 0;
  GRecvLock.Enter;
  try
    SetLength(Result, GRecvEntryList.Count);
    for I := 0 to GRecvEntryList.Count - 1 do
    begin
      E := GRecvEntryList[I];
      if E.SessionId <> ASess then Continue;
      Result[N].Key := RecvEntryKey(E.SessionId, E.RelPath);
      Result[N].RelPath := E.RelPath;
      Result[N].DisplayName := E.DisplayName;
      Result[N].IsDir := E.IsDir;
      Result[N].Size := E.Size;
      Result[N].BytesDone := E.BytesDone;
      Result[N].State := E.State;
      Inc(N);
    end;
  finally
    GRecvLock.Leave;
  end;
  SetLength(Result, N);
end;

procedure RecvRemoveSession(const ASess: string);
var
  I: Integer;
begin
  if GRecvEntryList = nil then Exit;
  GRecvLock.Enter;
  try
    for I := GRecvEntryList.Count - 1 downto 0 do
      if SameText(GRecvEntryList[I].SessionId, ASess) then
      begin
        GRecvEntryMap.Remove(RecvEntryKey(GRecvEntryList[I].SessionId,
          GRecvEntryList[I].RelPath));
        GRecvEntryList.Delete(I);
      end;
  finally
    GRecvLock.Leave;
  end;
end;

procedure RecvClearEntries;
begin
  if GRecvEntryList = nil then Exit;
  GRecvLock.Enter;
  try
    GRecvEntryMap.Clear;
    GRecvEntryList.Clear;
  finally
    GRecvLock.Leave;
  end;
end;

{ ---------- 设置 ---------- }

function TAppSettings.Validate(out AErr: string): Boolean;
begin
  Result := False;
  if (TcpPort < 1) or (TcpPort > 65535) then
  begin
    AErr := 'TCP 端口必须在 1~65535 之间';
    Exit;
  end;
  if (WebPort < 1) or (WebPort > 65535) then
  begin
    AErr := '网页端口必须在 1~65535 之间';
    Exit;
  end;
  if (ChunkSize < 64 * 1024) or (ChunkSize > 32 * 1024 * 1024) then
  begin
    AErr := '分块大小必须在 64KB~32MB 之间';
    Exit;
  end;
  if (RetryCount < 0) or (RetryCount > 10) then
  begin
    AErr := '重试次数必须在 0~10 之间';
    Exit;
  end;
  if (SendLimitKB < 0) or (SendLimitKB > 10 * 1024 * 1024) then
  begin
    AErr := '发送限速必须在 0~10485760 KB/s 之间（0 表示不限速）';
    Exit;
  end;
  if (RecvLimitKB < 0) or (RecvLimitKB > 10 * 1024 * 1024) then
  begin
    AErr := '接收限速必须在 0~10485760 KB/s 之间（0 表示不限速）';
    Exit;
  end;
  if SaveDir = '' then
  begin
    AErr := '接收保存目录不能为空';
    Exit;
  end;
  if EnableCrypto and (Password = '') then
  begin
    AErr := '启用加密时必须设置传输密码';
    Exit;
  end;
  AErr := '';
  Result := True;
end;

procedure LoadSettings;
var
  Ini: TIniFile;
  Path: string;
begin
  Path := TPath.Combine(ExtractFilePath(ParamStr(0)), 'LanFileTransfer.ini');
  Ini := TIniFile.Create(Path);
  try
    GSettings.TcpPort     := Ini.ReadInteger('Net', 'TcpPort', DEF_TCP_PORT);
    GSettings.WebPort     := Ini.ReadInteger('Net', 'WebPort', DEF_WEB_PORT);
    GSettings.ChunkSize   := Ini.ReadInteger('Transfer', 'ChunkSize', DEF_CHUNK_SIZE);
    GSettings.RetryCount  := Ini.ReadInteger('Transfer', 'RetryCount', DEF_RETRY);
    GSettings.SaveDir     := Ini.ReadString('Transfer', 'SaveDir',
      TPath.Combine(ExtractFilePath(ParamStr(0)), 'Received'));
    GSettings.Password    := Ini.ReadString('Security', 'Password', '');
    GSettings.EnableCrypto := Ini.ReadBool('Security', 'EnableCrypto', False);
    GSettings.EnableWeb   := Ini.ReadBool('Web', 'EnableWeb', True);
    GSettings.LogDir      := Ini.ReadString('Log', 'LogDir',
      TPath.Combine(ExtractFilePath(ParamStr(0)), 'logs'));
    GSettings.HostHistory := Ini.ReadString('Net', 'HostHistory', '');
    GSettings.SendLimitKB := Ini.ReadInteger('Transfer', 'SendLimitKB', 0);
    GSettings.RecvLimitKB := Ini.ReadInteger('Transfer', 'RecvLimitKB', 0);
    GSettings.TaskbarProgress := Ini.ReadBool('UI', 'TaskbarProgress', True);
    GSettings.DonePromptMode  := Ini.ReadInteger('UI', 'DonePromptMode', 0);
    if (GSettings.DonePromptMode < 0) or (GSettings.DonePromptMode > 1) then
      GSettings.DonePromptMode := 0;
  finally
    Ini.Free;
  end;
end;

procedure SaveSettings;
var
  Ini: TIniFile;
  Path: string;
begin
  Path := TPath.Combine(ExtractFilePath(ParamStr(0)), 'LanFileTransfer.ini');
  Ini := TIniFile.Create(Path);
  try
    Ini.WriteInteger('Net', 'TcpPort', GSettings.TcpPort);
    Ini.WriteInteger('Net', 'WebPort', GSettings.WebPort);
    Ini.WriteInteger('Transfer', 'ChunkSize', GSettings.ChunkSize);
    Ini.WriteInteger('Transfer', 'RetryCount', GSettings.RetryCount);
    Ini.WriteString('Transfer', 'SaveDir', GSettings.SaveDir);
    Ini.WriteString('Security', 'Password', GSettings.Password);
    Ini.WriteBool('Security', 'EnableCrypto', GSettings.EnableCrypto);
    Ini.WriteBool('Web', 'EnableWeb', GSettings.EnableWeb);
    Ini.WriteString('Log', 'LogDir', GSettings.LogDir);
    Ini.WriteString('Net', 'HostHistory', GSettings.HostHistory);
    Ini.WriteInteger('Transfer', 'SendLimitKB', GSettings.SendLimitKB);
    Ini.WriteInteger('Transfer', 'RecvLimitKB', GSettings.RecvLimitKB);
    Ini.WriteBool('UI', 'TaskbarProgress', GSettings.TaskbarProgress);
    Ini.WriteInteger('UI', 'DonePromptMode', GSettings.DonePromptMode);
  finally
    Ini.Free;
  end;
end;

{ ---------- 工具 ---------- }

function FormatBytes(const ASize: Int64): string;
const
  UNITS: array[0..4] of string = ('B', 'KB', 'MB', 'GB', 'TB');
var
  V: Double;
  I: Integer;
begin
  V := ASize;
  I := 0;
  while (V >= 1024) and (I < High(UNITS)) do
  begin
    V := V / 1024;
    Inc(I);
  end;
  if I = 0 then
    Result := Format('%.0f %s', [V, UNITS[I]])
  else
    Result := Format('%.2f %s', [V, UNITS[I]]);
end;

function FormatSpeed(const ABps: Double): string;
begin
  if ABps <= 0 then
    Result := '-'
  else
    Result := FormatBytes(Round(ABps)) + '/s';
end;

function ItemStateText(const AState: TItemState): string;
begin
  case AState of
    istPending: Result := '等待';
    istSending: Result := '传输中';
    istPaused:  Result := '已暂停';
    istDone:    Result := '完成';
    istFailed:  Result := '失败';
    istSkipped: Result := '跳过';
    istVerifying: Result := '校验中';
    istInterrupted: Result := '已中断';
  else
    Result := '未知';
  end;
end;

function NewSessionId: string;
var
  N: Integer;
begin
  GSessionLock.Enter;
  try
    Inc(GSessionSeq);
    N := GSessionSeq;
  finally
    GSessionLock.Leave;
  end;
  Result := Format('S%.6d', [N]);
end;

{ 清洗相对路径：去掉盘符、..、绝对路径，防止接收端目录穿越 }
function SafeFileName(const AName: string): string;
var
  Parts: TArray<string>;
  S: string;
  OutParts: TArray<string>;
  N: Integer;
begin
  S := StringReplace(AName, '/', '\', [rfReplaceAll]);
  Parts := S.Split(['\']);
  N := 0;
  SetLength(OutParts, Length(Parts));
  for S in Parts do
  begin
    if (S = '') or (S = '.') then Continue;
    if S = '..' then
    begin
      if N > 0 then Dec(N); // 回退一层
      Continue;
    end;
    if (Length(S) >= 2) and (S[2] = ':') then Continue; // 盘符
    OutParts[N] := S;
    Inc(N);
  end;
  SetLength(OutParts, N);
  Result := string.Join('\', OutParts);
end;

function LocalHostName: string;
var
  Buf: array[0..MAX_COMPUTERNAME_LENGTH] of Char;
  Sz: Cardinal;
begin
  Sz := Length(Buf);
  if Winapi.Windows.GetComputerName(Buf, Sz) then
    Result := Buf
  else
    Result := '';
end;

function BoolToCn(const B: Boolean): string;
begin
  if B then Result := '是' else Result := '否';
end;

{ 记录历史接收端地址：去重置顶，最多保留 12 条（需求⑩） }
procedure AddHostHistory(const AHost: string);
var
  SL: TStringList;
  I: Integer;
  H: string;
begin
  H := Trim(AHost);
  if H = '' then Exit;
  SL := TStringList.Create;
  try
    SL.CaseSensitive := False;
    SL.Delimiter := '|';
    SL.StrictDelimiter := True;
    if GSettings.HostHistory <> '' then
      SL.DelimitedText := GSettings.HostHistory;
    for I := SL.Count - 1 downto 0 do
      if SameText(SL[I], H) then SL.Delete(I);
    SL.Insert(0, H);
    while SL.Count > MAX_HOST_HISTORY do SL.Delete(SL.Count - 1);
    GSettings.HostHistory := SL.DelimitedText;
  finally
    SL.Free;
  end;
end;
function MaxI64(const A, B: Int64): Int64;

begin
  if A > B then Result := A else Result := B;
end;

{ 目录枚举锁的惰性创建（与 GSendLock 同理，避免初始化顺序问题） }
function DirEnumLock: TCriticalSection;
begin
  if GDirEnumLock = nil then
    GDirEnumLock := TCriticalSection.Create;
  Result := GDirEnumLock;
end;

{ 递归收集（内部辅助：调用方已持有 DirEnumLock） }
procedure CollectFilesRecursive(const D: string; ARecursive: Boolean;
  var AOut: TArray<string>);
var
  Subs, Files: TArray<string>;
  S: string;
begin
  try
    Files := TDirectory.GetFiles(D);  // 无掩码重载：内部不做 MatchesMask
  except
    Files := nil;
  end;
  for S in Files do
  begin
    SetLength(AOut, Length(AOut) + 1);
    AOut[High(AOut)] := S;
  end;
  if ARecursive then
  begin
    try
      Subs := TDirectory.GetDirectories(D);
    except
      Subs := nil;
    end;
    for S in Subs do
      CollectFilesRecursive(S, True, AOut);
  end;
end;

{ 线程安全枚举：不带任何掩码参数（避开 System.Masks.TMask 的共享状态竞态），
  并全程加锁串行化。ARecursive 时递归收集所有子目录的文件。 }
function SafeGetFiles(const ADir: string; ARecursive: Boolean): TArray<string>;
begin
  SetLength(Result, 0);
  DirEnumLock.Enter;
  try
    CollectFilesRecursive(ADir, ARecursive, Result);
  finally
    DirEnumLock.Leave;
  end;
end;

function SafeGetDirs(const ADir: string): TArray<string>;
begin
  DirEnumLock.Enter;
  try
    try
      Result := TDirectory.GetDirectories(ADir);
    except
      Result := nil;
    end;
  finally
    DirEnumLock.Leave;
  end;
end;

initialization
  GSendLock;
  GRecvLock;
  GSessionLock := TCriticalSection.Create;   // 会话序号锁：必须在任何 NewSessionId 之前创建
  GDirEnumLock := TCriticalSection.Create;   // 目录枚举串行锁：规避 System.Masks 并发竞态
  RecvEntriesInit;                            // 接收条目容器：提前建好，避免首帧 nil 判断

finalization
  FreeAndNil(GDirEnumLock);
  FreeAndNil(GSessionLock);

end.
