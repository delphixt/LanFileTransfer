unit uReceiver;

{ 接收端核心逻辑（线程模型：Indy TIdTCPServer 每连接一线程，阻塞式）
  由主窗体的 TIdTCPServer（设计期组件）OnExecute 事件调用 HandleSession。
  支持断点续传（.lfpart 临时文件 + 偏移协商）、AES-GCM 解密、SHA-256 终验。

  帧头(TJSONObject)所有权约定：每次 ReadFrame 返回的 Header 由当前
  循环层的 try..finally 精确释放一次，不做跨层传递。
}

interface

uses
  System.SysUtils, System.Classes, System.Math, System.JSON, System.IOUtils, System.SyncObjs,
  System.Hash,
  IdContext, IdIOHandler, IdException, uProtocol, uModels, uCrypto, uLog;

procedure HandleSession(AContext: TIdContext);
function SessionOf(AContext: TIdContext): TRecvSession;

implementation

const
  PART_DIR = '.lfpart';          // 接收暂存目录（位于保存目录下）
  MAX_RECV_SESSIONS = 200;       // 接收记录上限（完成后不自动移除，仅做上限保护）
  // 64MB 以下边收边算哈希；以上不重复计算，DONE 时读盘做一次完整校验，
  // 既降低接收时 CPU 开销，也能给发送端/界面提供真实的校验进度。
  HASH_IN_MEMORY_LIMIT = 64 * 1024 * 1024;

var
  // 序列化终验/落盘，避免发送端重连时新旧会话同时操作同一 .part。
  GRecvFinalLock: TCriticalSection;
  GLastNonProtoReport: Cardinal = 0; // V0.8.4：非本协议流量汇总日志节流

{ V0.8.4：判断 ReadFrame 的"帧长度非法"是否实为文本协议（HTTP 代理等）误连。
  本协议帧长度上限 64MB（$04000000），大端首字节 <= $04；首字节为可打印 ASCII
  或 CR/LF 时，读到的其实是 "CONN"/"GET "/"HTTP" 等文本，非本客户端连接。 }
function IsTextProtocolProbe(const AMsg: string): Boolean;
var
  P: Integer;
  V: Int64;
  First: Byte;
begin
  Result := False;
  P := Pos('帧长度非法: ', AMsg);
  if P < 1 then Exit;
  V := StrToInt64Def(Trim(Copy(AMsg, P + Length('帧长度非法: '), MaxInt)), -1);
  if (V < 0) or (V > High(Cardinal)) then Exit;
  First := Byte(Cardinal(V) shr 24);
  Result := ((First >= $20) and (First <= $7E)) or (First = $0D) or (First = $0A);
end;

function SessionOf(AContext: TIdContext): TRecvSession;
begin
  if (AContext.Data <> nil) and (TObject(AContext.Data) is TRecvSession) then
    Result := TRecvSession(AContext.Data)
  else
    Result := nil;
end;

procedure SessionLog(ASess: TRecvSession; const AEvent, AResult, AFile: string;
  ASize: Int64; const ASha: string; AEnc: Boolean; const AProgress,
  ASrvPath, AClientPath, ASpeed, ADetail: string; ALevel: TLogLevel = llInfo);
var
  R: TLogRec;
begin
  FillChar(R, SizeOf(R), 0);
  R.Time := Now;
  R.Level := ALevel;
  R.Protocol := 'LANTCP';
  R.Event := AEvent;
  R.Result := AResult;
  R.FileName := AFile;
  R.Size := ASize;
  R.Sha256 := ASha;
  R.Encrypted := BoolToCn(AEnc);
  if ASess <> nil then R.SessionId := ASess.SessionId;
  R.Progress := AProgress;
  R.ServerPath := ASrvPath;
  R.ClientPath := AClientPath;
  R.Speed := ASpeed;
  R.Detail := ADetail;
  LogWrite(R);
end;

{ 需求：接收完成后不再自动移除记录（便于回看），只做上限保护：
  超过 MAX_RECV_SESSIONS 条时，从最早的"已结束"会话开始淘汰 }
procedure PruneSessions;
var
  I, K: Integer;
begin
  GRecvLock.Enter;
  try
    while GRecvSessions.Count > MAX_RECV_SESSIONS do
    begin
      I := -1;
      for K := 0 to GRecvSessions.Count - 1 do
        if not GRecvSessions[K].Active then
        begin
          I := K;
          Break;
        end;
      if I < 0 then Break; // 全在传输中，暂不淘汰
      GRecvSessions.Delete(I);
    end;
  finally
    GRecvLock.Leave;
  end;
end;

function PartFileSize(const APartFile: string): Int64;
begin
  if TFile.Exists(APartFile) then
    Result := TFile.GetSize(APartFile)
  else
    Result := 0;
end;

{ 对端提供的文件 ID 只允许字母数字与 -_，防止借 ID 拼出越界路径 }
function SafeId(const AId: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(AId) do
  begin
    C := AId[I];
    if CharInSet(C, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Result := Result + C;
    if Length(Result) >= 64 then Break;
  end;
  if Result = '' then
    Result := 'nodid';
end;

procedure SendErr(const IO: TIdIOHandler; const AMsg: string);
{ 出错时先把原因回给发送端，避免发送端只看到"连接被关闭"而无从判断 }
var
  Hdr: TJSONObject;
begin
  try
    Hdr := JsonNew;
    try
      JsonPutStr(Hdr, 'cmd', CMD_ERROR);
      JsonPutStr(Hdr, 'msg', AMsg);
      WriteCtrlFrame(IO, Hdr);
    finally
      Hdr.Free;
    end;
  except
  end;
end;

procedure SendVerifyProgress(const IO: TIdIOHandler; Sess: TRecvSession;
  const AId: string; ADone, ATotal: Int64);
var
  VPct: Integer;
  Hdr: TJSONObject;
begin
  if ATotal > 0 then
    VPct := Round(ADone * 100.0 / ATotal)
  else
    VPct := 100;
  if VPct < 0 then VPct := 0;
  if VPct > 100 then VPct := 100;
  GRecvLock.Enter;
  try
    Sess.VerifyDone := ADone;
    Sess.VerifyPct := VPct;
    Sess.LastUpdate := Now;
  finally
    GRecvLock.Leave;
  end;
  // 老版本发送端不认识 VERIFY 帧；没有 task 字段时不发，保持兼容。
  if not Sess.SupportsVerify then Exit;
  Hdr := JsonNew;
  try
    JsonPutStr(Hdr, 'cmd', CMD_VERIFY);
    JsonPutStr(Hdr, 'id', AId);
    JsonPutInt(Hdr, 'done', ADone);
    JsonPutInt(Hdr, 'total', ATotal);
    JsonPutInt(Hdr, 'pct', VPct);
    WriteCtrlFrame(IO, Hdr);
  finally
    Hdr.Free;
  end;
end;

procedure HandleSession(AContext: TIdContext);
var
  Sess: TRecvSession;
  IO: TIdIOHandler;
  PeerIP: string;
  Key: TAesGcmKey;
  Frame, DFrame: TRecvFrame;
  Hdr: TJSONObject;
  Encrypted: Boolean;
  Salt: TBytes;
  PartFile, FinalFile, RelPath, FId, SrcPath, DoneSrc, DoneSpeed: string;
  Offset, WritePos: Int64;
  FS: TFileStream;
  TotalSize: Int64;
  Sha256Meta: string;
  ChunkSize: Integer;
  NonceBase: TBytes;
  Plain: TBytes;
  Pct, LastPctLog: Double;
  ErrMsg, FinalSha: string;
  IsDir: Boolean;
  SpeedTicks: Cardinal;
  SpeedBytes: Int64;
  SpeedElapsed: Double;
  { V0.3：PLAN 全量清单 / 增量 SHA-256 / 限速 }
  Hash: THashSHA2;
  HashValid: Boolean;
  PlanArr: TJSONArray;
  PlanObj: TJSONObject;
  PI, PJ: Integer;
  J: Integer;
  PlanRel: string;
  PlanSize: Int64;
  PlanDir: Boolean;
  PlanNew: Boolean;
  ThrottleTicks: Cardinal;
  ThrottleBytes: Int64;
  ThrottleWait: Integer;
  VerifyProc: THashProgressProc;
  { V0.8.3：失败空会话去重合并用 }
  Dup, Other: TRecvSession;
  MarkRemove: Boolean;
  { V0.8.5：只有确认是本协议的合法 HELLO 后，才把会话暴露给界面列表 }
  InList: Boolean;
begin
  Key := nil;
  FS := nil;
  InList := False;
  ThrottleTicks := 0;
  ThrottleBytes := 0;
  Encrypted := False;
  PeerIP := AContext.Binding.PeerIP;
  PruneSessions;

  Sess := TRecvSession.Create;
  Sess.Peer := PeerIP;
  Sess.SessionId := NewSessionId;
  Sess.Active := True;
  Sess.LastUpdate := Now;
  Sess.StartedAt := Now;
  AContext.Data := Sess;

  IO := AContext.Connection.IOHandler;
  try
    try
      // ---------- HELLO ----------
      // V0.8.5：首帧超时从 30s 降到 10s，避免非本协议连接长期占用服务线程
      Frame := ReadFrame(IO, 10000);
      try
        if Frame.Cmd <> CMD_HELLO then
          raise EProtocolError.CreateFmt('期望 HELLO，收到 %s', [Frame.Cmd]);
        PeerIP := JsonStr(Frame.Header, 'name', PeerIP);
        Encrypted := JsonBool(Frame.Header, 'enc', False);
        Sess.SessionId := JsonStr(Frame.Header, 'session', Sess.SessionId);
        Sess.TaskId := JsonStr(Frame.Header, 'task', '');
        // 只有发送端显式声明 verify=true 才回 VERIFY；仅靠 task 推断会把
        // "会带 task、但还没实现 VERIFY"的旧版本误判为支持，发过去反而让对方
        // 以"期望 DONE_ACK，收到 VERIFY"失败并触发重连。
        Sess.SupportsVerify := JsonBool(Frame.Header, 'verify', False);
        if Sess.TaskId = '' then
          Sess.TaskId := Sess.SessionId + '|' + PeerIP; // 老版本对端没有 task 字段
        Sess.Encrypted := Encrypted;
        SrcPath := '';

        { V0.8.5：首帧已确认为本协议 HELLO，且 Peer 已更正为对端机器名，
          此时才加入会话列表。本机其他程序打入的 HTTP 代理连接（127.0.0.1）
          永远到不了这里，因此界面不会再闪现 127.0.0.1 空会话，日志也无风暴。 }
        GRecvLock.Enter;
        try
          GRecvSessions.Add(Sess);
          InList := True;
        finally
          GRecvLock.Leave;
        end;

        // V0.4：同一发送任务重连时，旧连接对象标记为"已中断（可续传）"，
        // 不再参与总进度聚合，也不删除——历史记录仍保留，避免"删会话"与
        // "保留传输历史"相互矛盾。旧线程真正退出时会自行 Active=False。
        GRecvLock.Enter;
        try
          for J := 0 to GRecvSessions.Count - 1 do
            if (GRecvSessions[J] <> Sess) and GRecvSessions[J].Active and
               SameText(GRecvSessions[J].TaskId, Sess.TaskId) then
            begin
              GRecvSessions[J].Active := False;
              GRecvSessions[J].Interrupted := True;
              GRecvSessions[J].FinishedAt := Now;
              GRecvSessions[J].LastError := '被同一任务的新连接接管（可续传，历史记录保留）';
            end;
        finally
          GRecvLock.Leave;
        end;

        SessionLog(Sess, 'HELLO', '接收握手', '', 0, '', Encrypted,
          '', '', '', '',
          Format('对端=%s 版本=%s 加密=%s',
          [PeerIP, JsonStr(Frame.Header, 'ver', '?'), BoolToCn(Encrypted)]));

        { V0.8.4：加密策略双向一致性校验。此前接收端只信 HELLO 帧的 enc 字段，
          本机设置页未勾选"默认启用加密传输"时仍按对端要求派生密钥解密，
          造成"发送端加密、接收端未加密却仍能传输"的安全旁路。 }
        if Encrypted <> GSettings.EnableCrypto then
        begin
          if Encrypted then
            ErrMsg := '接收端未启用加密传输，拒绝加密连接（请在设置页勾选加密）'
          else
            ErrMsg := '接收端已启用加密传输，拒绝明文连接（请发送端启用加密）';
          Hdr := JsonNew;
          JsonPutStr(Hdr, 'cmd', CMD_ERROR);
          JsonPutStr(Hdr, 'code', REJECT_CONFIG);
          JsonPutStr(Hdr, 'msg', ErrMsg);
          WriteCtrlFrame(IO, Hdr);
          Hdr.Free;
          Sess.LastError := ErrMsg;
          Sess.FailedCount := 1;
          SessionLog(Sess, 'HELLO', '失败', '', 0, '', Encrypted, '', '', '',
            '', ErrMsg, llError);
          AContext.Connection.Disconnect;
          Exit;
        end;

        // 密码校验（对端提供 pwdhash 时）
        if JsonStr(Frame.Header, 'pwdhash', '') <> '' then
        begin
          if not SameText(JsonStr(Frame.Header, 'pwdhash'),
             Sha256HexOfPassword(GSettings.Password)) then
          begin
            Hdr := JsonNew;
            JsonPutStr(Hdr, 'cmd', CMD_ERROR);
            JsonPutStr(Hdr, 'code', REJECT_CONFIG);
            JsonPutStr(Hdr, 'msg', '密码校验失败：两端密码不一致');
            WriteCtrlFrame(IO, Hdr);
            Hdr.Free;
            { V0.8.3：记录明确失败原因，供 finally 决定是否保留"失败摘要"会话 }
            Sess.LastError := '密码校验失败：两端密码不一致';
            Sess.FailedCount := 1;
            SessionLog(Sess, 'HELLO', '失败', '', 0, '', Encrypted, '', '', '',
              '', '密码校验失败', llError);
            AContext.Connection.Disconnect;
            Exit;
          end;
        end;
      finally
        Frame.Header.Free;
      end;

      // 加密传输但未设置密码 → 直接拒绝（否则派生密钥会失败）
      if Encrypted and (GSettings.Password = '') then
      begin
        Hdr := JsonNew;
        JsonPutStr(Hdr, 'cmd', CMD_ERROR);
        JsonPutStr(Hdr, 'code', REJECT_CONFIG);
        JsonPutStr(Hdr, 'msg', '接收端未设置传输密码，无法加密传输');
        WriteCtrlFrame(IO, Hdr);
        Hdr.Free;
        { V0.8.3：记录明确失败原因，供 finally 决定是否保留"失败摘要"会话 }
        Sess.LastError := '接收端未设置传输密码，无法加密传输';
        Sess.FailedCount := 1;
        SessionLog(Sess, 'HELLO', '失败', '', 0, '', Encrypted, '', '', '',
          '', '接收端未设置传输密码', llError);
        AContext.Connection.Disconnect;
        Exit;
      end;

      Salt := CryptoRandomBytes(CNG_SALT_LEN);
      Hdr := JsonNew;
      JsonPutStr(Hdr, 'cmd', CMD_HELLO_ACK);
      JsonPutBool(Hdr, 'ok', True);
      JsonPutStr(Hdr, 'salt', Base64FromBytes(Salt));
      JsonPutStr(Hdr, 'server', LocalHostName);
      JsonPutStr(Hdr, 'savedir', GSettings.SaveDir); // 供发送端日志记录服务端路径
      WriteCtrlFrame(IO, Hdr);
      Hdr.Free;

      if Encrypted then
      begin
        Key := TAesGcmKey.CreateFromPassword(GSettings.Password, Salt);
        SessionLog(Sess, 'SECURITY', '密钥就绪', '', 0, '', True, '', '', '',
          '', 'AES-256-GCM 会话密钥已派生（PBKDF2-SHA256，迭代10000）');
      end;

      // ---------- 命令循环 ----------
      while True do
      begin
        Frame := ReadFrame(IO, 300000);
        try
          if Frame.Cmd = CMD_BYE then
          begin
            SessionLog(Sess, 'BYE', '会话结束', Sess.CurrentFile, Sess.TotalBytes,
              '', Encrypted, '', '', '', '', '对端正常结束');
            Break;
          end;

          if Frame.Cmd = CMD_ERROR then
            raise EProtocolError.Create('对端报告错误: ' + JsonStr(Frame.Header, 'msg'));

          // ---------- PLAN：整批文件清单（V0.3） ----------
          // 接收端在收到任何数据前就知道全部条目，从而显示"与发送端一致"的完整目录树，
          // 也让总进度从一开始就是真实分母（不会一上来就 100%）。
          if Frame.Cmd = CMD_PLAN then
          begin
            PlanArr := Frame.Header.GetValue<TJSONArray>('items');
            if PlanArr <> nil then
            begin
              for PI := 0 to PlanArr.Count - 1 do
              begin
                if not (PlanArr[PI] is TJSONObject) then Continue;
                PlanObj := TJSONObject(PlanArr[PI]);
                PlanRel := SafeFileName(JsonStr(PlanObj, 'relpath'));
                if PlanRel = '' then Continue;
                PlanSize := JsonInt(PlanObj, 'size', 0);
                PlanDir := JsonBool(PlanObj, 'dir', False);
                PlanNew := not Sess.HasPlan;
                RecvEntryBegin(Sess.SessionId, PlanRel, PlanDir,
                  IfThen(PlanDir, Int64(0), PlanSize));
                if PlanDir then
                  RecvEntrySetState(Sess.SessionId, PlanRel, istPending, 0);
                if PlanNew then
                begin
                  if not PlanDir then
                  begin
                    Inc(Sess.GrandTotal, PlanSize);
                    // 只统计「文件」条数；目录只建结构，不参与 3/3、4/5 这类完成计数。
                    Inc(Sess.ItemCount);
                  end;
                end;
              end;
              Sess.HasPlan := True;
              Sess.LastUpdate := Now;
              SessionLog(Sess, 'PLAN', '批次清单', '', 0, '', Encrypted, '',
                '', '', '', Format('已登记 %d 个条目，接收端将按发送端结构显示完整目录树',
                [PlanArr.Count]));
              Hdr := JsonNew;
              JsonPutStr(Hdr, 'cmd', CMD_PLAN_ACK);
              JsonPutInt(Hdr, 'count', PlanArr.Count);
              WriteCtrlFrame(IO, Hdr);
              Hdr.Free;
            end;
            Continue;
          end;

          if Frame.Cmd <> CMD_META then
            Continue; // 其它控制帧忽略

          // ---------- META：新文件 ----------
          FId := SafeId(JsonStr(Frame.Header, 'id'));
          RelPath := SafeFileName(JsonStr(Frame.Header, 'relpath'));
          TotalSize := JsonInt(Frame.Header, 'size', -1);
          Sha256Meta := LowerCase(JsonStr(Frame.Header, 'sha256'));
          ChunkSize := Integer(JsonInt(Frame.Header, 'chunk', GSettings.ChunkSize));
          NonceBase := BytesFromBase64(JsonStr(Frame.Header, 'nonce'));
          SrcPath := JsonStr(Frame.Header, 'src');
          IsDir := JsonBool(Frame.Header, 'dir', False);
        finally
          Frame.Header.Free;
        end;

        // —— 以下操作不再持有 META 帧头，使用局部变量 ——
        // 目录条目：不发数据，直接建同名目录并回 ACK（含空文件夹）
        if IsDir then
        begin
          if RelPath = '' then
          begin
            SendErr(IO, 'META 非法：目录相对路径为空');
            raise EProtocolError.Create('META 非法：目录相对路径为空');
          end;
          FinalFile := TPath.Combine(GSettings.SaveDir, RelPath);
          // V0.4：目标同目录下已有"同名文件"时，Windows 不允许再建同名目录。
          // 不删除对方文件、不覆盖，只让这一条目录任务失败并给出明确原因，
          // 其余条目继续传输（发送端收到 ok=false 后把该目录节点标为失败）。
          if TFile.Exists(FinalFile) then
          begin
            Sess.CurrentFile := RelPath;
            Sess.LastUpdate := Now;
            RecvEntryBegin(Sess.SessionId, RelPath, True, 0);
            RecvEntrySetState(Sess.SessionId, RelPath, istFailed, 0);
            SessionLog(Sess, 'MKDIR', '失败', RelPath, 0, '', Encrypted, '',
              FinalFile, SrcPath, '', '目标同目录下存在同名文件，无法创建同名文件夹（已跳过，不覆盖）',
              llError);
            Hdr := JsonNew;
            JsonPutStr(Hdr, 'cmd', CMD_META_ACK);
            JsonPutBool(Hdr, 'ok', False);
            JsonPutStr(Hdr, 'err', '目标同目录下存在同名文件，无法创建同名文件夹');
            WriteCtrlFrame(IO, Hdr);
            Hdr.Free;
            Continue;
          end;
          ForceDirectories(FinalFile);
          Hdr := JsonNew;
          JsonPutStr(Hdr, 'cmd', CMD_META_ACK);
          JsonPutBool(Hdr, 'ok', True);
          JsonPutInt(Hdr, 'offset', 0);
          JsonPutBool(Hdr, 'dir', True);
          WriteCtrlFrame(IO, Hdr);
          Hdr.Free;
          Sess.CurrentFile := RelPath;
          Sess.TotalBytes := 0;
          Sess.DoneBytes := 0;
          Sess.LastUpdate := Now;
          // 目录不是文件，不计入文件完成数；目录完成状态仍写入目录树。
          RecvEntryBegin(Sess.SessionId, RelPath, True, 0);
          RecvEntrySetState(Sess.SessionId, RelPath, istDone, 0);
          SessionLog(Sess, 'MKDIR', '建立目录', RelPath, 0, '', Encrypted, '',
            FinalFile, SrcPath, '', '接收端目录已创建');
          Continue; // 目录无需后续 DATA/DONE
        end;
        if (RelPath = '') or (TotalSize < 0) then
        begin
          SendErr(IO, 'META 非法：相对路径为空或文件大小非法');
          raise EProtocolError.Create('META 非法：相对路径为空或文件大小非法');
        end;
        if Encrypted and (Length(NonceBase) < 4) then
        begin
          SendErr(IO, 'META 非法：缺少 nonce 基址');
          raise EProtocolError.Create('META 非法：缺少 nonce 基址');
        end;

        Sess.CurrentFile := RelPath;
        Sess.TotalBytes := TotalSize;
        Sess.DoneBytes := 0;
        Sess.SpeedBps := 0;
        if not Sess.HasPlan then
        begin
          Inc(Sess.GrandTotal, TotalSize);
          Inc(Sess.ItemCount);
        end;
        RecvEntryBegin(Sess.SessionId, RelPath, False, TotalSize);
        RecvEntrySetState(Sess.SessionId, RelPath, istSending, 0);
        SpeedTicks := 0;
        SpeedBytes := 0;

        FinalFile := TPath.Combine(GSettings.SaveDir, RelPath);
        // V0.4：目标同目录下已有"同名文件夹"时，不能把文件写到该路径。
        // 明确失败并保留原文件夹，不删除、不覆盖。
        if TDirectory.Exists(FinalFile) then
        begin
          Inc(Sess.FailedCount);
          RecvEntryBegin(Sess.SessionId, RelPath, False, TotalSize);
          RecvEntrySetState(Sess.SessionId, RelPath, istFailed, 0);
          SessionLog(Sess, 'META', '失败', RelPath, TotalSize, Sha256Meta,
            Encrypted, '0.0%', FinalFile, SrcPath, '',
            '目标同目录下存在同名文件夹，无法写入同名文件（已跳过，不覆盖）', llError);
          Hdr := JsonNew;
          JsonPutStr(Hdr, 'cmd', CMD_META_ACK);
          JsonPutBool(Hdr, 'ok', False);
          JsonPutStr(Hdr, 'err', '目标同目录下存在同名文件夹，无法写入同名文件');
          WriteCtrlFrame(IO, Hdr);
          Hdr.Free;
          Continue;
        end;
        PartFile := TPath.Combine(TPath.Combine(GSettings.SaveDir, PART_DIR),
          FId + '.part');

        // 断点续传：偏移 = .part 已存在大小；若最终文件已完成则直接跳过
        Offset := PartFileSize(PartFile);
        if (Offset > TotalSize) then
        begin
          // 暂存文件比目标还大，说明是不同内容残留，无法续传 → 重来
          TFile.Delete(PartFile);
          Offset := 0;
        end;
        // V0.3：这里不再对已存在的整文件做 SHA-256（13GB 要算 2 分钟，
        // 发送端等 META_ACK 会超时）。只按"大小相同"判定已完成，
        // 真正的完整性由后面 DONE 阶段的终验负责。
        if (Offset = 0) and TFile.Exists(FinalFile) and
           (TFile.GetSize(FinalFile) = TotalSize) then
        begin
          Offset := TotalSize;
          SessionLog(Sess, 'META', '已存在同尺寸文件', RelPath, TotalSize, Sha256Meta,
            Encrypted, '100.0%', FinalFile, SrcPath, '',
            '按大小判定已完整，跳过数据重传，等待 SHA-256 终验');
        end;

        Hdr := JsonNew;
        JsonPutStr(Hdr, 'cmd', CMD_META_ACK);
        JsonPutBool(Hdr, 'ok', True);
        JsonPutInt(Hdr, 'offset', Offset);
        WriteCtrlFrame(IO, Hdr);
        Hdr.Free;

        SessionLog(Sess, 'META', '开始接收', RelPath, TotalSize, Sha256Meta,
          Encrypted, Format('%.1f%%', [Offset * 100.0 / MaxI64(1, TotalSize)]),
          FinalFile, SrcPath, '', Format('续传偏移=%d 分块=%d', [Offset, ChunkSize]));

        Inc(Sess.GrandDone, Offset);
        if FS <> nil then FS.Free;
        FS := nil;
        HashValid := False;
        if Offset < TotalSize then
        begin
          if Offset > 0 then
            FS := TFileStream.Create(PartFile, fmOpenWrite or fmShareDenyWrite)
          else
          begin
            ForceDirectories(TPath.GetDirectoryName(PartFile));
            FS := TFileStream.Create(PartFile, fmCreate or fmShareDenyWrite);
            // 小文件边收边算 SHA-256；大文件在 DONE 时读盘校验，避免重复哈希。
            if TotalSize <= HASH_IN_MEMORY_LIMIT then
            begin
              Hash := THashSHA2.Create(THashSHA2.TSHA2Version.SHA256);
              HashValid := True;
            end;
          end;
          FS.Seek(Offset, soBeginning);
        end
        else
        begin
          // 已收满（同长度 .part 或已存在的完成文件）：只等 DONE 帧做终验
          Sess.DoneBytes := TotalSize;
          RecvEntrySetState(Sess.SessionId, RelPath, istSending, TotalSize);
        end;
        WritePos := Offset;
        LastPctLog := -1;

        // ---------- 数据块循环（直到 DONE） ----------
        while True do
        begin
          DFrame := ReadFrame(IO, 600000);
          try
            if DFrame.Cmd = CMD_DONE then
            begin
              DoneSrc := JsonStr(DFrame.Header, 'src');
              DoneSpeed := JsonStr(DFrame.Header, 'speed');
              // V0.4：发送端改为边发边算 SHA-256，META 里的 sha 可能为空；
              // 终验以 DONE 帧携带的最终哈希为准（兼容旧发送端 META 带哈希）。
              if JsonStr(DFrame.Header, 'sha256', '') <> '' then
                Sha256Meta := LowerCase(JsonStr(DFrame.Header, 'sha256'));
              Break;
            end;
            if (DFrame.Cmd = CMD_BYE) or (DFrame.Cmd = CMD_ERROR) then
              raise EProtocolError.Create('对端中途退出: ' +
                JsonStr(DFrame.Header, 'msg'));
            if (DFrame.Kind <> fkData) or (DFrame.Cmd <> CMD_DATA) then
              Continue; // 其它控制帧忽略

            Offset := JsonInt(DFrame.Header, 'start', -1);
            if Offset <> WritePos then
            begin
              ErrMsg := Format('数据块偏移不连续（期望 %d，收到 %d）',
                [WritePos, Offset]);
              SendErr(IO, ErrMsg);
              raise EProtocolError.Create(ErrMsg);
            end;

            if Encrypted then
            begin
              if (Key = nil) or not Key.DecryptChunk(DFrame.Payload, UInt64(Offset),
                 NonceBase, Plain) then
              begin
                ErrMsg := Format('块解密认证失败(块起始偏移=%d)', [Offset]);
                Hdr := JsonNew;
                JsonPutStr(Hdr, 'cmd', CMD_ERROR);
                JsonPutStr(Hdr, 'msg', ErrMsg);
                WriteCtrlFrame(IO, Hdr);
                Hdr.Free;
                raise EProtocolError.Create(ErrMsg);
              end;
            end
            else
              Plain := DFrame.Payload;

            if not SameText(Crc32Hex(Plain), JsonStr(DFrame.Header, 'crc')) then
            begin
              ErrMsg := Format('块校验失败(块起始偏移=%d)', [Offset]);
              Hdr := JsonNew;
              JsonPutStr(Hdr, 'cmd', CMD_ERROR);
              JsonPutStr(Hdr, 'msg', ErrMsg);
              WriteCtrlFrame(IO, Hdr);
              Hdr.Free;
              raise EProtocolError.Create(ErrMsg);
            end;

            // 顺序写入（TCP 保证按序到达）
            if Length(Plain) > 0 then
            begin
              if FS = nil then
                raise EProtocolError.Create('收到数据块但暂存文件未打开');
              FS.Write(Plain[0], Length(Plain));
              if HashValid then
                Hash.Update(Plain, Length(Plain));
            end;
            Inc(WritePos, Length(Plain));
            Inc(Sess.DoneBytes, Length(Plain));
            Inc(Sess.GrandDone, Length(Plain));
            // 数据字节已经收满、但 DONE/落盘尚未完成：先切到「校验中」，
            // 不要继续显示「接收中」或提前显示「完成」。真实哈希可能立刻完成，
            // 也可能在断点续传路径下持续数十秒，UI 必须能区分这两个阶段。
            if (WritePos >= TotalSize) and (not Sess.Verifying) then
            begin
              Sess.Verifying := True;
              Sess.VerifyDone := 0;
              Sess.VerifyPct := 0;
              RecvEntrySetState(Sess.SessionId, RelPath, istVerifying, TotalSize);
            end;
            Sess.LastUpdate := Now;
            // 速度采样（300ms 窗口），供接收列表"速度"列与状态栏使用
            if SpeedTicks = 0 then
            begin
              SpeedTicks := TThread.GetTickCount;
              SpeedBytes := Sess.DoneBytes;
            end
            else if TThread.GetTickCount - SpeedTicks >= 300 then
            begin
              SpeedElapsed := (TThread.GetTickCount - SpeedTicks) / 1000.0;
              if SpeedElapsed > 0 then
                Sess.SpeedBps := (Sess.DoneBytes - SpeedBytes) / SpeedElapsed;
              SpeedTicks := TThread.GetTickCount;
              SpeedBytes := Sess.DoneBytes;
            end;
            // 接收限速（GSettings.RecvLimitKB=0 表示不限速）
            if GSettings.RecvLimitKB > 0 then
            begin
              if ThrottleTicks = 0 then
              begin
                ThrottleTicks := TThread.GetTickCount;
                ThrottleBytes := 0;
              end;
              Inc(ThrottleBytes, Length(Plain));
              if ThrottleBytes >= Int64(GSettings.RecvLimitKB) * 1024 div 5 then
              begin
                ThrottleWait := Round(ThrottleBytes * 1000.0 /
                  (GSettings.RecvLimitKB * 1024.0));
                if ThrottleWait > 0 then Sleep(ThrottleWait);
                ThrottleTicks := TThread.GetTickCount;
                ThrottleBytes := 0;
              end;
            end;
            RecvEntrySetState(Sess.SessionId, RelPath, istSending, Sess.DoneBytes);

            Pct := Sess.DoneBytes * 100.0 / MaxI64(1, Sess.TotalBytes);
            if (Pct - LastPctLog) >= 10.0 then // 每 10% 一条日志
            begin
              LastPctLog := Pct;
              SessionLog(Sess, 'DATA', '进行中', Sess.CurrentFile,
                Sess.TotalBytes, '', Encrypted, Format('%.1f%%', [Pct]),
                FinalFile, SrcPath, '', Format('已接收=%d', [Sess.DoneBytes]));
            end;
          finally
            DFrame.Header.Free;
          end;
        end; // 数据块循环

        if FS <> nil then
        begin
          FS.Free;
          FS := nil;
        end;

        // ---------- DONE：终验与落盘（V0.3） ----------
        // 校验对象：本次实际写满的 .part；若没有 .part（对端已有同长度文件），
        // 则校验已存在的最终文件。完整性不再"跳过"。
        Sess.Verifying := True;
        Sess.VerifyDone := 0;
        Sess.VerifyPct := 0;
        Sess.LastUpdate := Now;
        RecvEntrySetState(Sess.SessionId, RelPath, istVerifying, TotalSize);
        SessionLog(Sess, 'DONE', '校验中', RelPath, TotalSize, Sha256Meta,
          Encrypted, '100.0%', FinalFile, DoneSrc, DoneSpeed,
          '正在计算 SHA-256（界面与发送端会显示实时校验百分比）');

        ErrMsg := '';
        FinalSha := '';
        // 同一时刻只允许一个会话做「终验 + 落盘」：大文件读盘校验可能持续几分钟，
        // 如果发送端此时重连，新会话不能和旧会话同时读/移动同一个 .part 文件。
        GRecvFinalLock.Enter;
        try
          VerifyProc := procedure(ADone: Int64)
          begin
            SendVerifyProgress(IO, Sess, FId, ADone, TotalSize);
          end;
        if HashValid and (PartFileSize(PartFile) = TotalSize) and
           (TotalSize <= 64 * 1024 * 1024) then
        begin
          // 小文件：边收边算的哈希立即可用，不再读盘，避免小文件也要等一次 I/O。
          FinalSha := Hash.HashAsString;
        end
        else if PartFileSize(PartFile) = TotalSize then
          // 大文件：即使边收边算过，也重新读盘做一次完整 SHA-256。这样既能发现
          // 落盘后的磁盘损坏，也能提供真实的「校验中 0→100%」进度；64MB 以上
          // 的读盘耗时通常几十秒到几分钟，发送端 DONE 等待上限为 60 分钟。
          FinalSha := HashSha256HexFileProgress(PartFile, TotalSize, VerifyProc)
        else if TFile.Exists(FinalFile) and (TFile.GetSize(FinalFile) = TotalSize) then
          FinalSha := HashSha256HexFileProgress(FinalFile, TotalSize, VerifyProc)
        else
          ErrMsg := Format('大小不匹配（期望 %d，实收 .part=%d，最终文件存在=%s）',
            [TotalSize, PartFileSize(PartFile), BoolToCn(TFile.Exists(FinalFile))]);

        if (ErrMsg = '') and SameText(FinalSha, Sha256Meta) then
        begin
          ForceDirectories(TPath.GetDirectoryName(FinalFile));
          if PartFileSize(PartFile) = TotalSize then
          begin
            if TFile.Exists(FinalFile) then
              TFile.Delete(FinalFile);
            TFile.Move(PartFile, FinalFile);
          end;
          Inc(Sess.DoneCount);
          Sess.SpeedBps := 0;
          Sess.Verifying := False;
          Sess.VerifyPct := 100;
          Sess.VerifyDone := TotalSize;
          RecvEntrySetState(Sess.SessionId, RelPath, istDone, TotalSize);
          SessionLog(Sess, 'DONE', '成功', RelPath, TotalSize, FinalSha,
            Encrypted, '100.0%', FinalFile, DoneSrc, DoneSpeed,
            'SHA-256 校验通过，已落盘');
          Hdr := JsonNew;
          JsonPutStr(Hdr, 'cmd', CMD_DONE_ACK);
          JsonPutBool(Hdr, 'ok', True);
          WriteCtrlFrame(IO, Hdr);
          Hdr.Free;
        end
        else
        begin
          if ErrMsg = '' then
            ErrMsg := 'SHA-256 终验失败（内容与发送端不一致）';
          // 删除损坏的暂存/最终文件：保证下次重试从 0 开始，
          // 避免"满长度但内容错"的死循环（V0.3）
          try
            if TFile.Exists(PartFile) then TFile.Delete(PartFile);
            if TFile.Exists(FinalFile) then TFile.Delete(FinalFile);
          except
          end;
          Inc(Sess.FailedCount);
          Sess.Verifying := False;
          RecvEntrySetState(Sess.SessionId, RelPath, istFailed, 0);
          SessionLog(Sess, 'DONE', '失败', RelPath, TotalSize, FinalSha,
            Encrypted, '0.0%', FinalFile, DoneSrc, DoneSpeed,
            ErrMsg + '（已删除损坏数据，下次重试将从头开始）', llError);
          Hdr := JsonNew;
          JsonPutStr(Hdr, 'cmd', CMD_DONE_ACK);
          JsonPutBool(Hdr, 'ok', False);
          JsonPutStr(Hdr, 'err', ErrMsg);
          WriteCtrlFrame(IO, Hdr);
          Hdr.Free;
        end;
        finally
          GRecvFinalLock.Leave;
        end;
      end; // 命令循环
    except
      on E: Exception do
      begin
        { V0.8.4：静默忽略非本协议文本流量及无条目的空连接（本机其他程序把本 TCP
          端口当 HTTP 代理打入 CONNECT/GET 请求，对端显示 127.0.0.1；这类连接多数
          会直接走 EIdConnClosedGracefully）。不写逐条日志、不设 LastError，避免
          百万行日志风暴与失败摘要堆积；每 60 秒一条汇总提示排查。 }
        if IsTextProtocolProbe(E.Message) or
           (((E is EIdConnClosedGracefully) or
             SameText(E.Message, '连接已断开') or
             (Pos('Connection Closed Gracefully', E.Message) > 0)) and
            (Sess.ItemCount = 0) and (not Sess.HasPlan)) then
        begin
          if (GLastNonProtoReport = 0) or
             (TThread.GetTickCount - GLastNonProtoReport > 60000) then
          begin
            GLastNonProtoReport := TThread.GetTickCount;
            LogSimple('SESSION', '忽略',
              '检测到非本协议/空连接（疑似 HTTP 代理请求指向本 TCP 端口），已静默拒绝；请检查系统代理设置与端口占用');
          end;
        end
        // 对端正常断开（未等 BYE 直接关 socket，例如发送端刚完成最后一帧就退出）
        // 以及 Windows 10053（本端主动断开/对端中止），都不应记成"传输失败"。
        else if (E is EIdConnClosedGracefully) or
           SameText(E.Message, '连接已断开') or
           (Pos('Connection Closed Gracefully', E.Message) > 0) then
        begin
          Sess.LastUpdate := Now;
          SessionLog(Sess, 'SESSION', '会话结束', Sess.CurrentFile, Sess.TotalBytes,
            '', Encrypted, '', '', '', '', '对端正常断开连接');
        end
        else if Pos('Socket Error # 10053', E.Message) > 0 then
        begin
          Sess.LastError := '连接中断（对端主动断开，可续传）';
          SessionLog(Sess, 'SESSION', '连接中断', Sess.CurrentFile, Sess.TotalBytes,
            '', Encrypted, '', '', '', '', Sess.LastError, llWarn);
        end
        else
        begin
          Sess.LastError := E.Message;
          SessionLog(Sess, 'SESSION', '失败', Sess.CurrentFile, Sess.TotalBytes, '',
            Encrypted, '', '', '', '', E.ClassName + ': ' + E.Message, llError);
        end;
        try
          AContext.Connection.Disconnect;
        except
        end;
      end;
    end;
  finally
    Sess.Verifying := False;
    if FS <> nil then FS.Free;
    Key.Free;
    // 只有"已开始且未处理完"的会话才算中断；正常全部完成/失败处理完不标中断。
    if (Sess.ItemCount > 0) and
       (Sess.DoneCount + Sess.FailedCount < Sess.ItemCount) then
      Sess.Interrupted := True;
    // 关键：若在「数据已满 100%、DONE/终验尚未返回」时断线，条目不能再停在
    // 「校验中」，否则用户无法区分"还在校验"和"已经中断"。改成待续传。
    if Sess.Interrupted and (Sess.CurrentFile <> '') then
      RecvEntrySetState(Sess.SessionId, Sess.CurrentFile, istInterrupted, Sess.DoneBytes);
    Sess.Active := False;
    Sess.LastUpdate := Now;
    Sess.FinishedAt := Now;
    Sess.SpeedBps := 0;
    AContext.Data := nil;

    { V0.8.3：空会话（无 PLAN/META 条目）分两类处理，取代 V0.8.1 的一刀切删除：
      1) 有明确失败原因（密码不一致 / 接收端未设密码 / 协议拒绝等，LastError<>''）：
         保留一条"失败摘要"会话，让接收端用户能直观看到"有对端尝试发送但失败"，
         无需翻 CSV 日志；同「对端 IP + 失败原因」去重合并，发送端多次重试只
         刷新同一条的时间/次数，不会堆满重名条目（保留 V0.8.1 的原始目标）。
         失败摘要 ItemCount=0、Active=False，仍不参与完成提示/进度统计。
      2) 无失败原因（连上即断、端口探测等）：仍删除，避免空会话刷屏。
      注意：GRecvSessions.Remove 会释放 Sess（TObjectList.OwnsObjects=True），
      因此本段放在所有对 Sess 的字段访问之后，Remove 后不再引用 Sess。 }
    { V0.8.5：未通过 HELLO 的连接从未入列表，不能调 Remove（找不到不会释放对象），
      直接释放即可；已入列表的走下方去重/删除逻辑（Remove 会释放对象）。 }
    if InList then
    begin
    if (Sess.ItemCount = 0) and (not Sess.HasPlan) then
    begin
      GRecvLock.Enter;
      try
        MarkRemove := False;
        if Sess.LastError <> '' then
        begin
          Dup := nil;
          for J := 0 to GRecvSessions.Count - 1 do
          begin
            Other := GRecvSessions[J];
            if (Other <> Sess) and (Other.ItemCount = 0) and
               (not Other.HasPlan) and (Other.FailedCount > 0) and
               SameText(Other.Peer, Sess.Peer) and
               SameText(Other.LastError, Sess.LastError) then
            begin
              Dup := Other;
              Break;
            end;
          end;
          if Dup <> nil then
          begin
            // 同类失败已存在：刷新时间与累计次数，删除本次重复空会话
            Dup.LastUpdate := Now;
            Dup.FinishedAt := Now;
            Inc(Dup.FailedCount);
            MarkRemove := True;
          end;
          // 否则这是首条失败摘要：原样保留 Sess，其 LastError 已由拒绝分支写入
        end
        else
          // 无明确失败原因：连上即断/探测，删除
          MarkRemove := True;

        if MarkRemove then
          GRecvSessions.Remove(Sess);
      finally
        GRecvLock.Leave;
      end;
    end;
    end
    else
      Sess.Free;
    // 会话结束后必须主动断开：Indy 的 OnExecute 返回后，只要连接仍标记为
    // Connected，服务线程就会立刻再次回调 OnExecute，把 socket 里残留的
    // 数据当成新帧读出，产生大量伪会话（日志被刷爆，会话列表错乱）。
    try
      AContext.Connection.Disconnect;
    except
    end;
  end;
end;

initialization
  GRecvFinalLock := TCriticalSection.Create;

finalization
  GRecvFinalLock.Free;

end.
