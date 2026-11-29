# Camera-only NIC filter isolation; does NOT alter Ethernet or Ethernet 4.
# This script automatically restores changed bindings if Hikrobot SDK still sees no device.
$ErrorActionPreference='Stop'
$log='E:\Orca\DATN\Docs\CAMERA_GIGE_FILTER_TEST_20261028.log'
function Say($msg) { $line=(Get-Date -Format o)+' '+$msg; Add-Content -LiteralPath $log -Value $line; Write-Output $line }
$nics=@('Ethernet 2','Ethernet 3')
$expected=@{'Ethernet 2'='78-D0-04-2B-02-3A';'Ethernet 3'='78-D0-04-2B-02-3B'}
foreach($nic in $nics) {
  $a=Get-NetAdapter -Name $nic
  if($a.MacAddress -ne $expected[$nic]) { throw "NIC mismatch: $nic" }
}
$principal=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if(-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Administrator required'}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss'
$backup="E:\Orca\DATN\Docs\CAMERA_GIGE_BINDINGS_$stamp.json"
Get-NetAdapterBinding -Name $nics | Select-Object Name,ComponentID,DisplayName,Enabled |
  ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $backup -Encoding UTF8
Say "BACKUP $backup"
$ids=@('neptunegev','StGigE','basler_pylonGEV')
$changed=New-Object System.Collections.Generic.List[object]
$keep=$false
try {
  foreach($nic in $nics) {
    foreach($cid in $ids) {
      $b=Get-NetAdapterBinding -Name $nic -ComponentID $cid -ErrorAction Stop
      if($b.Enabled) {
        Say "DISABLE $nic $cid"
        Disable-NetAdapterBinding -Name $nic -ComponentID $cid -Confirm:$false -ErrorAction Stop
        $changed.Add([pscustomobject]@{Name=$nic;ComponentID=$cid})
      }
    }
  }
  Start-Sleep -Seconds 3
  $env:PATH='C:\Program Files (x86)\Common Files\MVS\Runtime\Win64_x64;'+$env:PATH
  Add-Type -Path 'C:\Program Files (x86)\MVS\Development\DotNet\win64\net40\MvCameraControl.Net.dll'
  $devices=New-Object 'System.Collections.Generic.List[MvCameraControl.IDeviceInfo]'
  $rc=[MvCameraControl.DeviceEnumerator]::EnumDevices([MvCameraControl.DeviceTLayerType]::MvGigEDevice,[ref]$devices)
  Say ('MVS_SDK_RC=0x'+$rc.ToString('X8')+' COUNT='+$devices.Count)
  foreach($dev in $devices) {Say ('SDK_DEVICE '+$dev.ManufacturerName+'|'+$dev.ModelName+'|'+$dev.SerialNumber)}
  $keep=($rc -eq 0 -and $devices.Count -gt 0)
  if($keep){Say 'SDK FOUND devices; leave unrelated filters disabled on camera-only NICs'}
  else {Say 'SDK found no devices; restoring original bindings'}
} finally {
  if(-not $keep) {
    foreach($entry in $changed) {
      try {Enable-NetAdapterBinding -Name $entry.Name -ComponentID $entry.ComponentID -ErrorAction Stop;Say ('RESTORED '+$entry.Name+' '+$entry.ComponentID)}
      catch {Say ('RESTORE_ERROR '+$entry.Name+' '+$entry.ComponentID+' '+$_.Exception.Message)}
    }
  }
}
Say ('DONE MVS_FOUND='+$keep)
