# Keeps overnight.ps1 alive. If it dies (and no stop file), restart it. Windows PowerShell.
$d = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path; $here = "$d\tools\scout"
$stop = "$here\stop_overnight.txt"; $wlog = "$d\scout\watchdog_log.txt"
function Say($m) { Add-Content $wlog ("{0}  {1}" -f (Get-Date -Format "MM-dd HH:mm:ss"), $m) }
Say "watchdog started"
while (-not (Test-Path $stop)) {
  $alive = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like '*overnight.ps1*' }).Count
  if ($alive -eq 0 -and -not (Test-Path $stop)) {
    Say "overnight.ps1 not running - restarting it"
    Start-Process powershell.exe -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","$here\overnight.ps1","-Target","50" -WindowStyle Hidden
    Start-Sleep -Seconds 35
  }
  Start-Sleep -Seconds 20
}
Say "watchdog stopping (stop file present)"
