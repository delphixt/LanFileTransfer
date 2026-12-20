unit uAddTask;

{ 后台"添加到发送列表"工作线程
  - 目的：把递归枚举目录、取文件大小、去重等耗时操作从 UI 线程挪走，
    文件成千上万时界面仍然可拖动、可点击（不再整窗卡死）。
  - 线程只往共享模型 GSendItems 里追加条目（批量加锁，256 条/批），
    主窗体 TTimer 轮询到条目数变化后增量往树里挂节点。
  - 支持协作式取消：StopAddTask 置中止标志，线程在下一个条目边界退出。
  - 目录条目（IsDir）也会加入队列，因此"空文件夹"同样会被传输，
    接收端据此创建同名目录，保证两端目录结构完全一致。
}

interface

{ 把若干路径（文件或目录）加入发送队列。返回 False 表示无输入或已有任务在跑。 }
function StartAddPaths(const APaths: TArray<string>): Boolean;
function AddTaskRunning: Boolean;
procedure StopAddTask;
{ 取进度：已枚举条目数、已加入队列数、当前正在处理的相对路径 }
function AddTaskStat(out AAdded, AScanned: Integer; out ACurrent: string): Boolean;

implementation

uses
  System.Classes, System.SysUtils, System.IOUtils, System.SyncObjs,
  System.Generics.Collections, uModels, uLog;

const
  BATCH_SIZE = 256; // 批量入队条目数：兼顾加锁开销与 UI 可见进度

type
  TAddThread = class(TThread)
  private
    FPaths: TArray<string>;
    FSeen: TDictionary<string, Byte>; // 已存在/已入队的源路径（去重）
    FBatch: TList<TSendItem>;
    function Aborted: Boolean;
    procedure AddOne(const AFull, ARel: string; AIsDir: Boolean);
    procedure ScanDir(const ADir, ARel: string);
    procedure Flush;
  protected
    procedure Execute; override;
  public
    constructor Create(const APaths: TArray<string>);
    destructor Destroy; override;
  end;

var
  StatCS: TCriticalSection = nil;
  FRunning: Boolean = False;
  FAbort: Boolean = False;
  FScanned: Integer = 0;
  FAdded: Integer = 0;
  FAddedFiles: Integer = 0;
  FAddedDirs: Integer = 0;
  FCurrent: string = '';

function CS: TCriticalSection;
begin
  if StatCS = nil then StatCS := TCriticalSection.Create;
  Result := StatCS;
end;

function AddTaskRunning: Boolean;
begin
  CS.Enter;
  try
    Result := FRunning;
  finally
    CS.Leave;
  end;
end;

procedure StopAddTask;
begin
  CS.Enter;
  try
    FAbort := True;
  finally
    CS.Leave;
  end;
end;

function AddTaskStat(out AAdded, AScanned: Integer; out ACurrent: string): Boolean;
begin
  CS.Enter;
  try
    Result := FRunning;
    AAdded := FAdded;
    AScanned := FScanned;
    ACurrent := FCurrent;
  finally
    CS.Leave;
  end;
end;

{ ---------------- TAddThread ---------------- }

constructor TAddThread.Create(const APaths: TArray<string>);
begin
  FPaths := APaths;
  FSeen := TDictionary<string, Byte>.Create;
  FBatch := TList<TSendItem>.Create;
  FreeOnTerminate := True;
  inherited Create(False);
end;

destructor TAddThread.Destroy;
begin
  FBatch.Free;
  FSeen.Free;
  inherited;
end;

function TAddThread.Aborted: Boolean;
begin
  CS.Enter;
  try
    Result := FAbort;
  finally
    CS.Leave;
  end;
end;

procedure TAddThread.Flush;
var
  I: Integer;
  N: Integer;
begin
  if FBatch.Count = 0 then Exit;
  N := FBatch.Count;
  GSendLock.Enter;
  try
    for I := 0 to N - 1 do
      GSendItems.Add(FBatch[I]);
  finally
    GSendLock.Leave;
  end;
  FBatch.Clear;
  CS.Enter;
  try
    Inc(FAdded, N);
  finally
    CS.Leave;
  end;
end;

procedure TAddThread.AddOne(const AFull, ARel: string; AIsDir: Boolean);
var
  Key: string;
  It: TSendItem;
begin
  Key := LowerCase(AFull);
  if FSeen.ContainsKey(Key) then Exit;
  FSeen.Add(Key, 1);
  try
    It := TSendItem.Create(AFull, ARel, AIsDir);
  except
    Exit; // 文件已被删除 / 无读取权限：跳过，不中断整批添加
  end;
  FBatch.Add(It);
  CS.Enter;
  try
    Inc(FScanned);
    if AIsDir then Inc(FAddedDirs) else Inc(FAddedFiles);
    FCurrent := ARel;
  finally
    CS.Leave;
  end;
  if FBatch.Count >= BATCH_SIZE then Flush;
end;

procedure TAddThread.ScanDir(const ADir, ARel: string);
var
  Dirs, Files: TArray<string>;
  D, F: string;
begin
  if Aborted then Exit;
  // 目录本身作为条目入队（空目录也会被传输，接收端据此建同名目录）
  AddOne(ADir, ARel, True);
  Dirs := SafeGetDirs(ADir); // 线程安全枚举（规避 System.Masks 并发竞态）
  for D in Dirs do
  begin
    if Aborted then Exit;
    ScanDir(D, TPath.Combine(ARel, TPath.GetFileName(D)));
  end;
  Files := SafeGetFiles(ADir, False); // 无掩码 + 串行化
  for F in Files do
  begin
    if Aborted then Exit;
    AddOne(F, TPath.Combine(ARel, TPath.GetFileName(F)), False);
  end;
end;

procedure TAddThread.Execute;
var
  S: string;
  It: TSendItem;
  T0: Cardinal;
  Files, Dirs, Added: Integer;
begin
  T0 := GetTickCount;
  try
    // 现有队列快照 → 去重集合（UI 线程可能同时在读，故加锁）
    GSendLock.Enter;
    try
      for It in GSendItems do
        FSeen.AddOrSetValue(LowerCase(It.SourcePath), 1);
    finally
      GSendLock.Leave;
    end;

    try
      for S in FPaths do
      begin
        if Aborted then Break;
        if System.SysUtils.DirectoryExists(S) then
          ScanDir(S, TPath.GetFileName(ExcludeTrailingPathDelimiter(S)))
        else if TFile.Exists(S) then
          AddOne(S, TPath.GetFileName(S), False);
      end;
    finally
      Flush; // 收尾批次（中止时也不丢已枚举的条目）
    end;

    CS.Enter;
    try
      Files := FAddedFiles;
      Dirs := FAddedDirs;
      Added := FAdded;
      FCurrent := '';
    finally
      CS.Leave;
    end;
    LogSimple('QUEUE', '添加完成',
      Format('新增 %d 项（文件 %d，目录 %d），用时 %.2f 秒',
      [Added, Files, Dirs, (GetTickCount - T0) / 1000]));
  finally
    CS.Enter;
    try
      FRunning := False;
    finally
      CS.Leave;
    end;
  end;
end;

function StartAddPaths(const APaths: TArray<string>): Boolean;
begin
  Result := False;
  if Length(APaths) = 0 then Exit;
  CS.Enter;
  try
    if FRunning then Exit;
    FRunning := True;
    FAbort := False;
    FScanned := 0;
    FAdded := 0;
    FAddedFiles := 0;
    FAddedDirs := 0;
    FCurrent := '';
  finally
    CS.Leave;
  end;
  LogSimple('QUEUE', '开始添加',
    Format('路径 %d 个，后台线程枚举（界面不阻塞）', [Length(APaths)]));
  TAddThread.Create(APaths);
  Result := True;
end;

end.