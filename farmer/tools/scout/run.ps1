# Scout driver: for one night, plays each difficulty with no units placed, standing on the route,
# so the logger (scout.ps1) can read the first waves' enemies. Windows PowerShell 5.1.
param([int]$World = 1, [int]$Night = 1, [string]$Diffs = "Easy,Medium,Hard,Impossible,Nightmare", [int]$WalkMs = 2600, [int]$MaxMatchSec = 420)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here "rbx.ps1")
. (Join-Path $here "readlib.ps1")
$root = Split-Path -Parent (Split-Path -Parent $here)
$log = Join-Path $root "scout\run_log.txt"; $now = Join-Path $root "scout\now.txt"; $stop = Join-Path $here "stop_run.txt"
Remove-Item $stop -ErrorAction SilentlyContinue
function Say($m) { Add-Content $log ("{0}  {1}" -f (Get-Date -Format "HH:mm:ss"), $m) }
function Halt { return (Test-Path $stop) }
function Texts { if (-not (Rbx-Front)) { throw "Roblox is not in front" }; $o = Rbx-Origin; $b = Rbx-Grab 0 0 $o[2] $o[3]; $pre = [Pre]::White($b, 1); $b.Dispose(); $l = Ocr-Lines $pre; $pre.Dispose(); return (($l | ForEach-Object { $_[3] }) -join " | ") }
function Screen { $t = Texts
  if ($t -match '(?i)[WN]ave\s*\d+\s*/\s*\d+') { return "match" }
  if ($t -match '(?i)CHOOSE\s*GAME') { return "choose" }
  if ($t -match '(?i)STARTING\s*IN') { return "elevator" }
  if ($t -match '(?i)PLAY\s*AGAIN|YOU\s*(LOST|LOSE|WIN|WON)|DEFEAT|VICTORY|GAME\s*OVER') { return "end:" + $t.Substring(0, [math]::Min(160, $t.Length)) }
  return "other:" + $t.Substring(0, [math]::Min(120, $t.Length)) }
function ToElevator {
  for ($try = 1; $try -le 4; $try++) { if (Halt) { return $false }
    Say "walking to the elevator (try $try)"
    Rbx-Move 1700 700; Rbx-Hold 65 3500; Start-Sleep -Milliseconds 300
    for ($k = 0; $k -lt 3; $k++) { Rbx-Hold 83 6500; Start-Sleep -Milliseconds 500
      for ($w = 0; $w -lt 12; $w++) { $s = Screen; if ($s -eq "elevator" -or $s -eq "choose") { return $true }; if ($w -eq 3 -and $s -notmatch '^elevator') { break }; Start-Sleep -Milliseconds 700 }
      Rbx-Hold 87 5000; Start-Sleep -Milliseconds 300 }
    # reset character and try again from spawn
    Rbx-Key 27; Start-Sleep -Milliseconds 700; Rbx-Key 82; Start-Sleep -Milliseconds 500; Rbx-Key 13; Start-Sleep -Seconds 7 }
  return $false }
function WaitFor($want, $sec) { $end = (Get-Date).AddSeconds($sec); while ((Get-Date) -lt $end) { if (Halt) { return $false }; $s = Screen; if ($s -like "$want*") { return $true }; Start-Sleep -Milliseconds 900 }; return $false }
$arrows = @{ Easy = @(0, 0); Medium = @(1, 0); Hard = @(2, 0); Impossible = @(0, 2); Nightmare = @(0, 1) }
[void](Rbx-Find)
Say "scout run: world $World night $Night, difficulties $Diffs"
foreach ($diff in ($Diffs -split ',')) { if (Halt) { break }
  $s = Screen; Say "screen: $s"
  if ($s -like "end*") { Rbx-Click 1460 1142; Start-Sleep -Seconds 4; $s = Screen; Say "after pressing the left end button: $s" }
  if ($s -eq "match") { Say "a match is still running, waiting for it to end"; $t0 = Get-Date; while ((Screen) -eq "match" -and ((Get-Date) - $t0).TotalSeconds -lt $MaxMatchSec) { Start-Sleep -Seconds 3 }; Start-Sleep -Seconds 6; $s = Screen; Say "screen: $s"; if ($s -like "end*") { Rbx-Click 1460 1142; Start-Sleep -Seconds 4; $s = Screen } }
  if ($s -ne "choose") { if ($s -ne "elevator") { if (-not (ToElevator)) { Say "could not reach the elevator, stopping"; break } }; if (-not (WaitFor "choose" 40)) { Say "Choose Game did not appear, stopping"; break } }
  Start-Sleep -Milliseconds 800
  Rbx-Click ($(if ($World -eq 1) { 1662 } else { 1784 })) 474; Start-Sleep -Milliseconds 1200
  Rbx-Click 2366 ([int](430 + ($Night - 1) * 65.5)); Start-Sleep -Milliseconds 700
  $a = $arrows[$diff]; for ($i = 0; $i -lt $a[0]; $i++) { Rbx-Click 2530 905; Start-Sleep -Milliseconds 450 }; for ($i = 0; $i -lt $a[1]; $i++) { Rbx-Click 2200 905; Start-Sleep -Milliseconds 450 }
  Rbx-Move 1700 1250; Start-Sleep -Milliseconds 400; $ct = Texts; $shown = if ($ct -match '(?i)(Easy|Medium|Hard|Impossible|Nightmare)') { $Matches[1] } else { "?" }
  Say "asked for $diff, the screen shows $shown"
  if ($shown -ne "?" -and $shown -ne $diff) { Say "difficulty did not match, skipping this one"; continue }
  Set-Content $now "$World-$Night,$diff" -Encoding UTF8
  Rbx-Click 2364 996
  if (-not (WaitFor "match" 45)) { Say "match did not start for $diff"; continue }
  Say "match started ($diff)"; Start-Sleep -Seconds 2
  Rbx-Move 1700 1300; Rbx-Hold 87 $WalkMs
  $t0 = Get-Date; $last = ""; while (((Get-Date) - $t0).TotalSeconds -lt $MaxMatchSec) { if (Halt) { break }; Start-Sleep -Seconds 4; $s = Screen; if ($s -ne "match") { Start-Sleep -Seconds 3; $s = Screen; if ($s -ne "match") { break } } }
  Say "match over for $diff after $([int]((Get-Date) - $t0).TotalSeconds) s, screen: $s"
  Remove-Item $now -ErrorAction SilentlyContinue; Start-Sleep -Seconds 5 }
Remove-Item $now -ErrorAction SilentlyContinue
Say "scout run finished"
