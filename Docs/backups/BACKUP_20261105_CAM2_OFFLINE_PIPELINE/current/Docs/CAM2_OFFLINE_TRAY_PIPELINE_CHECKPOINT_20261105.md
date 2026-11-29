# CAM2 Offline Vision Processing & Tray Allocator Pipeline — Checkpoint & Backup Record

**Date:** 2026-11-05  
**Subsystem:** Station 02 (CAM2 / SCARA) Offline Vision Processing & Tray Simulator  
**Safety Classification:** Pure Offline Simulator / Zero PLC Writes / Software RESERVED/UNCOMMISSIONED  
**Backup Directory:** `Docs/BACKUP_20261105_CAM2_OFFLINE_PIPELINE/`  

---

## 1. Executive Summary & Honest Timing Disclosure

### 1.1 Timing Disclosure (Post-Edit Snapshot)
In strict accordance with repository engineering standards and project directives:
- **Prior Condition:** The Station 02 (CAM2) offline vision processing, tracker key isolation, explicit UI configuration controls, and tray allocator features were already implemented and present in the working tree prior to the creation of a verified, restorable pre-edit backup directory.
- **Timing Nature:** This checkpoint and its corresponding backup archive `Docs/BACKUP_20261105_CAM2_OFFLINE_PIPELINE/` were created **after source edits** had already been implemented in the working tree (post-edit snapshot).
- **Non-Retroactivity Statement:** AGENTS repository policy requires a restorable backup directory and documentation checkpoint **before** modifying source code. This post-edit snapshot and checkpoint **cannot and do not retroactively satisfy** the pre-edit backup requirement. They are established here to honestly disclose the sequence, record current working-tree provenance, establish an immutable restore point going forward, and ensure full transparency.
- **Verification Limitation:** Implementation and offline/synthetic verification complete; CAM2 production live-camera acceptance not verified. Production hardware runs, live-camera acceptance, and physical/electrical isolation of Station 02 SCARA hardware remain NOT VERIFIED.

---

## 2. Backup Archive Structure & Provenance

### 2.1 Directory Structure
The backup archive is organized into two distinct subdirectories under `Docs/BACKUP_20261105_CAM2_OFFLINE_PIPELINE/`:

```
Docs/BACKUP_20261105_CAM2_OFFLINE_PIPELINE/
├── current/                        # Exact working-tree state as of 2026-11-05 (9 files)
│   ├── App/
│   │   ├── Tests/
│   │   │   ├── Program.cs
│   │   │   └── Tests.csproj
│   │   └── Vision/
│   │       ├── MainWindow.xaml
│   │       ├── MainWindow.xaml.cs
│   │       ├── StationDashboards.cs
│   │       └── Vision/
│   │           ├── Camera2Pipeline.cs
│   │           └── OfflineTrayAllocator.cs
│   └── Docs/
│       ├── CAM2_OFFLINE_TRAY_PIPELINE_20261105.md
│       └── CAM2_OFFLINE_TRAY_PIPELINE_CHECKPOINT_20261105.md
│
├── tracked-baseline/               # Clean baseline copies extracted from git HEAD (commit 9db873b) (5 files)
│   └── App/
│       ├── Tests/
│       │   ├── Program.cs
│       │   └── Tests.csproj
│       └── Vision/
│           ├── MainWindow.xaml
│           ├── MainWindow.xaml.cs
│           └── StationDashboards.cs
│
└── PROVENANCE.txt                  # Integrity manifest and provenance explanation
```

### 2.2 Provenance & Baseline Explanation
- **`current/` Subdirectory (9 files):**
  - Contains exact, byte-for-byte copies of all files touched or created by the CAM2 offline pipeline implementation in the current working tree.
  - Newly created files (`OfflineTrayAllocator.cs`, `Camera2Pipeline.cs`, `CAM2_OFFLINE_TRAY_PIPELINE_20261105.md`, and `CAM2_OFFLINE_TRAY_PIPELINE_CHECKPOINT_20261105.md`) exist only in `current/` because they did not exist in git `HEAD`.
- **`tracked-baseline/` Subdirectory (5 files):**
  - Contains files extracted directly from git `HEAD` (commit `9db873b: feat(repo): preserve DATN vision, TwinCAT, PLC-Q safety errata, MVS loader, and documented checkpoints`).
  - **Important Provenance Note:** Because other engineering tasks (e.g., Conveyor Subsystem Calibration Mode, Station 01 Basler USB / Station 02 Hikrobot GigE vendor isolation, and working-tree test suites) were developed or refined in the working tree, diffs between `tracked-baseline/` (commit `9db873b`) and `current/` include both CAM2 pipeline modifications and prior working-tree developments. The baseline reflects the repository's last committed state at `HEAD`.
- **PLC Files Strictly Untouched:**
  - `PLC/TwinCAT/DATN/DATN.tsproj` contains a pre-existing working-tree modification (Ethernet device adapter binding `\DEVICE\{6904C3DC-C847-4106-9980-927EFD4F47F5}` instead of `\DEVICE\{C6F23979-AB62-4A1F-B498-D00745F7AF69}`).
  - **Zero PLC files were modified** by this CAM2 offline pipeline task or this backup task. The pre-existing working-tree diff in `DATN.tsproj` was preserved without touch.

---

## 3. Scope of Changed Paths

| Component | Path | Status | Role & Scope in CAM2 Pipeline |
| --- | --- | --- | --- |
| Allocator | `App/Vision/Vision/OfflineTrayAllocator.cs` | New File | Pure in-memory tray grid allocator; fail-closed constructor; deterministic sequential filling; bounds checking; rejection on tray full; audit logging. |
| Pipeline | `App/Vision/Vision/Camera2Pipeline.cs` | New File | Pure offline vision processing helper; fail-closed calibration guard (`IsCalibrationValid`); isolated tracker key namespace (`CAM2/...`); transactional config application. |
| Specification | `Docs/CAM2_OFFLINE_TRAY_PIPELINE_20261105.md` | New File | Technical design documentation detailing layout parameters, anti-default policies, zero-write boundaries, and future commissioning milestones. |
| Checkpoint | `Docs/CAM2_OFFLINE_TRAY_PIPELINE_CHECKPOINT_20261105.md` | New File | Formal audit checkpoint and backup verification document with timing disclosure, build/test observations, and hash manifests. |
| UI XAML | `App/Vision/MainWindow.xaml` | Tracked / Modified | Adds `SettingsStation2Tab` with explicit input boxes for calibration (scale, origin, offsets, plate size, hole pitch), tray geometry (rows, cols, pitch, origin, angle), workspace bounds (MinX, MaxX, MinY, MaxY), and Apply/Reset buttons. |
| UI Logic | `App/Vision/MainWindow.xaml.cs` | Tracked / Modified | Integrates `PollCamera2()`, `TryApplyStation2OfflineConfig()`, transactional atomic application, fail-closed reset, and truthful live label (`CAM 2 · VISION ONLY`). |
| Dashboard | `App/Vision/StationDashboards.cs` | Tracked / Modified | Displays CAM2 vision results when calibrated (`S2Track`, `S2Detect`, `S2Confidence`, `S2Pose`, `S2QueueDepth`, `S2Vertex`), while preserving fail-closed SCARA uncommissioned state. |
| Test Project | `App/Tests/Tests.csproj` | Tracked / Modified | Adds compilation links to `OfflineTrayAllocator.cs` and `Camera2Pipeline.cs`. |
| Test Suite | `App/Tests/Program.cs` | Tracked / Modified | Adds test coverage for tray allocator edge cases, calibration fail-closed rules, tracker key isolation, synthetic positive pipeline crossing, and zero-write PLC verification. |
| PLC Project | `PLC/TwinCAT/DATN/DATN.tsproj` | Tracked / Untouched | Pre-existing working-tree adapter diff preserved; strictly untouched. |

---

## 4. Build and Test Evidence (Observed Report)

Per strict directives, no source code was edited, no build was triggered, and no fresh tests were executed during this backup/checkpoint task. Only the exact observed commands, configurations, and results from prior worker agents are documented below:

### 4.1 Documented Prior Build Evidence
- **Tests Project (Debug):**
  - Command: `dotnet build App/Tests/Tests.csproj -c Debug`
  - Result: `Build succeeded. 0 Warning(s), 0 Error(s)`
- **PlateVision WPF Application (Release with PylonRoot):**
  - Command: `dotnet build App/Vision/PlateVision50.csproj -c Release -p:PylonRoot="C:\Program Files\Basler\pylon"`
  - Result: `Build succeeded. 0 Warning(s), 0 Error(s)`
- **Solution Build (Debug with PylonRoot):**
  - Command: `dotnet build App/DATN_WPF.sln -c Debug -p:PylonRoot="C:\Program Files\Basler\pylon"`
  - Result: `Build succeeded. 0 Warning(s), 0 Error(s)`
- **Build Errors:** 0 errors across Solution, App, and Test projects.

### 4.2 Documented Prior Test Execution Evidence
- **Test Execution (Debug, no-build):**
  - Command: `dotnet run --project App/Tests/Tests.csproj -c Debug --no-build`
- **TDD Test Progression Across Rounds:**
  - **TDD Red Round 1 (Initial Failure Baseline):** `TOTAL_TEST_FAILURES=10` (initial failing assertions prior to implementation).
  - **TDD Red Round 2 (Intermediate Refinement):** `TOTAL_TEST_FAILURES=2` (two failing assertions remaining before final pass).
  - **Final Green Run:** `TOTAL_TEST_FAILURES=0` (all test checks passing).
  - **Honest Test Total Disclosure:** Red totals were **NOT 0**; TDD red outputs were observed as 10 and 2 failures in separate intermediate rounds before reaching the final green state with 0 failures.
- **Test Suite Scope:** `App/Tests/Program.cs` contains a custom regression suite covering midline tracking, coordinate mapping, interlock rules, camera transport policies, MVS loader discovery, conveyor calibration reset logic, Station 02 offline tray allocator edge cases, Station 02 fail-closed calibration validation, and zero PLC write boundary assertions (`FakeAdsMailboxTransport.Writes.Count == 0`).

---

## 5. Offline Scope & Functional Architecture

### 5.1 Pure Offline Simulation Model
The Station 02 pipeline operates exclusively within PC memory and WPF presentation:
1. **Calibration Guard:**
   - Evaluated via `Camera2Pipeline.IsCalibrationValid(options)`.
   - Requires explicit positive `FixedMmPerPixel > 0`, positive `PlateSizeMm > 0`, positive `HolePitchMm > 0`, and finite numeric values for all origin/offset parameters.
   - If uncalibrated, fails closed: returns `Processed = false`, `Calibrated = false`, `PlateDetected = false`, and outputs HUD label `"CAM 2 · UNCALIBRATED (FAIL CLOSED)"`. No workpiece pose or tray allocation is emitted.
2. **Tracker Key & Cross-Camera Isolation:**
   - CAM2 tracker key is generated via `Camera2Pipeline.BuildTrackerKey(deviceKeyOrIp)`.
   - Prefix `"CAM2/"` isolates Station 02 from Station 01 (`"CAM1/..."`) and demo replay (`"DEMO"`).
   - Independent tracker instances ensure no ID collisions or reset leakage across cameras.
3. **Explicit Parameter Validation (Anti-Default Policy):**
   - No hard-coded 3x4 tray defaults.
   - No hard-coded 40mm/50mm plate dimensions.
   - No auto origin semantics; NaN values strictly rejected.
   - All workspace boundary limits (`MinX`, `MaxX`, `MinY`, `MaxY`) are mandatory.
4. **Transactional Atomic Apply:**
   - All candidate options and allocators are constructed in local temporary variables first.
   - If allocator construction or bounds validation fails, application is aborted and `_optionsCam2` / `_s2TrayAllocator` remain unmutated.

---

## 6. SCARA Station Status & Boundary Verification

### 6.1 SCARA RESERVED and UNCOMMISSIONED
Station 02 SCARA robot hardware is software RESERVED/UNCOMMISSIONED; no mapped telemetry or command writer exists, and zero writes have been observed; physical/electrical isolation is NOT VERIFIED:
- **UI Header & Strip:**
  - `S2AlarmStrip.Text = "SCARA not commissioned; no robot/tray signal."`
  - Badges display: `SCARA not commissioned / SCARA ROBOT NOT COMM.`
  - Settings panel: `Robot access level: NO COMMANDS PERMITTED`
- **Truthful Live Camera Label:**
  - `S2FrameQuality.Text = "CAM 2 · VISION ONLY";` when live frames arrive from the Hikrobot GigE camera (offline/synthetic verification complete; live-camera production acceptance and hardware runs NOT VERIFIED).
  - Uncalibrated frames display `"CAM 2 · UNCALIBRATED (FAIL CLOSED)"`.
- **Mailbox Protocol Isolation:**
  - `LineMailboxProtocol` rejects any SCARA request with code: `REJECTED: SCARA required but not commissioned`.
- **Telemetry Display Isolation:**
  - Dashboard telemetry elements (`S2Link`, `S2Ready`, `S2Servo`, `S2Mode`, `S2Busy`, `S2Homed`, `S2X..S2Rz`, `S2CycleStatus`) remain strictly `UNMAPPED`, `NO DATA`, or `NOT COMM.`
  - Symbol qualities for `GVL_SCARA.*` and `GVL_CAMERA2.*` return `RESERVED`.

### 6.2 Zero Live Writer Boundary
- **ADS Writes:** Zero Beckhoff ADS writes are initiated by Station 02 or CAM2 offline pipeline.
- **MC Writes:** Zero Mitsubishi MC protocol writes are initiated by Station 02.
- **Interlock Enforcement:** `LineInterlock` enforces `ScaraExcluded = true` for all line production commands.
- **Automated Regression Verification:** In `App/Tests/Program.cs`, the test verifies `FakeAdsMailboxTransport.Writes.Count == 0` during frame ingestion, plate detection, midline crossing, and tray allocation.
- **Untouched PLC Sources:** Zero PLC project or program files were modified.

---

## 7. Remaining Limitations & Prerequisites for Future Commissioning

**Scope & Verification Limitation:** Implementation and offline/synthetic verification complete; CAM2 production live-camera acceptance not verified. Production hardware runs, live-camera acceptance, and physical/electrical isolation remain NOT VERIFIED.

Before live SCARA commissioning, electrical power-up, or PLC actuation can occur, the following milestones are strictly required:

1. **TwinCAT PLC Symbol Definition & Handshakes:**
   - Station 02 SCARA is software RESERVED/UNCOMMISSIONED (physical/electrical isolation NOT VERIFIED); no validated TwinCAT PLC symbols exist for Station 02 robot handshakes (`GVL_SCARA.*`).
   - Verified command and handshake mailbox registers for pick-and-place actuation are not defined.
2. **Safety Chain & Physical Interlocks:**
   - Commissioning of dual-channel physical emergency stop chains for Station 02.
   - Verification that `LineInterlock.ScaraExcluded` gating can safely transition from unconditional `true` to verified conditional gating.
3. **Physical Optical Homography Calibration:**
   - Physical calibration target board measurement for Station 02 Hikrobot GigE sensor to establish true mm/px scale and homography matrix relative to the SCARA base coordinate origin.
4. **Physical Tray Fixture & Part Sensor Commissioning:**
   - Wiring and verification of physical sensors: tray present switch, part seat vacuum feedback, and pneumatic gripper open/close reed switches.
5. **Formal Dual-Operator Acceptance Review:**
   - Formal safety sign-off before enabling any live ADS write pathways for Station 02.

---

## 8. Backup Verification & Cryptographic Hashes

All 14 backup files (9 in `current/`, 5 in `tracked-baseline/`) were verified to exist, be readable, and have identical byte contents to their respective sources.

### 8.1 Current Working-Tree Files (`current/`)

| File Path | Size (Bytes) | Git Blob SHA-1 | SHA-256 Checksum |
| --- | --- | --- | --- |
| `current/App/Vision/Vision/OfflineTrayAllocator.cs` | 10,937 | `bbac9cd05674e76e5893bc36cde1610715642b34` | `a211216b1764b1c95f34e7cb1aacd05d803a5e2176467f7a5fe16ca19f278898` |
| `current/App/Vision/Vision/Camera2Pipeline.cs` | 10,577 | `f2113abb649acbdb90aec73c5781e498bd1d602c` | `c327551916d767d20cec83451aad4fa4a6e47b67f41e6ce92d8f38bb4fc89aca` |
| `current/App/Vision/MainWindow.xaml` | 187,832 | `fb760f82c8dcf98e620ef064bb858df9f76b624c` | `7562542011eb8c371d8d139ffbeb064a90473aa66710cebe4a50f36704cf3b62` |
| `current/App/Vision/MainWindow.xaml.cs` | 83,842 | `93e6aa98f6075d64f970c3ead21c02baf1b5d415` | `aba8aaad02fbdd13a217916cf2dcf83906acc5d64cd96f5e37338f37e0871bbc` |
| `current/App/Vision/StationDashboards.cs` | 25,904 | `a672eb37fddc40aca7a43d60555ce1ad3f6c952e` | `448050994b8968960fdcd2504567989fada33c7d859d6a648dad9ece061f6396` |
| `current/App/Tests/Tests.csproj` | 1,960 | `e02bd34e88920675b93c2edd0e465c127766699c` | `96d5fdebe3a363fdec049c672c359310c72f38cf78fdf70077a9ae5d2e319810` |
| `current/App/Tests/Program.cs` | 221,215 | `a7edbc04ac875a146e97c4f052d8374ea40b297e` | `839a3a0d694f546c7bb518716d7df486e6bfc54890af4bf7561dde01e211077b` |
| `current/Docs/CAM2_OFFLINE_TRAY_PIPELINE_20261105.md` | 8,446 | `426661f404b91ff938dd44062170207770de70fb` | `26ff7ca0db2f3a3502b884867868fcf9c9345f0d81039ea471f5e837f5b2bfe7` |
| `current/Docs/CAM2_OFFLINE_TRAY_PIPELINE_CHECKPOINT_20261105.md` | 17,343 | *(Self-referential)* | *(Synchronized copy; checksum audited in PROVENANCE.txt)* |

### 8.2 Tracked Baseline Files (`tracked-baseline/` from HEAD `9db873b`)

| File Path | Size (Bytes) | Git Blob SHA-1 | SHA-256 Checksum |
| --- | --- | --- | --- |
| `tracked-baseline/App/Vision/MainWindow.xaml` | 170,755 | `548d10ec4bf22a451907aa1d8c7d327948ac8208` | `81ef2c5e36285ee83f233f59c6f8c1a1ee3af21a4df2fb0e68f18f5bb751d2b5` |
| `tracked-baseline/App/Vision/MainWindow.xaml.cs` | 69,245 | `11660264ad5e07e7702cb0cbf045a94bf74cced8` | `696183bd3e1c7ebae490af8dcacd990e2df47bb008ae869a4699e2d6e592f920` |
| `tracked-baseline/App/Vision/StationDashboards.cs` | 24,443 | `f6cd3cd1c6b21718d8720eaae30948a5c8a39471` | `42decffa130570b2308b8fb91ca9157d280b3fb71f3e2dc900574020bb76e416` |
| `tracked-baseline/App/Tests/Tests.csproj` | 1,682 | `9f785c1a9d08f883eba1b70fc39e94837fc6ac30` | `f016ae15dd1ff3886e28ad7b7332d7d7490980a095cd934c06fa000d5d58667b` |
| `tracked-baseline/App/Tests/Program.cs` | 166,152 | `ae097cfcebb05e70385d4306ba56caf2b600beb8` | `6c1e7a5a77965d3585fadd29904986fc41f4bfea296a77443009814bf55aa422` |
