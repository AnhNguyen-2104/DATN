# Read-Only Structured Text Code Review: Gantry Servo Master Enable (`M10`)

**Date:** 2026-11-06  
**Reviewer:** Worker Agent (`gantry-master-enable-review`)  
**Scope:** TwinCAT 3 Structured Text implementation of Gantry Servo Master Enable:
1. `PLC/TwinCAT/DATN/PLC1/POUs/FB_ServoMasterEnable.TcPOU`
2. `PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU` (Rung 6B integration, interlocks, gates)
3. `PLC/TwinCAT/DATN/PLC1/PLC1.plcproj`
4. Comparative baseline: `Docs/BACKUP_20261106_GANTRY_MASTER_ENABLE/twincat`
5. Canonical Contract: `Docs/GANTRY_MASTER_ENABLE_20261106.md`
6. Mitsubishi Reference: `Docs/M10_SERVO_LOGIC_REVIEW_20261106.md`

**Safety & Verification Boundary:**  
- Strictly read-only static analysis and baseline comparison.  
- No physical ADS, MC Protocol, PLC-Q, or motor actuation performed.  
- No live runtime modifications.  
- Source commissioning gate remains `FALSE`; physical idle motion gate remains `FALSE`.

---

## 1. Executive Summary & Verdict

| Review Area | Status | Key Evidence / File Lines |
|---|---|---|
| **Compilation Evidence** | **PASS** | TcXaeShell COM isolated build: `LastBuildInfo = 0`, Release\|TwinCAT RT (x64), candidate TMC SHA256: `77786F62C48E27C83B819B25C41E13FF3C15ED583A98D82F43BA9B877E19157C`. |
| **Rising Edge Pulse to Child FBs** | **PASS** | 1-scan pulses on `bWriteReq` (states 20->21) and `bReadReq` (states 30->31, 40->41, 50->51); `fbTrigger(CLK)` detects clean 0->1 edges. |
| **Child `bDone` / Stale Completion** | **PASS** | State transitions ensure `fbRead` is executed with `bExecute=TRUE` at scan bottom before next state checks `fbRead.bDone` at scan top. |
| **Byte / Bit Packing** | **PASS** | Nibble encoding for M10 write (`0x10`/`0x00`), 4-bit unpacking for M0..M3 (`0x10`/`0x01`), 3-bit unpacking for Y20..Y22. Pointer stepping matches `SIZEOF(BOOL)=1`. |
| **Hex Device Addressing (`Y20 = 16#20`)** | **PASS** | Line 333: `nReadAddress := 16#20;` explicitly uses hex address for Mitsubishi output device Y. |
| **Shared Socket Mutex (`stMelsec`)** | **PASS** | `bServoBusy` inhibits all other producers in `MAIN.TcPOU`. Self-preflight checks `bOtherMotionOwnerActive OR stSession.bBusy`. |
| **Timeout & Drain Arbiter** | **PASS WITH NOTE** | 15s total watchdog disconnects socket and transitions to State 99 (drain). `bBusy` holds until child FBs clear. (See Finding 1). |
| **Zero Automatic Actuation** | **PASS** | Boot, reconnect, E-Stop, and heartbeat loss never write `M10`. Commanded writes only occur on valid rising-edge pulses. |
| **Hard Safety Gates** | **PASS** | `cServoMasterCommissioned` and `cServoIdleMotionVerified` are `VAR CONSTANT` (read-only to ADS). No bypass tag exists. |
| **Dynamic Idle Semantics** | **PASS** | Checks belt speed, glue cycle, publisher vertex, and constant gate. Held closed pending QD75 axis telemetry review. |
| **Snapshot Coherence & Freshness** | **PASS WITH NOTE** | Generation increments only after 3 consecutive successful reads. 2.5s watchdog resets state to Unknown. (See Finding 2). |

**Overall ST Verdict:** **APPROVED FOR BENCH CONTRACT TESTING (COMMISSIONING GATES REMAIN CLOSED)**.

---

## 2. Detailed Verification Findings by Critical Concern

### 2.1 Per-Scan Rising-Edge Pulse Reaches `FB_MelsecWrite` / `FB_MelsecRead`
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:232-237`, `269-274`, `302-307`, `338-343`, `455-475`
- **Mechanism:**
  - `FB_ServoMasterEnable` invokes `fbWrite` and `fbRead` cyclically at the bottom of its implementation body (lines 455–475).
  - Launch states (State 20 for write, States 30, 40, 50 for read) set `bWriteReq := TRUE` or `bReadReq := TRUE`, and transition to the subsequent wait state (21, 31, 41, 51).
  - In the launch scan, the child FB executes with `bExecute = TRUE`. The child's internal `fbTrigger : R_TRIG` registers a rising edge (`fbTrigger.Q = TRUE`) and initiates transmission.
  - In the subsequent wait scan, the state immediately resets `bWriteReq := FALSE` or `bReadReq := FALSE`. At the scan bottom, the child executes with `bExecute = FALSE`, resetting its internal clock input.
- **Verdict:** Clean single-scan rising-edge pulse guaranteed.

### 2.2 Child `bDone` Resets & Same-Scan Stale Done Prevention
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:273-308`, `342-361`, `FB_MelsecRead.TcPOU:52-58`
- **Analysis:**
  - In `FB_MelsecRead`, `bDone` is cleared strictly within `IF nState = 0 THEN IF fbTrigger.Q THEN bDone := FALSE; END_IF; END_IF;`.
  - When Read 1 (M10) completes at scan $N$, `fbRead.bDone` becomes `TRUE`.
  - At scan $N+1$, State 31 observes `fbRead.bDone = TRUE`, copies `bM10Echo := bM10Read`, and sets `nState := 40`. At scan bottom, `fbRead` executes with `bExecute = FALSE`.
  - At scan $N+2$, State 40 executes. It does **not** check `fbRead.bDone`; it sets `bReadReq := TRUE` and transitions to `nState := 41`. At scan bottom, `fbRead` executes with `bExecute = TRUE`, triggering `fbTrigger.Q`, which immediately clears `fbRead.bDone := FALSE`.
  - At scan $N+3$, State 41 executes with `bReadReq := FALSE`. It checks `IF fbRead.bDone THEN`. Because `bDone` was cleared at the bottom of scan $N+2$, State 41 correctly waits for the new read transaction.
  - The same sequential protection governs State 41 -> 50 -> 51.
- **Verdict:** No risk of premature or stale completion capture.

### 2.3 Byte and Bit Packing Soundness
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:208-215`, `263-270`, `296-304`, `332-340`, `FB_MelsecWrite.TcPOU:140-170`, `FB_MelsecRead.TcPOU:237-245`
- **Write M10:**
  - `bM10Write : BOOL` (1 byte). `nPoints = 1`, `bWriteBitMode = TRUE`.
  - `FB_MelsecWrite` encodes 1 point: nibble 0 gets `0x10` (if TRUE) or `0x00` (if FALSE). Transmitted payload byte `aTx[21] = 0x10` or `0x00`. Matches Mitsubishi 3E Binary Bit Write specification.
- **Read M10 (1 point):**
  - Unpacks point 0 from `(aRx[11] AND 16#10) <> 0` into `bM10Read`.
- **Read M0..M3 (4 points):**
  - Destination buffer: `aM0M3Read : ARRAY[0..3] OF BOOL` (4 bytes).
  - Unpacks: Point 0 (M0) from `aRx[11] & 0x10`, Point 1 (M1) from `aRx[11] & 0x01`, Point 2 (M2) from `aRx[12] & 0x10`, Point 3 (M3) from `aRx[12] & 0x01`.
  - Mapped to `bMasterOnEcho := aM0M3Read[0]`, `aAxisOverrideEcho[1..3] := aM0M3Read[1..3]`.
- **Read Y20..Y22 (3 points):**
  - Destination buffer: `aY20Y22Read : ARRAY[0..2] OF BOOL` (3 bytes).
  - Unpacks: Point 0 (Y20) from `aRx[11] & 0x10`, Point 1 (Y21) from `aRx[11] & 0x01`, Point 2 (Y22) from `aRx[12] & 0x10`.
  - Mapped to `aServoOutputEcho[1..3] := aY20Y22Read[0..2]`.
- **Pointer Semantics:** In TwinCAT 3, pointer indexing `pDestBit[nIdx]` on `POINTER TO BOOL` advances by `SIZEOF(BOOL)` (1 byte). Array element alignment in `ARRAY OF BOOL` is 1 byte per element.
- **Verdict:** Byte and bit packing is 100% compliant with MC Protocol 3E binary specification and Beckhoff memory layout.

### 2.4 Mitsubishi Output Device Addressing (`Y20 = 16#20`)
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:332-334`
- **Code:** `eReadDevice := DEV_Y; nReadAddress := 16#20; nReadPoints := 3;`
- **Proof:** In Mitsubishi Q-Series architecture, input/output device numbers (X and Y) are strictly hexadecimal. The MC Protocol binary frame encodes the device number as a hexadecimal integer. `16#20` requests `Y20`, `Y21`, `Y22`. Decimal 20 would have incorrectly requested `Y14..Y16`.
- **Verdict:** Hexadecimal addressing verified and correct.

### 2.5 Shared Socket Mutex (`stMelsec`) & Producer Exclusion
- **File / Lines:** `MAIN.TcPOU:812`, `840`, `864`, `866`, `868`, `923`, `944`, `981-987`, `1028`, `1192`
- **Producer Interlocking in `MAIN.TcPOU`:**
  - `fbServoMaster.bBusy` maps to `bServoBusy`.
  - While `bServoBusy` is `TRUE`, the following are hard-inhibited from starting or executing:
    - Auto dispatch FSM: clamped to State 4 (`nAutoDispatchState := 4`).
    - `fbPublisher`: `bStartCycle`, `bManualWriteD100`, `bManualWriteM1000`, `bManualReadM1001` gated with `AND NOT bServoBusy`.
    - `fbEchoWord`: `bEnable` gated with `AND NOT bServoBusy`.
    - `fbEchoBit`: `bEnable` gated with `AND NOT bServoBusy`.
    - `fbDebugXY`: `bPermit` gated with `AND NOT bServoBusy`.
    - `fbXYManualAck`: `bPermit` gated with `AND NOT bServoBusy`.
- **Self-Interlocking in `FB_ServoMasterEnable`:**
  - Command path (State 10): Checks `IF bOtherMotionOwnerActive OR stSession.bBusy THEN nCommandResult := 13; ...`. Aborts before issuing any write.
  - Launch recheck (State 20): Rechecks `bOtherMotionOwnerActive OR stSession.bBusy`. Aborts if busy.
  - Refresh path (State 70): If socket or any other owner is active, silently drops the refresh pulse without queueing.
- **Verdict:** Mutual exclusion across all socket users is strictly maintained.

### 2.6 Timeout, Cancellation, and Drain Arbiter
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:109-125`, `444-449`
- **Watchdog:** `tonTotal(IN := bBusy, PT := T#15S)`.
- **Behavior on Watchdog Expiration:**
  - Cancels active requests: `bWriteReq := FALSE; bReadReq := FALSE; bSettleRun := FALSE;`.
  - Clears snapshot: `bSnapshotValid := FALSE; nServoState := 90; nCommError := 16#E104; nCommandResult := 17;`.
  - Disconnects session: `stSession.bConnected := FALSE;`.
  - **Does NOT clear `bBusy` immediately.** Instead, transitions to `nState := 99` (Drain state).
  - In State 99, `bBusy := FALSE; bDone := TRUE;` occurs **only** when `NOT fbWrite.bBusy AND NOT fbRead.bBusy`.
- **Verdict:** Socket arbiter is never released prematurely.

### 2.7 Zero Automatic Actuation
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:141-174`, `MAIN.TcPOU:660-661`
- **Verification:**
  - Boot state: `nState = 0`, `bBusy = FALSE`. No transitions occur without a rising edge on `bCommandReq` or `bRefreshReq`.
  - Reconnect / Disconnect: Lines 128-132 only invalidate snapshot data (`bSnapshotValid := FALSE; nServoState := 0;`). No write is triggered.
  - Heartbeat Loss (`bHeartbeatFresh = FALSE`): Strictly acts as a rejection gate (Result 12). Never triggers an automated command.
  - E-Stop / Stop: `MAIN.TcPOU` clears `bHmiServoMasterReq := FALSE; bHmiServoRefreshReq := FALSE;`. Does not issue an M10 write.
- **Verdict:** Zero automated actuation confirmed across all lifecycle transitions.

### 2.8 Hard Safety Gates
- **File / Lines:** `MAIN.TcPOU:386-387`, `964-968`
- **Implementation:**
  ```iec
  VAR CONSTANT
      cServoMasterCommissioned : BOOL := FALSE;
      cServoIdleMotionVerified : BOOL := FALSE;
  END_VAR
  ...
  bServoPermit := cServoMasterCommissioned;
  bServoIdleVerified := (ABS(rConveyorSpeed) < 0.5)
      AND NOT bGlueCycleBusy AND NOT bStartGlueCycle
      AND (fbPublisher.nCurrentVertex = 0)
      AND cServoIdleMotionVerified;
  ```
- **Security & Read-Only Proof:**
  - Both constants reside in `VAR CONSTANT`. Under Beckhoff TwinCAT 3 runtime rules, `VAR CONSTANT` symbols are compiled into read-only constant memory and cannot be written via ADS (rejected with ADS error `0x705`).
  - `bServoPermit` and `bServoIdleVerified` in `MAIN` are cyclically overwritten from the constants every PLC scan (10 ms). Any forced value via ADS is overwritten in the same cycle.
  - No bypass or override tag exists in the symbol table.
- **Verdict:** Safety gates are fail-closed and read-only.

### 2.9 Dynamic Idle Semantics
- **File / Lines:** `MAIN.TcPOU:965-968`
- **Analysis:**
  - The runtime idle expression evaluates belt encoder speed (`ABS(rConveyorSpeed) < 0.5`), cycle activity (`NOT bGlueCycleBusy AND NOT bStartGlueCycle`), and publisher vertex (`fbPublisher.nCurrentVertex = 0`).
  - Crucially, TwinCAT does not yet have real-time access to QD75 axis feedback (`Md.20` / `Md.31` / `XC..XE`).
  - Therefore, the gate includes `cServoIdleMotionVerified`, which is hardcoded `FALSE`.
- **Verdict:** Physically sound. Moving to live commissioning will require integrating QD75 axis status before `cServoIdleMotionVerified` can be changed.

### 2.10 Snapshot Coherence & Staleness Counters
- **File / Lines:** `FB_ServoMasterEnable.TcPOU:98-106`, `128-132`, `168-169`, `363-371`
- **Coherent Generation Counter (`udiSnapshotSeq`):**
  - Increments strictly in State 60, after all three reads (M10, M0..M3, Y20..Y22) have succeeded within the same mailbox reservation.
  - Skips 0 on rollover (`IF udiSnapshotSeq = 16#FFFFFFFF THEN udiSnapshotSeq := 1;`).
- **Freshness Watchdog (`tonFresh`):**
  - Configured for `T#2S500MS`.
  - Reset for one scan on successful completion via `bFreshTimerReset`.
  - If 2.5s elapse without a successful coherent read, `bSnapshotValid := FALSE; nServoState := 0;`.
- **Instant Invalidation:**
  - Disconnect (`NOT stSession.bConnected OR NOT bPlcQConnected`) immediately clears `bSnapshotValid := FALSE; nServoState := 0;`.
  - Initiation of a refresh (`fbRefreshEdge.Q`) immediately clears `bSnapshotValid := FALSE; nServoState := 0;`.
- **Verdict:** Telemetry coherence and freshness watchdog operate strictly as specified in the canonical document.

---

## 3. Findings & Observations

### Finding 1 (Minor / Diagnostic Timing): Premature `udiLastAckSeq` Assignment on Watchdog Timeout
- **Location:** `FB_ServoMasterEnable.TcPOU:118-120`
- **Detail:**
  ```iec
  IF tonTotal.Q AND bBusy AND (nState <> 99) THEN
      ...
      nCommandResult := 17;   // Comm timeout error code
      IF bActiveIsCommand THEN
          udiLastAckSeq := udiLatchedSeq; // ACK the command so WPF does not hang
      END_IF;
      bError := TRUE;
      stSession.bConnected := FALSE;
      nState := 99; // Drain state
  END_IF;
  ```
- **Impact:** `udiLastAckSeq` is updated to acknowledge the command with error code 17 before State 99 finishes draining child FBs (`fbWrite` and `fbRead`).
- **Safety Assessment:** Safe. `bBusy` remains `TRUE` while in State 99. In `MAIN.TcPOU`, all other producers remain blocked by `bServoBusy`. In WPF (`GantryMasterEnableController.cs:183`), any new dispatch is blocked if `SymBusy == true`.
- **Recommendation:** In future cleanup, move `udiLastAckSeq := udiLatchedSeq;` inside State 99 (`IF NOT fbWrite.bBusy AND NOT fbRead.bBusy THEN ...`) so sequence acknowledgement and busy release occur simultaneously.

### Finding 2 (Minor / Internal Flag): `bError` Asserted on Successful Refresh if Prior Command Failed
- **Location:** `FB_ServoMasterEnable.TcPOU:423`
- **Detail:**
  ```iec
  bBusy := FALSE;
  bDone := TRUE;
  bError := (nCommandResult >= 10);
  nState := 0;
  ```
- **Impact:** In a read-only refresh (`bActiveIsCommand = FALSE`), `nCommandResult` is intentionally retained from the previous command (canonical spec Section 3.1). If that previous command resulted in a rejection (e.g. Code 11), line 423 sets `bError := TRUE` upon completion of a 100% successful refresh.
- **Safety Assessment:** Harmless to WPF contract. `MAIN.bServoError` is not exposed in the ADS contract (spec Table 1.2). WPF observes `udiServoSnapshotSeq` and `bServoSnapshotValid`.
- **Recommendation:** In future cleanup, adjust to:
  ```iec
  IF bActiveIsCommand THEN
      bError := (nCommandResult >= 10);
  ELSE
      bError := FALSE;
  END_IF;
  ```

---

## 4. Contract Comparison: TwinCAT ADS Symbols vs WPF Client

| Canonical Spec (`Docs/GANTRY_MASTER_ENABLE_20261106.md`) | `MAIN.TcPOU` Declaration | `GantryMasterEnableController.cs` | Status |
|---|---|---|---|
| `MAIN.bHmiServoMasterReq` (BOOL) | Line 349: `BOOL := FALSE` | `SymReq = "MAIN.bHmiServoMasterReq"` | **MATCH** |
| `MAIN.bHmiServoMasterOn` (BOOL) | Line 350: `BOOL := FALSE` | `SymTargetOn = "MAIN.bHmiServoMasterOn"` | **MATCH** |
| `MAIN.udiHmiServoCmdSeq` (UDINT) | Line 351: `UDINT := 0` | `SymCmdSeq = "MAIN.udiHmiServoCmdSeq"` | **MATCH** |
| `MAIN.bHmiServoRefreshReq` (BOOL) | Line 352: `BOOL := FALSE` | `SymRefreshReq = "MAIN.bHmiServoRefreshReq"` | **MATCH** |
| `MAIN.udiServoLastAckSeq` (UDINT) | Line 357: `UDINT := 0` | `SymAckSeq = "MAIN.udiServoLastAckSeq"` | **MATCH** |
| `MAIN.nServoCommandResult` (UINT) | Line 356: `UINT := 0` | `SymResult = "MAIN.nServoCommandResult"` | **MATCH** |
| `MAIN.nServoState` (UINT) | Line 365: `UINT := 0` | `SymState = "MAIN.nServoState"` | **MATCH** |
| `MAIN.bServoBusy` (BOOL) | Line 353: `BOOL` | `SymBusy = "MAIN.bServoBusy"` | **MATCH** |
| `MAIN.bServoCmdM10Echo` (BOOL) | Line 358: `BOOL` | `SymM10Echo = "MAIN.bServoCmdM10Echo"` | **MATCH** |
| `MAIN.bServoMasterOnEcho` (BOOL) | Line 359: `BOOL` | `SymMasterOnEcho = "MAIN.bServoMasterOnEcho"` | **MATCH** |
| `MAIN.bServoAxisOverrideEcho` (ARRAY[1..3] OF BOOL) | Line 360: `ARRAY[1..3] OF BOOL` | `SymAxisOverrideEcho = "MAIN.bServoAxisOverrideEcho"` | **MATCH** |
| `MAIN.bServoOutputEcho` (ARRAY[1..3] OF BOOL) | Line 361: `ARRAY[1..3] OF BOOL` | `SymOutputEcho = "MAIN.bServoOutputEcho"` | **MATCH** |
| `MAIN.udiServoSnapshotSeq` (UDINT) | Line 366: `UDINT := 0` | `SymSnapshotSeq = "MAIN.udiServoSnapshotSeq"` | **MATCH** |
| `MAIN.bServoSnapshotValid` (BOOL) | Line 367: `BOOL := FALSE` | `SymSnapshotValid = "MAIN.bServoSnapshotValid"` | **MATCH** |
| `MAIN.bServoPermit` (BOOL) | Line 368: `BOOL` | `SymPermit = "MAIN.bServoPermit"` | **MATCH** |
| `MAIN.bServoIdleVerified` (BOOL) | Line 369: `BOOL` | `SymIdleVerified = "MAIN.bServoIdleVerified"` | **MATCH** |
| `MAIN.nServoCommErrorID` (UDINT) | Line 370: `UDINT` | `SymCommErrorId = "MAIN.nServoCommErrorID"` | **MATCH** |

---

## 5. Physical Runtime Boundary & Commissioning Limits

1. **Independent C# Contract Model Disclosure:**
   - The test pass evidence recorded in `fake_contract_test_output.txt` (40 passed, 0 failed) reflects an isolated C# model of the state transitions and contract rules.
   - It confirms contract logic compatibility with WPF, but does **not** substitute for live Beckhoff TwinCAT 3 real-time kernel execution.
   - The verified Beckhoff compiler artifact is `candidate_PLC1.tmc` generated via TcXaeShell COM build.
2. **Physical Commissioning Gate:**
   - `cServoMasterCommissioned := FALSE` and `cServoIdleMotionVerified := FALSE` must remain `FALSE`.
   - Boot-up values of relay `M10` and QD75 axis positioning status remain unvalidated on the real physical hardware and require supervised on-site commissioning before gate closure.
