# Gantry Master Enable UI & Controller Checkpoint and Plan

Date: 2026-11-06
Owner: WPF/App protocol, controller, UI, and tests (`gx-wpf-contract-check`)
Baseline Backup: `Docs/BACKUP_20261106_GANTRY_MASTER_ENABLE/wpf/` (SHA256 manifest: `SHA256SUMS.txt`)

## 1. Goal & Architectural Separation
Implement the end-to-end WPF UI panel and protocol controller for Mitsubishi Gantry **MASTER ENABLE (ON/OFF)** in `App/Vision/`:
- **UI Location**: Integrated directly into `CALIBRATION` -> `GANTRY 4-CORNER PREVIEW`.
- **Status Semantics**: Displays **COMMAND ECHO & READBACK**, never claims physical drive ready.
- **TwinCAT Contract**: Designed to consume the standard `IAdsMailboxTransport` abstraction, matching the incoming contract designed by `gantry-servo-contract-resolution`.
- **Safety Gating**: Hard-coded source commissioning gate remains `FALSE` in production until site sign-off. In `--offline-calibration`, zero ADS handles/sockets are created; buttons are disabled with explicit truthful reason.
- **Zero Raw Writes / Zero Ezi Fields**: Does not touch Mitsubishi MC sockets directly; does not resurrect retired EziServo symbols.

## 2. Component Design

### 2.1 Protocol & Controller: `GantryMasterEnableController`
- Uses `IAdsMailboxTransport` interface.
- Sequence counter management: nonzero, monotonically advances, never reuses last PLC-acknowledged sequence.
- Command values:
  - `MASTER_ENABLE_ON` (requests `M10 = FALSE` in Mitsubishi logic)
  - `MASTER_ENABLE_OFF` (requests `M10 = TRUE` in Mitsubishi logic)
- Handshake protocol:
  1. Verify commissioning gate (`GantryMasterEnableApproved == true`), transport connected, fresh telemetry.
  2. Snapshot sequence counter `seq`.
  3. Write request flag and sequence to TwinCAT mailbox.
  4. Poll ACK sequence within bounded deadline (`AckTimeoutMs`).
  5. Read back status flags: Command echo state, axis override state, error code.
- Readback classification:
  - `COMMAND_ON_ECHO`: Master commanded ON and acknowledged.
  - `COMMAND_OFF_ECHO`: Master commanded OFF and acknowledged.
  - `MASTER_OFF_AXIS_OVERRIDDEN`: Master OFF, but manual field override active on axes.
  - `COMMAND_MISMATCH`: Commanded state does not match PLC readback.
  - `UNKNOWN / STALE`: Transport disconnected or telemetry timeout.
- Safeguards:
  - No automatic OFF on connect/disconnect (prevents Z gravity drop).
  - Cancel unsent: if canceled before dispatch, no write is issued.
  - No automatic retry or replay.

### 2.2 UI Panel: `MainWindow.xaml`
- Integrated inside `TabItem Header="GANTRY 4-CORNER PREVIEW"` alongside the mathematical preview.
- Controls:
  - `GantryMasterEnableOnBtn` (`MASTER ENABLE ON`)
  - `GantryMasterEnableOffBtn` (`MASTER ENABLE OFF`)
  - `GantryMasterStatusText` (Shows command echo state)
  - `GantryMasterOverrideText` (Shows axis override state)
  - `GantryMasterGateText` (Shows commissioning / offline lock reason)
- Handlers in `MainWindow.OfflineEval.cs` (or dedicated partial class):
  - On `--offline-calibration`: Controls disabled, reason: `OFFLINE CALIBRATION (ZERO ADS)`.
  - Disarm pending requests on window close or tab change.

### 2.3 Behavioral Unit Tests: `App/Tests/Program.cs`
- Fully runnable via `dotnet run --project App/Tests/Tests.csproj`.
- Tests exercise:
  1. Successful ON command handshake with matching ACK seq.
  2. Successful OFF command handshake with matching ACK seq.
  3. Timeout rejection on missing or stale ACK sequence.
  4. Wrong sequence ACK rejection.
  5. Axis override classification (`MASTER_OFF_AXIS_OVERRIDDEN`).
  6. Mismatch classification (`COMMAND_MISMATCH`).
  7. Commissioning gate rejection without write (`GateApproved = false`).
  8. Offline capability rejection (`AllowAdsWrites = false`).
  9. Non-reuse of last acknowledged sequence upon counter rollover.
  10. Unsent request cancellation guarantees zero writes.

## 3. Execution Sequence
1. Review existing `LineMailboxProtocol.cs` patterns.
2. Implement `GantryMasterEnableController.cs` under `App/Vision/Vision/` and link in `App/Tests/Tests.csproj`.
3. Add TDD behavioral test suite in `App/Tests/Program.cs` and verify GREEN (`TOTAL_TEST_FAILURES=0`).
4. Update `MainWindow.xaml` and code-behind with the Gantry Master Enable panel.
5. Rebuild Debug with PylonRoot (`PlateVision50.csproj`).
6. Run offline UI Automation smoke test (`PlateVision50_V2.exe --offline-calibration`) to verify panel visibility, gate locking, and that evaluate inputs still work.
7. Record evidence in `Docs/GANTRY_MASTER_ENABLE_EVIDENCE/`.
