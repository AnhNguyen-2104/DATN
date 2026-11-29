(* ABS_Home: one-shot MR-J4 ABS restore + operator CR zero + GoHome; Q06UDEH + QD75D4 (U0) + QJ71C24 CH2 (U8) *)
(* CH2 (U8) has exactly ONE owner: this POU. First scan writes U8\G324:=1, U8\G325:=HFFFF. Do not scan another CH2 user. *)
(* MAIN owns Y0/Y10..Y13/Y20..Y25; add one branch per Y10..Y13 from M111..M114. This POU writes Y4..Y7 only in GoHome. *)
(* awCfg = 4x24 words, latched, device from the label CSV. M129 defaults, M130 scale/magic/checksum, M131 clears a fault. *)
(* Flow: 0 idle -> 10 ready -> 20 read -> 30 convert -> 40 write 9003 -> 50 done; 70 CR zero; 90 fault (M131 exits). *)
(* Errors: 1..13 CH2/ABS, 901 QD75, 902 ABS, 903 config, 904 limit, 905 start, 906 verify, 908 CR zero. *)
(* Frame: SOH|station|cmd|STX|dataNo|ETX|checksum (low byte of sum station..ETX, 2 hex). ABS 02/91; CR 12/00, 92/60, 12/80. *)
(* Offline source only: no download, RUN/STOP, force, parameter or module write. *)

(* --- 0. FIRST SCAN --- *)
IF SM402 OR NOT bInit THEN
    SyncState := 0;
    SyncStep := 0;
    AxisIndex := 1;
    AxisMax := 2;
    SetHomeAxis := 0;
    FaultAxis := 1;
    Confirm := 0;
    DirtyAxis := 1;
    State := 0;
    Attempt := 0;
    Count := 0;
    CmdKind := 0;
    bCmdDone := FALSE;
    wDI := 0;
    diCmdValue := 0;
    wCmdLo := H0000;
    wCmdHi := H0000;
    diSamp1 := 0;
    bSampleValid := FALSE;
    bHomeReq := FALSE;
    bHomeMode := FALSE;
    bAutoStart := TRUE;
    bCfgDirty := FALSE;
    bConvFault := FALSE;
    bReadTimerRun := FALSE;
    bReadTimerRestart := FALSE;
    bSyncTimerRun := FALSE;
    bSyncTimerRestart := FALSE;
    bAckTimerRun := FALSE;
    bAckTimerRestart := FALSE;
    bCrTimerRun := FALSE;
    bCrTimerRestart := FALSE;
    ReadReq := FALSE;
    PrevReadReq := FALSE;
    wLoInt := 0;
    wHiInt := 0;
    diLoU := 0;
    diHiS := 0;
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
    bM123Edge := FALSE;
    PrevM123 := FALSE;
    GoHomeState := 0;
    GoHomeStep := 0;
    GoHomeAxis := 4;
    GoHomeBusy := FALSE;
    GoHomeDone := FALSE;
    GoHomeError := 0;
    PrevGoHomeReq := FALSE;
    PrevGoHomeAbort := FALSE;
    bGoHomeTimerRun := FALSE;
    bGoHomeTimerRestart := FALSE;
    diGoNow := 0;
    diGoDelta := 0;
    wGoPrevCd3 := 0;
    bGoBusy := FALSE;
    wGoStatus := H0000;
    diGoPrUpper := 0;
    diGoPrLower := 0;
    bY4 := FALSE;
    bY5 := FALSE;
    bY6 := FALSE;
    bY7 := FALSE;
    FOR iAxis := 1 TO 4 DO
        bAxisFresh[iAxis] := FALSE;
        diQ[iAxis] := 0;
        diAbsPulse[iAxis] := 0;
    END_FOR;
    U8\G324 := 1;
    U8\G325 := HFFFF;
    bInit := TRUE;
END_IF;

(* --- 1. OPERATOR PULSES --- *)
bLoadDefaults := M129 AND NOT PrevM129;
bApplyCfg := M130 AND NOT PrevM130;
bResetPulse := M131 AND NOT PrevM131;
bM123Edge := M123 AND NOT PrevM123;
PrevM129 := M129;
PrevM130 := M130;
PrevM131 := M131;
PrevM123 := M123;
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
IF bResetPulse AND NOT M122 AND NOT Busy AND NOT X89 AND NOT X8A AND NOT X8B AND NOT GoHomeBusy THEN
    AbsError := 0;
    SyncState := 0;
    SyncStep := 0;
    bAutoStart := TRUE;
    bHomeReq := FALSE;
    bHomeMode := FALSE;
    bSampleValid := FALSE;
    ReadReq := FALSE;
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
END_IF;

(* --- 2. M129 LOAD DEFAULTS --- *)
IF bLoadDefaults AND NOT M122 THEN
    FOR CfgIdx := 1 TO AxisMax DO
        CfgOfs := (CfgIdx - 1) * 24;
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
        CASE CfgIdx OF
        1: awCfg[CfgOfs + 0] := 2;
        awCfg[CfgOfs + 4] := 120;
        awCfg[CfgOfs + 8] := 0;
        2: awCfg[CfgOfs + 0] := 2;
        awCfg[CfgOfs + 4] := 100;
        awCfg[CfgOfs + 8] := 0;
        3: awCfg[CfgOfs + 0] := 2;
        awCfg[CfgOfs + 4] := 2;
        awCfg[CfgOfs + 8] := 0;
        4: awCfg[CfgOfs + 0] := 1;
        awCfg[CfgOfs + 4] := 2;
        awCfg[CfgOfs + 8] := 15000;
        END_CASE;
    END_FOR;
    bCfgDirty := FALSE;
    bApplyCfg := TRUE;
END_IF;

(* --- 3. M130 APPLY CONFIG --- *)
IF bApplyCfg AND NOT M122 THEN
    bConfigOk := TRUE;
    FOR CfgIdx := 1 TO AxisMax DO
        CfgOfs := (CfgIdx - 1) * 24;
        bAxisOk := TRUE;
        diPulses := INT_TO_DINT(awCfg[CfgOfs + 3]) * 65536;
        diLoU := INT_TO_DINT(awCfg[CfgOfs + 2]);
        IF awCfg[CfgOfs + 2] < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diPulses := diPulses + diLoU;
        diGearNum := INT_TO_DINT(awCfg[CfgOfs + 5]) * 65536;
        diLoU := INT_TO_DINT(awCfg[CfgOfs + 4]);
        IF awCfg[CfgOfs + 4] < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGearNum := diGearNum + diLoU;
        diGearDen := INT_TO_DINT(awCfg[CfgOfs + 7]) * 65536;
        diLoU := INT_TO_DINT(awCfg[CfgOfs + 6]);
        IF awCfg[CfgOfs + 6] < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGearDen := diGearDen + diLoU;
        diLead := INT_TO_DINT(awCfg[CfgOfs + 9]) * 65536;
        diLoU := INT_TO_DINT(awCfg[CfgOfs + 8]);
        IF awCfg[CfgOfs + 8] < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diLead := diLead + diLoU;
        IF (awCfg[CfgOfs + 0] < 0) OR (awCfg[CfgOfs + 0] > 2) OR (awCfg[CfgOfs + 1] < 0) OR (awCfg[CfgOfs + 1] > 9) OR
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
        IF bAxisOk AND ((diNum <= 0) OR (diDen <= 0) OR (diDen > 2000000000)) THEN
            bAxisOk := FALSE;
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
        AbsError := 903;
        SyncState := 90;
        SyncStep := 0;
    END_IF;
END_IF;

(* --- 4. TIMERS --- *)
bReadEnable := (SyncState = 20) OR (SyncState = 70);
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
IF bCrTimerRestart THEN
    bCrTimerRun := FALSE;
    bCrTimerRestart := FALSE;
ELSE
    bCrTimerRun := (SyncState = 70) AND (SyncStep = 14);
END_IF;
ReadyTimer(IN := TRUE, PT := T#3500ms, Q := StartupReady);
StartupTimer(IN := (SyncState = 10), PT := T#3500ms, Q := Startup3s);
StartupFaultTimer(IN := (SyncState = 10) AND Startup3s, PT := T#10000ms, Q := StartupFault);
ReadTimer(IN := bReadTimerRun, PT := T#15000ms, Q := ReadTimeout);
SyncTimer(IN := bSyncTimerRun, PT := T#2000ms, Q := SyncTimeoutQ);
AckTimer(IN := bAckTimerRun, PT := T#100ms, Q := AckTimerQ);
CrTimer(IN := bCrTimerRun, PT := T#100ms, Q := CrTimerQ);
IF (M20 OR M21) AND ((SyncState = 20) OR (SyncState = 30) OR (SyncState = 40) OR (SyncState = 70)) THEN
    AbsError := 901;
    SyncState := 90;
    SyncStep := 0;
    ReadReq := FALSE;
END_IF;

(* --- 5. SCHEDULER --- *)
M122 := (SyncState = 10) OR (SyncState = 20) OR (SyncState = 30) OR (SyncState = 40) OR (SyncState = 70);
M120 := (SyncState = 50);
M121 := (SyncState = 90);
CASE SyncState OF
0:
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
    IF bAutoStart AND NOT M121 THEN
        bAutoStart := FALSE;
        SyncStep := 0;
        SyncState := 10;
    END_IF;
10:
    IF Startup3s THEN
        bConfigOk := TRUE;
        FOR CfgIdx := 1 TO AxisMax DO
            CfgOfs := (CfgIdx - 1) * 24;
            diPulses := INT_TO_DINT(awCfg[CfgOfs + 3]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 2]);
            IF awCfg[CfgOfs + 2] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diPulses := diPulses + diLoU;
            diScaleN := INT_TO_DINT(awCfg[CfgOfs + 15]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 14]);
            IF awCfg[CfgOfs + 14] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diScaleN := diScaleN + diLoU;
            diScaleD := INT_TO_DINT(awCfg[CfgOfs + 17]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 16]);
            IF awCfg[CfgOfs + 16] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diScaleD := diScaleD + diLoU;
            IF (awCfg[CfgOfs + 22] <> -23101) OR (awCfg[CfgOfs + 0] < 0) OR (awCfg[CfgOfs + 0] > 2) OR
            (awCfg[CfgOfs + 1] < 0) OR (awCfg[CfgOfs + 1] > 9) OR (diPulses <= 0) OR (diScaleN <= 0) OR (diScaleD <= 0) THEN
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
        ELSIF Y0 AND X0 AND NOT X8 AND NOT X9 AND NOT XA AND NOT XB AND NOT XC AND NOT XD AND NOT XE AND NOT XF AND
            NOT X10 AND NOT X11 AND NOT X12 AND NOT X13 AND NOT Y20 AND NOT Y21 AND NOT Y22 AND NOT Y23 AND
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
    IF SyncStep = 0 THEN
        IF M20 OR M21 THEN
            AbsError := 901;
            SyncState := 90;
            SyncStep := 0;
        ELSE
            IF bHomeMode THEN
                AxisIndex := SetHomeAxis;
            ELSE
                AxisIndex := 1;
            END_IF;
            IF (AxisIndex < 1) OR (AxisIndex > AxisMax) THEN
                AbsError := 903;
                SyncState := 90;
                SyncStep := 0;
            ELSE
                Confirm := 0;
                bSampleValid := FALSE;
                SyncStep := 1;
            END_IF;
        END_IF;
    ELSIF SyncStep = 1 THEN
        CfgOfs := (AxisIndex - 1) * 24;
        AbsStation := awCfg[CfgOfs + 1];
        AbsValid := FALSE;
        AbsFresh := FALSE;
        AbsAlarm := FALSE;
        CmdKind := 0;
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
            IF AbsValid AND NOT AbsAlarm THEN
                IF (NOT bHomeMode) AND (NOT bSampleValid) THEN
                    PrevSample := AbsPosition;
                    bSampleValid := TRUE;
                    SyncStep := 1;
                ELSIF bHomeMode OR (AbsPosition = PrevSample) THEN
                    CfgOfs := (AxisIndex - 1) * 24;
                    diTmp1 := AbsPosition;
                    diLo := diTmp1 MOD 65536;
                    IF diLo < 0 THEN
                        diLo := diLo + 65536;
                    END_IF;
                    awCfg[CfgOfs + 19] := DINT_TO_INT((diTmp1 - diLo) / 65536);
                    IF bHomeMode THEN
                        awCfg[CfgOfs + 11] := awCfg[CfgOfs + 19];
                    END_IF;
                    IF diLo > 32767 THEN
                        diLo := diLo - 65536;
                    END_IF;
                    awCfg[CfgOfs + 18] := DINT_TO_INT(diLo);
                    IF bHomeMode THEN
                        awCfg[CfgOfs + 10] := awCfg[CfgOfs + 18];
                    END_IF;
                    awCfg[CfgOfs + 20] := 1;
                    awCfg[CfgOfs + 21] := 0;
                    bCfgDirty := TRUE;
                    DirtyAxis := AxisIndex;
                    bAxisFresh[AxisIndex] := TRUE;
                    IF bHomeMode THEN
                        diQ[AxisIndex] := INT_TO_DINT(awCfg[CfgOfs + 13]) * 65536;
                        diLoU := INT_TO_DINT(awCfg[CfgOfs + 12]);
                        IF awCfg[CfgOfs + 12] < 0 THEN
                            diLoU := diLoU + 65536;
                        END_IF;
                        diQ[AxisIndex] := diQ[AxisIndex] + diLoU;
                        bHomeMode := TRUE;
                        SyncState := 40;
                        SyncStep := 0;
                        bSyncTimerRestart := TRUE;
                    ELSE
                        diAbsPulse[AxisIndex] := AbsPosition;
                        IF AxisIndex = 1 THEN
                            Position1 := AbsPosition;
                        ELSIF AxisIndex = 2 THEN
                            Position2 := AbsPosition;
                        ELSIF AxisIndex = 3 THEN
                            Position3 := AbsPosition;
                        ELSE
                            Position4 := AbsPosition;
                        END_IF;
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
            ELSE
                AbsError := 902;
                CfgOfs := (AxisIndex - 1) * 24;
                awCfg[CfgOfs + 20] := 2;
                awCfg[CfgOfs + 21] := 902;
                bCfgDirty := TRUE;
                DirtyAxis := AxisIndex;
                SyncState := 90;
                SyncStep := 0;
                ReadReq := FALSE;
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
    bConvFault := FALSE;
    FOR CfgIdx := 1 TO AxisMax DO
        IF NOT bConvFault THEN
            CfgOfs := (CfgIdx - 1) * 24;
            diZero := INT_TO_DINT(awCfg[CfgOfs + 11]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 10]);
            IF awCfg[CfgOfs + 10] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diZero := diZero + diLoU;
            diHome := INT_TO_DINT(awCfg[CfgOfs + 13]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 12]);
            IF awCfg[CfgOfs + 12] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diHome := diHome + diLoU;
            diScaleN := INT_TO_DINT(awCfg[CfgOfs + 15]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 14]);
            IF awCfg[CfgOfs + 14] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diScaleN := diScaleN + diLoU;
            diScaleD := INT_TO_DINT(awCfg[CfgOfs + 17]) * 65536;
            diLoU := INT_TO_DINT(awCfg[CfgOfs + 16]);
            IF awCfg[CfgOfs + 16] < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diScaleD := diScaleD + diLoU;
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
                    IF ((diTmp2 > 0) AND (diHome > (2000000000 - diTmp2))) OR ((diTmp2 < 0) AND (diHome < (-2000000000 - diTmp2))) THEN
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
                        diPrUpper := INT_TO_DINT(wHiInt) * 65536;
                        diLoU := INT_TO_DINT(wLoInt);
                        IF wLoInt < 0 THEN
                            diLoU := diLoU + 65536;
                        END_IF;
                        diPrUpper := diPrUpper + diLoU;
                        FROM(TRUE, H0, wBfm + 2, 1, wLoInt);
                        FROM(TRUE, H0, wBfm + 3, 1, wHiInt);
                        diPrLower := INT_TO_DINT(wHiInt) * 65536;
                        diLoU := INT_TO_DINT(wLoInt);
                        IF wLoInt < 0 THEN
                            diLoU := diLoU + 65536;
                        END_IF;
                        diPrLower := diPrLower + diLoU;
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
    IF SyncStep = 0 THEN
        IF M20 OR M21 THEN
            AbsError := 901;
            SyncState := 90;
            SyncStep := 0;
        ELSE
            IF NOT bHomeMode THEN
                AxisIndex := 1;
            END_IF;
            SyncStep := 1;
            bSyncTimerRestart := TRUE;
        END_IF;
    ELSIF SyncStep = 1 THEN
        bM111 := FALSE;
        bM112 := FALSE;
        bM113 := FALSE;
        bM114 := FALSE;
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
        bM111 := (AxisIndex = 1);
        bM112 := (AxisIndex = 2);
        bM113 := (AxisIndex = 3);
        bM114 := (AxisIndex = 4);
        bSyncTimerRestart := TRUE;
        SyncStep := 2;
    ELSIF SyncStep = 2 THEN
        bAxisStartDone := (AxisIndex=1 AND X10) OR (AxisIndex=2 AND X11) OR (AxisIndex=3 AND X12) OR (AxisIndex=4 AND X13);
        bAxisBusy := (AxisIndex=1 AND XC) OR (AxisIndex=2 AND XD) OR (AxisIndex=3 AND XE) OR (AxisIndex=4 AND XF);
        IF bAxisStartDone AND NOT bAxisBusy THEN
            bM111 := FALSE;
            bM112 := FALSE;
            bM113 := FALSE;
            bM114 := FALSE;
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
            bM111 := FALSE;
            bM112 := FALSE;
            bM113 := FALSE;
            bM114 := FALSE;
            SyncState := 90;
            SyncStep := 0;
        END_IF;
    ELSIF SyncStep = 3 THEN
        wBfm := 800 + 100*(AxisIndex-1);
        FROM(TRUE, H0, wBfm, 1, wLoInt);
        FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
        diRead := INT_TO_DINT(wHiInt) * 65536;
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diRead := diRead + diLoU;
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
        TO(TRUE, 1, H0, 1500 + 100*(AxisIndex-1) + 21, 1);
        bAckTimerRestart := TRUE;
        SyncStep := 5;
    ELSIF SyncStep = 5 THEN
        IF AckTimerQ THEN
            FROM(TRUE, H0, 800 + 100*(AxisIndex-1) + 17, 1, wStatus);
            IF (AxisIndex = 1 AND X8) OR (AxisIndex = 2 AND X9) OR (AxisIndex = 3 AND XA) OR (AxisIndex = 4 AND XB) THEN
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
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
    IF bHomeReq AND (SetHomeAxis >= 1) AND (SetHomeAxis <= AxisMax) AND bAxisFresh[SetHomeAxis] AND
    NOT Y20 AND NOT Y21 AND NOT Y22 AND NOT Y23 AND NOT M20 AND NOT M21 AND NOT M1000 AND NOT M105 AND NOT GoHomeBusy THEN
        bHomeReq := FALSE;
        bHomeMode := TRUE;
        AxisIndex := SetHomeAxis;
        SyncState := 20;
        SyncStep := 0;
        Confirm := 0;
    END_IF;
    IF bM123Edge AND NOT M122 AND NOT Busy AND Y0 AND X0 AND NOT X8 AND NOT X9 AND NOT XA AND NOT XB AND
    NOT XC AND NOT XD AND NOT XE AND NOT XF AND StartupReady AND NOT M1000 AND NOT M105 AND NOT M20 AND NOT M21 AND
    NOT GoHomeBusy AND (SyncState = 50) THEN
        SyncState := 70;
        SyncStep := 0;
    END_IF;
70:
    IF SyncStep = 0 THEN
        IF NOT M20 AND NOT M21 THEN
            AbsError := 0;
            bCmdDone := FALSE;
            ReadReq := FALSE;
            AxisIndex := 1;
            SyncStep := 1;
        ELSE
            AbsError := 901;
            SyncState := 90;
            SyncStep := 0;
        END_IF;
    ELSIF SyncStep = 1 THEN
        AbsStation := AxisIndex - 1;
        CmdKind := 0;
        AbsValid := FALSE;
        AbsFresh := FALSE;
        AbsAlarm := FALSE;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 2;
    ELSIF SyncStep = 2 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 3;
        END_IF;
    ELSIF SyncStep = 3 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF AbsValid AND NOT AbsAlarm THEN
                diSamp1 := AbsPosition;
                SyncStep := 4;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    ELSIF SyncStep = 4 THEN
        CmdKind := 0;
        AbsValid := FALSE;
        AbsFresh := FALSE;
        AbsAlarm := FALSE;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 5;
    ELSIF SyncStep = 5 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 6;
        END_IF;
    ELSIF SyncStep = 6 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF AbsValid AND NOT AbsAlarm THEN
                IF AbsPosition = diSamp1 THEN
                    SyncStep := 7;
                ELSE
                    ReadReq := FALSE;
                    AbsError := 908;
                    SyncState := 90;
                    SyncStep := 0;
                END_IF;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    ELSIF SyncStep = 7 THEN
        CmdKind := 1;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 8;
    ELSIF SyncStep = 8 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 9;
        END_IF;
    ELSIF SyncStep = 9 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF bCmdDone THEN
                IF (wCmdLo AND H0001) <> 0 THEN
                    ReadReq := FALSE;
                    AbsError := 908;
                    SyncState := 90;
                    SyncStep := 0;
                ELSE
                    wDI := diCmdValue;
                    wCmdLo := DINT_TO_WORD(diCmdValue MOD 65536);
                    wCmdHi := DINT_TO_WORD(diCmdValue / 65536);
                    SyncStep := 10;
                END_IF;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    ELSIF SyncStep = 10 THEN
        CmdKind := 2;
        IF (wCmdLo AND H0080) = 0 THEN
            diCmdValue := diCmdValue + 128;
        END_IF;
        wCmdLo := wCmdLo OR H0080;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 11;
    ELSIF SyncStep = 11 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 12;
        END_IF;
    ELSIF SyncStep = 12 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF bCmdDone THEN
                SyncStep := 13;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    ELSIF SyncStep = 13 THEN
        bCrTimerRestart := TRUE;
        SyncStep := 14;
    ELSIF SyncStep = 14 THEN
        IF CrTimerQ THEN
            SyncStep := 15;
        ELSIF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        END_IF;
    ELSIF SyncStep = 15 THEN
        diCmdValue := wDI;
        wCmdLo := DINT_TO_WORD(wDI MOD 65536);
        wCmdHi := DINT_TO_WORD(wDI / 65536);
        IF (wCmdLo AND H0080) <> 0 THEN
            wCmdLo := wCmdLo AND HFF7F;
            diCmdValue := wDI - 128;
        END_IF;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 16;
    ELSIF SyncStep = 16 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 17;
        END_IF;
    ELSIF SyncStep = 17 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF bCmdDone THEN
                SyncStep := 18;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    ELSIF SyncStep = 18 THEN
        CmdKind := 3;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 19;
    ELSIF SyncStep = 19 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 20;
        END_IF;
    ELSIF SyncStep = 20 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF bCmdDone THEN
                IF (wCmdHi AND H0800) <> 0 THEN
                    ReadReq := FALSE;
                    AbsError := 908;
                    SyncState := 90;
                    SyncStep := 0;
                ELSE
                    SyncStep := 21;
                END_IF;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    ELSIF SyncStep = 21 THEN
        CmdKind := 0;
        AbsValid := FALSE;
        AbsFresh := FALSE;
        AbsAlarm := FALSE;
        bCmdDone := FALSE;
        ReadReq := TRUE;
        bReadTimerRestart := TRUE;
        SyncStep := 22;
    ELSIF SyncStep = 22 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF Busy THEN
            ReadReq := FALSE;
            SyncStep := 23;
        END_IF;
    ELSIF SyncStep = 23 THEN
        IF ReadTimeout THEN
            ReadReq := FALSE;
            AbsError := 908;
            SyncState := 90;
            SyncStep := 0;
        ELSIF NOT Busy THEN
            IF AbsValid AND NOT AbsAlarm THEN
                diTmp1 := AbsPosition;
                IF diTmp1 < 0 THEN
                    diTmp1 := -diTmp1;
                END_IF;
                IF diTmp1 > 2 THEN
                    ReadReq := FALSE;
                    AbsError := 908;
                    SyncState := 90;
                    SyncStep := 0;
                ELSIF AxisIndex < AxisMax THEN
                    AxisIndex := AxisIndex + 1;
                    SyncStep := 1;
                ELSE
                    FOR CfgIdx := 1 TO AxisMax DO
                        CfgOfs := (CfgIdx - 1) * 24;
                        awCfg[CfgOfs + 10] := 0;
                        awCfg[CfgOfs + 11] := 0;
                        awCfg[CfgOfs + 12] := 0;
                        awCfg[CfgOfs + 13] := 0;
                        awCfg[CfgOfs + 18] := 0;
                        awCfg[CfgOfs + 19] := 0;
                        awCfg[CfgOfs + 20] := 1;
                        awCfg[CfgOfs + 21] := 0;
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
                    FOR iAxis := 1 TO AxisMax DO
                        diAbsPulse[iAxis] := 0;
                        diQ[iAxis] := 0;
                        bAxisFresh[iAxis] := TRUE;
                    END_FOR;
                    bCfgDirty := FALSE;
                    SyncState := 40;
                    SyncStep := 0;
                    bHomeMode := FALSE;
                    bSyncTimerRestart := TRUE;
                END_IF;
            ELSE
                ReadReq := FALSE;
                AbsError := 908;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
    END_IF;
90:
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
END_CASE;
PositionValid1 := bAxisFresh[1];
PositionValid2 := bAxisFresh[2];
PositionValid3 := bAxisFresh[3];
PositionValid4 := bAxisFresh[4];

(* --- 6. CHECKSUM REFRESH --- *)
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

(* --- 7. CH2 FSM --- *)
StartEdge := ReadReq AND NOT PrevReadReq;
PrevReadReq := ReadReq;
TxFire := FALSE;
RxFire := FALSE;
WaitPreset := T#500ms;
IF State = 30 THEN
    WaitPreset := T#300ms;
END_IF;
WaitTimer(IN := (State = PreviousState) AND ((State = 10) OR (State = 11) OR (State = 20) OR (State = 30) OR (State = 40) OR (State = 50)), PT := WaitPreset, Q := TimerExpired, ET := Elapsed);
PreviousState := State;
RetryTimer(IN := (State = 12) OR (State = 60), PT := T#100ms, Q := RetryExpired, ET := RetryElapsed);
IF NOT bReadEnable THEN
    PositionValid := FALSE;
    Busy := FALSE;
    ReadSuccess := FALSE;
    AbsValid := FALSE;
    AbsFresh := FALSE;
    ErrorCode := 1;
    State := 0;
ELSE
    IF StartEdge AND NOT Busy THEN
        IF NOT StartupReady THEN
            ErrorCode := 13;
        ELSE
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
    END_IF;
    CASE State OF
    10:
        IF X8A OR X8B THEN
            RxFire := NOT RxDone[0];
        ELSIF NOT X89 AND NOT TxDone[0] AND NOT RxDone[0] THEN
            IF (U8\G610 <> 6) OR ((U8\G611 AND HFF3F) <> H070E) OR (U8\G310 <> 1) OR (U8\G324 <> 1) OR (U8\G325 <> HFFFF) OR
            (U8\G449 <> 0) OR (U8\G447 <> 0) OR (U8\G448 <> 0) OR ((U8\G307 AND H0300) <> 0) OR (U8\G333 <> 0) THEN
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
                IF CmdKind = 1 THEN
                    TxData[1] := H3231;
                    TxData[2] := H3002;
                    TxData[3] := H0330;
                ELSIF CmdKind = 3 THEN
                    TxData[1] := H3231;
                    TxData[2] := H3802;
                    TxData[3] := H0330;
                ELSIF CmdKind = 2 THEN
                    TxData[1] := H3239;
                    TxData[2] := H3602;
                    diTmp2 := diCmdValue MOD 65536;
                    IF diTmp2 < 0 THEN
                        diTmp2 := diTmp2 + 65536;
                    END_IF;
                    wValLo := DINT_TO_WORD(diTmp2);
                    wValHi := DINT_TO_WORD((diCmdValue - diTmp2) / 65536);
                    FOR ByteIndex := 0 TO 7 DO
                        CASE ByteIndex OF
                        0: Nibble := WORD_TO_INT(SHR(wValHi, 12) AND H000F);
                        1: Nibble := WORD_TO_INT(SHR(wValHi, 8) AND H000F);
                        2: Nibble := WORD_TO_INT(SHR(wValHi, 4) AND H000F);
                        3: Nibble := WORD_TO_INT(wValHi AND H000F);
                        4: Nibble := WORD_TO_INT(SHR(wValLo, 12) AND H000F);
                        5: Nibble := WORD_TO_INT(SHR(wValLo, 8) AND H000F);
                        6: Nibble := WORD_TO_INT(SHR(wValLo, 4) AND H000F);
                        7: Nibble := WORD_TO_INT(wValLo AND H000F);
                        END_CASE;
                        IF Nibble < 10 THEN
                            aiHex[ByteIndex] := 48 + Nibble;
                        ELSE
                            aiHex[ByteIndex] := 55 + Nibble;
                        END_IF;
                    END_FOR;
                    TxData[3] := INT_TO_WORD(aiHex[0] * 256 + 48);
                    TxData[4] := INT_TO_WORD(aiHex[2] * 256 + aiHex[1]);
                    TxData[5] := INT_TO_WORD(aiHex[4] * 256 + aiHex[3]);
                    TxData[6] := INT_TO_WORD(aiHex[6] * 256 + aiHex[5]);
                    TxData[7] := INT_TO_WORD(3 * 256 + aiHex[7]);
                ELSE
                    TxData[1] := H3230;
                    TxData[2] := H3902;
                    TxData[3] := H0331;
                END_IF;
                ChecksumSum := WORD_TO_INT(SHR(TxData[0], 8) AND H00FF);
                IF CmdKind = 2 THEN
                    FOR jLoop := 1 TO 7 DO
                        ChecksumSum := ChecksumSum + WORD_TO_INT(TxData[jLoop] AND H00FF) + WORD_TO_INT(SHR(TxData[jLoop], 8) AND H00FF);
                    END_FOR;
                ELSE
                    FOR jLoop := 1 TO 3 DO
                        ChecksumSum := ChecksumSum + WORD_TO_INT(TxData[jLoop] AND H00FF) + WORD_TO_INT(SHR(TxData[jLoop], 8) AND H00FF);
                    END_FOR;
                END_IF;
                Nibble := ChecksumSum MOD 256;
                Ch := Nibble / 16;
                IF Ch < 10 THEN
                    Ch := 48 + Ch;
                ELSE
                    Ch := 55 + Ch;
                END_IF;
                IF CmdKind = 2 THEN
                    TxData[8] := INT_TO_WORD(Ch);
                ELSE
                    TxData[4] := INT_TO_WORD(Ch);
                END_IF;
                Ch := Nibble MOD 16;
                IF Ch < 10 THEN
                    Ch := 48 + Ch;
                ELSE
                    Ch := 55 + Ch;
                END_IF;
                IF CmdKind = 2 THEN
                    TxData[8] := TxData[8] OR INT_TO_WORD(Ch * 256);
                    TxControl[2] := 18;
                ELSE
                    TxData[4] := TxData[4] OR INT_TO_WORD(Ch * 256);
                    TxControl[2] := 10;
                END_IF;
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
                ELSIF (CmdKind = 2) AND (Count <> 6) THEN
                    ErrorCode := 8;
                ELSIF (CmdKind <> 2) AND (Count <> 14) THEN
                    ErrorCode := 8;
                ELSIF CmdKind <> 2 THEN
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
                        ELSIF ByteIndex = 3 THEN
                            IF Nibble >= 8 THEN
                                Accum := INT_TO_DINT(Nibble - 16);
                            ELSE
                                Accum := INT_TO_DINT(Nibble);
                            END_IF;
                        ELSE
                            Accum := Accum * 16 + INT_TO_DINT(Nibble);
                        END_IF;
                    END_FOR;
                END_IF;
            END_IF;
        END_IF;
        IF ErrorCode = 0 THEN
            IF CmdKind = 0 THEN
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
            ELSIF CmdKind = 2 THEN
                Busy := FALSE;
                State := 0;
                bCmdDone := TRUE;
                AbsError := 0;
            ELSE
                diCmdValue := Accum;
                wCmdLo := DINT_TO_WORD(Accum MOD 65536);
                wCmdHi := DINT_TO_WORD(Accum / 65536);
                Busy := FALSE;
                State := 0;
                bCmdDone := TRUE;
                AbsError := 0;
            END_IF;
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
        IF TxDone[0] AND (NOT TxDone[1]) THEN
            State := 60;
        ELSIF (TxDone[0] AND TxDone[1]) OR TimerExpired THEN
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

(* --- 8. GO HOME (AxisMax -> J1, Cd.3 = 1) --- *)
IF bGoHomeTimerRestart THEN
    bGoHomeTimerRun := FALSE;
    bGoHomeTimerRestart := FALSE;
ELSE
    bGoHomeTimerRun := (GoHomeState = 30) OR (GoHomeState = 35) OR (GoHomeState = 40);
END_IF;
GoHomeTimer(IN := bGoHomeTimerRun, PT := T#30s, Q := GoHomeTimerQ);
IF GoHomeAbort AND NOT PrevGoHomeAbort THEN
    IF (GoHomeState >= 10) AND (GoHomeState <= 50) THEN
        GoHomeError := 6;
        GoHomeState := 90;
    END_IF;
END_IF;
PrevGoHomeAbort := GoHomeAbort;
IF (GoHomeState >= 10) AND (GoHomeState <= 50) THEN
    IF NOT GoHomeEnable THEN
        GoHomeError := 1;
        GoHomeState := 90;
    ELSIF SyncState <> 50 THEN
        GoHomeError := 6;
        GoHomeState := 90;
    ELSIF M20 OR M21 THEN
        GoHomeError := 6;
        GoHomeState := 90;
    ELSIF M105 THEN
        GoHomeError := 6;
        GoHomeState := 90;
    END_IF;
END_IF;
CASE GoHomeState OF
0:
    GoHomeBusy := FALSE;
    IF GoHomeReq AND NOT PrevGoHomeReq THEN
        GoHomeDone := FALSE;
        GoHomeError := 0;
        IF NOT GoHomeEnable THEN
            GoHomeError := 1;
        ELSIF (NOT M120) OR M121 OR M122 THEN
            GoHomeError := 2;
        ELSIF (NOT Y0) OR (NOT X0) OR X8 OR X9 OR XA OR XB OR XC OR XD OR XE OR XF OR M20 OR M21 OR M1000 OR M105 OR (SyncState <> 50) THEN
            GoHomeError := 3;
        ELSE
            GoHomeAxis := AxisMax;
            GoHomeStep := 0;
            GoHomeBusy := TRUE;
            GoHomeState := 10;
        END_IF;
    END_IF;
10:
    FROM(TRUE, H0, 1500 + 100*(GoHomeAxis-1), 1, wGoPrevCd3);
    wBfm := 800 + 100*(GoHomeAxis-1);
    FROM(TRUE, H0, wBfm, 1, wLoInt);
    FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
    diGoNow := INT_TO_DINT(wHiInt) * 65536;
    diLoU := INT_TO_DINT(wLoInt);
    IF wLoInt < 0 THEN
        diLoU := diLoU + 65536;
    END_IF;
    diGoNow := diGoNow + diLoU;
    wBfm := 18 + 150*(GoHomeAxis-1);
    FROM(TRUE, H0, wBfm, 1, wLoInt);
    FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
    diGoPrUpper := INT_TO_DINT(wHiInt) * 65536;
    diLoU := INT_TO_DINT(wLoInt);
    IF wLoInt < 0 THEN
        diLoU := diLoU + 65536;
    END_IF;
    diGoPrUpper := diGoPrUpper + diLoU;
    FROM(TRUE, H0, wBfm + 2, 1, wLoInt);
    FROM(TRUE, H0, wBfm + 3, 1, wHiInt);
    diGoPrLower := INT_TO_DINT(wHiInt) * 65536;
    diLoU := INT_TO_DINT(wLoInt);
    IF wLoInt < 0 THEN
        diLoU := diLoU + 65536;
    END_IF;
    diGoPrLower := diGoPrLower + diLoU;
    IF (diGoPrUpper = 0) AND (diGoPrLower = 0) THEN
        GoHomeError := 3;
        GoHomeBusy := FALSE;
        GoHomeStep := 0;
        GoHomeState := 0;
    ELSIF (diGoNow < diGoPrLower) OR (diGoNow > diGoPrUpper) THEN
        GoHomeError := 3;
        GoHomeBusy := FALSE;
        GoHomeStep := 0;
        GoHomeState := 0;
    ELSIF (diGoNow >= -10) AND (diGoNow <= 10) THEN
        GoHomeStep := 0;
        GoHomeState := 50;
    ELSE
        GoHomeStep := 1;
        GoHomeState := 20;
    END_IF;
20:
    diGoDelta := -diGoNow;
    diHiS := diGoDelta / 65536;
    IF (diGoDelta - diHiS * 65536) < 0 THEN
        diHiS := diHiS - 1;
    END_IF;
    wHiInt := DINT_TO_INT(diHiS);
    wLoInt := DINT_TO_INT(diGoDelta - diHiS * 65536);
    wBfm := 2000 + 6000*(GoHomeAxis-1) + 6;
    TO(TRUE, wLoInt, H0, wBfm, 1);
    TO(TRUE, wHiInt, H0, wBfm + 1, 1);
    TO(TRUE, 1, H0, 1500 + 100*(GoHomeAxis-1), 1);
    bM111 := (GoHomeAxis = 1);
    bM112 := (GoHomeAxis = 2);
    bM113 := (GoHomeAxis = 3);
    bM114 := (GoHomeAxis = 4);
    GoHomeState := 30;
30:
    bM111 := (GoHomeAxis = 1);
    bM112 := (GoHomeAxis = 2);
    bM113 := (GoHomeAxis = 3);
    bM114 := (GoHomeAxis = 4);
    wBfm := 800 + 100*(GoHomeAxis-1);
    FROM(TRUE, H0, wBfm, 1, wLoInt);
    FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
    diGoNow := INT_TO_DINT(wHiInt) * 65536;
    diLoU := INT_TO_DINT(wLoInt);
    IF wLoInt < 0 THEN
        diLoU := diLoU + 65536;
    END_IF;
    diGoNow := diGoNow + diLoU;
    bGoBusy := (GoHomeAxis = 4 AND XF) OR (GoHomeAxis = 3 AND XE) OR (GoHomeAxis = 2 AND XD) OR (GoHomeAxis = 1 AND XC);
    IF GoHomeTimerQ THEN
        GoHomeError := 4;
        GoHomeState := 90;
    ELSIF bGoBusy OR ((diGoNow >= -10) AND (diGoNow <= 10)) THEN
        GoHomeState := 35;
    END_IF;
35:
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
    bGoBusy := FALSE;
    IF GoHomeAxis = 4 THEN
        bGoBusy := XF;
    ELSIF GoHomeAxis = 3 THEN
        bGoBusy := XE;
    ELSIF GoHomeAxis = 2 THEN
        bGoBusy := XD;
    ELSE
        bGoBusy := XC;
    END_IF;
    IF GoHomeTimerQ THEN
        GoHomeError := 4;
        GoHomeState := 90;
    ELSIF NOT bGoBusy THEN
        GoHomeState := 40;
    END_IF;
40:
    wBfm := 800 + 100*(GoHomeAxis-1);
    FROM(TRUE, H0, wBfm, 1, wLoInt);
    FROM(TRUE, H0, wBfm + 1, 1, wHiInt);
    diGoNow := INT_TO_DINT(wHiInt) * 65536;
    diLoU := INT_TO_DINT(wLoInt);
    IF wLoInt < 0 THEN
        diLoU := diLoU + 65536;
    END_IF;
    diGoNow := diGoNow + diLoU;
    FROM(TRUE, H0, wBfm + 17, 1, wGoStatus);
    bGoBusy := (GoHomeAxis = 4 AND XF) OR (GoHomeAxis = 3 AND XE) OR (GoHomeAxis = 2 AND XD) OR (GoHomeAxis = 1 AND XC);
    IF X8 OR X9 OR XA OR XB THEN
        GoHomeError := 5;
        GoHomeState := 90;
    ELSIF (diGoNow <= 10) AND (diGoNow >= -10) AND NOT bGoBusy THEN
        GoHomeState := 50;
    ELSIF GoHomeTimerQ THEN
        GoHomeError := 5;
        GoHomeState := 90;
    ELSE
        GoHomeState := 35;
    END_IF;
50:
    IF GoHomeStep = 1 THEN
        TO(TRUE, wGoPrevCd3, H0, 1500 + 100*(GoHomeAxis-1), 1);
    END_IF;
    GoHomeStep := 0;
    IF GoHomeAxis > 1 THEN
        GoHomeAxis := GoHomeAxis - 1;
        GoHomeState := 10;
    ELSE
        GoHomeDone := TRUE;
        GoHomeBusy := FALSE;
        GoHomeError := 0;
        GoHomeState := 0;
    END_IF;
90:
    IF GoHomeAxis = 4 THEN
        bY7 := TRUE;
    ELSIF GoHomeAxis = 3 THEN
        bY6 := TRUE;
    ELSIF GoHomeAxis = 2 THEN
        bY5 := TRUE;
    ELSE
        bY4 := TRUE;
    END_IF;
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
    IF GoHomeStep = 1 THEN
        TO(TRUE, wGoPrevCd3, H0, 1500 + 100*(GoHomeAxis-1), 1);
        GoHomeStep := 0;
    END_IF;
    GoHomeDone := FALSE;
    GoHomeState := 91;
91:
    bY4 := FALSE;
    bY5 := FALSE;
    bY6 := FALSE;
    bY7 := FALSE;
    bM111 := FALSE;
    bM112 := FALSE;
    bM113 := FALSE;
    bM114 := FALSE;
    GoHomeBusy := FALSE;
    GoHomeState := 0;
END_CASE;
PrevGoHomeReq := GoHomeReq;
M111 := bM111;
M112 := bM112;
M113 := bM113;
M114 := bM114;
Y4 := bY4;
Y5 := bY5;
Y6 := bY6;
Y7 := bY7;
