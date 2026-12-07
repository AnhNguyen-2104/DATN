using System;
using System.Collections.Generic;
using PlateVision50.Vision;

namespace PlateVision50.Tests;

public static class TrayZigZagTests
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
                Console.WriteLine("PASS " + name);
            }
            catch (Exception ex)
            {
                failed++;
                Console.WriteLine($"FAIL {name}: {ex.GetType().Name}: {ex.Message}");
            }
        }

        Run("TrayLayout rejects 0 rows", TryCreateRejectsZeroRows);
        Run("TrayLayout rejects non-positive pitch", TryCreateRejectsBadPitch);
        Run("TrayLayout rejects NaN origin", TryCreateRejectsNaNOrigin);
        Run("TrayLayout rejects angle 45.01", TryCreateRejectsAngleTooLarge);
        Run("TrayLayout rejects any nonzero angle fail-closed", NonzeroAngleRejected);
        Run("TrayLayout accepts zero angle only and leaves XY unrotated", ZeroAngleLeavesCoordinatesUnrotated);
        Run("Tray epoch starts at PLC authority epoch 1", EpochStartsAtOne);
        Run("Tray TryResetTo rejects epochs outside 1..32767 without changing state", TryResetToRejectsInvalidEpoch);
        Run("TrayLayout rejects capacity above 1024", TryCreateRejectsCapacityOverflow);
        Run("TrayLayout accepts 3x4", TryCreateAccepts3x4);
        Run("TrayLayout serpentine order for 2x3", SerpentineOrder2x3);
        Run("TrayLayout place coordinates follow origin and pitch", PlaceCoordinates);
        Run("Reserve marks Reserved and not Occupied", ReserveMarksReserved);
        Run("ConfirmPlaced moves Reserved to Occupied", ConfirmMovesToOccupied);
        Run("Release returns Reserved to Free", ReleaseReservedToFree);
        Run("Release on Occupied is refused", ReleaseOnOccupiedFails);
        Run("Reserve fails when the tray is full", ReserveFailsWhenFull);
        Run("Reset is blocked while conveyor or pick is not idle", ResetBlockedWhenNotIdle);
        Run("Reset at MaxEpoch fails closed without clearing state", ResetAtMaxEpochFailsClosed);
        return (passed, failed);
    }

    private static void TryCreateRejectsZeroRows()
    {
        bool ok = TrayLayout.TryCreate(0, 4, 0, 0, 10, 10, 0, out var layout, out var error);
        Check(!ok, "0 rows must be rejected");
        Check(layout is null, "rejected layout must be null");
        Check(error.Length > 0, "rejected layout must name the failed rule");
    }

    private static void TryCreateRejectsBadPitch()
    {
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 0, 10, 0, out _, out _), "zero pitchX must be rejected");
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 10, -1, 0, out _, out _), "negative pitchY must be rejected");
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, double.NaN, 10, 0, out _, out _), "NaN pitchX must be rejected");
    }

    private static void TryCreateRejectsNaNOrigin()
    {
        Check(!TrayLayout.TryCreate(3, 4, double.NaN, 0, 10, 10, 0, out _, out _), "NaN originX must be rejected");
        Check(!TrayLayout.TryCreate(3, 4, 0, double.PositiveInfinity, 10, 10, 0, out _, out _), "infinite originY must be rejected");
    }

    private static void TryCreateRejectsAngleTooLarge()
    {
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 10, 10, 45, out _, out _), "angle 45 must be rejected");
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 10, 10, 45.01, out _, out _), "angle 45.01 must be rejected");
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 10, 10, -45.01, out _, out _), "angle -45.01 must be rejected");
    }

    private static void NonzeroAngleRejected()
    {
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 10, 10, -0.00001, out _, out _), "negative nonzero angle must be rejected");
        Check(!TrayLayout.TryCreate(3, 4, 0, 0, 10, 10, 0.00001, out _, out _), "positive nonzero angle must be rejected");
    }

    private static void ZeroAngleLeavesCoordinatesUnrotated()
    {
        var layout = MakeLayout(2, 3, 10, 20, 25.5, 30.5, 0);
        Check(layout.TrySlotAt(4, out var slot), "slot 4 must exist");
        CheckEqual(35.5, slot.PlaceXmm, "unrotated PlaceXmm");
        CheckEqual(50.5, slot.PlaceYmm, "unrotated PlaceYmm");
        CheckEqual(0.0, slot.PlaceThetaDeg, "zero PlaceThetaDeg");
    }

    private static void TryCreateRejectsCapacityOverflow()
    {
        bool ok = TrayLayout.TryCreate(64, 17, 0, 0, 10, 10, 0, out var layout, out var error);
        Check(!ok, "64x17 capacity 1088 must be rejected");
        Check(layout is null, "rejected layout must be null");
        Check(error.Length > 0, "rejected layout must name the failed rule");
        Check(TrayLayout.TryCreate(64, 16, 0, 0, 10, 10, 0, out var full, out _), "64x16 capacity 1024 must be accepted");
        Check(full!.Capacity == 1024, "64x16 capacity must be 1024");
    }

    private static void TryCreateAccepts3x4()
    {
        var layout = MakeLayout(3, 4, 100, 200, 25.5, 30.5, 0);
        Check(layout.Rows == 3, "rows must round-trip");
        Check(layout.Columns == 4, "columns must round-trip");
        Check(layout.Capacity == 12, "capacity must be 12");
        CheckEqual(100.0, layout.OriginXmm, "OriginXmm");
        CheckEqual(200.0, layout.OriginYmm, "OriginYmm");
        CheckEqual(25.5, layout.PitchXmm, "PitchXmm");
        CheckEqual(30.5, layout.PitchYmm, "PitchYmm");
        CheckEqual(0.0, layout.AngleDeg, "AngleDeg");
    }

    private static void SerpentineOrder2x3()
    {
        var layout = MakeLayout(2, 3, 0, 0, 10, 20, 0);
        (int Row, int Column)[] expected =
        {
            (0, 0), (0, 1), (0, 2),
            (1, 2), (1, 1), (1, 0),
        };

        for (int index = 0; index < expected.Length; index++)
        {
            Check(layout.TrySlotAt(index, out var slot), $"slot {index} must exist");
            CheckEqual(index, slot.Index, $"slot {index} Index");
            CheckEqual(expected[index].Row, slot.Row, $"slot {index} Row");
            CheckEqual(expected[index].Column, slot.Column, $"slot {index} Column");
        }

        Check(!layout.TrySlotAt(-1, out _), "index -1 must be rejected");
        Check(!layout.TrySlotAt(6, out _), "index 6 must be rejected");
    }

    private static void PlaceCoordinates()
    {
        var layout = MakeLayout(2, 3, 10, 20, 25.5, 30.5, 0);
        double[] expectedX = { 10, 35.5, 61, 61, 35.5, 10 };
        int[] expectedRow = { 0, 0, 0, 1, 1, 1 };
        int[] expectedCol = { 0, 1, 2, 2, 1, 0 };

        for (int index = 0; index < 6; index++)
        {
            Check(layout.TrySlotAt(index, out var slot), $"slot {index} must exist");
            CheckEqual(expectedX[index], slot.PlaceXmm, $"slot {index} PlaceXmm");
            CheckEqual(20.0 + expectedRow[index] * 30.5, slot.PlaceYmm, $"slot {index} PlaceYmm");
            CheckEqual(0.0, slot.PlaceThetaDeg, $"slot {index} PlaceThetaDeg");
            CheckEqual(expectedCol[index], slot.Column, $"slot {index} Column");
        }
    }

    private static void ReserveMarksReserved()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out var slot), "first reservation must succeed");
        CheckEqual(0, slot.Index, "first reserved index");
        CheckEqual(TraySlotState.Reserved, allocator.StateAt(0), "state after reserve");
        Check(allocator.OccupiedCount == 0, "reserve must not mark Occupied");
        Check(allocator.ReservedCount == 1, "reserved count after reserve");
    }

    private static void ConfirmMovesToOccupied()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.ConfirmPlaced(0), "confirm on a Reserved slot must succeed");
        CheckEqual(TraySlotState.Occupied, allocator.StateAt(0), "state after confirm");
        Check(allocator.ReservedCount == 0, "reserved count after confirm");
        Check(allocator.OccupiedCount == 1, "occupied count after confirm");
        Check(!allocator.ConfirmPlaced(0), "confirm on an Occupied slot must fail");
        Check(!allocator.ConfirmPlaced(1), "confirm on a Free slot must fail");
    }

    private static void ReleaseReservedToFree()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.Release(0), "release on a Reserved slot must succeed");
        CheckEqual(TraySlotState.Free, allocator.StateAt(0), "state after release");
        Check(allocator.ReservedCount == 0, "reserved count after release");
        Check(allocator.OccupiedCount == 0, "occupied count after release");
    }

    private static void ReleaseOnOccupiedFails()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.ConfirmPlaced(0), "confirm must succeed");
        Check(!allocator.Release(0), "release on an Occupied slot must fail");
        CheckEqual(TraySlotState.Occupied, allocator.StateAt(0), "Occupied must stay Occupied");
        Check(!allocator.Release(-1), "release on index -1 must fail");
        Check(!allocator.Release(6), "release on index 6 must fail");
    }

    private static void ReserveFailsWhenFull()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        for (int i = 0; i < 6; i++)
        {
            Check(allocator.TryReserve(out var slot), $"reservation {i} must succeed");
            CheckEqual(i, slot.Index, $"reservation {i} must follow serpentine order");
        }
        Check(!allocator.TryReserve(out var none), "7th reservation must fail");
        CheckEqual(0, none.Index, "failed reservation must return the default slot");
        Check(allocator.ReservedCount == 6, "all slots must be Reserved");
        Check(allocator.OccupiedCount == 0, "reservations must not be Occupied");
    }

    private static void ResetBlockedWhenNotIdle()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.ConfirmPlaced(0), "confirm must succeed");
        Check(allocator.TryReserve(out _), "second reservation must succeed");

        Check(!allocator.TryReset(false, true, out var conveyorReason), "reset with busy conveyor must fail");
        CheckEqual("conveyor not idle", conveyorReason, "conveyor rejection reason");
        Check(!allocator.TryReset(true, false, out var pickReason), "reset with busy pick must fail");
        CheckEqual("pick not idle", pickReason, "pick rejection reason");
        Check(!allocator.TryReset(true, true, out var inflightReason), "reset with a reserved job in flight must fail");
        CheckEqual("job in flight", inflightReason, "job-in-flight rejection reason");

        Check(allocator.ResetEpoch == 1, "blocked reset must not bump the epoch");
        Check(allocator.StateAt(0) == TraySlotState.Occupied, "blocked reset must keep Occupied state");
        Check(allocator.StateAt(1) == TraySlotState.Reserved, "blocked reset must keep Reserved state");
    }

    private static void ResetClearsWhenIdle()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.ConfirmPlaced(0), "confirm first slot must succeed");
        Check(allocator.TryReserve(out _), "second reservation must succeed");
        Check(allocator.ConfirmPlaced(1), "confirm second slot must succeed");

        Check(allocator.TryReset(true, true, out var reason), "reset while both idle must succeed");
        CheckEqual(string.Empty, reason, "successful reset must have no reason");
        Check(allocator.ResetEpoch == 2, "reset must bump the epoch");
        Check(allocator.ReservedCount == 0, "reset must clear ReservedCount");
        Check(allocator.OccupiedCount == 0, "reset must clear OccupiedCount");
        for (int index = 0; index < allocator.Capacity; index++)
        {
            Check(allocator.StateAt(index) == TraySlotState.Free, $"slot {index} must be Free after reset");
        }

        Check(allocator.TryReset(true, true, out _), "second reset must succeed");
        Check(allocator.ResetEpoch == 3, "each reset must bump the epoch");
    }

    private static void EpochStartsAtOne()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(1, 1, 0, 0, 10, 10, 0));
        CheckEqual(1, allocator.ResetEpoch, "initial ResetEpoch");
    }

    private static void TryResetToRejectsInvalidEpoch()
    {
        var allocator = new ZigZagTrayAllocator(MakeLayout(2, 3, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.ConfirmPlaced(0), "confirm must succeed");

        Check(!allocator.TryResetTo(true, true, 0, out var zeroReason), "epoch zero reset must be rejected");
        CheckEqual("epoch out of range", zeroReason, "zero epoch rejection reason");
        Check(!allocator.TryResetTo(true, true, PickContract.MaxEpoch + 1, out var highReason),
            "epoch above 32767 reset must be rejected");
        CheckEqual("epoch out of range", highReason, "high epoch rejection reason");
        Check(allocator.ResetEpoch == 1, "invalid reset must not change epoch");
        CheckEqual(TraySlotState.Occupied, allocator.StateAt(0), "invalid reset must keep slot state");

        Check(allocator.TryResetTo(true, true, 2, out var okReason), "valid epoch reset must succeed: " + okReason);
        CheckEqual(2, allocator.ResetEpoch, "valid reset epoch");
        CheckEqual(TraySlotState.Free, allocator.StateAt(0), "valid reset must clear slot");
    }

    private static void ResetAtMaxEpochFailsClosed()
    {
        var ordinary = new ZigZagTrayAllocator(MakeLayout(1, 1, 0, 0, 10, 10, 0));
        Check(ordinary.TryReserve(out _), "ordinary reservation must succeed");
        Check(ordinary.ConfirmPlaced(0), "ordinary confirm must succeed");
        Check(ordinary.TryReset(true, true, out var ordinaryReason), "ordinary idle reset must succeed: " + ordinaryReason);
        Check(ordinary.ResetEpoch == 2 && ordinary.StateAt(0) == TraySlotState.Free, "ordinary reset must clear and bump");

        var allocator = new ZigZagTrayAllocator(MakeLayout(1, 2, 0, 0, 10, 10, 0));
        Check(allocator.TryReserve(out _), "reservation must succeed");
        Check(allocator.ConfirmPlaced(0), "confirm must succeed");
        Check(allocator.TryResetTo(true, true, PickContract.MaxEpoch, out _), "authoritative max epoch reset must succeed");
        Check(allocator.TryReserve(out _), "reservation after max epoch reset must succeed");
        int beforeEpoch = allocator.ResetEpoch;
        var beforeState = allocator.StateAt(0);
        Check(!allocator.TryReset(true, true, out var reason), "ordinary reset must fail at max epoch");
        Check(reason == "reset epoch exhausted", "exhaustion reason was " + reason);
        Check(allocator.ResetEpoch == beforeEpoch, "failed reset changed epoch");
        Check(allocator.StateAt(0) == beforeState, "failed reset cleared state");
        Check(allocator.ReservedCount == 1, "failed reset changed reservation count");
        Check(allocator.Release(0), "release must succeed");
        Check(allocator.TryResetTo(true, true, 1, out var wrapReason), "authoritative wrap reset failed: " + wrapReason);
        Check(allocator.ResetEpoch == 1, "authoritative wrap target was not applied");
    }


    private static TrayLayout MakeLayout(
        int rows,
        int columns,
        double originXmm,
        double originYmm,
        double pitchXmm,
        double pitchYmm,
        double angleDeg)
    {
        if (!TrayLayout.TryCreate(rows, columns, originXmm, originYmm, pitchXmm, pitchYmm, angleDeg,
                out var layout, out var error))
        {
            throw new InvalidOperationException("layout creation failed: " + error);
        }
        return layout!;
    }

    private static void Check(bool condition, string message)
    {
        if (!condition)
        {
            throw new InvalidOperationException(message);
        }
    }

    private static void CheckEqual<T>(T expected, T actual, string what)
    {
        if (!EqualityComparer<T>.Default.Equals(expected, actual))
        {
            throw new InvalidOperationException($"{what}: expected {expected}, got {actual}");
        }
    }
}
