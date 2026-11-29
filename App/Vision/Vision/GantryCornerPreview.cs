using System;
using System.Collections.Generic;

namespace PlateVision50.Vision;

/// <summary>
/// Strictly validated inputs for pure 2D planar 4-corner Gantry preview.
/// Uses CCW Cartesian coordinate convention: +X right, +Y forward/up, +theta CCW.
/// Zero inference from camera pixels; explicit user inputs only.
/// </summary>
public sealed record GantryCornerInputs(
    double CenterX_mm,
    double CenterY_mm,
    double ThetaDeg,
    double PitchX_mm,
    double PitchY_mm,
    double WorkspaceMinX_mm,
    double WorkspaceMaxX_mm,
    double WorkspaceMinY_mm,
    double WorkspaceMaxY_mm);

/// <summary>
/// Single computed corner point in Gantry coordinate frame.
/// </summary>
public sealed record GantryCornerPoint(
    int Index,
    string Name,
    string Quad,
    double X_mm,
    double Y_mm,
    bool InBounds);

/// <summary>
/// Result of pure 4-corner preview calculation.
/// Completely isolated from TrackedWorkpiecePose, FIFO, TwinCAT, and motion commands.
/// </summary>
public sealed record GantryCornerPreviewResult(
    bool IsValid,
    string Status,
    IReadOnlyList<GantryCornerPoint> Corners,
    bool AllInBounds,
    double CalculatedPitchX_mm,
    double CalculatedPitchY_mm)
{
    public static GantryCornerPreviewResult Error(string message) =>
        new(false, message, Array.Empty<GantryCornerPoint>(), false, 0.0, 0.0);
}

/// <summary>
/// Pure mathematical calculator for 4-corner workpiece geometry in the Gantry workspace.
/// Zero PLC/ADS interaction; zero robot command generation.
/// </summary>
public static class GantryCornerCalculator
{
    public static GantryCornerPreviewResult Evaluate(GantryCornerInputs inputs)
    {
        if (inputs == null)
            return GantryCornerPreviewResult.Error("Inputs cannot be null.");

        // 1. Strict finite checks on every input parameter
        if (!double.IsFinite(inputs.CenterX_mm) || !double.IsFinite(inputs.CenterY_mm))
            return GantryCornerPreviewResult.Error("Center coordinates (X, Y) must be finite numbers.");

        if (!double.IsFinite(inputs.ThetaDeg))
            return GantryCornerPreviewResult.Error("Tilt angle theta must be a finite number.");

        if (!double.IsFinite(inputs.PitchX_mm) || inputs.PitchX_mm <= 0)
            return GantryCornerPreviewResult.Error("Pitch X must be a strictly positive finite number (> 0).");

        if (!double.IsFinite(inputs.PitchY_mm) || inputs.PitchY_mm <= 0)
            return GantryCornerPreviewResult.Error("Pitch Y must be a strictly positive finite number (> 0).");

        if (!double.IsFinite(inputs.WorkspaceMinX_mm) || !double.IsFinite(inputs.WorkspaceMaxX_mm) ||
            !double.IsFinite(inputs.WorkspaceMinY_mm) || !double.IsFinite(inputs.WorkspaceMaxY_mm))
        {
            return GantryCornerPreviewResult.Error("Workspace bounds must be finite numbers.");
        }

        if (inputs.WorkspaceMinX_mm >= inputs.WorkspaceMaxX_mm)
            return GantryCornerPreviewResult.Error("Workspace Min X must be strictly less than Max X.");

        if (inputs.WorkspaceMinY_mm >= inputs.WorkspaceMaxY_mm)
            return GantryCornerPreviewResult.Error("Workspace Min Y must be strictly less than Max Y.");

        // 2. Canonical local half-pitch offsets (local pre-rotation, no robot direction assumption)
        double hx = inputs.PitchX_mm / 2.0;
        double hy = inputs.PitchY_mm / 2.0;

        var localOffsets = new (int Index, string Name, string Quad, double Dx, double Dy)[]
        {
            (1, "P1", "Local Quad I (+X, +Y) [pre-rotation]",   +hx, +hy),
            (2, "P2", "Local Quad II (-X, +Y) [pre-rotation]",  -hx, +hy),
            (3, "P3", "Local Quad III (-X, -Y) [pre-rotation]", -hx, -hy),
            (4, "P4", "Local Quad IV (+X, -Y) [pre-rotation]",  +hx, -hy)
        };

        // 3. Planar rigid 2D rotation: CCW Cartesian
        // Normalize theta into [0, 360) first to prevent finite double overflow on theta * Math.PI
        double normTheta = inputs.ThetaDeg % 360.0;
        if (normTheta < 0) normTheta += 360.0;

        double rad = normTheta * Math.PI / 180.0;
        double cos = Math.Cos(rad);
        double sin = Math.Sin(rad);

        var corners = new List<GantryCornerPoint>(4);
        bool allInBounds = true;
        string? firstViolation = null;

        foreach (var (idx, name, quad, dx, dy) in localOffsets)
        {
            double rx = dx * cos - dy * sin;
            double ry = dx * sin + dy * cos;

            double px = inputs.CenterX_mm + rx;
            double py = inputs.CenterY_mm + ry;

            // Coordinate arithmetic overflow guard (e.g. huge CenterX + rx => Infinity)
            if (!double.IsFinite(px) || !double.IsFinite(py))
            {
                return GantryCornerPreviewResult.Error("Calculated corner coordinates resulted in arithmetic overflow.");
            }

            bool inBounds = px >= inputs.WorkspaceMinX_mm && px <= inputs.WorkspaceMaxX_mm &&
                            py >= inputs.WorkspaceMinY_mm && py <= inputs.WorkspaceMaxY_mm;

            if (!inBounds)
            {
                allInBounds = false;
                firstViolation ??= FormattableString.Invariant(
                    $"{name} ({px:F2}, {py:F2}) mm outside bounds [X: {inputs.WorkspaceMinX_mm:F1}..{inputs.WorkspaceMaxX_mm:F1}, Y: {inputs.WorkspaceMinY_mm:F1}..{inputs.WorkspaceMaxY_mm:F1}]");
            }

            corners.Add(new GantryCornerPoint(idx, name, quad, px, py, inBounds));
        }

        // 4. Calculated pitch roundtrip / arithmetic consistency check
        static double Dist(GantryCornerPoint a, GantryCornerPoint b) =>
            Math.Sqrt(Math.Pow(a.X_mm - b.X_mm, 2) + Math.Pow(a.Y_mm - b.Y_mm, 2));

        double calcPitchX = (Dist(corners[0], corners[1]) + Dist(corners[3], corners[2])) / 2.0;
        double calcPitchY = (Dist(corners[1], corners[2]) + Dist(corners[0], corners[3])) / 2.0;

        string status = allInBounds
            ? "ALL 4 CORNERS IN BOUNDS: Inside entered bounds (not machine-verified)."
            : $"OUT OF BOUNDS: {firstViolation}";

        return new GantryCornerPreviewResult(
            IsValid: true,
            Status: status,
            Corners: corners,
            AllInBounds: allInBounds,
            CalculatedPitchX_mm: calcPitchX,
            CalculatedPitchY_mm: calcPitchY);
    }
}
