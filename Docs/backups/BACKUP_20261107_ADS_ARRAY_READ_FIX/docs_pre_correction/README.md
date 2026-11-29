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
- `dotnet build App/Vision/PlateVision50.csproj -c Debug -p:BaseOutputPath=Docs/ADS_ARRAY_READ_FIX_20261107/app_bin/`: `Build succeeded`, `0 Error(s)`, `14 Warning(s)` — all pre-existing camera-wrapper / `MainWindow.OfflineEval.cs` nullable warnings; none in changed files (`app_build.log`).
- Candidate `PlateVision50_V2.exe` SHA-256 `2EA9B721BC097058F756015FCE3EFEF79C82BB8BCDDA3C6953CE86DFED6A19BF` — identical to the pre-existing deployed exe hash, so no shipped-binary delta to reconcile.
- The user's open `App/Vision/bin/Debug/net8.0-windows` output was **not** overwritten (exe timestamp unchanged, 2026-11-06T17:13:59Z); build wrote to the Docs candidate folder.

## 4. Post-fix UI implication (not acted on)

`RequiredSymbolsAvailable` becomes `true` on the live runtime, so the "SYMBOLS UNREADABLE / CONTRACT UNAVAILABLE" line should clear on next poll **after this build is deployed to the running app**. Buttons stay disabled because:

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
