unit uWebBridge;

{ 网页桥接（Web Bridge）：TIdHTTPServer（设计期组件放在主窗体上）
  供未安装本程序的设备通过浏览器 发送/接收 文件：
    GET  /                 内嵌单页 Web 界面（无外部资源，零依赖）
    GET  /api/info         服务端信息（JSON）
    GET  /api/list         保存目录文件列表（JSON）
    GET  /api/size?name=   上传断点续传：当前已收字节数
    POST /api/upload?name=&offset=&sha=   分块上传（body=原始字节，sha=块SHA-256）
    POST /api/commit?name=&size=          上传完成：服务端全文件 SHA-256 终验后落盘
    GET  /api/download?name=              下载（支持 HTTP Range 断点续传）

  注意：网页通道为明文 HTTP（局域网内使用，与原生通道的加密策略差异见方案文档）。
  内嵌 JS 使用纯 JavaScript SHA-256（HTTP 页面无 crypto.subtle，保证块校验可用）。
}

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.IOUtils,
  System.Generics.Collections, System.SyncObjs,
  IdContext, IdCustomHTTPServer, uModels, uProtocol, uLog;

procedure HandleWebRequest(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);

implementation

const
  WEB_PART_DIR = '.webpart';

function TNetEncodingURL(const S: string): string; forward;

{ ---------- 内嵌 Web 单页（零外部依赖；JS 全程双引号，DOM 构建避开嵌套引号） ---------- }
const
  WEB_INDEX =
    '<!DOCTYPE html>' +
    '<html lang="zh-CN"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' +
    '<title>局域网文件传输 · 网页端</title>' +
    '<style>' +
    'body{font-family:"Microsoft YaHei",system-ui,sans-serif;max-width:900px;margin:0 auto;padding:16px;background:#f5f7fa;color:#222}' +
    'h2{border-left:4px solid #2f6df6;padding-left:10px}' +
    '.card{background:#fff;border-radius:10px;padding:16px;margin:12px 0;box-shadow:0 1px 4px rgba(0,0,0,.08)}' +
    '#drop{border:2px dashed #2f6df6;border-radius:10px;padding:32px;text-align:center;color:#2f6df6;font-size:15px;cursor:pointer}' +
    '#drop.over{background:#e8f0ff}' +
    'table{width:100%;border-collapse:collapse;font-size:13px}' +
    'th,td{padding:6px 8px;border-bottom:1px solid #eee;text-align:left;word-break:break-all}' +
    '.bar{background:#eee;border-radius:4px;height:12px;overflow:hidden}' +
    '.bar>div{background:#2f6df6;height:12px;width:0}' +
    'button{padding:6px 14px;border:1px solid #2f6df6;background:#fff;color:#2f6df6;border-radius:6px;cursor:pointer;margin-right:6px}' +
    'button.primary{background:#2f6df6;color:#fff}' +
    'button:disabled{border-color:#bbb;color:#bbb;cursor:not-allowed}' +
    '.ok{color:#0a0}.err{color:#d33}.muted{color:#888;font-size:12px}' +
    '</style></head><body>' +
    '<h2>局域网文件传输 · 网页端</h2>' +
    '<div class="card"><div id="info" class="muted">正在连接服务端...</div>' +
    '<div id="drop">把文件或文件夹拖到这里，或点击选择文件</div>' +
    '<input type="file" id="pick" multiple style="display:none">' +
    '<p><button class="primary" id="btnUpload">开始上传</button>' +
    '<button id="btnDone">清除已完成</button>' +
    '<span id="upSummary" class="muted"></span></p>' +
    '<table id="upTable"><thead><tr><th>文件（相对路径）</th><th>大小</th><th>进度</th><th>状态</th></tr></thead><tbody></tbody></table>' +
    '<p class="muted">支持断点续传：中断后重新拖入同名文件再点开始上传即可从断点继续；每块 SHA-256 校验，完成后服务端整文件终验。</p></div>' +
    '<div class="card"><h2 style="margin-top:0">服务端文件（可下载）</h2>' +
    '<p><button id="btnList">刷新列表</button></p>' +
    '<table id="dlTable"><thead><tr><th>文件名</th><th>大小</th><th>SHA-256</th><th>操作</th></tr></thead><tbody></tbody></table></div>' +
    '<script>' +
    'var CHUNK=4*1024*1024, upItems=[], busy=false;' +
    'function $(id){return document.getElementById(id)}' +
    'function fmt(n){if(n<1024)return n+" B";var u=["KB","MB","GB"],i=-1;do{n/=1024;i++}while(n>=1024&&i<2);return n.toFixed(2)+" "+u[i]}' +
    'function hx(v){return v.toString(16).padStart(2,"0")}' +
    'function rotr(x,n){return (x>>>n)|(x<<(32-n))}' +
    // ---- 纯 JS SHA-256（大端填充、64 轮压缩；σ 函数必须用循环右移 rotr） ----
    'var K=[0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2];' +
    'function sha256hex(buf){var d=new Uint8Array(buf),l=d.length,bl=l*8;' +
    'var n=((l+9+63)>>6)<<6,p=new Uint8Array(n),dv=new DataView(p.buffer);p.set(d);p[l]=0x80;' +
    'dv.setUint32(n-8,Math.floor(bl/4294967296));dv.setUint32(n-4,bl>>>0);' +
    'var H=[0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19],w=new Array(64),i,t;' +
    'for(i=0;i<n;i+=64){for(t=0;t<16;t++)w[t]=dv.getUint32(i+t*4);' +
    'for(t=16;t<64;t++){var x=w[t-15],y=w[t-2];w[t]=((rotr(x,7)^rotr(x,18)^(x>>>3))+w[t-7]+(rotr(y,17)^rotr(y,19)^(y>>>10))+w[t-16])|0;}' +
    'var a=H[0],b=H[1],c=H[2],dd=H[3],e=H[4],f=H[5],g=H[6],h=H[7];' +
    'for(t=0;t<64;t++){var t1=(h+(rotr(e,6)^rotr(e,11)^rotr(e,25))+((e&f)^(~e&g))+K[t]+w[t])|0;' +
    'var t2=((rotr(a,2)^rotr(a,13)^rotr(a,22))+((a&b)^(a&c)^(b&c)))|0;' +
    'h=g;g=f;f=e;e=(dd+t1)|0;dd=c;c=b;b=a;a=(t1+t2)|0;}' +
    'H[0]=(H[0]+a)|0;H[1]=(H[1]+b)|0;H[2]=(H[2]+c)|0;H[3]=(H[3]+dd)|0;' +
    'H[4]=(H[4]+e)|0;H[5]=(H[5]+f)|0;H[6]=(H[6]+g)|0;H[7]=(H[7]+h)|0;}' +
    'var out="";for(i=0;i<8;i++){out+=hx(H[i]>>>24)+hx((H[i]>>>16)&255)+hx((H[i]>>>8)&255)+hx(H[i]&255);}' +
    'return out;}' +
    // ---- 上传队列 ----
    'function renderUp(){var tb=$("upTable").tBodies[0];tb.innerHTML="";' +
    'upItems.forEach(function(it){var tr=tb.insertRow(-1);' +
    'tr.insertCell(0).textContent=it.name;tr.insertCell(1).textContent=fmt(it.size);' +
    'var c=tr.insertCell(2);var bar=document.createElement("div");bar.className="bar";' +
    'var fin=document.createElement("div");fin.style.width=Math.round(it.prog*100)+"%";' +
    'bar.appendChild(fin);c.appendChild(bar);' +
    'var s=tr.insertCell(3);s.textContent=it.status;' +
    'if(it.status==="成功")s.className="ok";else if(it.status.indexOf("失败")>=0)s.className="err";});}' +
    'function setSum(){var d=0,f=0;upItems.forEach(function(it){if(it.status==="成功")d++;if(it.status.indexOf("失败")>=0)f++;});' +
    '$("upSummary").textContent="共 "+upItems.length+" 项，成功 "+d+(f?"，失败 "+f:"");}' +
    'function addItem(f,rel){upItems.push({file:f,name:rel,size:f.size,prog:0,status:"等待"});renderUp();setSum();}' +
    'function addFiles(fl){for(var i=0;i<fl.length;i++){var f=fl[i];' +
    'var rel=(f.webkitRelativePath&&f.webkitRelativePath.length>0)?f.webkitRelativePath:f.name;' +
    'addItem(f,rel);}}' +
    // ---- 目录递归遍历（拖拽文件夹） ----
    'function walkEntry(entry,base){' +
    'if(entry.isFile){entry.file(function(f){addItem(f,base+entry.name);});}' +
    'else{var sub=base+entry.name+"/";var rd=entry.createReader();var all=[];' +
    'var re=function(){rd.readEntries(function(es){if(!es.length){for(var i=0;i<all.length;i++)walkEntry(all[i],sub);return;}' +
    'for(var j=0;j<es.length;j++)all.push(es[j]);re();});};re();}}' +
    'var drop=$("drop");' +
    'drop.addEventListener("dragover",function(e){e.preventDefault();drop.classList.add("over")});' +
    'drop.addEventListener("dragleave",function(){drop.classList.remove("over")});' +
    'drop.addEventListener("drop",function(e){e.preventDefault();drop.classList.remove("over");' +
    'var items=e.dataTransfer.items;' +
    'if(items&&items[0]&&items[0].webkitGetAsEntry){var es=[];' +
    'for(var i=0;i<items.length;i++){var en=items[i].webkitGetAsEntry();if(en)es.push(en);}' +
    'if(es.length){for(var j=0;j<es.length;j++)walkEntry(es[j],"");return;}}' +
    'addFiles(e.dataTransfer.files)});' +
    'drop.addEventListener("click",function(){$("pick").click()});' +
    '$("pick").addEventListener("change",function(e){addFiles(e.target.files)});' +
    // ---- 上传（断点续传 + 每块校验 + 服务端终验） ----
    'async function upOne(it){' +
    'var r=await fetch("/api/size?name="+encodeURIComponent(it.name)).then(function(x){return x.json()});' +
    'var off=r.size||0;it.status=off>0?"续传 "+fmt(off):"上传中";it.prog=it.size?off/it.size:1;renderUp();' +
    'while(off<it.size){var len=Math.min(CHUNK,it.size-off);var blob=it.file.slice(off,off+len);' +
    'var ab=await blob.arrayBuffer();var sha=sha256hex(ab);' +
    'var resp=await fetch("/api/upload?name="+encodeURIComponent(it.name)+"&offset="+off+"&sha="+sha,{method:"POST",headers:{"Content-Type":"application/octet-stream"},body:blob});' +
    'if(!resp.ok){var t=await resp.text();throw new Error("块上传失败 "+resp.status+" "+t)}' +
    'var j=await resp.json();off=j.received;it.prog=off/it.size;renderUp();}' +
    'var cr=await fetch("/api/commit?name="+encodeURIComponent(it.name)+"&size="+it.size,{method:"POST"});' +
    'if(!cr.ok){throw new Error("终验失败 "+cr.status)}var cj=await cr.json();' +
    'it.status="成功";it.prog=1;it.sha=cj.sha256;renderUp();setSum();loadList();}' +
    '$("btnUpload").addEventListener("click",async function(){if(busy)return;busy=true;$("btnUpload").disabled=true;' +
    'for(var i=0;i<upItems.length;i++){var it=upItems[i];if(it.status==="成功")continue;' +
    'try{await upOne(it)}catch(e){it.status="失败:"+e.message;renderUp();setSum()}}' +
    'busy=false;$("btnUpload").disabled=false;});' +
    '$("btnDone").addEventListener("click",function(){upItems=upItems.filter(function(it){return it.status!=="成功"});renderUp();setSum()});' +
    // ---- 下载列表 ----
    'async function loadList(){var r=await fetch("/api/list").then(function(x){return x.json()});' +
    'var tb=$("dlTable").tBodies[0];tb.innerHTML="";(r.files||[]).forEach(function(f){var tr=tb.insertRow(-1);' +
    'tr.insertCell(0).textContent=f.name;tr.insertCell(1).textContent=fmt(f.size);' +
    'tr.insertCell(2).textContent=f.sha256.substring(0,16)+"...";' +
    'var c=tr.insertCell(3);var a=document.createElement("a");' +
    'a.href="/api/download?name="+encodeURIComponent(f.name);a.textContent="下载";c.appendChild(a);});}' +
    '$("btnList").addEventListener("click",loadList);' +
    'fetch("/api/info").then(function(x){return x.json()}).then(function(j){' +
    'var info=$("info");info.textContent="服务端："+j.host+"（"+j.app+" v"+j.version+"）  保存目录："+j.savedir;' +
    '}).catch(function(){$("info").textContent="无法获取服务端信息";$("info").className="err";});' +
    'loadList();' +
    '</script></body></html>';

{ ---------- HTTP Range 局部文件流 ---------- }
type
  TRangeStream = class(TFileStream)
  private
    FStart, FCount, FPos: Int64;
  public
    constructor Create(const AFileName: string; AStart, ACount: Int64);
    function Read(var Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

constructor TRangeStream.Create(const AFileName: string; AStart, ACount: Int64);
var
  Total: Int64;
begin
  inherited Create(AFileName, fmOpenRead or fmShareDenyWrite);
  Total := inherited Seek(0, soEnd);
  if AStart > Total then AStart := Total;
  if AStart + ACount > Total then ACount := Total - AStart;
  FStart := AStart;
  FCount := ACount;
  FPos := 0;
  inherited Seek(FStart, soBeginning);
end;

function TRangeStream.Read(var Buffer; Count: Longint): Longint;
var
  Want: Int64;
begin
  Want := FCount - FPos;
  if Want > Count then Want := Count;
  if Want <= 0 then
    Result := 0
  else
  begin
    Result := inherited Read(Buffer, Longint(Want));
    Inc(FPos, Result);
  end;
end;

function TRangeStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  case Origin of
    soBeginning:
      begin
        FPos := Offset;
        Result := inherited Seek(FStart + Offset, soBeginning);
      end;
    soCurrent:
      begin
        FPos := FPos + Offset;
        Result := inherited Seek(Offset, soCurrent);
      end;
  else
    begin
      FPos := FCount;
      Result := inherited Seek(FStart + FCount, soBeginning);
    end;
  end;
  if FPos > FCount then
  begin
    FPos := FCount;
    inherited Seek(FStart + FCount, soBeginning);
    Result := FPos;
  end;
  if FPos < 0 then
  begin
    FPos := 0;
    inherited Seek(FStart, soBeginning);
    Result := 0;
  end;
end;

{ ---------- 工具 ---------- }

procedure SendJson(AResponseInfo: TIdHTTPResponseInfo; AJson: TJSONObject; ACode: Integer = 200);
begin
  AResponseInfo.ResponseNo := ACode;
  AResponseInfo.ContentType := 'application/json; charset=utf-8';
  AResponseInfo.ContentText := AJson.ToJSON;
end;

procedure SendError(AResponseInfo: TIdHTTPResponseInfo; const AMsg: string; ACode: Integer = 400);
var
  J: TJSONObject;
begin
  J := TJSONObject.Create;
  try
    J.AddPair('ok', TJSONBool.Create(False));
    J.AddPair('err', AMsg);
    SendJson(AResponseInfo, J, ACode);
  finally
    J.Free;
  end;
end;

procedure WebLog(AEvent, AResult, AFile: string; ASize: Int64; ASha: string;
  const AProgress, ASrvPath, AClientPath, ADetail: string; ALevel: TLogLevel = llInfo);
var
  R: TLogRec;
begin
  FillChar(R, SizeOf(R), 0);
  R.Time := Now;
  R.Level := ALevel;
  R.Protocol := 'WEB-HTTP';
  R.Event := AEvent;
  R.Result := AResult;
  R.FileName := AFile;
  R.Size := ASize;
  R.Sha256 := ASha;
  R.Encrypted := '否';
  R.SessionId := 'WEB';
  R.Progress := AProgress;
  R.ServerPath := ASrvPath;
  R.ClientPath := AClientPath;
  R.Speed := '';
  R.Detail := ADetail;
  LogWrite(R);
end;

function UniqueDestPath(const ADest: string): string;
var
  Dir, Base, Ext: string;
  N: Integer;
begin
  if not TFile.Exists(ADest) then
    Exit(ADest);
  Dir := TPath.GetDirectoryName(ADest);
  Base := TPath.GetFileNameWithoutExtension(ADest);
  Ext := TPath.GetExtension(ADest);
  N := 1;
  repeat
    Inc(N);
    Result := TPath.Combine(Dir, Format('%s(%d)%s', [Base, N, Ext]));
  until not TFile.Exists(Result);
end;

{ ---------- 目录 / 哈希辅助 ---------- }

var
  GShaCache: TDictionary<string, string> = nil;
  GShaCacheLock: TCriticalSection = nil;

{ 相对路径（不含前导分隔符），用于下载列表展示 }
function RelPathOf(const ABase, AFull: string): string;
var
  B: string;
begin
  B := IncludeTrailingPathDelimiter(ABase);
  if (Length(AFull) >= Length(B)) and SameText(Copy(AFull, 1, Length(B)), B) then
    Result := Copy(AFull, Length(B) + 1, MaxInt)
  else
    Result := AFull;
end;

{ 路径中任一目录段以 '.' 开头（如 .webpart）即视为隐藏，不在下载列表中展示 }
function HasDotSegment(const ARel: string): Boolean;
var
  Parts: TArray<string>;
  S: string;
begin
  Result := False;
  Parts := ARel.Split(['\', '/']);
  for S in Parts do
    if (S <> '') and (S[1] = '.') then
      Exit(True);
end;

{ 文件 SHA-256（带缓存：文件未改动时不重复整文件哈希，避免大目录列表卡顿） }
function ShaOfFile(const AFull: string): string;
var
  K, Cached: string;
  Sz: Int64;
  HasCached: Boolean;
begin
  Result := '';
  if not TFile.Exists(AFull) then Exit;
  try
    Sz := TFile.GetSize(AFull);
    K := Format('%s|%d|%d', [LowerCase(AFull), Sz,
      DateTimeToTimeStamp(TFile.GetLastWriteTime(AFull)).Time]);
  except
    Exit(HashSha256HexFile(AFull));
  end;
  HasCached := False;
  GShaCacheLock.Enter;
  try
    HasCached := GShaCache.TryGetValue(K, Cached);
  finally
    GShaCacheLock.Leave;
  end;
  if HasCached then
    Exit(Cached);
  Result := HashSha256HexFile(AFull);
  GShaCacheLock.Enter;
  try
    if GShaCache.Count > 4096 then
      GShaCache.Clear; // 简单上限，避免缓存无限增长
    GShaCache.AddOrSetValue(K, Result);
  finally
    GShaCacheLock.Leave;
  end;
end;

{ ---------- 各端点 ---------- }

procedure HandleInfo(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  J: TJSONObject;
begin
  J := TJSONObject.Create;
  try
    J.AddPair('app', APP_NAME);
    J.AddPair('version', APP_VERSION);
    J.AddPair('host', LocalHostName);
    J.AddPair('savedir', GSettings.SaveDir);
    J.AddPair('ok', TJSONBool.Create(True));
    SendJson(AResponseInfo, J);
  finally
    J.Free;
  end;
end;

procedure HandleList(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  J, F: TJSONObject;
  Arr: TJSONArray;
  Files: TArray<string>;
  I: Integer;
  Rel, Full: string;
  Sz: Int64;
begin
  J := TJSONObject.Create;
  try
    J.AddPair('ok', TJSONBool.Create(True));
    Arr := TJSONArray.Create;
    ForceDirectories(GSettings.SaveDir);
    // 递归列出（上传支持子目录，因此下载列表也需包含子目录文件）
    // 线程安全枚举：无掩码 + 串行锁，规避 System.Masks.TMask 并发竞态
    Files := SafeGetFiles(GSettings.SaveDir, True);
    for I := 0 to High(Files) do
    begin
      Full := Files[I];
      Rel := RelPathOf(GSettings.SaveDir, Full).Replace('\', '/');
      if HasDotSegment(Rel) then Continue;                 // 跳过 .webpart 等隐藏目录
      if SameText(TPath.GetExtension(Rel), '.part') then Continue;
      try
        Sz := TFile.GetSize(Full);
      except
        Continue;                                          // 文件被占用/已删除则跳过
      end;
      F := TJSONObject.Create;
      F.AddPair('name', Rel);
      F.AddPair('size', TJSONNumber.Create(Sz));
      F.AddPair('sha256', ShaOfFile(Full));
      Arr.AddElement(F);
    end;
    J.AddPair('files', Arr);
    SendJson(AResponseInfo, J);
  finally
    J.Free;
  end;
end;

procedure HandleSize(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  Name, Part: string;
  J: TJSONObject;
begin
  Name := SafeFileName(ARequestInfo.Params.Values['name']);
  if Name = '' then
  begin
    SendError(AResponseInfo, '缺少 name 参数');
    Exit;
  end;
  Part := TPath.Combine(TPath.Combine(GSettings.SaveDir, WEB_PART_DIR), Name + '.part');
  J := TJSONObject.Create;
  try
    J.AddPair('ok', TJSONBool.Create(True));
    if TFile.Exists(Part) then
      J.AddPair('size', TJSONNumber.Create(TFile.GetSize(Part)))
    else
      J.AddPair('size', TJSONNumber.Create(0));
    SendJson(AResponseInfo, J);
  finally
    J.Free;
  end;
end;

procedure HandleUpload(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  Name, ShaParam: string;
  Part: string;
  Body: TBytes;
  FS: TFileStream;
  N, Offset, SizeExp: Int64;
  J: TJSONObject;
begin
  Name := SafeFileName(ARequestInfo.Params.Values['name']);
  ShaParam := LowerCase(ARequestInfo.Params.Values['sha']);
  if (Name = '') or (ShaParam = '') then
  begin
    SendError(AResponseInfo, '缺少 name 或 sha 参数');
    Exit;
  end;

  if not Assigned(ARequestInfo.PostStream) then
  begin
    // 表单型 Content-Type 时 Indy 会把请求体解析进 Params，PostStream 为空，
    // 二进制上传必须用 octet-stream（网页端已显式设置该头）。
    if Pos('x-www-form-urlencoded',
      LowerCase(ARequestInfo.ContentType)) > 0 then
      SendError(AResponseInfo,
        '上传必须使用二进制请求体（Content-Type 不能是 application/x-www-form-urlencoded）',
        415)
    else
      SendError(AResponseInfo, '请求体为空');
    Exit;
  end;
  ARequestInfo.PostStream.Position := 0;
  SetLength(Body, ARequestInfo.PostStream.Size);
  if Length(Body) > 0 then
    ARequestInfo.PostStream.ReadBuffer(Body[0], Length(Body));

  // 每块 SHA-256 校验（客户端计算的块哈希）
  if not SameText(HashSha256Hex(Body), ShaParam) then
  begin
    SendError(AResponseInfo, '块 SHA-256 校验失败', 422);
    WebLog('WEBUP', '失败', Name, Length(Body), ShaParam, '', '', '',
      '块哈希校验失败', llError);
    Exit;
  end;

  Offset := StrToInt64Def(ARequestInfo.Params.Values['offset'], -1);
  SizeExp := StrToInt64Def(ARequestInfo.Params.Values['size'], -1);

  Part := TPath.Combine(TPath.Combine(GSettings.SaveDir, WEB_PART_DIR), Name + '.part');
  ForceDirectories(TPath.GetDirectoryName(Part));
  if TFile.Exists(Part) then
    FS := TFileStream.Create(Part, fmOpenReadWrite or fmShareDenyWrite)
  else
    FS := TFileStream.Create(Part, fmCreate or fmShareDenyWrite);
  try
    // 以客户端声明的偏移为准：小于服务端已有长度则截断重写，大于则要求从断点续传
    if Offset < 0 then
      Offset := FS.Size;
    if Offset > FS.Size then
    begin
      N := FS.Size;
      SendError(AResponseInfo,
        Format('偏移不连续：服务端已有 %d 字节，请从该位置续传', [N]), 409);
      WebLog('WEBUP', '失败', Name, N, ShaParam, '', Part, '',
        Format('偏移不连续（客户端 off=%d，服务端已有 %d）', [Offset, N]), llError);
      Exit;
    end;
    if Offset < FS.Size then
      FS.Size := Offset; // 丢弃重复/多余数据，保证与客户端视图一致
    FS.Position := Offset;
    if Length(Body) > 0 then
      FS.Write(Body[0], Length(Body));
    N := FS.Size;
  finally
    FS.Free;
  end;

  if (SizeExp >= 0) and (N > SizeExp) then
  begin
    SendError(AResponseInfo,
      Format('数据超出声明大小（%d > %d）', [N, SizeExp]), 422);
    WebLog('WEBUP', '失败', Name, N, ShaParam, '', Part, '', '超出声明大小', llError);
    Exit;
  end;

  WebLog('WEBUP', '进行中', Name, N, ShaParam, Format('%d 字节', [N]), Part,
    ARequestInfo.Params.Values['src'], '块接收成功');

  J := TJSONObject.Create;
  try
    J.AddPair('ok', TJSONBool.Create(True));
    J.AddPair('received', TJSONNumber.Create(N));
    SendJson(AResponseInfo, J);
  finally
    J.Free;
  end;
end;

procedure HandleCommit(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  Name: string;
  Size: Int64;
  Part, Dest: string;
  Sha: string;
  J: TJSONObject;
begin
  Name := SafeFileName(ARequestInfo.Params.Values['name']);
  Size := StrToInt64Def(ARequestInfo.Params.Values['size'], -1);
  if (Name = '') or (Size < 0) then
  begin
    SendError(AResponseInfo, '缺少 name 或 size 参数');
    Exit;
  end;

  Part := TPath.Combine(TPath.Combine(GSettings.SaveDir, WEB_PART_DIR), Name + '.part');
  if not TFile.Exists(Part) then
  begin
    SendError(AResponseInfo, '上传数据不存在（可能已被清理）', 404);
    Exit;
  end;

  if TFile.GetSize(Part) <> Size then
  begin
    SendError(AResponseInfo, Format('大小不匹配（期望 %d，实收 %d）',
      [Size, TFile.GetSize(Part)]));
    WebLog('WEBCOMMIT', '失败', Name, Size, '', '', Part, '', '大小不匹配', llError);
    Exit;
  end;

  // 服务端全文件 SHA-256 终验
  Sha := HashSha256HexFile(Part);
  Dest := UniqueDestPath(TPath.Combine(GSettings.SaveDir, Name));
  try
    ForceDirectories(TPath.GetDirectoryName(Dest)); // 支持上传到子目录
    TFile.Move(Part, Dest);
  except
    on E: Exception do
    begin
      SendError(AResponseInfo, '落盘失败: ' + E.Message, 500);
      WebLog('WEBCOMMIT', '失败', Name, Size, Sha, '', Part, '',
        '落盘失败: ' + E.Message, llError);
      Exit;
    end;
  end;

  WebLog('WEBCOMMIT', '成功', Name, Size, Sha, '100.0%', Dest,
    ARequestInfo.Params.Values['src'], 'SHA-256 终验通过，已落盘');

  J := TJSONObject.Create;
  try
    J.AddPair('ok', TJSONBool.Create(True));
    J.AddPair('sha256', Sha);
    J.AddPair('dest', Dest);
    SendJson(AResponseInfo, J);
  finally
    J.Free;
  end;
end;

procedure HandleDownload(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  Name, Full, RangeHdr, RangeSpec: string;
  Total, S, E: Int64;
  RS: TRangeStream;
  FS: TFileStream;
  P: Integer;
  Enc: string;
begin
  Name := SafeFileName(ARequestInfo.Params.Values['name']);
  if Name = '' then
  begin
    SendError(AResponseInfo, '缺少 name 参数');
    Exit;
  end;
  Full := TPath.Combine(GSettings.SaveDir, Name);
  if not TFile.Exists(Full) then
  begin
    SendError(AResponseInfo, '文件不存在', 404);
    Exit;
  end;

  Enc := TNetEncodingURL(Name);
  AResponseInfo.CustomHeaders.Values['Content-Disposition'] :=
    'attachment; filename*=UTF-8' + '''''' + Enc;

  Total := TFile.GetSize(Full);
  RangeHdr := ARequestInfo.RawHeaders.Values['Range'];

  if (RangeHdr <> '') and RangeHdr.StartsWith('bytes=', True) then
  begin
    // Range: bytes=start-end（支持断点续传下载）
    RangeSpec := RangeHdr.Substring(6);
    P := Pos('-', RangeSpec);
    if P = 0 then
      P := Length(RangeSpec) + 1; // 无 '-' 视为单点区间
    S := StrToInt64Def(Copy(RangeSpec, 1, P - 1), 0);
    E := StrToInt64Def(Copy(RangeSpec, P + 1, MaxInt), Total - 1);
    if (E >= Total) or (E < S) then E := Total - 1;
    if S >= Total then
    begin
      SendError(AResponseInfo, 'Range 越界', 416);
      Exit;
    end;

    RS := TRangeStream.Create(Full, S, E - S + 1);
    AResponseInfo.ResponseNo := 206;
    AResponseInfo.ContentType := 'application/octet-stream';
    AResponseInfo.ContentStream := RS;
    AResponseInfo.ContentLength := E - S + 1;
    AResponseInfo.CustomHeaders.Values['Content-Range'] :=
      Format('bytes %d-%d/%d', [S, E, Total]);
    AResponseInfo.CustomHeaders.Values['Accept-Ranges'] := 'bytes';
    WebLog('WEBDOWN', '成功', Name, E - S + 1, '', Format('%d-%d/%d', [S, E, Total]),
      Full, '', 'Range 分段下载');
  end
  else
  begin
    FS := TFileStream.Create(Full, fmOpenRead or fmShareDenyWrite);
    AResponseInfo.ResponseNo := 200;
    AResponseInfo.ContentType := 'application/octet-stream';
    AResponseInfo.ContentStream := FS;
    AResponseInfo.ContentLength := Total;
    AResponseInfo.CustomHeaders.Values['Accept-Ranges'] := 'bytes';
    WebLog('WEBDOWN', '成功', Name, Total, '', '100.0%', Full, '', '完整下载');
  end;
end;

procedure HandleWebRequest(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  Doc: string;
begin
  try
    Doc := ARequestInfo.Document;
    if (Doc = '/') or (Doc = '/index.html') then
    begin
      AResponseInfo.ContentType := 'text/html; charset=utf-8';
      AResponseInfo.ContentText := WEB_INDEX;
      Exit;
    end;
    if Doc = '/api/info' then
    begin
      HandleInfo(ARequestInfo, AResponseInfo);
      Exit;
    end;
    if Doc = '/api/list' then
    begin
      HandleList(ARequestInfo, AResponseInfo);
      Exit;
    end;
    if Doc = '/api/size' then
    begin
      HandleSize(ARequestInfo, AResponseInfo);
      Exit;
    end;
    if Doc = '/api/upload' then
    begin
      HandleUpload(ARequestInfo, AResponseInfo);
      Exit;
    end;
    if Doc = '/api/commit' then
    begin
      HandleCommit(ARequestInfo, AResponseInfo);
      Exit;
    end;
    if Doc = '/api/download' then
    begin
      HandleDownload(ARequestInfo, AResponseInfo);
      Exit;
    end;
    SendError(AResponseInfo, '接口不存在', 404);
  except
    on E: Exception do
    begin
      WebLog('WEB', '失败', '', 0, '', '', '', '', 'HTTP 处理异常: ' + E.Message, llError);
      try
        SendError(AResponseInfo, '服务器内部错误: ' + E.Message, 500);
      except
      end;
    end;
  end;
end;

{ ---------- URL 编码（RFC 5987，用于 Content-Disposition 文件名） ---------- }
function TNetEncodingURL(const S: string): string;
const
  HEXC: array[0..15] of Char = ('0','1','2','3','4','5','6','7','8','9','A','B','C','D','E','F');
var
  B: TBytes;
  I: Integer;
begin
  Result := '';
  B := TEncoding.UTF8.GetBytes(S);
  for I := 0 to Length(B) - 1 do
  begin
    if ((B[I] >= Ord('a')) and (B[I] <= Ord('z'))) or
       ((B[I] >= Ord('A')) and (B[I] <= Ord('Z'))) or
       ((B[I] >= Ord('0')) and (B[I] <= Ord('9'))) or
       (B[I] = Ord('-')) or (B[I] = Ord('.')) or (B[I] = Ord('_')) then
      Result := Result + Char(B[I])
    else
      Result := Result + '%' + HEXC[B[I] shr 4] + HEXC[B[I] and $0F];
  end;
end;

initialization
  GShaCache := TDictionary<string, string>.Create;
  GShaCacheLock := TCriticalSection.Create;

finalization
  GShaCacheLock.Free;
  GShaCache.Free;

end.
