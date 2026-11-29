namespace PlateVision50.Vision;

/// <summary>
/// Address map for the Gantry PLC pose queue (agreed with bot/gantry @ 6235149).
/// Named constants only: no magic device numbers in the sink or UI.
/// </summary>
public static class GantryContract
{
    // Per-product pose block written by WPF before the enqueue pulse.
    public const ushort PoseWordHead = 100;   // D100..D105
    public const int PoseWordCount = 6;

    // Global process limits; written only when they differ from the PLC.
    public const ushort GlobalWordHead = 106; // D106..D111
    public const int GlobalWordCount = 6;

    // PLC-owned queue slots: slot i = D210 + 8i (WPF never writes these).
    public const ushort SlotBase = 210;
    public const int SlotStride = 8;
    public const int SlotCount = 8;
    public const int SlotOffsetXc = 0;       // DINT 0.1 um
    public const int SlotOffsetYc = 2;       // DINT 0.1 um
    public const int SlotOffsetTheta = 4;    // INT 0.01 deg
    public const int SlotOffsetState = 5;    // INT
    public const int SlotOffsetCount = 6;    // DINT CountAtEnqueue

    public const ushort StartPulseBit = 1000;    // M1000 enqueue pulse
    public const ushort DoneBit = 1001;          // M1001 one job done (pulse)
    public const ushort BusyBit = 102;           // M102 running
    public const ushort AtPositionBit = 103;     // M103 at position
    public const ushort ErrorBit = 104;          // M104 error
    public const ushort ResetBit = 105;          // M105 software reset
    public const ushort QueueFullBit = 141;      // M141 queue full
    public const ushort QueueEmptyBit = 142;     // M142 queue empty
    public const ushort EnqueuePulseBit = 143;   // M143 enqueue pulse (1 scan)
    public const ushort EnqueueRejectedBit = 146;// M146 enqueue rejected

    public const ushort QueueSlotsWord = 276;    // D276 queued slots (0..8)
    public const ushort QueueMirrorWord = 202;   // D202 enqueue mirror/counter
    public const ushort OverflowWord = 277;      // D277 rejected/overflow count
    public const ushort ErrorCodeWord = 120;     // D120 software error code

    // Per-slot process table: slot i = speed at 340+2i, Z_Down at 356+2i, Z_Safe at 372+2i.
    public const ushort SlotSpeedBase = 340;  // D340..D355, DINT 0.01 mm/min
    public const ushort SlotZDownBase = 356;  // D356..D371, DINT 0.1 um
    public const ushort SlotZSafeBase = 372;  // D372..D387, DINT 0.1 um
    public const int ProcessSlotStride = 2;
    public const int ProcessSlotCount = 8;

    // Per-slot process ownership flags (PLC reads M160+i at enqueue).
    public const ushort SlotProcessFlagBase = 160;
    public const int SlotProcessFlagCount = 8;

    // Job process readback (PLC -> WPF): D290..D295.
    public const ushort JobSpeedWord = 290;
    public const ushort JobZDownWord = 292;
    public const ushort JobZSafeWord = 294;
}
