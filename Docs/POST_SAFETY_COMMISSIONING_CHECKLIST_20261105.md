# Non-Operational Commissioning Handoff: Offline Center & Tilt Angle Vision

**Document ID**: `CHECKLIST-20261105-OFFLINE-CENTER-ANGLE`  
**Date**: 2026-11-05 (Non-Operational Revision)  
**Status**: NOT VERIFIED / PENDING SITE COMMISSIONING  
**Classification**: INFORMATIONAL HANDOFF ONLY — DO NOT OPERATE

---

> ### CRITICAL NOTICE: NO PHYSICAL ACTUATION PERMITTED
> This document is a **non-operational engineering handoff**. It does **NOT** direct, authorize, or permit any physical motion, manual jogging, relay trip testing, VFD start/stop, conveyor displacement, camera rewiring, network reconfiguration, or live PLC commands.
> 
> All physical equipment states, optical alignments, and site wiring are **strictly UNKNOWN** from software context.
> The design, planning, and execution of any actual physical commissioning procedure **must be separately planned and authorized by the certified site safety engineer**.

---

## 1. Safety Hardware & Emergency Stop Boundary
- **Current Physical State**: **UNKNOWN** (actual physical existence, wiring routes, and contactor loop integrity remain uninspected; approved electrical and safety schematics pending on-site review).
- **Established System Facts**:
  - Crevis ST-1228 digital input DI0 provides auxiliary software diagnostic telemetry only. It is **NOT** a certified safety input and must never be treated as proof of safety loop integrity.
- **Handoff Requirement**:
  - The site safety engineer must verify whether approved electrical/safety drawings specify independent hardwired safety loops and verify actual installation through a separately authorized site review.
  - Actual physical existence, wiring topology, and contactor configurations remain strictly **UNKNOWN** from software context.
  - *No physical actuation, pushbutton depression, or relay trip testing is directed by this software document.*
---

## 2. Station 01 Optical Interface (Basler USB)
- **Current Physical State**: **UNKNOWN** (mechanical bracket rigidity, optical focus lock, aperture ring set-screws, polarizing filters, and strobe wiring uninspected).
- **Established System Facts**:
  - Software evaluation is strictly restricted to offline synthetic image fixtures and local file video playback.
  - No live camera streaming or hardware synchronization has been validated on-site.
- **Handoff Requirement**:
  - Any physical adjustment of lenses, optical brackets, or strobe pulse signals from the Crevis slice requires authorized commissioning review and locked electrical isolation before inspection.
  - *No physical camera adjustment, strobe triggering, or live capture is directed by this document.*

---

## 3. Station 02 SCARA & Camera Interface (Hikrobot GigE)
- **Current Physical State**: **UNKNOWN** (physical CAT6 cabling, industrial switch routing, and dedicated NIC bindings uninspected).
- **Established System Facts**:
  - Station 02 SCARA robot is **uncommissioned and reserved**. No motion commands may be directed to Station 02.
  - Network adapters, IP addresses, and MVS driver filter bindings must remain untouched.
- **Handoff Requirement**:
  - Any future evaluation of Station 02 requires a dedicated, independently approved commissioning plan.
  - *No network adapter reconfiguration, IP reassignment, or camera communication is directed by this document.*

---

## 4. Conveyor Motion & Encoder Scaling Kinematics ($K_{enc}$)
- **Current Physical State**: **UNKNOWN** (encoder wheel coupling, belt stretch, Crevis ST-5114 pulse ratio, and nominal speed calibration unmeasured).
- **Established System Facts**:
  - Software models use nominal mathematical constants; no measured encoder pulse-to-distance ratio ($K_{enc}$) has been established for this physical line.
  - The offline center/angle evaluator operates strictly in image pixel coordinates ($px$) with millimeter outputs kept null, preventing motion implications.
- **Handoff Requirement**:
  - Determining true physical encoder pulses per millimeter requires an authorized calibration procedure designed by the commissioning engineer with lockout/tagout (LOTO) protocols.
  - *Do NOT jog the conveyor, do NOT move the belt 1000 mm, do NOT start the VFD, and do NOT perform live encoder measurement under this software handoff.*

---

## 5. Optical Homography & Workspace Alignment
- **Current Physical State**: **UNKNOWN** (ambient lighting gradients, conveyor reflections, lens distortion coefficients, and physical origin unverified; baseline demo video physical origin is unverified).
- **Established System Facts**:
  - The offline evaluation tool operates in pixel space ($C_x, C_y\text{ px}$, $\theta\text{ deg}$ modulo $90^\circ$) without claiming sub-millimeter factory calibration.
- **Handoff Requirement**:
  - Planar homography calibration using precision dot-grid or checkerboard targets must be scheduled during authorized on-site optical commissioning.
  - *No physical target placement or live calibration routine is directed by this document.*

---

## 6. TwinCAT Safety Gates & Compile-Time Status
- **Current Physical State**: **DISARMED / NON-OPERATIONAL**.
- **Established System Facts**:
  - TwinCAT compile-time production gate `MAIN.bLegacyMotionPublisherAllow = FALSE` remains locked.
  - `MAIN.bAutoDispatchEnable = FALSE` and manual belt jogging commands are disarmed in software.
  - Zero live ADS or MC writes have been performed.
- **Handoff Requirement**:
  - Compile gates must remain locked `FALSE`.
  - Production motion authorization may only be considered after items 1–5 have received formal, documented sign-off from the certified site safety authority.
