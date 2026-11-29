(* Conveyor ON/OFF qua inverter CC-Link (lop FR-A8NC), Q06UDEH + QJ61BT11N.
   OFFLINE BENCH ONLY. Mac dinh DISARMED. Khong nap/RUN/force/safety.
   Module start I/O 0100H -> BFM U10\Gxxx. Remote net Ver.1, station 1.
   DUONG RA DUY NHAT: ghi BFM truc tiep
     U10\G352 = RY word 0 (chi bit0 RY0 = chay tien, cac bit khac = 0 moi scan)
     U10\G481 = RWw1 tan so (chi khi UseSetpoint = TRUE)
   RefreshVerified/ConfigVerified/SetpointVerified/UseSetpoint KHONG duoc gan
   trong ST: la co so khoi tao FALSE, sua tu Watch khi commissioning.
   RefreshVerified=FALSE -> khong bao gio dat RY0 (loi 8 khi start).
   GIA DINH: RY0 chay tien, RX0 fwd running, RX2 running, RX7 fault(ABC1),
   RX1A error status, RX1B ready, RWw1 tan so 0.01 Hz.
   Error: 1 disabled, 2 config, 3 station comm, 4 inverter fault,
   5 start feedback timeout, 6 stop feedback timeout, 7 setpoint invalid,
   8 output path not verified. *)

RxW0 := U10\G224;                       (* UNVERIFIED: RX station 1, n0..nF *)
RxW1 := U10\G225;                       (* UNVERIFIED: RX station 1, n10..n1F *)
LinkOk := (U10\G690 = 0);               (* SW0090 line status, 0=normal *)
StationOk := (U10\G680 AND H0001) = 0;  (* SW0080 bit0 = station 1 *)
ModuleComOk := (U10\G668 = 0);          (* SW0068 module <-> CPU comm *)
RunFeedback := (RxW0 AND H0005) = H0005; (* RX0 forward running AND RX2 running *)
FaultInput := ((RxW0 AND H0080) <> 0) OR ((RxW1 AND H0400) <> 0) OR
 ((RxW1 AND H0800) = 0);                (* RX7 ABC1, RX1A error, RX1B ready *)

StartEdge := ConveyorStart AND NOT PrevStart;
PrevStart := ConveyorStart;
StartWait := T#500ms;
StopWait := T#2000ms;
StartTimer(IN := (State = 10) AND NOT RunFeedback, PT := StartWait, Q := StartTimerQ);
StopTimer(IN := (State = 30), PT := StopWait, Q := StopTimerQ);
SetpointValid := UseSetpoint AND SetpointVerified AND (SetpointRaw >= 100)
 AND (SetpointRaw <= 2500);
IF SetpointValid THEN SetpointHz100 := SetpointRaw; ELSE SetpointHz100 := 0; END_IF;

IF ConveyorReset AND NOT Busy AND NOT ConveyorStop THEN
 FaultLatched := FALSE;
 ErrorCode := 0;
 LastError := 0;
 State := 0;
END_IF;

IF NOT ConveyorEnable THEN
 RunRequested := FALSE;
 RunCommand := FALSE;
 Busy := FALSE;
 State := 0;
 ErrorCode := 1;
ELSE
 IF StartEdge AND NOT Busy AND (State = 0) THEN
  IF NOT ConfigVerified THEN ErrorCode := 2;
  ELSIF NOT LinkOk OR NOT StationOk OR NOT ModuleComOk THEN ErrorCode := 3;
  ELSIF FaultInput OR FaultLatched THEN ErrorCode := 4;
  ELSIF NOT RefreshVerified THEN ErrorCode := 8;
  ELSIF UseSetpoint AND NOT SetpointValid THEN ErrorCode := 7;
  ELSE
   ErrorCode := 0;
   LastError := 0;
   Busy := TRUE;
   RunRequested := TRUE;
   State := 10;
  END_IF;
  IF ErrorCode <> 0 THEN
   LastError := ErrorCode;
   FaultLatched := TRUE;
   State := 90;
  END_IF;
 END_IF;
 CASE State OF
 0:
  ErrorCode := 0;
  RunRequested := FALSE;
  RunCommand := FALSE;
 10:
  IF NOT LinkOk OR NOT StationOk THEN
   RunRequested := FALSE;
   RunCommand := FALSE;
   ErrorCode := 3;
   State := 90;
  ELSIF FaultInput THEN
   RunRequested := FALSE;
   RunCommand := FALSE;
   ErrorCode := 4;
   State := 90;
  ELSIF RunFeedback THEN
   State := 20;
  ELSIF StartTimerQ THEN
   RunRequested := FALSE;
   ErrorCode := 5;
   State := 90;
  END_IF;
 20:
  IF ConveyorStop THEN
   RunRequested := FALSE;
   State := 30;
  ELSIF NOT LinkOk OR NOT StationOk THEN
   RunRequested := FALSE;
   ErrorCode := 3;
   State := 90;
  ELSIF FaultInput THEN
   RunRequested := FALSE;
   ErrorCode := 4;
   State := 90;
  END_IF;
 30:
  RunCommand := FALSE;
  IF NOT RunFeedback THEN
   Busy := FALSE;
   State := 0;
  ELSIF StopTimerQ THEN
   ErrorCode := 6;
   FaultLatched := TRUE;
   State := 90;
  END_IF;
 90:
  RunRequested := FALSE;
  RunCommand := FALSE;
  Busy := FALSE;
  LastError := ErrorCode;
  FaultLatched := TRUE;
  IF NOT ConveyorStop AND ConveyorReset THEN State := 0; END_IF;
 END_CASE;
 RunCommand := RunRequested AND NOT ConveyorStop AND LinkOk AND StationOk
  AND ModuleComOk AND NOT FaultInput AND (State <> 30) AND (State <> 90);
END_IF;

RwOutWord := 0;
IF RunCommand AND RefreshVerified THEN RwOutWord := H0001; END_IF;
U10\G352 := RwOutWord;
IF UseSetpoint THEN
 U10\G480 := 0;
 U10\G481 := SetpointHz100;
END_IF;
