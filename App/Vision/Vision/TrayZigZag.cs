using System;

namespace PlateVision50.Vision;

public enum TraySlotState
{
    Free = 0,
    Reserved = 1,
    Occupied = 2,
}

public readonly record struct TraySlot(
    int Index,
    int Row,
    int Column,
    double PlaceXmm,
    double PlaceYmm,
    double PlaceThetaDeg);

public sealed record TrayLayout(
    int Rows,
    int Columns,
    double OriginXmm,
    double OriginYmm,
    double PitchXmm,
    double PitchYmm,
    double AngleDeg)
{
    public const int MaxDimension = 64;
    public const int MaxCapacity = 1024;
    public const double MaxAbsAngleDeg = 0.0;

    public int Capacity => Rows * Columns;

    public static bool TryCreate(
        int rows,
        int columns,
        double originXmm,
        double originYmm,
        double pitchXmm,
        double pitchYmm,
        double angleDeg,
        out TrayLayout? layout,
        out string error)
    {
        layout = null;
        error = string.Empty;

        if (rows < 1 || rows > MaxDimension)
        {
            error = $"rows must be 1..{MaxDimension}; got {rows}.";
            return false;
        }
        if (columns < 1 || columns > MaxDimension)
        {
            error = $"columns must be 1..{MaxDimension}; got {columns}.";
            return false;
        }
        if ((long)rows * columns > MaxCapacity)
        {
            error = $"capacity must not exceed {MaxCapacity}; got {rows}x{columns}.";
            return false;
        }
        if (!double.IsFinite(originXmm))
        {
            error = "originX must be finite.";
            return false;
        }
        if (!double.IsFinite(originYmm))
        {
            error = "originY must be finite.";
            return false;
        }
        if (!double.IsFinite(pitchXmm) || pitchXmm <= 0)
        {
            error = $"pitchX must be finite and positive; got {pitchXmm}.";
            return false;
        }
        if (!double.IsFinite(pitchYmm) || pitchYmm <= 0)
        {
            error = $"pitchY must be finite and positive; got {pitchYmm}.";
            return false;
        }
        if (!double.IsFinite(angleDeg) || angleDeg != 0.0)
        {
            error = $"angle must be exactly 0 degrees; got {angleDeg}.";
            return false;
        }

        double maxX = originXmm + (columns - 1) * pitchXmm;
        double maxY = originYmm + (rows - 1) * pitchYmm;
        if (!double.IsFinite(maxX) || !double.IsFinite(maxY))
        {
            error = "slot coordinates must be finite.";
            return false;
        }

        layout = new TrayLayout(rows, columns, originXmm, originYmm, pitchXmm, pitchYmm, angleDeg);
        return true;
    }

    public bool TrySlotAt(int index, out TraySlot slot)
    {
        if (index < 0 || index >= Capacity)
        {
            slot = default;
            return false;
        }

        int row = index / Columns;
        int offset = index % Columns;
        int column = (row & 1) == 0 ? offset : Columns - 1 - offset;
        slot = new TraySlot(
            index,
            row,
            column,
            OriginXmm + column * PitchXmm,
            OriginYmm + row * PitchYmm,
            AngleDeg);
        return true;
    }
}

public sealed class ZigZagTrayAllocator
{
    private readonly TraySlotState[] _states;

    public ZigZagTrayAllocator(TrayLayout layout)
    {
        Layout = layout ?? throw new ArgumentNullException(nameof(layout));
        _states = new TraySlotState[Layout.Capacity];
    }

    public TrayLayout Layout { get; }

    public int Capacity => Layout.Capacity;

    public int ResetEpoch { get; private set; } = 1;

    public int ReservedCount { get; private set; }

    public int OccupiedCount { get; private set; }

    public TraySlotState StateAt(int index)
    {
        if (index < 0 || index >= _states.Length)
        {
            throw new ArgumentOutOfRangeException(nameof(index));
        }
        return _states[index];
    }

    public bool TryReserve(out TraySlot slot)
    {
        for (int index = 0; index < _states.Length; index++)
        {
            if (_states[index] != TraySlotState.Free)
            {
                continue;
            }
            if (!Layout.TrySlotAt(index, out slot))
            {
                throw new InvalidOperationException("Tray index is outside the layout capacity.");
            }
            _states[index] = TraySlotState.Reserved;
            ReservedCount++;
            return true;
        }

        slot = default;
        return false;
    }

    public bool ConfirmPlaced(int index)
    {
        if (index < 0 || index >= _states.Length || _states[index] != TraySlotState.Reserved)
        {
            return false;
        }
        _states[index] = TraySlotState.Occupied;
        ReservedCount--;
        OccupiedCount++;
        return true;
    }

    public bool Release(int index)
    {
        if (index < 0 || index >= _states.Length || _states[index] != TraySlotState.Reserved)
        {
            return false;
        }
        _states[index] = TraySlotState.Free;
        ReservedCount--;
        return true;
    }

    public bool TryReset(bool conveyorIdle, bool pickIdle, out string reason)
    {
        if (!conveyorIdle)
        {
            reason = "conveyor not idle";
            return false;
        }
        if (!pickIdle)
        {
            reason = "pick not idle";
            return false;
        }
        if (ResetEpoch >= PickContract.MaxEpoch)
        {
            reason = "reset epoch exhausted";
            return false;
        }
        if (ReservedCount != 0)
        {
            reason = "job in flight";
            return false;
        }

        Array.Clear(_states, 0, _states.Length);
        ReservedCount = 0;
        OccupiedCount = 0;
        ResetEpoch++;
        reason = string.Empty;
        return true;
    }

    internal bool TryResetTo(bool conveyorIdle, bool pickIdle, int epoch, out string reason)
    {
        if (epoch < 1 || epoch > PickContract.MaxEpoch)
        {
            reason = "epoch out of range";
            return false;
        }
        if (!conveyorIdle)
        {
            reason = "conveyor not idle";
            return false;
        }
        if (!pickIdle)
        {
            reason = "pick not idle";
            return false;
        }
        if (ReservedCount != 0)
        {
            reason = "job in flight";
            return false;
        }
        Array.Clear(_states, 0, _states.Length);
        ReservedCount = 0;
        OccupiedCount = 0;
        ResetEpoch = epoch;
        reason = string.Empty;
        return true;
    }
}
