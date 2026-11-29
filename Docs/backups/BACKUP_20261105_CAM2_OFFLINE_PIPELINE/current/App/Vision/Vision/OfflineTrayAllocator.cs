using System;
using System.Collections.Generic;
using System.Linq;

namespace PlateVision50.Vision;

public sealed record TrayWorkspaceBounds(
    double MinX_mm,
    double MaxX_mm,
    double MinY_mm,
    double MaxY_mm)
{
    public bool IsValid =>
        double.IsFinite(MinX_mm) && double.IsFinite(MaxX_mm) &&
        double.IsFinite(MinY_mm) && double.IsFinite(MaxY_mm) &&
        MinX_mm < MaxX_mm && MinY_mm < MaxY_mm;

    public bool Contains(double x, double y) =>
        IsValid &&
        double.IsFinite(x) && double.IsFinite(y) &&
        x >= MinX_mm && x <= MaxX_mm &&
        y >= MinY_mm && y <= MaxY_mm;
}

public sealed record TrayLayoutConfig
{
    public int Rows { get; }
    public int Columns { get; }
    public double PitchX_mm { get; }
    public double PitchY_mm { get; }
    public double OriginX_mm { get; }
    public double OriginY_mm { get; }
    public double TrayAngleDeg { get; }
    public TrayWorkspaceBounds Workspace { get; }

    // Explicit constructor - NO default parameters, NO default 3x4 layout
    public TrayLayoutConfig(
        int rows,
        int columns,
        double pitchX_mm,
        double pitchY_mm,
        double originX_mm,
        double originY_mm,
        double trayAngleDeg,
        TrayWorkspaceBounds workspace)
    {
        if (rows <= 0)
            throw new ArgumentException("Rows must be strictly positive (> 0)", nameof(rows));
        if (columns <= 0)
            throw new ArgumentException("Columns must be strictly positive (> 0)", nameof(columns));
        if (!double.IsFinite(pitchX_mm) || pitchX_mm <= 0)
            throw new ArgumentException("PitchX_mm must be finite and positive (> 0)", nameof(pitchX_mm));
        if (!double.IsFinite(pitchY_mm) || pitchY_mm <= 0)
            throw new ArgumentException("PitchY_mm must be finite and positive (> 0)", nameof(pitchY_mm));
        if (!double.IsFinite(originX_mm))
            throw new ArgumentException("OriginX_mm must be finite", nameof(originX_mm));
        if (!double.IsFinite(originY_mm))
            throw new ArgumentException("OriginY_mm must be finite", nameof(originY_mm));
        if (!double.IsFinite(trayAngleDeg))
            throw new ArgumentException("TrayAngleDeg must be finite", nameof(trayAngleDeg));
        if (workspace == null)
            throw new ArgumentNullException(nameof(workspace), "Workspace bounds required");
        if (!workspace.IsValid)
            throw new ArgumentException("Workspace bounds must be finite with Min < Max", nameof(workspace));

        Rows = rows;
        Columns = columns;
        PitchX_mm = pitchX_mm;
        PitchY_mm = pitchY_mm;
        OriginX_mm = originX_mm;
        OriginY_mm = originY_mm;
        TrayAngleDeg = trayAngleDeg;
        Workspace = workspace;

        // Verify every slot falls inside workspace bounds
        double rad = trayAngleDeg * Math.PI / 180.0;
        double cos = Math.Cos(rad);
        double sin = Math.Sin(rad);
        for (int r = 0; r < rows; r++)
        {
            for (int c = 0; c < columns; c++)
            {
                double lx = c * pitchX_mm;
                double ly = r * pitchY_mm;
                double sx = originX_mm + lx * cos - ly * sin;
                double sy = originY_mm + lx * sin + ly * cos;
                if (!workspace.Contains(sx, sy))
                {
                    throw new ArgumentOutOfRangeException(
                        $"Tray slot at (Row {r}, Col {c}) target ({sx:F1}, {sy:F1}) exceeds workspace bounds [{workspace.MinX_mm}..{workspace.MaxX_mm}, {workspace.MinY_mm}..{workspace.MaxY_mm}]");
                }
            }
        }
    }
}

public sealed record TraySlot(
    int Index, // 1-based (1..Rows*Columns)
    int Row,   // 0-based
    int Column,// 0-based
    double PlaceX_mm,
    double PlaceY_mm,
    double PlaceAngleDeg,
    bool Occupied,
    TrackedWorkpiecePose? Workpiece = null);

public sealed record TrayAllocationAuditRecord(
    DateTime TimestampUtc,
    string SourceTrackKey,
    int ProductId,
    double PickX_mm,
    double PickY_mm,
    double PickAngleDeg,
    int SlotIndex,
    int Row,
    int Column,
    double PlaceX_mm,
    double PlaceY_mm,
    double PlaceAngleDeg,
    string Status,
    string Details);

public sealed record TrayAllocationResult(
    bool Success,
    string Status,
    TraySlot? Slot,
    TrackedWorkpiecePose? Workpiece,
    int TotalCapacity,
    int OccupiedCount,
    DateTime TimestampUtc)
{
    public static TrayAllocationResult Failed(string reason, int capacity, int occupied) =>
        new(false, reason, null, null, capacity, occupied, DateTime.UtcNow);

    public static TrayAllocationResult Succeeded(TraySlot slot, TrackedWorkpiecePose workpiece, int capacity, int occupied) =>
        new(true, "ALLOCATED", slot, workpiece, capacity, occupied, DateTime.UtcNow);
}

public sealed class OfflineTrayAllocator
{
    private readonly TrayLayoutConfig _config;
    private readonly List<TraySlot> _slots = new();
    private readonly HashSet<string> _allocatedKeys = new(StringComparer.Ordinal);
    private readonly List<TrayAllocationAuditRecord> _auditTrail = new();

    public TrayLayoutConfig Config => _config;
    public int Capacity => _config.Rows * _config.Columns;
    public int OccupiedCount => _slots.Count(s => s.Occupied);
    public int RemainingCount => Capacity - OccupiedCount;
    public bool IsFull => OccupiedCount >= Capacity;
    public IReadOnlyList<TraySlot> Slots => _slots;
    public IReadOnlyList<TrayAllocationAuditRecord> AuditTrail => _auditTrail;

    public OfflineTrayAllocator(TrayLayoutConfig config)
    {
        _config = config ?? throw new ArgumentNullException(nameof(config));
        InitializeSlots();
    }

    private void InitializeSlots()
    {
        _slots.Clear();
        double rad = _config.TrayAngleDeg * Math.PI / 180.0;
        double cos = Math.Cos(rad);
        double sin = Math.Sin(rad);

        int idx = 1;
        for (int r = 0; r < _config.Rows; r++)
        {
            for (int c = 0; c < _config.Columns; c++)
            {
                double lx = c * _config.PitchX_mm;
                double ly = r * _config.PitchY_mm;
                double sx = _config.OriginX_mm + lx * cos - ly * sin;
                double sy = _config.OriginY_mm + lx * sin + ly * cos;
                _slots.Add(new TraySlot(idx++, r, c, sx, sy, _config.TrayAngleDeg, false, null));
            }
        }
    }

    public TrayAllocationResult Allocate(TrackedWorkpiecePose workpiece)
    {
        if (workpiece == null)
        {
            var res = TrayAllocationResult.Failed("REJECTED_NULL_WORKPIECE", Capacity, OccupiedCount);
            RecordAudit("NONE", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "REJECTED_NULL_WORKPIECE", "Null workpiece cannot be allocated");
            return res;
        }

        // Fail-closed on missing / non-finite coordinates
        if (!double.IsFinite(workpiece.CenterX_mm) || !double.IsFinite(workpiece.CenterY_mm) || !double.IsFinite(workpiece.Theta_deg))
        {
            var res = TrayAllocationResult.Failed("REJECTED_NONFINITE_POSE", Capacity, OccupiedCount);
            RecordAudit(workpiece.SourceTrackKey, workpiece.ProductId, workpiece.CenterX_mm, workpiece.CenterY_mm, workpiece.Theta_deg,
                0, 0, 0, 0, 0, 0, "REJECTED_NONFINITE_POSE", "Workpiece coordinates are non-finite");
            return res;
        }

        if (string.IsNullOrWhiteSpace(workpiece.SourceTrackKey))
        {
            var res = TrayAllocationResult.Failed("REJECTED_BLANK_KEY", Capacity, OccupiedCount);
            RecordAudit("BLANK", workpiece.ProductId, workpiece.CenterX_mm, workpiece.CenterY_mm, workpiece.Theta_deg,
                0, 0, 0, 0, 0, 0, "REJECTED_BLANK_KEY", "Workpiece source track key is empty");
            return res;
        }

        // Duplicate check
        if (_allocatedKeys.Contains(workpiece.SourceTrackKey))
        {
            var res = TrayAllocationResult.Failed($"REJECTED_DUPLICATE: {workpiece.SourceTrackKey} already allocated", Capacity, OccupiedCount);
            RecordAudit(workpiece.SourceTrackKey, workpiece.ProductId, workpiece.CenterX_mm, workpiece.CenterY_mm, workpiece.Theta_deg,
                0, 0, 0, 0, 0, 0, "REJECTED_DUPLICATE", $"Workpiece key '{workpiece.SourceTrackKey}' already exists in current tray");
            return res;
        }

        // Capacity check: DO NOT AUTO-ADVANCE!
        if (IsFull)
        {
            var res = TrayAllocationResult.Failed("REJECTED_TRAY_FULL: capacity reached; manual reset required (no auto-advance)", Capacity, OccupiedCount);
            RecordAudit(workpiece.SourceTrackKey, workpiece.ProductId, workpiece.CenterX_mm, workpiece.CenterY_mm, workpiece.Theta_deg,
                0, 0, 0, 0, 0, 0, "REJECTED_TRAY_FULL", "Tray is completely full; auto-advance is forbidden");
            return res;
        }

        // Find next empty slot
        int nextIndex = _slots.FindIndex(s => !s.Occupied);
        if (nextIndex < 0)
        {
            var res = TrayAllocationResult.Failed("REJECTED_NO_EMPTY_SLOT", Capacity, OccupiedCount);
            return res;
        }

        var emptySlot = _slots[nextIndex];
        double placeTheta = BeltCoordinates.NormalizeTheta(_config.TrayAngleDeg + workpiece.Theta_deg);

        var occupiedSlot = new TraySlot(
            emptySlot.Index,
            emptySlot.Row,
            emptySlot.Column,
            emptySlot.PlaceX_mm,
            emptySlot.PlaceY_mm,
            placeTheta,
            true,
            workpiece);

        _slots[nextIndex] = occupiedSlot;
        _allocatedKeys.Add(workpiece.SourceTrackKey);

        RecordAudit(workpiece.SourceTrackKey, workpiece.ProductId, workpiece.CenterX_mm, workpiece.CenterY_mm, workpiece.Theta_deg,
            occupiedSlot.Index, occupiedSlot.Row, occupiedSlot.Column, occupiedSlot.PlaceX_mm, occupiedSlot.PlaceY_mm, occupiedSlot.PlaceAngleDeg,
            "ALLOCATED", $"Allocated to Slot #{occupiedSlot.Index} (Row {occupiedSlot.Row}, Col {occupiedSlot.Column})");

        return TrayAllocationResult.Succeeded(occupiedSlot, workpiece, Capacity, OccupiedCount);
    }

    private void RecordAudit(
        string key, int productId, double px, double py, double ptheta,
        int slotIdx, int row, int col, double placeX, double placeY, double placeTheta,
        string status, string details)
    {
        _auditTrail.Add(new TrayAllocationAuditRecord(
            DateTime.UtcNow,
            key,
            productId,
            px, py, ptheta,
            slotIdx, row, col,
            placeX, placeY, placeTheta,
            status,
            details));
    }

    public void ResetTray()
    {
        _allocatedKeys.Clear();
        InitializeSlots();
        RecordAudit("SYSTEM", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "TRAY_RESET", "Tray reset explicitly commanded by operator");
    }
}
