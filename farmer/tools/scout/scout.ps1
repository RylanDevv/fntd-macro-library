# Passive enemy logger. Only looks at the Roblox window, only while it is the front window, and keeps no pictures:
# it stores just the wave number and "enemy name, max health" lines it could read.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here "rbx.ps1")
. (Join-Path $here "readlib.ps1")
$root = Split-Path -Parent (Split-Path -Parent $here)
$csv = Join-Path $root "scout\enemies.csv"; $stat = Join-Path $root "scout\status.txt"; $stop = Join-Path $here "stop.txt"; $ini = Join-Path $root "settings.ini"
Remove-Item $stop -ErrorAction SilentlyContinue
if (-not (Test-Path $csv)) { Set-Content $csv "time,stage,difficulty,wave,enemy,max_health" -Encoding UTF8 }
$seen = @{}; foreach ($l in (Get-Content $csv | Select-Object -Skip 1)) { $p = $l -split ','; if ($p.Count -ge 6) { $seen["$($p[1])|$($p[2])|$($p[3])|$($p[4])|$($p[5])"] = 1 } }
$diffs = "Easy","Medium","Hard","Impossible","Nightmare"
function Stage { $nf = Join-Path $root "scout\now.txt"; if (Test-Path $nf) { $q = ((Get-Content $nf -Raw).Trim() -split ","); if ($q.Count -ge 2) { return @($q[0], $q[1]) } }; $prof = "?"; $diff = "?"; try { $lines = Get-Content $ini; $m = $lines | Where-Object { $_ -match '^profile=' } | Select-Object -First 1; if ($m) { $prof = ($m -split '=', 2)[1] }
    $dl = $lines | Where-Object { $_ -match ("^" + [regex]::Escape($prof) + "_diff=") } | Select-Object -First 1; if ($dl) { $i = [int](($dl -split '=', 2)[1]); if ($i -ge 1 -and $i -le 5) { $diff = $diffs[$i - 1] } else { $diff = "$i" } } } catch {}; return @($prof, $diff) }
$frames = 0; $reads = 0; $added = 0; $lastWave = ""
while (-not (Test-Path $stop)) {
  Start-Sleep -Milliseconds 900
  try {
    $p = @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }); if ($p.Count -ne 1) { continue }
    $script:Rbx = $p[0].MainWindowHandle
    if ([RB]::GetForegroundWindow() -ne $script:Rbx) { continue }
    $o = Rbx-Origin; if ($o[2] -lt 800) { continue }
    $bmp = Rbx-Grab 0 0 $o[2] $o[3]; $frames++
    $r = Read-Frame $bmp 2; $bmp.Dispose()
    if ($r.wave) { $lastWave = $r.wave }
    if ($r.enemies.Count -and $lastWave) { $reads++; $st = Stage
      foreach ($e in $r.enemies) { $name = ($e[0] -replace ',', ' ').Trim(); $max = ($e[2] -replace ',', '')
        if ($max -notmatch '^\d+(\.\d+)?[kK]?$') { continue }
        $key = "$($st[0])|$($st[1])|$lastWave|$name|$max"; if (-not $seen.ContainsKey($key)) { $seen[$key] = 1; Add-Content $csv ("{0},{1},{2},{3},{4},{5}" -f (Get-Date -Format s), $st[0], $st[1], $lastWave, $name, $max); $added++ } } }
    if ($frames % 20 -eq 0) { Set-Content $stat ("{0}  frames {1}, frames with enemies {2}, new lines {3}, last wave {4}" -f (Get-Date -Format s), $frames, $reads, $added, $lastWave) }
  } catch { Set-Content $stat ("{0}  error: {1}" -f (Get-Date -Format s), $_.Exception.Message) }
}

