# Waits until every account has reached the target, then does a clean restart:
# stop farmer + watchdog, close every Roblox client, archive the win counts, start again from zero.
param([int]$Target = 50)
$d = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path; $here = "$d\tools\scout"
$winsf = "$d\scout\overnight_wins.txt"; $stop = "$here\stop_overnight.txt"; $flog = "$d\scout\fresh_log.txt"
function Say($m) { Add-Content $flog ("{0}  {1}" -f (Get-Date -Format "MM-dd HH:mm:ss"), $m) }
function Running($pat) { @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match $pat }) }
Say "waiting for all four accounts to reach $Target wins"
while ($true) {
  if (Test-Path "$here\cancel_fresh.txt") { Say "cancelled"; exit }
  $ok = $false
  try { $rows = @(Get-Content $winsf -ErrorAction Stop | Where-Object { $_ -match '\|' }); if ($rows.Count -ge 4) { $ok = (@($rows | Where-Object { [int](($_ -split '\|')[1]) -lt $Target }).Count -eq 0) } } catch {}
  if ($ok) { break }
  Start-Sleep -Seconds 5
}
Say "all reached $Target : $((Get-Content $winsf) -join '  ')"
Set-Content $stop "stop"
for ($i = 0; $i -lt 240 -and (Running 'overnight\.ps1').Count -gt 0; $i++) { Start-Sleep -Milliseconds 500 }
Running 'overnight\.ps1|watchdog\.ps1|launch_alt\.ps1|play\.ps1' | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $d "FNTD Macro.exe") } | Stop-Process -Force -ErrorAction SilentlyContinue
Get-Process RobloxPlayerBeta, RobloxCrashHandler -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 3
$tag = Get-Date -Format "MMdd_HHmm"
Copy-Item $winsf "$d\scout\wins_finished_$tag.txt" -Force -ErrorAction SilentlyContinue
Remove-Item $winsf, "$d\scout\alts_running.txt" -Force -ErrorAction SilentlyContinue
Remove-Item $stop -Force -ErrorAction SilentlyContinue
Say "closed everything, counts archived to wins_finished_$tag.txt, starting fresh"
Start-Process powershell.exe -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","$here\overnight.ps1","-Target","$Target" -WindowStyle Hidden
Start-Sleep -Seconds 5
Start-Process powershell.exe -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","$here\watchdog.ps1" -WindowStyle Hidden
Say "fresh farmer and watchdog started"
