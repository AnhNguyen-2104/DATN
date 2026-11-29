(**************************************************************************************************)
(* PROGRAM : Track_Geometry (ST) - 4 vertex base from camera center + angle                       *)
(* INPUT   : D100-D101 Xc, D102-D103 Yc, D104 theta 0.01 deg                                      *)
(* OUTPUT  : D150-D157 X1..X4, D158-D165 Y1..Y4, M122 valid                                       *)
(**************************************************************************************************)

DMOV(TRUE, D100, dXc);
DMOV(TRUE, D102, dYc);
MOV(TRUE, D104, iTheta100);

IF (dXc < 0) OR (dXc > 1800000)
   OR (dYc < 0) OR (dYc > 1700000)
   OR (iTheta100 < -4500) OR (iTheta100 > 4500) THEN
    M122 := FALSE;
    iTheta100 := 0;
ELSE
    M122 := TRUE;
END_IF;

rThetaRad := INT_TO_REAL(iTheta100) * 0.01 * 3.14159265 / 180.0;
rSinT := SIN(rThetaRad);
rCosT := COS(rThetaRad);

(* V1 *)
rVx := DINT_TO_REAL(dXc) / 10000.0 + (20.0 * rCosT - 20.0 * rSinT);
rVy := DINT_TO_REAL(dYc) / 10000.0 + (20.0 * rSinT + 20.0 * rCosT);
DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D150);
DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D158);

(* V2 *)
rVx := DINT_TO_REAL(dXc) / 10000.0 + (-20.0 * rCosT - 20.0 * rSinT);
rVy := DINT_TO_REAL(dYc) / 10000.0 + (-20.0 * rSinT + 20.0 * rCosT);
DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D152);
DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D160);

(* V3 *)
rVx := DINT_TO_REAL(dXc) / 10000.0 + (-20.0 * rCosT + 20.0 * rSinT);
rVy := DINT_TO_REAL(dYc) / 10000.0 + (-20.0 * rSinT - 20.0 * rCosT);
DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D154);
DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D162);

(* V4 *)
rVx := DINT_TO_REAL(dXc) / 10000.0 + (20.0 * rCosT + 20.0 * rSinT);
rVy := DINT_TO_REAL(dYc) / 10000.0 + (20.0 * rSinT - 20.0 * rCosT);
DMOV(TRUE, REAL_TO_DINT(rVx * 10000.0), D156);
DMOV(TRUE, REAL_TO_DINT(rVy * 10000.0), D164);
