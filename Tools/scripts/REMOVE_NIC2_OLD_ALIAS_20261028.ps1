$ErrorActionPreference='Stop'
$nic='Ethernet 2'
$old='169.254.29.19'
$log='E:\Orca\DATN\Docs\NIC2_OLD_ALIAS_REMOVAL_20261028.log'
$adapter=Get-NetAdapter -Name $nic
if($adapter.MacAddress -ne '78-D0-04-2B-02-3A'){throw "NIC MAC mismatch"}
$p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Requires Administrator'}
$primary=Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4 | Where-Object {$_.IPAddress -eq '169.254.113.20' -and $_.PrefixLength -eq 24}
if(-not $primary){throw 'NIC primary expected 169.254.113.20/24 absent, refusing'}
$entries=@(Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4 -PolicyStore ActiveStore)
if($entries.IPAddress -contains $old){
  Remove-NetIPAddress -InterfaceAlias $nic -IPAddress $old -AddressFamily IPv4 -PolicyStore ActiveStore -Confirm:$false -ErrorAction Stop
  'Removed obsolete ACTIVE alias 169.254.29.19' | Tee-Object -FilePath $log
} else {'Legacy alias absent' | Tee-Object -FilePath $log}
$after=@(Get-NetIPAddress -InterfaceAlias $nic -AddressFamily IPv4 -PolicyStore ActiveStore)
$after | Select InterfaceAlias,IPAddress,PrefixLength | Format-Table -AutoSize | Out-String | Tee-Object -FilePath $log -Append
if($after.IPAddress -contains $old){'WARN: Alias still present' | Tee-Object -FilePath $log -Append}
