(**************************************************************************************************)
(* PROGRAM : Track_Geometry (ST) - 4 vertex base from job center + angle                          *)
(* INPUT   : D280-D281 Xc, D282-D283 Yc, D284 theta 0.01 deg, D287 valid, D146-D147 half side     *)
(* OUTPUT  : D150-D157 X1..X4, D158-D165 Y1..Y4, M122 valid, M145 geom ready                      *)
(**************************************************************************************************)

IF SM402 OR NOT bGeomInit THEN
    DMOV(TRUE, 200000, D146);            (* default half side 20 mm = 200000 x 0.1 um *)
    bGeomInit := TRUE;
END_IF;

DMOV(TRUE, D280, dXc);
DMOV(TRUE, D282, dYc);
MOV(TRUE, D284, iTheta100);
DMOV(TRUE, D146, iHalfSide);
rHalfMM := DINT_TO_REAL(iHalfSide) / 10000.0;

IF (D287 <> 1)
   OR (dXc < -6000000) OR (dXc > 1800000)
   OR (dYc < 0) OR (dYc > 1700000)
   OR (iTheta100 < -4500) OR (iTheta100 > 4500)
   OR (iHalfSide < 1000) OR (iHalfSide > 500000) THEN
    M122 := FALSE;
    iTheta100 := 0;
ELSE
    M122 := TRUE;
END_IF;

IF M122 THEN
    rThetaRad := INT_TO_REAL(iTheta100) * 0.01 * 3.14159265 / 180.0;
    rSinT := SIN(rThetaRad);
    rCosT := COS(rThetaRad);

    (* V1 *)
    rVx := DINT_TO_REAL(dXc) / 10000.0 + (rHalfMM * rCosT - rHalfMM * rSinT);
    rVy := DINT_TO_REAL(dYc) / 10000.0 + (rHalfMM * rSinT + rHalfMM * rCosT);
    DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D150);
    DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D158);

    (* V2 *)
    rVx := DINT_TO_REAL(dXc) / 10000.0 + (-rHalfMM * rCosT - rHalfMM * rSinT);
    rVy := DINT_TO_REAL(dYc) / 10000.0 + (-rHalfMM * rSinT + rHalfMM * rCosT);
    DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D152);
    DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D160);

    (* V3 *)
    rVx := DINT_TO_REAL(dXc) / 10000.0 + (-rHalfMM * rCosT + rHalfMM * rSinT);
    rVy := DINT_TO_REAL(dYc) / 10000.0 + (-rHalfMM * rSinT - rHalfMM * rCosT);
    DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D154);
    DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D162);

    (* V4 *)
    rVx := DINT_TO_REAL(dXc) / 10000.0 + (rHalfMM * rCosT + rHalfMM * rSinT);
    rVy := DINT_TO_REAL(dYc) / 10000.0 + (rHalfMM * rSinT - rHalfMM * rCosT);
    DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D156);
    DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D164);
END_IF;

M145 := M122;
