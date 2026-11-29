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
    ushort QueueSlots,
    ushort QueueMirror,
    ushort QueueOverflow)
{
    public static GantryMcStatus Read(IGantryPlcBus bus)
    {
        if (bus is null) throw new ArgumentNullException(nameof(bus));

        var flags = bus.ReadBits(102, 4);     // M102,M103,M104,M105
        var done = bus.ReadBits(1001, 1);     // M1001 done pulse
        var queue = bus.ReadBits(141, 2);     // M141 full, M142 empty
        var x = bus.ReadWords(116, 2);        // D116-D117 X target
        var vertex = bus.ReadWords(118, 1);   // D118 current vertex
        var error = bus.ReadWords(120, 1);    // D120 software error code
        var step = bus.ReadWords(200, 1);     // D200 FSM step
        var mirror = bus.ReadWords(202, 1);   // D202 mirror
        var slots = bus.ReadWords(276, 1);    // D276 queued slots
        var overflow = bus.ReadWords(277, 1); // D277 overflow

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
            slots[0],
            mirror[0],
            overflow[0]);
    }
}
