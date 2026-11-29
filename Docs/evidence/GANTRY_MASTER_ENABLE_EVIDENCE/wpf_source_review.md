# Read-Only Code Review: Gantry Master Enable WPF Integration (Pre-Implementation Report)

**Date:** 2026-11-06  
**Reviewer:** Worker Agent (`gantry-master-enable-review`)  
**Status:** **ACTIVE ISSUES IDENTIFIED — PROCEEDING TO IMPLEMENTATION OWNERSHIP.**  
**Scope:** Client-side WPF HMI, Controller, Background Telemetry, and Unit Tests:
1. `App/Vision/Vision/GantryMasterEnableController.cs`
2. `App/Vision/MainWindow.OfflineEval.cs` (lines 355–567)
3. `App/Vision/MainWindow.xaml` (lines 753–780)
4. `App/Vision/MainWindow.xaml.cs` (lines 105–117)
5. `App/Vision/StationDashboards.cs` (line 451)
6. `App/Vision/StationOverview.cs` (lines 415, 438)
7. `App/Tests/Program.cs` (lines 3883–4315)

---

## 1. Executive Summary & Review Verdict

While earlier revisions resolved core protocol issues (gate recheck under async lock, snapshot generation matching, boot seq=0 deadlock, atomic status read, and CTS disposal), the claimed "unified dispatch" and "no ADS on dispatcher" helpers **do not exist**.

`MainWindow.OfflineEval.cs` lines 402–406 still execute synchronous Beckhoff ADS calls directly on the WPF UI Dispatcher thread during cyclic telemetry polling, and post-command handlers immediately overwrite error messages.

**Verdict:** **W-09 REMAINS UNADDRESSED. 1 CRITICAL THREADING BLOCKER + 4 SAFETY/TRUTHFULNESS ISSUES MUST BE IMPLEMENTED.**

---

## 2. Inventory of Active Findings to Be Fixed

### Finding 1 (Critical / UI Threading — W-09): Synchronous ADS Calls on WPF UI Dispatcher
- **Location:** `App/Vision/MainWindow.OfflineEval.cs:402-406`, called from `App/Vision/StationDashboards.cs:451` on every telemetry tick.
- **Code:**
  ```csharp
  // Line 402: Synchronous transport readState call under transport lock on UI thread:
  bool connected = LineMailboxGateway.Instance.Transport.IsConnected && LineMailboxGateway.Instance.Transport.IsInRunState;

  // Line 406: 13 synchronous ADS TryRead calls directly on UI thread:
  var ctrl = GetGantryMasterController();
  var status = ctrl.ReadCurrentStatus();
  ```
- **Post-Command Handlers:** Lines 454, 500, 546 also call `ctrl.ReadCurrentStatus()` synchronously on the UI thread immediately following `await Task.Run(...)`.
- **Impact:** Any ADS latency spike, network blip, or PLC restart freezes the WPF UI message loop.
- **Fix:** 
  1. Add a thread-safe cached status field `_cachedGantryMasterStatus` in `MainWindow`.
  2. Perform status reads strictly on the background worker thread (via `Task.Run` or inside background telemetry poll).
  3. Make `UpdateGantryMasterUiState` pure UI (consuming cached status without issuing any ADS I/O).

### Finding 2 (Safety / Correctness — Residual R-1): Command Success Masking Unconfirmed Pulse Release
- **Location:** `App/Vision/Vision/GantryMasterEnableController.cs:289-297, 299-334, 421-431`
- **Code:**
  ```csharp
  finally
  {
      if (pulseAssertAttempted)
      {
          bool releaseWritten = _transport.TryWrite(SymReq, false, out _);
          bool confirmedReleased = _transport.TryRead<bool>(SymReq, out bool r) && !r;
          _pulseReleaseFailed = !releaseWritten || !confirmedReleased;
      }
  }
  ```
- **Problem:** If `_pulseReleaseFailed` is set, lines 299–334 still return `Success = true`. The caller is told the command succeeded, masking the fact that the pulse might remain stuck high on the PLC.
- **Fix:** If `_pulseReleaseFailed` is true, force `Success = false`, result code `ErrorCommTimeout` (or `RejectedMotionBusy`), and explicit diagnostic message `"MASTER ENABLE INDETERMINATE: Command executed but pulse release unconfirmed low"`.

### Finding 3 (Correctness — Residual R-2): Failed `SymMasterOnEcho` Read Defaults to OFF-Consistent
- **Location:** `App/Vision/Vision/GantryMasterEnableController.cs:310-316`
- **Code:**
  ```csharp
  _transport.TryRead<bool>(SymMasterOnEcho, out bool m0Echo);
  ...
  targetConsistent = (enableOn && m0Echo) || (!enableOn && !m0Echo);
  ```
- **Problem:** `TryRead` return boolean is ignored. For `enableOn == false`, if the read fails, `m0Echo` defaults to `false`, satisfying `!enableOn && !m0Echo`.
- **Fix:** Require `TryRead<bool>(SymMasterOnEcho, out bool m0Echo)` to return `true`. Also require reading and verifying `SymM10Echo` (`m10Echo == !enableOn`).

### Finding 4 (Truthfulness — Residual R-3): Refresh Failure Ignored by UI Handler
- **Location:** `App/Vision/MainWindow.OfflineEval.cs:545-551`
- **Problem:** Handler awaits `RequestRefreshAsync(token)` but ignores the boolean return value `ok`. If refresh times out or fails, it still renders whatever status was previously cached as if refreshed.
- **Fix:** If `!ok`, set status to `"REFRESH FAILED / TIMEOUT"` and leave prior snapshot marked unrefreshed.

### Finding 5 (UI Truthfulness): Command Error Message Immediately Overwritten by Gate Text
- **Location:** `App/Vision/MainWindow.OfflineEval.cs:460-461, 476, 506-507, 522`
- **Problem:** `GantryMasterGateText.Text = res.Message` is assigned when `!res.Success`, but the `finally` block immediately invokes `UpdateGantryMasterUiState()`, which overwrites `GantryMasterGateText.Text` with `"COMMISSIONING PENDING: ..."` on the very same scan. The operator never gets to see why the command failed.
- **Fix:** Display command error messages in `GantryMasterStatusText` or preserve the error until cleared by a subsequent action.

---

## 3. Plan for Implementation in Next Turn

1. **`App/Vision/Vision/GantryMasterEnableController.cs`**:
   - Update `RequestMasterEnableAsync`:
     - If pulse release write/readback fails, return indeterminate error instead of success.
     - Require successful read of `SymMasterOnEcho` and `SymM10Echo` in settling loop.
   - Update `RequestRefreshAsync`:
     - Return `false` if pulse release cannot be confirmed.
   - Add `ReadCurrentStatusAsync(CancellationToken ct)` (or thread-safe async helper) to enable off-dispatcher reads.

2. **`App/Vision/MainWindow.OfflineEval.cs`**:
   - Introduce thread-safe `_cachedGantryMasterStatus`.
   - Update `UpdateGantryMasterUiState(LineStatus?)`:
     - Pure UI render from `_cachedGantryMasterStatus` (zero ADS calls).
     - Does not call `Transport.IsInRunState` or `ctrl.ReadCurrentStatus()` on UI thread.
   - Command and Refresh handlers:
     - Execute both dispatch AND post-action `ReadCurrentStatus()` inside `await Task.Run(...)`.
     - Update `_cachedGantryMasterStatus` on background thread.
     - Preserve command error messages so `GantryMasterStatusText` reflects rejection reasons accurately.
     - Handle `!ok` in `GantryMasterRefresh_Click`.

3. **`App/Tests/Program.cs`**:
   - Add/update tests verifying that unconfirmed release returns indeterminate failure and that echo read failure fails closed.
