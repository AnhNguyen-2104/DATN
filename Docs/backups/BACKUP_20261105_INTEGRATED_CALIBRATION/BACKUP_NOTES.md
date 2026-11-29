# Backup Checkpoint & Timing Disclosure

## Initial Baseline Checkpoint (Wave 1)
Created prior to any source or configuration changes:
* **Directory**: `Docs/BACKUP_20261105_INTEGRATED_CALIBRATION/`
* **Checksum File**: `Docs/BACKUP_20261105_INTEGRATED_CALIBRATION/sha256_checkpoint.txt`
* **Covered Files**:
  * `App/Vision/App.xaml.cs`
  * `App/Vision/MainWindow.xaml`
  * `App/Vision/MainWindow.xaml.cs`
  * `App/Vision/Dashboard.cs`
  * `App/Vision/StationOverview.cs`
  * `App/Vision/StationDashboards.cs`
  * `App/Vision/MainWindow.OfflineEval.cs`
  * `App/Vision/Vision/OfflineCenterAngleDetector.cs`
  * `App/Vision/PlateVision50.csproj`
  * `App/Tests/Program.cs`
  * `App/Tests/Tests.csproj`

## Honest Timing Disclosure: Wave 2 Bridge Isolation Edits
* **Files Modified in Wave 2**:
  * `App/Vision/TwinCAT/AdsFifoBenchBridge.cs`
  * `App/Vision/TwinCAT/AdsPreview.cs`
  * `App/Vision/Vision/LineMailboxProtocol.cs`
* **Honest Disclosure**:
  Pre-edit backup was omitted for these three files before Wave 2 edits; git HEAD is the repository baseline, not guaranteed exact pre-task contents with uncommitted dirt; cannot retroactively satisfy pre-edit rule.
  To preserve the nearest available baseline, true pre-wave-2 contents have been reconstructed post-edit from commit history and recorded edits in:
  `Docs/BACKUP_20261105_INTEGRATED_CALIBRATION/reconstruction_post_edit/`
  These files are explicitly labeled as **reconstruction post-edit** and do not claim to be retroactive pre-edit snapshots.
