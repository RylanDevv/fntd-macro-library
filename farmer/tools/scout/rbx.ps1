# Helper for driving the single Roblox window: only acts when Roblox is the foreground window.
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class RB {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rt, B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, int d, UIntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint type);
  [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool c);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
}
"@
[void][RB]::SetProcessDPIAware()
$script:Rbx = $null
function Rbx-Find { $p = @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }); if ($p.Count -ne 1) { throw "need exactly one Roblox window, found $($p.Count)" }; $script:Rbx = $p[0].MainWindowHandle; return $script:Rbx }
function Rbx-Front { if (-not $script:Rbx) { [void](Rbx-Find) }
  $hw = $script:Rbx
  if ([RB]::IsIconic($hw)) { [void][RB]::ShowWindow($hw, 9) }
  for ($k = 0; $k -lt 5; $k++) {
    if ([RB]::GetForegroundWindow() -eq $hw) { return $true }
    $fg = [RB]::GetForegroundWindow()
    $pp = [uint32]0; $tgt = [RB]::GetWindowThreadProcessId($hw, [ref]$pp)
    $qq = [uint32]0; $fgt = [RB]::GetWindowThreadProcessId($fg, [ref]$qq)
    $me = [RB]::GetCurrentThreadId()
    [void][RB]::AttachThreadInput($me, $fgt, $true); [void][RB]::AttachThreadInput($me, $tgt, $true)
    [RB]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [RB]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
    [void][RB]::ShowWindow($hw, 9); [void][RB]::BringWindowToTop($hw); [void][RB]::SetForegroundWindow($hw)
    [void][RB]::AttachThreadInput($me, $tgt, $false); [void][RB]::AttachThreadInput($me, $fgt, $false)
    Start-Sleep -Milliseconds 400
  }
  return ([RB]::GetForegroundWindow() -eq $hw) }
function Rbx-Origin { $pt = New-Object RB+P; [void][RB]::ClientToScreen($script:Rbx, [ref]$pt); $r = New-Object RB+R; [void][RB]::GetClientRect($script:Rbx, [ref]$r); return @($pt.X, $pt.Y, $r.Rt, $r.B) }
function Rbx-Move($x, $y) { if (-not (Rbx-Front)) { throw "Roblox is not in front" }; $o = Rbx-Origin; [void][RB]::SetCursorPos($o[0] + $x, $o[1] + $y); Start-Sleep -Milliseconds 60; [RB]::mouse_event(1, 1, 0, 0, [UIntPtr]::Zero); [RB]::mouse_event(1, -1, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80 }
function Rbx-Click($x, $y) { Rbx-Move $x $y; if ([RB]::GetForegroundWindow() -ne $script:Rbx) { throw "Roblox lost focus" }; [RB]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 70; [RB]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 120 }
function Rbx-Wheel($notches) { if ([RB]::GetForegroundWindow() -ne $script:Rbx) { throw "Roblox lost focus" }; [RB]::mouse_event(0x0800, 0, 0, 120 * $notches, [UIntPtr]::Zero); Start-Sleep -Milliseconds 250 }
function Rbx-Hold($vk, $ms) { if ([RB]::GetForegroundWindow() -ne $script:Rbx) { throw "Roblox lost focus" }; $sc = [byte][RB]::MapVirtualKey([uint32]$vk, 0); [RB]::keybd_event([byte]$vk, $sc, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds $ms; [RB]::keybd_event([byte]$vk, $sc, 2, [UIntPtr]::Zero); Start-Sleep -Milliseconds 120 }
function Rbx-Key($vk) { Rbx-Hold $vk 70 }
# Capture a client-area rectangle. Refuses unless Roblox is the foreground window right now.
function Rbx-Shot($file, $x = 0, $y = 0, $w = 0, $h = 0, $scaleTo = 0) {
  if ([RB]::GetForegroundWindow() -ne $script:Rbx) { throw "Roblox is not in front - nothing captured" }
  $o = Rbx-Origin; if ($w -le 0) { $w = $o[2] - $x }; if ($h -le 0) { $h = $o[3] - $y }
  $b = New-Object System.Drawing.Bitmap $w, $h; $g = [System.Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($o[0] + $x, $o[1] + $y, 0, 0, (New-Object System.Drawing.Size $w, $h)); $g.Dispose()
  if ([RB]::GetForegroundWindow() -ne $script:Rbx) { $b.Dispose(); throw "Roblox lost focus during capture - discarded" }
  if ($scaleTo -gt 0 -and $w -gt $scaleTo) { $s = New-Object System.Drawing.Bitmap $scaleTo, ([int]($h * $scaleTo / $w)); $g2 = [System.Drawing.Graphics]::FromImage($s); $g2.InterpolationMode = 'HighQualityBicubic'; $g2.DrawImage($b, 0, 0, $s.Width, $s.Height); $g2.Dispose(); $b.Dispose(); $b = $s }
  $b.Save($file); $b.Dispose() }


function Rbx-Grab($x, $y, $w, $h) {
  if ([RB]::GetForegroundWindow() -ne $script:Rbx) { throw "Roblox is not in front - nothing captured" }
  $o = Rbx-Origin; $b = New-Object System.Drawing.Bitmap $w, $h; $g = [System.Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($o[0] + $x, $o[1] + $y, 0, 0, (New-Object System.Drawing.Size $w, $h)); $g.Dispose()
  if ([RB]::GetForegroundWindow() -ne $script:Rbx) { $b.Dispose(); throw "Roblox lost focus during capture - discarded" }
  return $b }
