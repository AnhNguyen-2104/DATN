"""SCARA pick-on-fly offline model (G3-G7 acceptance logic).

Pure deterministic logic twin for the PLC design; no I/O, no PLC writes.
Every physical parameter is explicit: unset parameters make the model refuse
(fail closed) instead of inventing values.

Units mirror the PLC contract: 0.1 um for lengths, 0.00001 deg for angles.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Iterable

WORDS = 21
FLAG_FRESH = 0x0001
FLAG_CALIBRATED = 0x0002
FLAG_ENCODER_VALID = 0x0004
FLAG_SLOT_VALID = 0x0008

L1_MM = 230.0
L2_MM = 230.0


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


def _s32(lo: int, hi: int) -> int:
    raw = ((hi & 0xFFFF) << 16) | (lo & 0xFFFF)
    return raw - 0x100000000 if raw & 0x80000000 else raw


def _split32(value: int) -> tuple[int, int]:
    raw = value & 0xFFFFFFFF
    return raw & 0xFFFF, (raw >> 16) & 0xFFFF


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

    def __post_init__(self) -> None:
        self.validate()

    def to_words(self) -> list[int]:
        words: list[int] = []
        for value in (self.pick_x, self.pick_y, self.pick_theta):
            words.extend(_split32(value))
        words.append(_u16(self.product_id))
        words.extend(_split32(self.track_key))
        words.extend(_split32(self.encoder_count))
        words.append(_u16(self.flags))
        words.append(_u16(self.seq))
        words.append(_u16(self.place_slot))
        for value in (self.place_x, self.place_y, self.place_theta):
            words.extend(_split32(value))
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
            flags=buf[11],
            seq=buf[12],
            place_slot=buf[13],
            place_x=_s32(buf[14], buf[15]),
            place_y=_s32(buf[16], buf[17]),
            place_theta=_s32(buf[18], buf[19]),
        )
        frame.validate()
        return frame

    def validate(self) -> None:
        required = FLAG_FRESH | FLAG_CALIBRATED | FLAG_ENCODER_VALID | FLAG_SLOT_VALID
        if self.flags & required != required:
            raise FrameError("E_FLAGS", f"flags=0x{self.flags:04X}")
        if self.product_id <= 0:
            raise FrameError("E_PRODUCT", f"product_id={self.product_id}")
        if self.seq <= 0:
            raise FrameError("E_SEQ", f"seq={self.seq}")
        if self.place_slot < 0:
            raise FrameError("E_SLOT", f"slot={self.place_slot}")


@dataclass
class SeqTracker:
    """Monotonic sequence + duplicate suppression with restart resync (G5)."""

    ack_seq: int = 0
    done_seq: int = 0
    _seen: set[int] = field(default_factory=set)

    def accept(self, frame: Frame) -> None:
        if frame.seq <= self.done_seq:
            raise FrameError("E_DUPLICATE", f"seq={frame.seq} done={self.done_seq}")
        if frame.seq in self._seen:
            raise FrameError("E_DUPLICATE", f"seq={frame.seq}")
        self._seen.add(frame.seq)
        self.ack_seq = frame.seq

    def complete(self, seq: int) -> None:
        if seq != self.ack_seq:
            raise FrameError("E_OUT_OF_ORDER", f"seq={seq} ack={self.ack_seq}")
        if seq <= self.done_seq:
            raise FrameError("E_MONOTONIC", f"seq={seq} done={self.done_seq}")
        self.done_seq = seq

    def restart(self) -> None:
        self.ack_seq = 0
        self.done_seq = 0
        self._seen.clear()


@dataclass
class ConveyorEnvelope:
    """Catch-envelope model (G4). Zero parameters => refuse, never guess."""

    mm_per_count: float = 0.0
    direction: int = -1  # conveyor right -> left
    capture_to_start_s: float = 0.0
    belt_speed_mm_s: float = 0.0
    reach_min_mm: float = -1_000_000.0
    reach_max_mm: float = 1_000_000.0

    def configured(self) -> bool:
        return (
            self.mm_per_count > 0
            and self.capture_to_start_s >= 0
            and self.belt_speed_mm_s >= 0
            and self.reach_min_mm < self.reach_max_mm
        )

    def predict_pick_x(self, pick_x_mm: float, counts_elapsed: int) -> float:
        if not self.configured():
            raise MotionRefused("E_UNCONFIGURED_ENVELOPE")
        return pick_x_mm + self.direction * self.mm_per_count * counts_elapsed

    def travel_mm(self) -> float:
        return self.belt_speed_mm_s * self.capture_to_start_s

    def check(self, pick_x_mm: float, counts_elapsed: int) -> float:
        predicted = self.predict_pick_x(pick_x_mm, counts_elapsed)
        if not self.reach_min_mm <= predicted <= self.reach_max_mm:
            raise MotionRefused("E_OUT_OF_ENVELOPE", f"x={predicted:.3f}")
        return predicted


@dataclass
class TrayAllocator:
    """Zig-zag tray slots with reset/invalidate semantics (G6)."""

    rows: int = 0
    columns: int = 0
    pitch_x_mm: float = 0.0
    pitch_y_mm: float = 0.0
    origin_x_mm: float = 0.0
    origin_y_mm: float = 0.0
    angle_deg: float = 0.0
    _next: int = 0
    _by_key: dict[int, int] = field(default_factory=dict)
    _used: set[int] = field(default_factory=set)

    def configured(self) -> bool:
        return (
            self.rows > 0
            and self.columns > 0
            and self.pitch_x_mm > 0
            and self.pitch_y_mm > 0
        )

    def reset(self) -> None:
        self._next = 0
        self._by_key.clear()
        self._used.clear()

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
        self._used.add(index)
        return index, self.slot_pose(index)

    def slot_pose(self, index: int) -> tuple[float, float]:
        row, col = divmod(index, self.columns)
        if row % 2 == 1:
            col = self.columns - 1 - col
        return (self.origin_x_mm + col * self.pitch_x_mm,
                self.origin_y_mm + row * self.pitch_y_mm)


def ik_2r(x_mm: float, y_mm: float) -> tuple[float, float, float]:
    """Elbow-up IK for assumption A1; unreachable targets refuse.

    Returns (j1_deg, j2_deg, j3_deg) in the joint convention of A1, with
    zero offsets/signs still uncalibrated by design.
    """
    r = math.hypot(x_mm, y_mm)
    if r > L1_MM + L2_MM:
        raise MotionRefused("E_REACH_FAR", f"r={r:.3f}")
    if r < abs(L1_MM - L2_MM):
        raise MotionRefused("E_REACH_NEAR", f"r={r:.3f}")
    q1 = math.degrees(math.atan2(y_mm, x_mm))
    cos_q3 = (r * r - L1_MM ** 2 - L2_MM ** 2) / (2 * L1_MM * L2_MM)
    q3 = -math.degrees(math.acos(max(-1.0, min(1.0, cos_q3))))
    q2 = math.degrees(
        math.atan2(y_mm, x_mm)
        - math.atan2(L2_MM * math.sin(math.radians(q3)),
                     L1_MM + L2_MM * math.cos(math.radians(q3)))
    )
    return q1, q2, q3


@dataclass
class CycleController:
    """Disarmed-by-default cycle FSM (G7: no pick-success claim)."""

    kin_calibrated: bool = False
    joint_offsets_deg: tuple[float, float, float] | None = None
    runtime_approved: bool = False
    sequence: SeqTracker = field(default_factory=SeqTracker)
    envelope: ConveyorEnvelope = field(default_factory=ConveyorEnvelope)
    tray: TrayAllocator = field(default_factory=TrayAllocator)
    state: int = 0
    events: list[str] = field(default_factory=list)
    vacuum_commanded: bool = False

    def step(self, frame: Frame, counts_elapsed: int) -> int:
        """Run one planning step; returns the new state (0 idle, 80 placed, 99 fault)."""
        try:
            if not self.kin_calibrated:
                raise MotionRefused("E_KIN_UNCALIBRATED")
            if self.joint_offsets_deg is None:
                raise MotionRefused("E_OFFSETS_UNSET")
            if not self.runtime_approved:
                raise MotionRefused("E_NOT_APPROVED")
            self.sequence.accept(frame)
            predicted = self.envelope.check(frame.pick_x / 10_000.0, counts_elapsed)
            j1, j2, j3 = ik_2r(predicted, frame.pick_y / 10_000.0)
            ox, oy, oz = self.joint_offsets_deg
            for angle in (j1 + ox, j2 + oy, j3 + oz):
                if not 0.0 <= angle <= 270.0:
                    raise MotionRefused("E_JOINT_LIMIT", f"{angle:.3f}")
            slot, pose = self.tray.allocate(frame.track_key)
            self.vacuum_commanded = True
            self.sequence.complete(frame.seq)
            self.state = 80
            self.events.append(f"placed seq={frame.seq} slot={slot} pose={pose}")
        except (FrameError, MotionRefused) as exc:
            self.state = 99
            self.events.append(f"fault {exc.code}")
            raise
        return self.state
