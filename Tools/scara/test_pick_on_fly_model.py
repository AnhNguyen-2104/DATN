"""Offline acceptance tests for SCARA pick-on-fly model (G3-G7, CP4).

Run: python -m unittest Tools.scara.test_pick_on_fly_model -v
Fixtures are fictional values, not machine calibration.
"""

from __future__ import annotations

from dataclasses import replace
from unittest import mock
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(__file__))


from pick_on_fly_model import (  # noqa: E402
    CONFIG_MAGIC,
    CONFIG_WORDS,
    ERROR_CODES,
    FLAG_CALIBRATED,
    FLAG_ENCODER_VALID,
    FLAG_FRESH,
    FLAG_SLOT_VALID,
    FLAG_VERSION_1,
    STATE_ARRIVE,
    STATE_DESCEND,
    STATE_IDLE,
    STATE_LIFT,
    STATE_MOVE,
    STATE_PLACE_DESCEND,
    STATE_PLACE_PLANNED,
    STATE_PLAN,
    STATE_RECOVERY,
    STATE_TRAVERSE,
    STATE_VACUUM,
    STATE_WAIT_POSE,
    ST_BUSY,
    ST_FAULT,
    ST_READY,
    ST_TRAY_RESET,
    ST_VACUUM_COMMANDED,
    AxisSpeedLimits,
    ConveyorEnvelope,
    CycleController,
    EncoderBridge,
    Frame,
    FrameError,
    MotionRefused,
    SeqTracker,
    StageBlock,
    Station02Fsm,
    Status,
    TrayAllocator,
    WpfConfigBlock,
    _check_axis_speeds,
    check_axis_speeds,
    ik_2r,
    Kinematics,
    plc_ik_2r,
    read_snapshot,
)

ALL_FLAGS = (FLAG_FRESH | FLAG_CALIBRATED | FLAG_ENCODER_VALID
             | FLAG_SLOT_VALID | FLAG_VERSION_1)
MAX_AGE_MS = 300


def frame(seq: int = 1, product: int = 7, key: int = 1001,
          pick_x: int = 2_400_000, pick_y: int = 0,
          slot: int = 0, flags: int = ALL_FLAGS,
          capture_ms: int = 10_000, epoch: int = 1,
          place_x: int = 2_000_000, place_y: int = 0) -> Frame:
    return Frame(pick_x=pick_x, pick_y=pick_y, pick_theta=0,
                 product_id=product, track_key=key, encoder_count=1234,
                 flags=flags, seq=seq, place_slot=slot,
                 place_x=place_x, place_y=place_y, place_theta=0,
                 capture_ms=capture_ms, epoch=epoch)


def envelope() -> ConveyorEnvelope:
    return ConveyorEnvelope(mm_per_count=0.1, direction=-1,
                            capture_to_start_s=0.05, belt_speed_mm_s=100.0,
                            reach_min_mm=0.0, reach_max_mm=460.0,
                            max_latency_s=0.2, encoder_max_age_ms=50)


def tray() -> TrayAllocator:
    return TrayAllocator(rows=2, columns=3, pitch_x_mm=40.0, pitch_y_mm=30.0,
                         origin_x_mm=200.0, origin_y_mm=0.0)


def calibrated_kin() -> Kinematics:
    """ARBITRARY math fixture, NOT machine geometry.

    The real HOME geometry is unknown (owner 2026-12-02: not straight, no
    numeric angle). These angles exist only to exercise fk/ik roundtrip.
    """
    return Kinematics(shoulder_home_deg=-72.0, elbow_home_deg=37.0,
                      elbow_sign=1, calibrated=True)


def fsm_config(**overrides) -> WpfConfigBlock:
    values = dict(
        ver=1,
        magic=CONFIG_MAGIC,
        cfg_epoch=1,
        kin_cal=1,
        elbow_sign=1,
        shoulder_home=-7_200_000,
        elbow_home=3_700_000,
        l1=2_300_000,
        l2=2_300_000,
        mm_per_count_nm=100_000,
        enc_dir=-1,
        enc_bridge_valid=1,
        enc_bridge_epoch=1,
        enc_bridge_enable=1,
        enc_max_age_ms=50,
        frame_max_age_ms=300,
        capture_to_start_ms=50,
        latency_max_ms=200,
        belt_speed=1000,
        reach_min=0,
        reach_max=4_600_000,
        speed1=180_000,
        speed2=180_000,
        speed3=180_000,
        speed4=100_000,
        tray_rows=2,
        tray_cols=3,
        pitch_x=400_000,
        pitch_y=300_000,
        origin_x=2_000_000,
        origin_y=0,
        tray_angle=0,
        tray_mode=1,
        vac_dwell_ms=0,
        vac_fb_enable=0,
        vac_fb_timeout_ms=0,
        pick_z=0,
        lift_z=100_000,
        place_z=0,
        j4_max=2_300_000,
        ik_tol=100,
        tray_tol=100,
        cycle_ms=1000,
        stage_enable=1,
        clock_domain_verified=False,
    )
    values.update(overrides)
    return WpfConfigBlock(**values)


def make_fsm(**overrides) -> Station02Fsm:
    return Station02Fsm(cfg=fsm_config(**overrides),
                        encoder=EncoderBridge(enc_now=1234, enc_seq=1,
                                              enc_epoch=1, enc_flags=0x0001,
                                              enc_age_ms=0),
                        runtime_approved=True, safety_ready=True,
                        arm_motion=True, math_approved=True)


def run_to_move(fsm: Station02Fsm) -> None:
    assert fsm.start() == STATE_WAIT_POSE
    assert fsm.receive_frame(frame(), 0, 0, liveness_ticks=0) == STATE_PLAN
    assert fsm.plan() == STATE_MOVE


class G3FrameTests(unittest.TestCase):
    def test_roundtrip_words(self) -> None:
        words = frame().to_words()
        self.assertEqual(len(words), 24)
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

    def test_version_one_in_high_byte(self) -> None:
        words = frame().to_words()
        self.assertEqual(words[11] >> 8, 1)
        self.assertEqual(Frame.from_words(words).flags & 0xFF,
                         ALL_FLAGS & 0xFF)

    def test_version_zero_normalized_to_one(self) -> None:
        words = frame(flags=ALL_FLAGS & ~FLAG_VERSION_1).to_words()
        self.assertEqual(words[11] >> 8, 1)
        got = Frame.from_words(words)
        self.assertEqual(got.flags >> 8, 1)

    def test_version_zero_wire_normalized_on_read(self) -> None:
        words = frame().to_words()
        words[11] &= 0xFF
        words[23] = sum(words[:23]) & 0xFFFF
        got = Frame.from_words(words)
        self.assertEqual(got.flags >> 8, 1)
        self.assertEqual(got.flags & 0xFF, ALL_FLAGS & 0xFF)

    def test_version_three_rejected(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(flags=(ALL_FLAGS & 0xFF) | (3 << 8))
        self.assertEqual(ctx.exception.code, "E_VERSION")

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

    def test_bad_capture_ts(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(capture_ms=0)
        self.assertEqual(ctx.exception.code, "E_CAPTURE_TS")

    def test_capture_ms_unsigned_high_bit(self) -> None:
        high = frame(capture_ms=0x80000100)
        words = high.to_words()
        self.assertEqual(len(words), 24)
        self.assertEqual(Frame.from_words(words), high)
        self.assertEqual(Frame.from_words(words).capture_ms, 0x80000100)

    def test_product_id_and_seq_u16_bounds(self) -> None:
        f = frame(seq=65535, product=65535, capture_ms=0xFFFFFFFF)
        got = Frame.from_words(f.to_words())
        self.assertEqual(got.seq, 65535)
        self.assertEqual(got.product_id, 65535)
        self.assertEqual(got.capture_ms, 0xFFFFFFFF)
        with self.assertRaises(FrameError):
            frame(product=65536)
        with self.assertRaises(FrameError):
            frame(seq=65536)

    def test_duplicate_seq(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=1))
        tracker.complete(1)
        with self.assertRaises(FrameError) as ctx:
            tracker.accept(frame(seq=1))
        self.assertEqual(ctx.exception.code, "E_DUPLICATE")

    def test_age_boundaries(self) -> None:
        f = frame(capture_ms=10_000)
        f.check_fresh(10_299, MAX_AGE_MS)
        f.check_fresh(10_300, MAX_AGE_MS)
        with self.assertRaises(FrameError) as ctx:
            f.check_fresh(10_301, MAX_AGE_MS)
        self.assertEqual(ctx.exception.code, "E_STALE")

    def test_clock_backwards(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            frame(capture_ms=10_000).check_fresh(9_999, MAX_AGE_MS)
        self.assertEqual(ctx.exception.code, "E_CLOCK")

    def test_wire_freshness_wraps(self) -> None:
        f = frame(capture_ms=0xFFFFFF00)
        f.check_fresh_wire(0x00000010, MAX_AGE_MS)
        with self.assertRaises(FrameError) as ctx:
            f.check_fresh_wire(0x00000130, MAX_AGE_MS)
        self.assertEqual(ctx.exception.code, "E_STALE")

    def test_wire_freshness_future_clock(self) -> None:
        f = frame(capture_ms=0xFFFFFF00)
        with self.assertRaises(FrameError) as ctx:
            f.check_fresh_wire(0xFFFFF000, MAX_AGE_MS)
        self.assertEqual(ctx.exception.code, "E_CLOCK")

    def test_double_read_stable(self) -> None:
        words = frame().to_words()
        got = read_snapshot(lambda: words, 10_100, MAX_AGE_MS)
        self.assertEqual(got, frame())

    def test_double_read_mixed_frames_rejected(self) -> None:
        older = frame(seq=1).to_words()
        newer = frame(seq=2).to_words()
        reads = iter([older, newer])
        with self.assertRaises(FrameError) as ctx:
            read_snapshot(lambda: next(reads), 10_100, MAX_AGE_MS)
        self.assertEqual(ctx.exception.code, "E_UNSTABLE")


class G4EnvelopeTests(unittest.TestCase):
    def test_unconfigured_refuses(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            ConveyorEnvelope().check(200.0, 0, 0)
        self.assertEqual(ctx.exception.code, "E_UNCONFIGURED_ENVELOPE")

    def test_counts_age_is_required(self) -> None:
        with self.assertRaises(TypeError):
            envelope().check(200.0, 0)  # type: ignore[call-arg]

    def test_counts_age_none_or_negative(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            envelope().check(200.0, 0, None)  # type: ignore[arg-type]
        self.assertEqual(ctx.exception.code, "E_ENCODER_STALE")
        with self.assertRaises(MotionRefused) as ctx:
            envelope().check(200.0, 0, -1)
        self.assertEqual(ctx.exception.code, "E_ENCODER_STALE")

    def test_reach_unset_until_configured(self) -> None:
        env = ConveyorEnvelope(mm_per_count=0.1, direction=-1,
                               capture_to_start_s=0.05,
                               belt_speed_mm_s=100.0, max_latency_s=0.2,
                               encoder_max_age_ms=50)
        self.assertFalse(env.configured())
        with self.assertRaises(MotionRefused) as ctx:
            env.check(200.0, 0, 0)
        self.assertEqual(ctx.exception.code, "E_UNCONFIGURED_ENVELOPE")

    def test_direction_right_to_left(self) -> None:
        self.assertAlmostEqual(envelope().predict_pick_x(100.0, 10), 99.0)

    def test_latency_budget(self) -> None:
        env = envelope()
        env.capture_to_start_s = 0.25
        with self.assertRaises(MotionRefused) as ctx:
            env.check(200.0, 0, 0)
        self.assertEqual(ctx.exception.code, "E_LATENCY")

    def test_encoder_age(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            envelope().check(200.0, 0, counts_age_ms=51)
        self.assertEqual(ctx.exception.code, "E_ENCODER_STALE")

    def test_outside_reach(self) -> None:
        env = envelope()
        env.reach_max_mm = 150.0
        with self.assertRaises(MotionRefused) as ctx:
            env.check_reach(200.0, 0.0)
        self.assertEqual(ctx.exception.code, "E_OUT_OF_ENVELOPE")

    def test_x_outside_window_accepted_by_annulus(self) -> None:
        env = envelope()
        env.reach_min_mm = 100.0
        env.reach_max_mm = 400.0
        self.assertAlmostEqual(env.check(-50.0, 0, 0), -50.0)

    def test_negative_count_delta_rejected(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            envelope().check(200.0, -1, 0)
        self.assertEqual(ctx.exception.code, "E_ENCODER")

    def test_radial_reach_helper(self) -> None:
        env = envelope()
        env.reach_min_mm = 190.0
        env.reach_max_mm = 210.0
        self.assertAlmostEqual(env.check_reach(0.0, 200.0), 200.0)
        with self.assertRaises(MotionRefused) as ctx:
            env.check_reach(150.0, 0.0)
        self.assertEqual(ctx.exception.code, "E_OUT_OF_ENVELOPE")

    def test_boundary_inclusive(self) -> None:
        env = envelope()
        env.reach_max_mm = 200.0
        self.assertAlmostEqual(env.check_reach(200.0, 0.0), 200.0)

    def test_invalid_direction(self) -> None:
        env = envelope()
        env.direction = 0
        with self.assertRaises(MotionRefused) as ctx:
            env.check(200.0, 0, 0)
        self.assertEqual(ctx.exception.code, "E_UNCONFIGURED_ENVELOPE")


class EncoderBridgeTests(unittest.TestCase):
    def bridge(self, **overrides) -> EncoderBridge:
        values = dict(enc_now=1000, enc_seq=4, enc_epoch=2,
                      enc_flags=0x0001, enc_age_ms=10)
        values.update(overrides)
        return EncoderBridge(**values)

    def test_roundtrip_words(self) -> None:
        enc = self.bridge(enc_now=-13579)
        words = enc.to_words()
        self.assertEqual(len(words), 6)
        self.assertEqual(EncoderBridge.from_words(words), enc)

    def test_bad_length(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            EncoderBridge.from_words([0] * 5)
        self.assertEqual(ctx.exception.code, "E_ENCODER_LENGTH")

    def test_valid_flags_epoch_and_age(self) -> None:
        self.bridge().check(2, 50)
        with self.assertRaises(MotionRefused) as ctx:
            self.bridge(enc_flags=0x0002).check(2, 50)
        self.assertEqual(ctx.exception.code, "E_ENCODER")
        with self.assertRaises(MotionRefused) as ctx:
            self.bridge().check(3, 50)
        self.assertEqual(ctx.exception.code, "E_ENCODER")
        with self.assertRaises(MotionRefused) as ctx:
            self.bridge(enc_age_ms=51).check(2, 50)
        self.assertEqual(ctx.exception.code, "E_ENCODER_STALE")

    def test_signed_delta_rejects_backward_and_rollover(self) -> None:
        self.assertEqual(EncoderBridge.signed_delta(10, 4), 6)
        for now, previous in ((4, 5), (0x80000010, 0x7FFFFFF0),
                              (0x00000010, 0xFFFFFFF0)):
            with self.assertRaises(MotionRefused) as ctx:
                self.bridge(enc_now=now).delta_since(previous)
            self.assertEqual(ctx.exception.code, "E_ENCODER")
        with self.assertRaises(MotionRefused) as ctx:
            self.bridge(enc_now=4).delta_since(5)
        self.assertEqual(ctx.exception.code, "E_ENCODER")

    def test_idle_when_moving_rejected(self) -> None:
        enc = self.bridge()
        with self.assertRaises(MotionRefused) as ctx:
            enc.check_moving(enc.enc_now, enc.enc_seq, True, 100, 50)
        self.assertEqual(ctx.exception.code, "E_ENCODER_STALE")
        enc.check_moving(enc.enc_now, enc.enc_seq, False, 100, 50)
        enc.check_moving(enc.enc_now - 1, enc.enc_seq, True, 100, 50)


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

    def test_restart_epoch_resync(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=5))
        tracker.complete(5)
        tracker.restart()
        self.assertEqual((tracker.epoch, tracker.ack_seq, tracker.done_seq),
                         (2, 0, 0))
        self.assertEqual(tracker.last_seq, 0)
        tracker.accept(frame(seq=1, epoch=2))
        self.assertEqual(tracker.ack_seq, 1)

    def test_stale_epoch_rejected(self) -> None:
        tracker = SeqTracker(epoch=2)
        with self.assertRaises(FrameError) as ctx:
            tracker.accept(frame(seq=1, epoch=1))
        self.assertEqual(ctx.exception.code, "E_EPOCH")

    def test_duplicate_after_reconnect(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=1))
        tracker.complete(1)
        with self.assertRaises(FrameError) as ctx:
            tracker.accept(frame(seq=1))
        self.assertEqual(ctx.exception.code, "E_DUPLICATE")

    def test_monotonic_before_complete(self) -> None:
        tracker = SeqTracker()
        tracker.accept(frame(seq=2))
        with self.assertRaises(FrameError) as ctx:
            tracker.accept(frame(seq=2))
        self.assertEqual(ctx.exception.code, "E_DUPLICATE")
        with self.assertRaises(FrameError) as ctx:
            tracker.accept(frame(seq=1))
        self.assertEqual(ctx.exception.code, "E_DUPLICATE")


class G6TrayTests(unittest.TestCase):
    def test_zigzag_order(self) -> None:
        alloc = tray()
        expected = [(200.0, 0.0), (240.0, 0.0), (280.0, 0.0),
                    (280.0, 30.0), (240.0, 30.0), (200.0, 30.0)]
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

    def test_epoch_invalidates_pending_slots(self) -> None:
        alloc = tray()
        alloc.on_epoch(1)
        alloc.allocate(track_key=42)
        alloc.on_epoch(2)
        index, _ = alloc.allocate(track_key=42)
        self.assertEqual(index, 0)

    def test_angle_must_be_zero(self) -> None:
        alloc = TrayAllocator(rows=2, columns=3, pitch_x_mm=40.0,
                              pitch_y_mm=30.0, angle_deg=5.0)
        with self.assertRaises(MotionRefused) as ctx:
            alloc.allocate(track_key=1)
        self.assertEqual(ctx.exception.code, "E_TRAY_ANGLE_UNSUPPORTED")
        with self.assertRaises(MotionRefused) as ctx:
            alloc.validate_slot(0, 200.0, 0.0, 1, 0.01)
        self.assertEqual(ctx.exception.code, "E_TRAY_ANGLE_UNSUPPORTED")

    def test_validate_slot_tracks_duplicates(self) -> None:
        alloc = tray()
        alloc.validate_slot(0, 200.0, 0.0, 1, 0.01)
        alloc.mark_done(0, 1)
        with self.assertRaises(MotionRefused) as ctx:
            alloc.validate_slot(0, 200.0, 0.0, 1, 0.01)
        self.assertEqual(ctx.exception.code, "E_TRAY_DUPLICATE")
        with self.assertRaises(MotionRefused) as ctx:
            alloc.validate_slot(0, 200.0, 0.0, 2, 0.01)
        self.assertEqual(ctx.exception.code, "E_TRAY_DUPLICATE")
        with self.assertRaises(MotionRefused) as ctx:
            alloc.validate_slot(1, 200.0, 0.0, 3, 0.01)
        self.assertEqual(ctx.exception.code, "E_TRAY")
        with self.assertRaises(MotionRefused) as ctx:
            alloc.validate_slot(6, 200.0, 0.0, 4, 0.01)
        self.assertEqual(ctx.exception.code, "E_SLOT")

    def test_validate_slot_accepts_serpentine_pose(self) -> None:
        alloc = tray()
        alloc.validate_slot(3, 280.0, 30.0, 7, 0.01)


class WpfConfigBlockTests(unittest.TestCase):
    def test_roundtrip_words_and_checksum(self) -> None:
        cfg = fsm_config(clock_domain_verified=True)
        words = cfg.to_words()
        self.assertEqual(len(words), CONFIG_WORDS)
        self.assertEqual(words[2], sum(words[3:]) & 0xFFFF)
        self.assertEqual(WpfConfigBlock.from_words(words), cfg)

    def test_checksum_tamper(self) -> None:
        words = fsm_config().to_words()
        words[2] ^= 1
        with self.assertRaises(FrameError) as ctx:
            WpfConfigBlock.from_words(words)
        self.assertEqual(ctx.exception.code, "E_CONFIG_CHECKSUM")

    def test_clock_domain_default_false(self) -> None:
        self.assertFalse(fsm_config().clock_domain_verified)

    def test_clock_domain_raw_two_rejected(self) -> None:
        words = fsm_config().to_words()
        words[76] = 2
        words[2] = sum(words[3:]) & 0xFFFF
        with self.assertRaises(FrameError) as ctx:
            WpfConfigBlock.from_words(words)
        self.assertEqual(ctx.exception.code, "E_CONFIG")

    def test_mm_per_count_nm_conversion(self) -> None:
        self.assertAlmostEqual(fsm_config().mm_per_count_mm, 0.1)

    def test_tray_angle_must_be_zero(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            fsm_config(tray_angle=1).validate()
        self.assertEqual(ctx.exception.code, "E_CONFIG")

    def test_j4_max_cap(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            fsm_config(j4_max=2_300_001).validate()
        self.assertEqual(ctx.exception.code, "E_CONFIG")

    def test_epoch_mismatch(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            fsm_config().check_epoch(2)
        self.assertEqual(ctx.exception.code, "E_EPOCH")

    def test_unsigned_timing_fields_preserve_high_bit(self) -> None:
        cfg = fsm_config(capture_to_start_ms=0x8001,
                         latency_max_ms=0xFFFE,
                         vac_dwell_ms=0xFFFF,
                         vac_fb_timeout_ms=0x8000,
                         cycle_ms=0x8002)
        got = WpfConfigBlock.from_words(cfg.to_words())
        self.assertEqual(got.capture_to_start_ms, 0x8001)
        self.assertEqual(got.latency_max_ms, 0xFFFE)
        self.assertEqual(got.vac_dwell_ms, 0xFFFF)
        self.assertEqual(got.vac_fb_timeout_ms, 0x8000)
        self.assertEqual(got.cycle_ms, 0x8002)


class StageBlockTests(unittest.TestCase):
    def test_roundtrip_negative_values(self) -> None:
        stage = StageBlock(seq=5, phase=3, mode=1, slot=4, j1=-12346,
                           j2=67890, j3=-2, j4=2_300_000, pred_x=-1,
                           cycle_ms=1000, valid=1, epoch=2)
        words = stage.to_words()
        self.assertEqual(len(words), 24)
        self.assertEqual(StageBlock.from_words(words), stage)

    def test_signed_split_matches_plc_floor(self) -> None:
        words = StageBlock(seq=1, phase=1, j1=-1, epoch=1).to_words()
        self.assertEqual((words[4], words[5]), (0xFFFF, 0xFFFF))

    def test_checksum_tamper(self) -> None:
        words = StageBlock(seq=1, phase=1, epoch=1).to_words()
        words[23] ^= 1
        with self.assertRaises(FrameError) as ctx:
            StageBlock.from_words(words)
        self.assertEqual(ctx.exception.code, "E_STAGE_CHECKSUM")

    def test_phase_range(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            StageBlock(seq=1, phase=6, epoch=1).validate()
        self.assertEqual(ctx.exception.code, "E_STAGE")


class PlcIkTests(unittest.TestCase):
    def test_matches_fixture_fk(self) -> None:
        kin = calibrated_kin()
        for x, y in ((200.0, 0.0), (240.0, 0.0), (-100.0, 100.0)):
            j1, j2, j3 = plc_ik_2r(
                x, y, shoulder_home_deg=-72.0, elbow_home_deg=37.0,
                elbow_sign=1, ik_tol_mm=0.01, math_verified=True)
            fx, fy = kin.fk(j1, j2, j3)
            self.assertAlmostEqual(fx, x, delta=0.001)
            self.assertAlmostEqual(fy, y, delta=0.001)

    def test_math_gate(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            plc_ik_2r(200.0, 0.0, shoulder_home_deg=-72.0,
                      elbow_home_deg=37.0, elbow_sign=1,
                      math_verified=False)
        self.assertEqual(ctx.exception.code, "E_MATH_NOT_VERIFIED")

    def test_reach_far(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            plc_ik_2r(500.0, 0.0, shoulder_home_deg=-72.0,
                      elbow_home_deg=37.0, elbow_sign=1, math_verified=True)
        self.assertEqual(ctx.exception.code, "E_REACH_FAR")


class G7CycleTests(unittest.TestCase):
    def test_disarmed_by_default(self) -> None:
        ctl = CycleController()
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0, 0)
        self.assertEqual(ctx.exception.code, "E_KIN_UNCALIBRATED")
        self.assertFalse(ctl.vacuum_commanded)

    def test_offsets_required(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0, 0)
        self.assertEqual(ctx.exception.code, "E_OFFSETS_UNSET")

    def test_runtime_approval_required(self) -> None:
        ctl = CycleController(kin=calibrated_kin(),
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0, 0)
        self.assertEqual(ctx.exception.code, "E_NOT_APPROVED")

    def test_joint_limit(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 200.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(), 0, 0)
        self.assertEqual(ctx.exception.code, "E_JOINT_LIMIT")

    def test_place_out_of_reach(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(place_x=5_000_000), 0, 0)
        self.assertEqual(ctx.exception.code, "E_OUT_OF_ENVELOPE")

    def test_place_slot_capacity(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(slot=6), 0, 0)
        self.assertEqual(ctx.exception.code, "E_SLOT")

    def test_place_pose_must_match_tray(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        with self.assertRaises(MotionRefused) as ctx:
            ctl.step(frame(place_x=2_400_000), 0, 0)
        self.assertEqual(ctx.exception.code, "E_TRAY")

    def test_vacuum_cleared_when_faulting(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        ctl.step(frame(seq=1), 0, 0)
        self.assertTrue(ctl.vacuum_commanded)
        with self.assertRaises(MotionRefused):
            ctl.step(frame(seq=2, key=2002, place_x=5_000_000), 0, 0)
        self.assertFalse(ctl.vacuum_commanded)
        self.assertEqual(ctl.state, 99)

    def test_happy_path_no_pick_success_claim(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        self.assertEqual(ctl.step(frame(), 0, 0), STATE_PLACE_PLANNED)
        self.assertTrue(ctl.vacuum_commanded)
        self.assertFalse(hasattr(ctl, "pick_success"))
        joined = " ".join(ctl.events)
        self.assertNotIn("success", joined)
        self.assertNotIn("placed", joined)
        self.assertIn("place_planned", joined)
        self.assertEqual(ctl.sequence.done_seq, 1)

    def test_requested_slot_is_reported(self) -> None:
        ctl = CycleController(kin=calibrated_kin(), runtime_approved=True,
                              joint_offsets_deg=(0.0, 0.0, 0.0),
                              envelope=envelope(), tray=tray())
        self.assertEqual(ctl.step(
            frame(slot=3, place_x=2_800_000, place_y=300_000), 0, 0),
            STATE_PLACE_PLANNED)
        self.assertIn("slot=3 pose=(280.0, 30.0)", ctl.events[-1])

    def test_ik_reach_far(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            ik_2r(500.0, 0.0, calibrated_kin())
        self.assertEqual(ctx.exception.code, "E_REACH_FAR")


class KinematicsTests(unittest.TestCase):
    """HOME geometry is unknown: nothing may work until calibrated."""

    def test_uncalibrated_refuses_fk_and_ik(self) -> None:
        kin = Kinematics()
        with self.assertRaises(MotionRefused) as ctx:
            kin.home_xy()
        self.assertEqual(ctx.exception.code, "E_KIN_UNCALIBRATED")
        with self.assertRaises(MotionRefused) as ctx:
            ik_2r(100.0, 0.0)
        self.assertEqual(ctx.exception.code, "E_KIN_UNCALIBRATED")

    def test_calibrated_but_geometry_unset(self) -> None:
        kin = Kinematics(calibrated=True)
        with self.assertRaises(MotionRefused) as ctx:
            kin.home_xy()
        self.assertEqual(ctx.exception.code, "E_HOME_GEOMETRY_UNSET")

    def test_calibrated_but_sign_unset(self) -> None:
        kin = Kinematics(shoulder_home_deg=-72.0, elbow_home_deg=37.0,
                         calibrated=True)
        with self.assertRaises(MotionRefused) as ctx:
            kin.home_xy()
        self.assertEqual(ctx.exception.code, "E_HOME_GEOMETRY_UNSET")

    def test_home_roundtrip(self) -> None:
        kin = calibrated_kin()
        hx, hy = kin.home_xy()
        j1, j2, j3 = kin.ik(hx, hy, 0.0)
        self.assertAlmostEqual(j1, 0.0)
        self.assertAlmostEqual(j2, 0.0, places=6)
        self.assertAlmostEqual(j3, 0.0, places=6)

    def test_roundtrip_grid(self) -> None:
        kin = calibrated_kin()
        for j1 in (0.0, 30.0, 90.0):
            for j2 in (10.0, 40.0, 70.0):
                for j3 in (0.0, 20.0, 37.0):
                    x, y = kin.fk(j1, j2, j3)
                    rj1, rj2, rj3 = kin.ik(x, y, j1)
                    self.assertAlmostEqual(rj2, j2, places=6)
                    self.assertAlmostEqual(rj3, j3, places=6)


class G4SpeedTests(unittest.TestCase):
    def test_within_limits(self) -> None:
        check_axis_speeds((10.0, 20.0, 5.0), 2.0, 1.0,
                          AxisSpeedLimits((30.0, 30.0, 30.0), 5.0))

    def test_partner_axis_over_limit(self) -> None:
        with self.assertRaises(MotionRefused) as ctx:
            check_axis_speeds((10.0, 40.0, 5.0), 2.0, 1.0,
                              AxisSpeedLimits((30.0, 30.0, 30.0), 5.0))
        self.assertEqual(ctx.exception.code, "E_AXIS_SPEED")

    def test_zero_cycle_and_unset_limit(self) -> None:
        limits = AxisSpeedLimits((30.0, 30.0, 30.0), 5.0)
        with self.assertRaises(MotionRefused) as ctx:
            check_axis_speeds((1.0, 1.0, 1.0), 0.0, 0.0, limits)
        self.assertEqual(ctx.exception.code, "E_CYCLE_TIME")
        with self.assertRaises(MotionRefused) as ctx:
            check_axis_speeds((1.0, 1.0, 1.0), 0.0, 1.0,
                              AxisSpeedLimits((30.0, 30.0, 30.0), 0.0))
        self.assertEqual(ctx.exception.code, "E_SPEED_LIMIT_UNSET")

    def test_internal_check_axis_speeds_four_segments_j1_to_j4(self) -> None:
        cfg = fsm_config(speed1=10_000, speed2=10_000,
                         speed3=10_000, speed4=10_000, cycle_ms=1000)
        ok = (0, 0, 0, 0)
        _check_axis_speeds(cfg, ok, ok, ok)
        for axis in range(4):
            step = 1_500_000 if axis < 3 else 150_000
            pick_over = tuple(step if i == axis else 0 for i in range(4))
            lift_over = tuple(step if i == axis else 0 for i in range(4))
            with self.assertRaises(MotionRefused) as ctx:
                _check_axis_speeds(cfg, pick_over, ok, ok)
            self.assertEqual(ctx.exception.code, "E_AXIS_SPEED")
            with self.assertRaises(MotionRefused) as ctx:
                _check_axis_speeds(cfg, ok, lift_over, ok)
            self.assertEqual(ctx.exception.code, "E_AXIS_SPEED")
            with self.assertRaises(MotionRefused) as ctx:
                _check_axis_speeds(cfg, ok, ok, lift_over)
            self.assertEqual(ctx.exception.code, "E_AXIS_SPEED")
            with self.assertRaises(MotionRefused) as ctx:
                _check_axis_speeds(cfg, pick_over, lift_over, ok)
            self.assertEqual(ctx.exception.code, "E_AXIS_SPEED")


class G8StatusBlockTests(unittest.TestCase):
    def test_roundtrip(self) -> None:
        status = Status(state=82, error=0, ack_seq=3, done_seq=3,
                        slot_done=5, flags=ST_VACUUM_COMMANDED, epoch=7)
        words = status.to_words()
        self.assertEqual(len(words), 7)
        self.assertEqual(Status.from_words(words), status)

    def test_length_and_word_range(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            Status.from_words([0] * 6)
        self.assertEqual(ctx.exception.code, "E_STATUS_LENGTH")
        with self.assertRaises(FrameError) as ctx:
            Status.from_words([0, 0, 0, 0, 0, 0, -1])
        self.assertEqual(ctx.exception.code, "E_WORD_RANGE")

    def test_unknown_state_refused(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            Status(81, 0, 1, 0, 0, 0, 1)
        self.assertEqual(ctx.exception.code, "E_STATE")
        with self.assertRaises(FrameError) as ctx:
            Status(70, 0, 1, 0, 0, 0, 1)
        self.assertEqual(ctx.exception.code, "E_STATE")

    def test_cp4_states_accepted(self) -> None:
        for state in (32, 72, 74):
            Status(state, 0, 1, 0, 0, 0, 1)

    def test_error_codes(self) -> None:
        self.assertEqual(ERROR_CODES, frozenset(range(1001, 1017)))
        Status(90, 1016, 1, 0, 0, 0, 1)
        with self.assertRaises(FrameError) as ctx:
            Status(90, 2000, 1, 0, 0, 0, 1)
        self.assertEqual(ctx.exception.code, "E_ERROR_CODE")

    def test_sequence_order(self) -> None:
        with self.assertRaises(FrameError) as ctx:
            Status(30, 0, 2, 3, 0, 0, 1)
        self.assertEqual(ctx.exception.code, "E_SEQ_ORDER")

    def test_fault_and_vacuum_are_explicit(self) -> None:
        self.assertTrue(Status(99, 0, 1, 0, 0, 0, 1).is_fault())
        self.assertTrue(Status(90, 0, 1, 0, 0, 0, 1).is_fault())
        self.assertTrue(Status(30, 0, 1, 0, 0, ST_FAULT, 1).is_fault())
        self.assertTrue(Status(82, 1001, 1, 0, 0, 0, 1).is_fault())
        self.assertFalse(Status(82, 0, 1, 1, 0,
                                ST_VACUUM_COMMANDED, 1).is_fault())
        self.assertTrue(Status(82, 0, 1, 1, 0,
                               ST_VACUUM_COMMANDED, 1).vacuum_commanded())


class Station02FsmTests(unittest.TestCase):
    def test_missing_encoder_bridge_rejected_fail_closed(self) -> None:
        fsm = Station02Fsm(cfg=fsm_config(), encoder=None,
                           runtime_approved=True, safety_ready=True,
                           arm_motion=True, math_approved=True)
        self.assertEqual(fsm.start(), STATE_WAIT_POSE)
        self.assertEqual(fsm.receive_frame(frame(), 0, 0, liveness_ticks=0),
                         STATE_PLAN)
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1003)
        self.assertNotEqual(fsm.state, STATE_MOVE)

    def test_full_sequence(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        stages = [fsm.stage]
        self.assertEqual(fsm.in_position(), STATE_DESCEND)
        stages.append(fsm.stage)
        self.assertEqual(fsm.in_position(), STATE_ARRIVE)
        self.assertEqual(fsm.arrive(), STATE_VACUUM)
        self.assertEqual(fsm.tick(), STATE_LIFT)
        stages.append(fsm.stage)
        self.assertEqual(fsm.in_position(), STATE_TRAVERSE)
        stages.append(fsm.stage)
        self.assertEqual(fsm.in_position(), STATE_PLACE_DESCEND)
        stages.append(fsm.stage)
        self.assertEqual(fsm.place_done(), STATE_PLACE_PLANNED)
        self.assertIsNone(fsm.stage)
        self.assertEqual(fsm.tick(), STATE_IDLE)
        self.assertEqual([s.phase for s in stages], [1, 2, 3, 4, 5])
        self.assertEqual(
            [s.j4 for s in stages],
            [fsm._lift_act[3], fsm._pick_act[3], fsm._lift_act[3],
             fsm._place_lift_act[3], fsm._place_act[3]])
        self.assertNotEqual(fsm._pick_act[:3], fsm._place_act[:3])
        for stage in stages[:3]:
            self.assertEqual((stage.j1, stage.j2, stage.j3),
                             fsm._pick_act[:3])
        for stage in stages[3:]:
            self.assertEqual((stage.j1, stage.j2, stage.j3),
                             fsm._place_act[:3])
        self.assertEqual(fsm.done_seq, 1)
        self.assertEqual(fsm.slot_done, 0)
        self.assertFalse(fsm.vacuum_commanded)

    def test_start_requires_safety_and_config(self) -> None:
        fsm = make_fsm()
        fsm.safety_ready = False
        self.assertEqual(fsm.start(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1010)
        bad = Station02Fsm(cfg=fsm_config(kin_cal=0),
                           runtime_approved=True, safety_ready=True,
                           arm_motion=True, math_approved=True)
        self.assertEqual(bad.start(), STATE_RECOVERY)
        self.assertEqual(bad.error, 1001)

    def test_frame_epoch_mismatch(self) -> None:
        fsm = make_fsm()
        fsm.start()
        self.assertEqual(fsm.receive_frame(frame(epoch=2), 0, 0,
                                           liveness_ticks=0),
                         STATE_RECOVERY)
        self.assertEqual(fsm.error, 1002)

    def test_duplicate_sequence_faults(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.state = STATE_WAIT_POSE
        self.assertEqual(fsm.receive_frame(frame(seq=1), 0, 0,
                                           liveness_ticks=0),
                         STATE_RECOVERY)
        self.assertEqual(fsm.error, 1002)

    def test_move_timeout(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        for _ in range(30):
            fsm.tick()
        self.assertEqual(fsm.state, STATE_RECOVERY)
        self.assertEqual(fsm.error, 1007)

    def test_timeout_constants_match_st(self) -> None:
        self.assertEqual(Station02Fsm.MOVE_TIMEOUT_MS, 3000)
        self.assertEqual(Station02Fsm.DESCEND_TIMEOUT_MS, 3000)
        self.assertEqual(Station02Fsm.LIFT_TIMEOUT_MS, 3000)
        self.assertEqual(Station02Fsm.TRAVERSE_TIMEOUT_MS, 5000)
        self.assertEqual(Station02Fsm.PLACE_DESCEND_TIMEOUT_MS, 3000)

    def test_receive_frame_liveness_fails_closed(self) -> None:
        fsm = make_fsm()
        fsm.start()
        self.assertEqual(fsm.receive_frame(frame(), 0, 0), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1002)

    def test_receive_frame_liveness_expiry(self) -> None:
        fsm = make_fsm()
        fsm.start()
        self.assertEqual(
            fsm.receive_frame(frame(), 0, 0, liveness_ticks=3),
            STATE_RECOVERY)
        self.assertEqual(fsm.error, 1002)
        fresh = make_fsm()
        fresh.start()
        self.assertEqual(
            fresh.receive_frame(frame(), 0, 0, liveness_ticks=2),
            STATE_PLAN)

    def test_clock_domain_requires_host_now(self) -> None:
        fsm = make_fsm(clock_domain_verified=True)
        fsm.start()
        self.assertEqual(fsm.receive_frame(frame(), 0, 0), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1002)

    def test_clock_domain_freshness(self) -> None:
        fsm = make_fsm(clock_domain_verified=True)
        fsm.start()
        self.assertEqual(
            fsm.receive_frame(frame(capture_ms=10_000), 0, 0,
                              host_now_ms=10_300),
            STATE_PLAN)
        stale = make_fsm(clock_domain_verified=True)
        stale.start()
        self.assertEqual(
            stale.receive_frame(frame(capture_ms=10_000), 0, 0,
                                host_now_ms=10_301),
            STATE_RECOVERY)
        self.assertEqual(stale.error, 1002)

    def test_clock_domain_wrap_freshness(self) -> None:
        fsm = make_fsm(clock_domain_verified=True)
        fsm.start()
        self.assertEqual(
            fsm.receive_frame(frame(capture_ms=0xFFFFFF00), 0, 0,
                              host_now_ms=0x00000010),
            STATE_PLAN)

    def test_abort(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        self.assertEqual(fsm.abort(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1015)

    def test_recovery_to_fault_and_safe_reset(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.abort()
        for _ in range(10):
            fsm.tick()
        self.assertEqual(fsm.state, 99)
        self.assertTrue(fsm.status().is_fault())
        self.assertEqual(fsm.reset(), STATE_IDLE)
        self.assertEqual(fsm.error, 0)
        self.assertFalse(fsm.status().is_fault())

    def test_reset_refused_without_safety(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.abort()
        fsm.safety_ready = False
        self.assertEqual(fsm.reset(), STATE_RECOVERY)

    def test_vacuum_feedback_present(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        fsm.vacuum_feedback = True
        self.assertEqual(fsm.tick(), STATE_LIFT)

    def test_vacuum_feedback_timeout(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        for _ in range(4):
            self.assertEqual(fsm.tick(), STATE_VACUUM)
        self.assertEqual(fsm.tick(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1008)

    def test_vacuum_absent_without_feedback_is_ok(self) -> None:
        fsm = make_fsm(vac_fb_enable=0)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        self.assertEqual(fsm.tick(), STATE_LIFT)
        self.assertTrue(fsm.events)

    def test_math_gate(self) -> None:
        fsm = make_fsm()
        fsm.math_approved = False
        fsm.start()
        fsm.receive_frame(frame(), 0, 0, liveness_ticks=0)
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1016)

    def test_stage_disabled_gate(self) -> None:
        fsm = make_fsm(stage_enable=0)
        run_to_move_partial = fsm.start()
        self.assertEqual(run_to_move_partial, STATE_WAIT_POSE)
        fsm.receive_frame(frame(), 0, 0, liveness_ticks=0)
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1011)

    def test_tray_angle_config_rejected(self) -> None:
        fsm = make_fsm(tray_angle=1)
        self.assertEqual(fsm.start(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1012)

    def test_axis_speed_gate(self) -> None:
        fsm = make_fsm(speed3=60_000)
        fsm.start()
        fsm.receive_frame(frame(), 0, 0, liveness_ticks=0)
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1014)

    def test_tray_reset_epoch_bump(self) -> None:
        fsm = make_fsm()
        self.assertEqual(fsm.epoch, 1)
        self.assertEqual(fsm.tray_reset(), 2)
        self.assertEqual(fsm.epoch, 2)
        self.assertEqual(fsm.cfg.cfg_epoch, 2)
        self.assertEqual(fsm.sequence.epoch, 2)
        self.assertTrue(fsm.tray_reset_flag)
        self.assertTrue(fsm.status().flags & ST_TRAY_RESET)
        self.assertEqual(fsm.status().epoch, 2)
        self.assertTrue(fsm.config_valid())

    def test_tray_reset_gated_by_idle_and_safety(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        self.assertEqual(fsm.tray_reset(), 1)
        self.assertFalse(fsm.tray_reset_flag)
        fsm.state = STATE_IDLE
        fsm.safety_ready = False
        self.assertEqual(fsm.tray_reset(), 1)
        self.assertFalse(fsm.tray_reset_flag)
        fsm.safety_ready = True
        self.assertEqual(fsm.tray_reset(), 2)
        self.assertTrue(fsm.tray_reset_flag)

    def test_force_tray_reset_is_unsafe_primitive(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        self.assertEqual(fsm.force_tray_reset(), 2)

    def test_epoch_wrap(self) -> None:
        fsm = make_fsm()
        fsm.epoch = 32767
        self.assertEqual(fsm.force_tray_reset(), 1)
        self.assertEqual(fsm.epoch, 1)
        self.assertEqual(fsm.cfg.cfg_epoch, 1)

    def test_config_epoch_must_match_plc_start(self) -> None:
        fsm = make_fsm(cfg_epoch=7)
        self.assertEqual(fsm.epoch, 1)
        self.assertEqual(fsm.start(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1012)

    def test_motion_gate_blocks_when_safety_lost(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.safety_ready = False
        self.assertEqual(fsm.in_position(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1010)

    def test_motion_gate_blocks_on_epoch_divergence(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.epoch = 2
        self.assertEqual(fsm.in_position(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1012)

    def test_motion_gate_blocks_on_config_invalid(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.cfg = WpfConfigBlock(**{**fsm.cfg.__dict__, "tray_angle": 1})
        self.assertEqual(fsm.in_position(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1012)

    def test_dry_run_moves_without_vacuum_or_feedback(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        fsm.dry_run = True
        run_to_move(fsm)
        self.assertEqual(fsm.in_position(), STATE_DESCEND)
        self.assertEqual(fsm.in_position(), STATE_ARRIVE)
        self.assertEqual(fsm.arrive(), STATE_VACUUM)
        for _ in range(5):
            self.assertEqual(fsm.tick(), STATE_LIFT)
        self.assertFalse(fsm.vacuum_commanded)
        self.assertFalse(fsm.vacuum_feedback)
        self.assertEqual(fsm.in_position(), STATE_TRAVERSE)
        self.assertEqual(fsm.in_position(), STATE_PLACE_DESCEND)
        self.assertEqual(fsm.place_done(), STATE_PLACE_PLANNED)

    def test_dry_run_flags_off_across_vacuum_states(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        fsm.dry_run = True
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        self.assertEqual(fsm.state, STATE_VACUUM)
        self.assertFalse(fsm.vacuum_commanded)
        self.assertEqual(fsm.status().flags & ST_VACUUM_COMMANDED, 0)
        self.assertEqual(fsm.tick(), STATE_LIFT)
        self.assertFalse(fsm.vacuum_commanded)
        self.assertEqual(fsm.status().flags & ST_VACUUM_COMMANDED, 0)
        self.assertEqual(fsm.in_position(), STATE_TRAVERSE)
        self.assertFalse(fsm.vacuum_commanded)
        self.assertEqual(fsm.status().flags & ST_VACUUM_COMMANDED, 0)
        self.assertEqual(fsm.in_position(), STATE_PLACE_DESCEND)
        self.assertFalse(fsm.vacuum_commanded)
        self.assertEqual(fsm.status().flags & ST_VACUUM_COMMANDED, 0)
        self.assertEqual(fsm.place_done(), STATE_PLACE_PLANNED)
        self.assertFalse(fsm.is_fault())

    def test_dry_run_mid_cycle_clears_vacuum_commanded(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        fsm.vacuum_feedback = True
        self.assertEqual(fsm.tick(), STATE_LIFT)
        self.assertTrue(fsm.vacuum_commanded)
        self.assertTrue(fsm.status().flags & ST_VACUUM_COMMANDED)
        fsm.dry_run = True
        fsm.vacuum_feedback = False
        self.assertEqual(fsm.tick(), STATE_LIFT)
        self.assertFalse(fsm.vacuum_commanded)
        self.assertEqual(fsm.status().flags & ST_VACUUM_COMMANDED, 0)
        self.assertEqual(fsm.in_position(), STATE_TRAVERSE)
        self.assertEqual(fsm.in_position(), STATE_PLACE_DESCEND)
        self.assertEqual(fsm.place_done(), STATE_PLACE_PLANNED)

    def test_vacuum_loss_in_lift_faults(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        fsm.vacuum_feedback = True
        self.assertEqual(fsm.tick(), STATE_LIFT)
        fsm.vacuum_feedback = False
        self.assertEqual(fsm.tick(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1008)
        self.assertFalse(fsm.vacuum_commanded)

    def test_vacuum_loss_in_traverse_faults(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        fsm.vacuum_feedback = True
        fsm.tick()
        self.assertEqual(fsm.in_position(), STATE_TRAVERSE)
        fsm.vacuum_feedback = False
        self.assertEqual(fsm.in_position(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1008)

    def test_vacuum_loss_in_place_descend_blocks_place_done(self) -> None:
        fsm = make_fsm(vac_fb_enable=1, vac_fb_timeout_ms=500)
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        fsm.vacuum_feedback = True
        fsm.tick()
        fsm.in_position()
        self.assertEqual(fsm.in_position(), STATE_PLACE_DESCEND)
        fsm.vacuum_feedback = False
        self.assertEqual(fsm.place_done(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1008)
        self.assertEqual(fsm.slot_done, 0)
        self.assertFalse(fsm.tray._done_slots)

    def test_per_phase_timeouts(self) -> None:
        cases = (
            (STATE_MOVE, 30),
            (STATE_DESCEND, 30),
            (STATE_LIFT, 30),
            (STATE_TRAVERSE, 50),
            (STATE_PLACE_DESCEND, 30),
        )
        for state, ticks in cases:
            with self.subTest(state=state):
                fsm = make_fsm()
                run_to_move(fsm)
                fsm.state = state
                fsm.state_ticks = 0
                for _ in range(ticks - 1):
                    self.assertNotEqual(fsm.tick(), STATE_RECOVERY)
                self.assertEqual(fsm.tick(), STATE_RECOVERY)
                self.assertEqual(fsm.error, 1007)

    def test_place_ik_roundtrip_faults(self) -> None:
        import pick_on_fly_model as m
        fsm = make_fsm()
        run_to_move(fsm)
        fsm._prev_enc_now = None
        fsm.state = STATE_PLAN
        real = m.plc_ik_2r
        calls = {"n": 0}

        def stub(*args, **kwargs):
            calls["n"] += 1
            if calls["n"] == 2:
                raise MotionRefused("E_IK", "injected place roundtrip failure")
            return real(*args, **kwargs)

        with mock.patch.object(m, "plc_ik_2r", side_effect=stub):
            self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1004)

    def test_hold_start_keeps_place_planned(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.in_position()
        fsm.in_position()
        fsm.arrive()
        fsm.tick()
        fsm.in_position()
        fsm.in_position()
        fsm.place_done()
        fsm.start_level = True
        for _ in range(5):
            self.assertEqual(fsm.tick(), STATE_PLACE_PLANNED)
        fsm.start_level = False
        self.assertEqual(fsm.tick(), STATE_IDLE)
        self.assertEqual(fsm.epoch, 1)

    def test_ready_and_busy_flags(self) -> None:
        fsm = make_fsm()
        self.assertTrue(fsm.status().flags & ST_READY)
        fsm.start()
        self.assertTrue(fsm.status().flags & ST_BUSY)
        self.assertEqual(fsm.status().state, STATE_WAIT_POSE)

    def test_abort_does_not_override_fault(self) -> None:
        fsm = make_fsm()
        run_to_move(fsm)
        fsm.abort()
        self.assertEqual(fsm.abort(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1015)

    def test_lift_absolute_speed_cap_is_checked(self) -> None:
        fsm = make_fsm(speed4=50_000, pick_z=0, lift_z=600_000,
                       place_z=0)
        fsm.start()
        fsm.receive_frame(frame(), 0, 0, liveness_ticks=0)
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1014)

    def test_lift_to_place_speed_cap_is_checked(self) -> None:
        fsm = make_fsm(speed4=50_000, pick_z=0, lift_z=0,
                       place_z=600_000)
        fsm.start()
        fsm.receive_frame(frame(), 0, 0, liveness_ticks=0)
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1014)

    def test_cycle_zero_maps_to_1013_at_plan(self) -> None:
        fsm = make_fsm(cycle_ms=0)
        fsm.state = STATE_PLAN
        fsm._frame = frame()
        self.assertEqual(fsm.plan(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1013)

    def test_cycle_zero_maps_to_1013_at_start(self) -> None:
        fsm = make_fsm(cycle_ms=0)
        self.assertEqual(fsm.start(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1013)

    def test_other_invalid_config_stays_1012(self) -> None:
        fsm = make_fsm(l1=0)
        self.assertEqual(fsm.start(), STATE_RECOVERY)
        self.assertEqual(fsm.error, 1012)
        plan_fsm = make_fsm(l1=0)
        plan_fsm.state = STATE_PLAN
        plan_fsm._frame = frame()
        self.assertEqual(plan_fsm.plan(), STATE_RECOVERY)
        self.assertEqual(plan_fsm.error, 1012)

    def test_encoder_rollover_rejected_fail_closed(self) -> None:
        cases = (
            (4, 5),
            (-2147483632, 0x7FFFFFF0),
            (0x7FFFFFF0, -2147483632),
        )
        for enc_now, enc_capture in cases:
            with self.subTest(enc_now=enc_now, enc_capture=enc_capture):
                fsm = make_fsm()
                fsm.encoder = EncoderBridge(
                    enc_now=enc_now, enc_seq=1, enc_epoch=1,
                    enc_flags=0x0001, enc_age_ms=0)
                fsm.start()
                f = Frame(
                    pick_x=2_400_000, pick_y=0, pick_theta=0,
                    product_id=7, track_key=1001, encoder_count=enc_capture,
                    flags=ALL_FLAGS, seq=1, place_slot=0,
                    place_x=2_000_000, place_y=0, place_theta=0,
                    capture_ms=10_000, epoch=1)
                self.assertEqual(
                    fsm.receive_frame(f, 0, 0, liveness_ticks=0), STATE_PLAN)
                self.assertEqual(fsm.plan(), STATE_RECOVERY)
                self.assertEqual(fsm.error, 1003)


if __name__ == "__main__":
    unittest.main(verbosity=2)
