# GANTRY SERVO MASTER ENABLE — CANONICAL WPF / TWINCAT CONTRACT
**Document:** `Docs/GANTRY_MASTER_ENABLE_20261106.md`  
**Date:** 2026-11-06  
**Status:** SOURCE IMPLEMENTED / LIVE LOCKED (HARD COMMISSIONING GATES FALSE; NO LIVE APPROVAL CLAIM)
**Target:** TwinCAT ADS Port 851 (`PLC1`) <-> WPF SCADA Calibration / Line Controls

---

## 1. Canonical Symbol Definitions (TwinCAT ADS Port 851)

### 1.1 Operator Command Mailbox (WPF -> TwinCAT)

| Symbol Name | TwinCAT Type | C# Type | Direction | Semantics / Behavior |
|---|---|---|---|---|
| `MAIN.bHmiServoMasterReq` | `BOOL` | `bool` | W (Pulse) | Rising edge triggers command transaction. PLC clears internally or upon ACK. |
| `MAIN.bHmiServoMasterOn` | `BOOL` | `bool` | W (Level) | Requested target: `true` = Servo ON (`M10=0`), `false` = Servo OFF (`M10=1`). |
| `MAIN.udiHmiServoCmdSeq` | `UDINT` | `uint` | W (Seq) | Client command sequence counter (> 0). Must change on every new command. |
| `MAIN.bHmiServoRefreshReq` | `BOOL` | `bool` | W (Pulse) | Rising edge: requests read-only coherent refresh of echoes without writing `M10`. |

### 1.2 Mailbox Response & Status (TwinCAT -> WPF)

| Symbol Name | TwinCAT Type | C# Type | Direction | Semantics / Behavior |
|---|---|---|---|---|
| `MAIN.udiServoLastAckSeq` | `UDINT` | `uint` | R (Ack) | Sequence number of the last handled command. Matches `udiHmiServoCmdSeq` on ACK/reject. |
| `MAIN.nServoCommandResult` | `UINT` | `ushort` | R (Code) | Result code: `1` = ACK / OK, `10..18` = Rejection / Fault (see Table 2.1). |
| `MAIN.nServoState` | `UINT` | `ushort` | R (Enum) | Evaluated servo state: `0, 10, 20, 21, 40, 90` (see Table 2.2). |
| `MAIN.bServoBusy` | `BOOL` | `bool` | R (Flag) | `true` while MC socket write/read or scan settling is in flight. |
| `MAIN.bServoCmdM10Echo` | `BOOL` | `bool` | R (Echo) | Direct readback of relay `M10` (`false` = ON commanded, `true` = OFF commanded). |
| `MAIN.bServoMasterOnEcho` | `BOOL` | `bool` | R (Echo) | Direct readback of relay `M0` (`true` = Master enable active in PLC ladder). |
| `MAIN.bServoAxisOverrideEcho` | `ARRAY[1..3] OF BOOL` | `bool[]` (len 3) | R (Echo) | Readback of `M1` (Ax1), `M2` (Ax2), `M3` (Ax3) manual overrides. |
| `MAIN.bServoOutputEcho` | `ARRAY[1..3] OF BOOL` | `bool[]` (len 3) | R (Echo) | Readback of physical command coils `Y20` (Ax1), `Y21` (Ax2), `Y22` (Ax3). |
| `MAIN.udiServoSnapshotSeq` | `UDINT` | `uint` | R (Gen) | Generation counter. Increments once per complete coherent readback (M10, M0..3, Y20..22). |
| `MAIN.bServoSnapshotValid` | `BOOL` | `bool` | R (Flag) | `true` only when a coherent readback has succeeded AND freshness watchdog has not expired (2.5s). `false` on boot, disconnect, comm error, or stale age. |
| `MAIN.bServoPermit` | `BOOL` | `bool` | R (Gate) | Readback of compile-time commissioning gate (`cServoMasterCommissioned`). |
| `MAIN.bServoIdleVerified` | `BOOL` | `bool` | R (Gate) | Readback of motion-idle verified gate (`bMachineStoppedVerified`). |
| `MAIN.nServoCommErrorID` | `UDINT` | `uint` | R (Diag) | Raw MC socket error ID or Mitsubishi EndCode if communication failed. |
| `MAIN.bServoDone` | `BOOL` | `bool` | R (Flag) | `true` when the last command or refresh transaction reached a terminal outcome. |
| `MAIN.bServoError` | `BOOL` | `bool` | R (Flag) | `true` when `nServoCommandResult >= 10` (rejection/fault). |
| `MAIN.bServoAllOutputsOff` | `BOOL` | `bool` | R (Echo) | `true` only when M0=0, M1..M3=0 and Y20..Y22=0. Never true when any axis override holds an output. |
| `MAIN.bServoMasterOffOverride` | `BOOL` | `bool` | R (Echo) | `true` when M0=0 but at least one of M1..M3 is 1. |
| `MAIN.bServoReadbackMismatch` | `BOOL` | `bool` | R (Echo) | `true` when the M10/M0/M1..M3/Y20..Y22 relationship is inconsistent with the ladder logic. |

---

## 2. Enumerations & Value Tables

### 2.1 Command Result Codes (`MAIN.nServoCommandResult`)

```csharp
public enum ServoCommandResult : ushort
{
    NoResult = 0,               // Idle / no command executed yet
    AcceptedAck = 1,            // Command executed, settled, and readback verified consistent
    RejectedSequence = 10,      // Zero sequence number (0) or duplicate matching udiServoLastAckSeq
    RejectedUncommissioned = 11,// Commissioning gate closed (cServoMasterCommissioned = FALSE)
    RejectedHeartbeatStale = 12,// WPF heartbeat link missing or stale (bHmiLinkFresh = FALSE)
    RejectedMotionBusy = 13,    // Motion in progress (bGlueCycleBusy, bStartGlueCycle, or socket busy)
    RejectedEstopOrStop = 14,   // Emergency stop circuit not healthy or global stop latched
    RejectedIdleUnverified = 15,// Machine motion idle verification missing or conveyor moving
    RejectedPlcQOffline = 16,   // PLC-Q Ethernet MC socket disconnected
    ErrorCommTimeout = 17,      // MC communication timed out, socket closed, or protocol error
    ErrorReadbackMismatch = 18  // M10 written but ladder M0 / Y20..Y22 readback did not settle as expected
}
```

### 2.2 Evaluated Servo States (`MAIN.nServoState`)

```csharp
public enum ServoEvaluatedState : ushort
{
    Unknown = 0,                    // Uninitialized / no valid readback yet
    AllOutputsOn = 10,              // M10=0, M0=1, Y20=1, Y21=1, Y22=1 (All servo enable commands ACTIVE)
    AllOutputsOff = 20,             // M10=1, M0=0, M1..3=0, Y20=0, Y21=0, Y22=0 (All servo enable commands DROPPED)
    MasterOffOverrideActive = 21,   // M10=1, M0=0, but at least one M1..3=1 holding corresponding Y coil ON
    ReadbackMismatch = 40,          // Inconsistent state (e.g. M10=0 but M0=0, or Y coils mismatch)
    CommFault = 90                  // Communication error or socket failure during poll/write
}
```

---

## 3. Command, Refresh & Freshness Rules for WPF

1. **Snapshot Generation vs Command ACK**:
   - `udiServoLastAckSeq` answers a specific command request sequence (`udiHmiServoCmdSeq`).
   - `udiServoSnapshotSeq` increments independently after every successful, coherent read of all devices (`M10`, `M0..M3`, `Y20..Y22`).
   - A command transaction (ON/OFF) automatically performs a coherent readback and increments `udiServoSnapshotSeq`.
   - An explicit read refresh (`bHmiServoRefreshReq` pulse) executes only the coherent readback chain, updates echoes, increments `udiServoSnapshotSeq`, and resets the freshness timer without changing `udiServoLastAckSeq`.
2. **Readback Freshness (`bServoSnapshotValid`)**:
   - `bServoSnapshotValid` starts `false` at TwinCAT boot.
   - It becomes `true` only when `udiServoSnapshotSeq` increments after a 100% complete multi-packet read.
   - It drops to `false` if 2.5 seconds elapse without a successful readback, or upon socket disconnect, or upon communication error.
   - WPF ADS link being connected does **NOT** imply MC telemetry is fresh. WPF UI must check `bServoSnapshotValid == true`. If `false`, display telemetry as `STALE / UNKNOWN`.
3. **Inverted Command Polarity**:
   - `bHmiServoMasterOn = true` -> TwinCAT writes `M10 = 0` (`FALSE`) -> triggers ladder `SET M0` -> `Y20..Y22 = 1`.
   - `bHmiServoMasterOn = false` -> TwinCAT writes `M10 = 1` (`TRUE`) -> triggers ladder `RST M0` -> `Y20..Y22 = 0` (unless overridden by `M1..3`).
4. **Readback Labeling**:
   - UI MUST display **`COMMAND ECHO`**, NOT `DRIVE READY` or `PHYSICAL READY`. Coils `Y20..Y22` are command outputs to amplifiers, not amplifier feedback.
5. **No Fake "OFF ALL"**:
   - If `nServoState == 21` (`MasterOffOverrideActive`), UI MUST clearly report that Master Enable is OFF but individual axis override (`M1..M3`) is active on field.
6. **Command Handshake Lifecycle**:
   - Step 1: WPF sets `bHmiServoMasterOn` (level: `true`/`false`).
   - Step 2: WPF increments `udiHmiServoCmdSeq = LineMailboxProtocol.NextSequence(lastSeq)`.
   - Step 3: WPF pulses `bHmiServoMasterReq = true`.
   - Step 4: WPF waits for `udiServoLastAckSeq == udiHmiServoCmdSeq`.
   - Step 5: Check `nServoCommandResult`.
7. **Refresh Handshake Lifecycle**:
   - Step 1: Record current `seq = udiServoSnapshotSeq`.
   - Step 2: WPF pulses `bHmiServoRefreshReq = true`.
   - Step 3: WPF waits for `udiServoSnapshotSeq != seq && bServoSnapshotValid == true`.
8. **Zero Automatic OFF/ON**:
   - Neither TwinCAT nor WPF should automatically issue Servo OFF or ON on startup, reconnect, or heartbeat drop.
---

## 4. Implementation Details & Architecture

### 4.1 Dedicated Function Block: `FB_ServoMasterEnable`
- **File**: `PLC/TwinCAT/DATN/PLC1/POUs/FB_ServoMasterEnable.TcPOU` (GUID `{7d85c9e5-4a92-4650-b3d7-524f01d03720}`)
- **Registration**: Registered in `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj`.
- **Session Arbitration**: Takes `stSession : ST_MelsecSession` by reference (`VAR_IN_OUT`).
- **Polarity Mapping**:
  - Servo ON requested (`bRequestedOn = TRUE`) -> writes `M10 = FALSE` (0) via `DEV_M` addr 10.
  - Servo OFF requested (`bRequestedOn = FALSE`) -> writes `M10 = TRUE` (1) via `DEV_M` addr 10.
- **Device Addressing**:
  - `M10`: `DEV_M` address 10 (decimal device, 1 point).
  - `M0..M3`: `DEV_M` address 0 (decimal device, 4 points).
  - `Y20..Y22`: `DEV_Y` address `16#20` (hexadecimal device address: `Y20` = `16#20` = 32 decimal, 3 points).
- **State Machine**:
  - State 0 (Idle): checks `fbReqEdge.Q` and `fbRefreshEdge.Q`. Validates sequences and gates.
  - State 10 (Pre-check): verifies all safety gates before initiating communication.
  - State 20 (Launch Write): rechecks gates immediately before launch; asserts `bWriteReq := TRUE`.
  - State 21 (Wait Write): de-asserts `bWriteReq := FALSE`; waits for `fbWrite.bDone` or `fbWrite.bError`.
  - State 25 (Scan Settle): runs `tonSettle` (200 ms) to let PLC-Q cyclic scan update `M0` and `Y20..Y22`.
  - State 30 / 31 (Read M10): launches and completes 1-point read at `DEV_M` addr 10.
  - State 40 / 41 (Read M0..M3): launches and completes 4-point read at `DEV_M` addr 0.
  - State 50 / 51 (Read Y20..Y22): launches and completes 3-point read at `DEV_Y` hex addr `16#20`.
  - State 60 (Snapshot & Evaluate): increments `udiSnapshotSeq`, asserts `bSnapshotValid := TRUE`, evaluates `nServoState`, concludes command ACK or refresh.
  - State 70 (Refresh Precheck): verifies socket connected and not busy, then jumps directly to State 30 without writing `M10`.
  - State 99 (Drain / Cancel): waits for child FBs to clear before releasing session busy.

### 4.2 Master Orchestration: `MAIN.TcPOU`
- **Safety Gates & Physical Idle Semantics**:
  - `cServoMasterCommissioned : BOOL := FALSE;` in `VAR CONSTANT` (hardcoded compile gate).
  - `cServoIdleMotionVerified : BOOL := FALSE;` in `VAR CONSTANT` (hardcoded motion idle gate).
  - `bServoMachineIdle`: derived from `(ABS(rConveyorSpeed) < 0.5) AND NOT bGlueCycleBusy AND NOT bStartGlueCycle AND (fbPublisher.nCurrentVertex = 0) AND cServoIdleMotionVerified`.
  - **Code-Level Review Note**: Even if `cServoIdleMotionVerified` were edited to `TRUE`, the expression dynamically requires stopped conveyor and idle publisher. However, because TwinCAT lacks direct real-time QD75 axis feedback (`XC..XE`, `Md.20`), the constant `cServoIdleMotionVerified` remains `FALSE` to prevent claiming physical motor standstill solely from software flags.
- **Mutual Exclusion**:
  - While `bServoBusy` is TRUE: `fbPublisher`, `fbEchoWord`, `fbEchoBit`, `fbDebugXY`, and `fbXYManualAck` are blocked from starting.
  - While any other motion owner is active: `fbServoMaster` rejects new command requests with code `13` (`RejectedMotionBusy`) and drops refresh pulses, preventing socket deadlock.
- **Fail-Closed Stop Handling**:
  - `bSystemStopRequested` cancels unsent request pulses (`bHmiServoMasterReq := FALSE; bHmiServoRefreshReq := FALSE;`).
  - It does NOT automatically drop `M10` or de-energize servos, preventing gravitational drop of the vertical Z axis.

---

## 5. Offline Compiler Verification

- **Tool**: Beckhoff TwinCAT XAE DTE COM Automation (`TcXaeShell.DTE.15.0`).
- **Method**: Isolated headless compilation on a full temporary copy of `PLC/TwinCAT/` (`%LOCALAPPDATA%\Temp\TwinCAT_Isolated_Build_20261106_Servo`).
- **Active Build Configuration**: `Release|TwinCAT RT (x64)` (isolated solution build configuration, NOT controller activated or downloaded).
- **Verification Outcome**:
  - `LASTBUILDINFO = 0` (zero compilation errors at `2026-11-06T15:20:55.235Z`).
  - Generated Candidate TMC: `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/candidate_PLC1.tmc` (SHA-256 `6C9F288A46ADD8FEFE277D4BE158BCC4747B77677FF4D806319D1264D97064F1`).
  - Original `PLC1.tmc` and `_Boot` on disk remain untouched candidate evidence.
- **XML Validation**: Both `PLC1.plcproj`, `MAIN.TcPOU`, and `FB_ServoMasterEnable.TcPOU` pass XML well-formedness parsing cleanly.

---

## 6. Testing Limits, Deployment Prerequisites & Diagnostic Telemetry Contract

1. **Structured Text Runtime & Deployment Status**:
   - TwinCAT Structured Text execution requires an active kernel ring-0 runtime (TcRTime).
   - Offline compilation proves type correctness, symbol resolution, and syntax cleanliness (`LastBuildInfo = 0`).
   - **Deployment Not Performed**: The candidate TwinCAT project (`PLC1.plcproj`, `MAIN.TcPOU`, `FB_ServoMasterEnable.TcPOU`) is compiled source only. Activation to target runtime, PLC project download, boot project generation, and controller activation were **NOT** performed by this assistant.
   - Live physical deployment requires an authorized commissioning engineer on-site following verified physical E-Stop wiring and mechanical safety checks.

2. **Required Runtime Contract (13 Symbols)**:
   - The WPF HMI controller requires all 13 canonical mailbox symbols (`SymSnapshotValid`, `SymSnapshotSeq`, `SymAckSeq`, `SymResult`, `SymState`, `SymBusy`, `SymM10Echo`, `SymMasterOnEcho`, `SymAxisOverrideEcho`, `SymOutputEcho`, `SymPermit`, `SymIdleVerified`, `SymCommErrorId`) to be present in the deployed TwinCAT runtime.
   - If the WPF client connects to a TwinCAT runtime where the updated PLC project has not been activated, the single-pass read observes missing symbols and reports:
     `"RUNTIME CONTRACT: UNAVAILABLE / REQUIRED SYMBOLS UNREADABLE — verify deployed project/version"`.
   - The UI does NOT falsely assert that ADS is offline or that the remote permit is closed when symbols are unreadable.

3. **Source Safety Gates Remain Fail-Closed (FALSE)**:
   - TwinCAT constants `cServoMasterCommissioned = FALSE` and `cServoIdleMotionVerified = FALSE` remain hardcoded `FALSE`.
   - Client-side constant `ClientGantryMasterCommissioningApproved = false` remains `false`.
   - Command dispatch (`canDispatch`) is mathematically blocked and buttons remain disabled (`IsEnabled = false`).

4. **Current Diagnostic Panel Semantics**:
   - Client Gate: permanently reports `"CLIENT GATE: LOCKED — SOURCE GATE PENDING; NOT COMMISSIONED FOR PHYSICAL ACTUATION"` without masking transport or remote status.
   - ADS Link: independently displays observed transport state (`OFFLINE`, `UNKNOWN`, `DISCONNECTED`, `CONNECTED (PLC NOT IN RUN)`, or `CONNECTED (RUN)`).
   - Runtime Contract: distinguishes `AVAILABLE (13/13 REQUIRED SYMBOLS)` from `UNAVAILABLE / REQUIRED SYMBOLS UNREADABLE`.
   - MC Snapshot: reports `VALID (gen=N)`, `INVALID / NOT REFRESHED`, or `STALE (CACHE >2.5S)`.
   - Remote PLC Gates: displays tri-state read values for `Permit`, `Motion Idle`, and `Socket Busy` (reported as `UNKNOWN (NO REMOTE VALUE)` when unreadable, never inferred false). When cached telemetry is older than 2.5 seconds, remote gates are explicitly qualified as `(LAST OBSERVED STALE >2.5S)`.

5. **Unvalidated Machine-Only Prerequisites**:
   - **Physical Z Holding**: Whether the vertical Z-axis drive internally engages its mechanical brake upon `Y22 = 0` or requires PLC-Q ladder brake sequencing is an unverified hardware fact.
   - **Boot Memory Default**: Whether `M10` powers up as 0 (ON hazard) or 1 (OFF) in Q06UDEH CPU memory remains unverified until an online read/verify is performed.
   - **Live Commissioning**: All safety gates remain disarmed until physical commissioning is approved.

## 7. Evidence Ledger & Provenance Hashes

### 7.1 Pre-Edit Baseline Hashes (`Docs/BACKUP_20261106_GANTRY_MASTER_ENABLE/twincat/`)

| File Path | Pre-Edit SHA-256 Checksum |
|---|---|
| `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj` | `8A49B1DB2773B9268544612A781DEC2421D8894D0CD67921F9CB64E0F05B4BB8` |
| `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU` | `0AFD23A5AD02D752E6CE40A45773FB49B287D8D3F30978062525BFC004F504C8` |

### 7.2 Post-Edit Implementation Hashes

| File Path | Status | Post-Edit SHA-256 Checksum |
|---|---|---|
| `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj` | Modified | `3C9555FB75DEE2DC665FD6FB72DB4C0C71360491D774762536DD2E059F4FD0C2` |
| `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU` | Modified | `A5033272A48C5E6109F819F7CCB3D60E322FE6D36BC60395CF724E4988D55BD2` |
| `PLC/TwinCAT/DATN/PLC1/POUs/FB_ServoMasterEnable.TcPOU` | Created | `DB2AA4B017BDFCC197B4BB1B254A8A5D8891E3F98479A39C7A2590E22943101B` |
| `Docs/GANTRY_MASTER_ENABLE_20261106.md` | Created | Contract & Ledger Specification |
| `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/candidate_PLC1.tmc` | Generated | `6C9F288A46ADD8FEFE277D4BE158BCC4747B77677FF4D806319D1264D97064F1` |
| `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/build_dte_result.log` | Generated | `2D0B0DD2900997C0ECD560AF9F852AE723F996068AA3C8FFCB7EE2CF402BA65B` |
| `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/fake_contract_test_output.txt` | Generated | `8A09D3BD5DDB665266A7D74DFF9A80D2FE13A000174130B9F3CB6E7FCA35D739` (Historical Model, Excluded from ST Proof) |

## 8. Client ADS Array Read Fix (2026-11-07)

- **Verified runtime fact:** the live Port 851 runtime contains all 13 required mailbox symbols (`CreateVariableHandle` succeeds for every one); the earlier `UNAVAILABLE / REQUIRED SYMBOLS UNREADABLE` state was **not** a missing deployment.
- **Root cause:** `TwinCatAdsMailboxTransport.TryRead<bool[]>` called `ReadAny(handle, typeof(bool[]))`, which throws `MarshalException` (marshal size unknown). Only `MAIN.bServoAxisOverrideEcho` and `MAIN.bServoOutputEcho` were affected.
- **Fix:** `IAdsMailboxTransport.TryReadArray<TElement>(symbol, int[] dimensions, out TElement[] value)`; live path passes dimensions to `ReadAny`; fake path validates rank/length; `GantryMasterEnableController` uses static `EchoDimensions = { 3 }`. Scalar reads, heartbeat, writes and all gates unchanged.
- **Evidence:** `Docs/ADS_ARRAY_READ_FIX_20261107/` (production-code RED→GREEN harness against live runtime, `TOTAL_TEST_FAILURES=0`, isolated Debug candidate build).
- Client gate and both PLC gate constants remain `FALSE`; no deployment or commissioning is implied.
