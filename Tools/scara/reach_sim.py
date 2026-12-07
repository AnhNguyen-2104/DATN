"""Reach + catch simulation for SCARA (offline).

Run: python Tools/scara/reach_sim.py            # refuses: HOME geometry unknown
     python Tools/scara/reach_sim.py --fixture  # ARBITRARY math fixture only

Owner evidence 2026-12-02: at HOME J1=J2=J3=0 deg, J4=0 mm, linkage NOT
straight. The real bend angle / zero offsets are UNVERIFIED, so by default
this script must not print reach numbers. --fixture uses an arbitrary angle
purely to exercise the math; it is NOT machine geometry.
"""

from __future__ import annotations

import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

from pick_on_fly_model import (  # noqa: E402
    AxisSpeedLimits,
    MotionRefused,
    Kinematics,
    check_axis_speeds,
    ik_2r,
)

L1 = L2 = 230.0
REACH = L1 + L2
J_LIMIT = 270.0


def joint_ok(j1: float, j2: float, j3: float,
             offsets: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> bool:
    return all(0.0 <= a + o <= J_LIMIT for a, o in zip((j1, j2, j3), offsets))


def fixture_kin() -> Kinematics:
    """ARBITRARY math fixture (see test calibrated_kin). NOT machine data."""
    return Kinematics(shoulder_home_deg=-72.0, elbow_home_deg=37.0,
                      elbow_sign=1, calibrated=True)


def reach_map(kin: Kinematics, step_mm: float = 10.0,
              offsets: tuple[float, float, float] = (0.0, 0.0, 0.0)):
    reachable = total = 0
    min_r = math.inf
    for xi in range(0, int(REACH) + 1, int(step_mm)):
        for yi in range(0, int(REACH) + 1, int(step_mm)):
            total += 1
            try:
                j1, j2, j3 = ik_2r(float(xi), float(yi), kin)
            except MotionRefused:
                continue
            if joint_ok(j1, j2, j3, offsets):
                reachable += 1
                min_r = min(min_r, math.hypot(xi, yi))
    return reachable, total, min_r


def catch_window(belt_mm_s: float, latency_s: float) -> float:
    """Distance the part travels while the controller reacts."""
    return belt_mm_s * latency_s


def speed_check_example() -> None:
    limits = AxisSpeedLimits(j_deg_s=(60.0, 60.0, 60.0), z_mm_s=100.0)
    check_axis_speeds((30.0, 37.0, 20.0), 10.0, 0.5, limits)


def main() -> None:
    fixture = "--fixture" in sys.argv[1:]
    print("HOME geometry (bend angle, zero offsets) is UNVERIFIED machine data.")
    print("L1=L2=230 mm assumed; joint limit 0..270 deg (QD75 audit).")
    if not fixture:
        print("No reach numbers printed without measured geometry.")
        try:
            ik_2r(100.0, 0.0)
        except MotionRefused as exc:
            print(f"IK refuses as designed: {exc.code}")
        return

    kin = fixture_kin()
    print("\n--fixture: ARBITRARY angles (shoulder=-72, elbow=+37, sign=+1),"
          " NOT machine data.")
    reachable, total, min_r = reach_map(kin)
    print(f"grid 10 mm, quadrant, zero offsets: reachable {reachable}/{total} "
          f"({100.0*reachable/total:.1f}%), min radius {min_r:.1f} mm")

    print("\ncatch window (distance part travels during reaction):")
    for belt in (50.0, 100.0, 200.0):
        for lat in (0.05, 0.10, 0.20):
            print(f"  belt {belt:5.0f} mm/s x latency {lat*1000:3.0f} ms "
                  f"= {catch_window(belt, lat):6.1f} mm")

    print("\nper-axis speed check (limits 60 deg/s, 100 mm/s, 0.5 s cycle):")
    try:
        speed_check_example()
        print("  ok")
    except MotionRefused as exc:
        print(f"  refused: {exc.code} {exc}")

    print("\njoint limit probe (0..270, zero offsets, fixture):")
    for x, y in ((100.0, 0.0), (0.0, 100.0), (-100.0, 0.0), (0.0, -100.0),
                 (300.0, 0.0), (460.0, 0.0)):
        try:
            j1, j2, j3 = ik_2r(x, y, kin)
            print(f"  ({x:5.0f},{y:5.0f}) -> j1={j1:7.2f} j2={j2:7.2f} "
                  f"j3={j3:7.2f} within_0_270={joint_ok(j1, j2, j3)}")
        except MotionRefused as exc:
            print(f"  ({x:5.0f},{y:5.0f}) -> refused {exc.code}")

if __name__ == "__main__":
    main()
