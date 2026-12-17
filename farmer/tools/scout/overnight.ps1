# Overnight 4-account farmer for Five Nights TD Legacy. Windows PowerShell 5.1 only.
# One orchestrator owns the foreground. Screens are recognised with the macro's own pixel signatures.
param([int]$Target = 50, [int]$MaxMin = 720)
$ErrorActionPreference = 'Continue'
$d = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path; $here = "$d\tools\scout"; $tools = "$d\tools"
. "$here\rbx.ps1"; . "$here\readlib.ps1"
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class PreG { public static Bitmap Mask(Bitmap src, int up, int mode) { int W = src.Width, H = src.Height; var d = src.LockBits(new Rectangle(0,0,W,H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb); byte[] px = new byte[d.Stride*H]; Marshal.Copy(d.Scan0, px, 0, px.Length); src.UnlockBits(d);
  var dst = new Bitmap(W*up, H*up, PixelFormat.Format32bppArgb); var e = dst.LockBits(new Rectangle(0,0,W*up,H*up), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); byte[] o = new byte[e.Stride*H*up];
  for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int i = y*d.Stride + x*4; int B = px[i], G = px[i+1], R = px[i+2]; bool hit = mode == 0 ? (G > 165 && R < 135 && B < 135) : (R > 215 && G > 215 && B > 215); byte v = hit ? (byte)0 : (byte)255;
    for (int yy = 0; yy < up; yy++) for (int xx = 0; xx < up; xx++) { int j = (y*up+yy)*e.Stride + (x*up+xx)*4; o[j] = v; o[j+1] = v; o[j+2] = v; o[j+3] = 255; } }
  Marshal.Copy(o, 0, e.Scan0, o.Length); dst.UnlockBits(e); return dst; } }
"@
Add-Type -Namespace '' -Name OW -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
[DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr l);
[DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
[StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rt,B; }
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int w, int hh, uint f);
public delegate bool EnumProc(IntPtr h, IntPtr l);
"@
$log = "$d\scout\overnight_log.txt"; $events = "$d\scout\overnight_events.txt"; $statusf = "$d\scout\overnight_status.txt"
$winsf = "$d\scout\overnight_wins.txt"; $stop = "$here\stop_overnight.txt"; $dbg = "$d\scout\debug"
New-Item -ItemType Directory -Force $dbg | Out-Null
function Append($f, $l) { try { $fs = New-Object IO.FileStream($f, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite); $b = [Text.Encoding]::UTF8.GetBytes($l + "`r`n"); $fs.Write($b, 0, $b.Length); $fs.Close() } catch {} }
function Say($m, $ev = $true) { $l = ("{0}  {1}" -f (Get-Date -Format "MM-dd HH:mm:ss"), $m); Append $log $l; if ($ev) { Append $events $l } }

# Accounts come from alts_registry.txt in the app folder: one line per account,  Name|folder|slot
#   Name   = any label you like (used in the logs)
#   folder = the browser profile folder for that account, e.g. alts\alt1
#   slot   = hotbar slot (1-5) that holds the unit to place, used if it cannot be detected
$accounts = @()
$regFile = Join-Path $d "alts_registry.txt"
if (-not (Test-Path $regFile)) { Write-Host "alts_registry.txt is missing. Copy alts_registry.example.txt to alts_registry.txt and fill it in."; exit 1 }
foreach ($line in (Get-Content $regFile)) {
  $line = $line.Trim(); if (-not $line -or $line.StartsWith('#')) { continue }
  $p = $line -split '\|'; if ($p.Count -lt 2) { continue }
  $dir = $p[1].Trim(); if (-not [IO.Path]::IsPathRooted($dir)) { $dir = Join-Path $d $dir }
  $slot = 2; if ($p.Count -ge 3 -and $p[2].Trim() -match '^[1-5]$') { $slot = [int]$p[2].Trim() }
  $accounts += [ordered]@{ name = $p[0].Trim(); dir = $dir; defSlot = $slot }
}
if ($accounts.Count -lt 1) { Write-Host "alts_registry.txt has no accounts in it."; exit 1 }
function ResetMatch($a) { $a.altUp=$false; $a.fallbacks=0; $a.queue=@(); $a.placed=@(); $a.slot=0; $a.speed=$false; $a.lastBase=100; $a.noMoney=0; $a.lastBlind=[datetime]::MinValue; $a.matchSince=$null; $a.lastWave='' }
foreach ($a in $accounts) { $a.rpid=0; $a.h=[IntPtr]::Zero; $a.phase='?'; $a.wins=0; $a.losses=0; $a.needBoot=$true; $a.lastProgress=Get-Date; $a.unknown=0; $a.lobby=0; $a.bootFails=0; $a.relaunches=0; $a.boots=0; $a.endAt=[datetime]::MinValue; $a.chooseAt=[datetime]::MinValue; $a.retryAt=[datetime]::MinValue; $a.reconAt=[datetime]::MinValue; $a.recons=0; $a.bootWait=0; $a.missed=0; $a.graceUntil=[datetime]::MinValue; ResetMatch $a }
if (Test-Path $winsf) { foreach ($line in (Get-Content $winsf)) { $p = $line -split '\|'; $a = $accounts | Where-Object { $_.name -eq $p[0] } | Select-Object -First 1; if ($a -and $p.Count -ge 3) { $a.wins=[int]$p[1]; $a.losses=[int]$p[2] } } }

$Sigs = @{
  choose = @(@(1542,465,'B'),@(1690,465,'B'),@(1616,392,'B'),@(1616,538,'B'),@(1500,465,'K'),@(1000,1250,'K'),@(2210,1000,'K'))
  vote   = @(@(2366,950,'G'),@(2366,1042,'G'),@(2366,965,'K'),@(2210,1000,'K'),@(1000,1250,'K'))
  match  = @(@(1060,192,'K'),@(1100,192,'G'),@(1100,156,'K'))
  end    = @(@(1265,1142,'g'),@(1659,1142,'g'),@(1781,1142,'R'),@(2175,1142,'R'),@(1460,1105,'g'))
  lobby  = @(@(95,1275,'W'),@(3300,1262,'K'),@(3300,1300,'K'))
}
function Kind($bmp, $x, $y) { $c = $bmp.GetPixel($x, $y); $r=$c.R; $g=$c.G; $b=$c.B
  if ($r -lt 45 -and $g -lt 45 -and $b -lt 45) { return 'K' }
  if ($g -gt 180 -and $b -lt 140 -and ($g - $r) -gt 50) { return 'G' }
  if ($g -ge 80 -and $g -le 200 -and $r -lt 70 -and $b -lt 70) { return 'g' }
  if ($r -gt 170 -and $g -lt 90 -and $b -lt 90) { return 'R' }
  if ($r -gt 205 -and $g -gt 205 -and $b -gt 205) { return 'W' }
  if ($r -gt 200 -and $g -gt 170 -and $b -lt 110) { return 'Y' }
  if ($b -gt 180 -and $g -gt 120 -and $r -lt 90) { return 'C' }
  return '.' }
function SigOn($bmp, $name) { foreach ($p in $Sigs[$name]) { $k = Kind $bmp $p[0] $p[1]; if (-not ($k -ceq $p[2] -or ($p[2] -ceq 'B' -and ($k -ceq 'W' -or $k -ceq 'G')))) { return $false } }; return $true }
function SigDump($bmp) { $o = @(); foreach ($n in 'end','choose','vote','match','lobby') { $o += ($n + ':' + (($Sigs[$n] | ForEach-Object { Kind $bmp $_[0] $_[1] }) -join '')) }; return ($o -join ' ') }
function ScreenOf($bmp) { if (SigOn $bmp 'end') { return 'end' }; if (SigOn $bmp 'vote') { return 'vote' }; if (SigOn $bmp 'choose') { return 'choose' }; if (SigOn $bmp 'match') { return 'match' }; if (SigOn $bmp 'lobby') { return 'lobby' }; return '' }
function TitleRed($bmp) { for ($y=235; $y -le 310; $y+=3) { for ($x=1450; $x -le 2000; $x+=3) { $c=$bmp.GetPixel($x,$y); if ($c.R -ge 198 -and $c.G -le 50 -and $c.B -le 53) { return $true } } }; return $false }
function Is15On($bmp) { return ((Kind $bmp 112 1090) -ceq 'Y' -and (Kind $bmp 68 1094) -ceq 'Y') }
function FilledSlotOn($bmp) { $cx=1358,1538,1722,1902,2084; for($s=0;$s -lt 5;$s++){ $sum=0;$cnt=0; for($y=0;$y -lt 90;$y+=10){for($xx=0;$xx -lt 90;$xx+=10){$c=$bmp.GetPixel($cx[$s]-45+$xx,1210+$y);$sum+=($c.R+$c.G+$c.B);$cnt++}}; if(($sum/$cnt) -gt 70){ return $s+1 } }; return 0 }

function ReadBox($x,$y,$w,$h,$mode){ $b=Rbx-Grab $x $y $w $h; $m=[PreG]::Mask($b,3,$mode); $b.Dispose(); $l=Ocr-Lines $m; $m.Dispose(); return (($l|ForEach-Object{$_[3]}) -join ' ') }
function Fix($t){ return ($t -replace '[Oo]','0' -replace '[Il|]','1') }
function Wave { $t=Fix(ReadBox 1350 70 740 90 1); if($t -match '(\d+)\s*/\s*(\d+)'){ return "$($Matches[1])/$($Matches[2])" }; return "" }
function Base { $t=Fix(ReadBox 1500 150 440 80 1); if($t -match '(\d+)\s*/\s*(\d+)'){ return [int]$Matches[1] }; return -1 }
function Money { $t=(Fix(ReadBox 1450 236 540 70 0)) -replace '[^\d]',''; if($t.Length -ge 1 -and $t.Length -le 7){ return [int]$t }; return -1 }

function KillDialog { try { $cb=[OW+EnumProc]{ param($h,$l); $s=New-Object System.Text.StringBuilder 300; [void][OW]::GetWindowText($h,$s,300); if($s.ToString() -match 'screenshot border'){ [void][OW]::PostMessage($h,0x0010,[IntPtr]::Zero,[IntPtr]::Zero) }; return $true }; [void][OW]::EnumWindows($cb,[IntPtr]::Zero) } catch {} }
function MinimizeOthers($keepPid) { foreach ($p in (Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 -and $_.Id -ne $keepPid })) { [void][OW]::ShowWindow($p.MainWindowHandle, 6) } }
function FullSize($h) { [void][OW]::ShowWindow($h, 9); Start-Sleep -Milliseconds 250; [void][OW]::SetWindowPos($h,[IntPtr]::Zero,0,0,3456,1408,0x0040); Start-Sleep -Milliseconds 450
  $c=New-Object OW+R; [void][OW]::GetClientRect($h,[ref]$c); $w=New-Object OW+R; [void][OW]::GetWindowRect($h,[ref]$w)
  if ($c.Rt -ne 3440 -or $c.B -ne 1369) { [void][OW]::SetWindowPos($h,[IntPtr]::Zero,0,0,($w.Rt-$w.L)+(3440-$c.Rt),($w.B-$w.T)+(1369-$c.B),0x0040); Start-Sleep -Milliseconds 450; [void][OW]::GetClientRect($h,[ref]$c) }
  return ($c.Rt -eq 3440 -and $c.B -eq 1369) }
$app = Join-Path $d "FNTD Macro.exe"
if (-not (Test-Path $app)) { Write-Host "FNTD Macro.exe is missing from $d"; exit 1 }
function KillAhk { Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $app } | Stop-Process -Force -ErrorAction SilentlyContinue }
function DebugShot($a, $tag) { try { Rbx-Shot (Join-Path $dbg ("{0}_{1}_{2}.png" -f $a.name, $tag, (Get-Date -Format "HHmmss"))) 0 0 0 0 1400 } catch {} }

function LoadRegistry { $reg = "$d\scout\alts_running.txt"; if (-not (Test-Path $reg)) { return }
  foreach ($line in (Get-Content $reg)) { $parts = $line -split '\|'; if ($parts.Count -ge 3) { $a = $accounts | Where-Object { $_.name -eq $parts[0] } | Select-Object -First 1; if ($a) { $a.rpid = [int]$parts[2] } } } }
function Alive($a) { if ($a.rpid -le 0) { return $false }; $p = Get-Process -Id $a.rpid -ErrorAction SilentlyContinue; if (-not $p -or $p.ProcessName -ne 'RobloxPlayerBeta' -or $p.MainWindowHandle -eq 0) { return $false }; $a.h = $p.MainWindowHandle; return $true }

function Relaunch($a) {
  $a.relaunches++
  Say "$($a.name): RELAUNCH #$($a.relaunches) (client missing or hung)"
  KillAhk
  if ($a.rpid -gt 0) { $old = Get-Process -Id $a.rpid -ErrorAction SilentlyContinue; if ($old -and $old.ProcessName -eq 'RobloxPlayerBeta') { Stop-Process -Id $a.rpid -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2 } }
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$here\launch_alt.ps1" -Dir $a.dir -Name $a.name -WaitSec 120 -Tries 3 2>&1 | Out-Null
  LoadRegistry
  $ok = Alive $a
  Say "$($a.name): relaunch $(if($ok){'ok, pid ' + $a.rpid}else{'FAILED'})"
  $a.needBoot=$true; $a.phase='?'; $a.unknown=0; $a.lobby=0; $a.lastProgress=Get-Date; ResetMatch $a
  if ($ok) { Start-Sleep -Seconds 12 }   # let the lobby load
}

function Bootstrap($a) {
  # Exclusive: nothing else is touched until this account is confirmed in a match (or it times out).
  if (-not (Alive $a)) { return }
  $a.boots++
  MinimizeOthers $a.rpid
  $script:Rbx = $a.h; [void](FullSize $a.h)
  if (-not (Rbx-Front)) { Say "$($a.name): bootstrap - could not bring the window to the front"; return }
  Start-Sleep -Milliseconds 400
  $bmp = Rbx-Grab 0 0 3440 1369; $scr = ScreenOf $bmp
  $c1 = $bmp.GetPixel(1745,772); $c2 = $bmp.GetPixel(1880,772); $c3 = $bmp.GetPixel(1745,700); $c4 = $bmp.GetPixel(1560,772); $bmp.Dispose()
  if ($scr -eq '') {
    # not the lobby yet: a "Disconnected" box gets Reconnect, anything else (loading) just waits. Never walk on an unknown screen.
    if ($c1.R -gt 220 -and $c1.G -gt 220 -and $c1.B -gt 220 -and $c2.R -gt 220 -and $c3.R -lt 120 -and $c4.R -lt 120) {
      if (((Get-Date) - $a.reconAt).TotalSeconds -gt 15) { $a.reconAt = Get-Date; $a.recons++; Say "$($a.name): DISCONNECTED (Roblox error box) - pressing Reconnect (#$($a.recons))"; Rbx-Click 1745 772; Start-Sleep -Milliseconds 500; Rbx-Move 1700 1320 }
      if ($a.recons -ge 6 -and ($a.recons % 6) -eq 0) { Say "$($a.name): Reconnect is not working - relaunching the client"; Relaunch $a }
      return
    }
    $a.bootWait++
    if ($a.bootWait -lt 60) { return }
    $a.bootWait = 0; Say "$($a.name): still not on a known screen - trying the walk anyway"
  } else { $a.bootWait = 0 }
  if ($scr -eq 'match' -or $scr -eq 'end' -or $scr -eq 'choose' -or $scr -eq 'vote') { $a.needBoot=$false; $a.phase=$scr; $a.unknown=0; $a.lobby=0; ResetMatch $a; $a.lastProgress=Get-Date; Say "$($a.name): already on '$scr' screen, no walk needed"; return }
  Say "$($a.name): BOOTSTRAP #$($a.boots) start (screen '$scr') - AHK walk, everything else paused"
  KillAhk; Start-Sleep -Milliseconds 600
  $mlog = "$d\macro.log"; $mark = 0; if (Test-Path $mlog) { $mark = @(Get-Content $mlog).Count }
  Start-Process -FilePath $app -ArgumentList "/run" -WorkingDirectory $d
  $hit = $false; $pad = $false; $t = Get-Date
  while (((Get-Date) - $t).TotalSeconds -lt 170) {
    if (Test-Path $stop) { break }
    Start-Sleep -Milliseconds 1500
    $new = @(Get-Content $mlog -ErrorAction SilentlyContinue | Select-Object -Skip $mark)
    if ($new -match 'Plan for 1-2') { $hit = $true; break }
    # The macro closes EVERY Roblox window and rejoins by itself after five failed walks. Never let it get that far.
    if (@($new | Where-Object { $_ -match 'Landmark not reached|Pad not found' }).Count -ge 3 -or ($new -match 'Rejoin')) { Say "$($a.name): the walk keeps failing - stopping the macro before it rejoins on its own"; break }
  }
  if ($pad) {
    # On the elevator pad: the walk is done. Hand back now; the farmer picks 1-2 itself when Choose Game shows.
    KillAhk; Start-Sleep -Milliseconds 300
    $secs = [int]((Get-Date) - $t).TotalSeconds
    $a.needBoot=$false; $a.phase='choose'; $a.unknown=0; $a.lobby=0; $a.bootFails=0; ResetMatch $a; $a.lastProgress=Get-Date; $a.graceUntil=(Get-Date).AddSeconds(50)
    Say "$($a.name): BOOTSTRAP ok in ${secs}s - on the elevator pad, waiting for Choose Game"
    return
  }
  KillAhk; Start-Sleep -Milliseconds 500
  $secs = [int]((Get-Date) - $t).TotalSeconds
  if ($hit) {
    $script:Rbx = $a.h; if (Rbx-Front) { try { Rbx-Key 81 } catch {} }
    $a.needBoot=$false; $a.phase='match'; $a.unknown=0; $a.lobby=0; $a.bootFails=0; ResetMatch $a; $a.matchSince=Get-Date; $a.lastProgress=Get-Date
    Say "$($a.name): BOOTSTRAP ok in ${secs}s - in a 1-2 match, placing units next"
  } else {
    $a.bootFails++
    Say "$($a.name): BOOTSTRAP FAILED after ${secs}s (fail #$($a.bootFails)); last macro line: $(@(Get-Content $mlog -Tail 1))"
    if (Rbx-Front) { DebugShot $a 'bootfail' }
    if ($a.bootFails -ge 2) { $a.bootFails = 0; Relaunch $a }
  }
}
# A bootstrap freezes everyone else for about a minute, so wait until no in-match account still has units to place.
# Pick World 1, Night 2 and start. The screen is still sliding in when it is first recognised, and a night click lost
# there leaves Night 1 selected (a different map, where the usual spots are refused), so wait first and click the night twice.
function PickStage {
  Start-Sleep -Milliseconds 1300
  Rbx-Click 1662 474; Start-Sleep -Milliseconds 700
  Rbx-Click 2366 495; Start-Sleep -Milliseconds 500
  Rbx-Click 2366 495; Start-Sleep -Milliseconds 800
  Rbx-Click 2364 996; Start-Sleep -Milliseconds 500
}
function IsLast($o) { if ($o.needBoot -or $o.phase -ne 'match') { return $false }; if ($o.lastWave -match '^15/' -or $o.lastBase -le 50) { return $true }
  return ($o.matchSince -and ((Get-Date) - $o.matchSince).TotalSeconds -gt 305 -and $o.lastWave -notmatch '^([1-9]|1[0-2])/') }
# The result screen only stays ~10 s. Accounts on their last wave get a fast look between every other action.
function CheckEnds($skip) {
  foreach ($o in $accounts) {
    if ($o.name -eq $skip.name -or -not (IsLast $o) -or -not (Alive $o)) { continue }
    $script:Rbx = $o.h
    if (-not (Rbx-Front)) { continue }
    Start-Sleep -Milliseconds 150
    try { $b = Rbx-Grab 0 0 3440 1369 } catch { continue }
    try { $s = ScreenOf $b
      if ($s -eq 'end') {
        $res = if ((TitleRed $b) -or $o.lastBase -le 0) { 'loss' } else { 'win' }
        if ($res -eq 'win') { $o.wins++ } else { $o.losses++ }
        Say "$($o.name): MATCH ENDED = $($res.ToUpper())  -> totals $($o.wins) wins / $($o.losses) losses  (last wave $($o.lastWave), base $($o.lastBase), units $($o.placed.Count))"
        $o.endAt = Get-Date; Rbx-Click 1460 1142; Start-Sleep -Milliseconds 400
        $o.phase='replay'; ResetMatch $o; $o.lastProgress=Get-Date; $o.unknown=0; $o.lobby=0
      } elseif ($s -eq 'lobby') { $o.missed++; Say "$($o.name): RESULT SCREEN MISSED after wave $($o.lastWave) (base $($o.lastBase)) - not counted; $($o.missed) missed so far"; $o.phase='lobby' }
    } finally { $b.Dispose() }
  }
  if ($skip -and $skip.h -ne [IntPtr]::Zero) { $script:Rbx = $skip.h }
}
function HandleEnd($a, $bmp) {
  $a.unknown=0; $a.lobby=0
  if (((Get-Date) - $a.endAt).TotalSeconds -gt 20) {
    $res = if ((TitleRed $bmp) -or $a.lastBase -le 0) { 'loss' } else { 'win' }
    if ($res -eq 'win') { $a.wins++ } else { $a.losses++; DebugShot $a 'loss' }
    Say "$($a.name): MATCH ENDED = $($res.ToUpper())  -> totals $($a.wins) wins / $($a.losses) losses  (last wave $($a.lastWave), base $($a.lastBase), units $($a.placed.Count))"
    $a.endAt = Get-Date
  }
  Rbx-Click 1460 1142; Start-Sleep -Milliseconds 600
  $a.phase='replay'; ResetMatch $a; $a.lastProgress=Get-Date
  # Choose Game auto-picks 1-1 Easy on a timer, so stay here and pick 1-2 the moment the screen shows.
  $t = Get-Date; $picked = $false
  while (((Get-Date) - $t).TotalSeconds -lt 25 -and -not (Test-Path $stop)) {
    Start-Sleep -Milliseconds 400
    CheckEnds $a
    if (-not (Rbx-Front)) { break }
    Start-Sleep -Milliseconds 150
    $b = Rbx-Grab 0 0 3440 1369; $s = ScreenOf $b; $b.Dispose()
    if ($s -eq 'end') { Rbx-Click 1460 1142; Start-Sleep -Milliseconds 500 }
    elseif ($s -eq 'vote') { Rbx-Click 2364 996; Start-Sleep -Milliseconds 600; $a.phase='choose' }
    elseif ($s -eq 'choose' -and -not $picked) { PickStage
      $picked = $true; $a.chooseAt = Get-Date; $a.phase='choose'; Say "$($a.name): REPLAY - picked 1-2 on Choose Game $([int]((Get-Date)-$t).TotalSeconds)s after YES" }
    elseif ($s -eq 'match') { break }
    elseif ($s -eq 'lobby') { break }
  }
  $a.lastProgress=Get-Date
}
# The result screen teleports to the lobby after a short countdown, so on the last wave stay on this window until it shows.
function CampEnd($a, $secs) {
  $t = Get-Date
  while (((Get-Date) - $t).TotalSeconds -lt $secs -and -not (Test-Path $stop)) {
    Start-Sleep -Milliseconds 350
    if (-not (Rbx-Front)) { return $false }
    $b = Rbx-Grab 0 0 3440 1369
    try { $s = ScreenOf $b; if ($s -eq 'end') { HandleEnd $a $b; return $true }; if ($s -eq 'lobby' -or $s -eq 'choose' -or $s -eq 'vote') { return $false } } finally { $b.Dispose() }
  }
  return $false
}
function LateWave($o) { return (($o.phase -eq 'match' -and $o.lastWave -match '^1[4-5]/') -or (IsLast $o) -or (($o.phase -eq 'replay' -or $o.phase -eq 'choose') -and ((Get-Date) - $o.lastProgress).TotalSeconds -lt 40)) }
function CanBoot($me) { foreach ($o in $accounts) { if ($o.name -ne $me.name -and -not $o.needBoot -and (LateWave $o)) { return $false } }
  foreach ($o in $accounts) { if ($o.name -ne $me.name -and -not $o.needBoot -and $o.phase -eq 'match' -and ($o.slot -lt 1 -or $o.queue.Count -gt 0) -and $o.matchSince -and ((Get-Date) - $o.matchSince).TotalSeconds -lt 150) { return $false } }; return $true }

function WriteStatus($elapsed) {
  $os = Get-CimInstance Win32_OperatingSystem; $free = [int]($os.FreePhysicalMemory/1024)
  $lines = @("FNTD overnight farmer | $(Get-Date -Format 'HH:mm:ss') | elapsed ${elapsed}m | free RAM ${free}MB | target $Target")
  foreach ($a in $accounts) { $lines += ("{0,-6} wins {1,3} losses {2,3} phase {3,-7} wave {4,-6} units {5} boots {6} relaunch {7}" -f $a.name,$a.wins,$a.losses,$a.phase,$a.lastWave,$a.placed.Count,$a.boots,$a.relaunches) }
  try { Set-Content $statusf $lines -Encoding UTF8 } catch {}
  try { Set-Content $winsf ($accounts | ForEach-Object { "$($_.name)|$($_.wins)|$($_.losses)" }) -Encoding UTF8 } catch {}
}

$spots = @(@(1376,688),@(1191,794),@(794,953))
$upBase = @(800,1400,2000)
$offs = @(@(0,0),@(0,90),@(-130,0),@(-130,90),@(130,0),@(0,-90),@(-260,0),@(260,0),@(130,90))

function PlayMatch($a, $bmp) {
  if (-not $a.matchSince) { $a.matchSince = Get-Date }
  if (-not $a.speed) { if (Is15On $bmp) { $a.speed = $true } else { Rbx-Click 106 1094; Rbx-Move 700 700; Start-Sleep -Milliseconds 700; $b2 = Rbx-Grab 0 1000 300 200; $ok = ((Kind $b2 112 90) -ceq 'Y'); $b2.Dispose(); if ($ok) { $a.speed = $true; Say "$($a.name): speed 1.5x" $false } } }
  Rbx-Move 1700 1320; Start-Sleep -Milliseconds 150
  $w = Wave
  # the leading 1 of "13/15" is sometimes dropped; a wave number never goes down inside a match
  if ($w -match '^(\d+)/15$' -and $a.lastWave -match '^(\d+)/') { $newN = [int]($w -replace '/.*',''); $oldN = [int]($a.lastWave -replace '/.*',''); if ($oldN -ge 9 -and $newN -lt $oldN -and $newN -le 5) { $w = "$($newN + 10)/15" } }
  if ($a.slot -lt 1) { $s = FilledSlotOn $bmp; if ($s -lt 1) { $s = $a.defSlot }; $a.slot = $s; $a.queue = @()
    $wn = -1; if ($w -match '^(\d+)/') { $wn = [int]$Matches[1] }
    if ($wn -ge 3) { foreach ($sp in $spots) { $a.placed += ,@($s,$sp[0],$sp[1],1,0) }; Say "$($a.name): picked up a match already at wave $w - assuming the 3 units are down, upgrading them" }
    else { foreach ($sp in $spots) { $a.queue += ,@($s,$sp[0],$sp[1],0,$sp[0],$sp[1]) }; Say "$($a.name): new match - unit slot $s, 3 placements queued" } }
  if ($w -and $w -ne $a.lastWave) { $a.lastWave = $w; $bs = Base; if ($bs -ge 0) { $a.lastBase = $bs }; Say "$($a.name): wave $w base $($a.lastBase) units $($a.placed.Count)" $false }
  if ($a.lastWave -match '^15/') { return }
  $m = Money; if ($m -lt 0) { $a.noMoney++ } else { $a.noMoney = 0 }
  $blind = ($m -lt 0 -and $a.noMoney -ge 3 -and ((Get-Date) - $a.lastBlind).TotalSeconds -gt 30)
  # after a failed placement the next visit goes to upgrades, so a stubborn spot cannot starve the units already down
  if ($a.queue.Count -gt 0 -and $a.altUp) { $a.altUp = $false }
  elseif ($a.queue.Count -gt 0) {
    # up to three spots per visit, so a refused spot costs seconds instead of whole visits
    for ($tryN = 0; $tryN -lt 3 -and $a.queue.Count -gt 0; $tryN++) {
      $q = $a.queue[0]; $placedNow = $false
      if (-not ($m -ge 500 -or $blind)) { break }
      # look at the spot before and after: a unit standing there is the proof, the money number alone can mislead
      $gx = [math]::Max(0, $q[1]-45); $gy = [math]::Max(0, $q[2]-150)
      $before = Rbx-Grab $gx $gy 90 130
      Rbx-Key (48 + $q[0]); Start-Sleep -Milliseconds 420; Rbx-Click $q[1] $q[2]; Start-Sleep -Milliseconds 650; Rbx-Key 81; Start-Sleep -Milliseconds 250
      Rbx-Move 1700 1320; Start-Sleep -Milliseconds 350
      $after = Rbx-Grab $gx $gy 90 130; $chg = 0; $tot = 0
      for ($yy=2; $yy -lt 130; $yy+=6) { for ($xx=2; $xx -lt 90; $xx+=6) { $c1=$before.GetPixel($xx,$yy); $c2=$after.GetPixel($xx,$yy); $tot++; if (([math]::Abs($c1.R-$c2.R)+[math]::Abs($c1.G-$c2.G)+[math]::Abs($c1.B-$c2.B)) -gt 45) { $chg++ } } }
      $before.Dispose(); $after.Dispose(); $pct = [int](100*$chg/$tot)
      $m2 = Money
      $drop = if ($m -ge 0 -and $m2 -ge 0) { $m - $m2 } else { -9999 }
      $ok = ($pct -ge 12)   # only the spot itself counts; the money number is sometimes misread (464 seen as 764)
      Say "$($a.name): place try at $($q[1]),$($q[2]): spot changed ${pct}%, money $m -> $m2 => $(if($ok){'placed'}else{'not placed'})" $false
      if ($blind) { $a.lastBlind = Get-Date }
      if (-not $ok -and $m2 -ge 0 -and $m2 -lt 500) { return }   # could not afford it after all: wait, do not move the spot
      if ($ok) { $placedNow = $true; $a.placed += ,@($q[0],$q[1],$q[2],1,0); $a.lastProgress = Get-Date; Say "$($a.name): placed unit $($a.placed.Count) at $($q[1]),$($q[2]) (money $m -> $m2)" $false
        if ($a.queue.Count -gt 1) { $a.queue = @($a.queue[1..($a.queue.Count-1)]) } else { $a.queue = @(); Say "$($a.name): all 3 units down (wave $($a.lastWave))" } }
      else { $a.queue[0][3]++; $a.altUp = ($a.placed.Count -gt 0)
        if ($a.queue[0][3] -lt 6) { $o2 = $offs[$a.queue[0][3]]; $a.queue[0][1] = $a.queue[0][4] + $o2[0]; $a.queue[0][2] = $a.queue[0][5] + $o2[1] }
        else { Say "$($a.name): a unit would not place near $($q[4]),$($q[5]) (last try money $m -> $m2) - putting it beside the first spot instead"
          if ($a.queue.Count -gt 1) { $a.queue = @($a.queue[1..($a.queue.Count-1)]) } else { $a.queue = @() }
          # the first spot nearly always works, so a unit that will not go on its own spot is placed next to it
          $fb = @(@(1506,688),@(1246,688),@(1376,778))
          if ($a.fallbacks -lt 3) { $f2 = $fb[$a.fallbacks]; $a.fallbacks++; $a.queue += ,@($q[0],$f2[0],$f2[1],0,$f2[0],$f2[1]) } }
        Say "$($a.name): placement try failed at $($q[1]),$($q[2]) (money $m -> $m2)" $false }
      if ($placedNow) { break }
      if ($m2 -ge 0) { $m = $m2 }
    }
    return
  }
  $todo = @($a.placed | Where-Object { $_[3] -lt 4 -and $_[4] -lt 5 })
  if ($todo.Count -gt 0) {
    $u = $todo | Sort-Object { $_[3] } | Select-Object -First 1; $need = $upBase[$u[3]-1] + 300 * $u[4]
    if ($m -ge $need -or $blind) {
      Rbx-Click $u[1] ($u[2]-60); Start-Sleep -Milliseconds 600; Rbx-Key 69; Start-Sleep -Milliseconds 400; Rbx-Click 3314 405; Start-Sleep -Milliseconds 250
      Rbx-Move 1700 1320; Start-Sleep -Milliseconds 300; $m2 = Money
      if ($blind) { $a.lastBlind = Get-Date }
      $ok = if ($m -ge 0 -and $m2 -ge 0) { ($m - $m2) -ge 250 } else { $true }
      if ($ok) { $u[3]++; $a.lastProgress = Get-Date; Say "$($a.name): upgraded unit at $($u[1]),$($u[2]) to L$($u[3]) (money $m -> $m2)" $false } else { $u[4]++ }
    }
  }
}

# ---------- start ----------
Say "=== overnight farmer starting (target $Target wins each). carried-over counts: $(($accounts|ForEach-Object{"$($_.name)=$($_.wins)W/$($_.losses)L"}) -join ' ') ==="
KillAhk; LoadRegistry
foreach ($a in $accounts) { if (Test-Path $stop) { break }; if (Test-Path "$here\skip_$($a.name).txt") { Say "$($a.name): parked (skip file present) - not opening it"; continue }; if (-not (Alive $a)) { Relaunch $a } }
$t0 = Get-Date; $cyc = 0; $lastStatus = [datetime]::MinValue
while (-not (Test-Path $stop)) {
  $cyc++
  $elapsed = [int]((Get-Date) - $t0).TotalMinutes
  if ($elapsed -ge $MaxMin) { Say "max minutes reached"; break }
  if (-not $script:saidAll -and @($accounts | Where-Object { $_.wins -lt $Target }).Count -eq 0) { Say "ALL ACCOUNTS REACHED $Target WINS - carrying on farming"; $script:saidAll = $true }
  KillDialog
  foreach ($a in $accounts) {
    if (Test-Path $stop) { break }
    try {
      if (Test-Path "$here\skip_$($a.name).txt") { $a.phase = 'skipped'; continue }   # parked by hand: leave this account alone
      if (-not (Alive $a)) { if ((Get-Date) -ge $a.retryAt -and (CanBoot $a)) { Relaunch $a; if (-not (Alive $a)) { $a.retryAt = (Get-Date).AddMinutes(10); Say "$($a.name): could not be reopened - trying again in 10 minutes. NEEDS ATTENTION if this repeats." } }; continue }
      $p = Get-Process -Id $a.rpid -ErrorAction SilentlyContinue
      if ($p -and ($p.PrivateMemorySize64/1MB) -lt 350 -and ((Get-Date) - $a.lastProgress).TotalSeconds -gt 90) { Relaunch $a; continue }
      if ($a.needBoot -and $cyc -le 2) {
        # after a (re)start, look at every window first so accounts already in a match are picked up before any walk
        $script:Rbx = $a.h
        if (Rbx-Front) { Start-Sleep -Milliseconds 300; $pb = Rbx-Grab 0 0 3440 1369; $ps = ScreenOf $pb; $pb.Dispose()
          if ($ps -eq 'match' -or $ps -eq 'end' -or $ps -eq 'choose' -or $ps -eq 'vote') { $a.needBoot=$false; $a.phase=$ps; ResetMatch $a; Say "$($a.name): found on '$ps' screen at start" } }
        if ($a.needBoot) { continue }
      }
      if ($a.needBoot) { if (CanBoot $a) { Bootstrap $a }; continue }
      CheckEnds $a
      $script:Rbx = $a.h
      if (-not (Rbx-Front)) { Say "$($a.name): could not bring window to front - closing Game Bar overlay if it is open" $false; Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'XboxGamebar|GameBar' } | Stop-Process -Force -ErrorAction SilentlyContinue; continue }
      Start-Sleep -Milliseconds 200
      $o = Rbx-Origin; if ($o[2] -ne 3440 -or $o[3] -ne 1369) { [void](FullSize $a.h); Start-Sleep -Milliseconds 300; if (-not (Rbx-Front)) { continue } }
      $bmp = Rbx-Grab 0 0 3440 1369
      try {
        $scr = ScreenOf $bmp
        if ($scr -eq 'end') { HandleEnd $a $bmp }
        elseif ($scr -eq 'vote') { $a.unknown=0; $a.lobby=0; $a.phase='choose'; Rbx-Click 2364 996; Start-Sleep -Milliseconds 500; $a.lastProgress=Get-Date }
        elseif ($scr -eq 'choose') {
          $a.unknown=0; $a.lobby=0; $a.phase='choose'
          if (((Get-Date) - $a.chooseAt).TotalSeconds -gt 8) {
            PickStage
            $a.chooseAt = Get-Date; ResetMatch $a; $a.lastProgress=Get-Date
            Say "$($a.name): REPLAY - picked 1-2 on Choose Game"
          }
        }
        elseif ($scr -eq 'match') { $a.unknown=0; $a.lobby=0; $a.phase='match'; PlayMatch $a $bmp
          if (IsLast $a) { [void](CampEnd $a 4) } }
        elseif ($scr -eq 'lobby' -and (Get-Date) -lt $a.graceUntil) { $a.phase='choose' }
        elseif ($scr -eq 'lobby') {
          $a.lobby++; if ($a.phase -eq 'match' -and $a.lastWave -match '^1[4-5]/') { $a.missed++; Say "$($a.name): RESULT SCREEN MISSED after wave $($a.lastWave) (base $($a.lastBase)) - not counted; $($a.missed) missed so far" }
          $a.phase='lobby'
          if ($a.lobby -ge 2) { Say "$($a.name): is in the LOBBY (after wave $($a.lastWave)) - will bootstrap again"; DebugShot $a 'lobby'; $a.needBoot=$true; $a.lobby=0; ResetMatch $a }
        }
        elseif ((($c1 = $bmp.GetPixel(1745,772)).R -gt 220 -and $c1.G -gt 220 -and $c1.B -gt 220) -and (($c2 = $bmp.GetPixel(1880,772)).R -gt 220 -and $c2.G -gt 220) -and (($c3 = $bmp.GetPixel(1745,700)).R -lt 120) -and (($c4 = $bmp.GetPixel(1560,772)).R -lt 120)) {
          # Roblox "Disconnected" box (Leave / Reconnect): press Reconnect, then the lobby check walks the account back in
          $a.phase='discon'; ResetMatch $a
          if (((Get-Date) - $a.reconAt).TotalSeconds -gt 15) { $a.reconAt = Get-Date; $a.recons++; Say "$($a.name): DISCONNECTED (Roblox error box) - pressing Reconnect (#$($a.recons))"; Rbx-Click 1745 772; Start-Sleep -Milliseconds 500; Rbx-Move 1700 1320 }
          if ($a.recons -ge 6 -and ($a.recons % 6) -eq 0) { Say "$($a.name): Reconnect is not working - relaunching the client"; Relaunch $a }
        }
        else {
          $a.unknown++; if ($a.phase -ne 'match' -and $a.phase -ne 'replay' -and $a.phase -ne 'choose') { $a.phase='?' }   # a loading screen after the pick must keep holding walks off
          if ($a.unknown -eq 8 -or ($a.unknown % 40) -eq 0) { Say "$($a.name): unknown screen x$($a.unknown): $(SigDump $bmp)"; DebugShot $a 'unknown' }
          if ($a.unknown -ge 120) { Say "$($a.name): unknown screen for too long - bootstrapping again"; $a.needBoot=$true; $a.unknown=0; ResetMatch $a }
        }
      } finally { $bmp.Dispose() }
    } catch { Say "$($a.name): error: $($_.Exception.Message)" }
  }
  if (((Get-Date) - $lastStatus).TotalSeconds -gt 5) { WriteStatus $elapsed; $lastStatus = Get-Date }
  Start-Sleep -Milliseconds 200
}
KillAhk
WriteStatus ([int]((Get-Date)-$t0).TotalMinutes)
Say "=== overnight farmer stopped after $cyc cycles. totals: $(($accounts|ForEach-Object{"$($_.name)=$($_.wins)W/$($_.losses)L"}) -join ' ') ==="
