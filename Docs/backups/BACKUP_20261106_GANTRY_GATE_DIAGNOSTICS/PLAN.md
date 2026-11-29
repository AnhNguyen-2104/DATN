# Plan: Scoped Gantry Gate Diagnostics & Non-Hiding Telemetry

**Date:** 2026-11-06  
**Goal:** Prevent client-side safety gate (`ClientGantryMasterCommissioningApproved = false`) from hiding transport, mailbox, MC snapshot, and remote PLC status. Display independent observed states without priority masking while keeping all fail-closed safety gates strictly intact.

## 1. Diagnostics Model & Transport State
- Add an explicit diagnostic enum/record in `GantryMasterEnableStatus` or controller:
  - `AdsTransportObservedState`: `Unknown` (prior to first completed poll), `Disconnected`, `ConnectedNotRun`, `ConnectedRun`, `OfflineInhibited`.
  - `MailboxReadStatus`: `Unchecked`, `AllSymbolsPresent`, `SymbolsMissingOrUnreadable`.
  - Separate Tri-state / Nullable booleans for remote gates (`Permit`, `IdleVerified`, `Busy`) so unreadable symbols are reported as `Unknown / Unreadable`, NOT asserted as `false`.
- Ensure `GantryMasterEnableStatus` retains whether symbols were readable vs absent.

## 2. UI Rendering (`RenderGantryMasterUi`)
- **No priority hiding**:
  - Client safety gate status is always displayed: `"CLIENT GATE: LOCKED (Commissioning pending; physical Z-hold unverified)"`.
  - Remote / transport diagnostics are displayed alongside client gate:
    - ADS Link: `OFFLINE INHIBITED` / `UNKNOWN (awaiting poll)` / `CONNECTED (RUN)` / `DISCONNECTED` / `NOT IN RUN`.
    - Mailbox: `OK (13/13 symbols)` / `SYMBOLS UNREADABLE`.
    - Snapshot: `VALID (gen=N)` / `STALE (>2.5s)` / `INVALID / NOT REFRESHED`.
    - Remote Gates: `Permit: OPEN/CLOSED/UNKNOWN`, `Motion: IDLE/MOVING/UNKNOWN`, `Mailbox: READY/BUSY/UNKNOWN`.
  - Last command/refresh error (`_lastGantryMasterError`) is displayed distinctly and preserved.
- **Fail-closed dispatch rule**:
  - `canDispatch` remains strictly unchanged:
    `!AppHardwareCapabilities.IsOfflineCalibration && ClientGantryMasterCommissioningApproved && transportConnectedRun && !isStale && status.SnapshotValid && status.Permit == true && status.IdleVerified == true && status.Busy == false && !_isGantryMasterBusy`.
  - Buttons remain disabled (uncommissioned client gate + offline mode).

## 3. Stale Header Correction in `MainWindow.xaml:596`
- Update `[PURE MATHEMATICAL PREVIEW ONLY · NO LIVE MC / ADS ROBOT WRITER]` to specify that preview isolation applies to 4-Corner Evaluation, while Master Enable source path exists under compile-time commissioning gate.

## 4. Verification
- Behavioral unit tests covering the diagnostic truth table:
  - Unknown before poll
  - Disconnected transport vs connected not RUN vs connected RUN
  - Missing symbols vs valid symbols
  - Tri-state remote gate reporting (never defaulting unreadable to false)
  - Multiple simultaneous blocking causes
- WPF Debug compilation (0 errors, 0 new warnings).
- Live offline UI smoke verification (`PlateVision50_V2.exe --offline-calibration`).
