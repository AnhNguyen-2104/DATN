using System;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;

namespace PlateVision50.Vision;

public enum ServoCommandResult : ushort
{
    NoResult = 0,
    AcceptedAck = 1,
    RejectedSequence = 10,
    RejectedUncommissioned = 11,
    RejectedHeartbeatStale = 12,
    RejectedMotionBusy = 13,
    RejectedEstopOrStop = 14,
    RejectedIdleUnverified = 15,
    RejectedPlcQOffline = 16,
    ErrorCommTimeout = 17,
    ErrorReadbackMismatch = 18,
    RejectedOffline = 19
}

public enum ServoEvaluatedState : ushort
{
    Unknown = 0,
    AllOutputsOn = 10,
    AllOutputsOff = 20,
    MasterOffOverrideActive = 21,
    ReadbackMismatch = 40,
    CommFault = 90
}

public sealed record GantryMasterEnableStatus(
    bool SnapshotValid,
    uint SnapshotSeq,
    uint LastAckSeq,
    ServoCommandResult CommandResult,
    ServoEvaluatedState EvaluatedState,
    bool Busy,
    bool M10Echo,
    bool MasterOnEcho,
    bool[] AxisOverrideEcho,
    bool[] OutputEcho,
    bool Permit,
    bool IdleVerified,
    uint CommErrorId)
{
    public static GantryMasterEnableStatus InitialOffline =>
        new(
            SnapshotValid: false,
            SnapshotSeq: 0,
            LastAckSeq: 0,
            CommandResult: ServoCommandResult.NoResult,
            EvaluatedState: ServoEvaluatedState.Unknown,
            Busy: false,
            M10Echo: false,
            MasterOnEcho: false,
            AxisOverrideEcho: new bool[] { false, false, false },
            OutputEcho: new bool[] { false, false, false },
            Permit: false,
            IdleVerified: false,
            CommErrorId: 0);

    public string StateDescription =>
        !SnapshotValid
            ? "COMMAND ECHO: STALE / UNKNOWN (SNAPSHOT INVALID)"
            : EvaluatedState switch
            {
                ServoEvaluatedState.AllOutputsOn => "COMMAND ECHO: ON (All Outputs Active)",
                ServoEvaluatedState.AllOutputsOff => "COMMAND ECHO: OFF (Outputs Dropped)",
                ServoEvaluatedState.MasterOffOverrideActive => "COMMAND ECHO: MASTER OFF (Axis Override Active)",
                ServoEvaluatedState.ReadbackMismatch => "COMMAND ECHO: READBACK MISMATCH",
                ServoEvaluatedState.CommFault => "COMMUNICATION FAULT",
                _ => "COMMAND ECHO: UNKNOWN"
            };

    public string OverrideDescription =>
        !SnapshotValid
            ? "OVERRIDES: STALE / UNKNOWN (SNAPSHOT INVALID)"
            : (AxisOverrideEcho != null && AxisOverrideEcho.Length >= 3 && (AxisOverrideEcho[0] || AxisOverrideEcho[1] || AxisOverrideEcho[2]))
                ? FormattableString.Invariant($"OVERRIDES: M1={(AxisOverrideEcho[0] ? "ON" : "OFF")}, M2={(AxisOverrideEcho[1] ? "ON" : "OFF")}, M3={(AxisOverrideEcho[2] ? "ON" : "OFF")}")
                : "OVERRIDES: NONE";
}

public sealed class GantryMasterEnableController
{
    public const string SymReq = "MAIN.bHmiServoMasterReq";
    public const string SymTargetOn = "MAIN.bHmiServoMasterOn";
    public const string SymCmdSeq = "MAIN.udiHmiServoCmdSeq";
    public const string SymRefreshReq = "MAIN.bHmiServoRefreshReq";

    public const string SymAckSeq = "MAIN.udiServoLastAckSeq";
    public const string SymResult = "MAIN.nServoCommandResult";
    public const string SymState = "MAIN.nServoState";
    public const string SymBusy = "MAIN.bServoBusy";
    public const string SymM10Echo = "MAIN.bServoCmdM10Echo";
    public const string SymMasterOnEcho = "MAIN.bServoMasterOnEcho";
    public const string SymAxisOverrideEcho = "MAIN.bServoAxisOverrideEcho";
    public const string SymOutputEcho = "MAIN.bServoOutputEcho";
    public const string SymPermit = "MAIN.bServoPermit";
    public const string SymIdleVerified = "MAIN.bServoIdleVerified";
    public const string SymCommErrorId = "MAIN.nServoCommErrorID";
    public const string SymSnapshotSeq = "MAIN.udiServoSnapshotSeq";
    public const string SymSnapshotValid = "MAIN.bServoSnapshotValid";

    private readonly IAdsMailboxTransport _transport;
    private readonly object _gate = new();
    private readonly SemaphoreSlim _asyncGate = new(1, 1);

    private uint _sequenceCounter;
    private bool _pulseReleaseFailed;
    private bool _refreshReleaseFailed;

    public GantryMasterEnableController(IAdsMailboxTransport transport)
    {
        _transport = transport ?? throw new ArgumentNullException(nameof(transport));
    }

    public int PulseHoldMs { get; set; } = 20;
    public int AckTimeoutMs { get; set; } = 3000;
    public int PollIntervalMs { get; set; } = 15;

    public uint CurrentSequence
    {
        get { lock (_gate) return _sequenceCounter; }
    }

    public uint AllocateSequence()
    {
        lock (_gate)
        {
            uint next = LineMailboxProtocol.NextSequence(_sequenceCounter);
            if (_transport.IsConnected && _transport.IsInRunState
                && _transport.TryRead<uint>(SymAckSeq, out uint lastAck)
                && next == lastAck)
            {
                next = LineMailboxProtocol.NextSequence(next);
            }
            _sequenceCounter = next;
            return next;
        }
    }

    public async Task<CommandDispatchResult> RequestMasterEnableAsync(bool enableOn, CancellationToken ct = default)
    {
        if (ct.IsCancellationRequested)
        {
            return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                "MASTER ENABLE CANCELED: Request canceled prior to dispatch.");
        }

        // 1. Offline capability & transport run state checks before acquiring lock
        if (!AppHardwareCapabilities.AllowAdsWrites)
        {
            return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedOffline,
                "MASTER ENABLE BLOCKED: Hardware ADS writes are inhibited in offline calibration mode.");
        }

        if (!_transport.IsConnected || !_transport.IsInRunState)
        {
            return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedPlcQOffline,
                "MASTER ENABLE FAILED: TwinCAT ADS transport is disconnected or not in RUN state.");
        }

        // 2. Acquire serialization gate first
        try
        {
            await _asyncGate.WaitAsync(ct);
        }
        catch (OperationCanceledException)
        {
            return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                "MASTER ENABLE CANCELED: Request canceled prior to acquiring lock.");
        }

        try
        {
            if (ct.IsCancellationRequested)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                    "MASTER ENABLE CANCELED: Request canceled prior to dispatch.");
            }

            // 3. W-01: Re-read and strictly validate all mandatory gates INSIDE the async lock
            if (!_transport.TryRead<bool>(SymPermit, out bool permit) || !permit)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedUncommissioned,
                    "MASTER ENABLE REJECTED: Remote PLC commissioning gate (MAIN.bServoPermit) is closed or unreadable.");
            }

            if (!_transport.TryRead<bool>(SymSnapshotValid, out bool snapValid) || !snapValid)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedHeartbeatStale,
                    "MASTER ENABLE REJECTED: Telemetry snapshot is invalid, unreadable or stale (MAIN.bServoSnapshotValid=false).");
            }

            if (!_transport.TryRead<bool>(SymIdleVerified, out bool idleVerified) || !idleVerified)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedIdleUnverified,
                    "MASTER ENABLE REJECTED: Machine motion idle is unverified (MAIN.bServoIdleVerified=false).");
            }

            // Mandatory busy check: if symbol cannot be read, MUST reject fail-closed
            if (!_transport.TryRead<bool>(SymBusy, out bool busy) || busy)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedMotionBusy,
                    "MASTER ENABLE REJECTED: Servo mailbox or MC socket is currently busy or unreadable.");
            }

            // Pulse release safety check: previous pulse MUST be readable AND confirmed false (released)
            if (!_transport.TryRead<bool>(SymReq, out bool priorReq))
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedMotionBusy,
                    "MASTER ENABLE BLOCKED: Request pulse symbol (MAIN.bHmiServoMasterReq) is unreadable or missing.");
            }

            if (priorReq || _pulseReleaseFailed)
            {
                _transport.TryWrite(SymReq, false, out _);
                if (!_transport.TryRead<bool>(SymReq, out bool confirmedLow) || confirmedLow)
                {
                    _pulseReleaseFailed = true;
                    return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedMotionBusy,
                        "MASTER ENABLE BLOCKED: Previous request pulse (MAIN.bHmiServoMasterReq) could not be confirmed released (false).");
                }
                _pulseReleaseFailed = false;
            }

            // Capture pre-dispatch baseline snapshot sequence: MUST read successfully and be non-zero before any write
            if (!_transport.TryRead<uint>(SymSnapshotSeq, out uint baselineSnapSeq) || baselineSnapSeq == 0)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.RejectedHeartbeatStale,
                    "MASTER ENABLE REJECTED: Baseline snapshot generation counter (MAIN.udiServoSnapshotSeq) is unreadable or zero.");
            }

            uint seq = AllocateSequence();

            // Set command target level and sequence
            if (!_transport.TryWrite(SymTargetOn, enableOn, out string? errTarget))
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                    $"MASTER ENABLE FAILED: Could not write target on/off level: {errTarget}");
            }

            if (!_transport.TryWrite(SymCmdSeq, seq, out string? errSeq))
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                    $"MASTER ENABLE FAILED: Could not write sequence number: {errSeq}");
            }

            uint ackSeq = 0;
            ushort result = 0;
            bool pulseAssertAttempted = false;

            try
            {
                pulseAssertAttempted = true;
                if (!_transport.TryWrite(SymReq, true, out string? errReq))
                {
                    return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                        $"MASTER ENABLE FAILED: Could not assert request pulse: {errReq}");
                }

                if (PulseHoldMs > 0)
                {
                    try { await Task.Delay(PulseHoldMs, ct); }
                    catch (OperationCanceledException) { /* proceed to pulse release */ }
                }

                var sw = Stopwatch.StartNew();
                while (sw.ElapsedMilliseconds < AckTimeoutMs && !ct.IsCancellationRequested)
                {
                    _transport.TryRead(SymAckSeq, out ackSeq);
                    _transport.TryRead(SymResult, out result);

                    if (ackSeq == seq && result != 0)
                    {
                        break;
                    }

                    if (PollIntervalMs > 0)
                    {
                        try { await Task.Delay(PollIntervalMs, ct); }
                        catch (OperationCanceledException) { break; }
                    }
                }
            }
            finally
            {
                if (pulseAssertAttempted)
                {
                    bool releaseWritten = _transport.TryWrite(SymReq, false, out _);
                    bool confirmedReleased = _transport.TryRead<bool>(SymReq, out bool r) && !r;
                    _pulseReleaseFailed = !releaseWritten || !confirmedReleased;
                }
            }

            if (_pulseReleaseFailed)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                    $"MASTER ENABLE INDETERMINATE: Command dispatch attempted (seq={seq}), but request pulse release could not be confirmed low (MAIN.bHmiServoMasterReq). New commands blocked.");
            }

            if (ackSeq == seq && result == (ushort)ServoCommandResult.AcceptedAck)
            {
                // W-02 & R-2: Verify new valid snapshot and coherent target state consistency
                bool snapshotUpdated = false;
                bool targetConsistent = false;

                var settleSw = Stopwatch.StartNew();
                while (settleSw.ElapsedMilliseconds < 1500 && !ct.IsCancellationRequested)
                {
                    var status = ReadCurrentStatus();
                    if (status.SnapshotValid && status.SnapshotSeq != baselineSnapSeq && status.SnapshotSeq != 0)
                    {
                        snapshotUpdated = true;
                        if (enableOn)
                        {
                            targetConsistent = status.MasterOnEcho
                                && !status.M10Echo
                                && status.EvaluatedState == ServoEvaluatedState.AllOutputsOn
                                && status.OutputEcho != null && status.OutputEcho.Length >= 3
                                && status.OutputEcho[0] && status.OutputEcho[1] && status.OutputEcho[2];
                        }
                        else
                        {
                            bool hasOverride = status.AxisOverrideEcho != null && status.AxisOverrideEcho.Length >= 3
                                && (status.AxisOverrideEcho[0] || status.AxisOverrideEcho[1] || status.AxisOverrideEcho[2]);

                            bool outputsConsistent = status.OutputEcho != null && status.OutputEcho.Length >= 3
                                && (!hasOverride ? (!status.OutputEcho[0] && !status.OutputEcho[1] && !status.OutputEcho[2])
                                                 : (status.OutputEcho[0] == status.AxisOverrideEcho![0]
                                                    && status.OutputEcho[1] == status.AxisOverrideEcho![1]
                                                    && status.OutputEcho[2] == status.AxisOverrideEcho![2]));

                            bool stateConsistent = hasOverride
                                ? status.EvaluatedState == ServoEvaluatedState.MasterOffOverrideActive
                                : status.EvaluatedState == ServoEvaluatedState.AllOutputsOff;

                            targetConsistent = !status.MasterOnEcho
                                && status.M10Echo
                                && stateConsistent
                                && outputsConsistent;
                        }

                        if (targetConsistent) break;
                    }

                    if (PollIntervalMs > 0)
                    {
                        try { await Task.Delay(PollIntervalMs, ct); }
                        catch (OperationCanceledException) { break; }
                    }
                }

                if (!snapshotUpdated || !targetConsistent)
                {
                    return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorReadbackMismatch,
                        $"MASTER ENABLE READBACK MISMATCH: PLC acknowledged seq {seq} (code=1), but readback snapshot did not settle consistent with target {(enableOn ? "ON" : "OFF")}.");
                }

                return new CommandDispatchResult(true, result,
                    $"MASTER ENABLE {(enableOn ? "ON" : "OFF")} ACCEPTED by PLC (seq={seq}) and verified consistent.");
            }

            if (ackSeq != seq)
            {
                return new CommandDispatchResult(false, (ushort)ServoCommandResult.ErrorCommTimeout,
                    $"MASTER ENABLE INDETERMINATE (CLIENT TIMEOUT): PLC did not acknowledge seq {seq} within {AckTimeoutMs}ms (ack={ackSeq}, code={result}). Current state remains authoritative on PLC; command not replayed.");
            }

            return new CommandDispatchResult(false, result,
                $"MASTER ENABLE REJECTED by PLC: {DescribeResult((ServoCommandResult)result)} (code={result})");
        }
        finally
        {
            _asyncGate.Release();
        }
    }

    public async Task<bool> RequestRefreshAsync(CancellationToken ct = default)
    {
        if (ct.IsCancellationRequested || !AppHardwareCapabilities.AllowAdsWrites || !_transport.IsConnected)
            return false;

        try
        {
            await _asyncGate.WaitAsync(ct);
        }
        catch (OperationCanceledException)
        {
            return false;
        }

        try
        {
            if (ct.IsCancellationRequested) return false;

            // Pulse release safety check: refresh pulse MUST be readable AND confirmed false (released)
            if (!_transport.TryRead<bool>(SymRefreshReq, out bool priorRefresh))
            {
                return false;
            }

            if (priorRefresh || _refreshReleaseFailed)
            {
                _transport.TryWrite(SymRefreshReq, false, out _);
                if (!_transport.TryRead<bool>(SymRefreshReq, out bool confirmedRefreshLow) || confirmedRefreshLow)
                {
                    _refreshReleaseFailed = true;
                    return false;
                }
                _refreshReleaseFailed = false;
            }
            // W-04: Fail closed if initial sequence read fails (requires successful read; allows baseline 0 at boot)
            if (!_transport.TryRead<uint>(SymSnapshotSeq, out uint initSeq))
            {
                return false;
            }

            bool refreshAssertAttempted = false;
            bool refreshSucceeded = false;
            try
            {
                refreshAssertAttempted = true;
                if (!_transport.TryWrite(SymRefreshReq, true, out _))
                    return false;

                if (PulseHoldMs > 0)
                {
                    try { await Task.Delay(PulseHoldMs, ct); }
                    catch (OperationCanceledException) { return false; }
                }

                var sw = Stopwatch.StartNew();
                while (sw.ElapsedMilliseconds < 2000 && !ct.IsCancellationRequested)
                {
                    if (_transport.TryRead<uint>(SymSnapshotSeq, out uint curSeq) && curSeq != initSeq && curSeq != 0)
                    {
                        if (_transport.TryRead<bool>(SymSnapshotValid, out bool valid) && valid)
                        {
                            refreshSucceeded = true;
                            break;
                        }
                    }
                    if (PollIntervalMs > 0)
                    {
                        try { await Task.Delay(PollIntervalMs, ct); }
                        catch (OperationCanceledException) { break; }
                    }
                }
            }
            finally
            {
                if (refreshAssertAttempted)
                {
                    bool releaseWritten = _transport.TryWrite(SymRefreshReq, false, out _);
                    bool confirmedReleased = _transport.TryRead<bool>(SymRefreshReq, out bool r) && !r;
                    _refreshReleaseFailed = !releaseWritten || !confirmedReleased;
                }
            }

            if (_refreshReleaseFailed)
            {
                return false;
            }
            return refreshSucceeded;
        }
        finally
        {
            _asyncGate.Release();
        }
    }

    public GantryMasterEnableStatus ReadCurrentStatus()
    {
        if (!_transport.IsConnected)
        {
            return GantryMasterEnableStatus.InitialOffline;
        }

        // W-05: Coherent status read - require ALL reads to succeed; reject partial/failed reads
        bool snapValid = false;
        uint sSeq = 0;
        uint ackSeq = 0;
        ushort resCode = 0;
        ushort stateCode = 0;
        bool busy = false;
        bool m10 = false;
        bool m0 = false;
        bool[]? ovs = null;
        bool[]? outs = null;
        bool permit = false;
        bool idle = false;
        uint commErr = 0;

        bool ok = _transport.TryRead<bool>(SymSnapshotValid, out snapValid)
            && _transport.TryRead<uint>(SymSnapshotSeq, out sSeq)
            && _transport.TryRead<uint>(SymAckSeq, out ackSeq)
            && _transport.TryRead<ushort>(SymResult, out resCode)
            && _transport.TryRead<ushort>(SymState, out stateCode)
            && _transport.TryRead<bool>(SymBusy, out busy)
            && _transport.TryRead<bool>(SymM10Echo, out m10)
            && _transport.TryRead<bool>(SymMasterOnEcho, out m0)
            && _transport.TryRead<bool[]>(SymAxisOverrideEcho, out ovs)
            && _transport.TryRead<bool[]>(SymOutputEcho, out outs)
            && _transport.TryRead<bool>(SymPermit, out permit)
            && _transport.TryRead<bool>(SymIdleVerified, out idle)
            && _transport.TryRead<uint>(SymCommErrorId, out commErr);

        if (!ok || !snapValid || ovs == null || ovs.Length < 3 || outs == null || outs.Length < 3)
        {
            return GantryMasterEnableStatus.InitialOffline;
        }

        return new GantryMasterEnableStatus(
            SnapshotValid: snapValid,
            SnapshotSeq: sSeq,
            LastAckSeq: ackSeq,
            CommandResult: (ServoCommandResult)resCode,
            EvaluatedState: (ServoEvaluatedState)stateCode,
            Busy: busy,
            M10Echo: m10,
            MasterOnEcho: m0,
            AxisOverrideEcho: ovs,
            OutputEcho: outs,
            Permit: permit,
            IdleVerified: idle,
            CommErrorId: commErr);
    }

    public static string DescribeResult(ServoCommandResult result) => result switch
    {
        ServoCommandResult.AcceptedAck => "ACCEPTED",
        ServoCommandResult.RejectedSequence => "INVALID_SEQUENCE (0 or replayed)",
        ServoCommandResult.RejectedUncommissioned => "UNCOMMISSIONED (Gate closed)",
        ServoCommandResult.RejectedHeartbeatStale => "HEARTBEAT_STALE",
        ServoCommandResult.RejectedMotionBusy => "MOTION_BUSY (Gantry in motion)",
        ServoCommandResult.RejectedEstopOrStop => "STOP_OR_ESTOP_ACTIVE",
        ServoCommandResult.RejectedIdleUnverified => "MOTION_IDLE_UNVERIFIED",
        ServoCommandResult.RejectedPlcQOffline => "PLC_Q_OFFLINE",
        ServoCommandResult.ErrorCommTimeout => "COMM_TIMEOUT",
        ServoCommandResult.ErrorReadbackMismatch => "READBACK_MISMATCH",
        ServoCommandResult.RejectedOffline => "OFFLINE_INHIBITED",
        _ => "UNKNOWN_RESULT"
    };
}
