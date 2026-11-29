# Restore PLC/Mitsubishi/DATN_LINE/Robot_SCARA from the pre-edit backup.
# Refuses to run while GX Works2 has the project open, because GX would
# rewrite _hdb on its next Save and silently undo the restore.
# Read-only with respect to the PLC: this touches files only.

param(
    [string]$Repo = 'E:\Orca\DATN',
    [string]$Backup = 'Docs\backups\_backup_20261129_pre_gx_apply\Robot_SCARA',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'

$src = Join-Path $Repo 'PLC\Mitsubishi\DATN_LINE\Robot_SCARA'
$bak = Join-Path $Repo $Backup
$expectHdb = 'aa9cb47089a209db41e7c54de3d5c2f8032261947e8a0a4d7aec5ec0dd8becf3'

if (-not (Test-Path $src)) { throw "source missing: $src" }
if (-not (Test-Path $bak)) { throw "backup missing: $bak" }

$gx = Get-Process GD2 -ErrorAction SilentlyContinue |
      Where-Object { $_.MainWindowTitle -match 'Robot_SCARA' }
if ($gx) {
    Write-Host ("REFUSING: GX Works2 pid {0} still has Robot_SCARA open." -f ($gx.Id -join ','))
    Write-Host 'Close that project without saving, then run this again.'
    exit 2
}

$bakHdb = Join-Path $bak '_hdb'
$got = (Get-FileHash -Algorithm SHA256 -LiteralPath $bakHdb).Hash.ToLower()
Write-Host ("backup _hdb sha256 = {0}" -f $got)
if ($got -ne $expectHdb) { throw "backup hash does not match the recorded pre-edit hash" }

Write-Host ("live  _hdb sha256 = {0}" -f (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $src '_hdb')).Hash.ToLower())

if (-not $Apply) {
    Write-Host ''
    Write-Host 'DRY RUN. Re-run with -Apply to copy the backup over the live project.'
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$aside = Join-Path $Repo ("Docs\backups\_backup_{0}_pre_revert\Robot_SCARA" -f $stamp)
New-Item -ItemType Directory -Force -Path $aside | Out-Null
Copy-Item -Path (Join-Path $src '*') -Destination $aside -Recurse -Force
Write-Host ("current state saved aside: {0}" -f $aside)

Copy-Item -Path (Join-Path $bak '*') -Destination $src -Recurse -Force
$after = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $src '_hdb')).Hash.ToLower()
Write-Host ("restored _hdb sha256 = {0}" -f $after)
if ($after -ne $expectHdb) { throw "restore did not produce the expected hash" }
Write-Host 'OK: project files restored. Open GX Works2 and confirm ABS_Home body before any further work.'
