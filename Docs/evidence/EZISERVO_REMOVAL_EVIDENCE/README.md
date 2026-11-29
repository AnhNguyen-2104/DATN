# EziServo WPF Removal Evidence

Date: 2026-11-06
Scope: `App/` WPF/protocol/tests and `Docs/TAG_MATRIX.md`.
No PLC/TwinCAT files, no ADS/MC/camera/PLC writes, no hardware, no Release/Runtime overwrite.

## Changed files

- `App/Vision/Dashboard.cs` - removed `ServoReady`, `MAIN.bServo_Ready` polling, tag-matrix rows, offline row, and servo blocked note.
- `App/Vision/StationDashboards.cs` - removed EziServo rotary signal, `S1Servo`, `Ov1Servo`, and `Ov1Io2` refresh.
- `App/Vision/StationOverview.cs` - removed servo edge, servo I/O pin, servo sensor text, and the now-unused `Quality` local.
- `App/Vision/MainWindow.xaml` - removed `S1Servo`, hidden `OverviewIoServo`, `Ov1Servo`, `Ov1Io2`; the Line Overview mode tile is now `GANTRY MODE` bound to `Ov1Mode`. Gantry `UNMAPPED` and SCARA reserved paths were left intact.
- `App/Vision/Vision/LineMailboxProtocol.cs` - removed `MAIN.bServo_Ready` from `KnownSourceSymbols`.
- `App/Tests/Program.cs` - removed the EziServo fake symbol and renamed the manual-belt independence checks to Gantry-disconnected behavior.
- `Docs/TAG_MATRIX.md` - removed the EziServo row and updated current Drive Ready wording to QD75 `X0` internal/unmapped.
- `Docs/BACKUP_20261106_EZISERVO_REMOVAL/wpf/` - exact pre-edit copies, `SHA256SUMS.txt`, and `CHECKPOINT_AND_PLAN.md`.

No changes were made to `Docs/EZISERVO_REMOVAL_20261106.md` (owned by the TwinCAT removal session) or to historical reports/backups.

## Build

Command:

```text
dotnet build App/Vision/PlateVision50.csproj -c Debug -p:PylonRoot="C:\Program Files\Basler\pylon" --nologo
```

Result: `Build succeeded`, `0 Error(s)`, `14 Warning(s)`.
Warnings are existing nullable/camera warnings plus two existing `MainWindow.OfflineEval.cs` nullable warnings; no new warning remains from this removal.
Log: `Docs/EZISERVO_REMOVAL_EVIDENCE/wpf_build.log`.

## Tests

Command:

```text
dotnet run --project App/Tests/Tests.csproj
```

Result: `TOTAL_TEST_FAILURES=0`, exit code 0.
Log: `Docs/EZISERVO_REMOVAL_EVIDENCE/wpf_tests.log`.

Note: `dotnet test App/Tests/Tests.csproj` reports no test framework because this project is a custom console test executable; the custom executable above is the authoritative suite.

## Offline WPF smoke

Launched only `App/Vision/bin/Debug/net8.0-windows/PlateVision50_V2.exe --offline-calibration`.
Normal startup was not launched (it would write the heartbeat). No ADS/MC/camera/PLC write or hardware access was performed.

UI Automation selected `LINE OVERVIEW` and `STATION 01` and captured text/screenshots:

- `line_overview_text.txt` / `line_overview.png`
- `station01_text.txt` / `station01.png`
- `smoke_wpf_offline.log`

Assertions passed:

- No `EziServo`, `ROTARY OK`, `ROTARY OFF`, `SERVO READY`, `SERVO / MODE`, or `Servo state` on the two inspected views.
- `GANTRY MODE` tile present on Line Overview.
- Station 01 still has `Robot ready` and `Homed` labels and no retired rotary row.
- `SCARA not commissioned` remains on Line Overview.

### UI capture limitation

In `--offline-calibration`, `_dashStatus` is null by design (ADS polling is inhibited), so the Station 01 Gantry fields render `NO DATA`, not the live-status `UNMAPPED (QD75)` / `UNMAPPED` strings. The live status path still assigns those explicit unmapped values in `StationDashboards.cs`; no fake Gantry ready/status was introduced. A live ADS snapshot was not used because that would violate the no-ADS constraint. The historical EziServo evidence/report files are immutable and now describe removed/outdated architecture.
