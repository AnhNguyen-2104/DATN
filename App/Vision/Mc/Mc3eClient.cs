using System;
using System.Net.Sockets;
using System.Threading;

namespace PlateVision50.Mc;

/// <summary>
/// Minimal synchronous MELSEC MC protocol 3E binary client over TCP.
/// One transaction at a time is serialized behind a lock. Any transport,
/// timeout, framing or end-code failure closes the socket (fail closed):
/// the caller must call <see cref="Connect"/> again before reusing it.
/// </summary>
public sealed class Mc3eClient : IGantryPlcBus, IDisposable
{
    readonly string _host;
    readonly int _port;
    readonly int _timeoutMs;
    readonly object _gate = new();
    TcpClient? _tcp;

    public Mc3eClient(string host, int port = 5010, int timeoutMs = 1500)
    {
        if (string.IsNullOrWhiteSpace(host)) throw new ArgumentException("Host is required", nameof(host));
        if (port is <= 0 or > 65535) throw new ArgumentOutOfRangeException(nameof(port), port, "Port out of range");
        if (timeoutMs <= 0) throw new ArgumentOutOfRangeException(nameof(timeoutMs), timeoutMs, "Timeout must be positive");
        _host = host;
        _port = port;
        _timeoutMs = timeoutMs;
    }

    public bool IsConnected
    {
        get
        {
            lock (_gate)
                return _tcp is { Connected: true };
        }
    }

    public void Connect()
    {
        lock (_gate)
        {
            if (_tcp is { Connected: true }) return;
            CloseCore();

            var tcp = new TcpClient { NoDelay = true };
            try
            {
                var ar = tcp.BeginConnect(_host, _port, null, null);
                if (!ar.AsyncWaitHandle.WaitOne(_timeoutMs))
                {
                    tcp.Close();
                    throw new Mc3eException($"MC connect to {_host}:{_port} timed out after {_timeoutMs} ms");
                }
                tcp.EndConnect(ar);
                tcp.ReceiveTimeout = _timeoutMs;
                tcp.SendTimeout = _timeoutMs;
                _tcp = tcp;
            }
            catch (Mc3eException)
            {
                tcp.Close();
                throw;
            }
            catch (Exception ex)
            {
                tcp.Close();
                throw new Mc3eException($"MC connect to {_host}:{_port} failed: {ex.Message}", 0, ex);
            }
        }
    }

    public void Close()
    {
        lock (_gate)
            CloseCore();
    }

    public ushort[] ReadWords(ushort headDevice, int count)
    {
        var request = Mc3eProtocol.BuildReadRequest(headDevice, count, Mc3eProtocol.DeviceD, bit: false);
        var response = Transact(request);
        try
        {
            return Mc3eProtocol.DecodeWords(response.Data, count);
        }
        catch
        {
            Close();
            throw;
        }
    }

    public bool[] ReadBits(ushort headDevice, int count)
    {
        var request = Mc3eProtocol.BuildReadRequest(headDevice, count, Mc3eProtocol.DeviceM, bit: true);
        var response = Transact(request);
        try
        {
            return Mc3eProtocol.DecodeBits(response.Data, count);
        }
        catch
        {
            Close();
            throw;
        }
    }

    public void WriteWords(ushort headDevice, ushort[] words)
    {
        var request = Mc3eProtocol.BuildWriteWordsRequest(headDevice, words);
        Transact(request);
    }

    public void WriteBits(ushort headDevice, bool[] bits)
    {
        var request = Mc3eProtocol.BuildWriteBitsRequest(headDevice, bits);
        Transact(request);
    }

    (ushort EndCode, byte[] Data) Transact(byte[] request)
    {
        lock (_gate)
        {
            var tcp = _tcp;
            if (tcp is not { Connected: true })
                throw new Mc3eException("MC client is not connected");

            try
            {
                var stream = tcp.GetStream();
                stream.Write(request, 0, request.Length);

                var header = new byte[Mc3eProtocol.ResponseHeaderSize];
                ReadExact(stream, header, 0, header.Length);
                if (header[0] != 0xD0 || header[1] != 0x00)
                    throw new Mc3eException("MC response subheader is not D0 00 (desync)");

                int length = header[7] | (header[8] << 8);
                if (length < 2)
                    throw new Mc3eException($"MC response data length {length} is invalid");

                var frame = new byte[Mc3eProtocol.ResponseHeaderSize + length];
                Array.Copy(header, frame, header.Length);
                ReadExact(stream, frame, header.Length, length);

                var (endCode, data) = Mc3eProtocol.ParseResponse(frame);
                if (endCode != 0)
                    throw new Mc3eException($"MC end code 0x{endCode:X4}", endCode);
                return (endCode, data);
            }
            catch (Mc3eException)
            {
                CloseCore();
                throw;
            }
            catch (Exception ex)
            {
                CloseCore();
                throw new Mc3eException($"MC transport failure: {ex.Message}", 0, ex);
            }
        }
    }

    static void ReadExact(NetworkStream stream, byte[] buffer, int offset, int count)
    {
        while (count > 0)
        {
            int read = stream.Read(buffer, offset, count);
            if (read <= 0)
                throw new Mc3eException("MC connection closed while reading a response");
            offset += read;
            count -= read;
        }
    }

    void CloseCore()
    {
        var tcp = _tcp;
        _tcp = null;
        if (tcp is null) return;
        try
        {
            tcp.Close();
        }
        catch
        {
            // Fail closed: a failed close has no useful recovery path.
        }
    }

    public void Dispose()
    {
        Close();
    }
}
