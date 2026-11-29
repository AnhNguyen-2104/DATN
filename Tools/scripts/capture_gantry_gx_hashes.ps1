<#
Read-only hash capture for the GANTRY GX Works2 project.

Reads _hdb files and appends Docs/evidence/GANTRY_4V_GX_APPLY_20261129/hash_log.csv.
It does NOT write to, open, save, or rebuild the GX project.

Usage:
  powershell -NoProfile -ExecutionPolicy Bypass -File Tools\scripts\capture_gantry_gx_hashes.ps1 -Label preflight
#>
[CmdletBinding()]
param(
  [ValidateSet('preflight','step1','step2','step3','step4','step5','step6','final')]
  [string]$Label = 'preflight'
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = (Resolve-Path (Join-Path $scriptDir '..\..')).Path

$expectedBaseline = 'EB3D4389A8A6E7FEFA8B78E81F6997EAF68EEF8BA8E651CF7D80B6AC5E22E105'
$targets = [ordered]@{
  'live_hdb'            = @{ Path = (Join-Path $repo 'PLC\Mitsubishi\DATN_LINE\Robot_GANTRY\_hdb'); Expected = $expectedBaseline }
  'backup_20261124_hdb' = @{ Path = (Join-Path $repo 'Docs\backups\BACKUP_GANTRY_TRACKING_4V_QD62_20261124\Robot_GANTRY\_hdb'); Expected = $expectedBaseline }
  'backup_20261106_hdb' = @{ Path = (Join-Path $repo 'Docs\backups\BACKUP_20261106_GX_TRACKING_REWRITE\Robot_GANTRY\_hdb'); Expected = '59071D2CC465A7E6A52C45DE70E8C17B4B0C4C842825B7C8303FB274FDC9387A' }
}

$outDir = Join-Path $repo 'Docs\evidence\GANTRY_4V_GX_APPLY_20261129'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$log = Join-Path $outDir 'hash_log.csv'
if (-not (Test-Path -LiteralPath $log)) {
  'Timestamp,Label,Target,Bytes,SHA256,MatchExpected' | Set-Content -LiteralPath $log -Encoding utf8
}

$ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
foreach ($name in $targets.Keys) {
  $t = $targets[$name]
  if (-not (Test-Path -LiteralPath $t.Path)) {
    Write-Host ('MISSING  {0}  {1}' -f $name, $t.Path)
    Add-Content -LiteralPath $log -Value ('{0},{1},{2},,,MISSING' -f $ts, $Label, $name)
    continue
  }
  $file = Get-Item -LiteralPath $t.Path
  $hash = (Get-FileHash -LiteralPath $t.Path -Algorithm SHA256).Hash.ToUpper()
  $match = if ($hash -eq $t.Expected) { 'PASS' } else { 'FAIL' }
  Write-Host ('{0,-22} {1,10}  {2}  {3}' -f $name, $file.Length, $hash, $match)
  Add-Content -LiteralPath $log -Value ('{0},{1},{2},{3},{4},{5}' -f $ts, $Label, $name, $file.Length, $hash, $match)
}

if ($Label -ne 'preflight') {
  Write-Host 'Note: live_hdb FAIL vs baseline is expected after a Project > Save, not an error.'
}
Write-Host ('log -> {0}' -f $log)
