param([string]$Action = "status")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$out = Join-Path $here "multi_out.txt"
$lines = @()
try {
  Add-Type -Path (Join-Path $here "RbxHandles.cs")
  $procs = @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue)
  if ($procs.Count -eq 0) { $lines += "Roblox is not running." }
  foreach ($p in $procs) {
    $mb = [Math]::Round($p.WorkingSet64 / 1MB)
    if ($Action -eq "unlock") {
      $r = @([RbxHandles]::Find($p.Id, "ROBLOX_singletonEvent", $true)) + @([RbxHandles]::Find($p.Id, "RBXMAINWND-", $true)) + @([RbxHandles]::Find($p.Id, "RobloxPlayerBeta.exe.shm", $true)) + @([RbxHandles]::Find($p.Id, "RobloxPlayerBeta.exe.mtx", $true))
      $closed = @($r | Where-Object { $_ -like "* CLOSED" }).Count
      $failed = @($r | Where-Object { $_ -like "*FAILED*" }).Count
      if ($closed -gt 0) { $lines += "Roblox $($p.Id): $closed single-instance marker(s) removed." }
      elseif ($failed -gt 0) { $lines += "Roblox $($p.Id): could not remove the lock ($($r -join '; '))." }
      else { $lines += "Roblox $($p.Id): no lock found (already removed)." }
    } elseif ($Action -eq "trim") {
      $ok = [RbxHandles]::Trim($p.Id); Start-Sleep -Milliseconds 400; $p.Refresh(); $after = [Math]::Round($p.WorkingSet64 / 1MB)
      $lines += "Roblox $($p.Id): RAM $mb MB -> $after MB" + $(if (-not $ok) { " (trim refused)" } else { "" })
    } else {
      $r = [RbxHandles]::Find($p.Id, "ROBLOX_singletonEvent", $false)
      $locked = @($r | Where-Object { $_ -like "Event *" }).Count -gt 0
      $lines += "Roblox $($p.Id): RAM $mb MB, lock " + $(if ($locked) { "present" } else { "removed" })
    }
  }
} catch { $lines += "Error: $($_.Exception.Message)" }
Set-Content -Path $out -Value $lines -Encoding UTF8
