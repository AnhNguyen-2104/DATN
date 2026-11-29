# AML-IPC camera NIC fix. Only Ethernet 3; no camera/PLC/EtherCAT configuration changes.
# Run from an elevated (Administrator) PowerShell. Optional: -Undo to restore original NIC3 IP.
param([switch]$Undo)
$ErrorActionPreference = 'Stop'
$alias = 'Ethernet 3'
$oldIp = '169.254.113.10'
$newIp = '192.168.50.10'
$nic = Get-NetAdapter -Name $alias
if ($nic.MacAddress -ne '78-D0-04-2B-02-3B') { throw "Aborted: Ethernet 3 MAC does not match verified camera NIC: $($nic.MacAddress)" }
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Open PowerShell as Administrator and rerun; no changes made.' }
$baseline = 'E:\Orca\DATN\Docs\CAMERA_NIC_BASELINE_20261028_132716.json'
if (-not (Test-Path -LiteralPath $baseline)) { throw "Missing baseline: $baseline" }
$conflict = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -eq $newIp -and $_.InterfaceAlias -ne $alias }
if ($conflict) { throw "IP $newIp already assigned to another NIC. No changes made." }
function HasIp([string]$value) { return [bool](Get-NetIPAddress -InterfaceAlias $alias -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object IPAddress -eq $value) }
if ($Undo) {
  if (-not (HasIp $oldIp)) { New-NetIPAddress -InterfaceAlias $alias -IPAddress $oldIp -PrefixLength 24 -ErrorAction Stop | Out-Null }
  if (HasIp $newIp) { Remove-NetIPAddress -InterfaceAlias $alias -IPAddress $newIp -Confirm:$false -ErrorAction Stop }
  Write-Host 'RESTORED Ethernet 3 to 169.254.113.10/24' -ForegroundColor Yellow
} else {
  if (-not (HasIp $newIp)) { New-NetIPAddress -InterfaceAlias $alias -IPAddress $newIp -PrefixLength 24 -ErrorAction Stop | Out-Null }
  if (HasIp $oldIp) { Remove-NetIPAddress -InterfaceAlias $alias -IPAddress $oldIp -Confirm:$false -ErrorAction Stop }
  Write-Host 'ETHERNET 3 IP FIX APPLIED: 192.168.50.10/24' -ForegroundColor Green
}
Get-NetIPAddress -InterfaceAlias 'Ethernet 2','Ethernet 3' -AddressFamily IPv4 |
  Select-Object InterfaceAlias,IPAddress,PrefixLength | Format-Table -AutoSize
foreach ($target in @('169.254.113.1','192.168.50.2')) {
  $route = Find-NetRoute -RemoteIPAddress $target -ErrorAction Stop | Select-Object -First 1
  Write-Host ("ROUTE {0} --> {1}" -f $target,$route.InterfaceAlias)
}
