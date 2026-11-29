# EziServo WPF Removal Checkpoint and Plan

Date: 2026-11-06
Owner: WPF/App/protocol/tests cleanup session
Scope: `App/` WPF, protocol, tests, `Docs/TAG_MATRIX.md`; no PLC/TwinCAT files.

## Backup

Exact pre-edit copies and hashes are in this directory (`wpf/`).
Hash manifest: `Docs/BACKUP_20261106_EZISERVO_REMOVAL/wpf/SHA256SUMS.txt`.

Backed-up files:

- `App/Vision/Dashboard.cs`
- `App/Vision/StationDashboards.cs`
- `App/Vision/StationOverview.cs`
- `App/Vision/MainWindow.xaml`
- `App/Vision/Vision/LineMailboxProtocol.cs`
- `App/Tests/Program.cs`
- `Docs/TAG_MATRIX.md`

## Inventory (pre-edit)

EziServo-specific consumers found:

- `LineStatus.ServoReady` and `MAIN.bServo_Ready` polling / tag matrix / offline matrix in `Dashboard.cs`.
- EziServo rotary row and `S1Servo`/`Ov1Servo`/`Ov1Io2` refresh in `StationDashboards.cs`.
- `SERVO / MODE` header cell, `S1Servo`/`S2Servo` rows, hidden `OverviewIoServo` / `Ov1Servo` / `Ov1Io2` sinks in `MainWindow.xaml`.
- Servo edge and I/O pin plus `OverviewSensors` text in `StationOverview.cs`.
- `MAIN.bServo_Ready` entry in `KnownSourceSymbols` in `LineMailboxProtocol.cs`.
- Manual-belt independence test seeded with `MAIN.bServo_Ready` false, and check names naming ServoReady, in `App/Tests/Program.cs`.
- EziServo row and drive-ready paragraph in `Docs/TAG_MATRIX.md`.

Out of scope and untouched:

- `PLC/TwinCAT/**` (owned by `remove-eziservo-twincat`).
- Shared removal doc `Docs/EZISERVO_REMOVAL_20261106.md` (owned by that session).
- Gantry QD75 statuses (must stay `UNMAPPED`), SCARA RESERVED status, Mitsubishi Y20..Y23 Gantry servo-enable wording.

## Execution plan

1. Remove `ServoReady` and `MAIN.bServo_Ready` from `LineStatus`, ADS polling, tag matrices, known symbol list, and dashboard notes.
2. Remove EziServo rotary row/refresh and repurpose the Station 01 mode cell to show only Gantry publisher mode; keep `S1Ready = UNMAPPED (QD75)` and `S1Homed = UNMAPPED`.
3. Remove hidden `OverviewIoServo`/`Ov1Servo`/`Ov1Io2` UI sinks or their retired bindings without adding fake Gantry status.
4. Replace the manual-belt independence test seed/names so they test Gantry-disconnected independence only; delete obsolete EziServo wording, keep behavioral coverage.
5. Update `Docs/TAG_MATRIX.md`: remove the EziServo row and reword Drive Ready as Gantry `X0` internal/unmapped.
6. Build WPF Debug with `PylonRoot=C:\Program Files\Basler\pylon`; run the custom test executable.
7. Smoke `--offline-calibration`, inspect Line Overview and Station 01 via UI Automation, capture evidence, remove throwaway scripts.
8. Write evidence under `Docs/EZISERVO_REMOVAL_EVIDENCE/` and update docs after behavior smoke.
