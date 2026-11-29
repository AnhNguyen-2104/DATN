# Reflection Segmentation Implementation Plan

**Timestamp:** 2026-11-06
**Checkpoint SHA256:**
- `App/Vision/Vision/PlateDetector.cs`: `f7de79090ea72b14d90c765f46e16a633bd5f874c53b84ca98ba96b9b2e9084d`
- `App/Tests/Program.cs`: `4dc8373deddc2bef13c93061f7027ee2790e6325f8477593ee1fbe5338ed018c`

---

## 1. Problem & Root Cause
- **Symptom:** In offline video / user screenshots, a white square workpiece on a dark conveyor belt has faint reflections/smudges (~110–150 gray intensity) along its edge.
- **Mechanism:** Global Otsu threshold on the full frame chooses a low threshold ($T \approx 105$) because the dark conveyor dominates 95%+ of the image pixels. The low threshold merges the adjacent belt reflection into the workpiece contour. Morphological closing fuses the reflection into a single merged blob, stretching the bounding box from a 1.0 aspect ratio square to an elongated rectangle (aspect $\approx 1.215$) and pulling the centroid by over 23 px away from the visual/synthetic reference center.
- **Angle vs Centroid:** The tilt angle is unaffected (within 0.1° of visual reference orientation), confirming no modulo-90 angular error. The error is purely centroid and bounding box distortion caused by reflection merging.

---

## 2. Refinement Architecture
1. **Candidate-Local Intensity Resegmentation:**
   - Keep the existing global Otsu pass to locate candidate ROIs across the frame (preserves sensitivity and broad detection).
   - For each candidate passing coarse filters, extract a bounded sub-image (ROI) around the candidate.
   - Within this local ROI, the histogram is balanced between workpiece and immediate background/halo (no longer skewed by 95% dark conveyor).
   - Compute a local Otsu threshold within the ROI. Because the local ROI contains mostly plate (~60%) and halo (~40%), local Otsu naturally elevates the threshold from $T \approx 105$ to $T \approx 155–165$, cleanly separating the true plate from the halo/reflection.
   - Symmetric logic applies to dark plates on bright backgrounds (`inverted=true`).
   - If the refined contour produces a valid square (aspect closer to 1.00 than coarse, fill within valid range, area consistent), adopt the refined geometry; otherwise fail closed or retain coarse candidate if within tolerance.
2. **Contracts Preserved:**
   - `PlateResult` public record and fields.
   - Angle convention: `theta = -imageAngle` modulo 90 into $[-45, 45)$.
   - 4-hole geometry contract: synthetic holes derived from plate pitch and scale (never claimed optically measured).
   - `VisionOptions.ThresholdMode`: 0 (auto), 1 (inverted/dark plate), 2 (bright plate).
   - Zero side-effects on PLC, TwinCAT, ADS, motion, or BeltCoordinates.

---

## 3. TDD Steps
1. Add synthetic regression tests in `App/Tests/Program.cs`:
   - Synthetic white plate (intensity 220) with attached gray reflection halo (intensity 120-140) on dark belt (intensity 30).
   - Synthetic dark plate (intensity 35) with attached lighter smudge (intensity 130) on bright background (intensity 230).
   - Edge truncation, multiple objects, and blank frame sanity checks.
2. Execute tests against baseline `PlateDetector.cs` -> Confirm RED (centroid error on reflection test).
3. Implement local ROI refinement in `PlateDetector.cs`.
4. Execute tests -> Confirm GREEN (< 2.0 px centroid error on reflection test).
5. Run full test suite and full project build (`-p:PylonRoot="C:\Program Files\Basler\pylon" --nologo`).
6. Run video verification on DEMO 1..4.avi in temporary harness.
7. Record artifacts and summary in `Docs/REFLECTION_SEGMENTATION_20261106/`.
