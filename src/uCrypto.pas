unit uCrypto;

{ 加密模块：Windows CNG (bcrypt.dll) AES-256-GCM + PBKDF2-SHA256 密钥派生
  零第三方依赖（CNG 为 Windows 7+ 系统组件），静态调用，无额外发布体积。

  线程模型：
  - 每个【会话】一把独立密钥（由共享密码 + 接收端随机盐派生）。
  - 每个文件使用独立的 4 字节随机 nonce 基址（随 META 帧下发），
    单块 nonce = nonceBase(4) + 块起始偏移(8)，保证 (key, nonce) 全局唯一，
    符合 GCM 安全要求，同时天然支持断点续传。
  - GCM 密文尾部附加 16 字节认证标签（CNG 默认行为），解密时一并校验。
}

interface

uses
  System.SysUtils, System.Classes;

const
  CNG_AES_BLOCK = 16;    // GCM tag 长度
  CNG_NONCE_LEN = 12;    // GCM 标准 nonce 长度
  CNG_KEY_LEN   = 32;    // AES-256
  CNG_SALT_LEN  = 16;    // PBKDF2 盐
  CNG_ITER      = 10000; // PBKDF2 迭代次数（LAN 场景下兼顾握手速度）

type
  { CNG 原生 API 声明 }
  NTSTATUS = LongInt;
  BCRYPT_ALG_HANDLE = THandle;
  BCRYPT_KEY_HANDLE = THandle;

  BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO = record
    cbSize: Cardinal;
    dwInfoVersion: Cardinal;
    pbNonce: PByte;
    cbNonce: Cardinal;
    pbAuthData: PByte;
    cbAuthData: Cardinal;
    pbTag: PByte;
    cbTag: Cardinal;
    pbMacContext: PByte;
    cbMacContext: Cardinal;
    cbAAD: Cardinal;
    cbData: UInt64;
    dwFlags: Cardinal;
  end;
  PBCRYPT_AUTHENTICATED_CIPHER_MODE_INFO = ^BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO;

function BCryptOpenAlgorithmProvider(out phAlgorithm: BCRYPT_ALG_HANDLE;
  pszAlgId: PWideChar; pszImplementation: PWideChar; dwFlags: Cardinal): NTSTATUS;
  stdcall; external 'bcrypt.dll';
function BCryptCloseAlgorithmProvider(hAlgorithm: BCRYPT_ALG_HANDLE;
  dwFlags: Cardinal): NTSTATUS; stdcall; external 'bcrypt.dll';
function BCryptSetProperty(hObject: THandle; pszProperty: PWideChar;
  pbInput: PByte; cbInput: Cardinal; dwFlags: Cardinal): NTSTATUS;
  stdcall; external 'bcrypt.dll';
function BCryptGenerateSymmetricKey(hAlgorithm: BCRYPT_ALG_HANDLE;
  out phKey: BCRYPT_KEY_HANDLE; pbKeyObject: PByte; cbKeyObject: Cardinal;
  pbSecret: PByte; cbSecret: Cardinal; dwFlags: Cardinal): NTSTATUS;
  stdcall; external 'bcrypt.dll';
function BCryptDestroyKey(hKey: BCRYPT_KEY_HANDLE): NTSTATUS;
  stdcall; external 'bcrypt.dll';
function BCryptEncrypt(hKey: BCRYPT_KEY_HANDLE; pbInput: PByte; cbInput: Cardinal;
  pPaddingInfo: Pointer; pbIV: PByte; cbIV: Cardinal; pbOutput: PByte;
  cbOutput: Cardinal; out pcbResult: Cardinal; dwFlags: Cardinal): NTSTATUS;
  stdcall; external 'bcrypt.dll';
function BCryptDecrypt(hKey: BCRYPT_KEY_HANDLE; pbInput: PByte; cbInput: Cardinal;
  pPaddingInfo: Pointer; pbIV: PByte; cbIV: Cardinal; pbOutput: PByte;
  cbOutput: Cardinal; out pcbResult: Cardinal; dwFlags: Cardinal): NTSTATUS;
  stdcall; external 'bcrypt.dll';
function BCryptDeriveKeyPBKDF2(hPrf: BCRYPT_ALG_HANDLE; pbPassword: PByte;
  cbPassword: Cardinal; pbSalt: PByte; cbSalt: Cardinal;
  cIterations: Int64; pbDerivedKey: PByte; cbDerivedKey: Cardinal;
  dwFlags: Cardinal): NTSTATUS; stdcall; external 'bcrypt.dll';

const
  BCRYPT_ALG_HANDLE_HMAC_FLAG = $00000008; // BCryptOpenAlgorithmProvider 的 HMAC 标志

type
  ECryptoError = class(Exception);

  TAesGcmKey = class
  private
    FKeyHandle: BCRYPT_KEY_HANDLE;
    FAlgHandle: BCRYPT_ALG_HANDLE;
  public
    constructor CreateFromPassword(const APassword: string; const ASalt: TBytes);
    destructor Destroy; override;
    { 加密一个块。AStartOffset 用于生成唯一 nonce。
      返回 密文+16字节tag。失败抛 ECryptoError。 }
    function EncryptChunk(const APlain: TBytes; AStartOffset: UInt64;
      const ANonceBase: TBytes): TBytes;
    { 解密一个块（输入=密文+tag），认证失败返回 False }
    function DecryptChunk(const ACipher: TBytes; AStartOffset: UInt64;
      const ANonceBase: TBytes; out APlain: TBytes): Boolean;
  end;

{ 工具 }
function CryptoRandomBytes(ALen: Integer): TBytes;
function Sha256HexOfPassword(const APassword: string): string; // 握手比对用

implementation

uses
  Winapi.Windows, System.Hash;

const
  BCRYPT_AES_ALGORITHM: PWideChar = 'AES';
  BCRYPT_SHA256_ALGORITHM: PWideChar = 'SHA256';
  BCRYPT_CHAINING_MODE: PWideChar = 'ChainingMode';
  BCRYPT_CHAIN_MODE_GCM = 'ChainingModeGCM'; // string 常量（Length 可用）
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;

function BCryptGenRandomCheck(var ABuf: TBytes): Boolean;
type
  TBCryptGenRandom = function(hAlgorithm: THandle; pbBuffer: PByte;
    cbBuffer: Cardinal; dwFlags: Cardinal): NTSTATUS; stdcall;
var
  hLib: THandle;
  P: TBCryptGenRandom;
begin
  Result := False;
  if Length(ABuf) = 0 then Exit(True);
  hLib := LoadLibrary('bcrypt.dll');
  if hLib = 0 then Exit;
  try
    P := TBCryptGenRandom(GetProcAddress(hLib, 'BCryptGenRandom'));
    if Assigned(P) then
      Result := (P(0, @ABuf[0], Length(ABuf), BCRYPT_USE_SYSTEM_PREFERRED_RNG) = 0);
  finally
    FreeLibrary(hLib);
  end;
end;

function CryptoRandomBytes(ALen: Integer): TBytes;
begin
  SetLength(Result, ALen);
  if ALen > 0 then
  begin
    if not BCryptGenRandomCheck(Result) then
      raise ECryptoError.Create('系统随机数生成失败');
  end;
end;

function Sha256HexOfPassword(const APassword: string): string;
begin
  // 用 RTL 的 SHA-256，不依赖 Indy 的 OpenSSL 绑定
  Result := LowerCase(THashSHA2.GetHashString(APassword, THashSHA2.TSHA2Version.SHA256));
end;

{ ---------- TAesGcmKey ---------- }

constructor TAesGcmKey.CreateFromPassword(const APassword: string; const ASalt: TBytes);
var
  st: NTSTATUS;
  PrfHnd: BCRYPT_ALG_HANDLE;
  Derived: TBytes;
  PwdBytes: TBytes;
begin
  inherited Create;
  FKeyHandle := 0;
  FAlgHandle := 0;
  PrfHnd := 0;
  try
    if Length(ASalt) < CNG_SALT_LEN then
      raise ECryptoError.Create('密钥派生盐长度不足');

    st := BCryptOpenAlgorithmProvider(FAlgHandle, BCRYPT_AES_ALGORITHM, nil, 0);
    if st <> 0 then
    begin
      FAlgHandle := 0;
      raise ECryptoError.CreateFmt('打开 AES 算法失败(0x%.8x)', [Cardinal(st)]);
    end;

    st := BCryptSetProperty(FAlgHandle, BCRYPT_CHAINING_MODE,
      PByte(PWideChar(BCRYPT_CHAIN_MODE_GCM)),
      (Length(BCRYPT_CHAIN_MODE_GCM) + 1) * SizeOf(WideChar), 0);
    if st <> 0 then
      raise ECryptoError.CreateFmt('设置 GCM 模式失败(0x%.8x)', [Cardinal(st)]);

    // PBKDF2 的 PRF 必须是 HMAC-SHA256 算法句柄，不能复用 AES 句柄
    st := BCryptOpenAlgorithmProvider(PrfHnd, BCRYPT_SHA256_ALGORITHM, nil,
      BCRYPT_ALG_HANDLE_HMAC_FLAG);
    if st <> 0 then
    begin
      PrfHnd := 0;
      raise ECryptoError.CreateFmt('打开 HMAC-SHA256 失败(0x%.8x)', [Cardinal(st)]);
    end;

    PwdBytes := TEncoding.UTF8.GetBytes(APassword);
    if Length(PwdBytes) = 0 then
      raise ECryptoError.Create('密码为空，无法派生密钥');

    SetLength(Derived, CNG_KEY_LEN);
    st := BCryptDeriveKeyPBKDF2(PrfHnd, @PwdBytes[0], Length(PwdBytes),
      @ASalt[0], CNG_SALT_LEN, CNG_ITER, @Derived[0], CNG_KEY_LEN, 0);
    BCryptCloseAlgorithmProvider(PrfHnd, 0);
    PrfHnd := 0;
    if st <> 0 then
      raise ECryptoError.CreateFmt('PBKDF2 派生失败(0x%.8x)', [Cardinal(st)]);

    st := BCryptGenerateSymmetricKey(FAlgHandle, FKeyHandle, nil, 0,
      @Derived[0], CNG_KEY_LEN, 0);
    if st <> 0 then
    begin
      FKeyHandle := 0;
      raise ECryptoError.CreateFmt('生成 AES-256 密钥失败(0x%.8x)', [Cardinal(st)]);
    end;
  except
    // 构造失败时释放已分配的 CNG 句柄，避免句柄泄漏
    if PrfHnd <> 0 then BCryptCloseAlgorithmProvider(PrfHnd, 0);
    if FKeyHandle <> 0 then
    begin
      BCryptDestroyKey(FKeyHandle);
      FKeyHandle := 0;
    end;
    if FAlgHandle <> 0 then
    begin
      BCryptCloseAlgorithmProvider(FAlgHandle, 0);
      FAlgHandle := 0;
    end;
    raise;
  end;
end;

destructor TAesGcmKey.Destroy;
begin
  if FKeyHandle <> 0 then BCryptDestroyKey(FKeyHandle);
  if FAlgHandle <> 0 then BCryptCloseAlgorithmProvider(FAlgHandle, 0);
  inherited;
end;

procedure BuildNonce(const ANonceBase: TBytes; AStartOffset: UInt64;
  var ANonce: TBytes);
begin
  SetLength(ANonce, CNG_NONCE_LEN);
  Move(ANonceBase[0], ANonce[0], 4);
  ANonce[4] := Byte((AStartOffset shr 56) and $FF);
  ANonce[5] := Byte((AStartOffset shr 48) and $FF);
  ANonce[6] := Byte((AStartOffset shr 40) and $FF);
  ANonce[7] := Byte((AStartOffset shr 32) and $FF);
  ANonce[8] := Byte((AStartOffset shr 24) and $FF);
  ANonce[9] := Byte((AStartOffset shr 16) and $FF);
  ANonce[10] := Byte((AStartOffset shr 8) and $FF);
  ANonce[11] := Byte(AStartOffset and $FF);
end;

function TAesGcmKey.EncryptChunk(const APlain: TBytes; AStartOffset: UInt64;
  const ANonceBase: TBytes): TBytes;
var
  Auth: BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO;
  Nonce: TBytes;
  st: NTSTATUS;
  OutLen: Cardinal;
begin
  if Length(ANonceBase) < 4 then
    raise ECryptoError.Create('nonce 基址长度不足');
  BuildNonce(ANonceBase, AStartOffset, Nonce);
  SetLength(Result, Length(APlain) + CNG_AES_BLOCK);
  FillChar(Auth, SizeOf(Auth), 0);
  Auth.cbSize := SizeOf(Auth);
  Auth.dwInfoVersion := 1;
  Auth.pbNonce := @Nonce[0];
  Auth.cbNonce := CNG_NONCE_LEN;
  Auth.cbTag := CNG_AES_BLOCK;
  if Length(APlain) > 0 then
  begin
    Auth.pbTag := @Result[Length(APlain)];
    st := BCryptEncrypt(FKeyHandle, @APlain[0], Length(APlain), @Auth,
      nil, 0, @Result[0], Length(APlain), OutLen, 0);
  end
  else
  begin
    Auth.pbTag := @Result[0];
    st := BCryptEncrypt(FKeyHandle, nil, 0, @Auth, nil, 0, nil, 0, OutLen, 0);
  end;
  Auth.pbTag := nil; // 防悬垂指针（仅本函数栈内安全使用）
  if (st <> 0) or (OutLen <> Cardinal(Length(APlain))) then
    raise ECryptoError.CreateFmt('AES-GCM 加密失败(0x%.8x)', [Cardinal(st)]);
end;

function TAesGcmKey.DecryptChunk(const ACipher: TBytes; AStartOffset: UInt64;
  const ANonceBase: TBytes; out APlain: TBytes): Boolean;
var
  Auth: BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO;
  Nonce: TBytes;
  st: NTSTATUS;
  OutLen: Cardinal;
  PlainLen: Integer;
  Tag: TBytes;
begin
  Result := False;
  SetLength(APlain, 0);
  PlainLen := Length(ACipher) - CNG_AES_BLOCK;
  if PlainLen < 0 then Exit;
  if Length(ANonceBase) < 4 then Exit;
  BuildNonce(ANonceBase, AStartOffset, Nonce);
  SetLength(Tag, CNG_AES_BLOCK);
  Move(ACipher[PlainLen], Tag[0], CNG_AES_BLOCK);
  FillChar(Auth, SizeOf(Auth), 0);
  Auth.cbSize := SizeOf(Auth);
  Auth.dwInfoVersion := 1;
  Auth.pbNonce := @Nonce[0];
  Auth.cbNonce := CNG_NONCE_LEN;
  Auth.pbTag := @Tag[0];
  Auth.cbTag := CNG_AES_BLOCK;
  SetLength(APlain, PlainLen);
  OutLen := 0;
  if PlainLen > 0 then
    st := BCryptDecrypt(FKeyHandle, @ACipher[0], PlainLen, @Auth,
      nil, 0, @APlain[0], PlainLen, OutLen, 0)
  else
    st := BCryptDecrypt(FKeyHandle, nil, 0, @Auth, nil, 0, nil, 0, OutLen, 0);
  Auth.pbTag := nil;
  if Cardinal(st) = $C000A002 then Exit; // STATUS_AUTH_TAG_MISMATCH：认证失败
  if (st <> 0) or (OutLen <> Cardinal(PlainLen)) then Exit;
  Result := True;
end;

end.
