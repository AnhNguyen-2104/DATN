"""SCARA pick-on-fly offline model (G3-G7 + CP4 acceptance logic).

Pure deterministic logic twin for the PLC design; no I/O, no PLC writes.
Every physical parameter is explicit: unset parameters make the model refuse
(fail closed) instead of inventing values.

Units mirror the PLC contract: 0.1 um for lengths, 0.00001 deg for angles.
Word layout: D4000..D4023 (24 words), checksum at index 23.
CP4 blocks: config D4040..D4117 (78 words), encoder D4120..D4125 (6 words),
stage D4200..D4223 (24 words).
"""

from __future__ import annotations

import math
from collections import deque
from dataclasses import dataclass, field, replace
from typing import Callable, Iterable

WORDS = 24
STATUS_WORDS = 7
CONFIG_WORDS = 78
ENCODER_WORDS = 6
STAGE_WORDS = 24

FLAG_FRESH = 0x0001
FLAG_CALIBRATED = 0x0002
FLAG_ENCODER_VALID = 0x0004
FLAG_SLOT_VALID = 0x0008
FLAG_VERSION_1 = 0x0100

L1_MM = 230.0
L2_MM = 230.0
J_LIMIT_DEG = 270.0
J4_MAX_MM = 230.0
J4_MAX_UNITS = 2_300_000
CONFIG_MAGIC = 0x5A02
TRAY_CAPACITY_LIMIT = 1024

STATE_IDLE = 0
STATE_WAIT_POSE = 10
STATE_PLAN = 20
STATE_MOVE = 30
STATE_DESCEND = 32
STATE_ARRIVE = 40
STATE_VACUUM = 50
STATE_LIFT = 60
STATE_TRAVERSE = 72
STATE_PLACE_DESCEND = 74
STATE_PLACE_PLANNED = 82
STATE_RECOVERY = 90
STATE_FAULT = 99

STATES = frozenset({0, 10, 20, 30, 32, 40, 50, 60, 72, 74, 82, 90, 99})
STAGE_PHASES = frozenset({1, 2, 3, 4, 5})
ERROR_CODES = frozenset(range(1001, 1017))
PLC_EPOCH_START = 1

ST_READY = 0x0001
ST_BUSY = 0x0002
ST_FAULT = 0x0004
ST_VACUUM_COMMANDED = 0x0008
ST_RUNTIME_APPROVED = 0x0010
ST_TRAY_RESET = 0x0020


class FrameError(Exception):
    """Rejected interface frame; code is stable for test assertions."""

    def __init__(self, code: str, detail: str = "") -> None:
        super().__init__(f"{code}: {detail}" if detail else code)
        self.code = code


class MotionRefused(Exception):
    def __init__(self, code: str, detail: str = "") -> None:
        super().__init__(f"{code}: {detail}" if detail else code)
        self.code = code


def _u16(value: int) -> int:
    if not -0x8000 <= value <= 0xFFFF:
        raise ValueError("value out of 16-bit range")
    return value & 0xFFFF


def _u32(lo: int, hi: int) -> int:
    return ((hi & 0xFFFF) << 16) | (lo & 0xFFFF)


def _s32(lo: int, hi: int) -> int:
    raw = _u32(lo, hi)
    return raw - 0x100000000 if raw & 0x80000000 else raw


def _s16(raw: int) -> int:
    raw &= 0xFFFF
    return raw - 0x10000 if raw & 0x8000 else raw


def _split32(value: int) -> tuple[int, int]:
    raw = value & 0xFFFFFFFF
    return raw & 0xFFFF, (raw >> 16) & 0xFFFF


def _split32_floor(value: int) -> tuple[int, int]:
    hi = value // 65536
    lo = value - hi * 65536
    return lo & 0xFFFF, hi & 0xFFFF


def _normalized_flags(flags: int) -> int:
    version = (flags >> 8) & 0xFF
    if version == 0:
        version = 1
    return (flags & 0xFF) | (version << 8)


@dataclass(frozen=True)
class Frame:
    pick_x: int
    pick_y: int
    pick_theta: int
    product_id: int
    track_key: int
    encoder_count: int
    flags: int
    seq: int
    place_slot: int
    place_x: int
    place_y: int
    place_theta: int
    capture_ms: int
    epoch: int

    def __post_init__(self) -> None:
        self.validate()

    def to_words(self) -> list[int]:
        words: list[int] = []
        for value in (self.pick_x, self.pick_y, self.pick_theta):
            words.extend(_split32(value))
        words.append(_u16(self.product_id))
        words.extend(_split32(self.track_key))
        words.extend(_split32(self.encoder_count))
        words.append(_u16(_normalized_flags(self.flags)))
        words.append(_u16(self.seq))
        words.append(_u16(self.place_slot))
        for value in (self.place_x, self.place_y, self.place_theta,
                      self.capture_ms):
            words.extend(_split32(value))
        words.append(_u16(self.epoch))
        assert len(words) == WORDS - 1
        words.append(sum(words) & 0xFFFF)
        return words

    @classmethod
    def from_words(cls, words: Iterable[int]) -> "Frame":
        buf = list(words)
        if len(buf) != WORDS:
            raise FrameError("E_LENGTH", f"want {WORDS} words, got {len(buf)}")
        checksum = 0
        for word in buf[:-1]:
            if not 0 <= word <= 0xFFFF:
                raise FrameError("E_WORD_RANGE")
            checksum = (checksum + word) & 0xFFFF
        if buf[-1] != checksum:
            raise FrameError("E_CHECKSUM", f"want {checksum}, got {buf[-1]}")
        frame = cls(
            pick_x=_s32(buf[0], buf[1]),
            pick_y=_s32(buf[2], buf[3]),
            pick_theta=_s32(buf[4], buf[5]),
            product_id=buf[6],
            track_key=_s32(buf[7], buf[8]),
            encoder_count=_s32(buf[9], buf[10]),
            flags=_normalized_flags(buf[11]),
            seq=buf[12],
            place_slot=buf[13],
            place_x=_s32(buf[14], buf[15]),
            place_y=_s32(buf[16], buf[17]),
            place_theta=_s32(buf[18], buf[19]),
            capture_ms=_u32(buf[20], buf[21]),
            epoch=buf[22],
        )
        return frame

    def validate(self) -> None:
        version = (self.flags >> 8) & 0xFF
        if version not in (0, 1):
            raise FrameError("E_VERSION", f"version={version}")
        required = FLAG_FRESH | FLAG_CALIBRATED | FLAG_ENCODER_VALID | FLAG_SLOT_VALID
        if self.flags & required != required:
            raise FrameError("E_FLAGS", f"flags=0x{self.flags:04X}")
        if not 0 < self.product_id <= 0xFFFF:
            raise FrameError("E_PRODUCT", f"product_id={self.product_id}")
        if not 0 < self.seq <= 0xFFFF:
            raise FrameError("E_SEQ", f"seq={self.seq}")
        if not 0 <= self.place_slot <= 0xFFFF:
            raise FrameError("E_SLOT", f"slot={self.place_slot}")
        if not 0 <= self.epoch <= 0xFFFF:
            raise FrameError("E_EPOCH", f"epoch={self.epoch}")
        if self.capture_ms <= 0:
            raise FrameError("E_CAPTURE_TS", f"capture_ms={self.capture_ms}")

    def check_fresh(self, now_ms: int, max_age_ms: int) -> None:
        if now_ms < self.capture_ms:
            raise FrameError("E_CLOCK", f"now={now_ms} capture={self.capture_ms}")
        age = now_ms - self.capture_ms
        if age > max_age_ms:
            raise FrameError("E_STALE", f"age={age}ms > {max_age_ms}ms")

    def check_fresh_wire(self, now_low32: int, max_age_ms: int) -> None:
        capture = self.capture_ms & 0xFFFFFFFF
        now = now_low32 & 0xFFFFFFFF
        age = (now - capture) & 0xFFFFFFFF
        if age >= 0x80000000:
            raise FrameError("E_CLOCK",
                             f"now={now:#010x} capture={capture:#010x}")
        if age > max_age_ms:
            raise FrameError("E_STALE", f"age={age}ms > {max_age_ms}ms")


def read_snapshot(read: Callable[[], list[int]], now_ms: int,
                  max_age_ms: int) -> Frame:
    """Atomic double-read (G3): both reads must match byte-for-byte.

    A producer updating the block between reads is rejected, so fields from
    two different frames can never be mixed.
    """
    first = list(read())
    second = list(read())
    if first != second:
        raise FrameError("E_UNSTABLE", "read1 != read2")
    frame = Frame.from_words(second)
    frame.check_fresh(now_ms, max_age_ms)
    return frame


@dataclass
class SeqTracker:
    """Monotonic sequence + duplicate suppression + epoch resync (G5)."""

    epoch: int = 1
    ack_seq: int = 0
    done_seq: int = 0
    last_seq: int = 0
    _seen: set[int] = field(default_factory=set)

    def accept(self, frame: Frame) -> None:
        if frame.epoch != self.epoch:
            raise FrameError("E_EPOCH", f"frame={frame.epoch} want={self.epoch}")
        if frame.seq <= self.last_seq:
            raise FrameError("E_DUPLICATE", f"seq={frame.seq} last={self.last_seq}")
        if frame.seq in self._seen:
            raise FrameError("E_DUPLICATE", f"seq={frame.seq}")
        self._seen.add(frame.seq)
        self.last_seq = frame.seq
        self.ack_seq = frame.seq

    def complete(self, seq: int) -> None:
        if seq != self.ack_seq:
            raise FrameError("E_OUT_OF_ORDER", f"seq={seq} ack={self.ack_seq}")
        if seq <= self.done_seq:
            raise FrameError("E_MONOTONIC", f"seq={seq} done={self.done_seq}")
        self.done_seq = seq

    def restart(self, epoch: int | None = None) -> None:
        self.epoch = self.epoch + 1 if epoch is None else epoch
        self.ack_seq = 0
        self.done_seq = 0
        self.last_seq = 0
        self._seen.clear()


@dataclass
class ConveyorEnvelope:
    """Catch-envelope model (G4). Zero parameters => refuse, never guess."""

    mm_per_count: float = 0.0
    direction: int = -1
    capture_to_start_s: float = 0.0
    belt_speed_mm_s: float = 0.0
    reach_min_mm: float | None = None
    reach_max_mm: float | None = None
    max_latency_s: float = 0.0
    encoder_max_age_ms: int = 0

    def configured(self) -> bool:
        return (
            self.mm_per_count > 0
            and self.capture_to_start_s >= 0
            and self.belt_speed_mm_s >= 0
            and self.direction in (-1, 1)
            and self.max_latency_s > 0
            and self.encoder_max_age_ms > 0
            and self.reach_min_mm is not None
            and self.reach_max_mm is not None
            and self.reach_min_mm < self.reach_max_mm
        )

    def predict_pick_x(self, pick_x_mm: float, counts_elapsed: int) -> float:
        if not self.configured():
            raise MotionRefused("E_UNCONFIGURED_ENVELOPE")
        if self.belt_speed_mm_s < 0:
            raise MotionRefused("E_SPEED")
        return pick_x_mm + self.direction * self.mm_per_count * counts_elapsed

    def travel_mm(self) -> float:
        return self.belt_speed_mm_s * self.capture_to_start_s

    def check(self, pick_x_mm: float, counts_elapsed: int,
              counts_age_ms: int) -> float:
        if not self.configured():
            raise MotionRefused("E_UNCONFIGURED_ENVELOPE")
        if counts_age_ms is None or counts_age_ms < 0:
            raise MotionRefused("E_ENCODER_STALE", f"age={counts_age_ms}")
        if counts_elapsed < 0:
            raise MotionRefused("E_ENCODER", f"delta={counts_elapsed}")
        if self.capture_to_start_s > self.max_latency_s:
            raise MotionRefused("E_LATENCY",
                                f"{self.capture_to_start_s:.3f}s > {self.max_latency_s:.3f}s")
        if counts_age_ms > self.encoder_max_age_ms:
            raise MotionRefused("E_ENCODER_STALE", f"{counts_age_ms}ms")
        predicted = self.predict_pick_x(pick_x_mm, counts_elapsed)
        return predicted

    def check_reach(self, x_mm: float, y_mm: float) -> float:
        if not self.configured():
            raise MotionRefused("E_UNCONFIGURED_ENVELOPE")
        radius = math.hypot(x_mm, y_mm)
        if not self.reach_min_mm <= radius <= self.reach_max_mm:
            raise MotionRefused("E_OUT_OF_ENVELOPE", f"r={radius:.3f}")
        return radius


@dataclass(frozen=True)
class EncoderBridge:
    """D4120..D4125 encoder bridge (6 words, no writer yet)."""

    enc_now: int = 0
    enc_seq: int = 0
    enc_epoch: int = 0
    enc_flags: int = 0
    enc_age_ms: int = 0

    def to_words(self) -> list[int]:
        lo, hi = _split32(self.enc_now)
        return [lo, hi, _u16(self.enc_seq), _u16(self.enc_epoch),
                _u16(self.enc_flags), _u16(self.enc_age_ms)]

    @classmethod
    def from_words(cls, words: Iterable[int]) -> "EncoderBridge":
        buf = list(words)
        if len(buf) != ENCODER_WORDS:
            raise FrameError("E_ENCODER_LENGTH",
                             f"want {ENCODER_WORDS} words, got {len(buf)}")
        for word in buf:
            if not 0 <= word <= 0xFFFF:
                raise FrameError("E_WORD_RANGE")
        return cls(
            enc_now=_s32(buf[0], buf[1]),
            enc_seq=buf[2],
            enc_epoch=buf[3],
            enc_flags=buf[4],
            enc_age_ms=buf[5],
        )

    def valid(self) -> bool:
        return bool(self.enc_flags & 0x0001) and not bool(self.enc_flags & 0x0002)

    def check(self, expected_epoch: int, max_age_ms: int) -> None:
        if not self.valid():
            raise MotionRefused("E_ENCODER", f"flags=0x{self.enc_flags:04X}")
        if self.enc_epoch != expected_epoch:
            raise MotionRefused("E_ENCODER",
                                f"epoch={self.enc_epoch} want={expected_epoch}")
        if self.enc_age_ms < 0 or self.enc_age_ms > max_age_ms:
            raise MotionRefused("E_ENCODER_STALE", f"age={self.enc_age_ms}ms")

    @staticmethod
    def signed_delta(now: int, previous: int) -> int:
        """Plain signed delta: 32-bit rollover is NOT accepted."""
        return now - previous

    def delta_since(self, previous: int) -> int:
        delta = self.signed_delta(self.enc_now, previous)
        rollover = ((previous < 0x80000000 <= self.enc_now)
                    or (self.enc_now < 0x80000000 <= previous))
        if self.enc_now < previous or delta < 0 or delta > 0x7FFFFFFF or rollover:
            raise MotionRefused("E_ENCODER", f"delta={delta}")
        return delta

    def check_moving(self, previous: int, previous_seq: int, moving: bool,
                     idle_ms: int, max_idle_ms: int) -> None:
        if (moving and previous_seq == self.enc_seq
                and previous == self.enc_now and idle_ms > max_idle_ms):
            raise MotionRefused("E_ENCODER_STALE", f"idle={idle_ms}ms")


@dataclass
class TrayAllocator:
    """Zig-zag tray slots with epoch-driven reset/invalidate (G6)."""

    rows: int = 0
    columns: int = 0
    pitch_x_mm: float = 0.0
    pitch_y_mm: float = 0.0
    origin_x_mm: float = 0.0
    origin_y_mm: float = 0.0
    angle_deg: float = 0.0
    _next: int = 0
    _by_key: dict[int, int] = field(default_factory=dict)
    _done_keys: deque[int] = field(default_factory=lambda: deque(maxlen=32))
    _done_slots: set[int] = field(default_factory=set)
    _epoch: int = 0

    def configured(self) -> bool:
        if self.angle_deg != 0.0:
            raise MotionRefused("E_TRAY_ANGLE_UNSUPPORTED",
                                f"angle={self.angle_deg}")
        return (
            self.rows > 0
            and self.columns > 0
            and self.rows * self.columns <= TRAY_CAPACITY_LIMIT
            and self.pitch_x_mm > 0
            and self.pitch_y_mm > 0
        )

    def reset(self) -> None:
        self._next = 0
        self._by_key.clear()
        self._done_keys.clear()
        self._done_slots.clear()

    def on_epoch(self, epoch: int) -> None:
        if epoch != self._epoch:
            self._epoch = epoch
            self.reset()

    def allocate(self, track_key: int) -> tuple[int, tuple[float, float]]:
        if not self.configured():
            raise MotionRefused("E_TRAY_UNCONFIGURED")
        if track_key in self._by_key:
            raise FrameError("E_TRAY_DUPLICATE", f"key={track_key}")
        capacity = self.rows * self.columns
        if self._next >= capacity:
            raise MotionRefused("E_TRAY_FULL")
        index = self._next
        self._next += 1
        self._by_key[track_key] = index
        return index, self.slot_pose(index)

    def slot_pose(self, index: int) -> tuple[float, float]:
        row, col = divmod(index, self.columns)
        if row % 2 == 1:
            col = self.columns - 1 - col
        return (self.origin_x_mm + col * self.pitch_x_mm,
                self.origin_y_mm + row * self.pitch_y_mm)

    def validate_slot(self, slot_index: int, place_x_mm: float,
                      place_y_mm: float, track_key: int,
                      tol_mm: float) -> tuple[float, float]:
        if not self.configured():
            raise MotionRefused("E_TRAY_UNCONFIGURED")
        if tol_mm is None or tol_mm < 0:
            raise MotionRefused("E_TRAY", f"tol={tol_mm}")
        capacity = self.rows * self.columns
        if not 0 <= slot_index < capacity:
            raise MotionRefused("E_SLOT", f"slot={slot_index} cap={capacity}")
        expected_x, expected_y = self.slot_pose(slot_index)
        if (abs(expected_x - place_x_mm) > tol_mm
                or abs(expected_y - place_y_mm) > tol_mm):
            raise MotionRefused(
                "E_TRAY",
                f"pose=({place_x_mm:.3f},{place_y_mm:.3f}) "
                f"want=({expected_x:.3f},{expected_y:.3f})")
        if track_key != 0 and track_key in self._done_keys:
            raise MotionRefused("E_TRAY_DUPLICATE", f"key={track_key}")
        if slot_index in self._done_slots:
            raise MotionRefused("E_TRAY_DUPLICATE", f"slot={slot_index}")
        return expected_x, expected_y

    def mark_done(self, slot_index: int, track_key: int = 0) -> None:
        if not 0 <= slot_index < self.rows * self.columns:
            raise MotionRefused("E_SLOT", f"slot={slot_index}")
        if track_key != 0 and track_key in self._done_keys:
            raise MotionRefused("E_TRAY_DUPLICATE", f"key={track_key}")
        if slot_index in self._done_slots:
            raise MotionRefused("E_TRAY_DUPLICATE", f"slot={slot_index}")
        if track_key != 0:
            self._done_keys.append(track_key)
        self._done_slots.add(slot_index)


@dataclass(frozen=True)
class Kinematics:
    """Planar 2R + base yaw. HOME geometry is UNKNOWN until measured.

    Owner evidence 2026-12-02: at HOME J1=J2=J3=0 deg, J4=0 mm, and the
    linkage is NOT straight. No numeric bend angle is known; an earlier
    bend-angle reading was a misreading and is deleted. `shoulder_home_deg`
    and `elbow_home_deg` are therefore required inputs with NO default.
    fk()/ik() refuse while `calibrated` is False, so nothing here can
    silently act as calibration.
    """

    shoulder_home_deg: float | None = None
    elbow_home_deg: float | None = None
    elbow_sign: int | None = None
    l1_mm: float = 230.0
    l2_mm: float = 230.0
    calibrated: bool = False

    def _require(self) -> tuple[float, float, int]:
        if not self.calibrated:
            raise MotionRefused("E_KIN_UNCALIBRATED")
        if (self.shoulder_home_deg is None or self.elbow_home_deg is None
                or self.elbow_sign not in (-1, 1)):
            raise MotionRefused("E_HOME_GEOMETRY_UNSET")
        return self.shoulder_home_deg, self.elbow_home_deg, self.elbow_sign

    def home_xy(self) -> tuple[float, float]:
        return self.fk(0.0, 0.0, 0.0)

    def fk(self, j1_deg: float, j2_deg: float, j3_deg: float) -> tuple[float, float]:
        shoulder, elbow, _sign = self._require()
        th1 = math.radians(shoulder + j2_deg)
        th2 = th1 + math.radians(elbow + j3_deg)
        px = self.l1_mm * math.cos(th1) + self.l2_mm * math.cos(th2)
        py = self.l1_mm * math.sin(th1) + self.l2_mm * math.sin(th2)
        yaw = math.radians(j1_deg)
        x = math.cos(yaw) * px - math.sin(yaw) * py
        y = math.sin(yaw) * px + math.cos(yaw) * py
        return x, y

    def ik(self, x_mm: float, y_mm: float,
           j1_deg: float) -> tuple[float, float, float]:
        shoulder, elbow, sign = self._require()
        yaw = math.radians(j1_deg)
        px = math.cos(yaw) * x_mm + math.sin(yaw) * y_mm
        py = -math.sin(yaw) * x_mm + math.cos(yaw) * y_mm
        r = math.hypot(px, py)
        if r > self.l1_mm + self.l2_mm:
            raise MotionRefused("E_REACH_FAR", f"r={r:.3f}")
        if r < abs(self.l1_mm - self.l2_mm):
            raise MotionRefused("E_REACH_NEAR", f"r={r:.3f}")
        c2 = (r * r - self.l1_mm ** 2 - self.l2_mm ** 2) / (2 * self.l1_mm * self.l2_mm)
        th2 = sign * math.acos(max(-1.0, min(1.0, c2)))
        th1 = math.atan2(py, px) - math.atan2(
            self.l2_mm * math.sin(th2),
            self.l1_mm + self.l2_mm * math.cos(th2))
        j2 = math.degrees(th1) - shoulder
        j3 = math.degrees(th2) - elbow
        return j1_deg, j2, j3

    def tool_yaw_deg(self, j1_deg: float, j2_deg: float, j3_deg: float,
                     tool_angle_deg: float) -> float:
        """Absolute tool direction in the base frame (CCW+, +X = 0).

        `tool_angle_deg` is the measured tool offset relative to link 2; it has
        no default. Callers must supply the calibrated value.
        """
        shoulder, elbow, _sign = self._require()
        return j1_deg + shoulder + j2_deg + elbow + j3_deg + tool_angle_deg


def ik_2r(x_mm: float, y_mm: float,
          kin: Kinematics | None = None) -> tuple[float, float, float]:
    """IK with the base yaw pointed at the target; refuses unless calibrated."""
    kin = kin or Kinematics()
    j1 = math.degrees(math.atan2(y_mm, x_mm))
    return kin.ik(x_mm, y_mm, j1)


DEG_TO_RAD = 3.141593 / 180.0


def _plc_atan(x: float, y: float) -> float:
    if x > 0.0:
        return math.atan(y / x)
    if x < 0.0:
        angle = math.atan(y / x)
        return angle + 3.141593 if y >= 0.0 else angle - 3.141593
    if y > 0.0:
        return 1.570796
    if y < 0.0:
        return -1.570796
    return 0.0


def plc_ik_2r(x_mm: float, y_mm: float, *, shoulder_home_deg: float,
              elbow_home_deg: float, elbow_sign: int, l1_mm: float = 230.0,
              l2_mm: float = 230.0, ik_tol_mm: float = 0.001,
              math_verified: bool = False) -> tuple[float, float, float]:
    """Mirror the PLC trig sequence (acos, atan quadrant, FK roundtrip)."""
    if not math_verified:
        raise MotionRefused("E_MATH_NOT_VERIFIED")
    if elbow_sign not in (-1, 1):
        raise MotionRefused("E_HOME_GEOMETRY_UNSET")
    if l1_mm <= 0 or l2_mm <= 0 or ik_tol_mm <= 0:
        raise MotionRefused("E_IK", "geometry/tolerance")
    r2 = x_mm * x_mm + y_mm * y_mm
    reach_sum = l1_mm + l2_mm
    reach_diff = abs(l1_mm - l2_mm)
    if r2 > reach_sum * reach_sum:
        raise MotionRefused("E_REACH_FAR", f"r2={r2:.3f}")
    if r2 < reach_diff * reach_diff:
        raise MotionRefused("E_REACH_NEAR", f"r2={r2:.3f}")
    cos_g = (r2 - l1_mm * l1_mm - l2_mm * l2_mm) / (2.0 * l1_mm * l2_mm)
    cos_g = max(-1.0, min(1.0, cos_g))
    g = math.acos(cos_g)
    if elbow_sign < 0:
        g = -g
    cos_g = math.cos(g)
    sin_g = math.sin(g)
    num = l2_mm * sin_g
    den = l1_mm + l2_mm * cos_g
    if den > 0.000001:
        atan_g = math.atan(num / den)
    elif num >= 0.0:
        atan_g = 1.570796
    else:
        atan_g = -1.570796
    atan_xy = _plc_atan(x_mm, y_mm)
    j1 = atan_xy / DEG_TO_RAD
    j2 = -(atan_g / DEG_TO_RAD) - shoulder_home_deg
    j3 = g / DEG_TO_RAD - elbow_home_deg
    th1 = (shoulder_home_deg + j2) * DEG_TO_RAD
    th2 = th1 + (elbow_home_deg + j3) * DEG_TO_RAD
    yaw = j1 * DEG_TO_RAD
    px = l1_mm * math.cos(th1) + l2_mm * math.cos(th2)
    py = l1_mm * math.sin(th1) + l2_mm * math.sin(th2)
    fk_x = math.cos(yaw) * px - math.sin(yaw) * py
    fk_y = math.sin(yaw) * px + math.cos(yaw) * py
    if abs(fk_x - x_mm) > ik_tol_mm or abs(fk_y - y_mm) > ik_tol_mm:
        raise MotionRefused("E_IK", f"fk=({fk_x:.3f},{fk_y:.3f})")
    return j1, j2, j3


@dataclass(frozen=True)
class WpfConfigBlock:
    """D4040..D4117 config block (78 words), checksum at index 2."""

    ver: int = 1
    magic: int = CONFIG_MAGIC
    cfg_epoch: int = 1
    kin_cal: int = 0
    elbow_sign: int | None = None
    shoulder_home: int = 0
    elbow_home: int = 0
    l1: int = 0
    l2: int = 0
    zero1: int = 0
    zero2: int = 0
    zero3: int = 0
    zero4: int = 0
    mm_per_count_nm: int = 0
    enc_dir: int = -1
    enc_bridge_valid: int = 0
    enc_bridge_epoch: int = 1
    enc_bridge_enable: int = 0
    enc_max_age_ms: int = 50
    frame_max_age_ms: int = 300
    capture_to_start_ms: int = 50
    latency_max_ms: int = 200
    belt_speed: int = 0
    reach_min: int = 0
    reach_max: int = 0
    speed1: int = 0
    speed2: int = 0
    speed3: int = 0
    speed4: int = 0
    tray_rows: int = 0
    tray_cols: int = 0
    pitch_x: int = 0
    pitch_y: int = 0
    origin_x: int = 0
    origin_y: int = 0
    tray_angle: int = 0
    tray_mode: int = 1
    vac_dwell_ms: int = 0
    vac_fb_enable: int = 0
    vac_fb_timeout_ms: int = 0
    pick_z: int = 0
    lift_z: int = 0
    place_z: int = 0
    j4_max: int = 0
    ik_tol: int = 0
    tray_tol: int = 0
    cycle_ms: int = 0
    stage_enable: int = 0
    clock_domain_verified: bool = False
    reserved: int = 0

    @property
    def mm_per_count_mm(self) -> float:
        return self.mm_per_count_nm * 1e-6

    def to_words(self) -> list[int]:
        words = [0] * CONFIG_WORDS
        words[0] = self.ver & 0xFFFF
        words[1] = self.magic & 0xFFFF
        words[3] = self.cfg_epoch & 0xFFFF
        words[4] = self.kin_cal & 0xFFFF
        words[5] = self.elbow_sign & 0xFFFF
        pairs = (
            (6, self.shoulder_home), (8, self.elbow_home),
            (10, self.l1), (12, self.l2),
            (14, self.zero1), (16, self.zero2),
            (18, self.zero3), (20, self.zero4),
            (22, self.mm_per_count_nm),
            (32, self.belt_speed), (34, self.reach_min), (36, self.reach_max),
            (38, self.speed1), (40, self.speed2),
            (42, self.speed3), (44, self.speed4),
            (48, self.pitch_x), (50, self.pitch_y),
            (52, self.origin_x), (54, self.origin_y),
            (56, self.tray_angle),
            (62, self.pick_z), (64, self.lift_z), (66, self.place_z),
            (68, self.j4_max), (70, self.ik_tol), (72, self.tray_tol),
        )
        for index, value in pairs:
            words[index], words[index + 1] = _split32(value)
        scalars = (
            (24, self.enc_dir), (25, self.enc_bridge_valid),
            (26, self.enc_bridge_epoch), (27, self.enc_bridge_enable),
            (28, self.enc_max_age_ms), (29, self.frame_max_age_ms),
            (30, self.capture_to_start_ms), (31, self.latency_max_ms),
            (46, self.tray_rows), (47, self.tray_cols),
            (58, self.tray_mode), (59, self.vac_dwell_ms),
            (60, self.vac_fb_enable), (61, self.vac_fb_timeout_ms),
            (74, self.cycle_ms), (75, self.stage_enable),
            (76, 1 if self.clock_domain_verified else 0),
            (77, self.reserved),
        )
        for index, value in scalars:
            words[index] = value & 0xFFFF
        words[2] = sum(words[3:]) & 0xFFFF
        return words

    @classmethod
    def from_words(cls, words: Iterable[int]) -> "WpfConfigBlock":
        buf = list(words)
        if len(buf) != CONFIG_WORDS:
            raise FrameError("E_CONFIG_LENGTH",
                             f"want {CONFIG_WORDS} words, got {len(buf)}")
        for word in buf:
            if not 0 <= word <= 0xFFFF:
                raise FrameError("E_WORD_RANGE")
        if buf[2] != sum(buf[3:]) & 0xFFFF:
            raise FrameError("E_CONFIG_CHECKSUM",
                             f"want {sum(buf[3:]) & 0xFFFF}, got {buf[2]}")
        if buf[76] not in (0, 1):
            raise FrameError("E_CONFIG", f"clock_domain_verified={buf[76]}")
        def pair(index: int) -> int:
            return _s32(buf[index], buf[index + 1])
        cfg = cls(
            ver=buf[0], magic=buf[1], cfg_epoch=buf[3], kin_cal=buf[4],
            elbow_sign=_s16(buf[5]),
            shoulder_home=pair(6), elbow_home=pair(8),
            l1=pair(10), l2=pair(12),
            zero1=pair(14), zero2=pair(16),
            zero3=pair(18), zero4=pair(20),
            mm_per_count_nm=pair(22),
            enc_dir=_s16(buf[24]), enc_bridge_valid=buf[25],
            enc_bridge_epoch=buf[26], enc_bridge_enable=buf[27],
            enc_max_age_ms=buf[28], frame_max_age_ms=buf[29],
            capture_to_start_ms=buf[30],
            latency_max_ms=buf[31],
            belt_speed=pair(32), reach_min=pair(34), reach_max=pair(36),
            speed1=pair(38), speed2=pair(40),
            speed3=pair(42), speed4=pair(44),
            tray_rows=buf[46], tray_cols=buf[47],
            pitch_x=pair(48), pitch_y=pair(50),
            origin_x=pair(52), origin_y=pair(54),
            tray_angle=pair(56), tray_mode=buf[58],
            vac_dwell_ms=buf[59],
             vac_fb_enable=buf[60],
            vac_fb_timeout_ms=buf[61],
            pick_z=pair(62), lift_z=pair(64), place_z=pair(66),
            j4_max=pair(68), ik_tol=pair(70), tray_tol=pair(72),
            cycle_ms=buf[74],
            stage_enable=buf[75],
            clock_domain_verified=bool(buf[76]),
            reserved=buf[77],
        )
        cfg.validate()
        return cfg

    def validate(self) -> None:
        def bad(detail: str) -> None:
            raise FrameError("E_CONFIG", detail)

        if self.ver != 1:
            bad(f"ver={self.ver}")
        if self.magic != CONFIG_MAGIC:
            bad(f"magic=0x{self.magic:04X}")
        if self.kin_cal != 1:
            bad("kin_cal")
        if self.elbow_sign not in (-1, 1):
            bad("elbow_sign")
        if self.shoulder_home == 0 and self.elbow_home == 0:
            bad("home zero")
        if self.l1 <= 0 or self.l2 <= 0:
            bad("link length")
        if self.mm_per_count_nm <= 0:
            bad("mm_per_count")
        if self.enc_dir not in (-1, 1):
            bad("enc_dir")
        if (self.enc_bridge_valid != 1 or self.enc_bridge_enable != 1
                or self.enc_bridge_epoch <= 0):
            bad("encoder bridge")
        if self.enc_max_age_ms <= 0 or self.frame_max_age_ms <= 0:
            bad("age")
        if self.latency_max_ms <= 0:
            bad("latency")
        if not 0 <= self.capture_to_start_ms <= self.latency_max_ms:
            bad("capture_to_start")
        if self.belt_speed < 0:
            bad("belt_speed")
        if self.reach_min < 0 or self.reach_max <= self.reach_min:
            bad("reach")
        if min(self.speed1, self.speed2, self.speed3, self.speed4) <= 0:
            bad("speed")
        if not (1 <= self.tray_rows <= 64 and 1 <= self.tray_cols <= 64):
            bad("tray rows/cols")
        if self.tray_rows * self.tray_cols > TRAY_CAPACITY_LIMIT:
            bad("tray capacity")
        if self.pitch_x <= 0 or self.pitch_y <= 0:
            bad("pitch")
        if self.tray_mode != 1:
            bad("tray_mode")
        if self.tray_angle != 0:
            bad("tray_angle")
        if not 0 < self.j4_max <= J4_MAX_UNITS:
            bad("j4_max")
        for z in (self.pick_z, self.lift_z, self.place_z):
            if not 0 <= z <= self.j4_max:
                bad("z")
        if self.ik_tol <= 0 or self.tray_tol <= 0:
            bad("tolerance")
        if self.cycle_ms <= 0:
            raise FrameError("E_CYCLE_TIME", f"cycle_ms={self.cycle_ms}")
        if self.stage_enable not in (0, 1):
            bad("stage_enable")
        if self.vac_dwell_ms < 0:
            bad("vac_dwell")
        if self.vac_fb_enable not in (0, 1):
            bad("vac_fb_enable")
        if self.vac_fb_enable == 1 and self.vac_fb_timeout_ms <= 0:
            bad("vac_fb_timeout")
        if self.clock_domain_verified not in (False, True):
            bad("clock_domain_verified")
        if self.reserved != 0:
            bad("reserved")

    def check_epoch(self, epoch: int) -> None:
        if self.cfg_epoch != epoch:
            raise FrameError("E_EPOCH", f"cfg={self.cfg_epoch} plc={epoch}")


@dataclass(frozen=True)
class StageBlock:
    """D4200..D4223 stage block (24 words), checksum at index 23."""

    seq: int = 0
    phase: int = 0
    mode: int = 1
    slot: int = 0
    j1: int = 0
    j2: int = 0
    j3: int = 0
    j4: int = 0
    pred_x: int = 0
    cycle_ms: int = 0
    valid: int = 1
    epoch: int = 1

    def to_words(self) -> list[int]:
        words = [0] * STAGE_WORDS
        words[0] = self.seq & 0xFFFF
        words[1] = self.phase & 0xFFFF
        words[2] = self.mode & 0xFFFF
        words[3] = self.slot & 0xFFFF
        for index, value in ((4, self.j1), (6, self.j2), (8, self.j3),
                             (10, self.j4), (12, self.pred_x)):
            words[index], words[index + 1] = _split32_floor(value)
        words[14] = self.cycle_ms & 0xFFFF
        words[21] = self.valid & 0xFFFF
        words[22] = self.epoch & 0xFFFF
        words[23] = sum(words[0:23]) & 0xFFFF
        return words

    @classmethod
    def from_words(cls, words: Iterable[int]) -> "StageBlock":
        buf = list(words)
        if len(buf) != STAGE_WORDS:
            raise FrameError("E_STAGE_LENGTH",
                             f"want {STAGE_WORDS} words, got {len(buf)}")
        for word in buf:
            if not 0 <= word <= 0xFFFF:
                raise FrameError("E_WORD_RANGE")
        if buf[23] != sum(buf[0:23]) & 0xFFFF:
            raise FrameError("E_STAGE_CHECKSUM",
                             f"want {sum(buf[0:23]) & 0xFFFF}, got {buf[23]}")
        stage = cls(
            seq=buf[0], phase=buf[1], mode=buf[2], slot=buf[3],
            j1=_s32(buf[4], buf[5]), j2=_s32(buf[6], buf[7]),
            j3=_s32(buf[8], buf[9]), j4=_s32(buf[10], buf[11]),
            pred_x=_s32(buf[12], buf[13]), cycle_ms=_s32(buf[14], 0),
            valid=buf[21], epoch=buf[22],
        )
        stage.validate()
        return stage

    def validate(self) -> None:
        if self.phase not in STAGE_PHASES:
            raise FrameError("E_STAGE", f"phase={self.phase}")
        if self.mode != 1:
            raise FrameError("E_STAGE", f"mode={self.mode}")
        if self.valid != 1:
            raise FrameError("E_STAGE", f"valid={self.valid}")
        if self.epoch <= 0:
            raise FrameError("E_STAGE", f"epoch={self.epoch}")
        if self.slot < 0:
            raise FrameError("E_STAGE", f"slot={self.slot}")


def _check_axis_speeds(cfg: WpfConfigBlock,
                       pick: tuple[int, int, int, int],
                       lift: tuple[int, int, int, int],
                       place: tuple[int, int, int, int]) -> None:
    cycle_s = cfg.cycle_ms * 0.001
    if cycle_s <= 0:
        raise MotionRefused("E_CYCLE_TIME")
    caps = (cfg.speed1, cfg.speed2, cfg.speed3, cfg.speed4)
    scales = (100000.0, 100000.0, 100000.0, 10000.0)
    for index in range(4):
        cap = caps[index] * 0.001
        if cap <= 0:
            raise MotionRefused("E_SPEED_LIMIT_UNSET", f"axis={index + 1}")
        for value in (pick[index], lift[index],
                      lift[index] - pick[index], place[index] - lift[index]):
            speed = abs(value) / scales[index] / cycle_s
            if speed > cap:
                raise MotionRefused("E_AXIS_SPEED",
                                    f"axis={index + 1} {speed:.3f} > {cap:.3f}")


def _check_joint_limits(cfg: WpfConfigBlock,
                        pick: tuple[int, int, int, int],
                        lift: tuple[int, int, int, int],
                        place: tuple[int, int, int, int]) -> None:
    for joint in (pick[0], pick[1], pick[2], place[0], place[1], place[2]):
        if not 0 <= joint <= 27_000_000:
            raise MotionRefused("E_JOINT_LIMIT", f"{joint}")
    for z in (pick[3], lift[3], place[3]):
        if not 0 <= z <= cfg.j4_max:
            raise MotionRefused("E_JOINT_LIMIT", f"j4={z}")


_ERROR_MAP = {
    "E_KIN_UNCALIBRATED": 1001,
    "E_FRAME": 1002,
    "E_FRAME_MISSING": 1002,
    "E_ENCODER": 1003,
    "E_ENCODER_STALE": 1003,
    "E_REACH_FAR": 1004,
    "E_REACH_NEAR": 1004,
    "E_IK": 1004,
    "E_OUT_OF_ENVELOPE": 1004,
    "E_JOINT_LIMIT": 1005,
    "E_TIMEOUT": 1007,
    "E_VACUUM_FB": 1008,
    "E_TRAY": 1009,
    "E_TRAY_DUPLICATE": 1009,
    "E_TRAY_FULL": 1009,
    "E_TRAY_ANGLE_UNSUPPORTED": 1009,
    "E_TRAY_UNCONFIGURED": 1009,
    "E_SLOT": 1009,
    "E_NOT_APPROVED": 1010,
    "E_STAGE_DISABLED": 1011,
    "E_CONFIG": 1012,
    "E_CONFIG_EPOCH": 1012,
    "E_UNCONFIGURED_ENVELOPE": 1012,
    "E_LATENCY": 1012,
    "E_SPEED_LIMIT_UNSET": 1012,
    "E_CYCLE_TIME": 1013,
    "E_AXIS_SPEED": 1014,
    "E_ABORT": 1015,
    "E_MATH_NOT_VERIFIED": 1016,
}


@dataclass
class CycleController:
    """Disarmed-by-default cycle FSM (G7: no pick-success claim)."""

    kin: Kinematics = field(default_factory=Kinematics)
    joint_offsets_deg: tuple[float, float, float] | None = None
    runtime_approved: bool = False
    sequence: SeqTracker = field(default_factory=SeqTracker)
    envelope: ConveyorEnvelope = field(default_factory=ConveyorEnvelope)
    tray: TrayAllocator = field(default_factory=TrayAllocator)
    state: int = 0
    events: list[str] = field(default_factory=list)
    vacuum_commanded: bool = False
    j4_max_mm: float = J4_MAX_MM
    pick_z_mm: float = 0.0
    lift_z_mm: float = 0.0
    place_z_mm: float = 0.0
    tray_tol_mm: float = 1.0
    ik_tol_mm: float = 0.001

    def _limits_ok(self, j1: float, j2: float, j3: float) -> None:
        ox, oy, oz = self.joint_offsets_deg  # type: ignore[misc]
        for angle in (j1 + ox, j2 + oy, j3 + oz):
            if not 0.0 <= angle <= J_LIMIT_DEG:
                raise MotionRefused("E_JOINT_LIMIT", f"{angle:.3f}")

    def _j4_ok(self) -> None:
        if not 0.0 < self.j4_max_mm <= J4_MAX_MM:
            raise MotionRefused("E_JOINT_LIMIT", f"j4_max={self.j4_max_mm}")
        for z in (self.pick_z_mm, self.lift_z_mm, self.place_z_mm):
            if not 0.0 <= z <= self.j4_max_mm:
                raise MotionRefused("E_JOINT_LIMIT", f"j4={z}")

    def step(self, frame: Frame, counts_elapsed: int,
             counts_age_ms: int) -> int:
        """Plan one cycle; returns 82 (place planned) or 99 (fault).

        State 82 means "place planned and vacuum commanded"; it is NOT a
        confirmed pick (no vacuum sensor exists).
        """
        self.vacuum_commanded = False
        try:
            if not self.kin.calibrated:
                raise MotionRefused("E_KIN_UNCALIBRATED")
            if self.joint_offsets_deg is None:
                raise MotionRefused("E_OFFSETS_UNSET")
            if not self.runtime_approved:
                raise MotionRefused("E_NOT_APPROVED")
            self._j4_ok()
            self.sequence.accept(frame)
            self.tray.on_epoch(frame.epoch)
            predicted = self.envelope.check(frame.pick_x / 10_000.0,
                                            counts_elapsed, counts_age_ms)
            pick_y = frame.pick_y / 10_000.0
            self.envelope.check_reach(predicted, pick_y)
            shoulder, elbow, sign = self.kin._require()
            j1, j2, j3 = plc_ik_2r(
                predicted, pick_y, shoulder_home_deg=shoulder,
                elbow_home_deg=elbow, elbow_sign=sign,
                l1_mm=self.kin.l1_mm, l2_mm=self.kin.l2_mm,
                ik_tol_mm=self.ik_tol_mm, math_verified=True)
            self._limits_ok(j1, j2, j3)
            place_x = frame.place_x / 10_000.0
            place_y = frame.place_y / 10_000.0
            capacity = self.tray.rows * self.tray.columns
            if not 0 <= frame.place_slot < capacity:
                raise MotionRefused("E_SLOT", f"slot={frame.place_slot}")
            self.envelope.check_reach(place_x, place_y)
            pj1, pj2, pj3 = plc_ik_2r(
                place_x, place_y, shoulder_home_deg=shoulder,
                elbow_home_deg=elbow, elbow_sign=sign,
                l1_mm=self.kin.l1_mm, l2_mm=self.kin.l2_mm,
                ik_tol_mm=self.ik_tol_mm, math_verified=True)
            self._limits_ok(pj1, pj2, pj3)
            pose = self.tray.validate_slot(
                frame.place_slot, place_x, place_y,
                frame.track_key, self.tray_tol_mm)
            self.sequence.complete(frame.seq)
            self.tray.mark_done(frame.place_slot, frame.track_key)
            self.vacuum_commanded = True
            self.state = STATE_PLACE_PLANNED
            self.events.append(
                f"place_planned seq={frame.seq} slot={frame.place_slot} "
                f"pose={pose} "
                f"vacuum=commanded(no_sensor)")
        except (FrameError, MotionRefused) as exc:
            self.vacuum_commanded = False
            self.state = 99
            self.events.append(f"fault {exc.code}")
            raise
        return self.state


@dataclass(frozen=True)
class Status:
    """PLC -> WPF/Master status block (D4030..D4036, 7 words).

    `vacuum_commanded` is a command echo, NOT vacuum feedback and NOT a
    confirmed pick (G7). `state == 82` means place planned, not picked.
    """

    state: int
    error: int
    ack_seq: int
    done_seq: int
    slot_done: int
    flags: int
    epoch: int

    def __post_init__(self) -> None:
        self.validate()

    def to_words(self) -> list[int]:
        return [_u16(v) for v in (self.state, self.error, self.ack_seq,
                                  self.done_seq, self.slot_done, self.flags,
                                  self.epoch)]

    @classmethod
    def from_words(cls, words: Iterable[int]) -> "Status":
        buf = list(words)
        if len(buf) != STATUS_WORDS:
            raise FrameError("E_STATUS_LENGTH",
                             f"want {STATUS_WORDS} words, got {len(buf)}")
        for word in buf:
            if not 0 <= word <= 0xFFFF:
                raise FrameError("E_WORD_RANGE")
        return cls(*buf)

    def validate(self) -> None:
        if self.state not in STATES:
            raise FrameError("E_STATE", f"state={self.state}")
        if self.error != 0 and self.error not in ERROR_CODES:
            raise FrameError("E_ERROR_CODE", f"error={self.error}")
        if self.ack_seq < 0 or self.done_seq < 0:
            raise FrameError("E_SEQ", f"ack={self.ack_seq} done={self.done_seq}")
        if self.done_seq > self.ack_seq:
            raise FrameError("E_SEQ_ORDER", f"done={self.done_seq} ack={self.ack_seq}")
        if self.slot_done < 0:
            raise FrameError("E_SLOT", f"slot={self.slot_done}")
        if self.epoch <= 0:
            raise FrameError("E_EPOCH", f"epoch={self.epoch}")
        if not 0 <= self.flags <= 0xFFFF:
            raise FrameError("E_FLAGS", f"flags={self.flags}")

    def is_fault(self) -> bool:
        return (self.state in (STATE_RECOVERY, STATE_FAULT)
                or self.error != 0
                or bool(self.flags & ST_FAULT))

    def vacuum_commanded(self) -> bool:
        return bool(self.flags & ST_VACUUM_COMMANDED)


@dataclass
class Station02Fsm:
    """Station-02 PLC FSM parity model (offline, disarmed by default)."""

    cfg: WpfConfigBlock | None = None
    kin: Kinematics | None = None
    envelope: ConveyorEnvelope | None = None
    tray: TrayAllocator | None = None
    encoder: EncoderBridge | None = None
    sequence: SeqTracker = field(default_factory=SeqTracker)
    state: int = 0
    error: int = 0
    epoch: int = 1
    runtime_approved: bool = False
    safety_ready: bool = False
    arm_motion: bool = False
    dry_run: bool = False
    math_approved: bool = False
    stage_enable: bool = True
    vacuum_feedback: bool = False
    vacuum_commanded: bool = False
    tray_reset_flag: bool = False
    start_level: bool = False
    state_ticks: int = 0
    vac_ticks: int = 0
    ack_seq: int = 0
    done_seq: int = 0
    slot_done: int = 0
    stage: StageBlock | None = None
    events: list[str] = field(default_factory=list)
    _frame: Frame | None = None
    _counts_elapsed: int = 0
    _counts_age_ms: int = 0
    _pick_act: tuple[int, int, int, int] = (0, 0, 0, 0)
    _lift_act: tuple[int, int, int, int] = (0, 0, 0, 0)
    _place_act: tuple[int, int, int, int] = (0, 0, 0, 0)
    _place_lift_act: tuple[int, int, int, int] = (0, 0, 0, 0)
    _pred_x: int = 0
    _prev_enc_now: int | None = None
    _prev_enc_seq: int = 0
    _enc_idle_ms: int = 0

    MOVE_TIMEOUT_MS = 3000
    DESCEND_TIMEOUT_MS = 3000
    LIFT_TIMEOUT_MS = 3000
    TRAVERSE_TIMEOUT_MS = 5000
    PLACE_DESCEND_TIMEOUT_MS = 3000
    TICK_MS = 100
    RECOVERY_TICKS = 10

    def __post_init__(self) -> None:
        if self.cfg is not None:
            self.epoch = PLC_EPOCH_START
            self.sequence.epoch = self.epoch
            self._sync_config()

    def _sync_config(self) -> None:
        cfg = self.cfg
        if cfg is None:
            return
        if self.kin is None:
            self.kin = Kinematics(
                shoulder_home_deg=cfg.shoulder_home * 1e-5,
                elbow_home_deg=cfg.elbow_home * 1e-5,
                elbow_sign=cfg.elbow_sign,
                l1_mm=cfg.l1 / 10_000.0,
                l2_mm=cfg.l2 / 10_000.0,
                calibrated=cfg.kin_cal == 1,
            )
        if self.envelope is None:
            self.envelope = ConveyorEnvelope(
                mm_per_count=cfg.mm_per_count_nm * 1e-6,
                direction=cfg.enc_dir,
                capture_to_start_s=cfg.capture_to_start_ms / 1000.0,
                belt_speed_mm_s=cfg.belt_speed / 10.0,
                reach_min_mm=cfg.reach_min / 10_000.0,
                reach_max_mm=cfg.reach_max / 10_000.0,
                max_latency_s=cfg.latency_max_ms / 1000.0,
                encoder_max_age_ms=cfg.enc_max_age_ms,
            )
        if self.tray is None:
            self.tray = TrayAllocator(
                rows=cfg.tray_rows,
                columns=cfg.tray_cols,
                pitch_x_mm=cfg.pitch_x / 10_000.0,
                pitch_y_mm=cfg.pitch_y / 10_000.0,
                origin_x_mm=cfg.origin_x / 10_000.0,
                origin_y_mm=cfg.origin_y / 10_000.0,
                angle_deg=cfg.tray_angle * 1e-5,
            )

    def config_valid(self) -> bool:
        if self.cfg is None:
            return False
        try:
            self.cfg.validate()
        except FrameError:
            return False
        return self.cfg.cfg_epoch == self.epoch

    def motion_allowed(self) -> bool:
        return self.runtime_approved and self.arm_motion and self.safety_ready

    def vac_allowed(self) -> bool:
        return self.motion_allowed() and not self.dry_run

    def is_fault(self) -> bool:
        return (self.state in (STATE_RECOVERY, STATE_FAULT)
                or self.error != 0)

    def _fault(self, code: int, detail: str = "") -> None:
        self.error = code
        self.state = STATE_RECOVERY
        self.state_ticks = 0
        self.vacuum_commanded = False
        self.events.append(f"fault {code}" + (f" {detail}" if detail else ""))

    def _map_fault(self, exc: Exception) -> None:
        if isinstance(exc, FrameError):
            if exc.code == "E_CYCLE_TIME":
                code = 1013
            elif exc.code in (
                    "E_TRAY", "E_TRAY_DUPLICATE", "E_TRAY_FULL",
                    "E_TRAY_ANGLE_UNSUPPORTED", "E_TRAY_UNCONFIGURED",
                    "E_SLOT"):
                code = 1009
            else:
                code = 1002
        else:
            code = _ERROR_MAP.get(getattr(exc, "code", ""), 1002)
        self._fault(code, getattr(exc, "code", ""))

    def start(self) -> int:
        if self.state != STATE_IDLE:
            return self.state
        if self.cfg is None:
            self._fault(1012)
            return self.state
        try:
            self.cfg.validate()
            valid = True
            cycle_bad = False
        except FrameError as exc:
            valid = False
            cycle_bad = exc.code == "E_CYCLE_TIME"
        if not valid:
            self._fault(
                1001 if self.cfg.kin_cal != 1
                else 1013 if cycle_bad else 1012)
        elif self.cfg.cfg_epoch != self.epoch:
            self._fault(1012)
        elif not self.safety_ready:
            self._fault(1010)
        else:
            self.error = 0
            self.tray_reset_flag = False
            self.state = STATE_WAIT_POSE
            self.state_ticks = 0
        return self.state

    def receive_frame(self, frame: Frame, counts_elapsed: int,
                      counts_age_ms: int, *, host_now_ms: int | None = None,
                      liveness_ticks: int | None = None) -> int:
        if self.state != STATE_WAIT_POSE:
            return self.state
        self._frame = frame
        self._counts_elapsed = counts_elapsed
        self._counts_age_ms = counts_age_ms
        try:
            if self.cfg is not None and self.cfg.cycle_ms <= 0:
                raise MotionRefused("E_CYCLE_TIME")
            if not self.config_valid():
                raise MotionRefused("E_CONFIG")
            if not self.safety_ready:
                raise MotionRefused("E_NOT_APPROVED")
            cfg = self.cfg
            if cfg is None:
                raise MotionRefused("E_CONFIG")
            if cfg.clock_domain_verified:
                if host_now_ms is None:
                    raise FrameError("E_STALE", "host_now_ms missing")
                age = ((host_now_ms & 0xFFFFFFFF)
                       - (frame.capture_ms & 0xFFFFFFFF)) & 0xFFFFFFFF
                if age > cfg.frame_max_age_ms:
                    raise FrameError("E_STALE", f"age={age}ms")
            else:
                if frame.capture_ms == 0:
                    raise FrameError("E_CAPTURE_TS")
                if liveness_ticks is None or liveness_ticks < 0:
                    raise FrameError("E_STALE", "liveness_ticks missing")
                if liveness_ticks * self.TICK_MS >= cfg.frame_max_age_ms:
                    raise FrameError("E_STALE", f"ticks={liveness_ticks}")
            self.sequence.accept(frame)
            self.ack_seq = frame.seq
            self.state = STATE_PLAN
            self.state_ticks = 0
        except (FrameError, MotionRefused) as exc:
            self._map_fault(exc)
        return self.state

    def plan(self) -> int:
        if self.state != STATE_PLAN:
            return self.state
        try:
            self._sync_config()
            cfg = self.cfg
            if cfg is None or self.envelope is None or self.tray is None:
                raise MotionRefused("E_CONFIG")
            try:
                cfg.validate()
            except FrameError as exc:
                if exc.code == "E_CYCLE_TIME":
                    raise MotionRefused("E_CYCLE_TIME")
                raise MotionRefused("E_CONFIG")
            if cfg.cfg_epoch != self.epoch:
                raise MotionRefused("E_CONFIG_EPOCH")
            frame = self._frame
            if frame is None:
                raise MotionRefused("E_FRAME_MISSING")
            if not self.motion_allowed():
                raise MotionRefused("E_NOT_APPROVED")

            if self._counts_elapsed < 0:
                raise MotionRefused("E_ENCODER", f"delta={self._counts_elapsed}")
            if self.encoder is None:
                raise MotionRefused("E_ENCODER", "bridge missing")
            if self.encoder is not None:
                enc = self.encoder
                enc.check(cfg.enc_bridge_epoch, cfg.enc_max_age_ms)
                enc.delta_since(frame.encoder_count)
                if self._prev_enc_now is not None:
                    if (enc.enc_now == self._prev_enc_now
                            and enc.enc_seq == self._prev_enc_seq):
                        self._enc_idle_ms += self.TICK_MS
                    else:
                        self._enc_idle_ms = 0
                    enc.check_moving(self._prev_enc_now, self._prev_enc_seq,
                                     cfg.belt_speed > 0, self._enc_idle_ms,
                                     cfg.enc_max_age_ms)
                self._prev_enc_now = enc.enc_now
                self._prev_enc_seq = enc.enc_seq
            predicted = self.envelope.check(frame.pick_x / 10_000.0,
                                            self._counts_elapsed,
                                            self._counts_age_ms)
            pick_y = frame.pick_y / 10_000.0
            self.envelope.check_reach(predicted, pick_y)
            place_x = frame.place_x / 10_000.0
            place_y = frame.place_y / 10_000.0
            self.envelope.check_reach(place_x, place_y)
            pj1, pj2, pj3 = plc_ik_2r(
                predicted, pick_y,
                shoulder_home_deg=cfg.shoulder_home * 1e-5,
                elbow_home_deg=cfg.elbow_home * 1e-5,
                elbow_sign=cfg.elbow_sign,
                l1_mm=cfg.l1 / 10_000.0, l2_mm=cfg.l2 / 10_000.0,
                ik_tol_mm=cfg.ik_tol / 10_000.0, math_verified=True)
            qj1, qj2, qj3 = plc_ik_2r(
                place_x, place_y,
                shoulder_home_deg=cfg.shoulder_home * 1e-5,
                elbow_home_deg=cfg.elbow_home * 1e-5,
                elbow_sign=cfg.elbow_sign,
                l1_mm=cfg.l1 / 10_000.0, l2_mm=cfg.l2 / 10_000.0,
                ik_tol_mm=cfg.ik_tol / 10_000.0, math_verified=True)
            pick = (int(round(pj1 * 100000)) + cfg.zero1,
                    int(round(pj2 * 100000)) + cfg.zero2,
                    int(round(pj3 * 100000)) + cfg.zero3,
                    cfg.pick_z + cfg.zero4)
            lift = (pick[0], pick[1], pick[2], cfg.lift_z + cfg.zero4)
            place = (int(round(qj1 * 100000)) + cfg.zero1,
                     int(round(qj2 * 100000)) + cfg.zero2,
                     int(round(qj3 * 100000)) + cfg.zero3,
                     cfg.place_z + cfg.zero4)
            _check_joint_limits(cfg, pick, lift, place)
            self.tray.validate_slot(frame.place_slot, place_x, place_y,
                                    frame.track_key,
                                    cfg.tray_tol / 10_000.0)
            _check_axis_speeds(cfg, pick, lift, place)
            if not self.math_approved:
                raise MotionRefused("E_MATH_NOT_VERIFIED")
            if cfg.stage_enable != 1:
                raise MotionRefused("E_STAGE_DISABLED")
            self._pick_act = pick
            self._lift_act = lift
            self._place_act = place
            self._place_lift_act = (place[0], place[1], place[2],
                                    cfg.lift_z + cfg.zero4)
            self._pred_x = int(round(predicted * 10_000.0))
            self.stage = StageBlock(
                seq=frame.seq, phase=1, mode=1, slot=frame.place_slot,
                j1=lift[0], j2=lift[1], j3=lift[2], j4=lift[3],
                pred_x=self._pred_x, cycle_ms=cfg.cycle_ms, valid=1,
                epoch=self.epoch)
            self.error = 0
            self.state = STATE_MOVE
            self.state_ticks = 0
            self.events.append(f"stage phase=1 seq={frame.seq}")
        except (FrameError, MotionRefused) as exc:
            self._map_fault(exc)
        return self.state

    def _stage_for(self, phase: int, pose: tuple[int, int, int, int]) -> None:
        if self.stage is None or self.cfg is None:
            return
        self.stage = StageBlock(
            seq=self.stage.seq, phase=phase, mode=1,
            slot=self.stage.slot, j1=pose[0], j2=pose[1], j3=pose[2],
            j4=pose[3], pred_x=self._pred_x, cycle_ms=self.cfg.cycle_ms,
            valid=1, epoch=self.epoch)

    def _motion_gate(self) -> bool:
        if not self.config_valid():
            if self.cfg is not None and self.cfg.cycle_ms <= 0:
                try:
                    self.cfg.validate()
                except FrameError as exc:
                    if exc.code == "E_CYCLE_TIME":
                        self._fault(1013)
                        return False
            self._fault(1012)
            return False
        if not self.safety_ready or not self.motion_allowed():
            self._fault(1010)
            return False
        return True

    def _vacuum_fb_ok(self) -> bool:
        if not self.vac_allowed():
            return True
        if (self.cfg is not None and self.cfg.vac_fb_enable == 1
                and not self.vacuum_feedback):
            self._fault(1008)
            return False
        return True

    def in_position(self) -> int:
        if self.state not in (STATE_MOVE, STATE_DESCEND,
                              STATE_LIFT, STATE_TRAVERSE):
            return self.state
        if not self._motion_gate():
            return self.state
        if self.state in (STATE_LIFT, STATE_TRAVERSE):
            self.vacuum_commanded = self.vac_allowed()
            if not self._vacuum_fb_ok():
                return self.state
        if self.state == STATE_MOVE:
            self.state = STATE_DESCEND
            self.state_ticks = 0
            self._stage_for(2, self._pick_act)
        elif self.state == STATE_DESCEND:
            self.state = STATE_ARRIVE
            self.state_ticks = 0
        elif self.state == STATE_LIFT:
            self.state = STATE_TRAVERSE
            self.state_ticks = 0
            self._stage_for(4, self._place_lift_act)
        elif self.state == STATE_TRAVERSE:
            self.state = STATE_PLACE_DESCEND
            self.state_ticks = 0
            self._stage_for(5, self._place_act)
        return self.state

    def arrive(self) -> int:
        if self.state == STATE_ARRIVE:
            if not self._motion_gate():
                return self.state
            self.state = STATE_VACUUM
            self.state_ticks = 0
            self.vac_ticks = 0
        return self.state

    def _advance_vacuum(self) -> None:
        if self.state != STATE_VACUUM or self.cfg is None:
            return
        if not self._motion_gate():
            return
        self.vacuum_commanded = self.vac_allowed()
        elapsed = self.vac_ticks * self.TICK_MS
        if elapsed < self.cfg.vac_dwell_ms:
            return
        if self.cfg.vac_fb_enable == 1 and self.vac_allowed():
            if self.vacuum_feedback:
                self.state = STATE_LIFT
                self.state_ticks = 0
                self._stage_for(3, self._lift_act)
                self.events.append("stage phase=3")
            elif elapsed >= self.cfg.vac_fb_timeout_ms:
                self._fault(1008)
        else:
            self.state = STATE_LIFT
            self.state_ticks = 0
            self._stage_for(3, self._lift_act)
            self.events.append("stage phase=3")

    def tick(self) -> int:
        if self.state == STATE_RECOVERY:
            self.state_ticks += 1
            if self.state_ticks >= self.RECOVERY_TICKS:
                self.state = STATE_FAULT
                self.state_ticks = 0
            return self.state
        self.state_ticks += 1
        if self.state == STATE_VACUUM:
            self.vac_ticks += 1
            self._advance_vacuum()
        elif self.state in (STATE_MOVE, STATE_DESCEND,
                            STATE_LIFT, STATE_TRAVERSE,
                            STATE_PLACE_DESCEND):
            if not self._motion_gate():
                return self.state
            if self.state in (STATE_LIFT, STATE_TRAVERSE,
                              STATE_PLACE_DESCEND):
                self.vacuum_commanded = self.vac_allowed()
                if not self._vacuum_fb_ok():
                    return self.state
            timeout = {
                STATE_MOVE: self.MOVE_TIMEOUT_MS,
                STATE_DESCEND: self.DESCEND_TIMEOUT_MS,
                STATE_LIFT: self.LIFT_TIMEOUT_MS,
                STATE_TRAVERSE: self.TRAVERSE_TIMEOUT_MS,
                STATE_PLACE_DESCEND: self.PLACE_DESCEND_TIMEOUT_MS,
            }[self.state]
            if self.state_ticks * self.TICK_MS >= timeout:
                self._fault(1007)
        elif (self.state == STATE_PLACE_PLANNED and self.state_ticks >= 1
              and not self.start_level):
            self.state = STATE_IDLE
            self.state_ticks = 0
        return self.state

    def place_done(self) -> int:
        if self.state == STATE_PLACE_DESCEND:
            if not self._motion_gate():
                return self.state
            self.vacuum_commanded = self.vac_allowed()
            if not self._vacuum_fb_ok():
                return self.state
            frame = self._frame
            self.done_seq = frame.seq if frame else 0
            self.slot_done = frame.place_slot if frame else 0
            if frame is not None and self.tray is not None:
                self.tray.mark_done(frame.place_slot, frame.track_key)
            self.state = STATE_PLACE_PLANNED
            self.state_ticks = 0
            self.vacuum_commanded = False
            self.stage = None
            self.events.append("place_planned(no_sensor)")
        return self.state

    def abort(self) -> int:
        if self.state not in (STATE_IDLE, STATE_RECOVERY, STATE_FAULT):
            self._fault(1015)
        return self.state

    def reset(self) -> int:
        if (self.state in (STATE_RECOVERY, STATE_FAULT)
                and self.safety_ready and self.config_valid()):
            self.error = 0
            self.state = STATE_IDLE
            self.state_ticks = 0
            self.vac_ticks = 0
            self.vacuum_commanded = False
            self.tray_reset_flag = False
        return self.state

    def tray_reset(self) -> int:
        if self.state != STATE_IDLE or not self.safety_ready:
            return self.epoch
        return self.force_tray_reset()

    def force_tray_reset(self) -> int:
        self.epoch = 1 if self.epoch >= 32767 else self.epoch + 1
        self.sequence.restart(epoch=self.epoch)
        if self.tray is not None:
            self.tray.reset()
        if self.cfg is not None:
            self.cfg = replace(self.cfg, cfg_epoch=self.epoch)
        self.ack_seq = 0
        self.done_seq = 0
        self.slot_done = 0
        self.tray_reset_flag = True
        return self.epoch

    def status_flags(self) -> int:
        flags = 0
        if self.state == STATE_IDLE and self.config_valid() and self.safety_ready:
            flags |= ST_READY
        if self.state in (STATE_WAIT_POSE, STATE_PLAN, STATE_MOVE,
                          STATE_DESCEND, STATE_ARRIVE, STATE_VACUUM,
                          STATE_LIFT, STATE_TRAVERSE, STATE_PLACE_DESCEND):
            flags |= ST_BUSY
        if self.is_fault():
            flags |= ST_FAULT
        if self.vacuum_commanded:
            flags |= ST_VACUUM_COMMANDED
        if self.runtime_approved:
            flags |= ST_RUNTIME_APPROVED
        if self.tray_reset_flag:
            flags |= ST_TRAY_RESET
        return flags

    def status(self) -> Status:
        return Status(self.state, self.error, self.ack_seq, self.done_seq,
                      self.slot_done, self.status_flags(), self.epoch)


@dataclass(frozen=True)
class AxisSpeedLimits:
    """Per-axis speed limits (G4). Reference-axis speed is not a safety limit."""

    j_deg_s: tuple[float, float, float] = (0.0, 0.0, 0.0)
    z_mm_s: float = 0.0


def check_axis_speeds(deltas_deg: tuple[float, float, float], z_mm: float,
                      cycle_s: float, limits: AxisSpeedLimits) -> None:
    if cycle_s <= 0:
        raise MotionRefused("E_CYCLE_TIME")
    speeds = [abs(d) / cycle_s for d in deltas_deg]
    speeds.append(abs(z_mm) / cycle_s)
    caps = list(limits.j_deg_s) + [limits.z_mm_s]
    for index, (speed, cap) in enumerate(zip(speeds, caps), start=1):
        if cap <= 0:
            raise MotionRefused("E_SPEED_LIMIT_UNSET", f"axis={index}")
        if speed > cap:
            raise MotionRefused("E_AXIS_SPEED", f"axis={index} {speed:.3f} > {cap:.3f}")
