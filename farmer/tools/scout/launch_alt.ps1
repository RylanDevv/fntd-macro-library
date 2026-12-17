param(
  [Parameter(Mandatory=$true)][string]$Dir,
  [string]$Name = "alt",
  [string]$Exe = "C:\Program Files\Google\Chrome\Application\chrome.exe",
  [string]$Place = "105214520989640",
  [int]$WaitSec = 110,
  [int]$Tries = 3
)
$d = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path; $here = "$d\tools\scout"; $tools = "$d\tools"
$flog = "$d\scout\launch_log.txt"
Add-Type -Namespace '' -Name LW -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr h,int c);' -ErrorAction SilentlyContinue
function MinimizeRbx { foreach ($p in (Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })) { [void][LW]::ShowWindow($p.MainWindowHandle, 6) } }
function Say($m) { $line = ("{0}  [{1}] {2}" -f (Get-Date -Format "HH:mm:ss"), $Name, $m); Add-Content $flog $line; Write-Host $line }

# --- count Roblox clients that actually have a window (not deadlocked) ---
function RbxWinPids { @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { $_.Id }) }
function RbxAllPids { @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }) }
function KillBrowser($dir) {
  Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine.Contains($dir) } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}
function Unlock { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$tools\multi.ps1" -Action unlock 2>&1 | Out-Null }
function HolderRunning { @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like '*hold.ps1*' }).Count -gt 0 }

# --- ensure the singleton-mutex holder is running (lets several clients coexist) ---
if (-not (HolderRunning)) {
  Start-Process powershell.exe -ArgumentList "-NoProfile","-WindowStyle","Hidden","-ExecutionPolicy","Bypass","-File","$tools\hold.ps1" -WindowStyle Hidden
  Start-Sleep -Seconds 2
  Say "started mutex holder"
}

for ($t = 1; $t -le $Tries; $t++) {
  $before = @(RbxWinPids)
  $beforeAll = @(RbxAllPids)
  if ($before.Count -gt 0) { Unlock; Start-Sleep -Milliseconds 800 }
  MinimizeRbx   # free the foreground so the browser can take focus to press Play
  KillBrowser $Dir; Start-Sleep -Milliseconds 700
  $stamp = Get-Date
  Say "try $t/$Tries : launching browser ($($before.Count) client-windows already up)"
  $args = "--user-data-dir=`"$Dir`" --no-first-run --no-default-browser-check --force-renderer-accessibility --hide-crash-restore-bubble --new-window `"https://www.roblox.com/games/$Place`""
  Start-Process -FilePath $Exe -ArgumentList $args | Out-Null

  # press Play on the game page
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$here\..\play.ps1" -Dir $Dir -WaitSec 75 -Place $Place 2>&1 | Out-Null
  $res = ""
  if (Test-Path "$tools\play_out.txt") { $res = (Get-Content "$tools\play_out.txt" -Raw) }
  if ($res -notmatch 'launched') {
    Say "play.ps1 did not launch ($(($res -split "`n" | Select-Object -Last 1)))"
    KillBrowser $Dir
    if ($t -lt $Tries) { Start-Sleep -Seconds 4; continue } else { Say "RESULT fail-noplay"; return }
  }

  # wait for a NEW client to get a real window (i.e. not stuck in the mutex-wait deadlock)
  $deadline = (Get-Date).AddSeconds($WaitSec); $newPid = 0
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 2
    $nowWin = @(RbxWinPids)
    $fresh = $nowWin | Where-Object { $before -notcontains $_ }
    if ($fresh.Count -gt 0) { $newPid = $fresh[0]; break }
    # detect the updater-ran-instead case (different release channel)
    $inst = Get-ChildItem "$env:LOCALAPPDATA\Roblox\logs" -Filter 'RobloxPlayerInstaller_*.log' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $stamp }
    if ($inst) { Say "Roblox ran its UPDATER (different release channel) - will retry clean"; break }
  }

  if ($newPid -gt 0) {
    Start-Sleep -Seconds 8
    Unlock; Start-Sleep -Seconds 3; Unlock
    KillBrowser $Dir
    # confirm the window is still alive (didn't crash during unlock)
    Start-Sleep -Seconds 2
    if ((RbxWinPids) -contains $newPid) {
      $mb = [int]((Get-Process -Id $newPid -ErrorAction SilentlyContinue).WorkingSet64/1MB)
      $reg = "$d\scout\alts_running.txt"
      $keep = @(); if (Test-Path $reg) { $keep = @(Get-Content $reg | Where-Object { $_ -and ($_ -split '\|')[0] -ne $Name }) }
      $keep += "$Name|$Dir|$newPid"
      Set-Content $reg $keep -Encoding UTF8
      Say "RESULT ok pid=$newPid ram=${mb}MB"
      return
    } else {
      Say "client $newPid died during unlock, retrying"
    }
  } else {
    Say "no window appeared in ${WaitSec}s (deadlock or updater) - killing the stuck client(s) and retrying"
  }

  # cleanup stuck/new clients before retry: kill any Roblox pid not present before
  foreach ($p in (RbxAllPids)) { if ($beforeAll -notcontains $p) { Stop-Process -Id $p -Force -ErrorAction SilentlyContinue } }
  KillBrowser $Dir
  Start-Sleep -Seconds 4
}
Say "RESULT fail-nowindow"
