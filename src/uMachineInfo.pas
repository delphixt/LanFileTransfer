unit uMachineInfo;

{ 本机信息采集：纯逻辑单元，不引用任何 VCL 控件。
  采集计算机名、多网卡 IP/MAC/掩码/网关、多处理器、OS、内存等，供设置页只读展示。
  每条网络信息以「值（网卡描述）」形式单独占一行（关键值始终完整可见）；多个地址用逗号分隔。
  PrimaryIP 单独保存第一个非回环 IPv4，供网页端地址使用，避免解析展示文本。 }

interface

uses
  System.SysUtils, System.Classes;

type
  TMachineInfo = record
    HostName: string;
    IPs: string;          // 每个网卡一行：网卡名: IP1, IP2
    MACs: string;         // 每个网卡一行：网卡名: MAC
    Masks: string;        // 每个网卡一行：网卡名: 掩码1, 掩码2
    Gateways: string;     // 每个网卡一行：网卡名: 网关1, 网关2
    OSVersion: string;
    CPU: string;          // 每个型号一行：CPU 0: xxx / CPU 1-7（8 个）: xxx
    TotalMem: string;
    UserName: string;
    PrimaryIP: string;    // 首选非回环 IPv4
  end;

function GetMachineInfo: TMachineInfo;

implementation

uses
  Winapi.Windows, Winapi.IpTypes, Winapi.IpHlpApi, Winapi.WinSock,
  System.Win.Registry, System.StrUtils, IdStack;

function RegReadStr(const Key, Name: string): string;
var
  Reg: TRegistry;
begin
  Result := '';
  try
    Reg := TRegistry.Create(KEY_READ);
    try
      Reg.RootKey := HKEY_LOCAL_MACHINE;
      if Reg.OpenKeyReadOnly(Key) then
        Result := Reg.ReadString(Name);
    finally
      Reg.Free;
    end;
  except
    Result := '';
  end;
end;

function BytesToReadable(const B: UInt64): string;
const
  Units: array[0..3] of string = ('B', 'KB', 'MB', 'GB');
var
  D: Double;
  I: Integer;
begin
  D := B;
  I := 0;
  while (D >= 1024) and (I < 3) do
  begin
    D := D / 1024;
    Inc(I);
  end;
  if I = 0 then
    Result := Format('%d %s', [B, Units[I]])
  else
    Result := Format('%.2f %s', [D, Units[I]]);
end;

{ 将以 #0 结尾的 u_char 数组转换为 string（兼容 AnsiChar/Byte 两种定义） }
function NetCharsToStr(const A: array of u_char): string;
var
  I, N: Integer;
begin
  N := 0;
  for I := 0 to High(A) do
  begin
    if Ord(A[I]) = 0 then
      Break;
    Inc(N);
  end;
  SetLength(Result, N);
  for I := 1 to N do
    Result[I] := Chr(Ord(A[I - 1]));
end;

function MACToString(const Addr: array of Byte; Len: UINT): string;
var
  I, N: Integer;
  S: string;
begin
  Result := '';
  N := Len;
  if N > Length(Addr) then
    N := Length(Addr);
  if N <= 0 then
    Exit;
  S := '';
  for I := 0 to N - 1 do
  begin
    if I > 0 then
      S := S + '-';
    S := S + IntToHex(Addr[I], 2);
  end;
  Result := S;
end;

{ 值在前、网卡名在后：IP/MAC 等关键值始终完整可见，长网卡名可横向滚动查看。
  Names 保存每行对应的网卡名，用于把同一网卡的多个地址合并到一行。 }
procedure AddNamedValue(L, Names: TStringList; const Name, Value: string);
var
  I, P: Integer;
  S: string;
begin
  if (Value = '') or (Value = '0.0.0.0') then
    Exit;
  for I := 0 to Names.Count - 1 do
    if Names[I] = Name then
    begin
      S := L[I];
      P := Pos('（', S);   // 值（网卡名）：在左括号前追加同网卡的其它地址
      if P > 0 then
        L[I] := Copy(S, 1, P - 1) + ', ' + Value + Copy(S, P, MaxInt)
      else
        L[I] := S + ', ' + Value;
      Exit;
    end;
  Names.Add(Name);
  L.Add(Value + '（' + Name + '）');
end;

{ 枚举全部处理器；相同型号连续编号归并，减少重复显示 }
function EnumCPUInfo: string;
var
  Reg: TRegistry;
  Names: TStringList;
  I, StartIdx, Cnt: Integer;
  Key, N, CurName, S: string;
begin
  Names := TStringList.Create;
  try
    try
      Reg := TRegistry.Create(KEY_READ);
      try
        Reg.RootKey := HKEY_LOCAL_MACHINE;
        for I := 0 to 63 do
        begin
          Key := Format('HARDWARE\DESCRIPTION\System\CentralProcessor\%d', [I]);
          if not Reg.OpenKeyReadOnly(Key) then
            Break;
          N := Trim(Reg.ReadString('ProcessorNameString'));
          Reg.CloseKey;
          if N = '' then
            Break;
          Names.Add(N);
        end;
      finally
        Reg.Free;
      end;
    except
      // 注册表不可读时回退到环境变量
    end;

    if Names.Count = 0 then
    begin
      S := Trim(GetEnvironmentVariable('PROCESSOR_IDENTIFIER'));
      if S = '' then
        S := '未知';
      Result := S;
      Exit;
    end;

    Result := '';
    I := 0;
    while I < Names.Count do
    begin
      CurName := Names[I];
      StartIdx := I;
      Cnt := 0;
      while (I < Names.Count) and (Names[I] = CurName) do
      begin
        Inc(I);
        Inc(Cnt);
      end;
      if Result <> '' then
        Result := Result + #13#10;
      if Cnt = 1 then
        Result := Result + Format('CPU %d: %s', [StartIdx, CurName])
      else
        Result := Result + Format('CPU %d-%d（%d 个）: %s',
          [StartIdx, I - 1, Cnt, CurName]);
    end;
  finally
    Names.Free;
  end;
end;

function GetMachineInfo: TMachineInfo;
var
  Buf, Cur: PIP_ADAPTER_INFO;
  BufLen, Ret: ULONG;
  IPs, MACs, Masks, Gateways: TStringList;
  IPNames, MACNames, MaskNames, GWNames: TStringList;
  A: PIP_ADDR_STRING;
  S, MAC, IP, Mask, GW, AName: string;
  I, AdapterNo: Integer;
  MSEx: TMEMORYSTATUSEX;
  BufC: array[0..MAX_COMPUTERNAME_LENGTH] of Char;
  Sz: DWORD;
  EnvBuf: array[0..1023] of Char;
begin
  // 初值
  Result.HostName := '';
  Result.IPs := '';
  Result.MACs := '';
  Result.Masks := '';
  Result.Gateways := '';
  Result.OSVersion := '';
  Result.CPU := '';
  Result.TotalMem := '';
  Result.UserName := '';
  Result.PrimaryIP := '';

  // 计算机名
  Sz := Length(BufC);
  if Winapi.Windows.GetComputerName(BufC, Sz) then
    Result.HostName := BufC
  else
    Result.HostName := '未知';

  // 当前用户名
  if GetEnvironmentVariable('USERNAME', EnvBuf, Length(EnvBuf)) > 0 then
    Result.UserName := EnvBuf
  else
    Result.UserName := '未知';

  // 网卡信息：逐网卡、逐地址采集，全部地址都保留
  IPs := TStringList.Create;
  MACs := TStringList.Create;
  Masks := TStringList.Create;
  Gateways := TStringList.Create;
  IPNames := TStringList.Create;
  MACNames := TStringList.Create;
  MaskNames := TStringList.Create;
  GWNames := TStringList.Create;
  try
    BufLen := 0;
    Ret := Winapi.IpHlpApi.GetAdaptersInfo(nil, BufLen);
    if (Ret = ERROR_BUFFER_OVERFLOW) and (BufLen > 0) then
    begin
      GetMem(Buf, BufLen);
      try
        Ret := Winapi.IpHlpApi.GetAdaptersInfo(Buf, BufLen);
        if Ret = ERROR_SUCCESS then
        begin
          Cur := Buf;
          AdapterNo := 0;
          while Cur <> nil do
          begin
            Inc(AdapterNo);
            AName := Trim(NetCharsToStr(Cur^.Description));
            if AName = '' then
              AName := Format('网卡%d', [AdapterNo]);

            MAC := MACToString(Cur^.Address, Cur^.AddressLength);
            if MAC <> '' then
              AddNamedValue(MACs, MACNames, AName, MAC);

            // 该网卡的全部 IPv4 地址及对应掩码
            A := @Cur^.IpAddressList;
            while A <> nil do
            begin
              IP := Trim(NetCharsToStr(A^.IpAddress.S));
              Mask := Trim(NetCharsToStr(A^.IpMask.S));
              if (IP <> '') and (IP <> '0.0.0.0') then
              begin
                AddNamedValue(IPs, IPNames, AName, IP);
                if Result.PrimaryIP = '' then
                  Result.PrimaryIP := IP;
              end;
              AddNamedValue(Masks, MaskNames, AName, Mask);
              A := A^.Next;
            end;

            // 该网卡的全部网关
            A := @Cur^.GatewayList;
            while A <> nil do
            begin
              GW := Trim(NetCharsToStr(A^.IpAddress.S));
              AddNamedValue(Gateways, GWNames, AName, GW);
              A := A^.Next;
            end;

            Cur := Cur^.Next;
          end;
        end;
      finally
        FreeMem(Buf);
      end;
    end;

    Result.MACs := string.Join(#13#10, MACs.ToStringArray);
    Result.IPs := string.Join(#13#10, IPs.ToStringArray);
    Result.Masks := string.Join(#13#10, Masks.ToStringArray);
    Result.Gateways := string.Join(#13#10, Gateways.ToStringArray);
  finally
    MACs.Free;
    IPs.Free;
    Masks.Free;
    Gateways.Free;
    MACNames.Free;
    IPNames.Free;
    MaskNames.Free;
    GWNames.Free;
  end;

  // 回退：GetAdaptersInfo 未取到 IP 时使用 Indy 的本地地址列表
  if Result.IPs = '' then
  begin
    try
      S := string.Join(', ', GStack.LocalAddresses.ToStringArray);
      if S <> '' then
      begin
        Result.IPs := '自动检测: ' + S;
        I := Pos(',', S);
        if I > 0 then
          S := Trim(Copy(S, 1, I - 1));
        Result.PrimaryIP := S;
      end;
    except
      Result.IPs := '';
    end;
  end;
  if Result.IPs = '' then
  begin
    Result.IPs := '127.0.0.1';
    Result.PrimaryIP := '127.0.0.1';
  end;
  if Result.MACs = '' then Result.MACs := '未知';
  if Result.Masks = '' then Result.Masks := '未配置';
  if Result.Gateways = '' then Result.Gateways := '未配置';
  if Result.PrimaryIP = '' then Result.PrimaryIP := '127.0.0.1';

  // OS 版本
  Result.OSVersion := Format('%s %d.%d (Build %d, %s)',
    [TOSVersion.Name, TOSVersion.Major, TOSVersion.Minor,
     TOSVersion.Build,
     {$IFDEF WIN64}'x64'{$ELSE}'x86'{$ENDIF}]);

  // 多处理器
  Result.CPU := EnumCPUInfo;

  // 物理内存
  FillChar(MSEx, SizeOf(MSEx), 0);
  MSEx.dwLength := SizeOf(MSEx);
  if GlobalMemoryStatusEx(MSEx) then
    Result.TotalMem := BytesToReadable(MSEx.ullTotalPhys)
  else
    Result.TotalMem := '未知';
end;

end.
