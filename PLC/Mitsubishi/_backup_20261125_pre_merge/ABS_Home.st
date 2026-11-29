(* ============================================================================================== *)
(* PROGRAM : ABS_Home [PRG] Program [ST] - Robot_SCARA                                            *)
(* TARGET  : Q06UDEHCPU + QD75D4 (U0) + QJ71C24N CH2 (U8)                                          *)
(* SCOPE   : One-shot MR-J4-A ABS read (02/91) per axis, convert to robot coordinates, then         *)
(*           restore the QD75D4 current feed value Md.20 with start No. 9003 (no motion).          *)
(*           Runs exactly two times: (1) power-up, once for AxisMax axes; (2) operator Set Home    *)
(*           (M125..M128). No periodic polling. No positioning-move code in this POU.              *)
(* CH2 OWN : QJ71C24N CH2 (U8) has exactly ONE owner and it is this program. Do not scan another   *)
(*           CH2 user at the same time. First scan writes U8\G324 := 1 and U8\G325 := HFFFF.       *)
(* MAIN    : MAIN keeps exclusive ownership of Y0/Y10..Y13/Y20..Y25; add ONE parallel branch per    *)
(*           Y10..Y13 coil from M111..M114 so start No. 9003 actually reaches the axis.            *)
(* CONFIG  : awCfg = ARRAY[0..95] OF INT, 4 blocks x 24 words, device from the label CSV, latched. *)
(*           +0 Mode, +1 Station, +2..3 Pulses, +4..5 GearNum, +6..7 GearDen, +8..9 Lead,          *)
(*           +10..11 ZeroPulse, +12..13 Home, +14..15 ScaleNum, +16..17 ScaleDen, +18..19 LastAbs, *)
(*           +20 Status, +21 Error, +22 Magic 16#A5C3, +23 Checksum (sum +0..+17 + Magic) mod 64K. *)
(*           M129 load raw defaults, M130 compute scale/magic/checksum, M131 clear fault -> 0.     *)
(* FLOW    : 0 idle -> 10 wait ready -> 20 read ABS -> 30 convert -> 40 write 9003 -> 50 done.     *)
(*           Any fault -> 90 latch M121; M131 is the only way out. Set Home reuses 20/30/40 with   *)
(*           bHomeMode TRUE (single axis) and drives Md.20 to HomeValue.                           *)
(* ERRORS  : 1 disabled, 2 CH2 config/station, 4 TX, 5 timeout, 6 RX, 7 overflow, 8 frame,         *)
(*           9 checksum, 10 hex, 11 status, 12 servo alarm, 13 not ready,                          *)
(*           901 QD75 not ready, 902 ABS read, 903 config, 904 conversion/limit, 905 start,        *)
(*           906 verify, 908 RETIRED (the CR set-zero path is no longer part of this POU).         *)
(* FRAME   : SOH(01)|station|cmd(2)|STX(02)|dataNo(2)|data|ETX(03)|checksum(2); checksum = low     *)
(*           byte of sum station..ETX as 2 uppercase ASCII hex. Only cmd "02"/dataNo "91" is used. *)
(* OFFLINE : Source artifact only. No download, RUN/STOP, force, parameter or module write.        *)
(* ============================================================================================== *)

(* ============================ 0. FIRST SCAN INIT ============================ *)
IF SM402 OR NOT bInit THEN
    SyncState := 0;
    SyncStep := 0;
    AxisIndex := 1;
    AxisMax := 2;
    (* AxisMax = drives installed: 2 now (J1,J2); set 4 when J3,J4 drives are fitted. *)
    SetHomeAxis := 0;
    FaultAxis := 1;
    Confirm := 0;
    DirtyAxis := 1;
    bSampleValid := FALSE;
    bHomeReq := FALSE;
    bHomeMode := FALSE;
    bAutoStart := TRUE;
    bReadTimerRun := FALSE;
    bReadTimerRestart := FALSE;
    bSyncTimerRun := FALSE;
    bSyncTimerRestart := FALSE;
    bAckTimerRun := FALSE;
    bAckTimerRestart := FALSE;
    bCfgDirty := FALSE;
    bConvFault := FALSE;
    ReadReq := FALSE;
    PrevReadReq := FALSE;
    wLoInt := 0;
    wHiInt := 0;
    diLoU := 0;
    diHiS := 0;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
    M120 := FALSE;
    M121 := FALSE;
    M122 := FALSE;
    FOR iAxis := 1 TO 4 DO
        bAxisFresh[iAxis] := FALSE;
        diQ[iAxis] := 0;
        diAbsPulse[iAxis] := 0;
    END_FOR;
    U8\G324 := 1;
    U8\G325 := HFFFF;
    bInit := TRUE;
END_IF;

(* ============================ 1. OPERATOR PULSES ============================ *)
bLoadDefaults := M129 AND NOT PrevM129;
bApplyCfg := M130 AND NOT PrevM130;
bResetPulse := M131 AND NOT PrevM131;
PrevM129 := M129;
PrevM130 := M130;
PrevM131 := M131;

IF M125 AND NOT PrevM125 THEN
    SetHomeAxis := 1;
    bHomeReq := TRUE;
END_IF;
IF M126 AND NOT PrevM126 THEN
    SetHomeAxis := 2;
    bHomeReq := TRUE;
END_IF;
IF M127 AND NOT PrevM127 AND (AxisMax >= 3) THEN
    SetHomeAxis := 3;
    bHomeReq := TRUE;
END_IF;
IF M128 AND NOT PrevM128 AND (AxisMax >= 4) THEN
    SetHomeAxis := 4;
    bHomeReq := TRUE;
END_IF;
PrevM125 := M125;
PrevM126 := M126;
PrevM127 := M127;
PrevM128 := M128;

(* Reset only when no restore/set-home cycle is busy and CH2 is idle. *)
IF bResetPulse AND NOT M122 AND NOT Busy AND NOT X89 AND NOT X8A AND NOT X8B THEN
    AbsError := 0;
    SyncState := 0;
    SyncStep := 0;
    bAutoStart := TRUE;
    bHomeReq := FALSE;
    bHomeMode := FALSE;
    bSampleValid := FALSE;
    ReadReq := FALSE;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
END_IF;

(* ============================ 2. M129 LOAD DEFAULTS ============================ *)
IF bLoadDefaults AND NOT M122 THEN
    FOR CfgIdx := 1 TO AxisMax DO
        CfgOfs := (CfgIdx - 1) * 24;
        CASE CfgIdx OF
        1:
            awCfg[CfgOfs + 0] := 2;
            awCfg[CfgOfs + 4] := 120;
            awCfg[CfgOfs + 8] := 0;
        2:
            awCfg[CfgOfs + 0] := 2;
            awCfg[CfgOfs + 4] := 100;
            awCfg[CfgOfs + 8] := 0;
        3:
            awCfg[CfgOfs + 0] := 2;
            awCfg[CfgOfs + 4] := 2;
            awCfg[CfgOfs + 8] := 0;
        4:
            awCfg[CfgOfs + 0] := 1;
            awCfg[CfgOfs + 4] := 2;
            awCfg[CfgOfs + 8] := 15000;
        END_CASE;
        awCfg[CfgOfs + 1] := CfgIdx - 1;
        awCfg[CfgOfs + 2] := 10000;
        awCfg[CfgOfs + 3] := 0;
        awCfg[CfgOfs + 5] := 0;
        awCfg[CfgOfs + 6] := 1;
        awCfg[CfgOfs + 7] := 0;
        awCfg[CfgOfs + 9] := 0;
        awCfg[CfgOfs + 10] := 0;
        awCfg[CfgOfs + 11] := 0;
        awCfg[CfgOfs + 12] := 0;
        awCfg[CfgOfs + 13] := 0;
        awCfg[CfgOfs + 18] := 0;
        awCfg[CfgOfs + 19] := 0;
        awCfg[CfgOfs + 20] := 0;
        awCfg[CfgOfs + 21] := 0;
        awCfg[CfgOfs + 22] := -23101;
    END_FOR;
    bCfgDirty := FALSE;
    bApplyCfg := TRUE;
END_IF;

(* ============================ 3. M130 APPLY CONFIG ============================ *)
IF bApplyCfg AND NOT M122 THEN
    bConfigOk := TRUE;
    FOR CfgIdx := 1 TO AxisMax DO
        CfgOfs := (CfgIdx - 1) * 24;
        bAxisOk := TRUE;
        diLo := INT_TO_DINT(awCfg[CfgOfs + 2]);
        IF diLo < 0 THEN
            diLo := diLo + 65536;
        END_IF;
        diPulses := INT_TO_DINT(awCfg[CfgOfs + 3]) * 65536 + diLo;
        diLo := INT_TO_DINT(awCfg[CfgOfs + 4]);
        IF diLo < 0 THEN
            diLo := diLo + 65536;
        END_IF;
        diGearNum := INT_TO_DINT(awCfg[CfgOfs + 5]) * 65536 + diLo;
        diLo := INT_TO_DINT(awCfg[CfgOfs + 6]);
        IF diLo < 0 THEN
            diLo := diLo + 65536;
        END_IF;
        diGearDen := INT_TO_DINT(awCfg[CfgOfs + 7]) * 65536 + diLo;
        diLo := INT_TO_DINT(awCfg[CfgOfs + 8]);
        IF diLo < 0 THEN
            diLo := diLo + 65536;
        END_IF;
        diLead := INT_TO_DINT(awCfg[CfgOfs + 9]) * 65536 + diLo;
        IF (awCfg[CfgOfs + 0] < 0) OR (awCfg[CfgOfs + 0] > 2) OR
           (awCfg[CfgOfs + 1] < 0) OR (awCfg[CfgOfs + 1] > 9) OR
           (diPulses <= 0) OR (diGearNum <= 0) OR (diGearDen <= 0) OR (diLead < 0) THEN
            bAxisOk := FALSE;
        END_IF;
        IF bAxisOk THEN
            IF awCfg[CfgOfs + 0] = 1 THEN
                IF diLead > 2000000000 / diGearDen THEN
                    bAxisOk := FALSE;
                ELSE
                    diNum := diLead * diGearDen;
                    IF diGearNum > 2000000 THEN
                        bAxisOk := FALSE;
                    ELSE
                        diDen := diGearNum * 1000;
                    END_IF;
                END_IF;
            ELSE
                IF diGearDen > 59 THEN
                    bAxisOk := FALSE;
                ELSE
                    IF diPulses > 2000000000 / diGearNum THEN
                        bAxisOk := FALSE;
                    ELSE
                        diNum := 36000000 * diGearDen;
                        diDen := diPulses * diGearNum;
                    END_IF;
                END_IF;
            END_IF;
        END_IF;
        IF bAxisOk THEN
            IF (diNum <= 0) OR (diDen <= 0) OR (diDen > 2000000000) THEN
                bAxisOk := FALSE;
            END_IF;
        END_IF;
        IF bAxisOk THEN
            diTmp1 := diNum;
            diTmp2 := diDen;
            FOR jLoop := 1 TO 32 DO
                IF diTmp2 <> 0 THEN
                    diSum := diTmp1 MOD diTmp2;
                    diTmp1 := diTmp2;
                    diTmp2 := diSum;
                END_IF;
            END_FOR;
            IF diTmp1 <= 0 THEN
                bAxisOk := FALSE;
            ELSE
                diSum := diNum / diTmp1;
                diTmp2 := diDen / diTmp1;
                diLo := diSum MOD 65536;
                IF diLo < 0 THEN
                    diLo := diLo + 65536;
                END_IF;
                awCfg[CfgOfs + 15] := DINT_TO_INT((diSum - diLo) / 65536);
                IF diLo > 32767 THEN
                    diLo := diLo - 65536;
                END_IF;
                awCfg[CfgOfs + 14] := DINT_TO_INT(diLo);
                diLo := diTmp2 MOD 65536;
                IF diLo < 0 THEN
                    diLo := diLo + 65536;
                END_IF;
                awCfg[CfgOfs + 17] := DINT_TO_INT((diTmp2 - diLo) / 65536);
                IF diLo > 32767 THEN
                    diLo := diLo - 65536;
                END_IF;
                awCfg[CfgOfs + 16] := DINT_TO_INT(diLo);
            END_IF;
        END_IF;
        IF bAxisOk THEN
            awCfg[CfgOfs + 20] := 0;
            awCfg[CfgOfs + 21] := 0;
        ELSE
            awCfg[CfgOfs + 20] := 2;
            awCfg[CfgOfs + 21] := 903;
            bConfigOk := FALSE;
        END_IF;
    END_FOR;
    FOR CfgIdx := 1 TO AxisMax DO
        CfgOfs := (CfgIdx - 1) * 24;
        awCfg[CfgOfs + 22] := -23101;
        diSum := 0;
        FOR jLoop := 0 TO 17 DO
            diSum := diSum + INT_TO_DINT(awCfg[CfgOfs + jLoop]);
        END_FOR;
        diSum := diSum + 42435;
        diSum := diSum MOD 65536;
        IF diSum >= 32768 THEN
            diSum := diSum - 65536;
        END_IF;
        awCfg[CfgOfs + 23] := DINT_TO_INT(diSum);
    END_FOR;
    bCfgDirty := FALSE;
    IF NOT bConfigOk THEN
        M121 := TRUE;
        M120 := FALSE;
        AbsError := 903;
        SyncState := 90;
        SyncStep := 0;
    END_IF;
END_IF;

(* ============================ 4. TIMERS AND ENABLES ============================ *)
bReadEnable := (SyncState = 20);

IF bReadTimerRestart THEN
    bReadTimerRun := FALSE;
    bReadTimerRestart := FALSE;
ELSE
    bReadTimerRun := bReadEnable;
END_IF;
IF bSyncTimerRestart THEN
    bSyncTimerRun := FALSE;
    bSyncTimerRestart := FALSE;
ELSE
    bSyncTimerRun := (SyncState = 40);
END_IF;
IF bAckTimerRestart THEN
    bAckTimerRun := FALSE;
    bAckTimerRestart := FALSE;
ELSE
    bAckTimerRun := (SyncState = 40) AND (SyncStep = 5);
END_IF;

ReadyTimer(IN := TRUE, PT := T#3500ms, Q := StartupReady);
StartupTimer(IN := (SyncState = 10), PT := T#3500ms, Q := Startup3s);
StartupFaultTimer(IN := (SyncState = 10) AND Startup3s, PT := T#10000ms, Q := StartupFault);
ReadTimer(IN := bReadTimerRun, PT := T#15000ms, Q := ReadTimeout);
SyncTimer(IN := bSyncTimerRun, PT := T#2000ms, Q := SyncTimeoutQ);
AckTimer(IN := bAckTimerRun, PT := T#100ms, Q := AckTimerQ);

(* Start interlock: never start or continue a restore cycle while M20/M21 are active. *)
IF (M20 OR M21) AND
   ((SyncState = 20) OR (SyncState = 30) OR (SyncState = 40)) THEN
    AbsError := 901;
    SyncState := 90;
    SyncStep := 0;
    ReadReq := FALSE;
END_IF;

(* ============================ 5. SCHEDULER ============================ *)
CASE SyncState OF

0:
    M120 := FALSE;
    M121 := FALSE;
    M122 := FALSE;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
    IF bAutoStart AND NOT M121 THEN
        bAutoStart := FALSE;
        SyncStep := 0;
        SyncState := 10;
    END_IF;

10:
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;
    IF Startup3s THEN
        bConfigOk := TRUE;
        FOR CfgIdx := 1 TO AxisMax DO
            CfgOfs := (CfgIdx - 1) * 24;
            IF awCfg[CfgOfs + 22] <> -23101 THEN
                bConfigOk := FALSE;
            END_IF;
            IF (awCfg[CfgOfs + 0] < 0) OR (awCfg[CfgOfs + 0] > 2) OR
               (awCfg[CfgOfs + 1] < 0) OR (awCfg[CfgOfs + 1] > 9) THEN
                bConfigOk := FALSE;
            END_IF;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 2]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diPulses := INT_TO_DINT(awCfg[CfgOfs + 3]) * 65536 + diLo;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 14]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diScaleN := INT_TO_DINT(awCfg[CfgOfs + 15]) * 65536 + diLo;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 16]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diScaleD := INT_TO_DINT(awCfg[CfgOfs + 17]) * 65536 + diLo;
            IF (diPulses <= 0) OR (diScaleN <= 0) OR (diScaleD <= 0) THEN
                bConfigOk := FALSE;
            END_IF;
            diSum := 0;
            FOR jLoop := 0 TO 17 DO
                diSum := diSum + INT_TO_DINT(awCfg[CfgOfs + jLoop]);
            END_FOR;
            diSum := diSum + 42435;
            diSum := diSum MOD 65536;
            IF diSum >= 32768 THEN
                diSum := diSum - 65536;
            END_IF;
            IF diSum <> INT_TO_DINT(awCfg[CfgOfs + 23]) THEN
                bConfigOk := FALSE;
            END_IF;
        END_FOR;
        IF NOT bConfigOk THEN
            AbsError := 903;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Y0 AND X0 AND NOT X8 AND NOT X9 AND NOT XA AND NOT XB AND
              NOT XC AND NOT XD AND NOT XE AND NOT XF AND
              NOT X10 AND NOT X11 AND NOT X12 AND NOT X13 AND
              NOT Y20 AND NOT Y21 AND NOT Y22 AND NOT Y23 AND
              NOT M20 AND NOT M21 AND NOT M1000 AND NOT M105 THEN
            SyncState := 20;
            SyncStep := 0;
        END_IF;
    END_IF;
    IF StartupFault THEN
        AbsError := 901;
        SyncState := 90;
        SyncStep := 0;
    END_IF;

20:
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;

    IF SyncStep = 0 THEN
        IF M20 OR M21 THEN
            AbsError := 901;
            SyncState := 90;
            SyncStep := 0;
        ELSIF bHomeMode THEN
            AxisIndex := SetHomeAxis;
            IF (AxisIndex < 1) OR (AxisIndex > AxisMax) THEN
                AbsError := 903;
                SyncState := 90;
                SyncStep := 0;
            ELSE
                Confirm := 0;
                bSampleValid := FALSE;
                SyncStep := 1;
            END_IF;
        ELSE
            AxisIndex := 1;
            Confirm := 0;
            bSampleValid := FALSE;
            SyncStep := 1;
        END_IF;
    ELSIF SyncStep = 1 THEN
        CfgOfs := (AxisIndex - 1) * 24;
        AbsStation := awCfg[CfgOfs + 1];
        AbsValid := FALSE;
        AbsFresh := FALSE;
        AbsAlarm := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 2;
    ELSIF SyncStep = 2 THEN
        IF Busy THEN
            ReadReq := FALSE;
            SyncStep := 3;
        END_IF;
        IF ReadTimeout THEN
            AbsError := 902;
            SyncState := 90;
            SyncStep := 0;
            ReadReq := FALSE;
        END_IF;
    ELSIF SyncStep = 3 THEN
        IF NOT Busy THEN
            IF NOT AbsValid OR AbsAlarm THEN
                AbsError := 902;
                CfgOfs := (AxisIndex - 1) * 24;
                awCfg[CfgOfs + 20] := 2;
                awCfg[CfgOfs + 21] := 902;
                bCfgDirty := TRUE;
                DirtyAxis := AxisIndex;
                SyncState := 90;
                SyncStep := 0;
                ReadReq := FALSE;
            ELSIF bHomeMode THEN
                CfgOfs := (AxisIndex - 1) * 24;
                diTmp1 := AbsPosition;
                diLo := diTmp1 MOD 65536;
                IF diLo < 0 THEN
                    diLo := diLo + 65536;
                END_IF;
                awCfg[CfgOfs + 11] := DINT_TO_INT((diTmp1 - diLo) / 65536);
                awCfg[CfgOfs + 19] := DINT_TO_INT((diTmp1 - diLo) / 65536);
                IF diLo > 32767 THEN
                    diLo := diLo - 65536;
                END_IF;
                awCfg[CfgOfs + 10] := DINT_TO_INT(diLo);
                awCfg[CfgOfs + 18] := DINT_TO_INT(diLo);
                awCfg[CfgOfs + 20] := 1;
                awCfg[CfgOfs + 21] := 0;
                bCfgDirty := TRUE;
                DirtyAxis := AxisIndex;
                diLo := INT_TO_DINT(awCfg[CfgOfs + 12]);
                IF diLo < 0 THEN
                    diLo := diLo + 65536;
                END_IF;
                diQ[AxisIndex] := INT_TO_DINT(awCfg[CfgOfs + 13]) * 65536 + diLo;
                bAxisFresh[AxisIndex] := TRUE;
                SyncState := 40;
                SyncStep := 0;
                bSyncTimerRestart := TRUE;
            ELSIF NOT bSampleValid THEN
                PrevSample := AbsPosition;
                bSampleValid := TRUE;
                SyncStep := 1;
            ELSIF AbsPosition = PrevSample THEN
                diAbsPulse[AxisIndex] := AbsPosition;
                CfgOfs := (AxisIndex - 1) * 24;
                diTmp1 := AbsPosition;
                diLo := diTmp1 MOD 65536;
                IF diLo < 0 THEN
                    diLo := diLo + 65536;
                END_IF;
                awCfg[CfgOfs + 19] := DINT_TO_INT((diTmp1 - diLo) / 65536);
                IF diLo > 32767 THEN
                    diLo := diLo - 65536;
                END_IF;
                awCfg[CfgOfs + 18] := DINT_TO_INT(diLo);
                awCfg[CfgOfs + 20] := 1;
                awCfg[CfgOfs + 21] := 0;
                bCfgDirty := TRUE;
                DirtyAxis := AxisIndex;
                bAxisFresh[AxisIndex] := TRUE;
                Station := AbsStation;
                bSampleValid := FALSE;
                Confirm := 0;
                IF AxisIndex < AxisMax THEN
                    AxisIndex := AxisIndex + 1;
                    SyncStep := 1;
                ELSE
                    SyncState := 30;
                    SyncStep := 0;
                END_IF;
            ELSE
                Confirm := Confirm + 1;
                IF Confirm >= 3 THEN
                    AbsError := 902;
                    CfgOfs := (AxisIndex - 1) * 24;
                    awCfg[CfgOfs + 20] := 2;
                    awCfg[CfgOfs + 21] := 902;
                    bCfgDirty := TRUE;
                    DirtyAxis := AxisIndex;
                    SyncState := 90;
                    SyncStep := 0;
                    ReadReq := FALSE;
                ELSE
                    bSampleValid := FALSE;
                    SyncStep := 1;
                END_IF;
            END_IF;
        END_IF;
        IF ReadTimeout THEN
            AbsError := 902;
            SyncState := 90;
            SyncStep := 0;
            ReadReq := FALSE;
        END_IF;
    END_IF;

30:
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;
    bConvFault := FALSE;
    FOR CfgIdx := 1 TO AxisMax DO
        IF NOT bConvFault THEN
            CfgOfs := (CfgIdx - 1) * 24;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 10]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diZero := INT_TO_DINT(awCfg[CfgOfs + 11]) * 65536 + diLo;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 12]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diHome := INT_TO_DINT(awCfg[CfgOfs + 13]) * 65536 + diLo;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 14]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diScaleN := INT_TO_DINT(awCfg[CfgOfs + 15]) * 65536 + diLo;
            diLo := INT_TO_DINT(awCfg[CfgOfs + 16]);
            IF diLo < 0 THEN
                diLo := diLo + 65536;
            END_IF;
            diScaleD := INT_TO_DINT(awCfg[CfgOfs + 17]) * 65536 + diLo;
            IF (diScaleN <= 0) OR (diScaleD <= 0) THEN
                bConvFault := TRUE;
                AbsError := 903;
                FaultAxis := CfgIdx;
            ELSE
                diDelta := diAbsPulse[CfgIdx] - diZero;
                IF diDelta < 0 THEN
                    diMag := -diDelta;
                ELSE
                    diMag := diDelta;
                END_IF;
                IF diMag > 2000000000 / diScaleN THEN
                    bConvFault := TRUE;
                    AbsError := 904;
                    FaultAxis := CfgIdx;
                ELSE
                    diTmp2 := (diDelta * diScaleN) / diScaleD;
                    IF ((diTmp2 > 0) AND (diHome > (2000000000 - diTmp2))) OR
                       ((diTmp2 < 0) AND (diHome < (-2000000000 - diTmp2))) THEN
                        bConvFault := TRUE;
                        AbsError := 904;
                        FaultAxis := CfgIdx;
                    ELSE
                        diQcalc := diHome + diTmp2;
                        IF awCfg[CfgOfs + 0] = 0 THEN
                            diQcalc := diQcalc MOD 36000000;
                            IF diQcalc < 0 THEN
                                diQcalc := diQcalc + 36000000;
                            END_IF;
                        END_IF;
                        wBfm := 18 + 150*(CfgIdx-1);
                        FROM(TRUE, H0, wBfm, 1, wLoInt);
                        FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
                        diLoU := INT_TO_DINT(wLoInt);
                        IF wLoInt < 0 THEN
                            diLoU := diLoU + 65536;
                        END_IF;
                        diPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                        FROM(TRUE, H0, wBfm + 2, 1, wLoInt);
                        FROM(TRUE, H0, wBfm + 3, 1, wHiInt);
                        diLoU := INT_TO_DINT(wLoInt);
                        IF wLoInt < 0 THEN
                            diLoU := diLoU + 65536;
                        END_IF;
                        diPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                        IF (diPrUpper = 0) AND (diPrLower = 0) THEN
                            bConvFault := TRUE;
                            AbsError := 904;
                            FaultAxis := CfgIdx;
                        ELSIF (diQcalc < diPrLower) OR (diQcalc > diPrUpper) THEN
                            bConvFault := TRUE;
                            AbsError := 904;
                            FaultAxis := CfgIdx;
                        ELSE
                            diQ[CfgIdx] := diQcalc;
                        END_IF;
                    END_IF;
                END_IF;
            END_IF;
        END_IF;
    END_FOR;
    IF bConvFault THEN
        CfgOfs := (FaultAxis - 1) * 24;
        awCfg[CfgOfs + 20] := 2;
        awCfg[CfgOfs + 21] := AbsError;
        bCfgDirty := TRUE;
        DirtyAxis := FaultAxis;
        SyncState := 90;
        SyncStep := 0;
    ELSE
        SyncState := 40;
        SyncStep := 0;
        bSyncTimerRestart := TRUE;
    END_IF;

40:
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;

    IF SyncStep = 0 THEN
        IF NOT M20 AND NOT M21 THEN
            IF NOT bHomeMode THEN
                AxisIndex := 1;
            END_IF;
            SyncStep := 1;
            bSyncTimerRestart := TRUE;
        ELSE
            AbsError := 901;
            SyncState := 90;
            SyncStep := 0;
        END_IF;
    ELSIF SyncStep = 1 THEN
        M111 := FALSE;
        M112 := FALSE;
        M113 := FALSE;
        M114 := FALSE;
        diHiS := diQ[AxisIndex] / 65536;
        IF (diQ[AxisIndex] - diHiS * 65536) < 0 THEN
            diHiS := diHiS - 1;
        END_IF;
        wHiInt := DINT_TO_INT(diHiS);
        wLoInt := DINT_TO_INT(diQ[AxisIndex] - diHiS * 65536);
        wBfm := 1500 + 100*(AxisIndex-1);
        FROM(TRUE, H0, wBfm, 1, wPrevStart);
        TO(TRUE, wLoInt, H0, wBfm + 6, 1);
        TO(TRUE, wHiInt, H0, wBfm + 7, 1);
        TO(TRUE, 9003, H0, wBfm, 1);
        M111 := (AxisIndex = 1);
        M112 := (AxisIndex = 2);
        M113 := (AxisIndex = 3);
        M114 := (AxisIndex = 4);
        bSyncTimerRestart := TRUE;
        SyncStep := 2;
    ELSIF SyncStep = 2 THEN
        M111 := FALSE;
        M112 := FALSE;
        M113 := FALSE;
        M114 := FALSE;
        bAxisStartDone := FALSE;
        bAxisBusy := FALSE;
        bAxisStartDone := (AxisIndex=1 AND X10) OR (AxisIndex=2 AND X11) OR
                          (AxisIndex=3 AND X12) OR (AxisIndex=4 AND X13);
        bAxisBusy := (AxisIndex=1 AND XC) OR (AxisIndex=2 AND XD) OR
                     (AxisIndex=3 AND XE) OR (AxisIndex=4 AND XF);
        IF bAxisStartDone AND NOT bAxisBusy THEN
            SyncStep := 3;
            bSyncTimerRestart := TRUE;
        END_IF;
        IF SyncTimeoutQ THEN
            AbsError := 905;
            CfgOfs := (AxisIndex - 1) * 24;
            awCfg[CfgOfs + 20] := 2;
            awCfg[CfgOfs + 21] := 905;
            bCfgDirty := TRUE;
            DirtyAxis := AxisIndex;
            SyncState := 90;
            SyncStep := 0;
        END_IF;
    ELSIF SyncStep = 3 THEN
        diRead := 0;
        wBfm := 800 + 100*(AxisIndex-1);
        FROM(TRUE, H0, wBfm, 1, wLoInt);
        FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diRead := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        IF diRead <> diQ[AxisIndex] THEN
            AbsError := 906;
            CfgOfs := (AxisIndex - 1) * 24;
            awCfg[CfgOfs + 20] := 2;
            awCfg[CfgOfs + 21] := 906;
            bCfgDirty := TRUE;
            DirtyAxis := AxisIndex;
            SyncState := 90;
            SyncStep := 0;
        ELSE
            SyncStep := 4;
        END_IF;
    ELSIF SyncStep = 4 THEN
        wBfm := 1500 + 100*(AxisIndex-1);
        TO(TRUE, 1, H0, wBfm + 21, 1);
        bAckTimerRestart := TRUE;
        SyncStep := 5;
    ELSIF SyncStep = 5 THEN
        IF AckTimerQ THEN
            wBfm := 800 + 100*(AxisIndex-1);
            FROM(TRUE, H0, wBfm + 17, 1, wStatus);
            IF (wStatus AND H0008) <> 0 THEN
                AbsError := 906;
                CfgOfs := (AxisIndex - 1) * 24;
                awCfg[CfgOfs + 20] := 2;
                awCfg[CfgOfs + 21] := 906;
                bCfgDirty := TRUE;
                DirtyAxis := AxisIndex;
                SyncState := 90;
                SyncStep := 0;
            ELSE
                SyncStep := 6;
            END_IF;
        END_IF;
        IF SyncTimeoutQ THEN
            AbsError := 906;
            CfgOfs := (AxisIndex - 1) * 24;
            awCfg[CfgOfs + 20] := 2;
            awCfg[CfgOfs + 21] := 906;
            bCfgDirty := TRUE;
            DirtyAxis := AxisIndex;
            SyncState := 90;
            SyncStep := 0;
        END_IF;
    ELSIF SyncStep = 6 THEN
        TO(TRUE, wPrevStart, H0, 1500 + 100*(AxisIndex-1), 1);
        IF bHomeMode THEN
            bHomeMode := FALSE;
            SyncState := 50;
            SyncStep := 0;
        ELSIF AxisIndex < AxisMax THEN
            AxisIndex := AxisIndex + 1;
            SyncStep := 1;
        ELSE
            SyncState := 50;
            SyncStep := 0;
        END_IF;
    END_IF;

50:
    M120 := TRUE;
    M121 := FALSE;
    M122 := FALSE;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
    IF bHomeReq THEN
        IF (SetHomeAxis >= 1) AND (SetHomeAxis <= AxisMax) THEN
            IF bAxisFresh[SetHomeAxis] AND
               NOT Y20 AND NOT Y21 AND NOT Y22 AND NOT Y23 AND
               NOT M20 AND NOT M21 AND NOT M1000 AND NOT M105 THEN
                bHomeReq := FALSE;
                bHomeMode := TRUE;
                SyncStep := 0;
                SyncState := 20;
            END_IF;
        END_IF;
    END_IF;

90:
    M121 := TRUE;
    M120 := FALSE;
    M122 := FALSE;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;

END_CASE;
Position1 := diAbsPulse[1];
Position2 := diAbsPulse[2];
Position3 := diAbsPulse[3];
Position4 := diAbsPulse[4];
PositionValid1 := bAxisFresh[1];
PositionValid2 := bAxisFresh[2];
PositionValid3 := bAxisFresh[3];
PositionValid4 := bAxisFresh[4];

(* ============================ 6. CONFIG CHECKSUM REFRESH ============================ *)
IF bCfgDirty THEN
    IF (DirtyAxis >= 1) AND (DirtyAxis <= 4) THEN
        CfgOfs := (DirtyAxis - 1) * 24;
        diSum := 0;
        FOR jLoop := 0 TO 17 DO
            diSum := diSum + INT_TO_DINT(awCfg[CfgOfs + jLoop]);
        END_FOR;
        diSum := diSum + 42435;
        diSum := diSum MOD 65536;
        IF diSum >= 32768 THEN
            diSum := diSum - 65536;
        END_IF;
        awCfg[CfgOfs + 23] := DINT_TO_INT(diSum);
    END_IF;
    bCfgDirty := FALSE;
END_IF;

(* ============================ 7. ABS READ FSM (CH2) ============================ *)
StartEdge := ReadReq AND NOT PrevReadReq;
PrevReadReq := ReadReq;
TxFire := FALSE;
RxFire := FALSE;

WaitPreset := T#500ms;
IF State = 30 THEN
    WaitPreset := T#300ms;
END_IF;
WaitTimer(IN := (State = PreviousState) AND ((State = 10) OR (State = 11) OR
    (State = 20) OR (State = 30) OR (State = 40) OR (State = 50)),
    PT := WaitPreset, Q := TimerExpired, ET := Elapsed);
PreviousState := State;
RetryTimer(IN := (State = 12) OR (State = 60), PT := T#100ms,
    Q := RetryExpired, ET := RetryElapsed);

IF NOT bReadEnable THEN
    PositionValid := FALSE;
    Busy := FALSE;
    ReadSuccess := FALSE;
    AbsValid := FALSE;
    AbsFresh := FALSE;
    ErrorCode := 1;
    State := 0;
ELSE
    IF StartEdge AND NOT Busy AND NOT StartupReady THEN
        ErrorCode := 13;
    END_IF;
    IF StartEdge AND NOT Busy AND StartupReady THEN
        PositionValid := FALSE;
        ReadSuccess := FALSE;
        ServoAlarm := FALSE;
        AbsAlarm := FALSE;
        AbsValid := FALSE;
        AbsFresh := FALSE;
        ErrorCode := 0;
        LastError := 0;
        Attempt := 1;
        Count := 0;
        Busy := TRUE;
        State := 10;
    END_IF;
    CASE State OF
    10:
        IF X8A OR X8B THEN
            RxFire := NOT RxDone[0];
        ELSIF NOT X89 AND NOT TxDone[0] AND NOT RxDone[0] THEN
            IF (U8\G610 <> 6) OR ((U8\G611 AND HFF3F) <> H070E) OR
               (U8\G310 <> 1) OR (U8\G324 <> 1) OR (U8\G325 <> HFFFF) OR
               (U8\G449 <> 0) OR (U8\G447 <> 0) OR (U8\G448 <> 0) OR
               ((U8\G307 AND H0300) <> 0) OR (U8\G333 <> 0) THEN
                ErrorCode := 2;
                State := 90;
            ELSE
                U8\G328 := 1;
                State := 11;
            END_IF;
        END_IF;
        IF TimerExpired THEN
            ErrorCode := 3;
            State := 90;
        END_IF;
    11:
        IF U8\G328 = 0 THEN
            State := 12;
        END_IF;
        IF TimerExpired THEN
            ErrorCode := 3;
            State := 90;
        END_IF;
    12:
        IF RetryExpired THEN
            IF (AbsStation < 0) OR (AbsStation > 9) THEN
                ErrorCode := 2;
                State := 90;
            ELSE
                Count := 0;
                FOR ByteIndex := 0 TO 31 DO
                    Raw[ByteIndex] := 0;
                END_FOR;
                TxData[0] := INT_TO_WORD(12289 + AbsStation * 256);
                TxData[1] := H3230;
                TxData[2] := H3902;
                TxData[3] := H0331;
                ChecksumSum := 0;
                ChecksumSum := ChecksumSum + WORD_TO_INT(SHR(TxData[0], 8) AND H00FF);
                ChecksumSum := ChecksumSum + WORD_TO_INT(TxData[1] AND H00FF);
                ChecksumSum := ChecksumSum + WORD_TO_INT(SHR(TxData[1], 8) AND H00FF);
                ChecksumSum := ChecksumSum + WORD_TO_INT(TxData[2] AND H00FF);
                ChecksumSum := ChecksumSum + WORD_TO_INT(SHR(TxData[2], 8) AND H00FF);
                ChecksumSum := ChecksumSum + WORD_TO_INT(TxData[3] AND H00FF);
                ChecksumSum := ChecksumSum + WORD_TO_INT(SHR(TxData[3], 8) AND H00FF);
                Nibble := ChecksumSum MOD 256;
                Ch := Nibble / 16;
                IF Ch < 10 THEN
                    Ch := 48 + Ch;
                ELSE
                    Ch := 55 + Ch;
                END_IF;
                TxData[4] := INT_TO_WORD(Ch);
                Ch := Nibble MOD 16;
                IF Ch < 10 THEN
                    Ch := 48 + Ch;
                ELSE
                    Ch := 55 + Ch;
                END_IF;
                TxData[4] := TxData[4] OR INT_TO_WORD(Ch * 256);
                TxControl[2] := 10;
                TxFire := TRUE;
                State := 20;
            END_IF;
        END_IF;
    20:
        IF TxDone[0] THEN
            IF TxDone[1] THEN
                ErrorCode := 4;
                State := 90;
            ELSE
                State := 30;
            END_IF;
        ELSIF TimerExpired THEN
            ErrorCode := 4;
            State := 90;
        END_IF;
    30:
        IF X8A OR X8B THEN
            RxFire := NOT RxDone[0];
        END_IF;
        IF RxDone[0] THEN
            IF RxDone[1] OR (RxControl[2] < 1) OR (RxControl[2] > 32) THEN
                ErrorCode := 6;
                State := 40;
            ELSIF Count + RxControl[2] > 32 THEN
                ErrorCode := 7;
                State := 40;
            ELSE
                FOR ByteIndex := 0 TO RxControl[2] - 1 DO
                    IF (ByteIndex MOD 2) = 0 THEN
                        Raw[Count] := WORD_TO_INT(RxData[ByteIndex / 2] AND H00FF);
                    ELSE
                        Raw[Count] := WORD_TO_INT(SHR(RxData[ByteIndex / 2], 8) AND H00FF);
                    END_IF;
                    Count := Count + 1;
                END_FOR;
                IF Count >= 6 THEN
                    IF Raw[Count - 3] = 3 THEN
                        State := 35;
                    END_IF;
                END_IF;
            END_IF;
        END_IF;
        IF TimerExpired AND (State = 30) THEN
            ErrorCode := 5;
            State := 40;
        END_IF;
    35:
        ErrorCode := 0;
        IF (Raw[0] <> 2) OR (Raw[1] <> (48 + AbsStation)) OR (Raw[Count - 3] <> 3) THEN
            ErrorCode := 8;
        ELSE
            ChecksumSum := 0;
            FOR ByteIndex := 1 TO Count - 3 DO
                ChecksumSum := ChecksumSum + Raw[ByteIndex];
            END_FOR;
            ChecksumSum := ChecksumSum MOD 256;
            Expected := 0;
            FOR ByteIndex := Count - 2 TO Count - 1 DO
                Ch := Raw[ByteIndex];
                Nibble := -1;
                IF (Ch >= 48) AND (Ch <= 57) THEN
                    Nibble := Ch - 48;
                END_IF;
                IF (Ch >= 65) AND (Ch <= 70) THEN
                    Nibble := Ch - 55;
                END_IF;
                IF Nibble < 0 THEN
                    ErrorCode := 10;
                ELSE
                    Expected := Expected * 16 + Nibble;
                END_IF;
            END_FOR;
            IF (ErrorCode = 0) AND (Expected <> ChecksumSum) THEN
                ErrorCode := 9;
            END_IF;
            IF ErrorCode = 0 THEN
                IF Raw[2] = 97 THEN
                    ServoAlarm := TRUE;
                    AbsAlarm := TRUE;
                    ErrorCode := 12;
                ELSIF Raw[2] <> 65 THEN
                    ErrorCode := 11;
                ELSIF Count <> 14 THEN
                    ErrorCode := 8;
                ELSE
                    Accum := 0;
                    FOR ByteIndex := 3 TO 10 DO
                        Ch := Raw[ByteIndex];
                        Nibble := -1;
                        IF (Ch >= 48) AND (Ch <= 57) THEN
                            Nibble := Ch - 48;
                        END_IF;
                        IF (Ch >= 65) AND (Ch <= 70) THEN
                            Nibble := Ch - 55;
                        END_IF;
                        IF Nibble < 0 THEN
                            ErrorCode := 10;
                        ELSE
                            IF ByteIndex = 3 THEN
                                IF Nibble >= 8 THEN
                                    Accum := INT_TO_DINT(Nibble - 16);
                                ELSE
                                    Accum := INT_TO_DINT(Nibble);
                                END_IF;
                            ELSE
                                Accum := Accum * 16 + INT_TO_DINT(Nibble);
                            END_IF;
                        END_IF;
                    END_FOR;
                END_IF;
            END_IF;
        END_IF;
        IF ErrorCode = 0 THEN
            Position := Accum;
            PositionValid := TRUE;
            ReadSuccess := TRUE;
            Busy := FALSE;
            State := 0;
            AbsPosition := Accum;
            AbsValid := TRUE;
            AbsFresh := TRUE;
            AbsError := 0;
            AbsAttempt := Attempt;
        ELSIF ErrorCode = 12 THEN
            State := 90;
        ELSE
            State := 40;
        END_IF;
    40:
        LastError := ErrorCode;
        IF Attempt >= 3 THEN
            State := 90;
        ELSIF TimerExpired THEN
            ErrorCode := 4;
            State := 90;
        ELSIF NOT X89 AND NOT TxDone[0] AND NOT RxDone[0] THEN
            TxData[0] := H0004;
            TxControl[2] := 1;
            TxFire := TRUE;
            State := 50;
        END_IF;
    50:
        IF TxDone[0] THEN
            IF TxDone[1] THEN
                ErrorCode := 4;
                State := 90;
            ELSE
                State := 60;
            END_IF;
        ELSIF TimerExpired THEN
            ErrorCode := 4;
            State := 90;
        END_IF;
    60:
        IF RetryExpired THEN
            Attempt := Attempt + 1;
            State := 10;
        END_IF;
    90:
        LastError := ErrorCode;
        PositionValid := FALSE;
        Busy := FALSE;
        State := 0;
        AbsValid := FALSE;
        AbsFresh := FALSE;
        AbsError := ErrorCode;
        AbsAttempt := Attempt;
    END_CASE;
END_IF;

TxControl[0] := 2;
RxControl[0] := 2;
RxControl[3] := 16;
G_OUTPUT(TxFire, H8, TxControl, TxData[0], TxDone);
G_INPUT(RxFire, H8, RxControl, RxData[0], RxDone);
