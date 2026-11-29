(* ============================================================================================== *)
(* PROGRAM : ABS_Home [PRG] Program [ST] - Robot_SCARA                                            *)
(* TARGET  : Q06UDEHCPU + QD75D4 (U0) + QJ71C24N CH2 (U8)                                          *)
(* SCOPE   : MR-J4-A ABS read (02/91) for SCARA J1..J4, convert, restore QD75D4 Md.20 via start    *)
(*           No. 9003 (no motion), clear the start inhibit with Cd.19, and one-time CR set-zero     *)
(*           on the pin latch. Sections 0..7 issue no motion start. Section 8 GoHome does start   *)
(*           QD75 positioning data No.1 (Cd.3 = 1) per axis J4->J1 to drive Md.20 to 0. No servo   *)
(*           enable, no safety output; the GoHome stop pulse uses Y4..Y7 (see section 8).          *)
(* SET-ZERO: M123 one-time CR set-zero after the robot is on the pin latch (servo OFF, no motion).  *)
(*           Per station 0..3: verify stationary ABS, read DI (12/00), pulse CR ON (92/60),        *)
(*           wait 100 ms, pulse CR OFF (bit7 = 0, other DI bits kept), read DO (12/80) ABSV, verify  *)
(*           |ABS| <= 2; clear per-axis cfg, write Cd.9 + 9003 via state 40. Fail -> 908, no write.  *)
(* CH2 OWN : QJ71C24N CH2 (U8) has exactly ONE owner and it is this program. Do not scan another    *)
(*           CH2 user (ABS_Read_Test / old bench ABS_Home) at the same time.                       *)
(*           First scan writes U8\G324 := 1 and U8\G325 := HFFFF; this program owns those detailed   *)
(*           settings. State 10 still validates G610/G611/G310/G325/G449/G447/G448/G307/G333.       *)
(* MAIN    : MAIN keeps exclusive ownership of Y0/Y10..Y13/Y20..Y25; add ONE parallel branch per   *)
(*           Y10..Y13 coil from M111..M114 so start No. 9003 actually reaches the axis.            *)
(* CONFIG  : Retentive D3000..D3095 (4 blocks x 24 words). Set PLC Parameter latch range to        *)
(*           D3000..D3095 before use; otherwise the startup checksum check fails with 903.          *)
(* OFFLINE : Source artifact only. No download, RUN/STOP, force, parameter write or module write.  *)
(*           Section 8 GoHome starts QD75 positioning when executed; nothing here runs offline.    *)
(*           No servo enable, no safety output. This file is not a license to run.                *)
(* WATCH   : Position1..Position4, PositionValid1..PositionValid4 and Station are published for     *)
(*           watch/HMI so existing references keep working.                                       *)
(*                                                                                                *)
(* GX IMPORT (offline):                                                                            *)
(*   0) Device Test D3000..D3095 and M111..M131 free; if busy move the whole block/bit range.      *)
(*   1) Robot_SCARA > POU > Program: ABS_Home, language ST.                                        *)
(*   2) Local Label > Read from CSV File: ABS_Home_labels_4sta_20261123.csv.                       *)
(*   3) Paste this body; Project > Rebuild All; require Error/Warning/CheckWarning = 0.            *)
(*   4) Read the editor back (Ctrl+A/Ctrl+C) and compare with this file, not just the compile OK.  *)
(*   5) Add ABS_Home to Scan Program; keep other CH2 owners out of scan/standby.                   *)
(*   6) PLC Parameter > Latch range: D3000..D3095.                                                 *)
(*   Do not download, RUN/STOP, force, or write parameters while importing this source.            *)
(*                                                                                                *)
(* OFFLINE BENCH CHECK (no QD75/servo pulses): M129 load default config; edit GearNum/GearDen/     *)
(* LeadUm; M130 recompute ScaleNum/ScaleDen and checksum; M131 reset fault. Those steps never       *)
(* start a QD75 pulse and never write QD75 BFM.                                                    *)
(* M129 MODE: default +0 = 2 (rotary no-wrap) for J1..J3, 1 (linear) for J4.                       *)
(*                                                                                                *)
(* CMD KINDS: CmdKind 0 = ABS read "02"/"91" (existing 10-byte frame, unchanged)                   *)
(*            1 = DI read  "12"/"00" (10-byte frame)                                               *)
(*            2 = DI write "92"/"60" (18-byte frame, 8 hex chars of 32-bit value, MSB first)        *)
(*            3 = DO read  "12"/"80" (10-byte frame)                                               *)
(*            Frame: SOH(01)|station|cmd(2)|STX(02)|dataNo(2)|[value]|ETX(03)|checksum(2)          *)
(*            Checksum = low byte of sum station..ETX, 2 uppercase ASCII hex.                       *)
(*            G_OUTPUT operands are Un,(S1),(S2),(D): Un=H8, TX size = TxControl[2] (10 or 18 B).   *)
(*                                                                                                *)
(* CONFIG BLOCK OFFSETS (word): +0 Mode (0 rotary wrap, 1 linear, 2 rotary no-wrap)                *)
(* +1 Station (0..9), +2..3 MotorPulsesPerRev, +4..5 GearNum, +6..7 GearDen, +8..9 LeadUm,         *)
(* +10..11 ZeroPulse, +12..13 HomeValue, +14..15 ScaleNum, +16..17 ScaleDen, +18..19 LastAbsPulse, *)
(* +20 Status (0 init, 1 OK, 2 fault), +21 Error, +22 Magic 16#A5C3, +23 Checksum (+0..+17 + Magic)*)
(*                                                                                                *)
(* ERRORS  : 1 disabled, 2 CH2 config/station, 4 TX, 5 timeout, 6 RX, 7 overflow, 8 frame,         *)
(*           9 checksum, 10 hex, 11 status, 12 servo alarm, 13 not ready,                          *)
(*           901 QD75 not ready, 902 ABS read, 903 config, 904 conversion/limit, 905 start,         *)
(*           906 verify, 908 CR set-zero precondition/verify failed                                *)
(* GO HOME : GoHomeError 0 OK, 1 disabled, 2 not restored (M120/M121/M122), 3 QD75 precheck/limit, *)
(*          4 start timeout, 5 verify, 6 abort/external interference. Md.23/Md.26 are not read.   *)
(* ============================================================================================== *)

(* ============================ 0. FIRST SCAN INIT ============================ *)
IF SM402 OR NOT bInit THEN
    SyncState := 0;
    SyncStep := 0;
    AxisIndex := 1;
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
    bCrTimerRun := FALSE;
    bCrTimerRestart := FALSE;
    bCfgDirty := FALSE;
    bConvFault := FALSE;
    ReadReq := FALSE;
    PrevReadReq := FALSE;
    PrevM123 := FALSE;
    bM123Edge := FALSE;
    CmdKind := 0;
    bCmdDone := FALSE;
    wDI := 0;
    diCmdValue := 0;
    wLoInt := 0;
    wHiInt := 0;
    diLoU := 0;
    diHiS := 0;
    wCmdLo := H0000;
    wCmdHi := H0000;
    diSamp1 := 0;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
    M120 := FALSE;
    M121 := FALSE;
    M122 := FALSE;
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
    Y4 := FALSE;
    Y5 := FALSE;
    Y6 := FALSE;
    Y7 := FALSE;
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
bM123Edge := M123 AND NOT PrevM123;
PrevM123 := M123;

IF M125 AND NOT PrevM125 THEN
    SetHomeAxis := 1;
    bHomeReq := TRUE;
END_IF;
IF M126 AND NOT PrevM126 THEN
    SetHomeAxis := 2;
    bHomeReq := TRUE;
END_IF;
IF M127 AND NOT PrevM127 THEN
    SetHomeAxis := 3;
    bHomeReq := TRUE;
END_IF;
IF M128 AND NOT PrevM128 THEN
    SetHomeAxis := 4;
    bHomeReq := TRUE;
END_IF;
PrevM125 := M125;
PrevM126 := M126;
PrevM127 := M127;
PrevM128 := M128;

(* Reset only when no restore/set-home cycle is busy and CH2 is idle. *)
IF bResetPulse AND NOT M122 AND NOT Busy AND NOT X89 AND NOT X8A AND NOT X8B AND NOT GoHomeBusy THEN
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
    FOR CfgIdx := 1 TO 4 DO
        CfgOfs := (CfgIdx - 1) * 24;
        awCfg[CfgOfs + 0] := 2;
        IF CfgIdx = 4 THEN
            awCfg[CfgOfs + 0] := 1;
        END_IF;
        awCfg[CfgOfs + 1] := CfgIdx - 1;
        awCfg[CfgOfs + 2] := 10000;
        awCfg[CfgOfs + 3] := 0;
        IF CfgIdx = 1 THEN
            awCfg[CfgOfs + 4] := 120;
        END_IF;
        IF CfgIdx = 2 THEN
            awCfg[CfgOfs + 4] := 100;
        END_IF;
        IF CfgIdx >= 3 THEN
            awCfg[CfgOfs + 4] := 2;
        END_IF;
        awCfg[CfgOfs + 5] := 0;
        awCfg[CfgOfs + 6] := 1;
        awCfg[CfgOfs + 7] := 0;
        awCfg[CfgOfs + 8] := 0;
        awCfg[CfgOfs + 9] := 0;
        IF CfgIdx = 4 THEN
            awCfg[CfgOfs + 8] := 15000;
        END_IF;
        awCfg[CfgOfs + 10] := 0;
        awCfg[CfgOfs + 11] := 0;
        awCfg[CfgOfs + 12] := 0;
        awCfg[CfgOfs + 13] := 0;
        IF CfgIdx = 1 THEN
            awCfg[CfgOfs + 14] := 30;
            awCfg[CfgOfs + 15] := 0;
            awCfg[CfgOfs + 16] := 1;
            awCfg[CfgOfs + 17] := 0;
        END_IF;
        IF CfgIdx = 2 THEN
            awCfg[CfgOfs + 14] := 36;
            awCfg[CfgOfs + 15] := 0;
            awCfg[CfgOfs + 16] := 1;
            awCfg[CfgOfs + 17] := 0;
        END_IF;
        IF CfgIdx = 3 THEN
            awCfg[CfgOfs + 14] := 1800;
            awCfg[CfgOfs + 15] := 0;
            awCfg[CfgOfs + 16] := 1;
            awCfg[CfgOfs + 17] := 0;
        END_IF;
        IF CfgIdx = 4 THEN
            awCfg[CfgOfs + 14] := 15;
            awCfg[CfgOfs + 15] := 0;
            awCfg[CfgOfs + 16] := 2;
            awCfg[CfgOfs + 17] := 0;
        END_IF;
        awCfg[CfgOfs + 18] := 0;
        awCfg[CfgOfs + 19] := 0;
        awCfg[CfgOfs + 20] := 0;
        awCfg[CfgOfs + 21] := 0;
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
END_IF;

(* ============================ 3. M130 APPLY CONFIG ============================ *)
IF bApplyCfg AND NOT M122 THEN
    bConfigOk := TRUE;
    FOR CfgIdx := 1 TO 4 DO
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
    FOR CfgIdx := 1 TO 4 DO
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
bReadEnable := (SyncState = 20) OR (SyncState = 60) OR (SyncState = 70);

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
(* CR-ON hold is 100 ms: GX TON resolution is 100 ms and 50 ms is not representable (C9213). *)
CrTimer(IN := bCrTimerRun, PT := T#100ms, Q := CrTimerQ);

(* Start interlock: MAIN may still drive its original-position rungs into Cd.3. Never start or      *)
(* continue a restore/set-zero cycle while M20/M21 are active.                       *)
IF (M20 OR M21) AND
   ((SyncState = 20) OR (SyncState = 30) OR (SyncState = 40) OR (SyncState = 70)) THEN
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
        FOR CfgIdx := 1 TO 4 DO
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
        AxisIndex := 1;
        Confirm := 0;
        bSampleValid := FALSE;
        SyncStep := 1;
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
                IF NOT bSampleValid THEN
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
                    IF AxisIndex < 4 THEN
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
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;
    bConvFault := FALSE;
    FOR CfgIdx := 1 TO 4 DO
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
                        IF CfgIdx = 1 THEN
                            FROM(TRUE, H0, 18, 1, wLoInt);
                            FROM(TRUE, H0, 19, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                            FROM(TRUE, H0, 20, 1, wLoInt);
                            FROM(TRUE, H0, 21, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                        ELSIF CfgIdx = 2 THEN
                            FROM(TRUE, H0, 168, 1, wLoInt);
                            FROM(TRUE, H0, 169, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                            FROM(TRUE, H0, 170, 1, wLoInt);
                            FROM(TRUE, H0, 171, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                        ELSIF CfgIdx = 3 THEN
                            FROM(TRUE, H0, 318, 1, wLoInt);
                            FROM(TRUE, H0, 319, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                            FROM(TRUE, H0, 320, 1, wLoInt);
                            FROM(TRUE, H0, 321, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                        ELSE
                            FROM(TRUE, H0, 468, 1, wLoInt);
                            FROM(TRUE, H0, 469, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                            FROM(TRUE, H0, 470, 1, wLoInt);
                            FROM(TRUE, H0, 471, 1, wHiInt);
                            diLoU := INT_TO_DINT(wLoInt);
                            IF wLoInt < 0 THEN
                                diLoU := diLoU + 65536;
                            END_IF;
                            diPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
                        END_IF;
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
        IF AxisIndex = 1 THEN
            FROM(TRUE, H0, 1500, 1, wPrevStart);
            TO(TRUE, wLoInt, H0, 1506, 1);
            TO(TRUE, wHiInt, H0, 1507, 1);
            TO(TRUE, 9003, H0, 1500, 1);
        ELSIF AxisIndex = 2 THEN
            FROM(TRUE, H0, 1600, 1, wPrevStart);
            TO(TRUE, wLoInt, H0, 1606, 1);
            TO(TRUE, wHiInt, H0, 1607, 1);
            TO(TRUE, 9003, H0, 1600, 1);
        ELSIF AxisIndex = 3 THEN
            FROM(TRUE, H0, 1700, 1, wPrevStart);
            TO(TRUE, wLoInt, H0, 1706, 1);
            TO(TRUE, wHiInt, H0, 1707, 1);
            TO(TRUE, 9003, H0, 1700, 1);
        ELSE
            FROM(TRUE, H0, 1800, 1, wPrevStart);
            TO(TRUE, wLoInt, H0, 1806, 1);
            TO(TRUE, wHiInt, H0, 1807, 1);
            TO(TRUE, 9003, H0, 1800, 1);
        END_IF;
        IF AxisIndex = 1 THEN
            M111 := TRUE;
        END_IF;
        IF AxisIndex = 2 THEN
            M112 := TRUE;
        END_IF;
        IF AxisIndex = 3 THEN
            M113 := TRUE;
        END_IF;
        IF AxisIndex = 4 THEN
            M114 := TRUE;
        END_IF;
        bSyncTimerRestart := TRUE;
        SyncStep := 2;
    ELSIF SyncStep = 2 THEN
        M111 := FALSE;
        M112 := FALSE;
        M113 := FALSE;
        M114 := FALSE;
        bAxisStartDone := FALSE;
        bAxisBusy := FALSE;
        IF AxisIndex = 1 THEN
            bAxisStartDone := X10;
            bAxisBusy := XC;
        END_IF;
        IF AxisIndex = 2 THEN
            bAxisStartDone := X11;
            bAxisBusy := XD;
        END_IF;
        IF AxisIndex = 3 THEN
            bAxisStartDone := X12;
            bAxisBusy := XE;
        END_IF;
        IF AxisIndex = 4 THEN
            bAxisStartDone := X13;
            bAxisBusy := XF;
        END_IF;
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
        IF AxisIndex = 1 THEN
            FROM(TRUE, H0, 800, 1, wLoInt);
            FROM(TRUE, H0, 801, 1, wHiInt);
            diLoU := INT_TO_DINT(wLoInt);
            IF wLoInt < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diRead := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        ELSIF AxisIndex = 2 THEN
            FROM(TRUE, H0, 900, 1, wLoInt);
            FROM(TRUE, H0, 901, 1, wHiInt);
            diLoU := INT_TO_DINT(wLoInt);
            IF wLoInt < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diRead := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        ELSIF AxisIndex = 3 THEN
            FROM(TRUE, H0, 1000, 1, wLoInt);
            FROM(TRUE, H0, 1001, 1, wHiInt);
            diLoU := INT_TO_DINT(wLoInt);
            IF wLoInt < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diRead := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        ELSE
            FROM(TRUE, H0, 1100, 1, wLoInt);
            FROM(TRUE, H0, 1101, 1, wHiInt);
            diLoU := INT_TO_DINT(wLoInt);
            IF wLoInt < 0 THEN
                diLoU := diLoU + 65536;
            END_IF;
            diRead := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        END_IF;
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
        IF AxisIndex = 1 THEN
            TO(TRUE, 1, H0, 1521, 1);
        ELSIF AxisIndex = 2 THEN
            TO(TRUE, 1, H0, 1621, 1);
        ELSIF AxisIndex = 3 THEN
            TO(TRUE, 1, H0, 1721, 1);
        ELSE
            TO(TRUE, 1, H0, 1821, 1);
        END_IF;
        bAckTimerRestart := TRUE;
        SyncStep := 5;
    ELSIF SyncStep = 5 THEN
        IF AckTimerQ THEN
            IF AxisIndex = 1 THEN
                FROM(TRUE, H0, 817, 1, wStatus);
            ELSIF AxisIndex = 2 THEN
                FROM(TRUE, H0, 917, 1, wStatus);
            ELSIF AxisIndex = 3 THEN
                FROM(TRUE, H0, 1017, 1, wStatus);
            ELSE
                FROM(TRUE, H0, 1117, 1, wStatus);
            END_IF;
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
        IF AxisIndex = 1 THEN
            TO(TRUE, wPrevStart, H0, 1500, 1);
        ELSIF AxisIndex = 2 THEN
            TO(TRUE, wPrevStart, H0, 1600, 1);
        ELSIF AxisIndex = 3 THEN
            TO(TRUE, wPrevStart, H0, 1700, 1);
        ELSE
            TO(TRUE, wPrevStart, H0, 1800, 1);
        END_IF;
        IF bHomeMode THEN
            bHomeMode := FALSE;
            SyncState := 50;
            SyncStep := 0;
        ELSIF AxisIndex < 4 THEN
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
        IF (SetHomeAxis >= 1) AND (SetHomeAxis <= 4) AND
           bAxisFresh[SetHomeAxis] AND
           NOT Y20 AND NOT Y21 AND NOT Y22 AND NOT Y23 AND
           NOT M20 AND NOT M21 AND NOT M1000 AND NOT M105 AND NOT GoHomeBusy THEN
            bHomeReq := FALSE;
            bHomeMode := FALSE;
            SyncState := 60;
            SyncStep := 0;
            Confirm := 0;
        END_IF;
    END_IF;
    IF bM123Edge AND NOT M122 AND NOT Busy AND Y0 AND X0 AND
       NOT X8 AND NOT X9 AND NOT XA AND NOT XB AND
       NOT XC AND NOT XD AND NOT XE AND NOT XF AND
       StartupReady AND NOT M1000 AND NOT M105 AND NOT M20 AND NOT M21 AND
       NOT GoHomeBusy AND (SyncState = 50) THEN
        SyncState := 70;
        SyncStep := 0;
    END_IF;

60:
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;
    IF SyncStep = 0 THEN
        AxisIndex := SetHomeAxis;
        IF (AxisIndex < 1) OR (AxisIndex > 4) THEN
            AbsError := 903;
            SyncState := 90;
            SyncStep := 0;
        ELSE
            CfgOfs := (AxisIndex - 1) * 24;
            AbsStation := awCfg[CfgOfs + 1];
            AbsValid := FALSE;
            AbsFresh := FALSE;
            AbsAlarm := FALSE;
            CmdKind := 0;
            ReadReq := TRUE;
            bReadTimerRestart := TRUE;
            SyncStep := 1;
        END_IF;
    ELSIF SyncStep = 1 THEN
        IF Busy THEN
            ReadReq := FALSE;
            SyncStep := 2;
        END_IF;
        IF ReadTimeout THEN
            AbsError := 902;
            SyncState := 90;
            SyncStep := 0;
            ReadReq := FALSE;
        END_IF;
    ELSIF SyncStep = 2 THEN
        IF NOT Busy THEN
            IF AbsValid AND NOT AbsAlarm THEN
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
                bHomeMode := TRUE;
                SyncState := 40;
                SyncStep := 0;
                bSyncTimerRestart := TRUE;
            ELSE
                AbsError := 902;
                CfgOfs := (AxisIndex - 1) * 24;
                awCfg[CfgOfs + 20] := 2;
                awCfg[CfgOfs + 21] := 902;
                bCfgDirty := TRUE;
                DirtyAxis := AxisIndex;
                SyncState := 90;
                SyncStep := 0;
            END_IF;
        END_IF;
        IF ReadTimeout THEN
            AbsError := 902;
            SyncState := 90;
            SyncStep := 0;
            ReadReq := FALSE;
        END_IF;
    END_IF;

70:
    M122 := TRUE;
    M120 := FALSE;
    M121 := FALSE;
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
                ELSIF AxisIndex < 4 THEN
                    AxisIndex := AxisIndex + 1;
                    SyncStep := 1;
                ELSE
                    FOR CfgIdx := 1 TO 4 DO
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
                    FOR iAxis := 1 TO 4 DO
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
    M121 := TRUE;
    M120 := FALSE;
    M122 := FALSE;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;

END_CASE;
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
                    diTmp1 := diCmdValue;
                    diTmp2 := diTmp1 MOD 65536;
                    IF diTmp2 < 0 THEN
                        diTmp2 := diTmp2 + 65536;
                    END_IF;
                    wValLo := DINT_TO_WORD(diTmp2);
                    wValHi := DINT_TO_WORD((diTmp1 - diTmp2) / 65536);
                    Nibble := WORD_TO_INT(SHR(wValHi, 12) AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[0] := 48 + Nibble;
                    ELSE
                        aiHex[0] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(SHR(wValHi, 8) AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[1] := 48 + Nibble;
                    ELSE
                        aiHex[1] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(SHR(wValHi, 4) AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[2] := 48 + Nibble;
                    ELSE
                        aiHex[2] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(wValHi AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[3] := 48 + Nibble;
                    ELSE
                        aiHex[3] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(SHR(wValLo, 12) AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[4] := 48 + Nibble;
                    ELSE
                        aiHex[4] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(SHR(wValLo, 8) AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[5] := 48 + Nibble;
                    ELSE
                        aiHex[5] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(SHR(wValLo, 4) AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[6] := 48 + Nibble;
                    ELSE
                        aiHex[6] := 55 + Nibble;
                    END_IF;
                    Nibble := WORD_TO_INT(wValLo AND H000F);
                    IF Nibble < 10 THEN
                        aiHex[7] := 48 + Nibble;
                    ELSE
                        aiHex[7] := 55 + Nibble;
                    END_IF;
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
                IF CmdKind = 2 THEN
                    ChecksumSum := 0;
                    ChecksumSum := ChecksumSum + WORD_TO_INT(SHR(TxData[0], 8) AND H00FF);
                    FOR jLoop := 1 TO 7 DO
                        ChecksumSum := ChecksumSum + WORD_TO_INT(TxData[jLoop] AND H00FF);
                        ChecksumSum := ChecksumSum + WORD_TO_INT(SHR(TxData[jLoop], 8) AND H00FF);
                    END_FOR;
                    Nibble := ChecksumSum MOD 256;
                    Ch := Nibble / 16;
                    IF Ch < 10 THEN
                        Ch := 48 + Ch;
                    ELSE
                        Ch := 55 + Ch;
                    END_IF;
                    TxData[8] := INT_TO_WORD(Ch);
                    Ch := Nibble MOD 16;
                    IF Ch < 10 THEN
                        Ch := 48 + Ch;
                    ELSE
                        Ch := 55 + Ch;
                    END_IF;
                    TxData[8] := TxData[8] OR INT_TO_WORD(Ch * 256);
                    TxControl[2] := 18;
                ELSE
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
                ELSIF CmdKind = 2 THEN
                    IF Count <> 6 THEN
                        ErrorCode := 8;
                    END_IF;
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

(* ============================ 8. GO HOME (SCARA J4 -> J1) ============================ *)
(* GoHome owns its own CASE and runs only while SyncState = 50 (M120 TRUE, M121/M122 FALSE).      *)
(* It never changes SyncState and never writes M120/M121/M122. Axis order is J4, J3, J2, J1.       *)
(* Per axis: save Cd.3 -> read Md.20 + Pr.12/Pr.13 -> Da.6 := -Md.20 as two 1-word TO (low, high) *)
(* -> Cd.3 := 1 with M11x asserted in state 20 and held through state 30 until the axis starts     *)
(* start signal, unlike the no-motion 9003 path) -> state 30 advances on busy ON or |Md.20| <= 10   *)
(* state 35 waits busy OFF; state 40 verifies |Md.20| <= 10 with BUSY OFF, retrying 40 -> 35 until  *)
(* the 30 s budget expires; only X8..XB, Md.31 bit3 ON, or the deadline faults (error 5).           *)
(* restore Cd.3, stop. Cd.3 only receives the saved word or 1; no current-feed command is used.    *)
(* Md.23/Md.26 are NOT read: their offsets are not verified in repo evidence.                      *)
(* Proven devices only: X8..XB error, XC..XF busy, X10..X13 start is NOT used by GoHome,             *)
(* Md.20 800/900/1000/1100, Md.31 817/917/1017/1117, Pr.12/13 18-20/168-170/318-320/468-470.        *)
(* CHUA XAC MINH: Y4..Y7 are the Robot_SCARA QD75D4 slot-0 per-axis STOP outputs (Y4=J1..Y7=J4).   *)
(* A GX double-coil CheckWarning on Y4..Y7 must be resolved offline before download.               *)

IF bGoHomeTimerRestart THEN
    bGoHomeTimerRun := FALSE;
    bGoHomeTimerRestart := FALSE;
ELSE
    bGoHomeTimerRun := (GoHomeState = 30) OR (GoHomeState = 35) OR (GoHomeState = 40);
END_IF;
GoHomeTimer(IN := bGoHomeTimerRun, PT := T#30s, Q := GoHomeTimerQ);

(* Abort/safety checks act before the CASE, so the stop pulse is asserted in the abort scan. *)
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
        ELSIF (NOT Y0) OR (NOT X0) OR X8 OR X9 OR XA OR XB OR
              XC OR XD OR XE OR XF OR M20 OR M21 OR M1000 OR M105 OR
              (SyncState <> 50) THEN
            GoHomeError := 3;
        ELSE
            GoHomeAxis := 4;
            GoHomeStep := 0;
            GoHomeBusy := TRUE;
            GoHomeState := 10;
        END_IF;
    END_IF;
10:
    (* Save the current Cd.3 first; GoHomeStep = 1 means "Cd.3 saved". *)
    IF GoHomeAxis = 4 THEN
        FROM(TRUE, H0, 1800, 1, wGoPrevCd3);
    ELSIF GoHomeAxis = 3 THEN
        FROM(TRUE, H0, 1700, 1, wGoPrevCd3);
    ELSIF GoHomeAxis = 2 THEN
        FROM(TRUE, H0, 1600, 1, wGoPrevCd3);
    ELSE
        FROM(TRUE, H0, 1500, 1, wGoPrevCd3);
    END_IF;
    IF GoHomeAxis = 4 THEN
        FROM(TRUE, H0, 1100, 1, wLoInt);
        FROM(TRUE, H0, 1101, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 468, 1, wLoInt);
        FROM(TRUE, H0, 469, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 470, 1, wLoInt);
        FROM(TRUE, H0, 471, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
    ELSIF GoHomeAxis = 3 THEN
        FROM(TRUE, H0, 1000, 1, wLoInt);
        FROM(TRUE, H0, 1001, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 318, 1, wLoInt);
        FROM(TRUE, H0, 319, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 320, 1, wLoInt);
        FROM(TRUE, H0, 321, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
    ELSIF GoHomeAxis = 2 THEN
        FROM(TRUE, H0, 900, 1, wLoInt);
        FROM(TRUE, H0, 901, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 168, 1, wLoInt);
        FROM(TRUE, H0, 169, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 170, 1, wLoInt);
        FROM(TRUE, H0, 171, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
    ELSE
        FROM(TRUE, H0, 800, 1, wLoInt);
        FROM(TRUE, H0, 801, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 18, 1, wLoInt);
        FROM(TRUE, H0, 19, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrUpper := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 20, 1, wLoInt);
        FROM(TRUE, H0, 21, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoPrLower := INT_TO_DINT(wHiInt) * 65536 + diLoU;
    END_IF;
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
    ELSE
        IF (diGoNow >= -10) AND (diGoNow <= 10) THEN
            GoHomeStep := 0;
            GoHomeState := 50;
        ELSE
            GoHomeStep := 1;
            GoHomeState := 20;
        END_IF;
    END_IF;
20:
    diGoDelta := -diGoNow;
    IF GoHomeAxis = 4 THEN
        diHiS := diGoDelta / 65536;
        IF (diGoDelta - diHiS * 65536) < 0 THEN
            diHiS := diHiS - 1;
        END_IF;
        wHiInt := DINT_TO_INT(diHiS);
        wLoInt := DINT_TO_INT(diGoDelta - diHiS * 65536);
        TO(TRUE, wLoInt, H0, 20006, 1);
        TO(TRUE, wHiInt, H0, 20007, 1);
        TO(TRUE, 1, H0, 1800, 1);
        M114 := TRUE;
    ELSIF GoHomeAxis = 3 THEN
        diHiS := diGoDelta / 65536;
        IF (diGoDelta - diHiS * 65536) < 0 THEN
            diHiS := diHiS - 1;
        END_IF;
        wHiInt := DINT_TO_INT(diHiS);
        wLoInt := DINT_TO_INT(diGoDelta - diHiS * 65536);
        TO(TRUE, wLoInt, H0, 14006, 1);
        TO(TRUE, wHiInt, H0, 14007, 1);
        TO(TRUE, 1, H0, 1700, 1);
        M113 := TRUE;
    ELSIF GoHomeAxis = 2 THEN
        diHiS := diGoDelta / 65536;
        IF (diGoDelta - diHiS * 65536) < 0 THEN
            diHiS := diHiS - 1;
        END_IF;
        wHiInt := DINT_TO_INT(diHiS);
        wLoInt := DINT_TO_INT(diGoDelta - diHiS * 65536);
        TO(TRUE, wLoInt, H0, 8006, 1);
        TO(TRUE, wHiInt, H0, 8007, 1);
        TO(TRUE, 1, H0, 1600, 1);
        M112 := TRUE;
    ELSE
        diHiS := diGoDelta / 65536;
        IF (diGoDelta - diHiS * 65536) < 0 THEN
            diHiS := diHiS - 1;
        END_IF;
        wHiInt := DINT_TO_INT(diHiS);
        wLoInt := DINT_TO_INT(diGoDelta - diHiS * 65536);
        TO(TRUE, wLoInt, H0, 2006, 1);
        TO(TRUE, wHiInt, H0, 2007, 1);
        TO(TRUE, 1, H0, 1500, 1);
        M111 := TRUE;
    END_IF;
30:
    (* Advance on busy ON or position already at target; position is ground truth (no X1x level). *)
    IF GoHomeAxis = 4 THEN
        M114 := TRUE;
    ELSIF GoHomeAxis = 3 THEN
        M113 := TRUE;
    ELSIF GoHomeAxis = 2 THEN
        M112 := TRUE;
    ELSE
        M111 := TRUE;
    END_IF;
    bGoBusy := FALSE;
    IF GoHomeAxis = 4 THEN
        FROM(TRUE, H0, 1100, 1, wLoInt);
        FROM(TRUE, H0, 1101, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        bGoBusy := XF;
    ELSIF GoHomeAxis = 3 THEN
        FROM(TRUE, H0, 1000, 1, wLoInt);
        FROM(TRUE, H0, 1001, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        bGoBusy := XE;
    ELSIF GoHomeAxis = 2 THEN
        FROM(TRUE, H0, 900, 1, wLoInt);
        FROM(TRUE, H0, 901, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        bGoBusy := XD;
    ELSE
        FROM(TRUE, H0, 800, 1, wLoInt);
        FROM(TRUE, H0, 801, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        bGoBusy := XC;
    END_IF;
    IF GoHomeTimerQ THEN
        GoHomeError := 4;
        GoHomeState := 90;
    ELSIF bGoBusy OR ((diGoNow >= -10) AND (diGoNow <= 10)) THEN
        GoHomeState := 35;
    END_IF;
35:
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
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
    IF GoHomeAxis = 4 THEN
        FROM(TRUE, H0, 1100, 1, wLoInt);
        FROM(TRUE, H0, 1101, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 1117, 1, wGoStatus);
        bGoBusy := XF;
    ELSIF GoHomeAxis = 3 THEN
        FROM(TRUE, H0, 1000, 1, wLoInt);
        FROM(TRUE, H0, 1001, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 1017, 1, wGoStatus);
        bGoBusy := XE;
    ELSIF GoHomeAxis = 2 THEN
        FROM(TRUE, H0, 900, 1, wLoInt);
        FROM(TRUE, H0, 901, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 917, 1, wGoStatus);
        bGoBusy := XD;
    ELSE
        FROM(TRUE, H0, 800, 1, wLoInt);
        FROM(TRUE, H0, 801, 1, wHiInt);
        diLoU := INT_TO_DINT(wLoInt);
        IF wLoInt < 0 THEN
            diLoU := diLoU + 65536;
        END_IF;
        diGoNow := INT_TO_DINT(wHiInt) * 65536 + diLoU;
        FROM(TRUE, H0, 817, 1, wGoStatus);
        bGoBusy := XC;
    END_IF;
    IF X8 OR X9 OR XA OR XB THEN
        GoHomeError := 5;
        GoHomeState := 90;
    ELSIF (wGoStatus AND H0008) <> 0 THEN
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
        IF GoHomeAxis = 4 THEN
            TO(TRUE, wGoPrevCd3, H0, 1800, 1);
        ELSIF GoHomeAxis = 3 THEN
            TO(TRUE, wGoPrevCd3, H0, 1700, 1);
        ELSIF GoHomeAxis = 2 THEN
            TO(TRUE, wGoPrevCd3, H0, 1600, 1);
        ELSE
            TO(TRUE, wGoPrevCd3, H0, 1500, 1);
        END_IF;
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
    (* Exactly one scan of the per-axis STOP output. *)
    IF GoHomeAxis = 4 THEN
        Y7 := TRUE;
    ELSIF GoHomeAxis = 3 THEN
        Y6 := TRUE;
    ELSIF GoHomeAxis = 2 THEN
        Y5 := TRUE;
    ELSE
        Y4 := TRUE;
    END_IF;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
    IF GoHomeStep = 1 THEN
        IF GoHomeAxis = 4 THEN
            TO(TRUE, wGoPrevCd3, H0, 1800, 1);
        ELSIF GoHomeAxis = 3 THEN
            TO(TRUE, wGoPrevCd3, H0, 1700, 1);
        ELSIF GoHomeAxis = 2 THEN
            TO(TRUE, wGoPrevCd3, H0, 1600, 1);
        ELSE
            TO(TRUE, wGoPrevCd3, H0, 1500, 1);
        END_IF;
        GoHomeStep := 0;
    END_IF;
    GoHomeDone := FALSE;
    GoHomeState := 91;
91:
    Y4 := FALSE;
    Y5 := FALSE;
    Y6 := FALSE;
    Y7 := FALSE;
    M111 := FALSE;
    M112 := FALSE;
    M113 := FALSE;
    M114 := FALSE;
    GoHomeBusy := FALSE;
    GoHomeState := 0;
END_CASE;

PrevGoHomeReq := GoHomeReq;
