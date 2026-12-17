# Keeps a scouting match alive, then moves the camera to the enemy entrance so the logger can read labels,
# and steps one unit through its upgrades to record costs. Only acts while Roblox is the front window.
# Windows PowerShell 5.1.
param([string]$Spots = "", [int]$RotateMs = 0, [int]$AdvanceMs = 0, [string]$Probe = "", [string]$Tag = "run", [int]$MaxMin = 25)
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here "rbx.ps1")
. (Join-Path $here "readlib.ps1")
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class PreG { public static Bitmap Mask(Bitmap src, int up, int mode) { int W = src.Width, H = src.Height; var d = src.LockBits(new Rectangle(0,0,W,H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb); byte[] px = new byte[d.Stride*H]; Marshal.Copy(d.Scan0, px, 0, px.Length); src.UnlockBits(d);
  var dst = new Bitmap(W*up, H*up, PixelFormat.Format32bppArgb); var e = dst.LockBits(new Rectangle(0,0,W*up,H*up), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); byte[] o = new byte[e.Stride*H*up];
  for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int i = y*d.Stride + x*4; int B = px[i], G = px[i+1], R = px[i+2]; bool hit = mode == 0 ? (G > 165 && R < 135 && B < 135) : (R > 215 && G > 215 && B > 215); byte v = hit ? (byte)0 : (byte)255;
    for (int yy = 0; yy < up; yy++) for (int xx = 0; xx < up; xx++) { int j = (y*up+yy)*e.Stride + (x*up+xx)*4; o[j] = v; o[j+1] = v; o[j+2] = v; o[j+3] = 255; } }
  Marshal.Copy(o, 0, e.Scan0, o.Length); dst.UnlockBits(e); return dst; } }
"@
$root = Split-Path -Parent (Split-Path -Parent $here)
$log = Join-Path $root "scout\defend_log.txt"; $stop = Join-Path $here "stop_defend.txt"; $upDir = Join-Path $root "scout\upgrades"
New-Item -ItemType Directory -Force $upDir | Out-Null
Remove-Item $stop -ErrorAction SilentlyContinue
function Say($m) { Add-Content $log ("{0}  {1}" -f (Get-Date -Format "HH:mm:ss"), $m) }
function ReadBox($x, $y, $w, $h, $mode) { $b = Rbx-Grab $x $y $w $h; $m = [PreG]::Mask($b, 3, $mode); $b.Dispose(); $l = Ocr-Lines $m; $m.Dispose(); return (($l | ForEach-Object { $_[3] }) -join " ") }
function Fix($t) { return ($t -replace '[Oo]', '0' -replace '[Il|]', '1') }
function Wave { $t = Fix (ReadBox 1350 70 740 90 1); if ($t -match '(\d+)\s*/\s*(\d+)') { return "$($Matches[1])/$($Matches[2])" }; return "" }
function Base { $t = Fix (ReadBox 1500 150 440 80 1); if ($t -match '(\d+)\s*/\s*(\d+)') { return [int]$Matches[1] }; return -1 }
function Money { $t = (Fix (ReadBox 1450 236 540 70 0)) -replace '[^\d]', ''; if ($t.Length -ge 1 -and $t.Length -le 7) { return [int]$t }; return -1 }
function Anchor { $b = Rbx-Grab 0 60 1900 420; $sx = 0.0; $sy = 0.0; $c = 0
  for ($y = 0; $y -lt 420; $y += 3) { for ($x = 0; $x -lt 1900; $x += 3) { $p = $b.GetPixel($x, $y); if ($p.R -gt 225 -and $p.G -lt 70 -and $p.B -lt 70) { $sx += $x; $sy += $y; $c++ } } }
  $b.Dispose(); if ($c -lt 60) { return $null }; return @([int]($sx / $c), [int]($sy / $c + 60), $c) }
function IniGet($key) { $ini = Join-Path $root "settings.ini"; $in = $false; foreach ($l in (Get-Content $ini)) { if ($l -match '^\[scout\]') { $in = $true; continue }; if ($l -match '^\[') { $in = $false }; if ($in -and $l -like "$key=*") { return ($l -split '=', 2)[1] } }; return "" }
function IniSet($key, $val) { $ini = Join-Path $root "settings.ini"; $out = @(); $in = $false; $done = $false
  foreach ($l in (Get-Content $ini)) { if ($l -match '^\[scout\]') { $in = $true; $out += $l; continue }; if ($l -match '^\[' -and $in) { if (-not $done) { $out += "$key=$val"; $done = $true }; $in = $false }; if ($in -and $l -like "$key=*") { $out += "$key=$val"; $done = $true; continue }; $out += $l }
  if (-not $done) { $out += "$key=$val" }; Set-Content $ini $out }
[void](Rbx-Find); if (-not (Rbx-Front)) { Say "Roblox is not in front, not starting"; exit }
$queue = @(); foreach ($s in ($Spots -split ';' | Where-Object { $_ })) { $a = $s -split ':'; $xy = $a[1] -split ','; $queue += ,@([int]$a[0], [int]$xy[0], [int]$xy[1], 0, [int]$xy[0], [int]$xy[1]) }
$offs = @(@(0,0), @(-130,0), @(130,0), @(0,90), @(0,-90), @(-260,0), @(260,0), @(-130,90), @(130,90))
$probes = @(); foreach ($s in ($Probe -split ';' | Where-Object { $_ })) { $a = $s -split ':'; $xy = $a[1] -split ','; $probes += ,@([int]$a[0], [int]$xy[0], [int]$xy[1]) }
$units = 0; $placed = @(); $upCost = @{ 1 = @(800, 1400, 2000); 2 = @(1200, 1600, 2200) }; $cost = @{ 1 = 500; 2 = 600 }; $miss = 0; $t0 = Get-Date; $lastWave = ""; $advanced = $false; $emptySince = $null
Rbx-Move 1700 1320
if ($RotateMs -gt 0) { Rbx-Hold 39 $RotateMs; Start-Sleep -Milliseconds 300 }
Say "defend started ($Tag): $($queue.Count) placements, $($probes.Count) probe(s), wave [$(Wave)] base $(Base) money $(Money)"
$stage = ($Tag -split '_')[0]; $placedOk = 0; $anchorNow = $null; $shifted = $false
try { Start-Sleep -Milliseconds 400; $anchorNow = Anchor; $ref = IniGet "${stage}_anchor"
  if (-not $anchorNow) { Say "spawn check: the Exit sign was not found on screen" }
  elseif ($ref) { $rp = $ref -split ','; $dx = $anchorNow[0] - [int]$rp[0]; $dy = $anchorNow[1] - [int]$rp[1]
    if ([math]::Abs($dx) -le 25 -and [math]::Abs($dy) -le 25) { Say "spawn check: same spot as the reference (off by $dx,$dy)" }
    elseif ([math]::Abs($dx) -le 260 -and [math]::Abs($dy) -le 160) { for ($i = 0; $i -lt $queue.Count; $i++) { $queue[$i][1] += $dx; $queue[$i][2] += $dy; $queue[$i][4] += $dx; $queue[$i][5] += $dy }; for ($i = 0; $i -lt $probes.Count; $i++) { $probes[$i][1] += $dx; $probes[$i][2] += $dy }; $shifted = $true; Say "spawn check: view is off by $dx,$dy from the reference - placements shifted to match" }
    else { Say "spawn check: view is off by $dx,$dy - too far, placements may miss" } }
  else { Say "spawn check: Exit sign at $($anchorNow[0]),$($anchorNow[1]) (no reference saved yet)" } } catch { Say "spawn check error: $($_.Exception.Message)" }
while (-not (Test-Path $stop) -and ((Get-Date) - $t0).TotalMinutes -lt $MaxMin) {
  Start-Sleep -Milliseconds 2200
  try {
    if (-not (Rbx-Front)) { continue }
    Rbx-Move 1700 1320; Start-Sleep -Milliseconds 250
    $wave = Wave; $base = Base
    if (-not $wave -and $base -lt 0) { $miss++; if ($miss -ge 8) { Say "match no longer on screen"; break }; continue }
    $miss = 0; $m = Money
    if ($wave -and $wave -ne $lastWave) { $lastWave = $wave; Say "wave $wave  base $base  money $m  units $units" }
    if ($m -lt 0) { continue }
    if ($queue.Count -gt 0) {
      if ($m -ge $cost[$queue[0][0]]) { $q = $queue[0]
        Rbx-Key (48 + $q[0]); Start-Sleep -Milliseconds 450; Rbx-Click $q[1] $q[2]; Start-Sleep -Milliseconds 700; Rbx-Key 81; Start-Sleep -Milliseconds 300
        Rbx-Move 1700 1320; Start-Sleep -Milliseconds 350; $m2 = Money
        if ($m2 -lt $m) { $units++; $placedOk++; $placed += ,@($q[0], $q[1], $q[2], 1); Say "placed slot $($q[0]) at $($q[1]),$($q[2])  (money $m -> $m2)"; if ($placedOk -eq 4 -and $anchorNow -and -not $shifted -and -not (IniGet "${stage}_anchor")) { IniSet "${stage}_anchor" "$($anchorNow[0]),$($anchorNow[1])"; Say "spawn check: saved this view as the reference ($($anchorNow[0]),$($anchorNow[1]))" } } else { $queue[0][3]++
          if ($queue[0][3] -lt $offs.Count) { $o2 = $offs[$queue[0][3]]; $queue[0][1] = $queue[0][4] + $o2[0]; $queue[0][2] = $queue[0][5] + $o2[1]; Say "slot $($q[0]) would not go at $($q[1]),$($q[2]) - trying $($queue[0][1]),$($queue[0][2])"; continue }
          Say "slot $($q[0]) near $($queue[0][4]),$($queue[0][5]) did not place after $($offs.Count) tries, giving up on it" }
        if ($queue.Count -gt 1) { $queue = @($queue[1..($queue.Count - 1)]) } else { $queue = @() } }
      continue }
    $todo = @($placed | Where-Object { $_[3] -lt 4 })
    if ($todo.Count -gt 0) { $u = $todo | Sort-Object { $_[3] } | Select-Object -First 1; $need = $upCost[$u[0]][$u[3] - 1]
      if ($m -ge $need) { Rbx-Click $u[1] ($u[2] - 60); Start-Sleep -Milliseconds 650; Rbx-Key 69; Start-Sleep -Milliseconds 450; Rbx-Click 3314 405; Start-Sleep -Milliseconds 300
        Rbx-Move 1700 1320; Start-Sleep -Milliseconds 350; $m2 = Money
        if ($m2 -lt $m) { $u[3]++; Say "upgraded slot $($u[0]) at $($u[1]),$($u[2]) to level $($u[3])  (money $m -> $m2)" } else { $u[3] = 9; Say "could not upgrade the unit at $($u[1]),$($u[2]) (money $m -> $m2), leaving it" } }
      continue }
    if (-not $advanced) { $advanced = $true
      if ($AdvanceMs -gt 0) { Rbx-Hold 87 $AdvanceMs; Start-Sleep -Milliseconds 500; Say "all units down, walked to the entrance" }
      continue }
    if ($probes.Count -gt 0 -and $m -ge 7000) { $q = $probes[0]
      Rbx-Key (48 + $q[0]); Start-Sleep -Milliseconds 450; Rbx-Click $q[1] $q[2]; Start-Sleep -Milliseconds 800; Rbx-Key 81; Start-Sleep -Milliseconds 300
      Rbx-Move 1700 1320; Start-Sleep -Milliseconds 350; $m2 = Money
      if ($m2 -lt $m) { Rbx-Click $q[1] ($q[2] - 60); Start-Sleep -Milliseconds 900; Rbx-Move 1700 1320; Start-Sleep -Milliseconds 250
        for ($k = 1; $k -le 7; $k++) { Rbx-Shot (Join-Path $upDir ("{0}_slot{1}_{2}.png" -f $Tag, $q[0], $k)) 2540 300 880 800; Rbx-Key 69; Start-Sleep -Milliseconds 900; Rbx-Move 1700 1320; Start-Sleep -Milliseconds 200 }
        Rbx-Click 3314 405; Start-Sleep -Milliseconds 400; Rbx-Move 1700 1320; Say "upgrade panels saved for slot $($q[0])" }
      else { Say "probe slot $($q[0]) did not place (money $m -> $m2)" }
      if ($probes.Count -gt 1) { $probes = @($probes[1..($probes.Count - 1)]) } else { $probes = @() } }
  } catch { Say "error: $($_.Exception.Message)" }
}
Say "defend finished ($Tag): last wave [$lastWave]"
