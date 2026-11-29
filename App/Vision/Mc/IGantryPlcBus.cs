namespace PlateVision50.Mc;

/// <summary>
/// Minimal synchronous PLC bus used by the Gantry MC integration.
/// Implementations may throw on transport failure; callers must fail closed.
/// </summary>
public interface IGantryPlcBus
{
    ushort[] ReadWords(ushort headDevice, int count);
    bool[] ReadBits(ushort headDevice, int count);
    void WriteWords(ushort headDevice, ushort[] words);
    void WriteBits(ushort headDevice, bool[] bits);
}
