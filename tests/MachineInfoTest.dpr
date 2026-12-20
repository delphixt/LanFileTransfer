program MachineInfoTest;
{$APPTYPE CONSOLE}
uses System.SysUtils, uMachineInfo;
var M: TMachineInfo;
begin
  M := GetMachineInfo;
  Writeln('HostName : ', M.HostName);
  Writeln('IPs      : ', StringReplace(M.IPs, #13#10, ' | ', [rfReplaceAll]));
  Writeln('MACs     : ', StringReplace(M.MACs, #13#10, ' | ', [rfReplaceAll]));
  Writeln('Masks    : ', StringReplace(M.Masks, #13#10, ' | ', [rfReplaceAll]));
  Writeln('Gateways : ', StringReplace(M.Gateways, #13#10, ' | ', [rfReplaceAll]));
  Writeln('PrimaryIP: ', M.PrimaryIP);
  Writeln('CPU      : ', StringReplace(M.CPU, #13#10, ' | ', [rfReplaceAll]));
  Writeln('OS       : ', M.OSVersion);
  Writeln('Memory   : ', M.TotalMem);
end.
