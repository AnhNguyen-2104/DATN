(**************************************************************************************************)
(* PROGRAM : Tracking (ST) - 4-vertex dot FSM, QD75D4                                            *)
(* INPUT   : D106..D110 speed/Z; D140 count; D142 speed; D150..D165 vertices; M120/M121/M122       *)
(* OUTPUT  : D116/D118/D120/D200, D170..D185 live 4 vertices, M1001/M102/M103/M104, M110, Y4..Y6, Y25  *)
(* SAFETY  : M105 is a software reset, NOT a safety E-stop.                                       *)
(**************************************************************************************************)

DMOV(TRUE, D140, dCountNow);
MOV(TRUE, D142, iSpeed01);
rSpeedFilt := INT_TO_REAL(iSpeed01) * 0.1;

(* Toa do tuyet doi realtime cua ca 4 dinh (drift hien tai, khong gom lead) *)
rDriftMM := DINT_TO_REAL(dCountNow - dCountTrig) * rMMPerCount;
IF rDriftMM < 0.0 THEN rDriftMM := 0.0; END_IF;
dDriftNow := REAL_TO_DINT(rDriftMM * 10000.0);
IF iState >= 10 THEN
    DMOV(TRUE, dX1 + dDriftNow, D170);
    DMOV(TRUE, dX2 + dDriftNow, D172);
    DMOV(TRUE, dX3 + dDriftNow, D174);
    DMOV(TRUE, dX4 + dDriftNow, D176);
    DMOV(TRUE, dY1, D178);
    DMOV(TRUE, dY2, D180);
    DMOV(TRUE, dY3, D182);
    DMOV(TRUE, dY4, D184);
END_IF;

IF SM402 OR NOT bInit THEN
    iState := 0;
    dErrCode := 0;
    iVertex := 0;
    bJobActive := FALSE;
    bReq_Start_Y10 := FALSE;
    bMCode_Handled := FALSE;
    Valve_Internal := FALSE;
    dCountTrig := dCountNow;
    rMMPerCount := 0.11911875;           (* must match Track_Encoder *)
    rTFly := 0.12;                       (* s, tune *)
    iWatch := 0;
    bJobDoneSent := FALSE;
    M148 := FALSE;
    bInit := TRUE;
END_IF;

bQd75Ready := X0;

IF M105 THEN
    iState := 0;
    dErrCode := 0;
    iVertex := 0;
    bJobActive := FALSE;
    bReq_Start_Y10 := FALSE;
    bMCode_Handled := FALSE;
    Valve_Internal := FALSE;
    bJobDoneSent := FALSE;
    M148 := FALSE;
    IF X8 OR X9 OR XA THEN
        TO(TRUE, 1, H0, 1502, 1);
        TO(TRUE, 1, H0, 1602, 1);
        TO(TRUE, 1, H0, 1702, 1);
    END_IF;
END_IF;

FROM(TRUE, H0, 806,  1, D122);
FROM(TRUE, H0, 906,  1, D124);
FROM(TRUE, H0, 1006, 1, D126);
MOV(TRUE, 0, D123);
MOV(TRUE, 0, D125);
MOV(TRUE, 0, D127);
wAxis1_Err := D122;
wAxis2_Err := D124;
wAxis3_Err := D126;

OUTH_T(TRUE, TC2, 10);                  (* 100 ms watchdog tick *)
IF TS2 THEN
    RST(TRUE, TC2);
    IF bJobActive THEN
        iWatch := iWatch + 1;
        IF iWatch > 150 THEN            (* 15 s watchdog *)
            dErrCode := 905;
            Valve_Internal := FALSE;
            bReq_Start_Y10 := FALSE;
            bJobActive := FALSE;
            iState := 0;
        END_IF;
    END_IF;
END_IF;

(* M148 la xung 1 scan: xoa o scan ke tiep sau khi da gui *)
IF bJobDoneSent THEN
    M148 := FALSE;
    bJobDoneSent := FALSE;
END_IF;

CASE iState OF

    0: (* IDLE - nhan job tu Queue *)
        bReq_Start_Y10 := FALSE;
        IF (D287 = 1) AND M145
           AND bQd75Ready AND M120 AND NOT M121 AND M122
           AND NOT XC AND NOT XD AND NOT XE
           AND NOT X8 AND NOT X9 AND NOT XA AND NOT M105 THEN
            DMOV(TRUE, D290, dSpeedApproach);   (* per-slot tu Queue (B); 0 -> fallback D106 *)
            IF dSpeedApproach <= 0 THEN
                DMOV(TRUE, D106, dSpeedApproach);
            END_IF;
            DMOV(TRUE, D292, dZDown);
            IF dZDown <= 0 THEN
                DMOV(TRUE, D108, dZDown);
            END_IF;
            DMOV(TRUE, D294, dZSafe);

            DMOV(TRUE, D150, dX1);
            DMOV(TRUE, D158, dY1);
            DMOV(TRUE, D152, dX2);
            DMOV(TRUE, D160, dY2);
            DMOV(TRUE, D154, dX3);
            DMOV(TRUE, D162, dY3);
            DMOV(TRUE, D156, dX4);
            DMOV(TRUE, D164, dY4);
            DMOV(TRUE, D285, dCountTrig);

            IF (dSpeedApproach <= 0) OR (dSpeedApproach > 6000000) THEN
                dErrCode := 501;
            ELSIF (dZDown < 0) OR (dZDown > 520000) OR (dZSafe < 0) OR (dZSafe > 520000) OR (dZDown < dZSafe) THEN
                dErrCode := 503;
            ELSE
                iVertex := 1;
                iWatch := 0;
                bJobActive := TRUE;
                dErrCode := 0;
                iState := 10;
            END_IF;
        END_IF;

    10: (* CHON DINH + BU TROI/DON DAU *)
        IF (NOT bQd75Ready) OR (NOT M120) OR M121 OR (NOT M122) OR X8 OR X9 OR XA OR M105 THEN
            dErrCode := 901;
            Valve_Internal := FALSE;
            bJobActive := FALSE;
            iState := 0;
        ELSIF (iVertex < 1) OR (iVertex > 4) THEN
            dErrCode := 501;
            bJobActive := FALSE;
            iState := 0;
        ELSE
            IF iVertex = 1 THEN
                dVertexX := dX1;
                dVertexY := dY1;
            ELSIF iVertex = 2 THEN
                dVertexX := dX2;
                dVertexY := dY2;
            ELSIF iVertex = 3 THEN
                dVertexX := dX3;
                dVertexY := dY3;
            ELSE
                dVertexX := dX4;
                dVertexY := dY4;
            END_IF;

            IF dCountNow < dCountTrig THEN
                rDriftMM := 0.0;
            ELSE
                rDriftMM := DINT_TO_REAL(dCountNow - dCountTrig) * rMMPerCount;
            END_IF;
            rLeadMM := rSpeedFilt * rTFly;

            dXTarget := dVertexX + REAL_TO_DINT((rDriftMM + rLeadMM) * 10000.0);
            dYTarget := dVertexY;
            dDeltaXSync := REAL_TO_DINT(rSpeedFilt * 0.030 * 10000.0);
            IF dDeltaXSync < 1 THEN
                dDeltaXSync := 1;
            END_IF;
            dXSyncEnd := dXTarget + dDeltaXSync;
            dSpeedSync := REAL_TO_DINT(rSpeedFilt * 6000.0);
            IF dSpeedSync < 6000 THEN
                dSpeedSync := 6000;
            END_IF;

            IF dXTarget < 0 THEN
                iState := 10;       (* dinh chua vao vung 0..180 mm: cho, watchdog 15 s van chay *)
            ELSIF dXTarget > 1800000 THEN
                dErrCode := 501;
                bJobActive := FALSE;
                iState := 0;
            ELSIF (dYTarget < 0) OR (dYTarget > 1700000) THEN
                dErrCode := 502;
                bJobActive := FALSE;
                iState := 0;
            ELSIF (dXSyncEnd < 0) OR (dXSyncEnd > 1800000) THEN
                dErrCode := 501;
                bJobActive := FALSE;
                iState := 0;
            ELSE
                (* POINT 1: bay noi suy 3 truc ABS, tiep can dinh o Z_Down *)
                TO(TRUE, 16#1503, H0, 2000, 1);
                TO(TRUE, 0, H0, 2001, 1);
                DTO(TRUE, 0, H0, 2002, 1);
                DTO(TRUE, dSpeedApproach, H0, 2004, 1);
                DTO(TRUE, dXTarget, H0, 2006, 1);
                DTO(TRUE, dYTarget, H0, 8006, 1);
                DTO(TRUE, dZDown, H0, 14006, 1);

                (* POINT 2: truot dong toc 30 ms + M-code 1 mo van *)
                TO(TRUE, 16#1503, H0, 2010, 1);
                TO(TRUE, 1, H0, 2011, 1);
                DTO(TRUE, 30, H0, 2012, 1);
                DTO(TRUE, dSpeedSync, H0, 2014, 1);
                DTO(TRUE, dXSyncEnd, H0, 2016, 1);
                DTO(TRUE, dYTarget, H0, 8016, 1);
                DTO(TRUE, dZDown, H0, 14016, 1);

                (* POINT 3: rut Z ve Z_Safe, ket thuc *)
                TO(TRUE, 16#1500, H0, 2020, 1);
                TO(TRUE, 0, H0, 2021, 1);
                DTO(TRUE, 0, H0, 2022, 1);
                DTO(TRUE, dSpeedApproach, H0, 2024, 1);
                DTO(TRUE, dXSyncEnd, H0, 2026, 1);
                DTO(TRUE, dYTarget, H0, 8026, 1);
                DTO(TRUE, dZSafe, H0, 14026, 1);

                TO(TRUE, 1, H0, 1500, 1);   (* Cd.3 = 1 *)
                bMCode_Handled := FALSE;
                Valve_Internal := FALSE;
                iState := 20;
            END_IF;
        END_IF;

    20: (* YEU CAU START TRUC 1 QUA M110 *)
        IF (NOT bQd75Ready) OR X8 OR X9 OR XA OR M105 THEN
            bReq_Start_Y10 := FALSE;
            dErrCode := 901;
            bJobActive := FALSE;
            iState := 0;
        ELSE
            bReq_Start_Y10 := TRUE;
            IF X10 THEN
                bReq_Start_Y10 := FALSE;
                iState := 30;
            END_IF;
        END_IF;

    30: (* CHO M-CODE X4 -> XA KEO 30 ms; CHO X14 *)
        IF (NOT bQd75Ready) OR X8 OR X9 OR XA OR M105 THEN
            Valve_Internal := FALSE;
            bReq_Start_Y10 := FALSE;
            dErrCode := 901;
            bJobActive := FALSE;
            iState := 0;
        ELSE
            IF X4 AND NOT bMCode_Handled THEN
                bMCode_Handled := TRUE;
                Valve_Internal := TRUE;
                TO(TRUE, 1, H0, 1504, 1);   (* Cd.7 = 1 xoa M-code *)
            END_IF;
            IF NOT X4 THEN
                TO(TRUE, 0, H0, 1504, 1);
            END_IF;
            IF X14 AND NOT XC AND NOT XD AND NOT XE THEN
                Valve_Internal := FALSE;
                bMCode_Handled := FALSE;
                IF iVertex >= 4 THEN
                    iState := 90;
                ELSE
                    iVertex := iVertex + 1;
                    iState := 10;
                END_IF;
            END_IF;
        END_IF;

    90: (* XONG CA 4 DINH - bao Queue bang xung M148 *)
        bReq_Start_Y10 := FALSE;
        Valve_Internal := FALSE;
        bJobActive := FALSE;
        IF NOT bJobDoneSent THEN
            M148 := TRUE;
            bJobDoneSent := TRUE;
        END_IF;
        iState := 0;

END_CASE;

(* DINH THOI VAN KEO 30 ms *)
bValve_Timer_Run := Valve_Internal AND NOT M105;
TIMER_H_M(bValve_Timer_Run, TC0, 3);
IF TS0 THEN
    Valve_Internal := FALSE;
END_IF;

(* TELEMETRY *)
MOV(TRUE, iState, D200);
MOV(TRUE, 0, D201);
MOV(TRUE, dErrCode, D120);
MOV(TRUE, 0, D121);
DMOV(TRUE, dXTarget, D116);
MOV(TRUE, iVertex, D118);

(* SINGLE-WRITER OUTPUTS *)
M102  := ((iState >= 10) AND (iState <= 30)) AND NOT M105;
M103  := (iState = 90) OR bJobDoneSent;
M1001 := (iState = 90) OR bJobDoneSent;
M104  := X8 OR X9 OR XA OR M121 OR (dErrCode <> 0);

Y4 := M105;
Y5 := M105;
Y6 := M105;
M110 := bReq_Start_Y10 AND NOT M105;
Y25 := Valve_Internal AND bQd75Ready AND NOT X8 AND NOT X9 AND NOT XA AND NOT M121 AND NOT M105;

