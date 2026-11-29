# ADS BOOL ARRAY READ FIX — 2026-11-07

**Scope:** WPF client ADS transport read path for `MAIN.bServoAxisOverrideEcho` / `MAIN.bServoOutputEcho`.
**Trigger:** Live read-only diagnosis (`Docs/GANTRY_SERVO_READONLY_DIAG_20261107/`) proved all 13 mailbox symbols exist in the running Port 851 PLC, and the UI "REQUIRED SYMBOLS UNREADABLE" came from a client-side `MarshalException`, not missing deployment.

## 1. Root cause

`TwinCatAdsMailboxTransport.TryRead<bool[]>` called `AdsClient.ReadAny(handle, typeof(bool[]))`.
TwinCAT.Ads rejects an un-dimensioned .NET array type:

```
MarshalException: Cannot marshal dotnet type 'Boolean[]' because its marshal size is unknown!
```

`TryRead` caught and returned `false`, so `ReadCurrentStatus()` marked exactly two of the 13 required symbols missing → `RequiredSymbolsAvailable=false` → `canDispatch=false`.

## 2. Change

| File | Change |
|---|---|
| `App/Vision/Vision/LineMailboxProtocol.cs` | `IAdsMailboxTransport.TryReadArray<TElement>(string, int[], out TElement[])` added. Live impl: `ReadAny(handle, typeof(TElement[]), dimensions)` under the existing lock/handle-finally. Fake impl: validates array rank 1 and requested length; returns `false` on shape mismatch (no value special-casing). |
| `App/Vision/Vision/GantryMasterEnableController.cs` | `private static readonly int[] EchoDimensions = { 3 };` (shared, no per-poll allocation) used by the two echo reads at `ReadCurrentStatus()`. Scalar `TryRead<T>` calls unchanged. |
| `App/Tests/Program.cs` | Test 27: fake transport with 2-element echo arrays must yield `RequiredSymbolsAvailable=false` and report both echo symbols in `MissingSymbols`. |

No other `IAdsMailboxTransport` implementers exist. Heartbeat byte path, gateway, writes, commissioning gates untouched.

Rejected alternatives: SDK symbol-metadata dimension discovery (network/cache work per poll); symbol-name branching; hardcoded `3` inside the transport.

## 3. Verification

### RED (pre-fix, actual production code, live runtime)
Temp harness compiling the real `LineMailboxProtocol.cs` + `GantryMasterEnableController.cs` + `AppHardwareCapabilities.cs`,
`TryConnect(851)` then `ReadCurrentStatus()` only — no writes, no heartbeat, no master/refresh request.

- `RequiredSymbolsAvailable=False`, `AdsTransport=ConnectedRun`
- `MissingSymbols` = `MAIN.bServoAxisOverrideEcho`, `MAIN.bServoOutputEcho`
- `PermitObserved=False`, `IdleVerifiedObserved=False`, `SnapshotValidObserved=False`, `SnapshotSeq=0`
- `PHASE => RED`, `ExitCode => 1`
- Pre-fix code hashes: `LineMailboxProtocol.cs=46B02661…B83663`, `GantryMasterEnableController.cs=72D0DDCD…0782A0`

Raw output: `harness_red_run.out` (section in `harness.log`).

### GREEN (post-fix, same harness)
- `TryConnect(851)=True`, `IsInRunState=True`
- `RequiredSymbolsAvailable=True`, `MissingSymbols.Count=0`
- `AxisOverrideEcho.Length=3` `[False, False, False]` and `OutputEcho.Length=3` `[False, False, False]` — **actually read from the PLC at GREEN**
- `PermitObserved=False`, `IdleVerifiedObserved=False`, `SnapshotValidObserved=False`, `SnapshotSeq=0`
- `PHASE => GREEN`, `ExitCode => 0`
- Post-fix hashes: `LineMailboxProtocol.cs=13A663ED…CC36CCAF`, `GantryMasterEnableController.cs=D44A4686…0167E4`

Raw output: `harness_green_run.out`. The RED `AxisOverrideEcho`/`OutputEcho` lines in `harness.log` are `InitialOffline` defaults, not PLC values; the log notes this explicitly.

### Tests / build
- Custom runner `dotnet run --project App/Tests/Tests.csproj -c Debug`: `TOTAL_TEST_FAILURES=0`, both new bad-shape checks PASS (`tests_run.log`).
- Build command as executed (repo root `E:\Orca\DATN`):
  `dotnet build "E:\Orca\DATN\App\Vision\PlateVision50.csproj" -c Debug -p:BaseOutputPath="E:\Orca\DATN\Docs\ADS_ARRAY_READ_FIX_20261107\app_bin\"`
  `PylonRoot` was not passed on the command line; `NVKProject.DotNet.BaslerCamera.csproj` resolved it to `C:\Program Files\Basler\pylon` (exists; `pylon 8` does not). Explicit equivalent: add `-p:PylonRoot="C:\Program Files\Basler\pylon"`.
  → `Build succeeded`, `0 Error(s)`, `14 Warning(s)`; all warnings are pre-existing camera-wrapper / `MainWindow.OfflineEval.cs` nullable warnings, none in changed files (`app_build.log`).
- Candidate output directory (`app_bin/Debug/net8.0-windows/`) holds the app plus 71 files including all pylon native/runtime DLLs, OpenCvSharp, and `TwinCAT.Ads*` dependencies. `CandidatePlateVision50_V2.dll = 52099F5DFB7435EC2750320DBBCC8292C5506F4E60A3ED72D04152B608D7DA60`.
- The running app still holds the **old** managed DLL: `App/Vision/bin/Debug/net8.0-windows/PlateVision50_V2.dll = 7AE198CFDFAE1719B2F378869F82BC47F8A85A644724A24FFA6153F8D5197456`. There **is** a shipped managed-binary delta; the array fix is not in the running process until the candidate build (or a normal rebuild of that output) is used.
- `PlateVision50_V2.exe` (apphost stub) hashes to `2EA9B721BC097058F756015FCE3EFEF79C82BB8BCDDA3C6953CE86DFED6A19BF` in both trees. Apphost identity is **not** evidence of unchanged code — the managed DLL hash above is the real delta.
- The user's open `App/Vision/bin/Debug/net8.0-windows` output was **not** overwritten (exe timestamp unchanged, 2026-11-06T17:13:59Z); the build wrote only to the Docs candidate folder.

## 4. Post-fix UI implication (not acted on)

`RequiredSymbolsAvailable` becomes `true` on the live runtime, so the "SYMBOLS UNREADABLE / CONTRACT UNAVAILABLE" line should clear once the candidate build is actually used (the running process still has the old DLL `7AE198CF…`). Buttons stay disabled because:

- `ClientGantryMasterCommissioningApproved = false` (client gate), and
- PLC runtime gates read `false` (`bServoPermit`, `bServoIdleVerified`, `bServoSnapshotValid`, seq 0).

No hardware write, heartbeat, activation, download, run/stop, force, or gate change was performed.

## 5. Remaining commissioning prerequisites (unchanged)

1. Physical E-stop circuit verification (`bSystemEStopOK` is auxiliary ST-1228 DI0 only).
2. Vertical Z holding-brake behavior verification.
3. Machine standstill / motion-idle verification.
4. Verify the running PLC project/version against the approved commissioning build; deploy only if approved changes require it (this client fix needs no PLC redeployment).
5. Physical commissioning sign-off before any gate constant is changed.

## 6. Files

- Backup/checkpoint: `Docs/BACKUP_20261107_ADS_ARRAY_READ_FIX/` (+ `SHA256SUMS.txt`)
- Evidence: `Docs/ADS_ARRAY_READ_FIX_20261107/` (`harness.log`, `harness_red_run.out`, `harness_green_run.out`, `tests_run.log`, `app_build.log`, `app_bin/`)
- Temp harness deleted after proof.

## 7. Candidate adoption

The fix exists only in `Docs/ADS_ARRAY_READ_FIX_20261107/app_bin/Debug/net8.0-windows/` (full, self-contained candidate output; `PlateVision50_V2.dll = 52099F5D…`). The running app and `App/Vision/bin/Debug/net8.0-windows/` still contain the old DLL (`7AE198CF…`). Do **not** copy the candidate over the live Release/Runtime or over the currently locked Debug output while the app is running; adopt it through the normal build/deploy path when the operator is ready. No process was killed and no live binary was replaced by this task.
