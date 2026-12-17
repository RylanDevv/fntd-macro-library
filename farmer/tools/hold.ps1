$out = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "hold_out.txt"
$m = New-Object System.Threading.Mutex($false, "ROBLOX_singletonMutex")
$got = $false
while (-not $got) {
  try { $got = $m.WaitOne(1000) } catch [System.Threading.AbandonedMutexException] { $got = $true }
}
Set-Content -Path $out -Value ("held " + (Get-Date -Format s)) -Encoding UTF8
while ($true) { Start-Sleep -Seconds 3600 }
