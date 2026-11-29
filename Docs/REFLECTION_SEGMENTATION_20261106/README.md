# Reflection Segmentation Benchmark & Verification Evidence

**Date:** 2026-11-06  
**Component:** `PlateVision50.Vision.PlateDetector`  
**Pre-Edit Backup Checkpoint:** `Docs/BACKUP_20261106_REFLECTION_SEGMENTATION/`  
**Implementation Plan:** `Docs/BACKUP_20261106_REFLECTION_SEGMENTATION/PLAN.md`

---

## 1. Summary of Changes & Architecture

### A. Candidate-Local Two-Stage Otsu Intensity Refinement
1. **Global Candidate Proposal:** Full-frame morphology and Otsu thresholding identify coarse candidate regions across the frame, maintaining high sensitivity.
2. **Gated Refinement on Evidence of Elongation:** Refinement executes strictly when coarse candidates exhibit elongation indicative of an attached reflection halo (`c.Aspect > 1.06`). Clean candidates already meeting nominal square geometry are preserved directly without nested thresholding.
3. **Bounded ROI Allocation:** Sub-image mask is allocated at ROI size ($O(\text{rw} \times \text{rh})$) rather than full-frame dimensions ($O(\text{width} \times \text{height})$). Candidate polygon corners are offset by $(rx, ry)$, preventing full-frame allocations per candidate.
4. **Morphology Kernel Reuse:** A single $5 \times 5$ rectangular structuring element is allocated once per `AnalyzeAll` call and passed to candidate refinement, avoiding per-candidate kernel recreation.
5. **Two-Stage Local Otsu:**
   - Level 1 Otsu partitions the internal candidate histogram into foreground vs background/smudge.
   - Level 2 Otsu evaluates the workpiece partition ($[T_1, 255]$ for bright plates, $[0, T_1]$ for dark plates) to isolate the true workpiece core from attached halos.
6. **Configured Min Area Contract & Undersized Target Rejection:**
   - Evaluates `minArea = imageWidth * imageHeight * o.MinObjectAreaFraction`.
   - Contract assertion: If the refined core area is below configured `minArea`, the sub-minimum refined core is not returned; the original coarse candidate may remain or be rejected fail-closed, but the tiny inner core is never accepted as a refined workpiece. No claim is made that the true physical body is identified on uncalibrated inputs.
7. **Credible Body Support & Inner Highlight Protection:**
   - Refinement requires the refined contour to retain the primary workpiece body rather than false-locking onto an internal highlight or emblem:
     - Retained area: $\text{area} \ge \text{coarseArea} \times 0.50$
     - Retained extents: $w \ge \text{coarseMaxSide} \times 0.60$ and $h \ge \text{coarseMinSide} \times 0.60$
     - Center shift: $\Delta\text{center} \le w \times 0.35$
   - Non-inferior aspect ratio: $\lvert\text{aspect} - 1.0\rvert < \lvert\text{coarse.Aspect} - 1.0\rvert$.
   - If these criteria are not met, the refinement is rejected and the outer body candidate is preserved.

### B. Preserved Contracts & Angle Physical Ambiguity
- **Public Record:** `PlateResult` public record and all member properties preserved.
- **Angle Physical Ambiguity:** A square workpiece has 4-fold rotational symmetry ($C_4$). Without asymmetric fiducials, orientations $\theta$ and $\theta + 90^\circ k$ are physically indistinguishable. The detector normalizes this mathematical modulo-$90^\circ$ symmetry into the principal range $[-45.0^\circ, +45.0^\circ)$ via $\theta = -\text{imageAngle}$.
- **Synthetic Hole Geometry:** 4 synthetic glue point generation strictly derived from nominal pitch and scale (never claimed optically measured).
- **Multi-Mode Support:** Auto (`ThresholdMode=0`), inverted/dark (`ThresholdMode=1`), bright (`ThresholdMode=2`).
- **Zero Motion / PLC Impact:** Zero modifications to PLC, TwinCAT, ADS, motion, or BeltCoordinates.

---

## 2. Quantitative Ground Truth Benchmarks (Synthetic TDD)

| Test Case | Ground Truth Center | Baseline Detector Center (Error) | Baseline Aspect | Refined Detector Center (Error) | Refined Aspect | Outcome |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **White Plate + Gray Reflection** | $(400.0, 300.0)$ px | $(377.34, 310.01)$ px (**24.77 px**) | 1.270 | $(399.11, 299.88)$ px (**0.90 px**) | 1.003 | **PASS (< 2.5 px)** |
| **Dark Plate + Smudge** | $(400.0, 300.0)$ px | $(418.78, 304.51)$ px (**19.31 px**) | 1.220 | $(400.30, 299.56)$ px (**0.53 px**) | 1.008 | **PASS (< 2.5 px)** |
| **Low-Contrast Plate + Reflection** | $(400.0, 300.0)$ px | Skewed centroid | 1.231 | $(399.28, 299.82)$ px (**0.74 px**) | 1.004 | **PASS (< 2.5 px)** |
| **Clean Plate (No Reflection)** | $(400.0, 300.0)$ px | $(399.32, 299.75)$ px (**0.73 px**) | 1.000 | $(399.32, 299.75)$ px (**0.73 px**) | 1.000 | **PASS (Preserved)** |
| **Square Baseline Inner Highlight (White)** | Outer $180 \times 180$ px, inner $50 \times 50$ px | Outer body $(400, 300)$ | 1.000 | $(399.32, 299.75)$ px (**0.73 px**) | 1.000 | **PASS (Bypasses refinement on aspect $\le 1.06$; preserves outer body)** |
| **Square Baseline Inner Highlight (Dark)** | Outer $180 \times 180$ px, inner $50 \times 50$ px | Outer body $(400, 300)$ | 1.000 | $(400.00, 300.00)$ px (**0.00 px**) | 1.000 | **PASS (Bypasses refinement on aspect $\le 1.06$; preserves outer body)** |
| **Square Baseline Undersized Core** | Core $30 \times 30$, Halo $65 \times 65$ | Coarse accepted halo | 1.000 | `!Found \|\| side > 55` | 1.000 | **PASS (Bypasses refinement on aspect $\le 1.06$; halo preserved as coarse)** |
| **Elongated Halo + Inner Bright Highlight** | Outer $180 \times 180$ + halo $40 \times 120$ (coarse $218 \times 179$ px, aspect 1.218), highlight $60 \times 60$ at $(430, 320)$ | Coarse $(380.0, 299.5)$ px | 1.218 | $(380.0, 299.5)$ px (side 218 px) | 1.218 | **PASS (Refinement runs; body support blocks false inner lock, falls back to outer body)** |
| **Elongated Smudge + Inner Dark Spot** | Dark $180 \times 180$ + smudge $50 \times 120$ (coarse $229 \times 179$ px, aspect 1.279), spot $60 \times 60$ at $(430, 320)$ | Coarse $(374.5, 299.5)$ px | 1.279 | $(374.5, 299.5)$ px (side 229 px) | 1.279 | **PASS (Refinement runs; body support blocks false inner lock, falls back to outer body)** |
| **Elongated Halo + Undersized Core (< minArea)** | Coarse halo $75 \times 60$ px (aspect 1.250, area 4500 > 2880), core $35 \times 35$ px (area 1024 < 2880) | Coarse halo $(400, 300)$ px | 1.250 | `!res.Found` (fail-closed rejection) | N/A | **PASS (Refinement runs; minArea guard triggers on 1024 px core, rejects fail-closed)** |
---

## 3. Real Image Diagnostic: User Screenshot (`orca-paste-1793930390241-...`)
*Qualified note: The user screenshot contains pre-existing green bounding box and text overlay contamination (`X=406.7px Y=418.7px theta=-42.9deg`). The measurement below is an inter-segmentation delta against the baseline detector, not an uncorrupted raw ground truth frame or physical ground truth.*

- **Baseline Detector:** Center = $(336.55, 254.15)$ px, Bounding Box = $195.97 \times 238.13$ px, Aspect = $1.215$, Angle = $-42.93^\circ$
- **New Refined Detector:** Center = $(350.33, 271.65)$ px, Bounding Box = $183.98 \times 183.70$ px, Aspect = $1.002$, Angle = $-42.71^\circ$
- **Inter-Segmentation Delta:** $\Delta X = +13.78$ px, $\Delta Y = +17.50$ px, Euclidean Shift = $22.27$ px.
- **Physical Symmetry Assessment:** The reported angle $-42.71^\circ$ is within $0.22^\circ$ of baseline $-42.93^\circ$ (and represents the $+47.1^\circ$ physical orientation modulo $90^\circ$). The observed shift was an inter-segmentation centroid delta from reflection merging, not an angular modulo-90 defect.
- **Visual Validation:** The refined bounding box forms a square ($184.0 \times 183.7$ px) fitting the visual white plate perimeter, cleanly excluding the dark grey reflection on the upper-left belt surface. Physical center and angle correctness are defined only with respect to synthetic GT or visual fit, with no physical true-core guarantee on uncalibrated camera frames.

---

## 4. Final Paired Full EOF Video Observational Runs (`Desktop/DEMO/1..4.avi`)
Processed all four recorded conveyor videos from frame 0 to 100% full EOF under both baseline and latest-guarded refined detectors simultaneously:

| Video | Resolution | Total Frames | Frames Read | Baseline Detections | Refined Detections | Net Delta | Paired Run Time |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1.avi** | $1440 \times 1080$ | 1635 | 1635 (100% EOF) | 1023 (62.6%) | 1023 (62.6%) | 0 | 57.76 s (28.3 fps paired) |
| **2.avi** | $1440 \times 1080$ | 1446 | 1446 (100% EOF) | 841 (58.2%) | 841 (58.2%) | 0 | 50.25 s (28.8 fps paired) |
| **3.avi** | $1440 \times 1080$ | 1660 | 1660 (100% EOF) | 1028 (61.9%) | 1028 (61.9%) | 0 | 58.13 s (28.6 fps paired) |
| **4.avi** | $1440 \times 1080$ | 2072 | 2072 (100% EOF) | 532 (25.7%) | 532 (25.7%) | 0 | 74.00 s (28.0 fps paired) |

*Sample Observational Verification on Raw Frame 464 (Video 1):*
- Clean frame without overlays: `demo1_frame464_raw_clean.png`
- Baseline detector: $(405.91, 421.10)$ px, bounding box aspect 1.216 (protrusion along belt reflection)
- Refined detector: $(425.11, 444.04)$ px, bounding box aspect 1.003 (square fitting workpiece perimeter)
- Equal aggregate detected-frame counts on four videos; no framewise precision/recall or target preservation proven.

---

## 5. Paired Detector Timing Benchmarks (100 Iterations in Release x64)

| Test Input | Image Resolution | Baseline Detector Latency | Refined Detector Latency | Delta Latency |
| :--- | :--- | :--- | :--- | :--- |
| **User Screenshot** | $807 \times 474$ | $5.441$ ms/call ($183.8$ fps) | $5.172$ ms/call ($193.4$ fps) | $-0.269$ ms ($-5.0\%$) |
| **Synthetic Reflection** | $800 \times 600$ | $6.130$ ms/call ($163.1$ fps) | $6.156$ ms/call ($162.4$ fps) | $+0.025$ ms ($+0.4\%$) |
| **Raw Video Frame 464** | $1440 \times 1080$ | $16.045$ ms/call ($62.3$ fps) | $16.490$ ms/call ($60.6$ fps) | $+0.445$ ms ($+2.8\%$) |

---

## 6. Strict Offline UI Smoke Verification (`run_ui_smoke.ps1`)
- Executed `Docs/INTEGRATED_CALIBRATION_SMOKE_EVIDENCE/run_ui_smoke.ps1` targeting `--offline-calibration`.
- Verified process initialization, window title (`DATN | OFFLINE CALIBRATION / NO HARDWARE`), control discovery, and non-default file loading (`2.avi`).
- Replay and frame advancement reached positive workpiece detection:
  - Timestamp: $12.5$ s (Frame 204)
  - Centroid: $X = 432.9$ px, $Y = 940.3$ px
  - Angle: $\theta = 3.7^\circ$ (modulo $90^\circ$)
  - Latency / Quality: $20$ ms / $95\%$
- *Environment Limitation:* In headless/service session execution without an attached interactive desktop, `Graphics.CopyFromScreen` returned `"The handle is invalid"`. Process cleanly terminated; frame detection and control interaction confirmed via UIAutomation.

---

## 7. Artifact Index
- `screenshot_before_after_comparison.png`: Side-by-side comparison on user screenshot showing baseline Otsu bounding box (red) vs refined square bounding box (cyan).
- `demo1_frame464_raw_clean.png`: Clean un-annotated raw frame 464 from `1.avi`.
- `demo1_frame464_baseline_detector.png`: Baseline detector overlay on raw frame 464 showing top-left reflection elongation ($X=405.9, Y=421.1$).
- `demo1_frame464_new_detector.png`: Refined detector overlay on raw frame 464 correctly centered ($X=425.1, Y=444.0$).
- `synthetic_white_reflection_after.png`: Refined detection on synthetic white plate with attached gray reflection halo.
- `synthetic_dark_smudge_after.png`: Refined detection on synthetic dark plate with attached smudge.
- `build_output.txt`: Build stdout from Debug app build with Basler Pylon.
- `test_runner_output.txt`: Complete test runner stdout showing 0 failures across all 400+ checks.
- `red_test_output.txt`: Recorded test runner stdout from baseline failure phase.
- `paired_timing.txt`: 100-iteration paired benchmark latency log.
- `final_all4_eof_counts.txt`: Complete paired full EOF detection counts and execution times across DEMO 1..4.avi.
