unit uProtocol;

{ 自定义 LAN 传输协议（LANTCP v1.0）——基于原生 TCP 的长度前缀帧协议
  帧格式：
    控制帧: [4字节大端总长][1字节 'J'][UTF8 JSON]
    数据帧: [4字节大端总长][1字节 'D'][4字节大端头长][JSON头][二进制载荷]

  命令(JSON cmd 字段)：
    HELLO / HELLO_ACK / META / META_ACK / DATA / DONE / VERIFY / DONE_ACK / BYE / ERROR

  完整流程见 docs\方案设计.md「传输流程」一章。

  说明：
  - Indy 的 TIdBytes 与 RTL 的 TBytes 是不同的动态数组类型（RAD Studio 13），
    不能直接互相赋值/传参，因此所有 IO 交互统一用 TIdBytes，
    再用 IdBytesOf / BytesOf 做一次内存拷贝转换（1MB 块级开销可忽略）。
  - SHA-256 / CRC32 使用 RTL（System.Hash / System.ZLib）实现，
    不依赖 Indy 的 OpenSSL 绑定，程序无需携带任何额外 DLL。
}

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.IOUtils, Winapi.Windows, IdIOHandler, IdGlobal;

const
  FRAME_CTRL = Ord('J');
  FRAME_DATA = Ord('D');
  MAX_FRAME_LEN = 64 * 1024 * 1024; // 帧上限（含 32MB 分块 + 头开销）
  CMD_HELLO = 'HELLO';
  CMD_HELLO_ACK = 'HELLO_ACK';
  CMD_META = 'META';
  CMD_META_ACK = 'META_ACK';
  CMD_PLAN = 'PLAN';          // 批次全量清单（接收端据此显示完整目录树）
  CMD_PLAN_ACK = 'PLAN_ACK';
  CMD_DATA = 'DATA';
  CMD_DONE = 'DONE';
  CMD_DONE_ACK = 'DONE_ACK';
  CMD_VERIFY = 'VERIFY';      // V0.4：接收端 SHA-256 终验进度（DONE 与 DONE_ACK 之间）
  CMD_BYE = 'BYE';
  CMD_ERROR = 'ERROR';
  REJECT_CONFIG = 'CONFIG_REJECT'; // V0.8.5：配置类拒绝（加密/密码不一致，重试无意义）

type
  TFrameKind = (fkControl, fkData);

  TRecvFrame = record
    Kind: TFrameKind;
    Header: TJSONObject;   // 数据帧与控制帧都有 JSON 头（调用方负责释放）
    Payload: TBytes;       // 仅数据帧
    function Cmd: string;
  end;

  { 异常 }
  EProtocolError = class(Exception);
  { V0.8.5：两端配置不一致导致的拒绝，发送端应立即终止整批而非逐文件重试 }
  EConfigReject = class(EProtocolError);

  { V0.4：大文件 SHA-256 进度回调（已读取字节数） }
  THashProgressProc = reference to procedure(ADoneBytes: Int64);

{ ---- 帧读写（阻塞式，配合 Indy IOHandler） ---- }
procedure WriteCtrlFrame(AIO: TIdIOHandler; AJson: TJSONObject);
procedure WriteDataFrame(AIO: TIdIOHandler; AJson: TJSONObject; const APayload: TBytes);
function ReadFrame(AIO: TIdIOHandler; ATimeoutMS: Integer = 120000): TRecvFrame;

{ ---- JSON 快捷构造 ---- }
function JsonNew: TJSONObject;
function JsonStr(AJson: TJSONObject; const AName: string; const ADefault: string = ''): string;
function JsonInt(AJson: TJSONObject; const AName: string; ADefault: Int64 = 0): Int64;
function JsonBool(AJson: TJSONObject; const AName: string; ADefault: Boolean = False): Boolean;
procedure JsonPutStr(AJson: TJSONObject; const AName, AValue: string);
procedure JsonPutInt(AJson: TJSONObject; const AName: string; const AValue: Int64);
procedure JsonPutBool(AJson: TJSONObject; const AName: string; AValue: Boolean);

{ ---- 哈希 ---- }
function HashSha256Hex(const AData: TBytes): string; overload;
function HashSha256HexStream(AStream: TStream): string;
function HashSha256HexFile(const AFileName: string): string;
{ V0.4：分块读文件并计算 SHA-256，按时间节流回调进度（用于大文件终验不"卡死"） }
function HashSha256HexFileProgress(const AFileName: string; ATotalSize: Int64;
  AProgress: THashProgressProc): string;
function Crc32Hex(const AData: TBytes): string;

{ ---- 杂项 ---- }
function Base64FromBytes(const AData: TBytes): string;
function BytesFromBase64(const AStr: string): TBytes;

implementation

uses
  System.Hash, System.ZLib, System.NetEncoding;

{ ---------- 字节数组类型转换（TBytes <-> TIdBytes） ---------- }

function IdBytesOf(const AData: TBytes): TIdBytes;
begin
  SetLength(Result, Length(AData));
  if Length(AData) > 0 then
    Move(AData[0], Result[0], Length(AData));
end;

function BytesOf(const AData: TIdBytes): TBytes;
begin
  SetLength(Result, Length(AData));
  if Length(AData) > 0 then
    Move(AData[0], Result[0], Length(AData));
end;

function TRecvFrame.Cmd: string;
begin
  if Header <> nil then
    Result := JsonStr(Header, 'cmd')
  else
    Result := '';
end;

{ ---- 帧读写 ---- }

procedure PutBE32(var ABuf: TIdBytes; AOffset: Integer; AValue: Cardinal);
begin
  ABuf[AOffset]   := Byte((AValue shr 24) and $FF);
  ABuf[AOffset+1] := Byte((AValue shr 16) and $FF);
  ABuf[AOffset+2] := Byte((AValue shr 8) and $FF);
  ABuf[AOffset+3] := Byte(AValue and $FF);
end;

procedure WriteBE32(AIO: TIdIOHandler; AValue: Cardinal);
var
  B: TIdBytes;
begin
  SetLength(B, 4);
  PutBE32(B, 0, AValue);
  AIO.Write(B, 4);
end;

procedure WriteOne(AIO: TIdIOHandler; AByte: Byte);
var
  B: TIdBytes;
begin
  SetLength(B, 1);
  B[0] := AByte;
  AIO.Write(B, 1);
end;

function ReadBE32(AIO: TIdIOHandler): Cardinal;
var
  B: TIdBytes;
begin
  Result := 0;
  SetLength(B, 4);
  AIO.ReadBytes(B, 4, False);
  Result := (Cardinal(B[0]) shl 24) or (Cardinal(B[1]) shl 16) or
    (Cardinal(B[2]) shl 8) or Cardinal(B[3]);
end;

procedure WriteCtrlFrame(AIO: TIdIOHandler; AJson: TJSONObject);
var
  J: TIdBytes;
begin
  J := IdBytesOf(TEncoding.UTF8.GetBytes(AJson.ToJSON));
  WriteBE32(AIO, 1 + Cardinal(Length(J)));
  WriteOne(AIO, Byte(FRAME_CTRL));
  if Length(J) > 0 then
    AIO.Write(J, Length(J));
end;

procedure WriteDataFrame(AIO: TIdIOHandler; AJson: TJSONObject; const APayload: TBytes);
var
  J, P: TIdBytes;
  Total, HdrLen: Cardinal;
begin
  J := IdBytesOf(TEncoding.UTF8.GetBytes(AJson.ToJSON));
  P := IdBytesOf(APayload);
  HdrLen := Cardinal(Length(J));
  Total := 1 + 4 + HdrLen + Cardinal(Length(P));
  WriteBE32(AIO, Total);
  WriteOne(AIO, Byte(FRAME_DATA));
  WriteBE32(AIO, HdrLen);
  if HdrLen > 0 then
    AIO.Write(J, Integer(HdrLen));
  if Length(P) > 0 then
    AIO.Write(P, Length(P));
end;

function ReadFrame(AIO: TIdIOHandler; ATimeoutMS: Integer): TRecvFrame;
var
  Total: Cardinal;
  TypeByte: Byte;
  HdrLen: Cardinal;
  One: TIdBytes;
  J: TIdBytes;
  Raw: TIdBytes;
  JBytes: TBytes;
  PayloadLen: Integer;
  JVal: TJSONValue;
begin
  Result.Kind := fkControl;
  Result.Header := nil;
  SetLength(Result.Payload, 0);
  SetLength(J, 0);

  if not AIO.Connected then
    raise EProtocolError.Create('连接已断开');

  AIO.ReadTimeout := ATimeoutMS;
  Total := ReadBE32(AIO);
  if (Total < 1) or (Total > Cardinal(MAX_FRAME_LEN)) then
    raise EProtocolError.CreateFmt('帧长度非法: %d', [Total]);

  SetLength(One, 1);
  AIO.ReadBytes(One, 1, False);
  TypeByte := One[0];
  Dec(Total);

  if TypeByte = FRAME_DATA then
  begin
    Result.Kind := fkData;
    if Total < 4 then
      raise EProtocolError.Create('数据帧长度非法（缺少头长度字段）');
    Dec(Total, 4);
    HdrLen := ReadBE32(AIO);
    if HdrLen > Total then
      raise EProtocolError.Create('数据帧头长度非法');
    SetLength(J, HdrLen);
    if HdrLen > 0 then
      AIO.ReadBytes(J, HdrLen, False);
    PayloadLen := Integer(Total - HdrLen);
    if PayloadLen > 0 then
    begin
      SetLength(Raw, PayloadLen);
      AIO.ReadBytes(Raw, PayloadLen, False);
      Result.Payload := BytesOf(Raw);
    end;
  end
  else
  begin
    SetLength(J, Total);
    if Total > 0 then
      AIO.ReadBytes(J, Integer(Total), False);
  end;

  if Length(J) > 0 then
  begin
    JBytes := BytesOf(J);
    JVal := TJSONObject.ParseJSONValue(JBytes, 0, Length(JBytes));
    try
      if JVal is TJSONObject then
        Result.Header := TJSONObject(JVal)
      else
        Result.Header := nil;
    finally
      if (JVal <> nil) and not (JVal is TJSONObject) then
        JVal.Free;
    end;
  end;
  if Result.Header = nil then
    raise EProtocolError.Create('JSON 头解析失败');
end;

{ ---- JSON 快捷 ---- }

function JsonNew: TJSONObject;
begin
  Result := TJSONObject.Create;
end;

function JsonStr(AJson: TJSONObject; const AName: string; const ADefault: string): string;
begin
  if (AJson = nil) or not AJson.TryGetValue<string>(AName, Result) then
    Result := ADefault;
end;

function JsonInt(AJson: TJSONObject; const AName: string; ADefault: Int64): Int64;
begin
  if (AJson = nil) or not AJson.TryGetValue<Int64>(AName, Result) then
    Result := ADefault;
end;

function JsonBool(AJson: TJSONObject; const AName: string; ADefault: Boolean): Boolean;
begin
  if (AJson = nil) or not AJson.TryGetValue<Boolean>(AName, Result) then
    Result := ADefault;
end;

procedure JsonPutStr(AJson: TJSONObject; const AName, AValue: string);
var
  P: TJSONPair;
begin
  P := AJson.RemovePair(AName);
  if P <> nil then P.Free;
  AJson.AddPair(AName, AValue);
end;

procedure JsonPutInt(AJson: TJSONObject; const AName: string; const AValue: Int64);
var
  P: TJSONPair;
begin
  P := AJson.RemovePair(AName);
  if P <> nil then P.Free;
  AJson.AddPair(AName, TJSONNumber.Create(AValue));
end;

procedure JsonPutBool(AJson: TJSONObject; const AName: string; AValue: Boolean);
var
  P: TJSONPair;
begin
  P := AJson.RemovePair(AName);
  if P <> nil then P.Free;
  if AValue then
    AJson.AddPair(AName, TJSONBool.Create(True))
  else
    AJson.AddPair(AName, TJSONBool.Create(False));
end;

{ ---- 哈希（RTL 实现，无 OpenSSL / DLL 依赖） ---- }

function HashSha256Hex(const AData: TBytes): string;
var
  H: THashSHA2;
begin
  H := THashSHA2.Create(THashSHA2.TSHA2Version.SHA256);
  if Length(AData) > 0 then
    H.Update(AData, Length(AData));
  Result := H.HashAsString;
end;

function HashSha256HexStream(AStream: TStream): string;
begin
  AStream.Position := 0;
  Result := THashSHA2.GetHashString(AStream, THashSHA2.TSHA2Version.SHA256);
end;

function HashSha256HexFile(const AFileName: string): string;
begin
  Result := THashSHA2.GetHashStringFromFile(AFileName, THashSHA2.TSHA2Version.SHA256);
end;

function HashSha256HexFileProgress(const AFileName: string; ATotalSize: Int64;
  AProgress: THashProgressProc): string;
const
  BUF_SIZE = 4 * 1024 * 1024;   // 4 MB 一块，兼顾内存与进度粒度
  REPORT_MS = 700;              // 最多约 0.7 秒回调一次，避免日志/网络刷屏
var
  FS: TFileStream;
  H: THashSHA2;
  Buf: TBytes;
  N: Integer;
  Done: Int64;
  LastTick: Cardinal;
begin
  Result := '';
  if not TFile.Exists(AFileName) then Exit;
  FS := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    if ATotalSize <= 0 then ATotalSize := FS.Size;
    H := THashSHA2.Create(THashSHA2.TSHA2Version.SHA256);
    SetLength(Buf, BUF_SIZE);
    Done := 0;
    LastTick := GetTickCount;
    if Assigned(AProgress) then AProgress(0);
    while FS.Position < FS.Size do
    begin
      N := FS.Read(Buf[0], BUF_SIZE);
      if N <= 0 then Break;
      H.Update(Buf, N);
      Inc(Done, N);
      if Assigned(AProgress) and
         ((GetTickCount - LastTick >= REPORT_MS) or (Done >= ATotalSize)) then
      begin
        LastTick := GetTickCount;
        AProgress(Done);
      end;
    end;
    Result := H.HashAsString;
  finally
    FS.Free;
  end;
end;

function Crc32Hex(const AData: TBytes): string;
var
  Crc: Cardinal;
begin
  Crc := 0;
  if Length(AData) > 0 then
    Crc := System.ZLib.crc32(0, PByte(@AData[0]), Cardinal(Length(AData)));
  Result := IntToHex(Int64(Crc), 8);
end;

function Base64FromBytes(const AData: TBytes): string;
begin
  Result := TNetEncoding.Base64.EncodeBytesToString(AData);
end;

function BytesFromBase64(const AStr: string): TBytes;
begin
  Result := TNetEncoding.Base64.DecodeStringToBytes(AStr);
end;

end.
