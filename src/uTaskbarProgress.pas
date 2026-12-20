unit uTaskbarProgress;

{ Windows 7/10/11 任务栏按钮进度（ITaskbarList3）。
  纯系统 API 封装，不创建任何界面控件，也不依赖第三方库。
  主线程由 VCL 完成 COM 初始化，本单元只做一次 CoCreateInstance 缓存。 }

interface

uses
  Winapi.Windows;

const
  TBPF_NOPROGRESS    = 0;
  TBPF_INDETERMINATE = 1;
  TBPF_NORMAL        = 2;
  TBPF_ERROR         = 4;   // 与 Winapi.ShlObj 官方定义一致（旧值 3 无效）
  TBPF_PAUSED        = 8;

{ AState: TBPF_* ; APercent: 0..100（仅 TBPF_NORMAL 使用） }
procedure TaskbarProgress(AWnd: HWND; AState, APercent: Integer);

{ 诊断用：返回 CoCreateInstance / HrInit / SetProgressState / SetProgressValue 的 HRESULT }
procedure TaskbarProgressDiag(AWnd: HWND; AState, APercent: Integer;
  out HrCreate, HrInit, HrState, HrValue: HRESULT);

implementation

uses
  Winapi.ActiveX, Winapi.ShlObj;

{ 直接使用 RTL 的 ITaskbarList3 / IID_ITaskbarList3 / CLSID_TaskbarList。
  旧版本单元自写的 IID 少了几位，CoCreateInstance 拿到的是错误接口：
  HRESULT 仍为 S_OK，但调用落在错误 vtable 槽位，任务栏毫无反应。 }

var
  GTaskbar: ITaskbarList3 = nil;
  GTried: Boolean = False;

function GetTaskbarWithHr(AOutHrCreate, AOutHrInit: PHResult): ITaskbarList3;
var
  Hr: HRESULT;
begin
  if not GTried then
  begin
    GTried := True;
    Hr := CoCreateInstance(CLSID_TaskbarList, nil, CLSCTX_INPROC_SERVER,
      IID_ITaskbarList3, GTaskbar);
    if AOutHrCreate <> nil then AOutHrCreate^ := Hr;
    if Hr = 0 then
    begin
      Hr := GTaskbar.HrInit;
      if AOutHrInit <> nil then AOutHrInit^ := Hr;
      if Hr <> 0 then GTaskbar := nil;
    end
    else if AOutHrInit <> nil then AOutHrInit^ := 0;
  end
  else
  begin
    if AOutHrCreate <> nil then AOutHrCreate^ := 0;
    if AOutHrInit <> nil then AOutHrInit^ := 0;
  end;
  Result := GTaskbar;
end;

function GetTaskbar: ITaskbarList3;
begin
  Result := GetTaskbarWithHr(nil, nil);
end;

procedure TaskbarProgress(AWnd: HWND; AState, APercent: Integer);
var
  T: ITaskbarList3;
begin
  if AWnd = 0 then Exit;
  T := GetTaskbar;
  if T = nil then Exit;
  T.SetProgressState(AWnd, AState);
  if AState = TBPF_NORMAL then
  begin
    if APercent < 0 then APercent := 0;
    if APercent > 100 then APercent := 100;
    T.SetProgressValue(AWnd, APercent, 100);
  end;
end;

procedure TaskbarProgressDiag(AWnd: HWND; AState, APercent: Integer;
  out HrCreate, HrInit, HrState, HrValue: HRESULT);
var
  T: ITaskbarList3;
begin
  HrCreate := 0; HrInit := 0; HrState := 0; HrValue := 0;
  if AWnd = 0 then Exit;
  T := GetTaskbarWithHr(@HrCreate, @HrInit);
  if T = nil then Exit;
  HrState := T.SetProgressState(AWnd, AState);
  if AState = TBPF_NORMAL then
  begin
    if APercent < 0 then APercent := 0;
    if APercent > 100 then APercent := 100;
    HrValue := T.SetProgressValue(AWnd, APercent, 100);
  end;
end;

end.
