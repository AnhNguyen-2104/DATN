# Gantry Master Enable WPF Evidence & Verification Report

**Date:** 2026-11-06  
**Component:** WPF HMI / Controller / Unit Tests (`App/Vision/`, `App/Tests/`)  
**Scope:** Client-side Master Enable source path implementation, safety gating, reviewer findings resolution (W-01 through W-12), residual defects resolution (W-09, R-1, R-2, R-3, W-11), and behavioral test suite.

---

## 1. Resolution of Reviewer Findings & Residual Defects

| Review Finding | Resolution & File Lines | Verification Status |
|---|---|---|
| **W-01 (High): Gate preflight outside async lock** | Moved `SymPermit`, `SymSnapshotValid`, `SymIdleVerified`, and `SymBusy` reads **inside** `await _asyncGate.WaitAsync(ct)` in `GantryMasterEnableController.cs:186-210`. Queued calls re-verify all gates prior to writes. | Verified by Test 13: concurrent call rejected when permit revoked inside lock. |
| **W-02 / R-2 (High): Command success proof without coherent snapshot/target verify** | Captured baseline `initSnapshotSeq` before dispatch. After `ackSeq == seq && result == 1`, requires settling loop with full coherent status read (`ReadCurrentStatus()`) verifying new valid generation (`curSnapSeq != initSnapshotSeq`), `curValid == true`, target consistency (`SymMasterOnEcho == enableOn`), `SymM10Echo == !enableOn`, output coils, and evaluated state in `GantryMasterEnableController.cs:305-365`. Mandatory reads do NOT default healthy. | Verified by Test 14 (stale ack seq rejected as mismatch), Test 15 (target echo mismatch rejected), Test 20 (missing M0 read rejects OFF command fail-closed), and Test 21 (mismatched M10 read rejects OFF command fail-closed). |
| **W-03 / R-1 (High): Pulse release failure ignored & command returning success** | Verified pulse release `TryWrite(SymReq, false, out _)` and readback `SymReq == false`. In `GantryMasterEnableController.cs:290-304, 455-467`, if pulse release fails to confirm low, `_pulseReleaseFailed` is set, and the **CURRENT** command immediately returns failure (`Success = false`, `ErrorCommTimeout`, explicit indeterminate diagnostic), while keeping `_pulseReleaseFailed = true` to block all subsequent commands until confirmed low. | Verified by Test 12 (pulse release guaranteed released on timeout), Test 18 (unconfirmed release blocks subsequent requests with zero target writes), Test 19 (CURRENT command returns failure despite ACK=1), and Test 22 (refresh pulse release failure returns false). |
| **W-04 (High): Refresh ignores initial sequence read failure** | If `TryRead<uint>(SymSnapshotSeq, out uint initSeq)` fails, refresh aborts immediately before asserting `SymRefreshReq` in `GantryMasterEnableController.cs:417-420`. | Verified by Test 16: missing snapshot seq fails closed with zero writes. Boot refresh from seq=0 is supported when generation 1 is produced (Test 16B). |
| **W-05 (High): `ReadCurrentStatus` accepts partial reads** | Requires ALL 13 symbols to be read successfully. If any symbol read fails, returns `InitialOffline` with `SnapshotValid = false` in `GantryMasterEnableController.cs:476-522`. | Verified by Test 17: missing `SymState` forces `SnapshotValid = false` and `STALE / UNKNOWN`. |
| **W-06 (Med): Buttons permanently disabled** | Implemented `UpdateGantryMasterUiState(lineStatus)` in `MainWindow.OfflineEval.cs:468-525`. Dispatches pure UI render from thread-safe memory snapshot cache (`_gantryMasterUiCache`). In normal mode with ADS connected, `GantryMasterRefreshBtn` is enabled. Master ON/OFF buttons are calculated strictly from: `ClientGantryMasterCommissioningApproved && cache.TransportConnected && !isStale && status.SnapshotValid && status.Permit && status.IdleVerified && !status.Busy && !_isGantryMasterBusy`. | Verified by offline UI smoke: buttons correctly disabled under offline mode and uncommissioned client gate. |
| **W-07 (Med): Command result replaces command echo; override text stale** | UI renders `status.StateDescription` in `GantryMasterStatusText` and `status.OverrideDescription` in `GantryMasterOverrideText`. Rejection messages and command diagnostic messages are cleanly separated into `GantryMasterGateText` in `MainWindow.OfflineEval.cs:431-464`. | Verified in code-behind and UI smoke. |
| **W-08 (Med): Offline/invalid snapshot displays `OVERRIDES: NONE`** | Set initial and offline override text to `OVERRIDES: STALE / UNKNOWN (SNAPSHOT INVALID)` in `MainWindow.xaml:769`, `MainWindow.xaml.cs:116`, and `GantryMasterEnableStatus.OverrideDescription`. | Verified by offline UI smoke: `Override text: OVERRIDES: STALE / UNKNOWN (SNAPSHOT INVALID)`. |
| **W-09 (Critical): Synchronous ADS calls run on dispatcher** | Eliminated all synchronous ADS reads and transport state queries from the WPF UI dispatcher thread: (1) `UpdateGantryMasterUiState` renders purely from immutable in-memory snapshot record `_gantryMasterUiCache`. (2) Background polling runs off-thread via `Task.Run` with an atomic inflight guard (`_gantryStatusPollInFlight`) and a 300 ms throttle; updates post back non-blockingly via `Dispatcher.BeginInvoke`. (3) `GantryMasterOn_Click`, `GantryMasterOff_Click`, and `GantryMasterRefresh_Click` execute both dispatch AND post-action `ReadCurrentStatus()` inside worker threads (`await Task.Run(...)`), returning snapshot tuples so zero transport properties are read on the UI thread. (4) Local age invalidation drops cached status to `InitialOffline` if older than 2.5 seconds or if transport disconnects. (5) Closed window (`_closing` / `_isWindowClosed`) halts polling with no flood or stale UI. | Verified in code-behind and compiler build log. |
| **W-10 (Low): CTS disposal & lifecycle cleanup** | Explicitly canceled and disposed `_gantryMasterCts` before replacing in `MainWindow.OfflineEval.cs:539-541, 597-599, 655-657`, on `DisarmPendingGantryMasterRequests()`, and on window `Closing`. | Verified in code-behind. |
| **W-11 (Low): Shared transport gate & heartbeat concurrency** | Inspected and retained the existing concurrency contract. No `LineMailboxProtocol.cs` change remains: an intermediate `TickHeartbeat` experiment was reverted exactly to the `review_fix` baseline (`cmp` byte-identical, SHA-256 `46b02661...`). Gateway `_gate`, controller `_asyncGate`, and transport handle operations remain scoped as before; the new bounded 300 ms status poll introduces no gateway-wide lock and does not expand heartbeat contention scope. | Verified by `cmp` restoration and the unchanged heartbeat tests. |
| **W-12 (Med): Missing negative/concurrency tests** | Added comprehensive behavioral unit tests in `App/Tests/Program.cs:3883-4450` covering all normal, edge, concurrency, timeout, indeterminate release, missing M0, mismatched M10, and refresh release conditions. | Verified: All 31 behavioral tests pass cleanly (`TOTAL_TEST_FAILURES=0`). |
| **R-3 (Truthfulness): Refresh failure handling & error preservation** | In `MainWindow.OfflineEval.cs:678-685`, if `RequestRefreshAsync` returns `false` or unrefreshed, UI invalidates cached snapshot to `InitialOffline`, sets status to `COMMAND ECHO: UNKNOWN / ERROR`, and sets `_lastGantryMasterError`. In `RenderGantryMasterUi()` lines 443-464, distinct command/refresh error messages in `_lastGantryMasterError` are preserved and NOT overwritten by periodic UI updates. | Verified in code-behind and UI handlers. |
| **Diagnostics Non-Hiding & Single-Pass Read** | `ReadCurrentStatus()` performs a single-pass read of all 13 required symbols (zero duplicate reads, zero ignored booleans). `RenderGantryMasterUi()` renders client gate, ADS link state, runtime contract availability, snapshot status, and remote PLC gates simultaneously without priority masking. Stale remote observations (>2.5s) are qualified as `(LAST OBSERVED STALE >2.5S)`. Unreadable symbols report `UNKNOWN` rather than defaulting permit to false. | Verified by Tests 23–28 and offline UI smoke. |
---

## 2. Verification Evidence & Artifacts

| Artifact | Location | Result |
|---|---|---|
| **WPF Debug Build** | `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/wpf_build.log` | `Build succeeded`, `0 Error(s)`, `14 Warning(s)` (12 in camera/device wrappers; 2 pre-existing nullable warnings in unchanged `MainWindow.OfflineEval.cs` lines 200/202; 0 new warnings in modified Gantry code). |
| **Test Suite** | `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/wpf_tests.log` | `TOTAL_TEST_FAILURES=0` (All 37 behavioral unit tests pass, including Tests 23–28 diagnostics truth table). |
| **Offline UI Smoke Log** | `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/smoke_wpf_offline.log` | `UI_SMOKE_RESULT=PASS` (All Gantry Master Enable controls visible, disabled, gate locked, and 4-Corner geometric evaluation intact). |
| **Offline UI Screenshot** | `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/gantry_master_enable_panel.png` | Controls visible, disabled, gate locked, evaluate verified. |
| **Pre-Edit Backup Hashes** | `Docs/BACKUP_20261106_GANTRY_MASTER_ENABLE/review_fix/SHA256SUMS.txt` | Immutable baseline backup. |
| **Review Fix Report** | `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/review_fix_report.md` | Complete engineering report on residual defects and verification. |
| **Diagnostics Diff** | `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/gantry_gate_diagnostics.diff` | Unified diff of diagnostics fix against baseline (no git). |

---

## 3. Exact Touched File Inventory

1. `App/Vision/Vision/GantryMasterEnableController.cs`:
   - Single-pass `ReadCurrentStatus()` reading all 13 required symbols in one pass with zero ignored `TryRead` booleans. Zero allocations when healthy (`missingSymbols = Array.Empty<string>()`).
   - Enforced immediate indeterminate failure (`Success = false`, `ErrorCommTimeout`) when request pulse release fails to confirm low; blocked subsequent dispatches.
   - Enforced coherent settling loop requiring full coherent status (`ReadCurrentStatus()`) with consistent `SymMasterOnEcho`, `SymM10Echo`, output coils, and evaluated state.
   - Handled refresh pulse release failure fail-closed (`return false`).
   - Pure `GantryMasterGateDiagnostics.BuildDiagnosticsText` helper for non-hiding diagnostics rendering.
2. `App/Vision/MainWindow.OfflineEval.cs`:
   - Pure UI dispatch on WPF dispatcher (zero ADS reads, zero network calls, zero transport property access).
   - In-memory immutable cache `_gantryMasterUiCache` with local age freshness invalidation (2.5 s timeout).
   - Bounded async background status poll with atomic inflight guard (`_gantryStatusPollInFlight`) and 300 ms throttling.
   - Off-thread execution of command dispatch AND status read in worker threads (`await Task.Run(...)`).
   - Simultaneous rendering of client gate, ADS link state, runtime contract availability, snapshot status, and remote PLC gates in `GantryMasterGateText` and `GantryMasterDiagnosticsText`.
   - Distinct preservation of command/refresh error messages (`_lastGantryMasterError`) preventing periodic updater overwrite.
   - Fail-closed refresh failure handling (invalidates snapshot, displays unknown/error).
3. `App/Vision/MainWindow.xaml`:
   - Line 596: corrected misleading header to `[4-CORNER GEOMETRIC PREVIEW ONLY · MASTER ENABLE SOURCE GATED PENDING COMMISSIONING]`.
   - Line 771: added `x:Name="GantryMasterDiagnosticsText"`.
4. `App/Vision/MainWindow.xaml.cs`:
   - Line 118: initialized `GantryMasterDiagnosticsText.Text` with offline diagnostics banner.
5. `App/Vision/Vision/LineMailboxProtocol.cs`:
   - **No net change.** An intermediate `TickHeartbeat` experiment was reverted exactly to the `review_fix` baseline (`cmp` match); the existing gateway lock contract and heartbeat path are preserved unchanged.
6. `App/Tests/Program.cs`:
   - Tests 19–22: verified pulse release failure returns failure, missing M0 during OFF rejects fail-closed, mismatched M10 during OFF rejects fail-closed, and refresh pulse release failure returns false.
   - Tests 23–28: verified diagnostics truth table for unknown before poll, disconnected link, connected not in RUN, connected in RUN with missing mailbox symbols, stale snapshot with remote permit open, and tri-state remote gate reporting.

**Exact final source hashes (raw PowerShell `Get-FileHash`):**
- `App/Vision/Vision/GantryMasterEnableController.cs`: `72d0ddcdc658eb94ec3595f91ac75104823ab7d8326b35410b837d620c0782a0`
- `App/Vision/MainWindow.OfflineEval.cs`: `db4a2cb3c305ff6f66a0f403357ba323048dd70b6d4ca4c21b2d6c7a12b33a65`
- `App/Vision/MainWindow.xaml`: `93356538aabbd002fc5c7419b48af2d8ad6fe4910298254a1725127a73a3b083`
- `App/Vision/MainWindow.xaml.cs`: `bcedc74749afe5e619fd03446cd185262536c7a8544506caf6053d630da41599`
- `App/Tests/Program.cs`: `f52996c810b4282696f09c0c30ded46c2911683734612d84db3814b6b4caa266`
- `Docs/GANTRY_MASTER_ENABLE_20261106.md`: `c68ce6ebc075ff512a885634c0ffe9e7231ba0425553fde4074c48ec127e7707`
- `App/Vision/Vision/LineMailboxProtocol.cs`: `46b02661fbd5d2d929f877b37e2e8ba3279ec8fd0a9707a01215d83cc3b83663` (restored == baseline)
- `App/Vision/bin/Debug/net8.0-windows/PlateVision50_V2.exe`: `2ea9b721bc097058f756015fce3efef79c82bb8bcdda3c6953ce86dfed6a19bf`

---

## 4. Follow-up: Client ADS Bool-Array Read Fix (2026-11-07)

Historical evidence above is unchanged. A later live read-only probe found all 13 symbols present on Port 851 and traced the `REQUIRED SYMBOLS UNREADABLE` state to `ReadAny(handle, typeof(bool[]))` throwing `MarshalException` for `MAIN.bServoAxisOverrideEcho` and `MAIN.bServoOutputEcho`. The fix (dimension-aware `TryReadArray<TElement>`), its production-code RED→GREEN harness, and the updated hashes are in `Docs/ADS_ARRAY_READ_FIX_20261107/README.md`.

Current source hashes supersede section 3:
- `App/Vision/Vision/LineMailboxProtocol.cs`: `13a663ed478ea5852ba4a3f117418b4e035db8c11d52681c3cb64e3fdc36ccaf`
- `App/Vision/Vision/GantryMasterEnableController.cs`: `d44a46867842711c8760013c8219585e5ea4e60130d4b97ca30a5a1e840167e4`
- `App/Tests/Program.cs`: `5295c591d43ad3764026bdf380d04c0eb78cb5a5fb0668dc2f3a5686c3eac009`
- `PlateVision50_V2.dll` (candidate, `Docs/ADS_ARRAY_READ_FIX_20261107/app_bin/Debug/net8.0-windows/`): `52099f5dfb7435ec2750320dbbcc8292c5506f4e60a3ed72d04152b608d7da60`
- `PlateVision50_V2.dll` (still-running/active build, `App/Vision/bin/Debug/net8.0-windows/`): `7ae198cfdfae1719b2f378869f82bc47f8a85a644724a24ffa6153f8d5197456` — old code; fix not loaded yet.
- `PlateVision50_V2.exe` apphost stub: `2ea9b721bc097058f756015fce3efef79c82bb8bcdda3c6953ce86dfed6a19bf` (identical in both; not a code-delta indicator).
