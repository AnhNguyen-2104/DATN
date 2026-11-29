# Independent Cross-Review of TwinCAT Worker Modifications

**Reviewer**: `gx-wpf-contract-check` (independent cross-review session)  
**Date**: 2026-11-06  
**Baseline Backup**: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/twincat/` (Pre-edit SHA256 manifest: `SHA256_MANIFEST.txt`)  
**Scope**: `MAIN.TcPOU`, `PLC1.plcproj`, `DATN.tsproj`, removed `FB_EziServoControl.TcPOU`  

---

## 1. Summary Assessment

The TwinCAT worker (`remove-eziservo-twincat`) has executed a clean, precise, and complete cutover removal of the physical Ezi-SERVO2 rotary drive and its NC motion stack from `PLC/TwinCAT/DATN/`. Zero dead-code shims or disabled placeholders remain.

- **XML Syntax & Structural Validity**: All modified files (`DATN.tsproj`, `PLC1.plcproj`, `MAIN.TcPOU`) parse with 0 errors via standard XML parser.
- **Residual Symbols**: Zero residual occurrences of `Ezi`, `fbServo`, `bServo_`, `rServo_`, `Axis1`, `Axis 2`, `Drive 2`, or `Box Id="2"` across scanned active source and project files (`MAIN.TcPOU`, `PLC1.plcproj`, `DATN.tsproj`, and all 12 operational `.TcPOU` and 2 `.TcGVL` files under `PLC/TwinCAT/DATN/PLC1/`). Note: Unscanned historical binary and backup files (`PLC1.tmc`, `DATN.tsproj.bak`, `_Boot/`, `_CompileInfo/`) intentionally retain stale metadata and are not part of this source scan.
- **Interlock Integrity**: Software interlock gating expressions for Gantry and Conveyor remain logically unchanged; no applicable machine-stopped software condition was weakened by removing the obsolete rotary clauses (static configuration check; does not prove physical hardware safety).
- **Crevis & Motion Hardware**: Crevis NA-9286 coupler (Box 1, containing 12 module slots), the four mapped slice module types (ST-1228 DI, ST-2318 DO, ST-4424 AO, ST-5114 encoder), and all 23 EtherCAT process-image links are bit-for-bit identical to the pre-edit backup.

---

## 2. File-by-File Detailed Findings

### 2.1 `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU`
- **Declarations Removed (formerly lines 121–138)**:
  - `Axis1 : AXIS_REF;`
  - `fbServo : FB_EziServoControl;`
  - Control flags: `bServo_Enable`, `bServo_Reset`, `bServo_JogFwd`, `bServo_JogBwd`
  - Parameters: `rServo_Speed`, `rServo_Acc`, `rServo_Dec`
  - Status/Feedback: `bServo_Ready`, `rServo_ActPos_Deg`, `rServo_ActVel_Deg_s`
- **Stop Logic (formerly lines 625–628)**:
  - Cleanly removed resets of `bServo_Enable`, `bServo_JogFwd`, `bServo_JogBwd`, `bServo_Reset` on `bSystemStopRequested`.
  - Preserved: `bMD200_Start := FALSE`, `bStartGlueCycle := FALSE`, `bAutoDispatchEnable := FALSE`, `bAutoDispatchArm := FALSE`, `bLegacyMotionPublisherAllow := FALSE`, `bDebugXYPermit := FALSE`, `bXYManualPermit := FALSE`.
- **Execution Call (formerly lines 737–756)**:
  - Removed `fbServo(Axis := Axis1, ...)` call and `bServo_Reset := FALSE` pulse acknowledgment.
- **Diagnostic Interlock `bDebugXYMachineStopped` (lines 924–928)**:
  - Former logic checked `NOT bServo_JogFwd AND NOT bServo_JogBwd AND (ABS(rServo_ActVel_Deg_s) < 0.2)` in addition to conveyor and gantry status.
  - Current logic:
    ```pascal
    bDebugXYMachineStopped :=
        (ABS(rConveyorSpeed) < 0.5)
        AND NOT bGlueCycleBusy AND NOT bStartGlueCycle
        AND NOT bAbortGlueCycle AND NOT bGlueCycleError;
    ```
  - **Interlock Verdict**: LOGICALLY UNCHANGED. The conveyor zero-speed threshold (`ABS(rConveyorSpeed) < 0.5`) and Gantry cycle idle/healthy conditions (`NOT bGlueCycleBusy`, `NOT bStartGlueCycle`, `NOT bAbortGlueCycle`, `NOT bGlueCycleError`) remain fully intact in the parsed logic. Static code review confirms no retired rotary flags gate the remaining equipment, but physical machine safety requires independent site verification.
- **Preserved Transports & Mailboxes**:
  - `fbMD200_VFD` (MD200 Inovance conveyor VFD) and `fbConveyor` (encoder distance/speed tracking) intact.
  - `fbPublisher` (QD75 4-point publisher), `fbDebugXY` (diagnostic XY), and `fbXYManualAck` (manual MC 3E publish) intact.
  - Mitsubishi MC 3E socket config and echo verify intact.
  - Line and belt HMI command/ack sequence handshake (`bHmiLine*`, `bHmiBelt*`) intact.
  - SCARA reserved flag (`bHmiRequireScara : BOOL := FALSE`) intact.

### 2.2 `PLC/TwinCAT/DATN/PLC1/POUs/FB_EziServoControl.TcPOU`
- **Status**: Completely deleted from filesystem (`PLC/TwinCAT/DATN/PLC1/POUs/FB_EziServoControl.TcPOU` not found).
- **Dependency Impact**: Zero caller POUs remain in the project. Clean cutover.

### 2.3 `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj`
- **Removed Items**:
  - `<Compile Include="POUs\FB_EziServoControl.TcPOU">` removed.
  - `<PlaceholderReference Include="Tc2_MC2">` removed.
- **Dependency Review**: Sole consumer of `Tc2_MC2` was `FB_EziServoControl` and the deleted NC axes. No remaining POU calls `MC_Power`, `MC_MoveVelocity`, `MC_Halt`, `MC_Reset`, or references `AXIS_REF`. Removing `Tc2_MC2` eliminates an unused library dependency cleanly.
- **Preserved Libraries & POUs**: `Tc2_Standard`, `Tc2_System`, `Tc3_Module`, all 12 operational application POUs, and all GVLs intact.

### 2.4 `PLC/TwinCAT/DATN/DATN.tsproj`
- **Motion Subsystem (`<Motion>`)**:
  - Entire `<Motion><NC>` hierarchy removed (formerly lines 1463–1762: 300 lines).
  - Deleted NC-Task 1 SAF (Port 501, 20ms cycle), NC-Task 1 SVB (Port 511), NC Axis 1 (Degree units, Id="2"), and NC Axis 2 (Drive 2 link, Id="1").
  - Confirmed: No other NC axes existed in `<Motion>`.
- **PLC Instance Process Image Variables (`Plc/Project/Instance`)**:
  - Cleanly removed `PlcTask Inputs^MAIN.Axis1.NcToPlc` (`NCTOPLC_AXIS_REF`) and `PlcTask Outputs^MAIN.Axis1.PlcToNc` (`PLCTONC_AXIS_REF`).
- **EtherCAT Device 3 (`Io/Device[3]`)**:
  - `<Box Id="2" BoxType="9099"><Name>Drive 2 (Ezi-SERVO2 EtherCAT)</Name>...</Box>` completely removed.
  - `<Box Id="1" BoxType="9099"><Name>Box 1 (NA-9286,Crevis)</Name>...</Box>` is **bit-for-bit identical** to backup (`Box 1 changed: False`). The four mapped slice module types (ST-5114 encoder, ST-1228 E-stop DI, ST-2318 DO, ST-4424 AO) within Box 1's 12 module slots and all sub-elements are completely untouched.
- **Mappings (`<Mappings>`)**:
  - Removed `<OwnerA Name="TINC^NC-Task 1 SAF^Axes^Axis 2">` linked to `Drive 2`.
  - Removed `<OwnerB Name="TINC^NC-Task 1 SAF^Axes^Axis 1">` linked to `PlcTask Inputs/Outputs^MAIN.Axis1`.
  - Preserved: All 23 Crevis mappings (`PlcTask Inputs^GVL.aIn[0..15]`, `PlcTask Outputs^GVL.aOut[0..3]`, `GVL_MD200_IO.bEStopFeedback`, `GVL_MD200_IO.bRUN_DO`, `GVL_MD200_IO.nAO1_Raw`) intact.
- **SyncUnits & Distributed Clocks (DC)**:
  - Device 3 retains top-level `DcSyncMode="3"`.
  - Zero references to retired paths (Box 2, Drive 2, Axis 1, Axis 2) exist in the parsed active config; Device 3 retains top-level `DcSyncMode="3"`, and no SyncUnit elements reference Box 2. (Static XML review confirms no retired link pointers remain; does not constitute exhaustive physical offset verification).

---

## 3. Tool & Runtime Limitations Disclosed

- **Offline XAE Compiler Diagnostics**: Refer to the TwinCAT worker's documentation (`Docs/EZISERVO_REMOVAL_20261106.md` Section 5) for actual MSBuild execution attempts and tool-chain diagnostics on this host.
- **Compiled Metadata & Boot Binaries**: `PLC1.tmc`, `_Boot/`, and `_CompileInfo/` are static historical binaries from the last TwinCAT IDE build. Preserving checked-in historical build artifacts was an engineering decision to avoid mutating unmaintained binary artifacts without an active TwinCAT XAE target session, not a user instruction.
- **WPF Synchronization**: WPF/App symbols (`ServoReady`, `MAIN.bServo_Ready`, `S1Servo`, `Ov1Servo`, `OverviewIoServo`, `Ov1Io2`) and tag matrix entries were removed in parallel by `gx-wpf-contract-check` and verified passing (`TOTAL_TEST_FAILURES=0`, UI smoke `PASS`).

---

## 4. Verification Check Matrix

| Item | Expected State | Observed State | Status |
|---|---|---|---|
| `FB_EziServoControl.TcPOU` | Deleted from disk | File absent | **PASS** |
| `PLC1.plcproj` | No `FB_EziServoControl` or `Tc2_MC2` | Items removed, XML valid | **PASS** |
| `MAIN.TcPOU` | Zero Ezi/Axis1/Servo declarations or calls | All 35 lines removed, XML valid | **PASS** |
| `bDebugXYMachineStopped` | Conveyor & Gantry interlocks preserved | Speed < 0.5 & Gantry idle checks intact (software logic check) | **PASS** |
| `DATN.tsproj` `<Motion>` | NC axes & tasks removed | Element cleanly removed | **PASS** |
| `DATN.tsproj` `PlcTask` | `MAIN.Axis1` process image vars removed | Both symbols removed | **PASS** |
| `DATN.tsproj` EtherCAT Box 2 | Drive 2 removed | Box 2 removed | **PASS** |
| `DATN.tsproj` EtherCAT Box 1 | Crevis NA-9286 & mapped slices untouched | Bit-for-bit identical to backup (12 module slots) | **PASS** |
| `DATN.tsproj` `<Mappings>` | 23 Crevis links intact, 0 Ezi links | All 23 Crevis links intact | **PASS** |
| Dangling DC / SyncUnits | Zero retired references in parsed config | Verified 0 references to retired paths | **PASS** |
| Residual Text Searches | 0 matches across scanned active source files | 0 matches across scanned active files (excluding historical binaries) | **PASS** |
