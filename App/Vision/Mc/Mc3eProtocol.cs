using System;

namespace PlateVision50.Mc;

/// <summary>
/// QnA 3E binary (TCP) frame builder/parser for the MELSEC MC protocol.
/// All multi-byte fields are little endian. This class only does byte
/// translation; no socket access and no PLC-specific knowledge beyond the
/// device codes declared here.
/// </summary>
public static class Mc3eProtocol
{
    public const byte DeviceD = 0xA8;
    public const byte DeviceM = 0x90;

    public const ushort SubheaderRead = 0x0050;
    public const ushort SubheaderWrite = 0x0054;
    public const ushort SubheaderResponse = 0xD000;

    public const ushort CommandRead = 0x0401;
    public const ushort CommandWrite = 0x1401;

    public const ushort SubcommandWord = 0x0000;
    public const ushort SubcommandBit = 0x0001;

    /// <summary>Fixed header size before the response data length field.</summary>
    public const int ResponseHeaderSize = 9;

    public static byte[] BuildReadRequest(ushort headDevice, int count, byte deviceCode, bool bit)
    {
        ValidateCount(count);
        ushort sub = bit ? SubcommandBit : SubcommandWord;
        return BuildFrame(SubheaderRead, CommandRead, sub, headDevice, deviceCode, count, ReadOnlySpan<byte>.Empty);
    }

    public static byte[] BuildWriteWordsRequest(ushort headDevice, ushort[] words)
    {
        if (words is null) throw new ArgumentNullException(nameof(words));
        if (words.Length == 0) throw new ArgumentException("At least one word is required", nameof(words));
        var data = new byte[words.Length * 2];
        for (int i = 0; i < words.Length; i++)
        {
            data[i * 2] = (byte)words[i];
            data[i * 2 + 1] = (byte)(words[i] >> 8);
        }
        return BuildFrame(SubheaderWrite, CommandWrite, SubcommandWord, headDevice, DeviceD, words.Length, data);
    }

    public static byte[] BuildWriteBitsRequest(ushort headDevice, bool[] bits)
    {
        if (bits is null) throw new ArgumentNullException(nameof(bits));
        if (bits.Length == 0) throw new ArgumentException("At least one bit is required", nameof(bits));
        var data = new byte[(bits.Length + 1) / 2];
        for (int i = 0; i < bits.Length; i++)
        {
            if (!bits[i]) continue;
            data[i / 2] |= (byte)(i % 2 == 0 ? 0x10 : 0x01);
        }
        return BuildFrame(SubheaderWrite, CommandWrite, SubcommandBit, headDevice, DeviceM, bits.Length, data);
    }

    public static (ushort EndCode, byte[] Data) ParseResponse(byte[] frame)
    {
        if (frame is null) throw new ArgumentNullException(nameof(frame));
        if (frame.Length < ResponseHeaderSize + 2)
            throw new Mc3eException($"MC response too short ({frame.Length} bytes)");
        if (frame[0] != 0xD0 || frame[1] != 0x00)
            throw new Mc3eException("MC response subheader is not D0 00 (desync)");
        int length = frame[7] | (frame[8] << 8);
        if (length < 2)
            throw new Mc3eException($"MC response data length {length} is invalid");
        if (frame.Length != ResponseHeaderSize + length)
            throw new Mc3eException($"MC response length mismatch: field {length}, frame {frame.Length}");

        ushort endCode = (ushort)(frame[9] | (frame[10] << 8));
        var data = new byte[length - 2];
        Array.Copy(frame, ResponseHeaderSize + 2, data, 0, data.Length);
        return (endCode, data);
    }

    public static ushort[] DecodeWords(byte[] data, int count)
    {
        ValidateCount(count);
        if (data is null) throw new ArgumentNullException(nameof(data));
        if (data.Length < count * 2)
            throw new Mc3eException($"MC word data too short: need {count * 2}, got {data.Length}");
        var words = new ushort[count];
        for (int i = 0; i < count; i++)
            words[i] = (ushort)(data[i * 2] | (data[i * 2 + 1] << 8));
        return words;
    }

    public static bool[] DecodeBits(byte[] data, int count)
    {
        ValidateCount(count);
        if (data is null) throw new ArgumentNullException(nameof(data));
        int needed = (count + 1) / 2;
        if (data.Length < needed)
            throw new Mc3eException($"MC bit data too short: need {needed}, got {data.Length}");
        var bits = new bool[count];
        for (int i = 0; i < count; i++)
        {
            int shift = i % 2 == 0 ? 4 : 0;
            bits[i] = ((data[i / 2] >> shift) & 0x01) != 0;
        }
        return bits;
    }

    static byte[] BuildFrame(ushort subheader, ushort command, ushort subcommand,
        ushort headDevice, byte deviceCode, int points, ReadOnlySpan<byte> data)
    {
        int length = 12 + data.Length;
        var frame = new byte[ResponseHeaderSize + length];

        frame[0] = (byte)subheader;
        frame[1] = (byte)(subheader >> 8);
        frame[2] = 0x00; // network
        frame[3] = 0xFF; // PC
        frame[4] = 0xFF; // destination module I/O low
        frame[5] = 0x03; // destination module I/O high (0x03FF)
        frame[6] = 0x00; // multidrop
        frame[7] = (byte)length;
        frame[8] = (byte)(length >> 8);
        frame[9] = 0x10; // CPU timer low (0x0010)
        frame[10] = 0x00;
        frame[11] = (byte)command;
        frame[12] = (byte)(command >> 8);
        frame[13] = (byte)subcommand;
        frame[14] = (byte)(subcommand >> 8);
        frame[15] = (byte)headDevice;
        frame[16] = (byte)(headDevice >> 8);
        frame[17] = 0x00;
        frame[18] = deviceCode;
        frame[19] = (byte)points;
        frame[20] = (byte)(points >> 8);
        data.CopyTo(frame.AsSpan(21));
        return frame;
    }

    static void ValidateCount(int count)
    {
        if (count <= 0) throw new ArgumentOutOfRangeException(nameof(count), count, "Count must be positive");
        if (count > ushort.MaxValue) throw new ArgumentOutOfRangeException(nameof(count), count, "Count exceeds 65535");
    }
}

public sealed class Mc3eException : Exception
{
    public ushort EndCode { get; }

    public Mc3eException(string message) : base(message)
    {
    }

    public Mc3eException(string message, ushort endCode) : base(message)
    {
        EndCode = endCode;
    }

    public Mc3eException(string message, ushort endCode, Exception? inner) : base(message, inner)
    {
        EndCode = endCode;
    }
}
