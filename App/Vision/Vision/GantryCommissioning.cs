using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace PlateVision50.Vision;

/// <summary>
/// Persisted commissioning values for the Gantry: the measured conveyor→machine
/// calibration plus the Speed_Approach / Z_Down / Z_Safe process limits.
/// Nothing here is measured automatically; an operator enters and verifies the
/// values at the machine. A missing or unverified file leaves publish blocked.
/// </summary>
public sealed record GantryCommissioningConfig
{
    public const string UncalibratedStatus = "CHƯA HIỆU CHUẨN";

    /// <summary>Human-readable state; only <see cref="UncalibratedStatus"/> is treated as not calibrated.</summary>
    public string Status { get; init; } = UncalibratedStatus;

    public double? OffsetXmm { get; init; }
    public double? OffsetYmm { get; init; }
    public double? ThetaOffsetDeg { get; init; }
    public bool MirrorX { get; init; }
    public bool MirrorY { get; init; }
    public string? VerifiedBy { get; init; }
    public DateTime? VerifiedUtc { get; init; }

    public int? SpeedApproach01MmMin { get; init; }
    public int? ZDown01Um { get; init; }
    public int? ZSafe01Um { get; init; }

    public bool UseSlotProcess { get; init; }
    public List<GantrySlotProcess>? Slots { get; init; }

    [JsonIgnore]
    public bool IsCalibrated =>
        !string.Equals(Status, UncalibratedStatus, StringComparison.OrdinalIgnoreCase)
        && OffsetXmm.HasValue && OffsetYmm.HasValue && ThetaOffsetDeg.HasValue
        && !string.IsNullOrWhiteSpace(VerifiedBy) && VerifiedUtc.HasValue;

    public bool TryBuildCalibration(out GantryCalibration? calibration, out string error)
    {
        calibration = null;
        error = string.Empty;
        if (!IsCalibrated)
        {
            error = "conveyor→machine calibration is " + UncalibratedStatus + " (measure offsets/rotation and verify).";
            return false;
        }
        calibration = new GantryCalibration(
            OffsetXmm!.Value,
            OffsetYmm!.Value,
            ThetaOffsetDeg!.Value,
            MirrorX,
            MirrorY,
            VerifiedBy!,
            VerifiedUtc!.Value);
        return true;
    }

    public bool TryBuildLimits(out GantryProcessLimits? limits, out string error)
    {
        limits = null;
        error = string.Empty;
        if (!SpeedApproach01MmMin.HasValue || !ZDown01Um.HasValue || !ZSafe01Um.HasValue)
        {
            error = "Speed_Approach / Z_Down / Z_Safe are not configured.";
            return false;
        }
        return GantryProcessLimits.TryCreate(
            SpeedApproach01MmMin.Value, ZDown01Um.Value, ZSafe01Um.Value, out limits, out error);
    }

    /// <summary>Expands the per-slot table to exactly eight entries, padding missing slots with keep-default.</summary>
    public bool TryBuildSlots(out GantrySlotProcess[] slots, out string error)
    {
        slots = Array.Empty<GantrySlotProcess>();
        error = string.Empty;
        if (Slots is null || Slots.Count == 0)
        {
            error = "per-slot table missing; save a config with 8 slots.";
            return false;
        }
        if (Slots.Count > GantryContract.ProcessSlotCount)
        {
            error = $"per-slot table has {Slots.Count} entries; at most {GantryContract.ProcessSlotCount} are supported.";
            return false;
        }

        var built = new GantrySlotProcess[GantryContract.ProcessSlotCount];
        for (int i = 0; i < built.Length; i++)
        {
            GantrySlotProcess slot = i < Slots.Count ? Slots[i] : GantrySlotProcess.KeepDefault;
            if (slot is null) slot = GantrySlotProcess.KeepDefault;
            if (!slot.HasOwnValues)
            {
                built[i] = slot; // all-zero slot inherits the validated global values
                continue;
            }
            if (slot.SpeedApproach01MmMin < 1)
            {
                error = $"slot {i}: Speed_Approach must be 1..{GantryProcessLimits.MaxSpeedApproach01MmMin} (0.01 mm/min).";
                return false;
            }
            if (slot.SpeedApproach01MmMin > GantryProcessLimits.MaxSpeedApproach01MmMin)
            {
                error = $"slot {i}: Speed_Approach must be at most {GantryProcessLimits.MaxSpeedApproach01MmMin} (0.01 mm/min).";
                return false;
            }
            if (slot.ZDown01Um < 0 || slot.ZSafe01Um < 0)
            {
                error = $"slot {i}: Z_Down / Z_Safe must be non-negative.";
                return false;
            }
            if (slot.ZDown01Um < slot.ZSafe01Um)
            {
                error = $"slot {i}: Z_Down must not be shallower than Z_Safe (0.1 µm, larger = deeper).";
                return false;
            }
            built[i] = slot;
        }

        slots = built;
        return true;
    }

    public static GantryCommissioningConfig Uncalibrated() => new();
}

/// <summary>
/// JSON persistence for <see cref="GantryCommissioningConfig"/>. Load never throws
/// for a missing or malformed file: it returns the uncalibrated default and the
/// reason, so publish stays blocked instead of guessing values.
/// </summary>
public static class GantryCommissioningStore
{
    static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
    };

    public static string DefaultPath =>
        Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "PlateVision50",
            "gantry-commissioning.json");

    public static GantryCommissioningConfig Load(string path, out string note)
    {
        note = string.Empty;
        try
        {
            if (!File.Exists(path))
            {
                note = "No commissioning file at " + path + "; publish is blocked (" + GantryCommissioningConfig.UncalibratedStatus + ").";
                return GantryCommissioningConfig.Uncalibrated();
            }
            string json = File.ReadAllText(path);
            var config = JsonSerializer.Deserialize<GantryCommissioningConfig>(json, Options);
            if (config is null)
            {
                note = "Commissioning file is empty; publish is blocked.";
                return GantryCommissioningConfig.Uncalibrated();
            }
            note = "Loaded " + path;
            return config;
        }
        catch (Exception ex)
        {
            note = "Commissioning file unreadable (" + ex.Message + "); publish is blocked.";
            return GantryCommissioningConfig.Uncalibrated();
        }
    }

    public static bool TrySave(string path, GantryCommissioningConfig config, out string error)
    {
        error = string.Empty;
        try
        {
            string? dir = Path.GetDirectoryName(path);
            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            File.WriteAllText(path, JsonSerializer.Serialize(config, Options));
            return true;
        }
        catch (Exception ex)
        {
            error = "Could not save commissioning file: " + ex.Message;
            return false;
        }
    }
}
