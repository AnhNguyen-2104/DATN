using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using PlateVision50.Mc;

namespace PlateVision50.Tests;

/// <summary>
/// Offline byte-exact tests for the MC 3E binary client. No PLC and no camera
/// are touched: every socket test uses an in-process loopback TcpListener.
/// </summary>
public static class Mc3eTests
{
    public static (int Passed, int Failed) RunAll()
    {
        int passed = 0, failed = 0;

        void Run(string name, Action test)
        {
            try
            {
                test();
                passed++;
            }
            catch (Exception ex)
            {
                failed++;
                Console.Error.WriteLine($"FAIL {name}: {ex.GetType().Name}: {ex.Message}");
            }
        }

        Run("ReadWords(D100,3) request bytes", ReadWordsRequest);
        Run("WriteWords(D100,[1,2,3]) request bytes", WriteWordsRequest);
        Run("WriteBits(M1000,[true]) request bytes", WriteBitsRequest);
        Run("ReadBits(M1001,1) request and response parse", ReadBitsRequestAndParse);
        Run("Loopback ReadWords/ReadBits/WriteWords/WriteBits", LoopbackRoundTrip);
        Run("End code 0xC059 throws Mc3eException", EndCodeThrows);
        Run("No-response timeout throws and disconnects", TimeoutThrows);

        return (passed, failed);
    }

    static void ReadWordsRequest()
    {
        var expected = Hex("50 00 00 FF FF 03 00 0C 00 10 00 01 04 00 00 64 00 00 A8 03 00");
        var actual = Mc3eProtocol.BuildReadRequest(100, 3, Mc3eProtocol.DeviceD, bit: false);
        AssertBytes(expected, actual, "ReadWords request");
    }

    static void WriteWordsRequest()
    {
        var expected = Hex(
            "54 00 00 FF FF 03 00 12 00 10 00 01 14 00 00 64 00 00 A8 03 00 01 00 02 00 03 00");
        var actual = Mc3eProtocol.BuildWriteWordsRequest(100, new ushort[] { 0x0001, 0x0002, 0x0003 });
        AssertBytes(expected, actual, "WriteWords request");
    }

    static void WriteBitsRequest()
    {
        var expected = Hex(
            "54 00 00 FF FF 03 00 0D 00 10 00 01 14 01 00 E8 03 00 90 01 00 10");
        var actual = Mc3eProtocol.BuildWriteBitsRequest(1000, new[] { true });
        AssertBytes(expected, actual, "WriteBits request");
    }

    static void ReadBitsRequestAndParse()
    {
        var expected = Hex(
            "50 00 00 FF FF 03 00 0C 00 10 00 01 04 01 00 E9 03 00 90 01 00");
        var actual = Mc3eProtocol.BuildReadRequest(1001, 1, Mc3eProtocol.DeviceM, bit: true);
        AssertBytes(expected, actual, "ReadBits request");

        var response = Hex("D0 00 00 FF FF 03 00 03 00 00 00 10");
        var (endCode, data) = Mc3eProtocol.ParseResponse(response);
        Assert(endCode == 0, $"EndCode was 0x{endCode:X4}");
        var bits = Mc3eProtocol.DecodeBits(data, 1);
        Assert(bits.Length == 1 && bits[0], "Decoded bit was not true");

        var twoBits = Mc3eProtocol.DecodeBits(new byte[] { 0x10 }, 1);
        Assert(twoBits[0], "High nibble should be point 0");
    }

    static void LoopbackRoundTrip()
    {
        var requests = new List<byte[]>
        {
            Hex("50 00 00 FF FF 03 00 0C 00 10 00 01 04 00 00 64 00 00 A8 03 00"),
            Hex("50 00 00 FF FF 03 00 0C 00 10 00 01 04 01 00 E9 03 00 90 01 00"),
            Hex("54 00 00 FF FF 03 00 12 00 10 00 01 14 00 00 64 00 00 A8 03 00 01 00 02 00 03 00"),
            Hex("54 00 00 FF FF 03 00 0D 00 10 00 01 14 01 00 E8 03 00 90 01 00 10"),
        };
        var replies = new List<byte[]>
        {
            Hex("D0 00 00 FF FF 03 00 08 00 00 00 34 12 78 56 BC 9A"),
            Hex("D0 00 00 FF FF 03 00 03 00 00 00 10"),
            Hex("D0 00 00 FF FF 03 00 02 00 00 00"),
            Hex("D0 00 00 FF FF 03 00 02 00 00 00"),
        };

        var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        int port = ((IPEndPoint)listener.LocalEndpoint).Port;
        string? serverError = null;

        var server = new Thread(() =>
        {
            try
            {
                using var conn = listener.AcceptTcpClient();
                var stream = conn.GetStream();
                for (int i = 0; i < requests.Count; i++)
                {
                    var frame = ReadFrame(stream);
                    if (!frame.SequenceEqual(requests[i]))
                        throw new Exception($"request {i} mismatch: {Convert.ToHexString(frame)}");
                    stream.Write(replies[i], 0, replies[i].Length);
                    stream.Flush();
                }
            }
            catch (Exception ex)
            {
                serverError = ex.Message;
            }
        })
        { IsBackground = true };
        server.Start();

        try
        {
            using var client = new Mc3eClient("127.0.0.1", port, 3000);
            client.Connect();
            Assert(client.IsConnected, "client should be connected");

            var words = client.ReadWords(100, 3);
            Assert(words.SequenceEqual(new ushort[] { 0x1234, 0x5678, 0x9ABC }), "ReadWords values");

            var bits = client.ReadBits(1001, 1);
            Assert(bits.Length == 1 && bits[0], "ReadBits value");

            client.WriteWords(100, new ushort[] { 1, 2, 3 });
            client.WriteBits(1000, new[] { true });

            server.Join(5000);
            Assert(serverError is null, $"server error: {serverError}");
        }
        finally
        {
            listener.Stop();
        }
    }

    static void EndCodeThrows()
    {
        var request = Hex("50 00 00 FF FF 03 00 0C 00 10 00 01 04 00 00 64 00 00 A8 03 00");
        var reply = Hex("D0 00 00 FF FF 03 00 02 00 59 C0");

        var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        int port = ((IPEndPoint)listener.LocalEndpoint).Port;

        var server = new Thread(() =>
        {
            try
            {
                using var conn = listener.AcceptTcpClient();
                var stream = conn.GetStream();
                _ = ReadFrame(stream);
                stream.Write(reply, 0, reply.Length);
                stream.Flush();
            }
            catch
            {
                // The client may close first on failure; nothing to do.
            }
        })
        { IsBackground = true };
        server.Start();

        try
        {
            using var client = new Mc3eClient("127.0.0.1", port, 3000);
            client.Connect();
            var ex = Catch<Mc3eException>(() => client.ReadWords(100, 3));
            Assert(ex is not null, "expected Mc3eException");
            Assert(ex!.EndCode == 0xC059, $"EndCode was 0x{ex.EndCode:X4}");
            Assert(!client.IsConnected, "client should disconnect after end code");
            server.Join(3000);
        }
        finally
        {
            listener.Stop();
        }
    }

    static void TimeoutThrows()
    {
        var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        int port = ((IPEndPoint)listener.LocalEndpoint).Port;
        using var release = new ManualResetEventSlim(false);

        var server = new Thread(() =>
        {
            try
            {
                using var conn = listener.AcceptTcpClient();
                release.Wait(5000);
            }
            catch
            {
                // Listener stop / client reset is expected.
            }
        })
        { IsBackground = true };
        server.Start();

        try
        {
            using var client = new Mc3eClient("127.0.0.1", port, 250);
            client.Connect();
            var ex = Catch<Mc3eException>(() => client.ReadWords(100, 3));
            Assert(ex is not null, "expected Mc3eException on timeout");
            Assert(!client.IsConnected, "client should disconnect after timeout");
        }
        finally
        {
            release.Set();
            listener.Stop();
            server.Join(3000);
        }
    }

    static byte[] ReadFrame(NetworkStream stream)
    {
        var header = new byte[9];
        ReadExact(stream, header, 0, header.Length);
        int length = header[7] | (header[8] << 8);
        var frame = new byte[header.Length + length];
        Array.Copy(header, frame, header.Length);
        ReadExact(stream, frame, header.Length, length);
        return frame;
    }

    static void ReadExact(NetworkStream stream, byte[] buffer, int offset, int count)
    {
        while (count > 0)
        {
            int read = stream.Read(buffer, offset, count);
            if (read <= 0) throw new Exception("stream closed");
            offset += read;
            count -= read;
        }
    }

    static T? Catch<T>(Action action) where T : Exception
    {
        try
        {
            action();
            return null;
        }
        catch (T ex)
        {
            return ex;
        }
    }

    static void Assert(bool condition, string message)
    {
        if (!condition) throw new Exception(message);
    }

    static void AssertBytes(byte[] expected, byte[] actual, string what)
    {
        if (expected.SequenceEqual(actual)) return;
        throw new Exception($"{what}: expected {Convert.ToHexString(expected)} but got {Convert.ToHexString(actual)}");
    }

    static byte[] Hex(string text) =>
        text.Split(' ', StringSplitOptions.RemoveEmptyEntries).Select(b => Convert.ToByte(b, 16)).ToArray();
}
