(**************************************************************************************************)
(* PROGRAM : Track_Encoder (ST) - QD62D CH1 conveyor encoder                                      *)
(* OWNER   : YA4 count enable, UA\G2 32-bit present value, M120 ready, M121 fault                 *)
(* OUTPUT  : D140-D141 count, D142 speed (0.1 mm/s)                                               *)
(**************************************************************************************************)

DMOV(TRUE, UA\G2, dCountNow);           (* UA\G2/G3 = CH1 present value *)
DMOV(TRUE, dCountNow, D140);            (* mirror for Tracking + vision *)

IF SM402 OR NOT bInit THEN
    dCountPrev := dCountNow;
    bSpeedPrimed := FALSE;
    rSpeedFilt := 0.0;
    rMMPerCount := 0.11911875;           (* 171.531 mm/rev / (360 ppr * 4) *)
    bInit := TRUE;
END_IF;

bQd62Ready := XA0;
YA4 := SM400;                            (* CH1 count enable *)
M120 := XA0;
M121 := XAF OR NOT XA0;

OUTH_T(TRUE, TC1, 10);                   (* 100 ms *)
IF TS1 THEN
    RST(TRUE, TC1);
    IF NOT bQd62Ready THEN
        rSpeedFilt := 0.0;
        dCountPrev := dCountNow;
        bSpeedPrimed := FALSE;
    ELSE
        dCountDelta := dCountNow - dCountPrev;
        dCountPrev := dCountNow;
        rSpeedRaw := DINT_TO_REAL(dCountDelta) * rMMPerCount * 10.0;
        IF rSpeedRaw < 0.0 THEN
            rSpeedRaw := 0.0;
        END_IF;
        IF rSpeedRaw > 300.0 THEN
            rSpeedRaw := 300.0;
        END_IF;
        IF NOT bSpeedPrimed THEN
            rSpeedFilt := rSpeedRaw;
            bSpeedPrimed := TRUE;
        ELSE
            rSpeedFilt := rSpeedFilt + 0.2 * (rSpeedRaw - rSpeedFilt);
        END_IF;
    END_IF;
END_IF;

MOV(TRUE, REAL_TO_INT(rSpeedFilt * 10.0), D142);
