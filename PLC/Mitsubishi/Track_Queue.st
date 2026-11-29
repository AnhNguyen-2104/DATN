(**************************************************************************************************)
(* PROGRAM : Track_Queue (ST) - FIFO N=8 cho job 4 dinh GANTRY (moc offline)                       *)
(* BASE    : D210, stride 8: +0..1 Xc DINT, +2..3 Yc DINT, +4 Theta INT, +5 State, +6..7 Count    *)
(* FLAG-IN : M160..M167 bSlotSet[i] do WPF ghi (1 = mang da dat, khong chup global)               *)
(* PTR     : D274 wHead, D275 wTail, D276 wCount, D277 wOverflowCount, D202 mirror telemetry       *)
(* JOB     : D280..281 Xc, D282..283 Yc, D284 Theta, D285..286 Count, D287 Valid                   *)
(* FLAG    : M141 full, M142 empty, M143 enqueued, M144 job loaded, M146 overflow latch            *)
(* SINGLE-WRITER: chi Track_Queue ghi D210..D287 (tru D146..147) va M141..M144, M146               *)
(**************************************************************************************************)

M143 := FALSE;                           (* xung 1 scan, set lai khi enqueue *)
M144 := FALSE;                           (* xung 1 scan, set lai khi admit *)
M147 := FALSE;                           (* xung 1 scan khi abort job *)

IF SM402 OR NOT bInit THEN
    MOV(TRUE, 0, D274);
    MOV(TRUE, 0, D275);
    MOV(TRUE, 0, D276);
    MOV(TRUE, 0, D277);
    MOV(TRUE, 0, D202);
    MOV(TRUE, 0, D215);                  (* SlotState slot 0 *)
    MOV(TRUE, 0, D223);                  (* SlotState slot 1 *)
    MOV(TRUE, 0, D231);                  (* SlotState slot 2 *)
    MOV(TRUE, 0, D239);                  (* SlotState slot 3 *)
    MOV(TRUE, 0, D247);                  (* SlotState slot 4 *)
    MOV(TRUE, 0, D255);                  (* SlotState slot 5 *)
    MOV(TRUE, 0, D263);                  (* SlotState slot 6 *)
    MOV(TRUE, 0, D271);                  (* SlotState slot 7 *)
    M141 := FALSE;
    M142 := FALSE;
    M143 := FALSE;
    M144 := FALSE;
    M146 := FALSE;
    MOV(TRUE, 0, D288);                  (* ma loi queue gan nhat *)
    (* Phuong an B: 3 mang song song speed/Z theo slot; mac dinh khi chua set *)
    DMOV(TRUE, 3000000, D340); DMOV(TRUE, 3000000, D342); DMOV(TRUE, 3000000, D344); DMOV(TRUE, 3000000, D346);
    DMOV(TRUE, 3000000, D348); DMOV(TRUE, 3000000, D350); DMOV(TRUE, 3000000, D352); DMOV(TRUE, 3000000, D354);
    DMOV(TRUE, 40000, D356); DMOV(TRUE, 40000, D358); DMOV(TRUE, 40000, D360); DMOV(TRUE, 40000, D362);
    DMOV(TRUE, 40000, D364); DMOV(TRUE, 40000, D366); DMOV(TRUE, 40000, D368); DMOV(TRUE, 40000, D370);
    DMOV(TRUE, 0, D372); DMOV(TRUE, 0, D374); DMOV(TRUE, 0, D376); DMOV(TRUE, 0, D378);
    DMOV(TRUE, 0, D380); DMOV(TRUE, 0, D382); DMOV(TRUE, 0, D384); DMOV(TRUE, 0, D386);
    (* Co hop le theo slot do WPF ghi (1 = giu nguyen mang, 0 = chup global) *)
    M160 := FALSE;
    M161 := FALSE;
    M162 := FALSE;
    M163 := FALSE;
    M164 := FALSE;
    M165 := FALSE;
    M166 := FALSE;
    M167 := FALSE;
    iJobInvalidTicks := 0;
    bM1000Q_Old := M1000;
    bInit := TRUE;
END_IF;

IF M105 THEN
    (* Software reset queue: khong tu xoa SlotState theo hop dong *)
    MOV(TRUE, 0, D274);
    MOV(TRUE, 0, D275);
    MOV(TRUE, 0, D276);
    MOV(TRUE, 0, D287);
    M146 := FALSE;
    MOV(TRUE, 0, D288);
    iJobInvalidTicks := 0;
ELSE
    (* ENQUEUE khi canh len M1000 *)
    IF M1000 AND NOT bM1000Q_Old THEN
        IF D276 < 8 THEN
            CASE D275 OF
                0: DMOV(TRUE, D100, D210); DMOV(TRUE, D102, D212); MOV(TRUE, D104, D214); MOV(TRUE, 1, D215); DMOV(TRUE, D140, D216);
                1: DMOV(TRUE, D100, D218); DMOV(TRUE, D102, D220); MOV(TRUE, D104, D222); MOV(TRUE, 1, D223); DMOV(TRUE, D140, D224);
                2: DMOV(TRUE, D100, D226); DMOV(TRUE, D102, D228); MOV(TRUE, D104, D230); MOV(TRUE, 1, D231); DMOV(TRUE, D140, D232);
                3: DMOV(TRUE, D100, D234); DMOV(TRUE, D102, D236); MOV(TRUE, D104, D238); MOV(TRUE, 1, D239); DMOV(TRUE, D140, D240);
                4: DMOV(TRUE, D100, D242); DMOV(TRUE, D102, D244); MOV(TRUE, D104, D246); MOV(TRUE, 1, D247); DMOV(TRUE, D140, D248);
                5: DMOV(TRUE, D100, D250); DMOV(TRUE, D102, D252); MOV(TRUE, D104, D254); MOV(TRUE, 1, D255); DMOV(TRUE, D140, D256);
                6: DMOV(TRUE, D100, D258); DMOV(TRUE, D102, D260); MOV(TRUE, D104, D262); MOV(TRUE, 1, D263); DMOV(TRUE, D140, D264);
                7: DMOV(TRUE, D100, D266); DMOV(TRUE, D102, D268); MOV(TRUE, D104, D270); MOV(TRUE, 1, D271); DMOV(TRUE, D140, D272);
            END_CASE;

            (* Slot da dat rieng (co M160+wTail = 1) thi KHONG chup global *)
            CASE D275 OF
                0: bSlotHasOwn := M160;
                1: bSlotHasOwn := M161;
                2: bSlotHasOwn := M162;
                3: bSlotHasOwn := M163;
                4: bSlotHasOwn := M164;
                5: bSlotHasOwn := M165;
                6: bSlotHasOwn := M166;
                7: bSlotHasOwn := M167;
            END_CASE;
            IF NOT bSlotHasOwn THEN
                CASE D275 OF
                    0: DMOV(TRUE, D106, D340); DMOV(TRUE, D108, D356); DMOV(TRUE, D110, D372);
                    1: DMOV(TRUE, D106, D342); DMOV(TRUE, D108, D358); DMOV(TRUE, D110, D374);
                    2: DMOV(TRUE, D106, D344); DMOV(TRUE, D108, D360); DMOV(TRUE, D110, D376);
                    3: DMOV(TRUE, D106, D346); DMOV(TRUE, D108, D362); DMOV(TRUE, D110, D378);
                    4: DMOV(TRUE, D106, D348); DMOV(TRUE, D108, D364); DMOV(TRUE, D110, D380);
                    5: DMOV(TRUE, D106, D350); DMOV(TRUE, D108, D366); DMOV(TRUE, D110, D382);
                    6: DMOV(TRUE, D106, D352); DMOV(TRUE, D108, D368); DMOV(TRUE, D110, D384);
                    7: DMOV(TRUE, D106, D354); DMOV(TRUE, D108, D370); DMOV(TRUE, D110, D386);
                END_CASE;
            END_IF;
            IF D275 < 7 THEN
                ADD(TRUE, D275, 1, D275);
            ELSE
                MOV(TRUE, 0, D275);
            END_IF;
            ADD(TRUE, D276, 1, D276);
            M143 := TRUE;
        ELSE
            (* Day: dem overflow, latch M146, khong ghi de slot *)
            ADD(TRUE, D277, 1, D277);
            M146 := TRUE;
        END_IF;
    END_IF;

    (* ADMIT khi co job va job hien tai da giai phong *)
    IF (D276 > 0) AND (D287 = 0) THEN
        CASE D274 OF
            0: DMOV(TRUE, D210, D280); DMOV(TRUE, D212, D282); MOV(TRUE, D214, D284); DMOV(TRUE, D216, D285); MOV(TRUE, 2, D215);
            1: DMOV(TRUE, D218, D280); DMOV(TRUE, D220, D282); MOV(TRUE, D222, D284); DMOV(TRUE, D224, D285); MOV(TRUE, 2, D223);
            2: DMOV(TRUE, D226, D280); DMOV(TRUE, D228, D282); MOV(TRUE, D230, D284); DMOV(TRUE, D232, D285); MOV(TRUE, 2, D231);
            3: DMOV(TRUE, D234, D280); DMOV(TRUE, D236, D282); MOV(TRUE, D238, D284); DMOV(TRUE, D240, D285); MOV(TRUE, 2, D239);
            4: DMOV(TRUE, D242, D280); DMOV(TRUE, D244, D282); MOV(TRUE, D246, D284); DMOV(TRUE, D248, D285); MOV(TRUE, 2, D247);
            5: DMOV(TRUE, D250, D280); DMOV(TRUE, D252, D282); MOV(TRUE, D254, D284); DMOV(TRUE, D256, D285); MOV(TRUE, 2, D255);
            6: DMOV(TRUE, D258, D280); DMOV(TRUE, D260, D282); MOV(TRUE, D262, D284); DMOV(TRUE, D264, D285); MOV(TRUE, 2, D263);
            7: DMOV(TRUE, D266, D280); DMOV(TRUE, D268, D282); MOV(TRUE, D270, D284); DMOV(TRUE, D272, D285); MOV(TRUE, 2, D271);
        END_CASE;
        (* Phuong an B: copy speed/Z cua dung slot dang xu ly vao job D290..D295 *)
        CASE D274 OF
            0: DMOV(TRUE, D340, D290); DMOV(TRUE, D356, D292); DMOV(TRUE, D372, D294);
            1: DMOV(TRUE, D342, D290); DMOV(TRUE, D358, D292); DMOV(TRUE, D374, D294);
            2: DMOV(TRUE, D344, D290); DMOV(TRUE, D360, D292); DMOV(TRUE, D376, D294);
            3: DMOV(TRUE, D346, D290); DMOV(TRUE, D362, D292); DMOV(TRUE, D378, D294);
            4: DMOV(TRUE, D348, D290); DMOV(TRUE, D364, D292); DMOV(TRUE, D380, D294);
            5: DMOV(TRUE, D350, D290); DMOV(TRUE, D366, D292); DMOV(TRUE, D382, D294);
            6: DMOV(TRUE, D352, D290); DMOV(TRUE, D368, D292); DMOV(TRUE, D384, D294);
            7: DMOV(TRUE, D354, D290); DMOV(TRUE, D370, D292); DMOV(TRUE, D386, D294);
        END_CASE;
        MOV(TRUE, 1, D287);
        MOV(TRUE, 0, D288);              (* xoa ma loi khi nhan job moi *)
        M144 := TRUE;
    END_IF;

    (* HOAN TAT job: M148 tu Tracking (1 scan) *)
    IF M148 THEN
        IF D276 > 0 THEN
            CASE D274 OF
                0: MOV(TRUE, 0, D215);
                1: MOV(TRUE, 0, D223);
                2: MOV(TRUE, 0, D231);
                3: MOV(TRUE, 0, D239);
                4: MOV(TRUE, 0, D247);
                5: MOV(TRUE, 0, D255);
                6: MOV(TRUE, 0, D263);
                7: MOV(TRUE, 0, D271);
            END_CASE;
            IF D274 < 7 THEN
                ADD(TRUE, D274, 1, D274);
            ELSE
                MOV(TRUE, 0, D274);
            END_IF;
            SUB(TRUE, D276, 1, D276);
        END_IF;
        MOV(TRUE, 0, D287);
    END_IF;
    (* TIMEOUT JOB: D287=1 nhung M145=0 (pose/geometry khong hop le) qua 2 s -> abort *)
    bJobInvalid := (D287 = 1) AND NOT M145;
    OUTH_T(bJobInvalid, TC4, 10);        (* 100 ms *)
    IF TS4 THEN
        RST(TRUE, TC4);
        iJobInvalidTicks := iJobInvalidTicks + 1;
        IF iJobInvalidTicks >= 20 THEN   (* 2 s *)
            CASE D274 OF
                0: MOV(TRUE, 3, D215);
                1: MOV(TRUE, 3, D223);
                2: MOV(TRUE, 3, D231);
                3: MOV(TRUE, 3, D239);
                4: MOV(TRUE, 3, D247);
                5: MOV(TRUE, 3, D255);
                6: MOV(TRUE, 3, D263);
                7: MOV(TRUE, 3, D271);
            END_CASE;
            IF D274 < 7 THEN
                ADD(TRUE, D274, 1, D274);
            ELSE
                MOV(TRUE, 0, D274);
            END_IF;
            SUB(TRUE, D276, 1, D276);
            MOV(TRUE, 0, D287);
            MOV(TRUE, 507, D288);        (* 507: job pose/geometry khong hop le, timeout *)
            M147 := TRUE;                (* bao WPF: job bi bo *)
            iJobInvalidTicks := 0;
        END_IF;
    END_IF;
    IF NOT bJobInvalid THEN
        iJobInvalidTicks := 0;
    END_IF;
END_IF;

bM1000Q_Old := M1000;

(* Derived + telemetry mirror *)
MOV(TRUE, D276, D202);
M141 := (D276 = 8);
M142 := (D276 = 0);
