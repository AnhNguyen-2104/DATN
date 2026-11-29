# GX Works2 Ladder Patch: `MAIN.Program.pou` Rung 5 (Axis 1 Positioning Start)

**Document**: `MAIN_rung_patch.md`  
**Target Project**: `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`  
**POU**: `MAIN` (`MAIN.Program.pou`, Program Setting: Scan List)  
**Location**: Rung 5 ("Start positon", Step 106..132)  
**Issue**: Axis 1 start gating: M110 alone cannot start Y10 while M100 is false

> **Live-expression correction (latest operator view)**: The current ladder topology is
> `Y10 = M100 AND (NOT XC OR M110)`. An earlier document statement that `M110` was a series
> contact after `ANI XC` is superseded. This patch is **NOT APPLIED**; MAIN and Scan assignment
> are still pending. Confirm the live rung in GX Works2 before editing.

---

## 1. Decoded Root Cause (Confirm Against Live Rung)

The latest live expression for the Axis 1 start rung is:

```text
Y10 = M100 AND (NOT XC OR M110)
```

`M100` is the one-scan homing start echo pulse (`PLS M100` from Rung 4). During normal tracking,
`M20` is OFF and `M100` is normally FALSE. `Tracking` State 20 raises `M110`; because `M100` is in
series with the whole `(NOT XC OR M110)` branch, `M110` alone does not energize `Y10`. If `X10`
does not return, Tracking remains in State 20. Confirm this behavior in the GX Works2 list view
before changing the rung.

Proposed fix (**not applied**):

```text
Y10 = (M100 OR M110) AND NOT XC AND X0 AND NOT M105 AND NOT X8 AND NOT X9 AND NOT XA
```

This keeps homing on `M100`, allows tracking to start on `M110`, and adds explicit ready/reset/alarm
gating to the Axis 1 start output. `Y11` and `Y12` are left at their original scope.

---

## 2. Before / After

### 2.1 Before (actual screenshot topology)

```text
[LD M100] --+--[/ XC ]--------------------------( Y10 )   Axis 1 start
            |
            +--[ M110 ]--------------------------( Y10 )   (parallel inside M100 branch)

[LD M100] -----[/ XD ]--------------------------( Y11 )   Axis 2 start, unchanged
[LD M100] -----[/ XE ]--------------------------( Y12 )   Axis 3 start, unchanged
```

Instruction list:

```text
LD    M100
ANI   XC
OUT   Y10
LD    M100
OR    M110
OUT   Y10
LD    M100
ANI   XD
OUT   Y11
LD    M100
ANI   XE
OUT   Y12
```

The two `OUT Y10` branches above are the same rung; the effective expression is
`Y10 = M100 AND (NOT XC OR M110)`.

### 2.2 After (corrected)

```text
|--+--[ M100 ]--+--[/ XC ]--[ X0 ]--[/ M105 ]--[/ X8 ]--[/ X9 ]--[/ XA ]--( Y10 )--|
|  |            |
|  +--[ M110 ]--+

|--[ M100 ]--------[/ XD ]--------------------------------------------------( Y11 )--|
|--[ M100 ]--------[/ XE ]--------------------------------------------------( Y12 )--|
```

Instruction list for `Y10` only:

```text
LD    M100
OR    M110
ANI   XC
AND   X0
ANI   M105
ANI   X8
ANI   X9
ANI   XA
OUT   Y10
```

`Y11` and `Y12` remain:

```text
LD    M100
ANI   XD
OUT   Y11

LD    M100
ANI   XE
OUT   Y12
```

Do not add `M110` to `Y11` or `Y12`. This is a 3-axis interpolation started from the Axis 1 reference
start (`Y10`); separate axis 2/3 starts would conflict. Do not add extra gates to `Y11`/`Y12` unless
a separate safe-start review requires it.

---

## 3. Why `M110` Only Drives `Y10`

- State 10 programs a 3-axis linear interpolation (`1503H`) with Axis 1 as the reference axis.
- QD75 starts subordinate Axes 2 and 3 from the Axis 1 start command.
- `M110` in parallel on `Y11` or `Y12` would issue conflicting independent starts.
- `X0` is QD75 ready; `X8/X9/XA` are axis alarms; `M105` is the programmatic cycle reset.

---

## 4. Exact GX Works2 Edit

1. Open `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY` in GX Works2.
2. Switch to Write Mode (`F2`).
3. Open `MAIN` in the ladder editor and locate Rung 5 (`Start positon`, Step 106).
4. Edit the `Y10` rung:
   - Remove the `M110` contact from the inner parallel branch after `M100`/`ANI XC`.
   - Insert `M110` as a parallel branch to the `M100` contact, ahead of `ANI XC`.
   - Keep `ANI XC` in series after the `(M100 OR M110)` block.
   - After `ANI XC`, insert `AND X0`, then `ANI M105`, then `ANI X8`, `ANI X9`, `ANI XA` in series.
   - Terminate at the single `OUT Y10` coil.
5. Leave `Y11` as `M100 -> ANI XD -> OUT Y11` and `Y12` as `M100 -> ANI XE -> OUT Y12`.
6. Compile (`F4`) and review every error/warning. Do not download until the bench checks pass.

Resulting `Y10` expression:

```text
(M100 OR M110) AND NOT XC AND X0 AND NOT M105 AND NOT X8 AND NOT X9 AND NOT XA -> Y10
```

---

## 5. Safety Boundary

This is a software start-logic correction only. It does not certify the machine. Before actuator
power is applied, verify independently:

1. Homing/OPR is complete for all three axes before `M1000` is issued. Tracking does not home.
2. Hardware over-travel limits (`FLS`/`RLS`) are wired and tested.
3. Hardwired E-stop circuits remove servo power independently of `M105`.
4. Z-down clearance and glue-valve dry-run are verified before enabling glue supply.

`M105` is a programmatic cycle reset, not a safety-rated E-stop. All hardware mappings remain
unverified by this offline work.
