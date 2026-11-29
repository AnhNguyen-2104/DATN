# CC-Link Inverter Conveyor - Thiet ke va Commissioning (2026-11-12)

## 1. Muc tieu

ST dieu khien chay/dung conveyor qua inverter gan card CC-Link (lop FR-A8NC) tren Q06UDEHCPU + QJ61BT11N. Mac dinh DISARMED, khong tu chay, khong tu phuc hoi sau loi/mat comm. File: `PLC/Mitsubishi/Conveyor.st`, `PLC/Mitsubishi/Conveyor_labels.csv`.

## 2. Gia dinh va CHUA XAC MINH

| Muc | Gia dinh | Trang thai |
|---|---|---|
| Mode mang | Remote net Ver.1 | CHUA XAC MINH |
| Module start I/O | `0100` hex -> `Un = 0100h/16 = U10`, BFM `U10\G...` | CHUA XAC MINH |
| Station inverter | Station 1, chiem 1 station | GIA DINH |
| Card | FR-A8NC, `Pr.544 = 0` | GIA DINH |
| Chieu quay | Chi chay tien (RY0); khong dung RY1 | GIA DINH |
| Tan so | RWw1 = 0.01 Hz; khong hieu chuan Hz -> mm/s | CHUA XAC MINH |
| Duong ra | Chi ghi BFM `U10\G352` / `U10\G481` | GIA DINH, phai duyet |
| Refresh | Network parameter KHONG duoc refresh RY word 0 | CHUA XAC MINH |

> `ABS_Home` dùng `U8` cho QJ71C24N CH2 (start XY `0080`); không được nhầm với module CC-Link `U10` ở đây. Xem `Docs/MODULE_ADDRESSING_U8_U10_20261112.md`.

## 3. So do mapping

Module QJ61BT11N (start I/O `0100`H, own I/O `X100..X11F`/`Y100..Y11F`) -> station 1 FR-A8NC.

| Vung | Bit/Word | Dia chi BFM | Su dung trong ST | Ghi chu |
|---|---|---|---|---|
| RX station 1 | RX0..RX1F | `E0H`/`E1H` (224/225) | Doc vao `RxW0`, `RxW1` | Chi doc |
| RY station 1 | RY0..RY1F | `160H`/`161H` (352/353) | Ghi `U10\G352` moi scan | Read/write §3.5 |
| RWw station 1 | RWw0..RWw3 | `1E0H..1E3H` (480..483) | `U10\G481` khi `UseSetpoint` | Ghi |
| RWr station 1 | RWr0..RWr3 | `2E0H..2E3H` (736..739) | Khong dung | Monitor |
| SW0068 | module status | `668H` (1640) | `ModuleComOk`, chi luc start | 0 = module <-> CPU binh thuong |
| SW0080 | other station DL | `680H` (1664) bit0 | `StationOk` | 0 = station 1 binh thuong |
| SW0090 | line status | `690H` (1680) | `LinkOk` | 0 = binh thuong |

Bit tin hieu (FR-A8NC, station 1):

| Tin hieu | Bit | Dung trong ST |
|---|---|---|
| Forward rotation command | RY0 | bit0 cua `RwOutWord` -> `G352` |
| Forward running | RX0 | `RunFeedback` (can ca RX2) |
| Running (RUN) | RX2 | `RunFeedback` (can ca RX0) |
| Reverse running | RX1 | Khong dung; khong bao gio lenh reverse |
| Fault (ABC1) | RX7 | `FaultInput` |
| Error status flag | RX1A | `FaultInput` |
| Remote station ready | RX1B | `FaultInput` (thieu = loi) |
| Set frequency | RWw1 | `SetpointHz100` (chi khi `UseSetpoint`) |
| Output frequency monitor | RWr1 | Khong dung |

`RunFeedback` chi TRUE khi **ca RX0 va RX2 cung bat**. RX1 (reverse running) khong duoc lenh va khong dung lam feedback; inverter chay nguoc se khong xac nhan start va bi timeout -> loi 5.

## 4. Duong ra duy nhat: ghi BFM

Local label khong the la refresh source va Y100..Y11F la own I/O cua chinh module, nen ST chi ghi BFM:

| Thanh phan | Gia tri | Ghi chu |
|---|---|---|
| `U10\G352` | `RwOutWord` moi scan | Chi bit0 (RY0 forward); cac bit khac bi xoa = 0 |
| `U10\G480` | 0 khi `UseSetpoint` | Khong dung monitor code |
| `U10\G481` | `SetpointHz100` khi `UseSetpoint` | 0.01 Hz |
| `U10\G352` khi `RefreshVerified = FALSE` | luon 0 | Khong bao gio dat RY0 |

Dieu kien tich hop bat buoc: network parameter **khong** duoc gan refresh cho vung RY (hoac bo tick refresh RY). Neu co refresh, moi link scan se ghi de gia tri BFM vua ghi va lenh chay co the mat hoac bi thay bang du lieu khac. Chi refresh RX/RWr neu can giam sat (chi doc).

## 5. Trinh tu start/stop

| Buoc | Dieu kien | Hanh dong |
|---|---|---|
| 0 | `ConveyorEnable = FALSE` | `RunCommand = FALSE`, `ErrorCode = 1` |
| Start | Enable + canh len `ConveyorStart` + `ConfigVerified` + `LinkOk`/`StationOk`/`ModuleComOk` + khong fault + `RefreshVerified` + (`UseSetpoint` thi can `SetpointValid`) | State 10 |
| 10 | `RunFeedback` trong 500 ms | State 20; qua han -> 5 |
| 20 | Dang chay | Mat link/station -> 3; fault -> 4 |
| Stop | `ConveyorStop = TRUE` (muc cao, uu tien) | State 30, `RunCommand = FALSE` |
| 30 | `RunFeedback = FALSE` trong 2000 ms | State 0; con feedback sau 2000 ms -> 6 |
| 0 | Sau disarm/re-arm | `ErrorCode := 0`; loi latched van can `ConveyorReset` |
| 90 | Loi latched | Chi thoat bang `ConveyorReset` |

`ModuleComOk` (SW0068) chi doc mot lan tai thoi diem start; trong luc chay chi `LinkOk`/`StationOk`/`FaultInput` duoc kiem tra moi scan.

## 6. Bang ma loi

| Ma | Y nghia | Xu ly |
|---:|---|---|
| 1 | Disabled (`ConveyorEnable = FALSE`) | Khong phat lenh |
| 2 | Config chua duyet / mapping sai | Latched |
| 3 | Link/station communication loi | Latched, bo lenh 1 scan |
| 4 | Inverter fault/khong ro feedback | Latched |
| 5 | Start feedback timeout (500 ms) | Latched |
| 6 | Stop feedback timeout: feedback vẫn TRUE sau 2000 ms từ lúc yêu cầu stop | Latched |
| 7 | Setpoint khong hop le (chi khi `UseSetpoint`) | Latched |
| 8 | Duong ra chua xac minh (`RefreshVerified = FALSE`) | Latched |

## 7. Co commissioning va co runtime

| Nhan | Loai | Mac dinh | Ghi chu |
|---|---|---|---|
| `ConveyorEnable` | Runtime (Watch) | FALSE | Arm/disarm |
| `ConveyorStart`/`ConveyorStop`/`ConveyorReset` | Runtime (Watch) | FALSE | Lenh |
| `RefreshVerified` | Co commissioning | FALSE | TRUE sau khi thay RY0 tac dong that |
| `ConfigVerified` | Co commissioning | FALSE | TRUE sau khi doi chieu mapping |
| `SetpointVerified` | Co commissioning | FALSE | TRUE sau khi xac minh RWw1 |
| `UseSetpoint` | Co commissioning | FALSE | FALSE: inverter tu dung tan so rieng |

Bon co commissioning **khong** duoc gan trong ST va khong duoc ghi de moi scan, nen co the doi tu Watch khi commissioning (khong phai cong tac runtime binh thuong). Sau khi chot, nen sua gia tri mac dinh trong source va build lai.

## 8. Dieu kien tien quyet khi chay that

| Hang muc | Yeu cau |
|---|---|
| Toc do truyen | Master va `Pr.543` trung nhau (0..4) |
| Station number | `Pr.542` = 1..64, lien tiep, khac master |
| Station count | Network parameter khai bao dung 1 station |
| Card | `Pr.544 = 0` neu dung 1 station |
| Che do | `Pr.79`/`Pr.340` cho phep network operation |
| Mat comm | `Pr.500..Pr.502`, `Pr.779` fail-safe; `Pr.502 = 3/4` can dung khan cap ngoai comm |
| Day/termination | Cap CC-Link chuan, terminating resistor hai dau |
| Refresh | KHONG refresh RY word 0 (`Y100..Y11F` la own I/O, khong dung lam refresh) |
| An toan | Interlock E-STOP/MRS ngoai PLC; khong thay safety |

## 9. Thu tu bat buoc khi chay that (chua lam)

1. Kiem tra network parameter: bo tick/khong gan refresh cho RY (va RWw neu co); chi giu refresh RX/RWr neu can.
2. Doc thu `LinkOk`/`StationOk`/`ModuleComOk`, doi chieu `RxW0` voi trang thai inverter that.
3. Dat `ConfigVerified := TRUE` sau khi doi chieu mapping bit/word.
4. Chot `UseSetpoint`: FALSE (inverter tu dung tan so rieng) hoac TRUE kem `SetpointVerified` sau khi xac minh RWw1 va handshake RYD.
5. Dat `RefreshVerified := TRUE` chi sau khi thay `U10\G352` bit0 tac dong dung len inverter.
6. Xac nhan station number/count/baud/termination va `Pr.544`.
7. Rebuild All sach, sau do moi duoc cap phep download. Khong buoc nao o tren da duoc thuc hien.

## 10. Watch list

`ConveyorEnable`, `ConveyorStart`, `ConveyorStop`, `State`, `ErrorCode`, `LastError`, `RunCommand`, `RunRequested`, `RunFeedback`, `FaultInput`, `FaultLatched`, `LinkOk`, `StationOk`, `ModuleComOk`, `RefreshVerified`, `UseSetpoint`, `RxW0`, `RxW1`, `RwOutWord`, `SetpointRaw`, `SetpointHz100`.

## 11. Checklist nhap GX Works2

| Buoc | Noi dung |
|---|---|
| 1 | Tao POU ST `Conveyor` trong project `Robot_SCARA` |
| 2 | Import `Conveyor_labels.csv` (UTF-16LE, tab) |
| 3 | Dan `Conveyor.st` |
| 4 | Kiem tra network parameter khong refresh RY word 0 |
| 5 | Dang ky POU (khong Scan/Initial khi bench) |
| 6 | Rebuild All; xu ly loi neu co |
| 7 | Khong Write to PLC/RUN/force |

## 12. Gioi han

Khong nap PLC, khong RUN/STOP, khong force I/O, khong enable servo, khong sua safety/tham so module. Khong xac minh phan cung, khong do tin hieu that, khong hieu chuan Hz -> mm/s. Khong khang dinh da build native.

## 13. Bang trang thai xac minh

| Noi dung | Trang thai |
|---|---|
| RY0 forward rotation, RX0 forward running, RX2 RUN, RX7 ABC1 | DA KIEM CHUNG (FR-A8NC §6.2.1, §7.1.2) |
| RX1A error status, RX1B remote station ready | DA KIEM CHUNG (FR-A8NC §6.2.1, §7.1.2) |
| RWw1 set frequency 0.01 Hz; RWr1 output frequency | DA KIEM CHUNG (FR-A8NC §7.2.1/§7.2.2) |
| RX/RY 32 diem, RWw/RWr 4 word moi station | DA KIEM CHUNG (QJ61BT11N §3.6.3) |
| BFM RX E0H, RY 160H, RWw 1E0H, RWr 2E0H | DA KIEM CHUNG (QJ61BT11N §3.5, Appendix 2) |
| SW0068 (module <-> CPU), SW0080, SW0090 | DA KIEM CHUNG (QJ61BT11N Appendix 3.2) |
| Module start `0100`H -> `U10\G` | CHUA XAC MINH |
| Station 1, `Pr.544 = 0`, remote net Ver.1 | CHUA XAC MINH |
| Ghi `U10\G352`/`U10\G481` tac dong that len inverter | CHUA XAC MINH |
| Khong co refresh ghi de vung RY | CHUA XAC MINH |
| RYD pulse + RWw1 handshake | CHUA XAC MINH (khong trien khai) |
| Nhập native: ĐÃ LÀM (text + 34 label, đã lưu) | DA LAM |
| Compile native | CHƯA XÁC MINH — POU chưa đăng ký |
| Chay phan cung | CHUA XAC MINH |

Nguon: QJ61BT11N <https://dl.mitsubishielectric.com/dl/fa/document/manual/plc/sh080394e/sh080394es.pdf> §3.4/§3.5/§3.6.3/§7.3, Appendix 2/3.2. FR-A8NC <https://dl.mitsubishielectric.com/dl/fa/document/manual/inv/ib0600501eng/ib0600501engd.pdf> §4.3.1/§4.5/§6.2.1/§7.1/§7.2.

## 14. Trạng thái nhập GX native (2026-11-12)

| Hạng mục | Giá trị | Bằng chứng |
|---|---|---|
| Project native | `PLC/Mitsubishi/DATN_LINE/Robot_SCARA` | GX session |
| POU | `Conveyor [PRG] Program [ST]` | GX session |
| Local label | 34 label import từ `Conveyor_labels.csv` | GX session |
| Body | `Conveyor.st` dạng compact (bỏ comment/dòng trống), 2799 ký tự, kết thúc `U10\G481 := SetpointHz100;` + `END_IF;` | GX session |
| Lưu project | `_hdb` 663040→678400 byte, `projectdatalist.xml` cập nhật, 2026-11-12 03:12:12 | GX session |
| Đăng ký chương trình | **KHÔNG** — chưa có trong Program Setting (Standby/MAIN1) | GX session |
| Download / RUN / STOP / force | Không thực hiện | GX session |
| POU_01 / ABS_Home | Không thay đổi | GX session |

**Không được coi `Compile Completed. Error: 0, Warning: 0` là bằng chứng POU Conveyor biên dịch được.** POU chưa được đăng ký nên bị loại khỏi build, giống trường hợp ABS_Home trước khi đăng ký. Nút `Program Setting` không dùng được trong bản GX này; menu ngữ cảnh chỉ có Add New Data/Sort/Open Uncompiled Data/Property, menu Project không có Program Setting.

Bước tiếp theo bắt buộc: đăng ký `Conveyor` vào Standby/MAIN1, rebuild, rồi kiểm tra lại Error/Warning/CheckWarning. Chưa có bước nào trong phần này được thực hiện.

- GX đã đóng và mở lại từ workspace `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE` (Robot_SCARA); hộp thoại đóng `Do you want to save the project?` được trả lời Yes; lần lưu khi thoát sau đó tạo `_hdb` 678912 byte lúc 2026-11-12 03:30:48.
- Sau khi khởi động lại, text native của Conveyor còn nguyên (dài 2799, đuôi `U10\G481 := SetpointHz100;` + `END_IF;`), chứng minh đã được lưu xuống đĩa chứ không chỉ nằm trong bộ nhớ.
- `Program Setting` vẫn không mở hộp thoại sau khi khởi động lại sạch (double-click chỉ mở rộng cây; right-click chỉ có Add New Data / Open Uncompiled Data / Property), nên việc đăng ký Standby/MAIN1 đang bị chặn bởi UI GX của bản cài này, không phải bởi trạng thái project.
- Cách xử lý thủ công cho người dùng: trong GX dùng chuột thật double-click `Program Setting` ở cây Project, hoặc đặt `Conveyor` dưới `Standby Program > MAIN1` giống vị trí `ABS_Home`; sau đó F4/Rebuild All mới thực sự đưa POU vào build.
