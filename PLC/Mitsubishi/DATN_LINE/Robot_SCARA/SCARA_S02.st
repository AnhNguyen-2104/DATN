(**************************************************************************************************)
(* PROGRAM : SCARA_S02.st  |  GX Works2 POU Name (<=8 chars): SCARA_S2                            *)
(* TARGET  : Station-02 SCARA pick-on-fly -> zig-zag tray, Q06UDEH + QD75D4 (OFFLINE, DISARMED)   *)
(* OWNER   : Scara_Robot.  Path: PLC/Mitsubishi/DATN_LINE/Robot_SCARA/.  Single writer: this POU. *)
(* SOURCE  : WPF PickContract.cs (Version 1, 24w), TrayZigZag.cs, Docs/APP_PICK_CONTRACT_20261201.*)
(* SAFETY  : OFFLINE + DISARMED. No Download/RUN/STOP/force/servo. No QD75 buffer/TO write.        *)
(*           PLC computes IK (WPF doc §1); staging gated by MathVerified gate (default 0 -> 1016). *)
(*           Y30 OFF unless M512(RuntimeApproved) AND M513(ArmMotion) AND NOT M514(DryRun) AND    *)
(*           biSafetyReady AND NOT M504(Abort). No vacuum sensor -> NEVER claim pick_success; 82.   *)
(* INPUT   : aiFrame  D4000..D4023 (24w, WPF single writer; checksum 0..22, Flags|Ver, Seq>0).    *)
(*           HostNowMs D4024..D4025 (optional u32; used only when ClockDomainVerified iiClockVer=1).*)
(*           aiCfgBlk D4040..D4117 (78w, double-read + ver=1/magic H5A02/checksum/epoch).          *)
(*           Encoder bridge D4120..D4125 (count, seq, epoch, flags, age) - BLOCKING GAP.          *)
(*           Interlock: ABS_Home M120..M122 (standalone Robot_SCARA CPU), QD75 X0/X8..XB/XC..XF.  *)
(* OUTPUT  : Status D4030..D4036, Stage D4200..D4223 (phase 1a/1b/2/3a/3b), M500..M511, Y30.      *)
(* M-BITS  : M500 Ready(O), M501 Start(I), M502 PoseAck(O), M503 CycleDone(O), M504 Abort(I),     *)
(*           M505 Fault(O), M506 Reset(I), M507 VacCmdEcho(O), M508 VacFb(I,opt),                 *)
(*           M509 AdapterPhaseDone(I,edge), M510 TrayReset(I,edge), M511 MathVerified(O),         *)
(*           M512 RuntimeApproved(I), M513 ArmMotion(I), M514 DryRun(I), M515 SafetyPerm(I),      *)
(*           M516 MathApproved(I, commissioning; 0 -> 1016).                                      *)
(* STATES  : 0 IDLE, 10 WAIT_POSE, 20 PLAN, 30 MOVE(ph1), 32 DESCEND(ph2), 40 ARRIVE, 50 VACUUM,  *)
(*           60 LIFT(ph3), 72 TRAVERSE(ph4), 74 PLACE_DESCEND(ph5), 82 PLACE_PLANNED,             *)
(*           90 RECOVERY, 99 FAULT.                                                               *)
(* ERRORS  : 1001 uncalibrated, 1002 frame/stale/seq/epoch, 1003 encoder, 1004 reach/IK,          *)
(*           1005 joint limit, 1006 QD75, 1007 timeout, 1008 vacuum fb, 1009 tray,                *)
(*           1010 not approved/safety, 1011 stage disabled, 1012 config/epoch, 1013 cycle time,   *)
(*           1014 axis speed, 1015 abort, 1016 math not verified.                                 *)
(* UNITS   : angle 0.00001 deg; length 0.1 um; mmPerCount config unit = 1e-6 mm/count (nm/count). *)
(*           D4036 epoch = iiPlcEpoch; WPF reads D4036 then sets config epoch and frame epoch.     *)
(* HOME    : J1=J2=J3=0 deg, J4=0 mm, linkage NOT straight (owner 2026-12-02). No 45 deg value.   *)
(* SLOTS   : aiSlotBits = 69 words x 15 bits = 1035 bits -> enforces ALL 1024 tray slots without   *)
(*           bitwise AND/OR and without the -32768 sign hazard. aiDoneKey[0..31] only remembers    *)
(*           the last 32 TrackKeys (ring), so it is a short duplicate window, not the slot truth.  *)
(**************************************************************************************************)

(* --- 0. FIRST SCAN --- *)
IF SM402 OR NOT biInit THEN
    iiState := 0; iiError := 0; diAckSeq := 0; diDoneSeq := 0; diSlotDone := 0;
    iiPlcEpoch := 1; diPrevSeq := 0; iiDonePos := 0;
    iiStateTicks := 0; iiVacTicks := 0; iiEncIdleTicks := 0; diPrevEncSeq := 0;
    diStageSeq := 0; iiStagePhase := 0; diStageSlot := 0;
    diEncPrev := 0; diEncNow := 0; diEncCapture := 0; diEncDelta := 0;
    diStageJ1 := 0; diStageJ2 := 0; diStageJ3 := 0; diStageJ4 := 0; diStagePredX := 0;
    biPrevStart := FALSE; biPrevReset := FALSE; biPrevAbort := FALSE;
    biPrevTrayReset := FALSE; biPrevInPos := FALSE;
    biVacCmd := FALSE; biVacAllow := FALSE; biFault := FALSE;
    biConfigValid := FALSE; biFrameValid := FALSE; biTrayResetFlag := FALSE;
    biFrameGood := FALSE; biFresh := FALSE; biLive := FALSE;
    riFkX := 0.0; riFkY := 0.0;
    FOR iiLoop := 0 TO 68 DO aiSlotBits[iiLoop] := 0; END_FOR;
    FOR iiLoop := 0 TO 31 DO aiDoneKey[iiLoop] := 0; END_FOR;
    aiBitMask[0] := 1; aiBitMask[1] := 2; aiBitMask[2] := 4; aiBitMask[3] := 8;
    aiBitMask[4] := 16; aiBitMask[5] := 32; aiBitMask[6] := 64; aiBitMask[7] := 128;
    aiBitMask[8] := 256; aiBitMask[9] := 512; aiBitMask[10] := 1024; aiBitMask[11] := 2048;
    aiBitMask[12] := 4096; aiBitMask[13] := 8192; aiBitMask[14] := 16384;
    FOR iiLoop := 0 TO 23 DO aiFrameA[iiLoop] := 0; aiFrameB[iiLoop] := 0; END_FOR;
    FOR iiLoop := 0 TO 77 DO aiCfgA[iiLoop] := 0; aiCfgB[iiLoop] := 0; END_FOR;
    FOR iiLoop := 0 TO 23 DO aiStage[iiLoop] := 0; END_FOR;
    MOV(TRUE, 0, D4030); MOV(TRUE, 0, D4031); MOV(TRUE, 0, D4032);
    MOV(TRUE, 0, D4033); MOV(TRUE, 0, D4034); MOV(TRUE, 0, D4035);
    MOV(TRUE, iiPlcEpoch, D4036);
    Y30 := FALSE; M500 := FALSE; M502 := FALSE; M503 := FALSE;
    M505 := FALSE; M507 := FALSE; M511 := FALSE;
    biInit := TRUE;
END_IF;

(* --- 1. 100 ms tick --- *)
biExec := TRUE;
tiTick(IN := NOT biTickQ, PT := T#100ms, Q := biTickQ);
IF biTickQ THEN
    IF iiStateTicks < 32000 THEN iiStateTicks := iiStateTicks + 1; END_IF;
    IF iiVacTicks < 32000 THEN iiVacTicks := iiVacTicks + 1; END_IF;
END_IF;

(* --- 2. EDGES --- *)
biStartEdge := M501 AND NOT biPrevStart; biPrevStart := M501;
biAbortEdge := M504 AND NOT biPrevAbort; biPrevAbort := M504;
biResetEdge := M506 AND NOT biPrevReset; biPrevReset := M506;
biInPosEdge := M509 AND NOT biPrevInPos; biPrevInPos := M509;
biTrayResetEdge := M510 AND NOT biPrevTrayReset; biPrevTrayReset := M510;

(* --- 3. INTERLOCK, MATH GATE & VACUUM PERMISSIVE (M512..M516, NEVER WPF config) --- *)
biMathVerified := M516;
biAbsReady := M120; biAbsFault := M121; biAbsBusy := M122;
biQd75Ready := X0;
biAxisErr := X8 OR X9 OR XA OR XB;
biAxisBusy := XC OR XD OR XE OR XF;
biSafetyReady := M515 AND biAbsReady AND NOT biAbsFault AND NOT biAbsBusy
    AND biQd75Ready AND NOT biAxisErr AND NOT biAxisBusy AND NOT M504;
biMotionAllow := M512 AND M513 AND biSafetyReady;
biVacAllow := M512 AND M513 AND NOT M514 AND biSafetyReady;

(* --- 4. TRAY RESET / PLC EPOCH AUTHORITY (M510 edge only while IDLE + SAFE) --- *)
IF biTrayResetEdge AND (iiState = 0) AND biSafetyReady THEN
    FOR iiLoop := 0 TO 68 DO aiSlotBits[iiLoop] := 0; END_FOR;
    FOR iiLoop := 0 TO 31 DO aiDoneKey[iiLoop] := 0; END_FOR;
    diPrevSeq := 0; diAckSeq := 0; diDoneSeq := 0; diSlotDone := 0; iiDonePos := 0;
    biTrayResetFlag := TRUE;
    IF iiPlcEpoch >= 32767 THEN iiPlcEpoch := 1; ELSE iiPlcEpoch := iiPlcEpoch + 1; END_IF;
END_IF;

(* --- 5. DOUBLE-READ CONFIG D4040..D4117 (78 words) --- *)
FOR iiLoop := 0 TO 77 DO aiCfgA[iiLoop] := aiCfgBlk[iiLoop]; END_FOR;
FOR iiLoop := 0 TO 77 DO aiCfgB[iiLoop] := aiCfgBlk[iiLoop]; END_FOR;
biCfgStable := TRUE;
FOR iiLoop := 0 TO 77 DO
    IF aiCfgA[iiLoop] <> aiCfgB[iiLoop] THEN biCfgStable := FALSE; END_IF;
END_FOR;
iiCfgVersion := aiCfgB[0]; iiCfgMagic := aiCfgB[1];
diExpSum := INT_TO_DINT(aiCfgB[2]); IF aiCfgB[2] < 0 THEN diExpSum := diExpSum + 65536; END_IF;
diCfgEpoch := INT_TO_DINT(aiCfgB[3]); IF aiCfgB[3] < 0 THEN diCfgEpoch := diCfgEpoch + 65536; END_IF;
diSum := 0;
FOR iiLoop := 3 TO 77 DO
    diWord := INT_TO_DINT(aiCfgB[iiLoop]); IF aiCfgB[iiLoop] < 0 THEN diWord := diWord + 65536; END_IF;
    diSum := diSum + diWord;
END_FOR;
diSum := diSum MOD 65536;

iiKinCal := aiCfgB[4]; iiElbowSign := aiCfgB[5];
diTmp := INT_TO_DINT(aiCfgB[7]) * 65536 + INT_TO_DINT(aiCfgB[6]); IF aiCfgB[6] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgShoulder := diTmp;
diTmp := INT_TO_DINT(aiCfgB[9]) * 65536 + INT_TO_DINT(aiCfgB[8]); IF aiCfgB[8] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgElbow := diTmp;
diTmp := INT_TO_DINT(aiCfgB[11]) * 65536 + INT_TO_DINT(aiCfgB[10]); IF aiCfgB[10] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgL1 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[13]) * 65536 + INT_TO_DINT(aiCfgB[12]); IF aiCfgB[12] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgL2 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[15]) * 65536 + INT_TO_DINT(aiCfgB[14]); IF aiCfgB[14] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgZero1 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[17]) * 65536 + INT_TO_DINT(aiCfgB[16]); IF aiCfgB[16] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgZero2 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[19]) * 65536 + INT_TO_DINT(aiCfgB[18]); IF aiCfgB[18] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgZero3 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[21]) * 65536 + INT_TO_DINT(aiCfgB[20]); IF aiCfgB[20] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgZero4 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[23]) * 65536 + INT_TO_DINT(aiCfgB[22]); IF aiCfgB[22] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgMMPerCount := diTmp;
iiDir := aiCfgB[24]; iiEncBridgeValid := aiCfgB[25];
diEncBridgeEpoch := INT_TO_DINT(aiCfgB[26]); IF aiCfgB[26] < 0 THEN diEncBridgeEpoch := diEncBridgeEpoch + 65536; END_IF;
iiEncBridgeEnable := aiCfgB[27];
diTmp := INT_TO_DINT(aiCfgB[28]); IF aiCfgB[28] < 0 THEN diTmp := diTmp + 65536; END_IF; diEncMaxAge := diTmp;
diTmp := INT_TO_DINT(aiCfgB[29]); IF aiCfgB[29] < 0 THEN diTmp := diTmp + 65536; END_IF; diFrameMaxAge := diTmp;
diTmp := INT_TO_DINT(aiCfgB[30]); IF aiCfgB[30] < 0 THEN diTmp := diTmp + 65536; END_IF; diCaptureToStart := diTmp;
diTmp := INT_TO_DINT(aiCfgB[31]); IF aiCfgB[31] < 0 THEN diTmp := diTmp + 65536; END_IF; diLatencyMax := diTmp;
diTmp := INT_TO_DINT(aiCfgB[33]) * 65536 + INT_TO_DINT(aiCfgB[32]); IF aiCfgB[32] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgBeltSpeed := diTmp;
diTmp := INT_TO_DINT(aiCfgB[35]) * 65536 + INT_TO_DINT(aiCfgB[34]); IF aiCfgB[34] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgReachMin := diTmp;
diTmp := INT_TO_DINT(aiCfgB[37]) * 65536 + INT_TO_DINT(aiCfgB[36]); IF aiCfgB[36] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgReachMax := diTmp;
diTmp := INT_TO_DINT(aiCfgB[39]) * 65536 + INT_TO_DINT(aiCfgB[38]); IF aiCfgB[38] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgSpeed1 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[41]) * 65536 + INT_TO_DINT(aiCfgB[40]); IF aiCfgB[40] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgSpeed2 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[43]) * 65536 + INT_TO_DINT(aiCfgB[42]); IF aiCfgB[42] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgSpeed3 := diTmp;
diTmp := INT_TO_DINT(aiCfgB[45]) * 65536 + INT_TO_DINT(aiCfgB[44]); IF aiCfgB[44] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgSpeed4 := diTmp;
iiTrayRows := aiCfgB[46]; iiTrayCols := aiCfgB[47];
diTmp := INT_TO_DINT(aiCfgB[49]) * 65536 + INT_TO_DINT(aiCfgB[48]); IF aiCfgB[48] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgPitchX := diTmp;
diTmp := INT_TO_DINT(aiCfgB[51]) * 65536 + INT_TO_DINT(aiCfgB[50]); IF aiCfgB[50] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgPitchY := diTmp;
diTmp := INT_TO_DINT(aiCfgB[53]) * 65536 + INT_TO_DINT(aiCfgB[52]); IF aiCfgB[52] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgOriginX := diTmp;
diTmp := INT_TO_DINT(aiCfgB[55]) * 65536 + INT_TO_DINT(aiCfgB[54]); IF aiCfgB[54] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgOriginY := diTmp;
diTmp := INT_TO_DINT(aiCfgB[57]) * 65536 + INT_TO_DINT(aiCfgB[56]); IF aiCfgB[56] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgTrayAngle := diTmp;
iiTrayMode := aiCfgB[58];
diTmp := INT_TO_DINT(aiCfgB[59]); IF aiCfgB[59] < 0 THEN diTmp := diTmp + 65536; END_IF; diVacDwell := diTmp;
iiVacFbEnable := aiCfgB[60];
diTmp := INT_TO_DINT(aiCfgB[61]); IF aiCfgB[61] < 0 THEN diTmp := diTmp + 65536; END_IF; diVacFbTimeout := diTmp;
diTmp := INT_TO_DINT(aiCfgB[63]) * 65536 + INT_TO_DINT(aiCfgB[62]); IF aiCfgB[62] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgPickZ := diTmp;
diTmp := INT_TO_DINT(aiCfgB[65]) * 65536 + INT_TO_DINT(aiCfgB[64]); IF aiCfgB[64] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgLiftZ := diTmp;
diTmp := INT_TO_DINT(aiCfgB[67]) * 65536 + INT_TO_DINT(aiCfgB[66]); IF aiCfgB[66] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgPlaceZ := diTmp;
diTmp := INT_TO_DINT(aiCfgB[69]) * 65536 + INT_TO_DINT(aiCfgB[68]); IF aiCfgB[68] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgJ4Max := diTmp;
diTmp := INT_TO_DINT(aiCfgB[71]) * 65536 + INT_TO_DINT(aiCfgB[70]); IF aiCfgB[70] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgIkTol := diTmp;
diTmp := INT_TO_DINT(aiCfgB[73]) * 65536 + INT_TO_DINT(aiCfgB[72]); IF aiCfgB[72] < 0 THEN diTmp := diTmp + 65536; END_IF; diCfgTrayTol := diTmp;
diTmp := INT_TO_DINT(aiCfgB[74]); IF aiCfgB[74] < 0 THEN diTmp := diTmp + 65536; END_IF; diCycleMs := diTmp;
iiStageEnable := aiCfgB[75]; iiClockVer := aiCfgB[76];

(* --- 6. CONFIG VALIDATION (fail-closed) --- *)
biConfigValid := biCfgStable AND (diSum = diExpSum) AND (iiCfgVersion = 1)
    AND (iiCfgMagic = H5A02) AND (diCfgEpoch = INT_TO_DINT(iiPlcEpoch));
IF iiKinCal <> 1 THEN biConfigValid := FALSE; END_IF;
IF (iiElbowSign <> 1) AND (iiElbowSign <> -1) THEN biConfigValid := FALSE; END_IF;
IF (diCfgShoulder = 0) AND (diCfgElbow = 0) THEN biConfigValid := FALSE; END_IF;
IF (diCfgL1 <= 0) OR (diCfgL2 <= 0) THEN biConfigValid := FALSE; END_IF;
IF diCfgMMPerCount <= 0 THEN biConfigValid := FALSE; END_IF;
IF (iiDir <> 1) AND (iiDir <> -1) THEN biConfigValid := FALSE; END_IF;
IF (iiEncBridgeValid <> 1) OR (iiEncBridgeEnable <> 1) OR (diEncBridgeEpoch <= 0) THEN biConfigValid := FALSE; END_IF;
IF diEncMaxAge <= 0 THEN biConfigValid := FALSE; END_IF;
IF diFrameMaxAge <= 0 THEN biConfigValid := FALSE; END_IF;
IF diLatencyMax <= 0 THEN biConfigValid := FALSE; END_IF;
IF diCaptureToStart > diLatencyMax THEN biConfigValid := FALSE; END_IF;
IF diCfgBeltSpeed < 0 THEN biConfigValid := FALSE; END_IF;
IF (diCfgReachMin < 0) OR (diCfgReachMax <= diCfgReachMin) THEN biConfigValid := FALSE; END_IF;
IF (diCfgSpeed1 <= 0) OR (diCfgSpeed2 <= 0) OR (diCfgSpeed3 <= 0) OR (diCfgSpeed4 <= 0) THEN biConfigValid := FALSE; END_IF;
IF (iiTrayRows < 1) OR (iiTrayRows > 64) OR (iiTrayCols < 1) OR (iiTrayCols > 64) OR (iiTrayRows * iiTrayCols > 1024) THEN biConfigValid := FALSE; END_IF;
IF (diCfgPitchX <= 0) OR (diCfgPitchY <= 0) THEN biConfigValid := FALSE; END_IF;
IF iiTrayMode <> 1 THEN biConfigValid := FALSE; END_IF;
IF diCfgTrayAngle <> 0 THEN biConfigValid := FALSE; END_IF;
IF (diCfgJ4Max <= 0) OR (diCfgJ4Max > 2300000) THEN biConfigValid := FALSE; END_IF;
IF (diCfgPickZ < 0) OR (diCfgPickZ > diCfgJ4Max) THEN biConfigValid := FALSE; END_IF;
IF (diCfgLiftZ < 0) OR (diCfgLiftZ > diCfgJ4Max) THEN biConfigValid := FALSE; END_IF;
IF (diCfgPlaceZ < 0) OR (diCfgPlaceZ > diCfgJ4Max) THEN biConfigValid := FALSE; END_IF;
IF (diCfgIkTol <= 0) OR (diCfgTrayTol <= 0) THEN biConfigValid := FALSE; END_IF;
(* diVacDwell is decoded unsigned (u16) so it can never be negative *)
IF (iiVacFbEnable <> 0) AND (iiVacFbEnable <> 1) THEN biConfigValid := FALSE; END_IF;
IF (iiVacFbEnable = 1) AND (diVacFbTimeout <= 0) THEN biConfigValid := FALSE; END_IF;
IF (iiStageEnable <> 0) AND (iiStageEnable <> 1) THEN biConfigValid := FALSE; END_IF;
IF (iiClockVer <> 0) AND (iiClockVer <> 1) THEN biConfigValid := FALSE; END_IF;
IF aiCfgB[77] <> 0 THEN biConfigValid := FALSE; END_IF;

(* --- 7. ENCODER BRIDGE D4120..D4125 (BLOCKING GAP; never reads Gantry D140) --- *)
DMOV(TRUE, D4120, diEncNow);
MOV(TRUE, D4122, iiEncSeqWord); MOV(TRUE, D4123, iiEncEpochWord);
MOV(TRUE, D4124, iiEncFlags); MOV(TRUE, D4125, iiEncAgeWord);
diEncSeq := INT_TO_DINT(iiEncSeqWord); IF iiEncSeqWord < 0 THEN diEncSeq := diEncSeq + 65536; END_IF;
diEncEpoch := INT_TO_DINT(iiEncEpochWord); IF iiEncEpochWord < 0 THEN diEncEpoch := diEncEpoch + 65536; END_IF;
diEncFlagsU16 := INT_TO_DINT(iiEncFlags); IF iiEncFlags < 0 THEN diEncFlagsU16 := diEncFlagsU16 + 65536; END_IF;
diEncAge := INT_TO_DINT(iiEncAgeWord); IF iiEncAgeWord < 0 THEN diEncAge := diEncAge + 65536; END_IF;
biEncOk := (iiEncBridgeValid = 1) AND (iiEncBridgeEnable = 1) AND ((diEncFlagsU16 MOD 2) = 1)
    AND (((diEncFlagsU16 / 2) MOD 2) = 0) AND (diEncEpoch = diEncBridgeEpoch)
    AND (diEncAge <= diEncMaxAge);
IF biTickQ THEN
    IF (diEncNow = diEncPrev) AND (diEncSeq = diPrevEncSeq) THEN
        IF iiEncIdleTicks < 32000 THEN iiEncIdleTicks := iiEncIdleTicks + 1; END_IF;
    ELSE
        iiEncIdleTicks := 0;
    END_IF;
    diPrevEncSeq := diEncSeq;
    diEncPrev := diEncNow;
END_IF;
(* --- 8. TOP-LEVEL ABORT --- *)
IF biAbortEdge AND (iiState <> 0) AND (iiState <> 90) AND (iiState <> 99) THEN
    iiError := 1015; iiState := 90; iiStateTicks := 0;
END_IF;

(* --- 9. TRIG CONSTANTS --- *)
riDegToRad := 3.141593 / 180.0;
riShoulderDeg := DINT_TO_REAL(diCfgShoulder) * 0.00001;
riElbowDeg := DINT_TO_REAL(diCfgElbow) * 0.00001;
riL1 := DINT_TO_REAL(diCfgL1) / 10000.0;
riL2 := DINT_TO_REAL(diCfgL2) / 10000.0;

(* --- 10. STATE MACHINE --- *)
CASE iiState OF

0: (* IDLE *)
    iiVacTicks := 0; iiStagePhase := 0; diStageSeq := 0;
    IF biStartEdge THEN
        IF NOT biConfigValid THEN
            IF iiKinCal <> 1 THEN iiError := 1001; ELSE iiError := 1012; END_IF;
            iiState := 90; iiStateTicks := 0;
        ELSIF NOT biSafetyReady THEN
            iiError := 1010; iiState := 90; iiStateTicks := 0;
        ELSE
            iiError := 0; biTrayResetFlag := FALSE; iiState := 10; iiStateTicks := 0;
        END_IF;
    END_IF;

10: (* WAIT_POSE: atomic double-read D4000..D4023; unsigned u16 fields; clock-aware freshness *)
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biSafetyReady THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSE
        FOR iiLoop := 0 TO 23 DO aiFrameA[iiLoop] := aiFrame[iiLoop]; END_FOR;
        FOR iiLoop := 0 TO 23 DO aiFrameB[iiLoop] := aiFrame[iiLoop]; END_FOR;
        MOV(TRUE, D4024, iiHostLoWord); MOV(TRUE, D4025, iiHostHiWord);
        biFrameStable := TRUE;
        FOR iiLoop := 0 TO 23 DO
            IF aiFrameA[iiLoop] <> aiFrameB[iiLoop] THEN biFrameStable := FALSE; END_IF;
        END_FOR;
        diSum := 0;
        FOR iiLoop := 0 TO 22 DO
            diWord := INT_TO_DINT(aiFrameB[iiLoop]); IF aiFrameB[iiLoop] < 0 THEN diWord := diWord + 65536; END_IF;
            diSum := diSum + diWord;
        END_FOR;
        diSum := diSum MOD 65536;
        diExpSum := INT_TO_DINT(aiFrameB[23]); IF aiFrameB[23] < 0 THEN diExpSum := diExpSum + 65536; END_IF;
        diTmp := INT_TO_DINT(aiFrameB[1]) * 65536 + INT_TO_DINT(aiFrameB[0]); IF aiFrameB[0] < 0 THEN diTmp := diTmp + 65536; END_IF; diPickX := diTmp;
        diTmp := INT_TO_DINT(aiFrameB[3]) * 65536 + INT_TO_DINT(aiFrameB[2]); IF aiFrameB[2] < 0 THEN diTmp := diTmp + 65536; END_IF; diPickY := diTmp;
        diTmp := INT_TO_DINT(aiFrameB[5]) * 65536 + INT_TO_DINT(aiFrameB[4]); IF aiFrameB[4] < 0 THEN diTmp := diTmp + 65536; END_IF; diPickTheta := diTmp;
        diProduct := INT_TO_DINT(aiFrameB[6]); IF aiFrameB[6] < 0 THEN diProduct := diProduct + 65536; END_IF;
        diTmp := INT_TO_DINT(aiFrameB[8]) * 65536 + INT_TO_DINT(aiFrameB[7]); IF aiFrameB[7] < 0 THEN diTmp := diTmp + 65536; END_IF; diTrackKey := diTmp;
        diTmp := INT_TO_DINT(aiFrameB[10]) * 65536 + INT_TO_DINT(aiFrameB[9]); IF aiFrameB[9] < 0 THEN diTmp := diTmp + 65536; END_IF; diEncCapture := diTmp;
        diFlagsU16 := INT_TO_DINT(aiFrameB[11]); IF aiFrameB[11] < 0 THEN diFlagsU16 := diFlagsU16 + 65536; END_IF;
        iiVersion := DINT_TO_INT(diFlagsU16 / 256); iiFlagsLo := DINT_TO_INT(diFlagsU16 MOD 256);
        IF iiVersion = 0 THEN iiVersion := 1; END_IF;
        diFrameSeq := INT_TO_DINT(aiFrameB[12]); IF aiFrameB[12] < 0 THEN diFrameSeq := diFrameSeq + 65536; END_IF;
        diSlotReq := INT_TO_DINT(aiFrameB[13]); IF aiFrameB[13] < 0 THEN diSlotReq := diSlotReq + 65536; END_IF;
        diTmp := INT_TO_DINT(aiFrameB[15]) * 65536 + INT_TO_DINT(aiFrameB[14]); IF aiFrameB[14] < 0 THEN diTmp := diTmp + 65536; END_IF; diPlaceX := diTmp;
        diTmp := INT_TO_DINT(aiFrameB[17]) * 65536 + INT_TO_DINT(aiFrameB[16]); IF aiFrameB[16] < 0 THEN diTmp := diTmp + 65536; END_IF; diPlaceY := diTmp;
        diTmp := INT_TO_DINT(aiFrameB[19]) * 65536 + INT_TO_DINT(aiFrameB[18]); IF aiFrameB[18] < 0 THEN diTmp := diTmp + 65536; END_IF; diPlaceTheta := diTmp;
        diCapLo := INT_TO_DINT(aiFrameB[20]); IF aiFrameB[20] < 0 THEN diCapLo := diCapLo + 65536; END_IF;
        diCapHi := INT_TO_DINT(aiFrameB[21]); IF aiFrameB[21] < 0 THEN diCapHi := diCapHi + 65536; END_IF;
        (* CaptureMs non-zero checked across both u16 words (no DINT bit-31 overflow) *)
        diFrameEpoch := INT_TO_DINT(aiFrameB[22]); IF aiFrameB[22] < 0 THEN diFrameEpoch := diFrameEpoch + 65536; END_IF;
        diHostLo := INT_TO_DINT(iiHostLoWord); IF iiHostLoWord < 0 THEN diHostLo := diHostLo + 65536; END_IF;
        diHostHi := INT_TO_DINT(iiHostHiWord); IF iiHostHiWord < 0 THEN diHostHi := diHostHi + 65536; END_IF;

        (* wrap-aware unsigned 32-bit age = (HostNowMs - CaptureMs) mod 2^32 *)
        diAgeHi := diHostHi - diCapHi;
        diAgeLo := diHostLo - diCapLo;
        IF diAgeLo < 0 THEN diAgeLo := diAgeLo + 65536; diAgeHi := diAgeHi - 1; END_IF;
        IF diAgeHi < 0 THEN diAgeHi := diAgeHi + 65536; END_IF;
        IF diAgeHi = 0 THEN diAge := diAgeLo; ELSE diAge := 2147483647; END_IF;
        IF iiClockVer = 1 THEN
            biFresh := ((diCapLo <> 0) OR (diCapHi <> 0))
                AND (diAgeHi = 0) AND (diAge <= diFrameMaxAge);
        ELSE
            biFresh := (diCapLo <> 0) OR (diCapHi <> 0);
        END_IF;
        biLive := (INT_TO_DINT(iiStateTicks) * 100) < diFrameMaxAge;

        biFrameGood := biFrameStable AND (diSum = diExpSum);
        biFrameValid := biFrameGood AND (iiVersion = 1) AND ((iiFlagsLo MOD 16) = 15)
            AND (diProduct > 0) AND (diFrameSeq > 0) AND (diFrameSeq > diPrevSeq)
            AND (diFrameEpoch = INT_TO_DINT(iiPlcEpoch)) AND biFresh;
        IF biFrameValid THEN
            diPrevSeq := diFrameSeq; diAckSeq := diFrameSeq;
            iiState := 20; iiStateTicks := 0;
        ELSIF biFrameGood THEN
            IF diFrameSeq <= diPrevSeq THEN
                iiError := 1002; iiState := 90; iiStateTicks := 0;
            ELSIF diFrameEpoch <> INT_TO_DINT(iiPlcEpoch) THEN
                iiError := 1002; iiState := 90; iiStateTicks := 0;
            ELSIF NOT biFresh THEN
                iiError := 1002; iiState := 90; iiStateTicks := 0;
            ELSIF NOT biLive THEN
                iiError := 1002; iiState := 90; iiStateTicks := 0;
            END_IF;
        ELSIF NOT biLive THEN
            iiError := 1002; iiState := 90; iiStateTicks := 0;
        END_IF;
    END_IF;

20: (* PLAN: belt prediction + PLC IK (pick & place) + tray validate + limits + speeds; stage phase 1 *)
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF diCycleMs <= 0 THEN
        iiError := 1013; iiState := 90; iiStateTicks := 0;
    ELSIF (NOT biQd75Ready) OR biAxisErr THEN
        iiError := 1006; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biSafetyReady THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biEncOk OR ((diCfgBeltSpeed > 0) AND (INT_TO_DINT(iiEncIdleTicks) * 100 > diEncMaxAge)) THEN
        iiError := 1003; iiState := 90; iiStateTicks := 0;
    ELSE
        diEncDelta := diEncNow - diEncCapture;
        IF (diEncNow < diEncCapture) OR (diEncDelta < 0)
            OR ((diEncNow < 0) AND (diEncCapture >= 0))
            OR ((diEncNow >= 0) AND (diEncCapture < 0)) THEN
            iiError := 1003; iiState := 90; iiStateTicks := 0;
        ELSE
            riMMPerCount := DINT_TO_REAL(diCfgMMPerCount) * 0.000001;
            riPredX := DINT_TO_REAL(diPickX) / 10000.0 + INT_TO_REAL(iiDir) * riMMPerCount * DINT_TO_REAL(diEncDelta);
            riPickY := DINT_TO_REAL(diPickY) / 10000.0;
            riReachMin := DINT_TO_REAL(diCfgReachMin) / 10000.0;
            riReachMax := DINT_TO_REAL(diCfgReachMax) / 10000.0;
            riR2 := riPredX * riPredX + riPickY * riPickY;
            riLsum := riL1 + riL2; riLdif := riL1 - riL2; IF riLdif < 0.0 THEN riLdif := -riLdif; END_IF;
            (* pick pose: radial reach envelope + annulus *)
            IF (riR2 < riReachMin * riReachMin) OR (riR2 > riReachMax * riReachMax)
                OR (riR2 > riLsum * riLsum) OR (riR2 < riLdif * riLdif) THEN
                iiError := 1004; iiState := 90; iiStateTicks := 0;
            ELSE
                (* PLC IK PICK *)
                riIkX := riPredX; riIkY := riPickY;
                riIkR2 := riIkX * riIkX + riIkY * riIkY;
                riIkCos := (riIkR2 - riL1 * riL1 - riL2 * riL2) / (2.0 * riL1 * riL2);
                IF riIkCos > 1.0 THEN riIkCos := 1.0; END_IF;
                IF riIkCos < -1.0 THEN riIkCos := -1.0; END_IF;
                ACOS(biExec, riIkCos, riIkG);
                IF iiElbowSign < 0 THEN riIkG := -riIkG; END_IF;
                COS(biExec, riIkG, riIkCosG); SIN(biExec, riIkG, riIkSinG);
                riIkNum := riL2 * riIkSinG; riIkDen := riL1 + riL2 * riIkCosG;
                IF riIkDen > 0.000001 THEN
                    riIkTmp := riIkNum / riIkDen; ATAN(biExec, riIkTmp, riIkAtan);
                ELSIF riIkNum >= 0.0 THEN
                    riIkAtan := 1.570796;
                ELSE
                    riIkAtan := -1.570796;
                END_IF;
                IF riIkX > 0.0 THEN
                    riIkTmp := riIkY / riIkX; ATAN(biExec, riIkTmp, riIkAtan1);
                ELSIF riIkX < 0.0 THEN
                    riIkTmp := riIkY / riIkX; ATAN(biExec, riIkTmp, riIkAtan1);
                    IF riIkY >= 0.0 THEN riIkAtan1 := riIkAtan1 + 3.141593; ELSE riIkAtan1 := riIkAtan1 - 3.141593; END_IF;
                ELSIF riIkY > 0.0 THEN
                    riIkAtan1 := 1.570796;
                ELSIF riIkY < 0.0 THEN
                    riIkAtan1 := -1.570796;
                ELSE
                    riIkAtan1 := 0.0;
                END_IF;
                diPickJ1Raw := REAL_TO_DINT(riIkAtan1 / riDegToRad * 100000.0);
                diPickJ2Raw := REAL_TO_DINT((-(riIkAtan / riDegToRad) - riShoulderDeg) * 100000.0);
                diPickJ3Raw := REAL_TO_DINT((riIkG / riDegToRad - riElbowDeg) * 100000.0);
                diPickJ1Act := diPickJ1Raw + diCfgZero1;
                diPickJ2Act := diPickJ2Raw + diCfgZero2;
                diPickJ3Act := diPickJ3Raw + diCfgZero3;
                diPickJ4Act := diCfgPickZ + diCfgZero4;
                (* Pick FK roundtrip check *)
                riTh1 := (riShoulderDeg + DINT_TO_REAL(diPickJ2Raw) * 0.00001) * riDegToRad;
                riTh2 := riTh1 + (riElbowDeg + DINT_TO_REAL(diPickJ3Raw) * 0.00001) * riDegToRad;
                riYaw := (DINT_TO_REAL(diPickJ1Raw) * 0.00001) * riDegToRad;
                COS(biExec, riTh1, riCos1); SIN(biExec, riTh1, riSin1);
                COS(biExec, riTh2, riCos2); SIN(biExec, riTh2, riSin2);
                COS(biExec, riYaw, riCosY); SIN(biExec, riYaw, riSinY);
                riPx := riL1 * riCos1 + riL2 * riCos2; riPy := riL1 * riSin1 + riL2 * riSin2;
                riFkX := riCosY * riPx - riSinY * riPy; riFkY := riSinY * riPx + riCosY * riPy;
                riTol := DINT_TO_REAL(diCfgIkTol) / 10000.0;
                riErrX := riFkX - riPredX; IF riErrX < 0.0 THEN riErrX := -riErrX; END_IF;
                riErrY := riFkY - riPickY; IF riErrY < 0.0 THEN riErrY := -riErrY; END_IF;
                IF (riErrX > riTol) OR (riErrY > riTol) THEN
                    iiError := 1004; iiState := 90; iiStateTicks := 0;
                ELSE
                    (* PLC IK PLACE *)
                    riIkX := DINT_TO_REAL(diPlaceX) / 10000.0; riIkY := DINT_TO_REAL(diPlaceY) / 10000.0;
                    riIkR2 := riIkX * riIkX + riIkY * riIkY;
                    (* place pose: radial reach envelope + annulus *)
                    IF (riIkR2 < riReachMin * riReachMin) OR (riIkR2 > riReachMax * riReachMax)
                        OR (riIkR2 > riLsum * riLsum) OR (riIkR2 < riLdif * riLdif) THEN
                        iiError := 1004; iiState := 90; iiStateTicks := 0;
                    ELSE
                        riIkCos := (riIkR2 - riL1 * riL1 - riL2 * riL2) / (2.0 * riL1 * riL2);
                        IF riIkCos > 1.0 THEN riIkCos := 1.0; END_IF;
                        IF riIkCos < -1.0 THEN riIkCos := -1.0; END_IF;
                        ACOS(biExec, riIkCos, riIkG);
                        IF iiElbowSign < 0 THEN riIkG := -riIkG; END_IF;
                        COS(biExec, riIkG, riIkCosG); SIN(biExec, riIkG, riIkSinG);
                        riIkNum := riL2 * riIkSinG; riIkDen := riL1 + riL2 * riIkCosG;
                        IF riIkDen > 0.000001 THEN
                            riIkTmp := riIkNum / riIkDen; ATAN(biExec, riIkTmp, riIkAtan);
                        ELSIF riIkNum >= 0.0 THEN
                            riIkAtan := 1.570796;
                        ELSE
                            riIkAtan := -1.570796;
                        END_IF;
                        IF riIkX > 0.0 THEN
                            riIkTmp := riIkY / riIkX; ATAN(biExec, riIkTmp, riIkAtan1);
                        ELSIF riIkX < 0.0 THEN
                            riIkTmp := riIkY / riIkX; ATAN(biExec, riIkTmp, riIkAtan1);
                            IF riIkY >= 0.0 THEN riIkAtan1 := riIkAtan1 + 3.141593; ELSE riIkAtan1 := riIkAtan1 - 3.141593; END_IF;
                        ELSIF riIkY > 0.0 THEN
                            riIkAtan1 := 1.570796;
                        ELSIF riIkY < 0.0 THEN
                            riIkAtan1 := -1.570796;
                        ELSE
                            riIkAtan1 := 0.0;
                        END_IF;
                        diPlaceJ1Raw := REAL_TO_DINT(riIkAtan1 / riDegToRad * 100000.0);
                        diPlaceJ2Raw := REAL_TO_DINT((-(riIkAtan / riDegToRad) - riShoulderDeg) * 100000.0);
                        diPlaceJ3Raw := REAL_TO_DINT((riIkG / riDegToRad - riElbowDeg) * 100000.0);
                        diPlaceJ1Act := diPlaceJ1Raw + diCfgZero1;
                        diPlaceJ2Act := diPlaceJ2Raw + diCfgZero2;
                        diPlaceJ3Act := diPlaceJ3Raw + diCfgZero3;
                        diPlaceJ4Act := diCfgPlaceZ + diCfgZero4;
                        diLiftJ4Act := diCfgLiftZ + diCfgZero4;

                        (* Place FK roundtrip check against riIkX/riIkY *)
                        riTh1 := (riShoulderDeg + DINT_TO_REAL(diPlaceJ2Raw) * 0.00001) * riDegToRad;
                        riTh2 := riTh1 + (riElbowDeg + DINT_TO_REAL(diPlaceJ3Raw) * 0.00001) * riDegToRad;
                        riYaw := (DINT_TO_REAL(diPlaceJ1Raw) * 0.00001) * riDegToRad;
                        COS(biExec, riTh1, riCos1); SIN(biExec, riTh1, riSin1);
                        COS(biExec, riTh2, riCos2); SIN(biExec, riTh2, riSin2);
                        COS(biExec, riYaw, riCosY); SIN(biExec, riYaw, riSinY);
                        riPx := riL1 * riCos1 + riL2 * riCos2; riPy := riL1 * riSin1 + riL2 * riSin2;
                        riFkX := riCosY * riPx - riSinY * riPy; riFkY := riSinY * riPx + riCosY * riPy;
                        riErrX := riFkX - riIkX; IF riErrX < 0.0 THEN riErrX := -riErrX; END_IF;
                        riErrY := riFkY - riIkY; IF riErrY < 0.0 THEN riErrY := -riErrY; END_IF;
                        IF (riErrX > riTol) OR (riErrY > riTol) THEN
                            iiError := 1004; iiState := 90; iiStateTicks := 0;
                        ELSE
                        (* Joint bounds J1..J3 [0,270 deg], J4 [0,J4Max] *)
                        biJointLimOk := TRUE;
                        IF (diPickJ1Act < 0) OR (diPickJ1Act > 27000000) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPickJ2Act < 0) OR (diPickJ2Act > 27000000) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPickJ3Act < 0) OR (diPickJ3Act > 27000000) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPickJ4Act < 0) OR (diPickJ4Act > diCfgJ4Max) THEN biJointLimOk := FALSE; END_IF;
                        IF (diLiftJ4Act < 0) OR (diLiftJ4Act > diCfgJ4Max) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPlaceJ1Act < 0) OR (diPlaceJ1Act > 27000000) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPlaceJ2Act < 0) OR (diPlaceJ2Act > 27000000) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPlaceJ3Act < 0) OR (diPlaceJ3Act > 27000000) THEN biJointLimOk := FALSE; END_IF;
                        IF (diPlaceJ4Act < 0) OR (diPlaceJ4Act > diCfgJ4Max) THEN biJointLimOk := FALSE; END_IF;
                        IF NOT biJointLimOk THEN
                            iiError := 1005; iiState := 90; iiStateTicks := 0;
                        ELSE
                            (* Tray validate: WPF allocates; PLC checks bounds, serpentine pose, slot/key dup *)
                            biTrayOk := TRUE;
                            IF diSlotReq >= INT_TO_DINT(iiTrayRows * iiTrayCols) THEN biTrayOk := FALSE; END_IF;
                            IF biTrayOk THEN
                                iiRow := DINT_TO_INT(diSlotReq / INT_TO_DINT(iiTrayCols));
                                iiCol := DINT_TO_INT(diSlotReq MOD INT_TO_DINT(iiTrayCols));
                                IF (iiRow MOD 2) = 1 THEN iiCol := (iiTrayCols - 1) - iiCol; END_IF;
                                riLocalX := DINT_TO_REAL(diCfgOriginX) / 10000.0 + INT_TO_REAL(iiCol) * (DINT_TO_REAL(diCfgPitchX) / 10000.0);
                                riLocalY := DINT_TO_REAL(diCfgOriginY) / 10000.0 + INT_TO_REAL(iiRow) * (DINT_TO_REAL(diCfgPitchY) / 10000.0);
                                riPlaceX := DINT_TO_REAL(diPlaceX) / 10000.0; riPlaceY := DINT_TO_REAL(diPlaceY) / 10000.0;
                                riTol := DINT_TO_REAL(diCfgTrayTol) / 10000.0;
                                riErrX := riLocalX - riPlaceX; IF riErrX < 0.0 THEN riErrX := -riErrX; END_IF;
                                riErrY := riLocalY - riPlaceY; IF riErrY < 0.0 THEN riErrY := -riErrY; END_IF;
                                IF (riErrX > riTol) OR (riErrY > riTol) THEN biTrayOk := FALSE; END_IF;
                            END_IF;
                            (* slot duplicate over ALL 1024 slots (aiSlotBits 15 bits/word); track key ring = last 32 *)
                            IF biTrayOk THEN
                                iiSlotWord := DINT_TO_INT(diSlotReq / 15);
                                iiSlotBit := DINT_TO_INT(diSlotReq MOD 15);
                                IF (aiSlotBits[iiSlotWord] / aiBitMask[iiSlotBit]) MOD 2 = 1 THEN biTrayOk := FALSE; END_IF;
                            END_IF;
                            IF biTrayOk AND (diTrackKey <> 0) THEN
                                FOR iiLoop := 0 TO 31 DO
                                    IF aiDoneKey[iiLoop] = diTrackKey THEN biTrayOk := FALSE; END_IF;
                                END_FOR;
                            END_IF;
                            IF NOT biTrayOk THEN
                                iiError := 1009; iiState := 90; iiStateTicks := 0;
                            ELSE
                                (* Per-axis speed caps *)
                                riCycleS := DINT_TO_REAL(diCycleMs) * 0.001;
                                biSpeedOk := TRUE;
                                riCap := DINT_TO_REAL(diCfgSpeed1) * 0.001;
                                riTmp := DINT_TO_REAL(diPickJ1Act) / 100000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riTmp := DINT_TO_REAL(diPlaceJ1Act - diPickJ1Act) / 100000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riCap := DINT_TO_REAL(diCfgSpeed2) * 0.001;
                                riTmp := DINT_TO_REAL(diPickJ2Act) / 100000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riTmp := DINT_TO_REAL(diPlaceJ2Act - diPickJ2Act) / 100000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riCap := DINT_TO_REAL(diCfgSpeed3) * 0.001;
                                riTmp := DINT_TO_REAL(diPickJ3Act) / 100000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riTmp := DINT_TO_REAL(diPlaceJ3Act - diPickJ3Act) / 100000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riCap := DINT_TO_REAL(diCfgSpeed4) * 0.001;
                                riTmp := DINT_TO_REAL(diPickJ4Act) / 10000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riTmp := DINT_TO_REAL(diLiftJ4Act) / 10000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riTmp := DINT_TO_REAL(diLiftJ4Act - diPickJ4Act) / 10000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                riTmp := DINT_TO_REAL(diPlaceJ4Act - diLiftJ4Act) / 10000.0 / riCycleS; IF riTmp < 0.0 THEN riTmp := -riTmp; END_IF; IF riTmp > riCap THEN biSpeedOk := FALSE; END_IF;
                                IF NOT biSpeedOk THEN
                                    iiError := 1014; iiState := 90; iiStateTicks := 0;
                                ELSIF NOT biMathVerified THEN
                                    iiError := 1016; iiState := 90; iiStateTicks := 0;
                                ELSIF iiStageEnable <> 1 THEN
                                    iiError := 1011; iiState := 90; iiStateTicks := 0;
                                ELSIF NOT biMotionAllow THEN
                                    iiError := 1010; iiState := 90; iiStateTicks := 0;
                                ELSE
                                    diStageSeq := diFrameSeq; iiStagePhase := 1; diStageSlot := diSlotReq;
                                    diStageJ1 := diPickJ1Act; diStageJ2 := diPickJ2Act;
                                    diStageJ3 := diPickJ3Act; diStageJ4 := diLiftJ4Act;
                                    diStagePredX := REAL_TO_DINT(riPredX * 10000.0);
                                    iiState := 30; iiStateTicks := 0;
                                END_IF;
                            END_IF;
                        END_IF;
                        END_IF;
                    END_IF;
                END_IF;
            END_IF;
        END_IF;
    END_IF;

30: (* MOVE phase 1: pick XY at lift-Z; wait M509 *)
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSIF biInPosEdge THEN
        iiStagePhase := 2; diStageJ1 := diPickJ1Act; diStageJ2 := diPickJ2Act;
        diStageJ3 := diPickJ3Act; diStageJ4 := diPickJ4Act;
        iiState := 32; iiStateTicks := 0;
    ELSIF INT_TO_DINT(iiStateTicks) * 100 >= 3000 THEN
        iiError := 1007; iiState := 90; iiStateTicks := 0;
    END_IF;

32: (* DESCEND phase 2: pick Z staged in 30; wait M509 *)
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSIF biInPosEdge THEN
        iiState := 40; iiStateTicks := 0;
    ELSIF INT_TO_DINT(iiStateTicks) * 100 >= 3000 THEN
        iiError := 1007; iiState := 90; iiStateTicks := 0;
    END_IF;

40: (* ARRIVE -> VACUUM *)
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSE
        iiVacTicks := 0; iiState := 50; iiStateTicks := 0;
    END_IF;

50: (* VACUUM: Y30 on dwell; optional M508 fb; stage phase 3 (lift) on advance *)
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSE
        biVacCmd := biVacAllow;
        IF INT_TO_DINT(iiVacTicks) * 100 >= diVacDwell THEN
            IF (iiVacFbEnable = 1) AND (NOT M514) THEN
                IF M508 THEN
                    iiStagePhase := 3; diStageJ1 := diPickJ1Act; diStageJ2 := diPickJ2Act;
                    diStageJ3 := diPickJ3Act; diStageJ4 := diLiftJ4Act;
                    iiState := 60; iiStateTicks := 0;
                ELSIF INT_TO_DINT(iiVacTicks) * 100 >= diVacFbTimeout THEN
                    iiError := 1008; iiState := 90; iiStateTicks := 0;
                END_IF;
            ELSE
                iiStagePhase := 3; diStageJ1 := diPickJ1Act; diStageJ2 := diPickJ2Act;
                diStageJ3 := diPickJ3Act; diStageJ4 := diLiftJ4Act;
                iiState := 60; iiStateTicks := 0;
            END_IF;
        END_IF;
    END_IF;

60: (* LIFT phase 3; on M509 stage phase 4 (traverse) -> 72 *)
    biVacCmd := biVacAllow;
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSIF (iiVacFbEnable = 1) AND (NOT M514) AND NOT M508 THEN
        iiError := 1008; iiState := 90; iiStateTicks := 0;
    ELSIF biInPosEdge THEN
        iiStagePhase := 4; diStageJ1 := diPlaceJ1Act; diStageJ2 := diPlaceJ2Act;
        diStageJ3 := diPlaceJ3Act; diStageJ4 := diLiftJ4Act;
        iiState := 72; iiStateTicks := 0;
    ELSIF INT_TO_DINT(iiStateTicks) * 100 >= 3000 THEN
        iiError := 1007; iiState := 90; iiStateTicks := 0;
    END_IF;

72: (* TRAVERSE phase 4; on M509 stage phase 5 (place descend) -> 74 *)
    biVacCmd := biVacAllow;
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSIF (iiVacFbEnable = 1) AND (NOT M514) AND NOT M508 THEN
        iiError := 1008; iiState := 90; iiStateTicks := 0;
    ELSIF biInPosEdge THEN
        iiStagePhase := 5; diStageJ1 := diPlaceJ1Act; diStageJ2 := diPlaceJ2Act;
        diStageJ3 := diPlaceJ3Act; diStageJ4 := diPlaceJ4Act;
        iiState := 74; iiStateTicks := 0;
    ELSIF INT_TO_DINT(iiStateTicks) * 100 >= 5000 THEN
        iiError := 1007; iiState := 90; iiStateTicks := 0;
    END_IF;

74: (* PLACE_DESCEND phase 5; on M509 -> 82 PLACE_PLANNED *)
    biVacCmd := biVacAllow;
    IF NOT biConfigValid THEN
        iiError := 1012; iiState := 90; iiStateTicks := 0;
    ELSIF NOT biMotionAllow THEN
        iiError := 1010; iiState := 90; iiStateTicks := 0;
    ELSIF (iiVacFbEnable = 1) AND (NOT M514) AND NOT M508 THEN
        iiError := 1008; iiState := 90; iiStateTicks := 0;
    ELSIF biInPosEdge THEN
        diDoneSeq := diFrameSeq; diSlotDone := diSlotReq;
        iiSlotWord := DINT_TO_INT(diSlotReq / 15);
        iiSlotBit := DINT_TO_INT(diSlotReq MOD 15);
        IF ((aiSlotBits[iiSlotWord] / aiBitMask[iiSlotBit]) MOD 2) = 0 THEN
            aiSlotBits[iiSlotWord] := aiSlotBits[iiSlotWord] + aiBitMask[iiSlotBit];
        END_IF;
        aiDoneKey[iiDonePos] := diTrackKey;
        iiDonePos := (iiDonePos + 1) MOD 32;
        iiState := 82; iiStateTicks := 0;
    ELSIF INT_TO_DINT(iiStateTicks) * 100 >= 3000 THEN
        iiError := 1007; iiState := 90; iiStateTicks := 0;
    END_IF;

82: (* PLACE_PLANNED: NOT a confirmed pick; Y30 off, clear stage *)
    biVacCmd := FALSE; iiStagePhase := 0; diStageSeq := 0;
    IF NOT M501 AND (iiStateTicks >= 1) THEN
        iiState := 0; iiStateTicks := 0;
    END_IF;

90: (* RECOVERY *)
    biVacCmd := FALSE; iiStagePhase := 0; diStageSeq := 0;
    IF biResetEdge AND biSafetyReady AND biConfigValid THEN
        iiError := 0; iiState := 0; iiStateTicks := 0;
    ELSIF iiStateTicks >= 10 THEN
        iiState := 99; iiStateTicks := 0;
    END_IF;

99: (* FAULT *)
    biVacCmd := FALSE; iiStagePhase := 0; diStageSeq := 0;
    IF biResetEdge AND biSafetyReady AND biConfigValid THEN
        iiError := 0; iiState := 0; iiStateTicks := 0;
    END_IF;

END_CASE;

(* --- 11. STAGE BLOCK D4200..D4223 (phase 1/2/3/4/5 re-staged) --- *)
IF (iiStagePhase >= 1) AND (iiStagePhase <= 5) AND (diStageSeq > 0) THEN
    IF diStageSeq > 32767 THEN aiStage[0] := DINT_TO_INT(diStageSeq - 65536); ELSE aiStage[0] := DINT_TO_INT(diStageSeq); END_IF;
    aiStage[1] := iiStagePhase; aiStage[2] := 1;
    IF diStageSlot > 32767 THEN aiStage[3] := DINT_TO_INT(diStageSlot - 65536); ELSE aiStage[3] := DINT_TO_INT(diStageSlot); END_IF;
    diTmp := diStageJ1 / 65536; diLo := diStageJ1 - diTmp * 65536;
    IF diLo < 0 THEN diTmp := diTmp - 1; diLo := diStageJ1 - diTmp * 65536; END_IF;
    IF diLo >= 32768 THEN diLo := diLo - 65536; END_IF;
    aiStage[4] := DINT_TO_INT(diLo); aiStage[5] := DINT_TO_INT(diTmp);
    diTmp := diStageJ2 / 65536; diLo := diStageJ2 - diTmp * 65536;
    IF diLo < 0 THEN diTmp := diTmp - 1; diLo := diStageJ2 - diTmp * 65536; END_IF;
    IF diLo >= 32768 THEN diLo := diLo - 65536; END_IF;
    aiStage[6] := DINT_TO_INT(diLo); aiStage[7] := DINT_TO_INT(diTmp);
    diTmp := diStageJ3 / 65536; diLo := diStageJ3 - diTmp * 65536;
    IF diLo < 0 THEN diTmp := diTmp - 1; diLo := diStageJ3 - diTmp * 65536; END_IF;
    IF diLo >= 32768 THEN diLo := diLo - 65536; END_IF;
    aiStage[8] := DINT_TO_INT(diLo); aiStage[9] := DINT_TO_INT(diTmp);
    diTmp := diStageJ4 / 65536; diLo := diStageJ4 - diTmp * 65536;
    IF diLo < 0 THEN diTmp := diTmp - 1; diLo := diStageJ4 - diTmp * 65536; END_IF;
    IF diLo >= 32768 THEN diLo := diLo - 65536; END_IF;
    aiStage[10] := DINT_TO_INT(diLo); aiStage[11] := DINT_TO_INT(diTmp);
    diTmp := diStagePredX / 65536; diLo := diStagePredX - diTmp * 65536;
    IF diLo < 0 THEN diTmp := diTmp - 1; diLo := diStagePredX - diTmp * 65536; END_IF;
    IF diLo >= 32768 THEN diLo := diLo - 65536; END_IF;
    aiStage[12] := DINT_TO_INT(diLo); aiStage[13] := DINT_TO_INT(diTmp);
    IF diCycleMs > 32767 THEN aiStage[14] := DINT_TO_INT(diCycleMs - 65536); ELSE aiStage[14] := DINT_TO_INT(diCycleMs); END_IF;
    aiStage[15] := 0; aiStage[16] := 0; aiStage[17] := 0;
    aiStage[18] := 0; aiStage[19] := 0; aiStage[20] := 0; aiStage[21] := 1;
    IF diFrameEpoch > 32767 THEN aiStage[22] := DINT_TO_INT(diFrameEpoch - 65536); ELSE aiStage[22] := DINT_TO_INT(diFrameEpoch); END_IF;
    diSum := 0;
    FOR iiLoop := 0 TO 22 DO
        diWord := INT_TO_DINT(aiStage[iiLoop]); IF aiStage[iiLoop] < 0 THEN diWord := diWord + 65536; END_IF;
        diSum := diSum + diWord;
    END_FOR;
    diSum := diSum MOD 65536;
    IF diSum >= 32768 THEN aiStage[23] := DINT_TO_INT(diSum - 65536); ELSE aiStage[23] := DINT_TO_INT(diSum); END_IF;
ELSE
    FOR iiLoop := 0 TO 23 DO aiStage[iiLoop] := 0; END_FOR;
END_IF;

(* --- 12. SINGLE-WRITER OUTPUTS --- *)
biFault := (iiState = 90) OR (iiState = 99) OR (iiError <> 0);
biOutY30 := biVacCmd AND biVacAllow AND NOT biFault;
Y30 := biOutY30;
M500 := biConfigValid AND biSafetyReady AND (iiState = 0) AND NOT biFault;
M502 := (diAckSeq > 0) AND (iiState >= 20) AND (iiState <= 82);
M503 := (iiState = 82);
M505 := biFault;
M507 := biVacCmd;
M511 := biMathVerified;

MOV(TRUE, iiState, D4030); MOV(TRUE, iiError, D4031);
IF diAckSeq > 32767 THEN iiPack := DINT_TO_INT(diAckSeq - 65536); ELSE iiPack := DINT_TO_INT(diAckSeq); END_IF;
MOV(TRUE, iiPack, D4032);
IF diDoneSeq > 32767 THEN iiPack := DINT_TO_INT(diDoneSeq - 65536); ELSE iiPack := DINT_TO_INT(diDoneSeq); END_IF;
MOV(TRUE, iiPack, D4033);
IF diSlotDone > 32767 THEN iiPack := DINT_TO_INT(diSlotDone - 65536); ELSE iiPack := DINT_TO_INT(diSlotDone); END_IF;
MOV(TRUE, iiPack, D4034);
MOV(TRUE, iiPlcEpoch, D4036);
iiTemp := 0;
IF biConfigValid AND biSafetyReady AND (iiState = 0) AND NOT biFault THEN iiTemp := iiTemp + 1; END_IF;
IF (iiState = 10) OR (iiState = 20) OR (iiState = 30) OR (iiState = 32) OR (iiState = 40) OR (iiState = 50) OR (iiState = 60) OR (iiState = 72) OR (iiState = 74) THEN iiTemp := iiTemp + 2; END_IF;
IF biFault THEN iiTemp := iiTemp + 4; END_IF;
IF biVacCmd THEN iiTemp := iiTemp + 8; END_IF;
IF M512 THEN iiTemp := iiTemp + 16; END_IF;
IF biTrayResetFlag THEN iiTemp := iiTemp + 32; END_IF;
MOV(TRUE, iiTemp, D4035);
