"""Offline acceptance tests for SCARA pick-on-fly model (G3-G7).

Run: python -m unittest Tools/scara/test_pick_on_fly_model.py -v
Fixtures are fictional values, not machine calibration.
"""

from __future__ import annotations

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(__file__))

from pick_on_fly_model import (  # noqa: E402
    FLAG_CALIBRATED,
    FLAG_ENCODER_VALID,
    FLAG_FRESH,
    FLAG_SLOT_VALID,
    ConveyorEnvelope,
    CycleController,
    Frame,
    FrameError,
    MotionRefused,
    SeqTracker,
    TrayAllocator,
    ik_2r,
)

ALL_FLAGS = FLAG_FRESH | FLAG_CALIBRATED | FLAG_ENCODER_VALID | FLAG_SLOT_VALID


def frame(seq: int = 1, product: int = 7, key: int = 1001,
          pick_x: int = 2_000_000, pick_y: int = 0,
          slot: int = 0, flags: int = ALL_FLAGS) -> Frame:
    return Frame(pick_x=pick_x, pick_y=pick_y, pick_theta=0,
                 product_id=product, track_key=key, encoder_count=1234,
                 flags=flags, seq=seq, place_slot=slot,
                 place_x=100_000, place_y=50_000, place_theta=0)


def envelope() -> ConveyorEnvelope:
    return ConveyorEnvelope(mm_per_count=0.1, direction=-1,
                            capture_to_start_s=0.05, belt_speed_mm_s=100.0,
                            reach_min_mm=0.0, reach_max_mm=460.0)


def tray() -> TrayAllocator:
    return TrayAllocator(rows=2, columns=3, pitch_x_mm=40.0, pitch_y_mm=30.0,
                         origin_x_mm=100.0, origin_y_mm=50.0)


class G3FrameTests(unittest.TestCase):
    def test_roundtrip_words(self) -> None:
        words = frame().to_words()
        self.assertEqual(len(words), 21)
        self.assertEqual(Frame.from_words(words), frame())

    def test_torn_checksum(self) -> None:
        words = frame().to_words()
        words[-1] ^= 1
        with self.assertRaises(FrameError) as ctx:
            Frame.from_words(words)
        self.assertEqual(ctx.exception.code, "E_CHECKSUM")

    def test_short_frame(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            Frame.from_words(frame().to_words()[:-1])
        self.assertEqual(ctx.exception.code, "E_LENGTH")

    def test_missing_flag(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(flags=ALL_FLAGS & ~FLAG_ENCODER_VALID)
        self.assertEqual(ctx.exception.code, "E_FLAGS")

    def test_bad_product(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(product=0)
        self.assertEqual(ctx.exception.code, "E_PRODUCT")

    def test_bad_seq(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(seq=0)
        self.assertEqual(ctx.exception.code, "E_SEQ")

    def test_bad_slot(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(slot=-1)
        self.assertEqual(ctx.exception.code, "E_SLOT")

    def test_duplicate_seq(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=1))
        tracker.complete(1)
        with self.assertRaises(FrameError) as ctx:
            tracker.accept(frame(seq=1))
        self.assertEqual(ctx.exception.code, "E_DUPLICATE")


class G4EnvelopeTests(unittest.TestCase):
    def test_unconfigured_refuses(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            ConveyorEnvelope().check(200.0, 0)
        self.assertEqual(ctx.exception.code, "E_UNCONFIGURED_ENVELOPE")

    def test_direction_right_to_left(self) -> None:
        env = envelope()
        self.assertAlmostEqual(env.predict_pick_x(100.0, 10), 99.0)

    def test_outside_reach(self) -> None:
        env = envelope()
        env.reach_max_mm = 150.0
        with self.assertRaises(MotionRefused) as ctx:
            env.check(200.0, 0)
        self.assertEqual(ctx.exception.code, "E_OUT_OF_ENVELOPE")


class G5SequenceTests(unittest.TestCase):
    def test_monotonic_ack_done(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=1))
        tracker.complete(1)
        tracker.accept(frame(seq=2))
        tracker.complete(2)
        self.assertEqual(tracker.done_seq, 2)

    def test_out_of_order_complete(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=1))
        with self.assertRaises(FrameError) as ctx:
            tracker.complete(2)
        self.assertEqual(ctx.exception.code, "E_OUT_OF_ORDER")

    def test_restart_resync(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=5))
        tracker.complete(5)
        tracker.restart()
        self.assertEqual((tracker.ack_seq, tracker.done_seq), (0, 0))
        tracker.accept(frame(seq=1))
        self.assertEqual(tracker.ack_seq, 1)


class G6TrayTests(unittest.TestCase):
    def test_zigzag_order(self) -> None:
        alloc = tray()
        expected = [(100.0, 50.0), (140.0, 50.0), (180.0, 50.0),
                    (180.0, 80.0), (140.0, 80.0), (100.0, 80.0)]
        for index, pose in enumerate(expected):
            got_index, got_pose = alloc.allocate(track_key=1000 + index)
            self.assertEqual(got_index, index)
            self.assertEqual(got_pose, pose)

    def test_duplicate_key_rejected(self) -> None:
        alloc = tray()
        alloc.allocate(track_key=1)
        with self.assertRaises(FrameError) as ctx:
            alloc.allocate(track_key=1)
        self.assertEqual(ctx.exception.code, "E_TRAY_DUPLICATE")

    def test_full_then_reset(self) -> None:
        alloc = tray()
        for key in range(6):
            alloc.allocate(track_key=key)
        with self.assertRaises(MotionRefused) as ctx:
            alloc.allocate(track_key=99)
        self.assertEqual(ctx.exception.code, "E_TRAY_FULL")
        alloc.reset()
        index, _ = alloc.allocate(track_key=99)
        self.assertEqual(index, 0)

    def test_unconfigured_refuses(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            TrayAllocator().allocate(track_key=1)
        self.assertEqual(ctx.exception.code, "E_TRAY_UNCONFIGURED")


class G7CycleTests(unittest.TestCase):
    def test_disarmed_by_default(self) -> None:
        ctl = CycleController()
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0)
        self.assertEqual(ctx.exception.code, "E_KIN_UNCALIBRATED")
        self.assertFalse(ctl.vacuum_commanded)

    def test_offsets_required(self) -> None:
        ctl = CycleController(kin_calibrated=True, runtime_approved=True,
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0)
        self.assertEqual(ctx.exception.code, "E_OFFSETS_UNSET")

    def test_runtime_approval_required(self) -> None:
        ctl = CycleController(kin_calibrated=True, joint_offsets_deg=(0.0, 0.0, 200.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0)
        self.assertEqual(ctx.exception.code, "E_NOT_APPROVED")

    def test_joint_limit(self) -> None:
        ctl = CycleController(kin_calibrated=True, runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0)
        self.assertEqual(ctx.exception.code, "E_JOINT_LIMIT")

    def test_happy_path_no_pick_success_claim(self) -> None:
        ctl = CycleController(kin_calibrated=True, runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 200.0),
                              envelope=envelope(), tray=tray())
        self.assertEqual(ctl.step(frame(), 0), 80)
        self.assertTrue(ctl.vacuum_commanded)
        self.assertFalse(hasattr(ctl, "pick_success"))
        self.assertNotIn("success", " ".join(ctl.events))
        self.assertEqual(ctl.sequence.done_seq, 1)

    def test_ik_reach_far(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            ik_2r(500.0, 0.0)
        self.assertEqual(ctx.exception.code, "E_REACH_FAR")


if __name__ == "__main__":
    unittest.main(verbosity=2)
