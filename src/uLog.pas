unit uLog;

{ ******************************************************************************
  日志模块
  - 15 字段结构化日志记录（时间/级别/事件/文件/大小/SHA-256/加密/协议/会话/
    进度/结果/服务端路径/客户端路径/速度/详情）
  - 双通道输出：内存环形缓冲（供主窗体"运行日志"页签实时拉取，无锁竞争开销）
    + 按天分文件 CSV 落盘（logs\transfer_YYYYMMDD.csv，Excel 可直接打开）
  - 线程安全：LogWrite 可被任意工作线程（发送线程/Indy 服务线程）调用
  ****************************************************************************** }

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, uModels;

type
  TLogLevel = (llInfo, llWarn, llError);

  TLogRec = record
    Time: TDateTime;      // 时间
    Level: TLogLevel;     // 级别
    Seq: Int64;           // 单调递增序号（供界面增量刷新判定）
    Protocol: string;    // 协议：LANTCP / WEB-HTTP
    Event: string;       // 事件：HELLO/META/DATA/DONE/上传/下载…
    Result: string;      // 结果：成功/失败/跳过/…
    FileName: string;    // 文件/文件夹名
    Size: Int64;          // 大小（字节）
    Sha256: string;      // 整文件 SHA-256
    Encrypted: string;   // 加密传输状态：是/否
    SessionId: string;   // 会话 ID
    Progress: string;    // 进度：xx% (已传/总量)
    ServerPath: string;  // 服务端路径
    ClientPath: string;  // 客户端路径
    Speed: string;       // 速度文本
    Detail: string;      // 详情（错误信息等）
  end;

function LogLevelText(ALevel: TLogLevel): string;
procedure LogWrite(const R: TLogRec);
procedure LogSimple(const AEvent, AResult, ADetail: string;
  ALevel: TLogLevel = llInfo);
function LogCsvLine(const R: TLogRec): string;
function LogSnapshot(ACount: Integer): TArray<TLogRec>;
function LogSeq: Int64;   // 当前日志序号：数值变化即代表有新日志

implementation

uses
  System.IOUtils;

const
  LOG_RING = 400; // 内存环形缓冲条数

var
  Lock: TCriticalSection = nil;
  FRing: array[0..LOG_RING - 1] of TLogRec;
  FRingHead: Integer = 0;   // 下一个写入位置
  FRingCount: Integer = 0; // 有效条数
  LogFileDate: string = '';
  FSeq: Int64 = 0;          // 日志自增序号

function LogLevelText(ALevel: TLogLevel): string;
begin
  case ALevel of
    llInfo: Result := '信息';
    llWarn: Result := '警告';
  else
    Result := '错误';
  end;
end;

function CsvCell(const S: string): string;
begin
  Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"';
end;

function LogCsvLine(const R: TLogRec): string;
begin
  Result :=
    CsvCell(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', R.Time)) + ',' +
    CsvCell(LogLevelText(R.Level)) + ',' +
    CsvCell(R.Event) + ',' +
    CsvCell(R.FileName) + ',' +
    IntToStr(R.Size) + ',' +
    CsvCell(R.Sha256) + ',' +
    CsvCell(R.Encrypted) + ',' +
    CsvCell(R.Protocol) + ',' +
    CsvCell(R.SessionId) + ',' +
    CsvCell(R.Progress) + ',' +
    CsvCell(R.Result) + ',' +
    CsvCell(R.ServerPath) + ',' +
    CsvCell(R.ClientPath) + ',' +
    CsvCell(R.Speed) + ',' +
    CsvCell(R.Detail);
end;

procedure LogSimple(const AEvent, AResult, ADetail: string;
  ALevel: TLogLevel);
var
  R: TLogRec;
begin
  FillChar(R, SizeOf(R), 0);
  R.Time := Now;
  R.Level := ALevel;
  R.Protocol := 'LOCAL';
  R.Event := AEvent;
  R.Result := AResult;
  R.Detail := ADetail;
  LogWrite(R);
end;

procedure LogWrite(const R: TLogRec);
var
  DayStr, Path, Line: string;
  NeedHeader: Boolean;
  Sw: TStreamWriter;
  Rec: TLogRec;
begin
  Lock.Enter;
  try
    // 0) 打序号（界面凭此判断"是否有新日志"，无新日志时完全不刷新控件）
    Inc(FSeq);
    Rec := R;
    Rec.Seq := FSeq;

    // 1) 内存环
    FRing[FRingHead] := Rec;
    FRingHead := (FRingHead + 1) mod LOG_RING;
    if FRingCount < LOG_RING then Inc(FRingCount);

    // 2) 按天 CSV 落盘
    try
      DayStr := FormatDateTime('yyyymmdd', R.Time);
      if (LogFileDate <> DayStr) or (not TDirectory.Exists(GSettings.LogDir)) then
      begin
        ForceDirectories(GSettings.LogDir);
        LogFileDate := DayStr;
      end;
      Path := TPath.Combine(GSettings.LogDir, 'transfer_' + DayStr + '.csv');
      NeedHeader := not TFile.Exists(Path);
      Line := LogCsvLine(R);
      Sw := TStreamWriter.Create(Path, True, TEncoding.UTF8);
      try
        if NeedHeader then
          Sw.WriteLine('"时间","级别","事件","文件/文件夹名","大小(字节)","SHA-256",' +
            '"加密传输","协议","会话","进度","结果","服务端路径","客户端路径","速度","详情"');
        Sw.WriteLine(Line);
      finally
        Sw.Free;
      end;
    except
      // 日志落盘失败不影响传输主流程（内存环仍保留记录）
    end;
  finally
    Lock.Leave;
  end;
end;

function LogSnapshot(ACount: Integer): TArray<TLogRec>;
var
  N, I, Back: Integer;
begin
  Lock.Enter;
  try
    if ACount > FRingCount then ACount := FRingCount;
    SetLength(Result, ACount);
    N := 0;
    for I := 0 to ACount - 1 do
    begin
      Back := I; // I=0 为最新
      Result[N] := FRing[(FRingHead - 1 - Back + LOG_RING * 2) mod LOG_RING];
      Inc(N);
    end;
    SetLength(Result, N);
  finally
    Lock.Leave;
  end;
end;

function LogSeq: Int64;
begin
  Lock.Enter;
  try
    Result := FSeq;
  finally
    Lock.Leave;
  end;
end;

initialization
  Lock := TCriticalSection.Create;

finalization
  Lock.Free;

end.
