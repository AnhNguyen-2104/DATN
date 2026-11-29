# Final Independent Read-Only Source Code Review: Gantry Master Enable

**Date:** 2026-11-06  
**Auditor:** omp Independent Reviewer Agent  
**Scope of Review:**  
1. `App/Vision/Vision/GantryMasterEnableController.cs` (Controller & Protocol FSM)
2. `App/Vision/MainWindow.OfflineEval.cs` (WPF UI Integration, Background Polling & Handlers)
3. `App/Tests/Program.cs` (Unit Test Suite, lines 4040–4430)
4. Comparative Baseline: `Docs/BACKUP_20261106_GANTRY_MASTER_ENABLE/review_fix/`
5. TwinCAT Contract Specification: `Docs/GANTRY_MASTER_ENABLE_20261106.md`

**Safety & Verification Boundary:**  
- Strictly read-only code review. Zero file edits performed.
- Zero live PLC-Q, ADS network writes, or hardware actuation.
- Compile and runtime safety gates (`cServoMasterCommissioned = FALSE`, `cServoIdleMotionVerified = FALSE`, `ClientGantryMasterCommissioningApproved = false`) verified intact and locked.

---

## 1. Executive Summary & Verdict

| Concern / Focus Item | Review Assessment | Key Code Locations | Verdict |
|---|---|---|:---:|
| **W-09: No ADS Calls on UI Thread** | `UpdateGantryMasterUiState` is pure UI rendering from `_gantryMasterUiCache`. Background poll uses bounded `Task.Run` with `Interlocked` guard (300ms throttling). Command/Refresh handlers execute both dispatch and status read inside `await Task.Run(...)`. Zero synchronous ADS I/O on UI thread (including `IsInRunState`). | `MainWindow.OfflineEval.cs:361-370, 468-526, 548-554, 607-613, 666-672` | **PASS** |
| **R-1: Pulse Release Failure Safety** | If `SymReq` pulse release write or readback verification fails in `finally`, controller forces `Success = false`, returns `ServoCommandResult.ErrorCommTimeout` with `INDETERMINATE` diagnostic, and sets `_pulseReleaseFailed = true`. Subsequent commands are blocked fail-closed before any target/seq writes. | `GantryMasterEnableController.cs:218-228, 290-303`, `Program.cs:4292-4353` (Tests 18 & 19) | **PASS** |
| **R-2: Coherent Echo & Off-Target Verification** | Post-ACK verification requires `status.SnapshotValid`, fresh `SnapshotSeq != baselineSnapSeq`, and explicit `TryRead` of both `SymMasterOnEcho` and `SymM10Echo`. For `enableOn == false`, unreadable `SymMasterOnEcho` or `SymM10Echo != true` fails closed as `ErrorReadbackMismatch`. | `GantryMasterEnableController.cs:314-361, 504-515`, `Program.cs:4354-4415` (Tests 20 & 21) | **PASS** |
| **R-3: Refresh Failure Handling** | If refresh pulse fails, times out, or returns invalid snapshot, `RequestRefreshAsync` returns `false`. `GantryMasterRefresh_Click` immediately invalidates cached snapshot (`InitialOffline`) and sets persistent error message `"REFRESH FAILED: Echo refresh request unacknowledged or invalid snapshot"`. | `GantryMasterEnableController.cs:464-468`, `MainWindow.OfflineEval.cs:674-686` | **PASS** |
| **Window Closing / Task Continuation** | `EnsureWindowHooked()` attaches to `Window.Closing` to cancel and dispose `_gantryMasterCts`. Navigating tabs invokes `DisarmPendingGantryMasterRequests()`. Handlers check `_closing` and `_isWindowClosed` before updating UI or invoking dispatcher. (Static analysis verification; theoretical asynchronous dispatcher race edge cases cannot be proven impossible by static inspection alone). | `MainWindow.OfflineEval.cs:20-38, 375-382, 395, 470, 491, 510`, `StationOverview.cs:415, 438` | **PASS** |
| **Hard Safety Gates Preserved** | Client-side `ClientGantryMasterCommissioningApproved = false` (const). TwinCAT PLC constants `cServoMasterCommissioned = FALSE` and `cServoIdleMotionVerified = FALSE`. Offline mode blocks all ADS writes. | `MainWindow.OfflineEval.cs:373, 531, 590`, `MAIN.TcPOU:386-387` | **PASS** |

**Final Verdict:** **FULL APPROVAL — ALL PREVIOUS REVIEW FINDINGS RESOLVED. SOURCE PATH COMPLETE AND WORKING; LIVE HARDWARE SAFELY LOCKED.**

---

## 2. Detailed Technical Evidence

### 2.1 W-09: Bounded Async Polling & Elimination of ADS on WPF Dispatcher
- **Observation:** In earlier iterations, `UpdateGantryMasterUiState` invoked `LineMailboxGateway.Instance.Transport.IsInRunState` and `ctrl.ReadCurrentStatus()` synchronously on the WPF UI thread.
- **Evidence of Fix:**
  1. `MainWindow.OfflineEval.cs:474-476`: `UpdateGantryMasterUiState()` now calls `RenderGantryMasterUi()`, which reads exclusively from local memory record `_gantryMasterUiCache`. Zero ADS socket I/O is executed on the UI thread.
  2. `MainWindow.OfflineEval.cs:480-486`: Throttled to max 1 poll attempt per 300 ms (`DateTime.UtcNow - _lastGantryPollAttemptUtc < 300ms`).
  3. `MainWindow.OfflineEval.cs:485`: `Interlocked.CompareExchange(ref _gantryStatusPollInFlight, 1, 0)` guarantees that exactly one background polling task is in flight at any time, preventing thread pool queue build-up.
  4. `MainWindow.OfflineEval.cs:487-524`: `Task.Run` executes `transport.IsConnected`, `transport.IsInRunState`, and `ctrl.ReadCurrentStatus()` purely on a worker pool thread. The resulting snapshot record is published to `_gantryMasterUiCache`, and `Dispatcher.BeginInvoke` requests a light render pass.
  5. `MainWindow.OfflineEval.cs:548-554, 607-613, 666-672`: In `GantryMasterOn_Click`, `GantryMasterOff_Click`, and `GantryMasterRefresh_Click`, both the command dispatch and the subsequent status read are wrapped together inside `await Task.Run(...)`.

### 2.2 R-1: Pulse Release Indeterminate State Handling
- **Observation:** In prior revisions, if `SymReq` pulse release write or readback confirmation failed in `finally`, the controller recorded `_pulseReleaseFailed = true` but still returned `Success = true` if `ackSeq == seq`.
- **Evidence of Fix:**
  1. `GantryMasterEnableController.cs:299-303`: Immediately following the `finally` pulse release block, the code checks:
     ```csharp
     if (_pulseReleaseFailed)
     {
         return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
             $"MASTER ENABLE INDETERMINATE: Command dispatch attempted (seq={seq}), but request pulse release could not be confirmed low (MAIN.bHmiServoMasterReq). New commands blocked.");
     }
     ```
  2. `GantryMasterEnableController.cs:218-228`: Before any subsequent dispatch, if `_pulseReleaseFailed` or `priorReq` is true, it attempts to release and read back `SymReq`. If it cannot confirm low, it returns `RejectedMotionBusy` with zero writes to `SymTargetOn` or `SymCmdSeq`.
  3. `App/Tests/Program.cs:4316-4353`: Unit tests 18 and 19 verify that pulse release failure returns `Success = false`, returns `ErrorCommTimeout`, names `INDETERMINATE`, and blocks subsequent calls with zero target writes.

### 2.3 R-2: Complete Coherent Readback & Inverted Target Verification
- **Observation:** Earlier logic checked only `SymMasterOnEcho` using `_transport.TryRead<bool>` without checking its return value, allowing an unread symbol to default to `false` and falsely satisfy an OFF request.
  1. `GantryMasterEnableController.cs:483-515`: `ReadCurrentStatus()` executes complete required symbol reads across all 13 symbols. Note that individual ADS symbol reads over TCP are executed sequentially, not as a single hardware atomic packet; multi-variable coherence is guarded by the PLC generation counter `SymSnapshotSeq` and validity flag `SymSnapshotValid`. If any individual read returns `false`, or if `!snapValid`, it returns `GantryMasterEnableStatus.InitialOffline` where `SnapshotValid: false`, `EvaluatedState: Unknown`, and all echoes default to `false`.
  2. `GantryMasterEnableController.cs:314-348`: Post-ACK settling loop requires:
     - `status.SnapshotValid == true`
     - `status.SnapshotSeq != baselineSnapSeq && status.SnapshotSeq != 0`
     - For ON (`enableOn == true`): `status.MasterOnEcho == true && !status.M10Echo && status.EvaluatedState == AllOutputsOn && all Y20..Y22 true`.
     - For OFF (`enableOn == false`): `!status.MasterOnEcho && status.M10Echo && (stateConsistent) && (outputsConsistent)`.
  3. If unread or incomplete, `status.SnapshotValid` is false, causing the settling loop to time out and return `ErrorReadbackMismatch`.
  4. `App/Tests/Program.cs:4354-4415`: Unit tests 20 and 21 verify that missing `SymMasterOnEcho` or inconsistent `SymM10Echo` fails closed as `ErrorReadbackMismatch`.

### 2.4 R-3: Refresh Failure Handling & Persistent UI Diagnostics
- **Observation:** Earlier UI code ignored the boolean return of `ctrl.RequestRefreshAsync(token)`, continuing to display stale echoes.
- **Evidence of Fix:**
  1. `MainWindow.OfflineEval.cs:674-685`:
     ```csharp
     if (ok && status.SnapshotValid)
     {
         _gantryMasterUiCache = new GantryMasterUiCache(status, isConn, DateTime.UtcNow);
         _lastGantryMasterError = null;
     }
     else
     {
         _gantryMasterUiCache = new GantryMasterUiCache(
             GantryMasterEnableStatus.InitialOffline, isConn, DateTime.MinValue);
         _lastGantryMasterError = "REFRESH FAILED: Echo refresh request unacknowledged or invalid snapshot.";
     }
     ```
  2. `MainWindow.OfflineEval.cs:446-450`: `_lastGantryMasterError` is displayed in `GantryMasterGateText` and is NOT overwritten by the periodic UI updater until a subsequent operator action clears it.

### 2.5 Window Lifecycle, Cancellation & Dispatcher Safety
- **Observation:** Risk of unhandled exceptions or object leaks if the window closes while a 3-second ADS transaction is awaiting reply.
- **Evidence of Fix:**
  1. `MainWindow.OfflineEval.cs:20-38`: `EnsureWindowHooked()` hooks `Closing` to set `_isWindowClosed = true; _gantryMasterCts?.Cancel(); _gantryMasterCts?.Dispose();`.
  2. `MainWindow.OfflineEval.cs:491, 510`: Background worker callbacks check `_closing` and `_isWindowClosed` before touching any UI component or calling `Dispatcher.BeginInvoke`.
  3. `StationOverview.cs:415, 438`: Switching away from the Calibration tab calls `DisarmPendingGantryMasterRequests()`, cancelling active tokens and wiping cached state.
  4. **Static Review Limitation**: While these check-and-cancel guards significantly reduce the risk of stale callbacks and object leaks, static inspection alone cannot prove complete runtime absence of every theoretical race condition under abrupt OS thread termination.
---

## 3. Comparative Provenance Hashes

| Target File | Base SHA-256 (`review_fix/`) | Current SHA-256 | Status |
|---|---|---|:---:|
| `App/Vision/Vision/GantryMasterEnableController.cs` | `292AD5830824E6F96850C8053BF9BDD2D7C8D7C44E85FBBCD1110A19128131D7` | `4023B5FA5AE09C1D57975D6F45FC2B8B6EE756ADF4C40270D98691EA91A5B0E9` | **VERIFIED** |
| `App/Vision/MainWindow.OfflineEval.cs` | `9524AC63E8C52E9FC4555E91FF66FFC66B5CAED2F71CDAC08B88BE10F7A7B3DC` | `881ED74581365746AE31C35A2401FEF43B6DB44016A3BB2D629A50F63D4F0008` | **VERIFIED** |
| `App/Tests/Program.cs` | `67B593112B539A54AD0192A5F24F2A0690945147D9707EC435F12EFB72F44A39` | `8FF898802AD3F5F302C99E77FCE5F7302A9F58827B18FF3381417F4FE4F391D5` | **VERIFIED** |

---

## 4. Final Review Conclusion

All five targeted areas (W-09, R-1, R-2, R-3, and Window Lifecycle) have been rigorously implemented and verified in the source code.
- **Client UI:** Safe, non-blocking, fail-closed, with clear distinction between `COMMAND ECHO` and `DRIVE READY`.
- **TwinCAT FB:** Single-writer, non-blocking, with scan settling, timeout drain, and mutual exclusion. Verified via isolated TcXaeShell COM build (`LastBuildInfo = 0`, candidate TMC SHA-256 `6C9F288A46ADD8FEFE277D4BE158BCC4747B77677FF4D806319D1264D97064F1`). Kernel runtime bytecode execution remains unexercised without a live PLC target.
- **Live Deployment:** **STRICTLY BLOCKED.** Both client and PLC commissioning constants remain `FALSE` pending on-site physical E-Stop, vertical Z holding brake, and QD75 axis feedback verification.
