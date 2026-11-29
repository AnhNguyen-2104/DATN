(***************************************************************************************************)
(* PROGRAM : Tracking (ST) - DATN_LINE / Robot_GANTRY                                              *)
(* VERSION : 5.0 - OFFLINE REWRITE CANDIDATE (CHUA COMPILE TRUC TIEP TREN GX WORKS2, CHUA DOWNLOAD) *)
(* TARGET  : Mitsubishi Q06UDEH CPU + QD75D4 Positioning Module (Slot 0, I/O H0)                   *)
(* CONTRACT: TwinCAT 3 (Master) <--> Q06UDEH (Slave) qua MC Protocol Port 5010                      *)
(*                                                                                                 *)
(* ARCHITECTURE RULES:                                                                             *)
(* 1. Single-Writer Coils: Moi ngo ra vat ly va bit duoc gan dung 1 lan duy nhat o Muc 7.         *)
(* 2. Motion Delegation: MAIN so huu Y10..Y12. Tracking chi yeu cau Truc 1 qua bit trung gian M110.*)
(* 3. Valve Output: Y25 duoc cau hinh cho van keo theo specs; can verify dau day thuc te o PLC.   *)
(* 4. Local Labels: Su dung cac nhan da co trong stream 19; khong yeu cau khai bao them bien moi.  *)
(* 5. Deterministic Handshake: Canh len M1000 -> Busy M102 -> Ack M1001 / InPos M103.              *)
(* 6. Programmatic Reset: M105 la lenh reset phan mem, KHONG phai E-Stop an toan phan cung.       *)
(***************************************************************************************************)

(* =============================================================================================== *)
(* 1. KHOI TAO NOI BO (FIRST SCAN / COLD INITIALIZATION)                                           *)
(* =============================================================================================== *)
IF SM402 OR NOT bInit THEN
    iState := 0;
    dErrCode := 0;
    dTarget_X_Sync := 0;
    bReq_Start_Y10 := FALSE;
    bMCode_Handled := FALSE;
    Valve_Internal := FALSE;
    bM100_Old := M1000;                 (* Dong bo co canh len, tranh tu kich khi bat nguon *)
    bInit := TRUE;
END_IF;

bQd75Ready := X0;                       (* Giam sat tin hieu Module Ready tu QD75 *)

(* =============================================================================================== *)
(* 2. RESET PHAN MEM / HUY CHU TRINH (CYCLE RESET / ABORT - M105)                                  *)
(* GHI CHU: M105 la reset phan mem, KHONG thay the mach nut dung khan cap E-Stop phan cung.       *)
(* =============================================================================================== *)
IF M105 THEN
    iState := 0;
    dErrCode := 0;
    dTarget_X_Sync := 0;
    bReq_Start_Y10 := FALSE;
    bMCode_Handled := FALSE;
    Valve_Internal := FALSE;
    bM100_Old := M1000;
    
    (* Xoa loi phan cung QD75 neu co truc dang bao dong (Cd.5 = 1) *)
    IF X8 OR X9 OR XA THEN
        TO(TRUE, 1, H0, 1502, 1);       (* Cd.5 Truc 1 : Reset loi *)
        TO(TRUE, 1, H0, 1602, 1);       (* Cd.5 Truc 2 : Reset loi *)
        TO(TRUE, 1, H0, 1702, 1);       (* Cd.5 Truc 3 : Reset loi *)
    END_IF;
END_IF;

(* =============================================================================================== *)
(* 3. DOC MA LOI MODULE QD75 (Md.23 AXIS ERROR CODES - DOC TRUC TIEP VAO D122, D124, D126)          *)
(* =============================================================================================== *)
FROM(TRUE, H0, 806,  1, D122);          (* D122 : Ma loi Truc 1 (Md.23) cho Master doc qua MC Protocol *)
FROM(TRUE, H0, 906,  1, D124);          (* D124 : Ma loi Truc 2 (Md.23) cho Master doc qua MC Protocol *)
FROM(TRUE, H0, 1006, 1, D126);          (* D126 : Ma loi Truc 3 (Md.23) cho Master doc qua MC Protocol *)

wAxis1_Err := D122;                     (* Dong bo nhan noi bo de quan sat tren GX Works2 Watch *)
wAxis2_Err := D124;
wAxis3_Err := D126;

(* =============================================================================================== *)
(* 4. MAY TRANG THAI FSM DIEU KHIEN CHU TRINH DINH KEO (FINITE STATE MACHINE)                       *)
(* =============================================================================================== *)
CASE iState OF

    0: (* IDLE - CHO LENH CHAY DINH TU MASTER *)
        bReq_Start_Y10 := FALSE;

        IF M1000 AND NOT bM100_Old THEN
            (* Kiem tra dieu kien an toan truoc khi chap nhan chu trinh *)
            IF X0 AND NOT XC AND NOT XD AND NOT XE AND NOT X8 AND NOT X9 AND NOT XA AND NOT M105 THEN
                iState := 10;
                dErrCode := 0;
            ELSE
                dErrCode := 901;        (* Loi 901: QD75 chua san sang, truc ban, co loi hoac dang Reset *)
            END_IF;
        END_IF;

    10: (* PRE-CHECK & NAP DU LIEU DIEM VAO BUFFER QD75 *)
        (* Chan ngay tu cua vao: neu mat X0 hoac co loi truc X8..XA hoac M105 thi khong nap buffer *)
        IF (NOT X0) OR X8 OR X9 OR XA OR M105 THEN
            dErrCode := 901;
            iState := 0;
        ELSE
            (* 10.1 Doc hop dong du lieu tu cac thanh ghi D (TwinCAT ghi truoc khi bat M1000) *)
            DMOV(TRUE, D100, Target_X);
            DMOV(TRUE, D102, Target_Y);
            DMOV(TRUE, D104, Target_Z_Down);
            DMOV(TRUE, D106, Speed_Approach);
            DMOV(TRUE, D108, Speed_Sync);
            DMOV(TRUE, D110, DeltaX_Sync);
            DMOV(TRUE, D112, Target_Z_Safe);
            MOV(TRUE, D114, Vertex_Index);

            (* 10.2 Kiem tra gioi han doc lap truoc khi cong de chong tran so DINT (DINT overflow guard) *)
            (* Cho phep DeltaX_Sync = 0 cho truong hop manual / test dung yen; chan van toc <= 0 hoac > 1000mm/s *)
            IF (Target_X < 0) OR (Target_X > 1800000)
               OR (DeltaX_Sync < 0) OR (DeltaX_Sync > 1800000)
               OR (Speed_Approach <= 0) OR (Speed_Approach > 6000000)
               OR (Speed_Sync <= 0) OR (Speed_Sync > 6000000)
               OR (Vertex_Index < 1) OR (Vertex_Index > 4) THEN
                dErrCode := 501;        (* Loi 501: X/DeltaX ngoai bien, toc do <= 0 hoac > 1000mm/s, hoac dinh ngoai 1..4 *)
                iState := 0;
            ELSIF (Target_Y < 0) OR (Target_Y > 1700000) THEN
                dErrCode := 502;        (* Loi 502: Toa do Y vuot gioi han 0..170mm *)
                iState := 0;
            ELSIF (Target_Z_Down < 0) OR (Target_Z_Down > 520000)
               OR (Target_Z_Safe < 0) OR (Target_Z_Safe > 520000)
               OR (Target_Z_Down < Target_Z_Safe) THEN
                dErrCode := 503;        (* Loi 503: Cao do Z khong hop le hoac Z_Down < Z_Safe *)
                iState := 0;
            ELSE
                (* Tinh toa do X ket thuc doan truot dong toc (an toan sau khi da xac thuc Target_X va DeltaX) *)
                dTarget_X_Sync := Target_X + DeltaX_Sync;

                IF (dTarget_X_Sync < 0) OR (dTarget_X_Sync > 1800000) THEN
                    dErrCode := 501;    (* Loi 501: Diem cuoi trượt vuot qua hanh trinh 180mm *)
                    iState := 0;
                ELSE
                    (* ---------------- POINT 1: BAY NOI SUY TIEP CAN DINH (1503H) ---------------- *)
                    TO(TRUE, 16#1503, H0, 2000, 1);     (* Dinh danh: Noi suy thang 3 truc ABS + Chay lien tuc *)
                    TO(TRUE, 0, H0, 2001, 1);           (* M-Code = 0 *)
                    DTO(TRUE, 0, H0, 2002, 1);          (* Dwell Time = 0 ms *)
                    DTO(TRUE, Speed_Approach, H0, 2004, 1); (* Toc do bay tiep can *)
                    DTO(TRUE, Target_X, H0, 2006, 1);   (* Toa do dich X don dau *)
                    DTO(TRUE, Target_Y, H0, 8006, 1);   (* Toa do dich Y *)
                    DTO(TRUE, Target_Z_Down, H0, 14006, 1); (* Cao do ha kim xa keo *)

                    (* ------------ POINT 2: TRUOT DONG TOC BANG TAI + XA KEO 30MS (1503H) -------- *)
                    TO(TRUE, 16#1503, H0, 2010, 1);     (* Dinh danh: Noi suy thang 3 truc ABS + Chay lien tuc *)
                    TO(TRUE, 1, H0, 2011, 1);           (* M-Code = 1 -> Kich hoat co X4 khi vao Point 2 *)
                    DTO(TRUE, 0, H0, 2012, 1);          (* Dwell Time = 0 ms *)
                    DTO(TRUE, Speed_Sync, H0, 2014, 1); (* Toc do dong toc bang tai *)
                    DTO(TRUE, dTarget_X_Sync, H0, 2016, 1); (* Toa do X ket thuc truot *)
                    DTO(TRUE, Target_Y, H0, 8016, 1);   (* Toa do Y giu nguyen *)
                    DTO(TRUE, Target_Z_Down, H0, 14016, 1); (* Cao do Z giu nguyen *)

                    (* ---------------- POINT 3: RUT Z VE DO CAO AN TOAN (1500H) ------------------ *)
                    TO(TRUE, 16#1500, H0, 2020, 1);     (* Dinh danh: Noi suy thang 3 truc ABS + Dung hoan tat *)
                    TO(TRUE, 0, H0, 2021, 1);           (* M-Code = 0 *)
                    DTO(TRUE, 0, H0, 2022, 1);          (* Dwell Time = 0 ms *)
                    DTO(TRUE, Speed_Approach, H0, 2024, 1); (* Toc do rut kim an toan *)
                    DTO(TRUE, dTarget_X_Sync, H0, 2026, 1); (* X giu nguyen toa do cuoi *)
                    DTO(TRUE, Target_Y, H0, 8026, 1);   (* Y giu nguyen *)
                    DTO(TRUE, Target_Z_Safe, H0, 14026, 1); (* Rut Z ve do cao an toan *)

                    TO(TRUE, 1, H0, 1500, 1);           (* Cd.3 = 1: Bat dau chay tu Point 1 *)
                    iState := 20;
                END_IF;
            END_IF;
        END_IF;

    20: (* YEU CAU PHAT XUNG START TRUC 1 (Y10) QUA M110 *)
        IF (NOT X0) OR X8 OR X9 OR XA OR M105 THEN
            bReq_Start_Y10 := FALSE;
            dErrCode := 901;
            iState := 0;
        ELSE
            bReq_Start_Y10 := TRUE;
            IF X10 THEN                         (* Cho QD75 phan hoi co Start Complete Truc 1 *)
                bReq_Start_Y10 := FALSE;
                iState := 30;
            END_IF;
        END_IF;

    30: (* DANG CHUYEN DONG NOI SUY - BAT M-CODE X4 VA XA KEO 30MS *)
        (* Kiem tra loi tuc thoi trong State 30: ngat van, huy yeu cau start, bao loi va quay ve Idle *)
        IF (NOT X0) OR X8 OR X9 OR XA THEN
            Valve_Internal := FALSE;
            bReq_Start_Y10 := FALSE;
            bMCode_Handled := FALSE;
            dErrCode := 901;
            iState := 0;
        ELSE
            IF X4 AND NOT bMCode_Handled THEN
                bMCode_Handled := TRUE;
                Valve_Internal := TRUE;         (* Chot mo van keo (1 chu ky duy nhat, chong chattering) *)
                TO(TRUE, 1, H0, 1504, 1);       (* Cd.7 = 1: Xoa co M-Code X4 *)
            END_IF;

            IF NOT X4 THEN
                TO(TRUE, 0, H0, 1504, 1);       (* Cd.7 = 0 *)
            END_IF;

            IF X14 AND NOT XC AND NOT XD AND NOT XE THEN
                bMCode_Handled := FALSE;
                Valve_Internal := FALSE;
                iState := 40;
            END_IF;
        END_IF;

    40: (* HOAN THANH DINH - PHAT TIN HIEU ACK *)
        iState := 50;

    50: (* CHO MASTER TWINCAT HA BIT LENH M1000 *)
        IF NOT M1000 THEN
            iState := 0;
        END_IF;

END_CASE;

(* =============================================================================================== *)
(* 5. DINH THI VAN KEO 30MS TOC DO CAO (HIGH-SPEED TIMER CHATTER-FREE LATCH)                       *)
(* =============================================================================================== *)
bValve_Timer_Run := Valve_Internal AND NOT M105;
TIMER_H_M(bValve_Timer_Run, TC0, 3);            (* 3 x 10ms = 30ms *)

IF TS0 THEN
    Valve_Internal := FALSE;                    (* Het 30ms: ngat chot mo van, triet tieu dao dong *)
END_IF;

(* =============================================================================================== *)
(* 6. DAY TRANG THAI VA MA LOI RA THANH GHI D CHO MASTER (MC PROTOCOL PORT 5010)                   *)
(* GHI CHU AN TOAN DATA-WIDTH: iState va dErrCode la INT (16-bit). Dung MOV vao D200/D120 va       *)
(* xoa D201/D121 bang MOV de tranh doc lan word ben canh (tranh loi DMOV tren bien 16-bit).         *)
(* =============================================================================================== *)
MOV(TRUE, iState, D200);                        (* D200 (16-bit INT) : Buoc trang thai FSM (0..50) *)
MOV(TRUE, 0, D201);                             (* D201 : Xoa high-word de master doc 32-bit an toan *)
MOV(TRUE, dErrCode, D120);                      (* D120 (16-bit INT) : Ma loi phan mem *)
MOV(TRUE, 0, D121);                             (* D121 : Xoa high-word de master doc 32-bit an toan *)
DMOV(TRUE, dTarget_X_Sync, D116);               (* D116-D117 (32-bit DINT) : Toa do X ket thuc truot *)

(* =============================================================================================== *)
(* 7. TANG XUAT COIL DUY NHAT (SINGLE-WRITER - MOI COIL GAN DUNG 1 LAN DUY NHAT)                    *)
(* =============================================================================================== *)
M102  := (iState >= 10) AND (iState <= 30) AND NOT M105;   (* Robot_Busy : Ban khi FSM dang chay *)
M103  := (iState = 40) OR (iState = 50);                   (* Robot_In_Position : Da vao vi tri *)
M1001 := (iState = 40) OR (iState = 50);                   (* Ack_Vertex_Done : Xac nhan xong dinh *)
M104  := X8 OR X9 OR XA OR (dErrCode <> 0);                (* Robot_Alarm : Bao loi tong hop *)

(* Lenh dung truc: gan duy nhat 1 lan khi co Reset M105 *)
Y4 := M105;                                     (* Truc 1 Dung *)
Y5 := M105;                                     (* Truc 2 Dung *)
Y6 := M105;                                     (* Truc 3 Dung *)

(* Lenh Start Truc 1: Xuat ra bit trung gian M110 de MAIN ladder kich Y10 *)
M110 := bReq_Start_Y10 AND NOT M105;

(* Ngo ra van keo vat ly Y25: gan duy nhat 1 lan, khoa khi mat Ready, co loi truc hoac Reset *)
Y25 := Valve_Internal AND X0 AND NOT (X8 OR X9 OR XA) AND NOT M105;

(* =============================================================================================== *)
(* 8. LUU LICH SU TIN HIEU DE BAT CANH LEN (RISING EDGE TRACKING)                                  *)
(* =============================================================================================== *)
bM100_Old := M1000;
