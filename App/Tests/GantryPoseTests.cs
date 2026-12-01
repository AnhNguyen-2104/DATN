using System;
using System.IO;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using PlateVision50.Mc;
using PlateVision50.Vision;

namespace PlateVision50.Tests;

/// <summary>
/// Offline tests for the Gantry pose mapping and MC 3E pose sink.
/// A scripted in-memory bus records every write; no socket, PLC or camera
/// is touched.
/// </summary>
public static class GantryPoseTests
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

        Run("GantryPoseMapping 1 mm -> 10000 (0.1 um)", MappingPositive);
        Run("GantryPoseMapping -12.345 mm -> -123450 (0.1 um)", MappingNegative);
        Run("GantryPoseMapping theta 45/-45 -> +/-4500", MappingThetaEdges);
        Run("GantryPoseMapping rejects theta 45.01", MappingThetaTooLarge);
        Run("GantryPoseMapping rejects NaN", MappingRejectsNaN);
        Run("GantryPoseMapping rejects int32 overflow", MappingRejectsOverflow);
        Run("GantryPoseMapping rounds half away from zero", MappingRoundsAwayFromZero);
        Run("GantryPoseMapping requires a verified calibration", MappingRequiresCalibration);
        Run("GantryPoseMapping applies offset, mirror and rotation", MappingAppliesCalibration);
        Run("Publish happy path writes D100..D105 and pulses M1000", PublishHappyPath);
        Run("Publish refuses full queue M141 without writes", PublishQueueFullRefused);
        Run("Publish refuses stuck M1000 without writes", PublishStuckStartRefused);
        Run("Publish enqueues while M102 (robot) is busy", PublishWhileBusyAllowed);
        Run("Publish M104 + D120=501 returns error and releases M1000", PublishErrorCode);
        Run("Publish rejected at pulse (M141/M146/D277) reports rejection", PublishRejectedAtPulse);
        Run("Publish without D276/D202 change is not confirmed", PublishUnconfirmedFails);
        Run("Limits reject speed 0 / above max / negative Z / Z_Down > Z_Safe", LimitsValidation);
        Run("Commissioning default blocks calibration and limits", CommissioningUncalibrated);
        Run("Commissioning JSON round-trips calibration and limits", CommissioningRoundTrip);
        Run("Commissioning JSON unreadable or unverified stays blocked", CommissioningBadFileBlocked);
        Run("Commissioning per-slot values reject Speed=0 and Z_Down<Z_Safe", CommissioningSlotsValidation);
        Run("ResetError pulses M105 only when M104 is latched", ResetErrorPulses);
        Run("PublishWithSlotProcess writes D340..D387 for all 8 slots", SlotProcessTableWritten);
        Run("PublishWithSlotProcess KeepDefault inherits global and sets every flag", SlotProcessKeepDefaultInheritsGlobal);
        Run("PublishWithSlotProcess without global fallback is refused", SlotProcessWithoutGlobalRefused);
        Run("PublishWithSlotProcess slot 7 lands at head+14 offsets", SlotProcessSlot7HeadOffsets);
        Run("PublishWithSlotProcess zeroes global D106..D111", SlotProcessGlobalWordsZeroed);
        Run("PublishWithSlotProcess never writes D274..D277/D290..D295", SlotProcessNeverWritesForbiddenRanges);
        Run("PublishWithSlotProcess confirms enqueue via D276/D202", SlotProcessConfirmsViaQueue);
        Run("PublishWithSlotProcess rejects invalid slot tables", SlotProcessRejectsInvalidTable);
        Run("PublishWithSlotProcess writes ownership flags M160..M167", SlotProcessFlagsWritten);
        Run("Publish clears ownership flags M160..M167 before global values", GlobalPublishClearsFlags);
        Run("Publish refuses global Speed_Approach 0 before any write", GlobalSpeedZeroFailClosed);
        Run("BuildSlotProcessFlags marks every written slot as owned", SlotProcessFlagsBuilder);
        Run("GantryMcStatus reads job process D290..D295", McStatusJobProcess);
        Run("GantryContract slot/process addresses are the agreed literals", ContractLiterals);

        return (passed, failed);
    }

    static GantryCalibration Cal(double offX = 0, double offY = 0, double theta = 0,
        bool mirrorX = false, bool mirrorY = false) =>
        new(offX, offY, theta, mirrorX, mirrorY, "test", new DateTime(2026, 11, 29, 0, 0, 0, DateTimeKind.Utc));

    static void MappingPositive()
    {
        var pose = GantryPoseMapping.FromBelt(Cal(), 1.0, 1.0, 0.0);
        Assert(pose.Xc01Um == 10000, $"Xc was {pose.Xc01Um}");
        Assert(pose.Yc01Um == 10000, $"Yc was {pose.Yc01Um}");
        Assert(pose.Theta001Deg == 0, $"Theta was {pose.Theta001Deg}");
    }

    static void MappingNegative()
    {
        var pose = GantryPoseMapping.FromBelt(Cal(), -12.345, -12.345, 0.0);
        Assert(pose.Xc01Um == -123450, $"Xc was {pose.Xc01Um}");
        Assert(pose.Yc01Um == -123450, $"Yc was {pose.Yc01Um}");
    }

    static void MappingThetaEdges()
    {
        Assert(GantryPoseMapping.FromBelt(Cal(), 0, 0, 45.0).Theta001Deg == 4500, "45 deg was not 4500");
        Assert(GantryPoseMapping.FromBelt(Cal(), 0, 0, -45.0).Theta001Deg == -4500, "-45 deg was not -4500");
    }

    static void MappingThetaTooLarge()
    {
        AssertThrows(() => GantryPoseMapping.FromBelt(Cal(), 0, 0, 45.01));
    }

    static void MappingRejectsNaN()
    {
        AssertThrows(() => GantryPoseMapping.FromBelt(Cal(), double.NaN, 0, 0));
        AssertThrows(() => GantryPoseMapping.FromBelt(Cal(), 0, double.PositiveInfinity, 0));
        AssertThrows(() => GantryPoseMapping.FromBelt(Cal(), 0, 0, double.NaN));
    }

    static void MappingRejectsOverflow()
    {
        AssertThrows(() => GantryPoseMapping.FromBelt(Cal(), 300000.0, 0, 0));
    }

    static void MappingRoundsAwayFromZero()
    {
        Assert(GantryPoseMapping.FromBelt(Cal(), 0.00005, -0.00005, 0).Xc01Um == 1, "positive half was not rounded up");
        Assert(GantryPoseMapping.FromBelt(Cal(), 0.00005, -0.00005, 0).Yc01Um == -1, "negative half was not rounded away");
    }

    static void MappingRequiresCalibration()
    {
        AssertThrows(() => GantryPoseMapping.FromBelt(null, 1, 1, 0));
        var unverified = new GantryCalibration(0, 0, 0, false, false, "", default);
        AssertThrows(() => GantryPoseMapping.FromBelt(unverified, 1, 1, 0));
    }

    static void MappingAppliesCalibration()
    {
        var offset = GantryPoseMapping.FromBelt(Cal(offX: 10, offY: -5), 1, 2, 0);
        Assert(offset.Xc01Um == 110000 && offset.Yc01Um == -30000,
            $"offset gave Xc={offset.Xc01Um} Yc={offset.Yc01Um}");

        var mirrored = GantryPoseMapping.FromBelt(Cal(mirrorX: true), 1, 2, 0);
        Assert(mirrored.Xc01Um == -10000 && mirrored.Yc01Um == 20000,
            $"mirror gave Xc={mirrored.Xc01Um} Yc={mirrored.Yc01Um}");

        var rotated = GantryPoseMapping.FromBelt(Cal(theta: 90), 1, 0, 10);
        Assert(rotated.Xc01Um == 0 && rotated.Yc01Um == 10000,
            $"rotation gave Xc={rotated.Xc01Um} Yc={rotated.Yc01Um}");
        Assert(rotated.Theta001Deg == 1000, $"theta offset gave {rotated.Theta001Deg}");
    }

    static void PublishHappyPath()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var pose = new GantryPose(1000, -2000, 4500);
        var limits = new GantryProcessLimits(3000000, 40000, 0);
        var result = sink.Publish(pose, limits, TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "publish was not accepted: " + result.Detail);
        Assert(bus.WordWrites.Count == 2, $"expected pose+globals writes, got {bus.WordWrites.Count}");
        var write = bus.WordWrites[0];
        Assert(write.Head == 100, $"pose write head was {write.Head}");
        Assert(write.Words.Length == 6, $"expected 6 pose words, got {write.Words.Length}");

        ushort[] expected =
        {
            1000, 0,
            unchecked((ushort)(-2000 & 0xFFFF)), unchecked((ushort)((uint)-2000 >> 16)),
            4500,
            0,
        };
        Assert(write.Words.SequenceEqual(expected),
            "D100..D105 were " + string.Join(",", write.Words.Select(w => "0x" + w.ToString("X4"))));

        var globals = bus.WordWrites[1];
        Assert(globals.Head == 106, $"globals write head was {globals.Head}");
        Assert(globals.Words.Length == 6, $"expected 6 global words, got {globals.Words.Length}");
        Assert(globals.Words[0] == 0xC6C0 && globals.Words[1] == 0x002D, "Speed_Approach words were wrong");
        Assert(globals.Words[2] == 0x9C40 && globals.Words[3] == 0, "Z_Down words were wrong");
        Assert(globals.Words[4] == 0 && globals.Words[5] == 0, "Z_Safe words were wrong");
        Assert(bus.QueueTail == 1 && bus.QueueMirror == 1, "D276/D202 were not incremented");

        var startWrites = bus.BitWrites.Where(b => b.Head == 1000).ToList();
        Assert(startWrites.Count == 2, $"expected M1000 true+false, got {startWrites.Count}");
        Assert(startWrites[0].Bits.Length == 1 && startWrites[0].Bits[0], "first M1000 write was not true");
        Assert(startWrites[1].Bits.Length == 1 && !startWrites[1].Bits[0], "last M1000 write was not false");
    }

    static void PublishQueueFullRefused()
    {
        var bus = new ScriptedBus();
        bus.SetBit(141, true);
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3), new GantryProcessLimits(1, 1, 1), TimeSpan.FromSeconds(1));

        Assert(!result.Accepted, "full-queue publish should be refused");
        Assert(bus.WordWrites.Count == 0, "D words must not be written while M141 is set");
        Assert(!bus.BitWrites.Any(b => b.Head == 1000), "M1000 must not be pulsed while M141 is set");
    }

    static void PublishStuckStartRefused()
    {
        var bus = new ScriptedBus();
        bus.SetBit(1000, true);
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3), new GantryProcessLimits(1, 1, 1), TimeSpan.FromSeconds(1));

        Assert(!result.Accepted, "stuck-M1000 publish should be refused");
        Assert(bus.WordWrites.Count == 0, "D words must not be written when M1000 is already set");
    }

    static void PublishWhileBusyAllowed()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        bus.SetBit(102, true);
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3), new GantryProcessLimits(1, 1, 1), TimeSpan.FromSeconds(1));

        Assert(result.Accepted, "enqueue should be allowed while the robot is busy: " + result.Detail);
        Assert(bus.WordWrites.Count == 2, "pose + globals blocks should be written once each");
        Assert(bus.BitWrites.Any(b => b.Head == 1000 && b.Bits[0]), "M1000 pulse was not raised");
    }

    static void PublishErrorCode()
    {
        var bus = new ScriptedBus { ErrorAfterStart = true, ErrorCode = 501 };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3), new GantryProcessLimits(1, 1, 1), TimeSpan.FromSeconds(2));

        Assert(!result.Accepted, "error publish should fail");
        Assert(result.PlcErrorCode == 501, $"PlcErrorCode was {result.PlcErrorCode}");
        Assert(bus.BitWrites.Any(b => b.Head == 1000 && b.Bits[0]), "M1000 was never raised");
        Assert(bus.BitWrites.Last(b => b.Head == 1000).Bits[0] == false, "M1000 was not released");
        Assert(!bus.BitWrites.Any(b => b.Head == 105), "M105 must never be pulsed automatically");
    }

    static void PublishRejectedAtPulse()
    {
        var bus = new ScriptedBus { RejectAtPulse = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3), new GantryProcessLimits(1, 1, 1),
            TimeSpan.FromMilliseconds(100));

        Assert(!result.Accepted, "rejected enqueue must not be accepted");
        Assert(result.Detail.Contains("Rejected by PLC"), "detail should report the rejection: " + result.Detail);
        Assert(bus.QueueTail == 0 && bus.QueueMirror == 0, "D276/D202 must not change on rejection");
        Assert(bus.Overflow == 1 && bus.Bit(146), "D277/M146 should show the rejection");
        Assert(bus.BitWrites.Any(b => b.Head == 1000 && b.Bits[0]), "M1000 was never raised");
        Assert(bus.BitWrites.Last(b => b.Head == 1000).Bits[0] == false, "M1000 was not released");
    }

    static void PublishUnconfirmedFails()
    {
        var bus = new ScriptedBus { SilentAtPulse = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3), new GantryProcessLimits(1, 1, 1),
            TimeSpan.FromMilliseconds(40));

        Assert(!result.Accepted, "enqueue without D276/D202 change must not be accepted");
        Assert(result.Detail.Contains("NOT confirmed"), "detail should say the enqueue was not confirmed: " + result.Detail);
        Assert(bus.BitWrites.Any(b => b.Head == 1000 && b.Bits[0]), "M1000 was never raised");
        Assert(bus.BitWrites.Last(b => b.Head == 1000).Bits[0] == false, "M1000 was not released");
        Assert(!bus.BitWrites.Any(b => b.Head == 105), "M105 must not be pulsed automatically");
    }

    static void ResetErrorPulses()
    {
        var bus = new ScriptedBus();
        bus.SetBit(104, true);
        var sink = new Mc3eGantryPoseSink(bus);

        var result = sink.ResetError();
        Assert(result.Accepted, "reset should be accepted: " + result.Detail);
        var pulses = bus.BitWrites.Where(b => b.Head == 105).ToList();
        Assert(pulses.Count == 2, $"expected two M105 writes, got {pulses.Count}");
        Assert(pulses[0].Bits[0], "first M105 pulse was not true");
        Assert(!pulses[1].Bits[0], "second M105 pulse was not false");

        var idle = new ScriptedBus();
        var idleSink = new Mc3eGantryPoseSink(idle);
        var idleResult = idleSink.ResetError();
        Assert(!idleResult.Accepted, "reset without M104 should not be accepted");
        Assert(idle.BitWrites.Count == 0, "M105 must not be written when M104 is clear");
    }

    static List<GantrySlotProcess> DefaultSlotTable(int count = GantryContract.ProcessSlotCount)
    {
        var slots = new List<GantrySlotProcess>();
        for (int i = 0; i < count; i++) slots.Add(GantrySlotProcess.KeepDefault);
        return slots;
    }

    static void SlotProcessTableWritten()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));
        var table = DefaultSlotTable();
        table[1] = new GantrySlotProcess(1200000, 30000, 5000);

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), table, TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "slot publish was not accepted: " + result.Detail);
        var speed = bus.WordWrites.Single(w => w.Head == GantryContract.SlotSpeedBase);
        var zDown = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZDownBase);
        var zSafe = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZSafeBase);
        Assert(speed.Words.Length == 16, $"speed table had {speed.Words.Length} words");
        Assert(zDown.Words.Length == 16, $"Z_Down table had {zDown.Words.Length} words");
        Assert(zSafe.Words.Length == 16, $"Z_Safe table had {zSafe.Words.Length} words");

        Assert(speed.Words[2] == 0x4F80 && speed.Words[3] == 0x0012,
            $"D342/D343 speed was {speed.Words[2]:X4}/{speed.Words[3]:X4}");
        Assert(zDown.Words[2] == 0x7530 && zDown.Words[3] == 0,
            $"D358/D359 Z_Down was {zDown.Words[2]:X4}/{zDown.Words[3]:X4}");
        Assert(zSafe.Words[2] == 0x1388 && zSafe.Words[3] == 0,
            $"D374/D375 Z_Safe was {zSafe.Words[2]:X4}/{zSafe.Words[3]:X4}");
        int poseIndex = bus.WordWrites.FindIndex(w => w.Head == GantryContract.PoseWordHead);
        int poseOrder = bus.Order.IndexOf("word:" + GantryContract.PoseWordHead);
        int speedOrder = bus.Order.IndexOf("word:" + GantryContract.SlotSpeedBase);
        int pulseOrder = bus.Order.IndexOf("bit:" + GantryContract.StartPulseBit + ":True");
        Assert(poseIndex >= 0, "D100..D105 pose words were never written");
        Assert(poseOrder >= 0 && speedOrder > poseOrder, "slot tables were written before the pose block");
        Assert(pulseOrder > speedOrder, "M1000 was raised before the slot tables");
        var poseWords = Mc3eGantryPoseSink.BuildPoseWords(new GantryPose(1, 2, 3));
        Assert(bus.WordWrites[poseIndex].Words.SequenceEqual(poseWords), "D100..D105 words do not match the pose");
        for (int i = 0; i < 16; i += 2)
        {
            if (i == 2) continue;
            Assert(speed.Words[i] == 0xC6C0 && speed.Words[i + 1] == 0x2D,
                $"inherited speed at word {i} was {speed.Words[i]:X4}/{speed.Words[i + 1]:X4}");
            Assert(zDown.Words[i] == 0x9C40 && zDown.Words[i + 1] == 0,
                $"inherited Z_Down at word {i} was {zDown.Words[i]:X4}/{zDown.Words[i + 1]:X4}");
            Assert(zSafe.Words[i] == 0 && zSafe.Words[i + 1] == 0,
                $"inherited Z_Safe at word {i} was not 0");
        }
    }

    static void SlotProcessKeepDefaultInheritsGlobal()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), DefaultSlotTable(), TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "keep-default publish was not accepted: " + result.Detail);
        foreach (var head in new[] { GantryContract.SlotSpeedBase, GantryContract.SlotZDownBase })
        {
            var write = bus.WordWrites.Single(w => w.Head == head);
            for (int i = 0; i < 16; i += 2)
            {
                int value = write.Words[i] | (write.Words[i + 1] << 16);
                int expected = head == GantryContract.SlotSpeedBase ? 3000000 : 40000;
                Assert(value == expected, $"head {head} slot {i / 2} was {value}, expected {expected}");
            }
        }
        var zSafe = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZSafeBase);
        Assert(zSafe.Words.All(w => w == 0), "inherited Z_Safe (global 0) must be 0");
        var flags = bus.BitWrites.Single(b => b.Head == GantryContract.SlotProcessFlagBase);
        Assert(flags.Bits.Length == 8 && flags.Bits.All(v => v), "inherited slots must still set every flag");
    }

    static void SlotProcessWithoutGlobalRefused()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(0, 40000, 0), DefaultSlotTable(), TimeSpan.FromSeconds(1));

        Assert(!result.Accepted, "per-slot publish without global fallback must be refused");
        Assert(result.Detail.Contains("Speed_Approach is 0"), "detail should explain the refusal: " + result.Detail);
        Assert(bus.WordWrites.Count == 0, "no D words may be written when global fallback is missing");
        Assert(bus.BitWrites.Count == 0, "no M bits may be written when global fallback is missing");
    }

    static void SlotProcessSlot7HeadOffsets()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));
        var table = DefaultSlotTable();
        table[7] = new GantrySlotProcess(999, 22, 11);

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), table, TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "slot-7 publish was not accepted: " + result.Detail);
        var speed = bus.WordWrites.Single(w => w.Head == GantryContract.SlotSpeedBase);
        var zDown = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZDownBase);
        var zSafe = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZSafeBase);
        Assert(speed.Words[14] == 999 && speed.Words[15] == 0, "slot 7 speed was not at D354/D355");
        Assert(zDown.Words[14] == 22 && zDown.Words[15] == 0, "slot 7 Z_Down was not at D370/D371");
        Assert(zSafe.Words[14] == 11 && zSafe.Words[15] == 0, "slot 7 Z_Safe was not at D386/D387");
    }

    static void SlotProcessGlobalWordsZeroed()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 5000), DefaultSlotTable(), TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "global-zero publish was not accepted: " + result.Detail);
        var globals = bus.WordWrites.Single(w => w.Head == GantryContract.GlobalWordHead);
        Assert(globals.Words.Length == 6, $"global write had {globals.Words.Length} words");
        Assert(globals.Words.All(w => w == 0), "D106..D111 were not six zero words");
    }

    static void SlotProcessNeverWritesForbiddenRanges()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));
        var table = DefaultSlotTable();
        table[0] = new GantrySlotProcess(1000, 200, 100);

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), table, TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "publish was not accepted: " + result.Detail);
        foreach (var write in bus.WordWrites)
        {
            for (int i = 0; i < write.Words.Length; i++)
            {
                int address = write.Head + i;
                Assert(!(address >= 210 && address <= 273), $"wrote D{address} (D210..D273 PLC slots)");
                Assert(!(address >= 274 && address <= 277), $"wrote D{address} (D274..D277)");
                Assert(!(address >= 290 && address <= 295), $"wrote D{address} (D290..D295)");
            }
        }
    }

    static void SlotProcessConfirmsViaQueue()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), DefaultSlotTable(), TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "publish was not accepted: " + result.Detail);
        Assert(bus.QueueTail == 1 && bus.QueueMirror == 1, "D276/D202 were not incremented");
        var pulses = bus.BitWrites.Where(b => b.Head == GantryContract.StartPulseBit).ToList();
        Assert(pulses.Count == 2 && pulses[0].Bits[0] && !pulses[1].Bits[0],
            "M1000 was not pulsed true then released");
    }

    static void SlotProcessRejectsInvalidTable()
    {
        var bus = new ScriptedBus();
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));
        var limits = new GantryProcessLimits(3000000, 40000, 5000);
        var pose = new GantryPose(1, 2, 3);

        AssertThrows(() => sink.PublishWithSlotProcess(pose, limits, null!));
        AssertThrows(() => sink.PublishWithSlotProcess(pose, limits, DefaultSlotTable(7)));

        var overSpeed = DefaultSlotTable();
        overSpeed[0] = new GantrySlotProcess(GantryProcessLimits.MaxSpeedApproach01MmMin + 1, 1, 1);
        AssertThrows(() => sink.PublishWithSlotProcess(pose, limits, overSpeed));

        var negative = DefaultSlotTable();
        negative[0] = new GantrySlotProcess(-1, 0, 0);
        AssertThrows(() => sink.PublishWithSlotProcess(pose, limits, negative));

        var partialSpeed = DefaultSlotTable();
        partialSpeed[0] = new GantrySlotProcess(0, 100, 0);
        AssertThrows(() => sink.PublishWithSlotProcess(pose, limits, partialSpeed));

        var shallow = DefaultSlotTable();
        shallow[0] = new GantrySlotProcess(1000, 100, 200);
        AssertThrows(() => sink.PublishWithSlotProcess(pose, limits, shallow));

        var gantrySample = DefaultSlotTable();
        gantrySample[0] = new GantrySlotProcess(1200000, 30000, 5000);
        var sampleBus = new ScriptedBus { DoneAfterStart = true };
        var sampleSink = new Mc3eGantryPoseSink(sampleBus, TimeSpan.FromMilliseconds(5));
        var sample = sampleSink.PublishWithSlotProcess(pose, limits, gantrySample, TimeSpan.FromSeconds(2));
        Assert(sample.Accepted, "Gantry sample table (Z_Down 30000 / Z_Safe 5000) must be accepted: " + sample.Detail);

        Assert(bus.WordWrites.Count == 0, "invalid slot table must not write D words");
    }

    static void SlotProcessFlagsWritten()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));
        var table = DefaultSlotTable();
        table[2] = new GantrySlotProcess(1200000, 30000, 0);

        var result = sink.PublishWithSlotProcess(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), table, TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "slot publish was not accepted: " + result.Detail);
        var flags = bus.BitWrites.Single(b => b.Head == GantryContract.SlotProcessFlagBase);
        Assert(flags.Bits.Length == GantryContract.SlotProcessFlagCount,
            $"flag write had {flags.Bits.Length} bits");
        for (int i = 0; i < flags.Bits.Length; i++)
            Assert(flags.Bits[i], $"M{160 + i} flag was {flags.Bits[i]}");
        for (int i = 0; i < GantryContract.SlotProcessFlagCount; i++)
            Assert(bus.Bit(160 + i), $"M{160 + i} was not set");

        var speed = bus.WordWrites.Single(w => w.Head == GantryContract.SlotSpeedBase);
        var zDown = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZDownBase);
        var zSafe = bus.WordWrites.Single(w => w.Head == GantryContract.SlotZSafeBase);
        Assert(speed.Words[4] == 0x4F80 && speed.Words[5] == 0x0012,
            $"D342/D343 speed was {speed.Words[4]:X4}/{speed.Words[5]:X4}");
        Assert(zDown.Words[4] == 0x7530 && zDown.Words[5] == 0,
            $"D358/D359 Z_Down was {zDown.Words[4]:X4}/{zDown.Words[5]:X4}");
        Assert(zSafe.Words[4] == 0 && zSafe.Words[5] == 0,
            $"Z_Safe=0 was not preserved at D374/D375");

        int speedOrder = bus.Order.IndexOf("word:" + GantryContract.SlotSpeedBase);
        int flagOrder = bus.Order.IndexOf("bit:" + GantryContract.SlotProcessFlagBase + ":True");
        int globalOrder = bus.Order.IndexOf("word:" + GantryContract.GlobalWordHead);
        int pulseOrder = bus.Order.IndexOf("bit:" + GantryContract.StartPulseBit + ":True");
        Assert(speedOrder >= 0 && flagOrder > speedOrder, "flags were not written after the slot tables");
        Assert(globalOrder > flagOrder, "global block was not zeroed after the flags");
        Assert(pulseOrder > globalOrder, "M1000 was raised before flags/global block");
    }

    static void GlobalPublishClearsFlags()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3),
            new GantryProcessLimits(3000000, 40000, 0), TimeSpan.FromSeconds(2));

        Assert(result.Accepted, "global publish was not accepted: " + result.Detail);
        var flags = bus.BitWrites.Where(b => b.Head == GantryContract.SlotProcessFlagBase).ToList();
        Assert(flags.Count == 1, $"expected one flag write, got {flags.Count}");
        Assert(flags[0].Bits.Length == 8 && flags[0].Bits.All(v => !v), "flags were not false x8");
        for (int i = 0; i < GantryContract.SlotProcessFlagCount; i++)
            Assert(!bus.Bit(160 + i), $"M{160 + i} was not cleared");

        int flagOrder = bus.Order.IndexOf("bit:" + GantryContract.SlotProcessFlagBase + ":False");
        int globalOrder = bus.Order.IndexOf("word:" + GantryContract.GlobalWordHead);
        int pulseOrder = bus.Order.IndexOf("bit:" + GantryContract.StartPulseBit + ":True");
        Assert(flagOrder >= 0 && globalOrder > flagOrder, "flags were not cleared before global values");
        Assert(pulseOrder > flagOrder, "M1000 was raised before the flags were cleared");

        var unchanged = new ScriptedBus { DoneAfterStart = true };
        var limits = new GantryProcessLimits(3000000, 40000, 0);
        unchanged.WriteWords(GantryContract.GlobalWordHead, Mc3eGantryPoseSink.BuildGlobalWords(limits));
        unchanged.WordWrites.Clear();
        unchanged.Order.Clear();
        var unchangedSink = new Mc3eGantryPoseSink(unchanged, TimeSpan.FromMilliseconds(5));
        var unchangedResult = unchangedSink.Publish(new GantryPose(1, 2, 3), limits, TimeSpan.FromSeconds(2));
        Assert(unchangedResult.Accepted, "unchanged-global publish was not accepted: " + unchangedResult.Detail);
        Assert(unchanged.BitWrites.Any(b => b.Head == GantryContract.SlotProcessFlagBase && b.Bits.All(v => !v)),
            "flags were not cleared when the global block already matched");
        Assert(!unchanged.WordWrites.Any(w => w.Head == GantryContract.GlobalWordHead),
            "global block should not be rewritten when it already matches");
    }

    static void GlobalSpeedZeroFailClosed()
    {
        var bus = new ScriptedBus { DoneAfterStart = true };
        var sink = new Mc3eGantryPoseSink(bus, TimeSpan.FromMilliseconds(5));

        var result = sink.Publish(new GantryPose(1, 2, 3),
            new GantryProcessLimits(0, 100, 50), TimeSpan.FromSeconds(1));

        Assert(!result.Accepted, "speed-0 global publish must be refused");
        Assert(result.Detail.Contains("Speed_Approach is 0"), "detail should explain the refusal: " + result.Detail);
        Assert(bus.WordWrites.Count == 0, "no D words may be written on the speed-0 refusal");
        Assert(bus.BitWrites.Count == 0, "no M bits may be written on the speed-0 refusal");
    }

    static void SlotProcessFlagsBuilder()
    {
        var table = DefaultSlotTable();
        var flags = Mc3eGantryPoseSink.BuildSlotProcessFlags(table);
        Assert(flags.Length == 8 && flags.All(v => v), "a complete per-slot table must mark all slots owned");

        table[0] = new GantrySlotProcess(1, 0, 0);
        flags = Mc3eGantryPoseSink.BuildSlotProcessFlags(table);
        Assert(flags.All(v => v), "mixed table must still mark every slot owned");
    }

    static void McStatusJobProcess()
    {
        var bus = new ScriptedBus();
        bus.WriteWords(GantryContract.JobSpeedWord, new ushort[] { 0x4F80, 0x0012, 0x7530, 0, 0x1388, 0 });

        var status = GantryMcStatus.Read(bus);
        Assert(status.JobSpeedApproach01MmMin == 1200000,
            $"JobSpeedApproach01MmMin was {status.JobSpeedApproach01MmMin}");
        Assert(status.JobZDown01Um == 30000, $"JobZDown01Um was {status.JobZDown01Um}");
        Assert(status.JobZSafe01Um == 5000, $"JobZSafe01Um was {status.JobZSafe01Um}");
    }

    static void ContractLiterals()
    {
        Assert(GantryContract.SlotSpeedBase == 340, $"SlotSpeedBase was {GantryContract.SlotSpeedBase}");
        Assert(GantryContract.SlotZDownBase == 356, $"SlotZDownBase was {GantryContract.SlotZDownBase}");
        Assert(GantryContract.SlotZSafeBase == 372, $"SlotZSafeBase was {GantryContract.SlotZSafeBase}");
        Assert(GantryContract.ProcessSlotStride == 2, $"ProcessSlotStride was {GantryContract.ProcessSlotStride}");
        Assert(GantryContract.ProcessSlotCount == 8, $"ProcessSlotCount was {GantryContract.ProcessSlotCount}");
        Assert(GantryContract.JobSpeedWord == 290, $"JobSpeedWord was {GantryContract.JobSpeedWord}");
        Assert(GantryContract.JobZDownWord == 292, $"JobZDownWord was {GantryContract.JobZDownWord}");
        Assert(GantryContract.JobZSafeWord == 294, $"JobZSafeWord was {GantryContract.JobZSafeWord}");
        Assert(GantryContract.PoseWordHead == 100 && GantryContract.GlobalWordHead == 106,
            "pose/global heads moved");
        Assert(GantryContract.SlotProcessFlagBase == 160,
            $"SlotProcessFlagBase was {GantryContract.SlotProcessFlagBase}");
        Assert(GantryContract.SlotProcessFlagCount == 8,
            $"SlotProcessFlagCount was {GantryContract.SlotProcessFlagCount}");
    }

    static void AssertThrows(Action action)
    {
        try
        {
            action();
        }
        catch (Exception)
        {
            return;
        }
        throw new Exception("expected an exception but none was thrown");
    }

    static void LimitsValidation()
    {
        Assert(!GantryProcessLimits.TryCreate(0, 100, 200, out _, out _), "speed 0 accepted");
        Assert(!GantryProcessLimits.TryCreate(GantryProcessLimits.MaxSpeedApproach01MmMin + 1, 100, 200, out _, out _),
            "speed above max accepted");
        Assert(!GantryProcessLimits.TryCreate(1000, -1, 200, out _, out _), "negative Z_Down accepted");
        Assert(!GantryProcessLimits.TryCreate(1000, 100, -1, out _, out _), "negative Z_Safe accepted");
        Assert(GantryProcessLimits.TryCreate(1000, 40000, 0, out _, out _), "PLC default 40000/0 rejected");
        Assert(!GantryProcessLimits.TryCreate(1000, 5000, 30000, out _, out _),
            "5000/30000 accepted though Z_Down < Z_Safe (master list says PASS; PLC rule says fail)");
        Assert(GantryProcessLimits.TryCreate(1000, 30000, 5000, out _, out _), "30000/5000 rejected");
        Assert(!GantryProcessLimits.TryCreate(1000, 30000, 40000, out _, out _), "Z_Down < Z_Safe accepted");
        Assert(GantryProcessLimits.TryCreate(1000, 0, 0, out _, out _), "0/0 (keep default) rejected");
        Assert(GantryProcessLimits.TryCreate(1000, 200, 200, out var ok, out _) && ok is not null,
            "valid limits rejected");
    }

    static void CommissioningUncalibrated()
    {
        var config = GantryCommissioningConfig.Uncalibrated();
        Assert(!config.IsCalibrated, "default must be uncalibrated");
        Assert(!config.TryBuildCalibration(out _, out string calError), "uncalibrated config built a calibration");
        Assert(calError.Contains(GantryCommissioningConfig.UncalibratedStatus), "error should say CHƯA HIỆU CHUẨN");
        Assert(!config.TryBuildLimits(out _, out _), "empty limits were accepted");
    }

    static void CommissioningRoundTrip()
    {
        string path = Path.Combine(Path.GetTempPath(), "gantry-commissioning-" + Guid.NewGuid().ToString("N") + ".json");
        try
        {
            var config = new GantryCommissioningConfig
            {
                Status = "ĐÃ HIỆU CHUẨN",
                OffsetXmm = 12.5,
                OffsetYmm = -3.25,
                ThetaOffsetDeg = 0.75,
                MirrorX = true,
                MirrorY = false,
                VerifiedBy = "operator-A",
                VerifiedUtc = new DateTime(2026, 11, 29, 8, 0, 0, DateTimeKind.Utc),
                SpeedApproach01MmMin = 1200000,
                ZDown01Um = 5000,
                ZSafe01Um = 3000,
                UseSlotProcess = true,
                Slots = new List<GantrySlotProcess>
                {
                    new(1200000, 30000, 5000),
                    GantrySlotProcess.KeepDefault,
                },
            };
            Assert(GantryCommissioningStore.TrySave(path, config, out string saveError), "save failed: " + saveError);

            var loaded = GantryCommissioningStore.Load(path, out string note);
            Assert(note.StartsWith("Loaded"), "load note was: " + note);
            Assert(loaded.IsCalibrated, "round-tripped config lost calibration");
            Assert(loaded.OffsetXmm == 12.5 && loaded.OffsetYmm == -3.25 && loaded.ThetaOffsetDeg == 0.75,
                "offsets changed in round-trip");
            Assert(loaded.MirrorX && !loaded.MirrorY, "mirror flags changed in round-trip");
            Assert(loaded.TryBuildCalibration(out var calibration, out _), "round-tripped calibration unusable");
            Assert(GantryPoseMapping.FromBelt(calibration, 0, 0, 10).Theta001Deg == 1075,
                "theta offset not applied after round-trip");
            Assert(loaded.TryBuildLimits(out var limits, out _) && limits!.SpeedApproach01MmMin == 1200000,
                "limits not restored");
            Assert(loaded.UseSlotProcess, "useSlotProcess not restored");
            Assert(loaded.TryBuildSlots(out var restoredSlots, out string slotError) && restoredSlots.Length == 8,
                "slots not restored: " + slotError);
            Assert(restoredSlots[0].SpeedApproach01MmMin == 1200000
                && restoredSlots[0].ZDown01Um == 30000
                && restoredSlots[0].ZSafe01Um == 5000,
                "slot 0 values changed in round-trip");
            Assert(restoredSlots[7].Equals(GantrySlotProcess.KeepDefault), "slot 7 was not padded with keep-default");
        }
        finally
        {
            try { File.Delete(path); } catch { }
        }
    }

    static void CommissioningBadFileBlocked()
    {
        string missing = Path.Combine(Path.GetTempPath(), "gantry-missing-" + Guid.NewGuid().ToString("N") + ".json");
        var absent = GantryCommissioningStore.Load(missing, out string note);
        Assert(!absent.IsCalibrated && note.Contains(GantryCommissioningConfig.UncalibratedStatus),
            "missing file did not stay uncalibrated");

        string bad = Path.Combine(Path.GetTempPath(), "gantry-bad-" + Guid.NewGuid().ToString("N") + ".json");
        try
        {
            File.WriteAllText(bad, "{ not json");
            var parsed = GantryCommissioningStore.Load(bad, out string badNote);
            Assert(!parsed.IsCalibrated, "malformed file produced a calibrated config");
            Assert(badNote.Contains("unreadable"), "malformed note was: " + badNote);
        }
        finally
        {
            try { File.Delete(bad); } catch { }
        }

        var unverified = new GantryCommissioningConfig
        {
            Status = GantryCommissioningConfig.UncalibratedStatus,
            OffsetXmm = 1,
            OffsetYmm = 2,
            ThetaOffsetDeg = 0,
            VerifiedBy = "operator-B",
            VerifiedUtc = new DateTime(2026, 11, 29, 0, 0, 0, DateTimeKind.Utc),
            SpeedApproach01MmMin = 100000,
            ZDown01Um = 100,
            ZSafe01Um = 200,
        };
        Assert(!unverified.IsCalibrated, "CHƯA HIỆU CHUẨN status was treated as calibrated");
        Assert(!unverified.TryBuildCalibration(out _, out _), "unverified config built a calibration");
    }

    static void CommissioningSlotsValidation()
    {
        var partialSpeed = new GantryCommissioningConfig
        {
            Slots = new List<GantrySlotProcess> { new(0, 100, 0) },
        };
        Assert(!partialSpeed.TryBuildSlots(out _, out string partialError), "Speed=0 partial slot accepted");
        Assert(partialError.Contains("Speed_Approach"), "error should name Speed_Approach: " + partialError);

        var shallow = new GantryCommissioningConfig
        {
            Slots = new List<GantrySlotProcess> { new(1000, 100, 200) },
        };
        Assert(!shallow.TryBuildSlots(out _, out string shallowError), "Z_Down<Z_Safe slot accepted");
        Assert(shallowError.Contains("shallower"), "error should explain Z order: " + shallowError);

        var valid = new GantryCommissioningConfig
        {
            Slots = new List<GantrySlotProcess> { new(1000, 200, 100), GantrySlotProcess.KeepDefault },
        };
        Assert(valid.TryBuildSlots(out var built, out _) && built.Length == 8,
            "valid partial table should pad to 8");
        Assert(built[0].ZDown01Um == 200 && built[0].ZSafe01Um == 100 && !built[1].HasOwnValues,
            "valid values or padding changed");
    }

    static void Assert(bool condition, string message)
    {
        if (!condition) throw new Exception(message);
    }

    sealed class ScriptedBus : IGantryPlcBus
    {
        readonly Dictionary<int, bool> _m = new();
        readonly Dictionary<int, ushort> _d = new();

        public readonly List<(ushort Head, ushort[] Words)> WordWrites = new();
        public readonly List<string> Order = new();
        public readonly List<(ushort Head, bool[] Bits)> BitWrites = new();

        public bool DoneAfterStart { get; init; }
        public bool ErrorAfterStart { get; init; }
        public bool RejectAtPulse { get; init; }
        public bool SilentAtPulse { get; init; }
        public ushort ErrorCode { get; init; }

        public ushort QueueTail => ReadWords(276, 1)[0];
        public ushort QueueMirror => ReadWords(202, 1)[0];
        public ushort Overflow => ReadWords(277, 1)[0];

        public void SetBit(int address, bool value) => _m[address] = value;
        public bool Bit(int address) => ReadBits((ushort)address, 1)[0];

        public ushort[] ReadWords(ushort headDevice, int count)
        {
            var result = new ushort[count];
            for (int i = 0; i < count; i++)
                result[i] = _d.TryGetValue(headDevice + i, out var value) ? value : (ushort)0;
            return result;
        }

        public bool[] ReadBits(ushort headDevice, int count)
        {
            var result = new bool[count];
            for (int i = 0; i < count; i++)
                result[i] = _m.TryGetValue(headDevice + i, out var value) && value;
            return result;
        }

        public void WriteWords(ushort headDevice, ushort[] words)
        {
            WordWrites.Add((headDevice, (ushort[])words.Clone()));
            Order.Add("word:" + headDevice);
            for (int i = 0; i < words.Length; i++)
                _d[headDevice + i] = words[i];
        }

        public void WriteBits(ushort headDevice, bool[] bits)
        {
            BitWrites.Add((headDevice, (bool[])bits.Clone()));
            Order.Add("bit:" + headDevice + ":" + (bits.Length > 0 && bits[0]));
            for (int i = 0; i < bits.Length; i++)
                _m[headDevice + i] = bits[i];

            if (headDevice != 1000 || bits.Length == 0 || !bits[0]) return;
            if (DoneAfterStart) _m[1001] = true;
            if (ErrorAfterStart)
            {
                _m[104] = true;
                _d[120] = ErrorCode;
                return;
            }
            if (RejectAtPulse)
            {
                _m[141] = true;
                _m[146] = true;
                _d[277] = (ushort)(_d.TryGetValue(277, out var o) ? o + 1 : 1);
                return;
            }
            if (SilentAtPulse) return;
            // PLC enqueues in one scan: slot, tail and count all advance.
            _d[276] = (ushort)(_d.TryGetValue(276, out var tail) ? tail + 1 : 1);
            _d[202] = (ushort)(_d.TryGetValue(202, out var mirror) ? mirror + 1 : 1);
        }
    }
}
