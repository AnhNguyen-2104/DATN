# Ezi-SERVO2 Removal and TwinCAT Cleanup Plan (2026-11-06)

## 1. Executive Summary & Context
The physical Ezi-SERVO2 rotary motor has been removed from the machine line.
The remaining motion scope is unchanged by this retirement:
1. **Gantry**: Mitsubishi PLC-Q / QD75 motion module over MC Protocol TCP (port 5010).
2. **SCARA**: Station 02, reserved and uncommissioned (no new contract introduced).

In accordance with direct instructions, all retired EziServo dependencies are cleanly removed from the maintained TwinCAT 3 project (`PLC/TwinCAT/DATN/`), cutting over completely without leaving disabled dead-code stubs or fake placeholders.

The scope of this task is strictly confined to `PLC/TwinCAT/` and this documentation. Application files (`App/`) and shared matrix documentation (`TAG_MATRIX.md`) are managed by parallel workers.

---

## 2. Inventory of Discovered EziServo Dependencies

### 2.1 PLC POU: `MAIN.TcPOU`
- **Declarations (lines 121–138)**:
  - `Axis1 : AXIS_REF;`
  - `fbServo : FB_EziServoControl;`
  - Operator control flags: `bServo_Enable`, `bServo_Reset`, `bServo_JogFwd`, `bServo_JogBwd`
  - Motion parameters: `rServo_Speed`, `rServo_Acc`, `rServo_Dec`
  - Feedback/status: `bServo_Ready`, `rServo_ActPos_Deg`, `rServo_ActVel_Deg_s`
- **System Stop Logic (lines 625–628)**:
  - Reset of `bServo_Enable`, `bServo_JogFwd`, `bServo_JogBwd`, `bServo_Reset` on `bSystemStopRequested`.
- **Motion FB Call (lines 737–756)**:
  - Call to `fbServo(Axis := Axis1, ...)` and auto-reset of `bServo_Reset`.
- **Diagnostic Interlock (lines 973–978)**:
  - `bDebugXYMachineStopped` gating checked `NOT bServo_JogFwd AND NOT bServo_JogBwd AND (ABS(rServo_ActVel_Deg_s) < 0.2)`.

### 2.2 PLC POU: `FB_EziServoControl.TcPOU`
- **File**: `PLC/TwinCAT/DATN/PLC1/POUs/FB_EziServoControl.TcPOU`.
- Sole consumer of the `Tc2_MC2` library blocks (`MC_Power`, `MC_MoveVelocity`, `MC_Halt`, `MC_Reset`).
- No other POU in `PLC1` calls or references `FB_EziServoControl`.
- **Action**: Completely delete this retired POU.

### 2.3 PLC Project File: `PLC1.plcproj`
- **Compile item (lines 58–60)**:
  - `<Compile Include="POUs\FB_EziServoControl.TcPOU"><SubType>Code</SubType></Compile>`
- **Library Reference**:
  - `<PlaceholderReference Include="Tc2_MC2">` is removed because its sole consumer was the retired Ezi FB and both NC axes are removed; no remaining POU references `Tc2_MC2`.

### 2.4 TwinCAT System Project: `DATN.tsproj`
- **EtherCAT Device 3 (`Io/Device[3]` lines 2688–2806)**:
  - Dedicated slave `<Box Id="2" BoxType="9099"><Name>Drive 2 (Ezi-SERVO2 EtherCAT)</Name>...</Box>`.
  - **Action**: Remove Box 2 entirely. Box 1 (Crevis NA-9286 coupler + slice modules) is strictly preserved.
- **NC Motion Configuration (`Motion/NC` lines 1463–1762)**:
  - NC Axis Id="2" (`<Name>Axis 1</Name>`): Configured with `Degree` units (360/10000 scale), linked to PLC `MAIN.Axis1`.
  - NC Axis Id="1" (`<Name>Axis 2</Name>`): Linked to EtherCAT `Drive 2 (Ezi-SERVO2 EtherCAT)`.
  - *Mapping Mismatch Historical Record*: In the original configuration, PLC `MAIN.Axis1` mapped to NC "Axis 1", while EtherCAT Drive 2 mapped to NC "Axis 2". With the physical motor removed, both NC axes and NC tasks are obsolete.
  - No other axes exist in `<Motion><NC>`.
  - **Action**: Remove NC Axis 1, NC Axis 2, NC-Task 1 SAF, and NC-Task 1 SVB cleanly from `DATN.tsproj`.
- **PLC Instance Process Image Variables (`Plc/Project/Instance` lines 1770–1773, 1792–1795)**:
  - `PlcTask Inputs^MAIN.Axis1.NcToPlc`
  - `PlcTask Outputs^MAIN.Axis1.PlcToNc`
  - **Action**: Remove these obsolete process-image symbol definitions.
- **Hardware & Symbol Mappings (`Mappings` lines 2816–2837, 2864–2867)**:
  - `<OwnerA Name="TINC^NC-Task 1 SAF^Axes^Axis 2">` linked to `Drive 2 (Ezi-SERVO2 EtherCAT)`.
  - `<OwnerB Name="TINC^NC-Task 1 SAF^Axes^Axis 1">` linked to `PlcTask Inputs/Outputs^MAIN.Axis1`.
  - **Action**: Remove both retired mapping blocks. All Crevis NA-9286 links (`GVL.aIn`, `GVL.aOut`, `GVL_MD200_IO`) remain untouched.

### 2.5 Generated / Historical Artifacts (Explicitly Preserved Untouched)
- `PLC1.tmc` contains compiled symbol metadata from the last full build.
- `_Boot/TwinCAT RT (x64)/CurrentEventMessages.xml` contains event log metadata.
- `_CompileInfo/` and `_Boot/` binaries are historical controller artifacts and are not modified or regenerated offline without an active TwinCAT XAE target session.

---

## 3. Pre-Edit SHA256 Hashes and Backup Baseline
Backup Directory: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/`

| File | Pre-Edit SHA256 |
|---|---|
| `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU` | `343a52edaa0beb44094450ea9bc76e03dbfe967614112b37cef37069cb1fa8f0` |
| `PLC/TwinCAT/DATN/PLC1/POUs/FB_EziServoControl.TcPOU` | `bd80a73d9ac024d0b391aff51b9c2591fc75edda4e65ad694c26bbdb061fd5da` |
| `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj` | `22420036fb1042494fa81c2ea3a64fbae2ef19bf77fdb0edcffee3ce64036999` |
| `PLC/TwinCAT/DATN/DATN.tsproj` | `55c8457bb6d65c414c11f6627560925b22aaece4e058e0c0c273bcb57591b974` |

---

## 4. Execution Record & Post-Edit Hashes

All planned removals were executed cleanly without stubs or placeholders.

| File | Status | Post-Edit SHA256 | Size (bytes) |
|---|---|---|---|
| `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU` | Modified | `0afd23a5ad02d752e6ce40a45773fb49b287d8d3f30978062525bfc004f504c8` | 53,735 |
| `PLC/TwinCAT/DATN/PLC1/POUs/FB_EziServoControl.TcPOU` | Deleted | N/A (removed from disk) | 0 |
| `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj` | Modified | `8a49b1db2773b9268544612a781dec2421d8894d0cd67921f9cb64e0f05b4bb8` | 9,182 |
| `PLC/TwinCAT/DATN/PLC1/PLC1.tmc` | Preserved Unchanged | `092df974d4be5b992d944561f3ff75a72ae1747adcc297950978abffa2c5609f` | 385,144 |
| `PLC/TwinCAT/DATN/DATN.tsproj` | Modified | `ae90cb70390774a912c296046778607433bf4cdb22e3d343ef82945f62a3d06c` | 103,149 |

---

## 5. Offline Compiler Tooling Attempts & Results

### 5.1 Direct CLI MSBuild (failed)
1. **Tool**: `C:\Program Files (x86)\Beckhoff\TcXaeShell\MSBuild\15.0\Bin\MSBuild.exe`
   - Target: `E:\Orca\DATN\PLC\TwinCAT\DATN_TwinCat.sln`
   - Arguments: `/t:Build /p:Configuration="Release" /p:Platform="TwinCAT RT (x64)"`
   - Result: `MSB4025: The project file could not be loaded. Could not find file 'E:\Orca\DATN\PLC\TwinCAT\DATN\DATN.tsproj.metaproj'.`
   - Log: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/build_msbuild.log`
2. **Tool**: `C:\Program Files (x86)\Beckhoff\TcXaeShell\MSBuild\15.0\Bin\MSBuild.exe`
   - Target: `E:\Orca\DATN\PLC\TwinCAT\DATN\PLC1\PLC1.plcproj`
   - Arguments: `/t:Build /p:Configuration="Release" /p:Platform="TwinCAT RT (x64)"`
   - Result: `MSB4057: The target "Build" does not exist in the project.`
   - Log: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/build_plc1.log`

### 5.2 Isolated XAE DTE COM build (succeeded)
- **Automation**: New `TcXaeShell.DTE.15.0` COM instance on a full temporary copy of `PLC/TwinCAT/` only (`C:\Users\aml\AppData\Local\Temp\TwinCAT_Isolated_Build_20261106`), never the user IDE.
- **Isolation evidence**: `PRE_OPEN_SOLUTION` was blank, confirming a new instance rather than the already-running user IDE (PID 8944). `SuppressUI = TRUE`, `UserControl = FALSE`. The user IDE PID 8944 was not terminated; only the spawned probe PID was stopped.
- **Build call**: opened the copied solution, activated `Release|TwinCAT RT (x64)`, then `SolutionBuild.Build($true)`.
- **Result**: `ACTIVATE=OK_ATTEMPT_0`, `BUILD=OK_ATTEMPT_0`, `LASTBUILDINFO=0` (zero build errors).
- **Logs**: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/build_dte3.log` and `build_dte5_output.log`.
- **Output pane limit**: under `SuppressUI`, `OutputWindowPanes` returned an empty set (`PANE_NAMES=`), so the textual compiler pane could not be captured. The clean compile is evidenced by `LastBuildInfo=0` plus the newly generated candidate artifacts below, not by a fabricated error-free pane dump.

### 5.3 Clean-compiled candidate artifacts
- The temp-copy build produced a regenerated `PLC1.tmc`:
  - Candidate: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/generated_from_clean_compile/PLC1.tmc`
  - SHA256: `cebb17944be6e008a48c06fa33fdc4f88e4e2aec432d1379d0d7d8d167295b7d`
  - Size: 232,998 bytes (original stale 385,144 bytes)
  - Contains zero occurrences of `Ezi`, `FB_EziServoControl`, `MAIN.Axis1`, `bServo_Ready`, `Axis1`, or `NC-Task 1 SAF`.
- New candidate `_CompileInfo/CD28EA65-C3EC-F8F0-F66D-4B6AFC69C9B5.compileinfo` is preserved alongside it.
- **Write-back rule respected**: the original `PLC1.tmc` and original `_CompileInfo/` were NOT overwritten. They remain pre-edit stale generated artifacts pending explicit parent review/approval; they must not be assumed current.
- All temporary scripts and the temp copy were deleted after preserving the logs and candidate artifacts.

---

## 6. Offline Reference & Consistency Verification (46/46 Passed)

Automated consistency script executed (`Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/offline_verification.log`):
- **XML Well-Formedness (3/3 Passed)**:
  - `DATN.tsproj`: Valid XML, root tag `TcSmProject`.
  - `PLC1.plcproj`: Valid XML, root tag `Project`.
  - `MAIN.TcPOU`: Valid XML, root tag `TcPlcObject`.
- **Retired File & Project Integrity (4/4 Passed)**:
  - `FB_EziServoControl.TcPOU` deleted from disk.
  - `PLC1.plcproj` has zero `<Compile>` references to `FB_EziServoControl`.
  - `PLC1.plcproj` has zero `<PlaceholderReference>` to `Tc2_MC2`.
  - All 22 remaining `<Compile>` files listed in `PLC1.plcproj` exist on disk.
- **`MAIN.TcPOU` Source Invariants (17/17 Passed)**:
  - Zero occurrences of `Axis1`, `fbServo`, `bServo_Enable`, `bServo_Reset`, `bServo_JogFwd`, `bServo_JogBwd`, `rServo_Speed`, `rServo_Acc`, `rServo_Dec`, `bServo_Ready`, `rServo_ActPos_Deg`, `rServo_ActVel_Deg_s`.
  - Stop block (`IF bSystemStopRequested THEN`) cleanly resets MD200 and publishers without any servo references.
  - `bDebugXYMachineStopped` retains conveyor speed threshold (`< 0.5 mm/s`) and glue cycle busy checks, with zero servo jog/velocity clauses.
  - Preserved systems: `fbConveyor`, `fbMD200_VFD`, `fbTracking4Pt`, `fbPublisher`, `fbDebugXY`, `fbMelsecConfig`.
- **`DATN.tsproj` System Configuration Invariants (13/13 Passed)**:
  - EtherCAT Device 3 Box 2 (`Drive 2 (Ezi-SERVO2 EtherCAT)`) completely removed.
  - Zero occurrences of Ezi ProductCode (`#x00001002`) or VendorId (`#x0fa00000`).
  - Motion NC node, NC-Task 1 SAF/SVB, and NC Axes 1 & 2 completely removed.
  - `MAIN.Axis1.NcToPlc` and `MAIN.Axis1.PlcToNc` process image variables removed from `PLC1 Instance`.
  - Mapping blocks between NC Axis 2 and Drive 2, and between PlcTask and NC Axis 1 removed.
  - Crevis `Box 1 (NA-9286,Crevis)` fully preserved:
    - ST-5114 Encoder raw inputs (`GVL.aIn[0..15]`), specifically Channel 2 bytes 8..9.
    - ST-5114 outputs (`GVL.aOut[0..3]`).
    - ST-1228 auxiliary EStop feedback (`GVL_MD200_IO.bEStopFeedback`).
    - ST-2318 DO run command (`GVL_MD200_IO.bRUN_DO`).
    - ST-4424 AO speed command (`GVL_MD200_IO.nAO1_Raw`).
- **Summary**: 46 checks run, 46 passed, 0 failed.

---

## 7. Read-Only Review of Concurrent App/WPF Changes

Reviewed 7 files modified by the concurrent App worker against backups in `Docs/BACKUP_20261106_EZISERVO_REMOVAL/wpf/`:
1. `App/Vision/Dashboard.cs`: Removed `ServoReady` property, `MAIN.bServo_Ready` polling, and tag-matrix rows.
2. `App/Vision/StationDashboards.cs`: Removed `S1Servo`, `Ov1Servo`, and rotary status logic.
3. `App/Vision/StationOverview.cs`: Removed `OverviewIoServo` pin and servo status edge detection.
4. `App/Vision/MainWindow.xaml`: Replaced retired `SERVO / MODE` tile with `GANTRY MODE` (`Ov1Mode`); removed `S1Servo`, `Ov1Servo`, and `OverviewIoServo`.
5. `App/Vision/Vision/LineMailboxProtocol.cs`: Removed `MAIN.bServo_Ready` from `KnownSourceSymbols`.
6. `App/Tests/Program.cs`: Removed `MAIN.bServo_Ready` test assignment; updated manual-belt independence test to reflect Gantry-disconnected contract.
7. `Docs/TAG_MATRIX.md`: Removed `MAIN.bServo_Ready` row; clarified QD75 Drive Ready is `X0` internal to PLC-Q and unmapped.

**Verification Findings**:
- **No Dangling Tag References**: `MAIN.bServo_Ready` is absent from all maintained C# and XAML files.
- **No Renaming of Ezi Readiness to Gantry**: Gantry ready status continues to display explicit `UNMAPPED (QD75)` on Station 01 and `UNMAPPED` on Line Overview.
- **Safety Interlocks Unweakened**: `LineInterlock.cs` contains zero servo references; EStop auxiliary feedback (`GVL_MD200_IO.bEStopFeedback`), line stop, and heartbeat watchdogs remain strictly intact.
- **Reserved Architecture Preserved**: SCARA Station 02 telemetry remains `UNMAPPED` / `RESERVED` / `SCARA not commissioned`.
- **Regression Tests**: `App/Tests/Tests.csproj` executed completely and passed (`TOTAL_TEST_FAILURES=0`).
