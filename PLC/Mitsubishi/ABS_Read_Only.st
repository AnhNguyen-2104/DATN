(* ============================================================================================== *)
(* PROGRAM : ABS_Read_Only [PRG] Program [ST] - Robot_SCARA                                      *)
(* TARGET  : Q06UDEHCPU + QD75D4 (U0) + QJ71C24N CH2 (U8)                                        *)
(* PURPOSE : Download-only check that the MR-J4-A absolute encoder value reads correctly on all   *)
(*           four SCARA axes (stations 0..3). Polls command 02 / data No. 91 forever, verifies    *)
(*           each 14-byte reply, and publishes Position1..Position4 with a two-sample confirm.    *)
(* SAFETY  : 02/91 is NOT a passive read. Per Docs/ABS_RS422_TEST_STATION1_20261121.md section 0, *)
(*           the amplifier also sets its internal position-command value from the current         *)
(*           position. Run only with servo OFF, no SON, no motion, machine mechanically isolated, *)
(*           E-stop ready, and power-cycle the drive before enabling SON. Reading again does not   *)
(*           undo that side effect.                                                                *)
(* FORBID  : This POU writes NOTHING to the QD75 and sends NOTHING to the drive except the read   *)
(*           command 02/91. No module write, no parameter write, no start, no output coil, no     *)
(*           one-time latch command. It issues no QD75 buffer write at all.                       *)
(* CH2 OWN : QJ71C24N CH2 (U8) has exactly ONE owner. Remove ABS_Home from the scan program       *)
(*           before adding this POU; never scan two CH2 users together.                          *)
(* FIRST   : First scan only initialises these labels and writes U8\G324 := 1, U8\G325 := HFFFF.  *)
(* WATCH   : Position1..Position4, PositionValid1..PositionValid4, Station, PollCount, State,     *)
(*           ErrorCode, Count, Raw[0..13].                                                        *)
(* GX IMPORT (offline):                                                                           *)
(*   1) Robot_SCARA > POU > Program: ABS_Read_Only, language ST.                                  *)
(*   2) Local Label > Read from CSV File: ABS_Read_Only_labels.csv.                               *)
(*   3) Paste this body; Project > Rebuild All; require Error/Warning/CheckWarning = 0.           *)
(*   4) Add ABS_Read_Only to Scan Program and remove ABS_Home (one CH2 owner).                    *)
(*   5) Download is a separate authorized action; this source is not a license to run.            *)
(* STATES  : 0 idle, 10 validate CH2, 11 wait clear, 12 build/send, 20 TX wait, 30 RX collect,    *)
(*           35 verify, 40 retry prep, 50 EOT send, 60 retry wait, 90 fault/advance station.      *)
(* ERRORS  : 2 CH2 config/station, 3 stale/clear timeout, 4 TX, 5 RX timeout, 6 RX abnormal,      *)
(*           7 overflow, 8 frame, 9 checksum, 10 hex, 11 status, 12 servo alarm, 13 not ready.    *)
(*           Station advances after each success AND after each failure.                          *)
(* ============================================================================================== *)

(* ============================ 0. FIRST SCAN INIT ============================ *)
IF SM402 OR NOT bInit THEN
    StartupReady := FALSE;
    PollTick := FALSE;
    PollCount := 0;
    Station := 0;
    StartEdge := FALSE;
    TxFire := FALSE;
    RxFire := FALSE;
    TimerExpired := FALSE;
    RetryExpired := FALSE;
    State := 0;
    PreviousState := 0;
    Attempt := 0;
    ErrorCode := 0;
    LastError := 0;
    Count := 0;
    Position := 0;
    PositionValid := FALSE;
    ReadSuccess := FALSE;
    Busy := FALSE;
    bStable := FALSE;
    Position1 := 0;
    Position2 := 0;
    Position3 := 0;
    Position4 := 0;
    PositionValid1 := FALSE;
    PositionValid2 := FALSE;
    PositionValid3 := FALSE;
    PositionValid4 := FALSE;
    FOR ByteIndex := 0 TO 3 DO
        diPrev[ByteIndex] := 0;
        bHaveSamp[ByteIndex] := FALSE;
    END_FOR;
    FOR ByteIndex := 0 TO 31 DO
        Raw[ByteIndex] := 0;
    END_FOR;
    U8\G324 := 1;
    U8\G325 := HFFFF;
    bInit := TRUE;
END_IF;

(* ============================ 1. TIMERS ============================ *)
IF PollPeriod <= T#0ms THEN
    PollPeriod := T#500ms;
END_IF;
ReadyTimer(IN := TRUE, PT := T#3500ms, Q := StartupReady);
PollTimer(IN := NOT Busy AND (State = 0) AND StartupReady,
    PT := PollPeriod, Q := PollTick);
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

(* ============================ 2. READ-ONLY FSM (CH2) ============================ *)
StartEdge := PollTick;
TxFire := FALSE;
RxFire := FALSE;
IF StartEdge AND NOT Busy AND NOT StartupReady THEN
    ErrorCode := 13;
END_IF;
IF StartEdge AND NOT Busy AND StartupReady THEN
    PositionValid := FALSE;
    ReadSuccess := FALSE;
    ErrorCode := 0;
    LastError := 0;
    Attempt := 1;
    Count := 0;
    Busy := TRUE;
    State := 10;
    PollCount := PollCount + 1;
END_IF;
CASE State OF
10:
    (* Drain old complete data before receive-clear. This POU is the only CH2 user. *)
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
        IF (Station < 0) OR (Station > 3) THEN
            ErrorCode := 2;
            State := 90;
        ELSE
            Count := 0;
            FOR ByteIndex := 0 TO 31 DO
                Raw[ByteIndex] := 0;
            END_FOR;
            CASE Station OF
            0:
                TxData[0] := H3001;
                TxData[4] := H3130;
            1:
                TxData[0] := H3101;
                TxData[4] := H3230;
            2:
                TxData[0] := H3201;
                TxData[4] := H3330;
            3:
                TxData[0] := H3301;
                TxData[4] := H3430;
            END_CASE;
            TxData[1] := H3230;
            TxData[2] := H3902;
            TxData[3] := H0331;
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
    IF (Raw[0] <> 2) OR (Raw[1] <> (Station + 48)) OR (Raw[Count - 3] <> 3) THEN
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
        bStable := bHaveSamp[Station] AND (Accum = diPrev[Station]);
        diPrev[Station] := Accum;
        bHaveSamp[Station] := TRUE;
        CASE Station OF
        0:
            Position1 := Accum;
            PositionValid1 := bStable;
        1:
            Position2 := Accum;
            PositionValid2 := bStable;
        2:
            Position3 := Accum;
            PositionValid3 := bStable;
        3:
            Position4 := Accum;
            PositionValid4 := bStable;
        END_CASE;
        Position := Accum;
        PositionValid := TRUE;
        ReadSuccess := TRUE;
        Busy := FALSE;
        IF Station >= 3 THEN
            Station := 0;
        ELSE
            Station := Station + 1;
        END_IF;
        State := 0;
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
        (* EOT then wait >=100 ms before retry. Never clear during TX. *)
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
    IF (Station >= 0) AND (Station <= 3) THEN
        bHaveSamp[Station] := FALSE;
        CASE Station OF
        0:
            PositionValid1 := FALSE;
        1:
            PositionValid2 := FALSE;
        2:
            PositionValid3 := FALSE;
        3:
            PositionValid4 := FALSE;
        END_CASE;
    END_IF;
    IF Station >= 3 THEN
        Station := 0;
    ELSE
        Station := Station + 1;
    END_IF;
    State := 0;
END_CASE;

TxControl[0] := 2;
RxControl[0] := 2;
RxControl[3] := 16;
G_OUTPUT(TxFire, H8, TxControl, TxData[0], TxDone);
G_INPUT(RxFire, H8, RxControl, RxData[0], RxDone);
