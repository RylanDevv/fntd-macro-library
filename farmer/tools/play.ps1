param([int]$BrowserPid = 0, [string]$Dir = "", [int]$WaitSec = 60, [string]$Job = "", [string]$Place = "105214520989640")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$out = Join-Path $here "play_out.txt"
$lines = @()
function Done { Set-Content -Path $out -Value $lines -Encoding UTF8; exit }
function RbxCount { return @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue).Count }
try {
  Add-Type -AssemblyName UIAutomationClient
  Add-Type -AssemblyName UIAutomationTypes
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -Namespace "" -Name FgWin -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c); [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h); [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra); [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e); [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool c); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid); [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId(); [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);'
  $AE = [System.Windows.Automation.AutomationElement]
  $TS = [System.Windows.Automation.TreeScope]
  $btnCond = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
  $chkCond = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::CheckBox)
  $boxCond = New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, "game-details-play-button-container")
  $winCond = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Window)
  function DismissNag($w) {
    try {
      foreach ($m in $w.FindAll($TS::Descendants, $winCond)) {
        if ($m.Current.Name -match 'Protect Your Account|2-Step|2 Step|Verification|Verify your|Add Email|Secure your') {
          $x = $m.FindFirst($TS::Descendants, (New-Object System.Windows.Automation.AndCondition($btnCond, (New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, 'Close')))))
          if ($x) { try { $x.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $script:lines += "closed a Roblox pop-up ('" + $m.Current.Name + "')"; Start-Sleep -Milliseconds 800 } catch {} }
        }
      }
    } catch {}
  }
  function GetWins {
    $ids = @()
    if ($Dir) { $ids = @(Get-CimInstance Win32_Process -Filter "Name='chrome.exe' or Name='msedge.exe' or Name='brave.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($Dir) -and $_.CommandLine -notmatch "--type=" } | ForEach-Object { [int]$_.ProcessId }) }
    elseif ($BrowserPid) { $ids = @($BrowserPid) }
    $res = @()
    foreach ($id in $ids) { foreach ($x in $AE::RootElement.FindAll($TS::Children, (New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty, $id)))) { $res += $x } }
    return ,$res
  }
  function Front($w) {
    $hw = [IntPtr]$w.Current.NativeWindowHandle
    if ([FgWin]::IsIconic($hw)) { [void][FgWin]::ShowWindow($hw, 9) }
    for ($k = 0; $k -lt 5; $k++) {
      if ([FgWin]::GetForegroundWindow() -eq $hw) { return $true }
      $fg = [FgWin]::GetForegroundWindow()
      $pp = [uint32]0; $tgtTid = [FgWin]::GetWindowThreadProcessId($hw, [ref]$pp)
      $qq = [uint32]0; $fgTid = [FgWin]::GetWindowThreadProcessId($fg, [ref]$qq)
      $me = [FgWin]::GetCurrentThreadId()
      [void][FgWin]::AttachThreadInput($me, $fgTid, $true); [void][FgWin]::AttachThreadInput($me, $tgtTid, $true)
      [FgWin]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [FgWin]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
      [void][FgWin]::ShowWindow($hw, 9); [void][FgWin]::BringWindowToTop($hw); [void][FgWin]::SetForegroundWindow($hw)
      [void][FgWin]::AttachThreadInput($me, $tgtTid, $false); [void][FgWin]::AttachThreadInput($me, $fgTid, $false)
      Start-Sleep -Milliseconds 400
      if ([FgWin]::GetForegroundWindow() -ne $hw -and $k -ge 1) {
        # still blocked: push whatever holds the front out of the way, then ask again
        $fg2 = [FgWin]::GetForegroundWindow()
        if ($fg2 -ne [IntPtr]::Zero -and $fg2 -ne $hw) { [void][FgWin]::ShowWindow($fg2, 6); Start-Sleep -Milliseconds 300 }
        [void][FgWin]::ShowWindow($hw, 6); Start-Sleep -Milliseconds 200; [void][FgWin]::ShowWindow($hw, 9); [void][FgWin]::SetForegroundWindow($hw); Start-Sleep -Milliseconds 400
      }
    }
    return ([FgWin]::GetForegroundWindow() -eq $hw)
  }
  $start = RbxCount
  $deadline = (Get-Date).AddSeconds($WaitSec)
  $firstSeen = $null; $lastClick = $null; $jobTries = 0; $clicks = 0; $prompts = 0; $lastTitle = ""; $noBox = $null; $escs = 0
  while ((Get-Date) -lt $deadline) {
    if ((RbxCount) -gt $start) { $lines += "RESULT launched"; Done }
    foreach ($w in (GetWins)) {
      $lastTitle = $w.Current.Name
      $open = $null
      foreach ($b in $w.FindAll($TS::Descendants, $btnCond)) { if ($b.Current.Name -like "Open Roblox*") { $open = $b } }
      if ($open) {
        if ($prompts -ge 5) { continue }
        $prompts++
        Start-Sleep -Milliseconds 1500
        try {
          foreach ($c in $w.FindAll($TS::Descendants, $chkCond)) {
            if ($c.Current.Name -like "Always allow*") { try { $tp = $c.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern); if ($tp.Current.ToggleState -ne [System.Windows.Automation.ToggleState]::On) { $tp.Toggle(); $lines += "ticked always allow" } } catch {} }
          }
          if (Front $w) {
            $open.SetFocus(); Start-Sleep -Milliseconds 250
            [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
            $lines += "accepted the Open Roblox prompt"
          } else { $lines += "could not bring the browser to the front for the prompt" }
        } catch { $lines += "prompt press failed: " + $_.Exception.Message }
        Start-Sleep -Milliseconds 1500
        continue
      }
      DismissNag $w
      $box = $w.FindFirst($TS::Descendants, $boxCond)
      if (-not $box) {
        if ($lastTitle -like "*Roblox*") {
          if (-not $noBox) { $noBox = Get-Date }
          if (((Get-Date) - $noBox).TotalSeconds -ge 4 -and $escs -lt 4) {
            if (Front $w) { [System.Windows.Forms.SendKeys]::SendWait("{ESC}"); $escs++; $lines += "pressed Escape to close a pop-up on the page (try $escs)" }
            $noBox = Get-Date
          }
        }
        continue
      }
      $noBox = $null
      $play = $box.FindFirst($TS::Descendants, $btnCond)
      if (-not $play) { continue }
      if (-not $firstSeen) { $firstSeen = Get-Date }
      $ready = ((Get-Date) - $firstSeen).TotalSeconds -ge 5
      $again = (-not $lastClick) -or (((Get-Date) - $lastClick).TotalSeconds -ge 10)
      if ($ready -and $again -and $clicks -lt 4) {
        try {
          if ($Job -match '^[0-9a-fA-F\-]{36}$' -and $jobTries -lt 2 -and (Front $w)) {
            $jobTries++
            [System.Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep -Milliseconds 300
            [System.Windows.Forms.SendKeys]::SendWait("^l"); Start-Sleep -Milliseconds 400
            if ([FgWin]::GetForegroundWindow() -eq [IntPtr]$w.Current.NativeWindowHandle) {
              [System.Windows.Forms.SendKeys]::SendWait("javascript:Roblox.GameLauncher.joinGameInstance{(}" + $Place + ",'" + $Job + "'{)}"); Start-Sleep -Milliseconds 400
              [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
              $clicks++; $lastClick = Get-Date; $lines += "asked the page to join the same server (try $jobTries)"
            } else { $lastClick = (Get-Date).AddSeconds(-7); $lines += "browser lost focus before the join command" }
          } elseif (Front $w) {
            if ($Job) { $lines += "joining the same server did not start Roblox - using Play instead (may be a different server)" }
            $play.SetFocus(); Start-Sleep -Milliseconds 300
            if ($play.Current.HasKeyboardFocus) {
              [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
              $clicks++; $lastClick = Get-Date; $lines += "pressed Play with the keyboard (try $clicks)"
            } else { $lastClick = Get-Date; $lines += "Play button would not take focus" }
          } else {
            $inv = $false
            try { $play.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $inv = $true } catch {}
            if ($inv) { $clicks++; $lastClick = Get-Date; $lines += "browser would not come to the front - pressed Play through accessibility instead (try $clicks)" }
            else { $lastClick = (Get-Date).AddSeconds(-7); $lines += "could not bring the browser to the front" }
          }
        } catch { $lines += "play click failed: " + $_.Exception.Message }
      }
    }
    Start-Sleep -Milliseconds 700
  }
  $lines += "page at the end: " + $lastTitle
  if (-not $firstSeen) { $lines += "RESULT no-play-button" } else { $lines += "RESULT no-launch after $clicks click(s), $prompts prompt(s)" }
} catch { $lines += "Error: $($_.Exception.Message)"; $lines += "RESULT error" }
Done
