using System;
using PlateVision50.Mc;

namespace PlateVision50.Vision;

/// <summary>
/// Read-only snapshot of the Gantry PLC diagnostic and queue area.
/// Writes nothing. Any transport/protocol failure throws; the UI must show
/// NOT CONNECTED rather than stale or guessed values.
/// </summary>
public sealed record GantryMcStatus(
    bool Busy,
    bool AtPosition,
    bool Error,
    bool Done,
    bool ResetPulse,
    int XTarget01Um,
    int Vertex,
    ushort ErrorCode,
    ushort FsmStep,
    bool QueueFull,
    bool QueueEmpty,
    bool EnqueueRejected,
    ushort QueueSlots,
    ushort QueueMirror,
    ushort QueueOverflow,
    int JobSpeedApproach01MmMin,
    int JobZDown01Um,
    int JobZSafe01Um)
{
    public static GantryMcStatus Read(IGantryPlcBus bus)
    {
        if (bus is null) throw new ArgumentNullException(nameof(bus));

        var flags = bus.ReadBits(GantryContract.BusyBit, 4);          // M102..M105
        var done = bus.ReadBits(GantryContract.DoneBit, 1);           // M1001
        var queue = bus.ReadBits(GantryContract.QueueFullBit, 2);     // M141, M142
        var rejected = bus.ReadBits(GantryContract.EnqueueRejectedBit, 1); // M146
        var x = bus.ReadWords(116, 2);                                // D116-D117 X target
        var vertex = bus.ReadWords(118, 1);                           // D118 vertex
        var error = bus.ReadWords(GantryContract.ErrorCodeWord, 1);   // D120 error
        var step = bus.ReadWords(200, 1);                             // D200 FSM step
        var mirror = bus.ReadWords(GantryContract.QueueMirrorWord, 1);// D202
        var slots = bus.ReadWords(GantryContract.QueueSlotsWord, 1);  // D276
        var overflow = bus.ReadWords(GantryContract.OverflowWord, 1); // D277
        var job = bus.ReadWords(GantryContract.JobSpeedWord, 6);      // D290..D295

        int xTarget = x[0] | (x[1] << 16);
        return new GantryMcStatus(
            flags[0],
            flags[1],
            flags[2],
            done[0],
            flags[3],
            xTarget,
            vertex[0],
            error[0],
            step[0],
            queue[0],
            queue[1],
            rejected[0],
            slots[0],
            mirror[0],
            overflow[0],
            job[0] | (job[1] << 16),
            job[2] | (job[3] << 16),
            job[4] | (job[5] << 16));
    }
}
