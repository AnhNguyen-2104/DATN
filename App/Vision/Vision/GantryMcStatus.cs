using System;
using PlateVision50.Mc;

namespace PlateVision50.Vision;

/// <summary>
/// Read-only snapshot of the Gantry PLC diagnostic area.
/// Any transport/protocol failure throws; the UI must show NOT CONNECTED.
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
    ushort FsmStep)
{
    public static GantryMcStatus Read(IGantryPlcBus bus)
    {
        if (bus is null) throw new ArgumentNullException(nameof(bus));

        var flags = bus.ReadBits(102, 4); // M102,M103,M104,M105
        var done = bus.ReadBits(1001, 1);
        var x = bus.ReadWords(116, 2);    // D116-D117 X target
        var vertex = bus.ReadWords(118, 1); // D118 current vertex
        var error = bus.ReadWords(120, 1);  // D120 software error code
        var step = bus.ReadWords(200, 1);   // D200 FSM step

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
            step[0]);
    }
}
