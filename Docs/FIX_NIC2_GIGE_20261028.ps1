# AML-IPC: Normalize camera-only Ethernet 2 to 169.254.113.20/24.
# This script touches no other adapters, cameras, PLC, ADS or EtherCAT.
$ErrorActionPreference='Stop'
$nic='Ethernet 2'
$expectMac='78-D0-04-2B-02-3A'
$correctIP='169.254.113.20'
$oldIP='169.254.29.19'
$baseline='E:\Orca\DATN\Docs\NIC2_PRE_FIX_20261028_190318.json'
$log='E:\Orca\DATN\Docs\NIC2_FIX_20261028.log'
function Log($message){ $line=(Get-Date -Format o)+' '+$message; Add-Content -LiteralPath $log -Value $line; Write-Host $line }
$adapter=Get-NetAdapter -Name $nic
if($adapter.MacAddress -ne $expectMac){throw 'Wrong adapter MAC: aborted'}
if(-not (Test-Path -LiteralPath $baseline)){throw 'Missing baseline'}
$p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Administrator permission needed'}
$ipv4=@(Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4)
$unknown=@($ipv4|Where-Object {$_.IPAddress -notin @($correctIP,$oldIP)})
if($unknown.Count){throw "Unexpected NIC address; refusing to change: $($unknown.IPAddress -join ',')"}
$other=@(Get-NetIPAddress -AddressFamily IPv4 | Where-Object {$_.IPAddress -eq $correctIP -and $_.InterfaceAlias -ne $nic})
if($other.Count){throw 'Address already exists on another adapter'}
Log 'BEGIN Normalize Ethernet 2; baseline preserved'
try {
  if($ipv4.IPAddress -contains $oldIP){Remove-NetIPAddress -InterfaceAlias $nic -IPAddress $oldIP -Confirm:$false;Log "Removed duplicate IP $oldIP"}
  $now=Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4 -ErrorAction Stop | Where-Object {$_.IPAddress -eq $correctIP}
  if(-not $now -or $now.PrefixLength -ne 24){
    if($now){Remove-NetIPAddress -InterfaceAlias $nic -IPAddress $correctIP -Confirm:$false;Log 'Removed old /16 on target IP'}
    New-NetIPAddress -InterfaceAlias $nic -IPAddress $correctIP -PrefixLength 24 -ErrorAction Stop | Out-Null
    Log "Assigned $correctIP/24"
  }
  $check=@(Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4)
  if($check.Count -ne 1 -or $check[0].IPAddress -ne $correctIP -or $check[0].PrefixLength -ne 24){throw 'Post-change NIC2 verification failure'}
  Log 'SUCCESS NIC2 exactly 169.254.113.20/24'
} catch {
  Log ('ERROR '+$_.Exception.Message)
  $current=@(Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4 -ErrorAction SilentlyContinue)
  if(-not ($current | Where-Object {$_.IPAddress -eq $correctIP})) {
    New-NetIPAddress -InterfaceAlias $nic -IPAddress $correctIP -PrefixLength 16 -ErrorAction Stop | Out-Null
    Log 'RECOVERY restored original target IP /16'
  }
  throw
}
Get-NetIPAddress -InterfaceAlias 'Ethernet 2','Ethernet 3' -AddressFamily IPv4 |
 Select-Object InterfaceAlias,IPAddress,PrefixLength | Format-Table -AutoSize
