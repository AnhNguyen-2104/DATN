# AML-IPC temporary Hikrobot GEV filter isolation; no PLC/EtherCAT/NIC address changes.
$ErrorActionPreference='Stop'
$paths=@{'Ethernet 2'='78-D0-04-2B-02-3A';'Ethernet 3'='78-D0-04-2B-02-3B'}
$log='E:\Orca\DATN\Docs\HIK_FILTER_ISOLATION_20261028.log'
foreach($nic in $paths.Keys){if((Get-NetAdapter $nic).MacAddress -ne $paths[$nic]){throw "NIC mismatch $nic"}}
$p=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if(-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Requires Administrator'}
$base=Get-NetAdapterBinding -Name @('Ethernet 2','Ethernet 3') | Select-Object Name,ComponentID,Enabled
$base | ConvertTo-Json | Set-Content -LiteralPath 'E:\Orca\DATN\Docs\HIK_FILTER_BASELINE_20261028.json'
$changed=@()
try {
 foreach($nic in @('Ethernet 2','Ethernet 3')){
  $b=Get-NetAdapterBinding -Name $nic -ComponentID 'HKR_neuGEVFilter'
  if($b.Enabled){
   Disable-NetAdapterBinding -Name $nic -ComponentID 'HKR_neuGEVFilter' -Confirm:$false -ErrorAction Stop
   $changed+=,$nic
   Add-Content $log "DISABLED $nic HKR_neuGEVFilter"
  }
 }
 Start-Sleep -Seconds 3
 $env:PATH='C:\Program Files (x86)\Common Files\MVS\Runtime\Win64_x64;'+$env:PATH
 Add-Type -Path 'C:\Program Files (x86)\MVS\Development\DotNet\win64\net40\MvCameraControl.Net.dll'
 $list=New-Object 'System.Collections.Generic.List[MvCameraControl.IDeviceInfo]'
 $rc=[MvCameraControl.DeviceEnumerator]::EnumDevices([MvCameraControl.DeviceTLayerType]::MvGigEDevice,[ref]$list)
 $line='HIK_SDK_RC=0x'+$rc.ToString('X8')+' COUNT='+$list.Count
 Add-Content $log $line; Write-Output $line
 foreach($dev in $list){$line='FOUND '+$dev.ManufacturerName+' '+$dev.ModelName+' '+$dev.SerialNumber;Write-Output $line;Add-Content $log $line}
} finally {
 foreach($nic in $changed){
  Enable-NetAdapterBinding -Name $nic -ComponentID 'HKR_neuGEVFilter' -ErrorAction Stop
  Add-Content $log "RESTORED $nic HKR_neuGEVFilter"
 }
 Add-Content $log 'DONE all Hikrobot GEV filter bindings restored'
}
