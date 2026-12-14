# HANDOFF -> lane WPF: 2 Hikrobot GigE cameras (2026-12-15)

> **Erratum 2026-12-15 (after Check review):** follow-ups in section 3 item 4 were completed on
> `bot/wpf` `0fd166bb86` for Basler sln removal and `CameraSlotModel` parking. CAM 2 detection is
> **not** active: CAM 2 is view-only; only CAM 1 at VIEW CAM 1 with fresh frames runs detection.
> Camera IP controls are on the **CAMERA / SOURCE** tab, not Settings. See
> `Docs/APP_HIK_2CAM_20261215.md` for current evidence.

From: Claude (owner session, NguyenAnh). To: WPF lane (`bot/wpf`, `E:\Orca\worktrees\wpf`).
Details of the change: `Docs/05_WPF_App/WPF_HIK_2CAM_20261215.md`.

## 1. What was changed (uncommitted, in E:\Orca\DATN working tree on `main`)
Owner request: WPF connects the 2 Hikrobot cameras, remove USB camera; each station shows its own camera.

| File | Change |
|---|---|
| `App/Vision/MainWindow.HikCameras.cs` (NEW) | CAM 1 + CAM 2 via `HikDirectIpCamera` (direct IP, no SDK enumeration), connect/disconnect, GVCP scan, VIEW selector, small preview, fixed station mapping, settings in `%LOCALAPPDATA%\PlateVision50_V2\hik_cameras.txt` |
| `App/Vision/MainWindow.xaml.cs` | Removed USB/Basler + `UnifiedCameraService` sessions, camera picker, single `_directHik`; OnTick -> `TickCameras()` |
| `App/Vision/MainWindow.xaml` | Operation bar: CONNECT 2 CAMERAS + VIEW (CAM 1/CAM 2) + small preview; CAMERA/SOURCE page: CAM 1/CAM 2 IP rows; OVERVIEW Station 01 = CAM 1 image, Station 02 = CAM 2 image (was placeholder); GANTRY tab = CAM 1, SCARA tab = CAM 2 |
| `App/Vision/StationOverview.cs` | `UpdateStationOverviewVision` per camera (FRAME LIVE / NO FRAME / DISCONNECTED) |
| `App/Vision/Dashboard.cs`, `MainWindow.GantryMc.cs` | Camera status text -> `CameraLiveSummary()` |
| `App/Vision/Vision/HikDirectIpCamera.cs` | BGR buffer 9 MB -> 32 MB (CAM 1 = 2592x1944 = 15 MB; old buffer dropped every frame silently) |
| `App/Vision/PlateVision50.csproj` | Removed `Dependencies/BaslerCamera` ProjectReference and `Dependencies/Devices/*` compile links (files kept on disk) |

Defaults: CAM 1 = 192.168.102.3 via Ethernet 3 (PC 192.168.102.20, MV-CE050-31GC); CAM 2 = 192.168.100.2 via Ethernet 4 (PC 192.168.100.10, MV-CS016-10GC).

Why direct IP: on AML-IPC the Hikrobot SDK enumeration returns 0 devices while Tailscale is up, and MVS "Add Remote Camera" set SCDA of both cameras to 192.168.100.10. Direct IP with the chosen NIC fixes both. Raw GVCP discovery works on both NICs.

Verified: `dotnet build -c Release` -> `ReleaseCandidate/HIK_2CAM_20261215_v2/` 0 errors (1 pre-existing CS8602 in MainWindow.GantryMc.cs:324); `App/Tests` TOTAL_TEST_FAILURES=0; live with Tailscale Up: CAM 1 ~24 fps, CAM 2 ~70 fps, OVERVIEW both stations FRAME LIVE, SCARA tab CAM 2 LIVE.
Safety: no camera parameter writes, no NIC/IP change, no PLC/robot/IO. MVS must be closed (one controlling client per camera).

## 2. Patch
`Docs/backups/WPF_HIK_2CAM_20261215.patch` (App/Vision only, includes the new file).
Checked: `git apply --check` is CLEAN on `E:\Orca\worktrees\wpf` (bot/wpf @562ee82). Pre-change originals: `Docs/backups/WPF_HIK_2CAM_20261215_pre/` (+SHA256.txt).

## 3. What the WPF lane should do next
1. **Land it on `bot/wpf` (single writer for App/)**: in `E:\Orca\worktrees\wpf`: `git apply E:\Orca\DATN\Docs\backups\WPF_HIK_2CAM_20261215.patch`, build Release to a new `ReleaseCandidate/` folder, run `App/Tests`, commit as e.g. `feat(wpf): two Hikrobot GigE cameras by direct IP; remove USB/Basler; per-station camera views`.
2. Make sure MovingPick (`MainWindow.MovingPick.cs`, the 1-line `MainWindow.xaml` change on bot/wpf) still builds/works together with the new camera code.
3. Send to Check for review; after it is merged, the owner will clean the duplicate copy from the main working tree (`git checkout -- App/Vision` + delete the new file) - do NOT touch the other uncommitted work in main (PLC `*.st`/GX files, Docs reorg into topic folders).
4. Follow-ups (not done, propose separately):
   - Remove `NVKProject.DotNet.BaslerCamera` from `App/DATN_WPF.sln` (still listed; project no longer referenced).
   - `Vision/CameraSlotModel.cs` is compiled but unused and still contains Basler/USB policy -> park (`Compile Remove`) or delete.
   - CAM 2 frames are now available (`_cams[1]`): future SCARA station-02 pipeline (`Camera2Pipeline.cs`, parked) can consume them; Station 02 is view-only today.
   - Detection runs on both cameras when START DETECTION is on (separate tracker per camera IP); HUD/coordinates belong to the VIEW camera. Decide whether CAM 2 should run the plate detector at all.
   - Optional: show a clear message when `MV_CC_OpenDevice` fails because MVS holds the camera.
5. Hardware note for the owner: CAM 1 image is very dark (lens cap / lighting / ExposureTime 5000 us) - not a software issue.
