# Bench đọc ABS MR-J4-A qua QJ71C24N CH2 — Station 1 (ABS_Read_Test)

- Ngày soạn: 2026-11-21
- POU: `ABS_Read_Test [PRG] Program [ST]` — bản standalone từ `ABS_Home.st`
- Nhãn: `PLC/Mitsubishi/ABS_Read_Test_labels.csv` (UTF-16LE, tab-delimited, giữ nguyên tên nhãn của `ABS_Home_labels.csv`)
- Module serial: QJ71C24N start XY `0080` (hex) ⇒ `U8`, dùng **CH2 RS-422**
- Servo: MR-J4-A, **station 1** (`PC20 = 1`), lệnh `02` + data No. `91`
- Phạm vi: **chỉ đọc vị trí ABS ở chế độ bench**. Không motion, không SON, không QD75, không sửa an toàn.

**Chương trình triển khai (deployed):** POU Mitsubishi đang triển khai là `ABS_Home` (`PLC/Mitsubishi/ABS_Home.st`, 2316 dòng; GX program `ABS_Home [PRG] Program [ST]`). POU này chứa FSM ABS restore, FSM CH2 đa lệnh `CmdKind` 0..3, CR set-zero `SyncState = 70` (vào bằng sườn lên `M123`), và GoHome (§8, thứ tự J4→J3→J2→J1). `PLC/Mitsubishi/ABS_QD75_Restore.st` chỉ là bản tham chiếu, đã bị thay thế; không có `SCARA_GoHome.st` riêng vì GoHome đã được hợp nhất vào POU triển khai.

> Tài liệu này là quy trình thao tác, **không phải giấy phép thực hiện**. Không có nội dung nào dưới đây đã được chạy trên phần cứng. Trạng thái chung: **CHƯA XÁC MINH phần cứng / CHƯA XÁC MINH compile GX**.

---

## 0. Cảnh báo hiệu ứng phụ — đọc trước

Lệnh `02` + data No. `91` **không phải lệnh chỉ đọc thụ động**. Theo SH030107V §12.8.2(2) p12-27, khi nhận lệnh, amplifier **đồng thời đặt vị trí hiện tại làm giá trị lệnh vị trí nội bộ**. Vì vậy:

- Chỉ chạy khi **servo OFF**, **không SON**, **không chuyển động**, **không lệnh QD75**, máy đã cô lập cơ khí.
- Nút E-stop phải sẵn sàng; không ai đứng trong vùng chuyển động.
- Sau khi test: **power-cycle servo** (hoặc khởi tạo lại) trước khi cho phép SON. Đọc lại chỉ đặt lại vị trí lệnh nội bộ, **KHÔNG** hoàn tác hiệu ứng phụ.
- Dừng ngay nếu: servo alarm / status `a` / `ErrorCode=12`; có chuyển động ngoài ý muốn; bất kỳ đường SON/motion/QD75 nào active; lỗi checksum/frame lặp lại; chạm 3 lần thử.

---

## 1. Phần cứng và đấu dây

### 1.1 Điều kiện tiên quyết

| # | Hạng mục | Yêu cầu | Trạng thái |
| 1 | Servo | MR-J4-A (không phải -RJ), firmware **A3 trở lên** mới có RS-422 | CHƯA XÁC MINH |
| 2 | Cổng | CN3 RS-422 **loại trừ** CN5 USB — rút USB trước khi test | CHƯA XÁC MINH |
| 3 | Cáp | Cáp 4 dây RS-422 đấu theo §1.3 (SDA→RDP(3), SDB→RDN(6), RDA→SDP(5), RDB→SDN(4), SG→LG(1/7)). DSV-CABV là cáp PC RS-232C/RS-422 và BMJ-8 là cáp multidrop phía servo — **KHÔNG phải cáp C24→CN3**. Loại cáp/đầu nối cụ thể: **CHƯA XÁC MINH** | CHƯA XÁC MINH |
| 4 | Kết cuối | 150 Ω giữa RDP(3)–RDN(6) tại trục cuối phía nhận **nếu** cần kết cuối; đấu 1:1 cho một trục. Lựa chọn 1:1 hay kết cuối: **CHƯA XÁC MINH**. Cũng cần xét cặp nhận RDA/RDB và kết cuối nội bộ của C24; lựa chọn kết cuối 1:1 chính xác: **CHƯA XÁC MINH**. | CHƯA XÁC MINH |
| 5 | Shield | Nối vỏ shield về FG tại **một điểm** | CHƯA XÁC MINH |

### 1.2 CN3 (RJ45 8 chân, SH030107V §14.1.1(2)(b) p14-3)

| Chân | Tín hiệu | Ghi chú |
|---:|---|---|
| 1 | LG | Ground logic |
| 2 | P5D | +5 V — **để hở**, không dùng cho RS-422 |
| 3 | RDP | Receive Data + (servo nhận) |
| 4 | SDN | Send Data − (servo phát) |
| 5 | SDP | Send Data + (servo phát) |
| 6 | RDN | Receive Data − (servo nhận) |
| 7 | LG | Ground logic |
| 8 | NC | Không nối |

### 1.3 Nối CN3 ↔ QJ71C24N CH2

QJ71C24N CH2 (RS-422 full-duplex): `SDA/SDB` = cặp phát của module, `RDA/RDB` = cặp nhận, kèm `SG/FG`.

| Tín hiệu C24 | Nối CN3 | Chiều |
|---|---|---|
| SDA (send +) | RDP — chân 3 | C24 → servo |
| SDB (send −) | RDN — chân 6 | C24 → servo |
| RDA (receive +) | SDP — chân 5 | servo → C24 |
| RDB (receive −) | SDN — chân 4 | servo → C24 |
| SG | LG — chân 1 hoặc 7 | Tham chiếu chung |
| FG | Vỏ shield | Một điểm |

> **CHƯA XÁC MINH:** số thứ tự vật lý trên block terminal CH2 của QJ71C24N chưa được đối chiếu. **Bắt buộc đọc nhãn in trên nắp module** trước khi đấu dây; không suy đoán theo bảng trên.

---

## 2. Tham số servo — chỉ ĐỌC, KHÔNG GHI

| Tham số | Ý nghĩa | Kỳ vọng bench | Trạng thái |
|---|---|---|---|
| `PA03` | Chọn hệ thống ABS | `0002` (chọn ABS theo giao tiếp — bit-field) | CHƯA XÁC MINH giá trị live |
| `PA05` | Số xung lệnh / vòng (command input pulses per revolution) | `10000` | CHƯA XÁC MINH |
| `PA06` | Tử số điện tử gear (CMX) | `1` | CHƯA XÁC MINH |
| `PA07` | Mẫu số điện tử gear (CDV) | `1` | CHƯA XÁC MINH |
| `PC20` | Số station | `1` | CHƯA XÁC MINH |
| `PC21` | Baud + response delay | `0010h` (baud 1 = 19200, delay 0) | CHƯA XÁC MINH |
| Firmware | Hỗ trợ RS-422 | **A3 trở lên** | CHƯA XÁC MINH |

> Encoder MR-J4 là 22-bit cố định 4 194 304 xung/vòng; PA05 không phải độ phân giải encoder.

Lưu ý:

- `PA03` là **bit-field**, không phải số nguyên đơn nghĩa. Không nhập giá trị hex nguyên dựa trên tài liệu này.
- **Danh tính drive đang kết nối phải được xác nhận** trước khi tin bất kỳ giá trị nào. USB (CN5) và RS-422 (CN3) **loại trừ lẫn nhau**: cắm USB thì RS-422 không hoạt động.
- Không ghi bất kỳ tham số servo nào trong quy trình này. Nếu sai: dừng, chuyển quy trình cấu hình có phê duyệt riêng.
- Sau cấp nguồn servo phải chờ **≥ 3,5 s** trước truyền thông thường (`ReadyTimer`, `T#3500ms`).

---

## 3. Cấu hình QJ71C24N CH2

### 3.1 Switch Setting — hiện tại vs yêu cầu

Ảnh hiện trường gần nhất của người dùng: CH2 đang là MELSOFT Connection / Auto / parity None.

| Mục trên dialog `Switch Setting 0080:QJ71C24N` (CH2) | Đang đặt | Cần | Kết luận |
|---|---|---|---|
| Communication protocol setting | MELSOFT Connection (`0H`) | **Non procedure (`6H`)** | SAI |
| Communication rate setting | Auto Setting | **19200 (`07H`)** | SAI |
| Parity Bit | None | **Even** | SAI |
| Data Bit | 8 | 8 | đúng |
| Stop Bit | 1 | 1 | đúng |
| Sum check code | None | None | đúng |
| Operation setting | Independent | Independent | đúng |
| Station number | 0 | 0 (không dùng ở non-procedure) | đúng |

Hệ quả mong đợi sau khi đổi đúng:

- `U8\G610 = 6`
- `(U8\G611 AND HFF3F) = H070E`

Giải mã `H070E`:

| Bit | Ý nghĩa | Giá trị |
|---|---|---|
| b0 | Independent (0) | 0 |
| b1 | 8 data bit | 1 |
| b2 | Parity có | 1 |
| b3 | Even | 1 |
| b4 | 1 stop bit | 0 |
| b5 | Không sum check | 0 |
| b6 | Write during RUN = Prohibited | 0 |
| b7 | Setting modification = Prohibited | 0 |
| b8–b11 | Rate code `7` = 19200 bps | 7 |

`HFF3F` chỉ che b6/b7; b12–b15 **không** được che và vẫn phải bằng 0 vì `H070E` có chúng bằng 0.

### 3.2 Điều kiện bắt buộc khi đổi switch setting

- **CH2 đang MELSOFT Connection phải được giải phóng.** Nếu GX Works2 đang kết nối qua CH2, đổi sang non-procedure sẽ mất kết nối. Dùng **Ethernet** (hoặc cổng USB của CPU) cho GX Works2.
- Switch setting là parameter PLC: phải **Write to PLC**. Vì b6 (Write during RUN) = Prohibited, cần **CPU STOP**.
- Chỉ **một** chương trình sở hữu CH2. Không chạy đồng thời `ABS_Home` và `ABS_Read_Test`; không dùng user frame/giao thức khác trên CH2.

### 3.3 Detailed Setting — giá trị cần kiểm tra

| BFM | Ý nghĩa | Giá trị POU yêu cầu | Ghi chú |
|---|---|---|---|
| `U8\G310` | Đơn vị truyền/nhận | `1` = byte | theo SH080006W — CHƯA XÁC MINH trên module thực tế: Mặc định `0` (word) ⇒ phải đổi |
| `U8\G324` | Số byte dữ liệu nhận | `1` | theo SH080006W — CHƯA XÁC MINH trên module thực tế: Mặc định `1FFh` ⇒ phải đổi |
| `U8\G325` | Mã kết thúc nhận | `HFFFF` = không có delimiter | theo SH080006W — CHƯA XÁC MINH trên module thực tế: Mặc định `0D0Ah` ⇒ phải đổi |
| `U8\G449` | ASCII/BIN | `0` | Mặc định đủ |
| `U8\G447` | Transmit transparent code | `0` | Mặc định đủ |
| `U8\G448` | Receive transparent code | `0` | Mặc định đủ |
| `U8\G333` | User frame | `0` | Mặc định đủ |
| `U8\G307` b8/b9 | DC control (**CHƯA XÁC MINH** nghĩa BFM; code check giữ nguyên) | `0` | Mặc định đủ |
| `U8\G450` | Echo back | `0` (4-wire RS-422) | **POU không kiểm tra G450**; không thêm điều kiện đòi `1` |

### 3.4 Cách kiểm tra bằng buffer-memory monitor

Trong GX Works2: `Online` → `Monitor` → `Device/Buffer Memory Batch Monitor`, nhập lần lượt:

- `U8\G610` — kỳ vọng `6`
- `U8\G611` — kỳ vọng `070E` (sau khi AND `HFF3F`)
- `U8\G310` — kỳ vọng `1`
- `U8\G324` — kỳ vọng `1`
- `U8\G325` — kỳ vọng `FFFF`

Nếu POU báo `ErrorCode = 2` tại `State 10`, nghĩa là một trong các giá trị trên (hoặc G449/G447/G448/G307/G333) không khớp. POU **không tự sửa** cấu hình module.

---

## 4. GX Works2 — import và chạy

1. **Backup project** trước khi sửa (copy thư mục project khi GX đã đóng, hoặc dùng chức năng backup của GX).
2. Mở project `PLC/Mitsubishi/DATN_LINE/Robot_SCARA` (hoặc project đích).
3. Tạo POU mới `ABS_Read_Test [PRG] Program [ST]`; dán nội dung `PLC/Mitsubishi/ABS_Read_Test.st`.
4. Trong bảng **Local Label**, dùng `Read from CSV File` → chọn `PLC/Mitsubishi/ABS_Read_Test_labels.csv`. Kiểm tra không có dòng lệch cột.
5. Đăng ký `ABS_Read_Test` vào **Scan Program** (theo biên bản bench 2026-11-12, `ABS_Home` hiện không được scan; chỉ có MAIN/CONVEYOR). Không đăng ký cả hai POU.
6. Compile / Rebuild All. Chỉ coi là đạt cú pháp khi `Error: 0, Warning: 0, CheckWarning: 0`; đây **không** chứng minh vận hành.
7. Download xuống PLC là hành động **riêng, cần uỷ quyền**; tài liệu này không cho phép.
8. Sau download: `Online` → `Monitor` → `Start Monitoring`, mở `ABS_Read_Test`, mở **POU inline monitor** (khuyến nghị) hoặc Watch với global label; lưu ý GX Watch có thể không resolve local label (xem §10.9), nên đừng nhập địa chỉ D/M.

> Không chạy `ABS_Home` đồng thời. CH2 chỉ có một chủ sở hữu.

---

## 5. Watch list

| Nhãn | Kiểu | Ý nghĩa |
|---|---|---|
| `BenchEnable` | BOOL | Công tắc arm; FALSE ⇒ `ErrorCode=1`, về `State 0` |
| `ManualRead` | BOOL | Trigger đọc đơn, chỉ tác dụng ở **sườn lên** |
| `PollEnable` | BOOL | Bật polling liên tục; mặc định FALSE |
| `PollPeriod` | TIME | Chu kỳ polling, mặc định `T#500ms` |
| `Busy` | BOOL | TRUE từ trigger tới thành công hoặc `State 90` |
| `State` | INT | 0/10/11/12/20/30/35/40/50/60/90 |
| `Attempt` | INT | Lần thử hiện tại 1..3 |
| `ErrorCode` | INT | Mã lỗi hiện hành |
| `LastError` | INT | Mã lỗi lần trước, giữ qua retry |
| `Count` | INT | Số byte đã gom; kỳ vọng 14 |
| `Raw[0..31]` | ARRAY OF INT | Byte nhận; chỉ `Raw[0..Count-1]` có nghĩa |
| `ReadSuccess` | BOOL | Chốt TRUE khi phân tích thành công |
| `PositionValid` | BOOL | TRUE khi `Position` đến từ khung hợp lệ |
| `ServoAlarm` | BOOL | TRUE khi status `'a'` |
| `Position` | DINT | Vị trí signed 32-bit, đơn vị **xung lệnh** |
| `StartupReady` | BOOL | TRUE sau 3,5 s `BenchEnable` liên tục |
| `TxDone[0..1]` | ARRAY OF BOOL | `[0]` xong, `[1]` bất thường |
| `RxDone[0..1]` | ARRAY OF BOOL | `[0]` xong, `[1]` bất thường |
| `X89` | Bit | Module đang phát |
| `X8A` | Bit | Module yêu cầu đọc |
| `X8B` | Bit | Nhận bất thường |

Chẩn đoán thêm: `TimerExpired`, `RetryExpired`, `StartEdge`, `PrevRead`, `PollCount`, `TxControl[0..2]`, `RxControl[0..3]`.

---

## 6. Trình tự trigger

1. Servo OFF, máy cô lập, USB đã rút, E-stop sẵn sàng.
2. Cấp nguồn servo; chờ **≥ 3,5 s**.
3. `BenchEnable := TRUE` (giữ liên tục).
4. Chờ `StartupReady = TRUE`.
5. Phát xung `ResetResult` khi `Busy = FALSE` (xoá `ReadSuccess`/`ErrorCode`/`LastError`; **không** xoá `Position`).
6. Đọc đơn: phát đúng **một sườn lên** `ManualRead` rồi hạ xuống.
   Hoặc đọc liên tục: `PollEnable := TRUE` (cần cả `BenchEnable`).
7. Theo dõi `State`: `10 → 11 → 12 → 20 → 30 → 35 → 0`.
8. Kỳ vọng thành công: `Count=14`, `Raw[0]=2`, `Raw[1]=49`, `Raw[2]=65`, `Raw[11]=3`, checksum hợp lệ, `PositionValid=TRUE`, `ReadSuccess=TRUE`, `ErrorCode=0`.
9. Kết thúc: `BenchEnable := FALSE`. Không re-arm cho tới khi `X89`, `X8A`, `X8B` đều OFF.

Lưu ý:

- Sườn lên khi `StartupReady=FALSE` ⇒ `ErrorCode=13`, không khởi động. Hạ `ManualRead`, chờ đủ 3,5 s, trigger lại.
- Trigger khi `Busy=TRUE` bị bỏ qua, không xếp hàng.
- `BenchEnable := FALSE` huỷ cục bộ nhưng **không huỷ** lệnh đã được C24 nhận.
- Tối đa 3 lần thử; lỗi ở chế độ polling được thử lại ở `PollTick` kế tiếp, `LastError` vẫn ghi.

---

## 7. Khung truyền/nhận và số học checksum

Cấu trúc: `SOH | station (1 ASCII) | command (2 ASCII) | STX | data No. (2 ASCII) | ETX | checksum (2 ASCII hex)`.

Checksum = **byte thấp** của tổng từ **station đến ETX** (bao gồm station, command, STX, data, ETX; **không** gồm byte mở khung (SOH ở request, STX ở response); STX nằm giữa request vẫn được tính.

Station trong khung là **một byte ASCII**: station 0–15 = `'0'`–`'F'` (30h–46h), station 16–31 = `'G'`–`'V'` (47h–56h). Station 1 ⇒ `31h` (`'1'`). Không gửi hai byte station.

### 7.1 TX station 1 — 10 byte

| # | Hex | ASCII | Ý nghĩa |
|---:|---|---|---|
| 1 | `01` | SOH | Start of header |
| 2 | `31` | `1` | Station 1 |
| 3 | `30` | `0` | Command `02`, ký tự 1 |
| 4 | `32` | `2` | Command `02`, ký tự 2 |
| 5 | `02` | STX | Start of text |
| 6 | `39` | `9` | Data No. `91`, ký tự 1 |
| 7 | `31` | `1` | Data No. `91`, ký tự 2 |
| 8 | `03` | ETX | End of text |
| 9 | `30` | `0` | Checksum high |
| 10 | `32` | `2` | Checksum low |

Chuỗi byte: `01 31 30 32 02 39 31 03 30 32`.

Số học checksum:

```text
31h + 30h + 32h + 02h + 39h + 31h + 03h
= 49 + 48 + 50 + 2 + 57 + 49 + 3
= 258 = 0102h
low byte = 02h  -> ASCII "02" = 30h 32h
```

Ánh xạ word trong POU (`TxData`, low byte trước):

| Word | Giá trị | Byte phát ra |
|---|---|---|
| `TxData[0]` | `H3101` | `01 31` |
| `TxData[1]` | `H3230` | `30 32` |
| `TxData[2]` | `H3902` | `02 39` |
| `TxData[3]` | `H0331` | `31 03` |
| `TxData[4]` | `H3230` | `30 32` |

### 7.2 RX dương — 14 byte

`STX | station | status | data8 | ETX | checksum2`

Ví dụ Position = 0, station 1:

```text
02 31 41 30 30 30 30 30 30 30 30 03 46 35
```

| Raw idx | Nội dung | Ví dụ |
|---:|---|---|
| 0 | STX | `02` |
| 1 | Station `1` | `31` (= 49) |
| 2 | Status `A` | `41` (= 65) |
| 3..10 | 8 ký tự hex vị trí 32-bit | `30` × 8 |
| 11 | ETX | `03` |
| 12..13 | Checksum ASCII | `46 35` = `"F5"` |

Checksum:

```text
31h + 41h + (8 x 30h) + 03h
= 49 + 65 + 384 + 3
= 501 = 01F5h
low byte = F5h -> "F5" = 46h 35h
```

### 7.3 RX lỗi — 6 byte

`STX | station | status | ETX | checksum2`

Ví dụ status `B`, station 1:

```text
02 31 42 03 37 36
```

```text
31h + 42h + 03h = 49 + 66 + 3 = 118 = 0076h
low byte = 76h -> "76" = 37h 36h
```

### 7.4 Status

| Status | ASCII | Hex | Ý nghĩa |
|---|---|---|---|
| `A` | 41h | 65 | Bình thường |
| `a` | 61h | 97 | Bình thường nhưng servo alarm ⇒ `ServoAlarm=TRUE`, `ErrorCode=12` |
| `B`..`F` / `b`..`f` | 42h..46h / 62h..66h | — | Lỗi parity / checksum / character / command / data No. (theo thứ tự manual §14.3.3) |

Khung 6 byte với status `A` vẫn **không** hợp lệ vì `Count <> 14` ⇒ `ErrorCode=8`.

### 7.5 Đọc `Position` (signed 32-bit)

- 8 ký tự `Raw[3..10]`, MSB trước.
- Nibble đầu ≥ 8 ⇒ số âm (bù hai): giá trị = nibble − 16 rồi dịch trái.
- `FFFFFFFF` = `-1`
- `80000000` = `-2147483648`
- `7FFFFFFF` = `2147483647`
- Đơn vị: **xung lệnh** (command pulse), data No. **91** — không dùng data No. 90.

### 7.6 Quy đổi vòng

Chỉ dùng cho bench case đã xác nhận `PA05 = 10000`, `PA06 = PA07 = 1` (CMX/CDV = 1:1); không tổng quát hóa vì `PA21` có thể chọn chế độ PA05 hoặc electronic gear. Kiểm tra `PA21` trước khi dùng công thức khác. Với bench case:

Với `PA05 = 10000`, `PA06 = 1`, `PA07 = 1`, `CMX/CDV = 1/1`:

```text
rev = Position / 10000
```

Ví dụ `Position = 25000` ⇒ `2.5` vòng. **CHƯA XÁC MINH** các tham số/gear ratio thực tế; chỉ dùng công thức sau khi đã đọc và xác nhận chúng.

---

## 8. Bảng mã lỗi và xử lý

| Mã | Tên | Nguyên nhân | Xử lý |
|---:|---|---|---|
| 1 | Disabled | `BenchEnable = FALSE` | Bật `BenchEnable` và chờ `StartupReady` |
| 2 | Configuration | G610/G611/G310/G324/G325/G449/G447/G448/G307/G333 lệch | Sửa switch setting + detailed setting; CPU STOP để ghi; kiểm tra lại bằng buffer monitor |
| 3 | Stale/clear | Hết giờ xả dữ liệu/xoá nhận tại State 10/11 | Kiểm tra `X89/X8A/X8B`; đảm bảo CH2 rảnh; thử lại |
| 4 | TX abnormal/timeout | `TxDone[1]` hoặc hết giờ ở State 20/50/40 | Kiểm tra cáp, module, `X89`; thử lại |
| 5 | RX timeout | State 30 hết 300 ms (tổng thời gian ở State 30) chưa có khung | Kiểm tra servo có nguồn, station, baud, parity, dây RX; USB đã rút chưa |
| 6 | RX abnormal/count | `RxDone[1]` hoặc `RxControl[2]` ngoài 1..32 | Kiểm tra cấu hình nhận, nhiễu, kết cuối |
| 7 | Overflow | `Count + RxControl[2] > 32` | Có dữ liệu rác/khung lạ; xả và thử lại |
| 8 | Frame | `Raw[0]<>2`, `Raw[1]<>49`, `Raw[Count-3]<>3`, hoặc `Count<>14` | **Station mismatch** (PC20 vs TX), sai frame, thiếu byte |
| 9 | Checksum | Checksum tính lại khác 2 ký tự nhận | Nhiễu, sai parity/baud, cáp/kết cuối |
| 10 | Invalid hex | Ký tự không phải `0-9/A-F` | Nhiễu, sai cấu hình, khung lệch |
| 11 | Negative status | Status khác `A` và `a` | Xem status B..F/b..f; xử lý theo lỗi tương ứng |
| 12 | Servo alarm | Status `a` | **Dừng**, xử lý alarm servo; không tiếp tục đọc |
| 13 | Startup guard | Trigger khi `StartupReady=FALSE` | Hạ trigger, chờ đủ 3,5 s, trigger lại |

### 8.1 Chẩn đoán nhanh

| Hiện tượng | Kiểm tra |
|---|---|
| `ErrorCode=2` | Switch setting CH2 (protocol/baud/parity) và detailed setting (G310/G324/G325) |
| `ErrorCode=4/5/6` | TX/RX vật lý: cáp, nguồn servo, module, `X89/X8A/X8B` |
| `ErrorCode=8` | Station: `PC20` phải = 1 và TX phải gửi `31`; kiểm tra frame/độ dài |
| `ErrorCode=9` | Checksum: nhiễu, parity/baud, kết cuối |
| `ErrorCode=12` | Servo alarm — dừng ngay |
| Không có phản hồi | USB còn cắm? CH2 còn MELSOFT? Sai station/baud/parity? Chưa chờ 3,5 s? |
| Không thấy dữ liệu trong Watch | POU chưa ở Scan Program; chưa download; chưa Start Monitoring |

---

## 9. Tiêu chí pass/fail

### 9.1 Pass

Đồng thời: `ReadSuccess=TRUE`, `PositionValid=TRUE`, `Count=14`, `Busy=FALSE`, `State=0`, `ErrorCode=0`, `ServoAlarm=FALSE`, `Raw[0]=2`, `Raw[1]=49`, `Raw[2]=65`, `Raw[11]=3`, checksum `Raw[12..13]` khớp tổng `Raw[1..11]`, 8 ký tự `Raw[3..10]` là hex hợp lệ.

`Attempt` có thể là 2/3 và `LastError` có thể khác 0 do lần lỗi trước; điều đó không phủ định kết quả cuối nếu `ErrorCode=0`.

### 9.2 Chưa kết luận

- Không phản hồi, dừng ở 3/4/5: chưa chứng minh giao thức hay vị trí.
- `PositionValid=TRUE` nhưng chưa đối chiếu vị trí cơ khí/encoder độc lập: chỉ chứng minh khung hợp lệ, **không** chứng minh vị trí tuyệt đối đúng.
- Một lần đọc đơn lẻ: nên lặp 2–3 lần, mỗi lần một sườn lên mới.

### 9.3 Bảng ghi chép

| Trường | Nội dung |
|---|---|
| Thời điểm / người thực hiện | Ngày giờ, tên, ca |
| Trạng thái ban đầu | `BenchEnable`, `StartupReady`, `State`, `ErrorCode`, `LastError` |
| Trigger | Thời điểm sườn lên `ManualRead` hoặc `PollEnable`; `Attempt` |
| Chuỗi State | Các giá trị `State` quan sát được |
| Khung | `Count`, hex `Raw[0..Count-1]`, checksum tính lại |
| Kết quả | `Position`, `PositionValid`, `ReadSuccess`, `ServoAlarm` |
| Kết thúc | `X89/X8A/X8B`, `State`, `Busy` sau khi disarm |
| Kết luận | Pass / chưa kết luận / dừng, kèm lý do |

---

## 10. CHƯA XÁC MINH

1. Firmware servo thực tế **A3 trở lên**.
2. Danh tính drive thực tế đang kết nối (MR-J4-A, không phải -RJ hay drive khác).
3. Đấu dây vật lý và kết cuối 150 Ω thực tế.
4. Số thứ tự terminal CH2 của QJ71C24N (phải đọc nhãn trên module).
5. Cách hiểu signedness trên từng khung thực tế.
6. Phản hồi phần cứng, vị trí thực, thời gian truyền thực.
7. Compile GX Works2 của `ABS_Read_Test` (chưa import/chưa build).
8. Giá trị live `PA03`/`PA05`/`PA06`/`PA07`/`PC20`/`PC21`.
9. Việc Watch hiển thị nhãn local khi monitor.
10. Việc CH2 đã được giải phóng khỏi MELSOFT và USB đã rút.

Không có nội dung nào trong tài liệu này là bằng chứng đã chạy thử phần cứng hay đã compile thành công.

---

## 11. CR set-zero — một lần, servo OFF, không chuyển động

### 11.1 Phạm vi và điều kiện

Chương trình đích của quy trình này là **`ABS_Home [PRG] Program [ST]`**, source `PLC/Mitsubishi/ABS_Home.st`. `PLC/Mitsubishi/ABS_QD75_Restore.st` từ nay là **bản tham chiếu offline**, không phải chương trình được scan.

CR set-zero là bước **một lần** để đặt gốc tuyệt đối tại chốt pin cơ khí:

- Robot đang nằm trên **chốt pin** (mechanical zero fixture), **servo OFF**, **không SON**, **không lệnh QD75**, không ai trong vùng chuyển động, E-stop sẵn sàng.
- CH2 rảnh; chỉ một chủ sở hữu CH2 (`ABS_Home` hoặc POU test), không chạy đồng thời.
- `M123` là **input device-test/HMI một lần** (không có coil ladder); đặt TRUE bằng GX `Device Test`/HMI, hạ FALSE sau khi xong. Không thêm dòng M123 vào `ABS_QD75_Restore_MAIN.txt`: file đó là đoạn IL thuần (`LD`/`ANI`/`OUT`) và chưa chứng minh định dạng chấp nhận chú thích.
- Kết quả: `ZeroPulse = 0` trong config block; sau đó lệnh `9003` ghi current feed value = 0 ⇒ `Md.20 = 0`.

Toàn bộ khung lệnh dưới đây dùng cấu trúc chung ở §7 (SOH | station | command | STX | data No. | [8 hex value] | ETX | checksum); §7 chỉ chi tiết kind 0 `02/91`, còn khung của bốn loại lệnh CR nằm ở §11.2–§11.5. Checksum = byte thấp của tổng từ **station đến ETX**, không gồm byte mở khung.

### 11.2 Lệnh `12` data `00` — đọc DI (response 14 byte)

Request station 0 (10 byte):

```text
01 30 31 32 02 30 30 03 46 38
```

```text
30h + 31h + 32h + 02h + 30h + 30h + 03h
= 48 + 49 + 50 + 2 + 48 + 48 + 3 = 248 = 00F8h
low byte = F8h -> "F8" = 46h 38h
```

Response 14 byte: `STX | station | status | 8 hex DI | ETX | checksum2` (cùng dạng §7.2). Ví dụ minh họa DI = `0x00000000` (SON = 0, CR = 0, ABSV = 0 — trạng thái trước khi bật CR):

```text
02 30 41 30 30 30 30 30 30 30 30 03 46 34
```

```text
30h + 41h + (8 x 30h) + 03h
= 48 + 65 + 384 + 3 = 500 = 01F4h -> low byte F4h -> "F4" = 46h 34h
```

Bit cần đọc (theo yêu cầu thiết kế — **CHƯA XÁC MINH** với manual MR-J4):

| Bit | Tín hiệu | Ý nghĩa |
|---:|---|---|
| 0 | `SON` | Servo ON; **phải = 0** trong toàn bộ quy trình CR set-zero |
| 7 | `CR` | Clear signal; ON = `0x00000080` |
| 27 | `ABSV` | Absolute position data valid |

### 11.3 Lệnh `92` data `60` — ghi DI (request 18 byte, ACK 6 byte)

Request 18 byte: `SOH | station | "92" | STX | "60" | 8 hex value | ETX | checksum2`.

CR ON (`0x00000080`) — ví dụ đã cho:

```text
01 30 39 32 02 36 30 30 30 30 30 30 30 38 30 03 38 45
```

```text
30h + 39h + 32h + 02h + 36h + 30h + (6 x 30h + 38h + 30h) + 03h
= 48 + 57 + 50 + 2 + 54 + 48 + 392 + 3 = 654 = 028Eh
low byte = 8Eh -> "8E" = 38h 45h
```

CR OFF (`0x00000000`) — suy ra từ cùng công thức, thay `38h` bằng `30h`:

```text
01 30 39 32 02 36 30 30 30 30 30 30 30 30 30 03 38 36
```

```text
30h + 39h + 32h + 02h + 36h + 30h + (8 x 30h) + 03h
= 48 + 57 + 50 + 2 + 54 + 48 + 384 + 3 = 646 = 0286h
low byte = 86h -> "86" = 38h 36h
```

ACK 6 byte: `STX | station | status | ETX | checksum2`. Ví dụ status `A`, station 0:

```text
02 30 41 03 37 34
```

```text
30h + 41h + 03h = 48 + 65 + 3 = 116 = 0074h -> "74" = 37h 34h
```

### 11.4 Lệnh `12` data `80` — đọc DO (response 14 byte)

Request station 0:

```text
01 30 31 32 02 38 30 03 30 30
```

```text
30h + 31h + 32h + 02h + 38h + 30h + 03h = 256 = 0100h
low byte = 00h -> "00" = 30h 30h
```

Response cùng dạng 14 byte. Ví dụ minh họa DO = `0x00000000`:

```text
02 30 41 30 30 30 30 30 30 30 30 03 46 34
```

```text
30h + 41h + (8 x 30h) + 03h = 48 + 65 + 384 + 3 = 500 = 01F4h -> "F4" = 46h 34h
```

`ABSV` (bit 27) đọc ở DO để xác nhận trạng thái absolute trước khi tin `ZeroPulse`.

### 11.5 Trình tự M123 (một lần, không chuyển động)

1. Cô lập cơ khí; đặt robot lên **chốt pin**; servo OFF; xác nhận không có lệnh QD75/không SON.
2. Đặt `M123 := TRUE` bằng GX `Device Test` hoặc HMI (một lần).
3. Đọc DI `12/00`: yêu cầu `SON = 0`; ghi nhận `ABSV`.
4. Ghi DI `92/60` giá trị `0x00000080` (**CR ON**); chờ ACK 6 byte status `A`.
5. Code giữ CR ON **100 ms** (`CrTimer`, `T#100ms`): GX TON chỉ phân giải 100 ms nên 50 ms không biểu diễn được (cảnh báo C9213) — 100 ms là mức nhỏ nhất còn giữ được xung thật; giá trị này vẫn **CHƯA XÁC MINH** với manual MR-J4, phải xác nhận trên phần cứng. Sau đó ghi DI `92/60` với bit7 = 0 (giữ nguyên các bit khác) (**CR OFF**); chờ ACK.
6. Đọc DO `12/80` để xác nhận trạng thái ra; đọc lại DI `12/00` xác nhận `CR = 0`.
7. Đặt `ZeroPulse = 0` trong config block, rồi dùng `9003` ghi current feed value = 0 ⇒ `Md.20 = 0`.
8. Hạ `M123 := FALSE`. Không re-arm cho tới khi CH2 rảnh (`X89/X8A/X8B` OFF).

Dừng ngay nếu: servo alarm/status `a`; có chuyển động ngoài ý muốn; checksum/frame sai lặp lại; bất kỳ đường SON/motion/QD75 active; quá 3 lần thử.

### 11.6 CHƯA XÁC MINH — CR set-zero

1. Bit-field DI/DO của MR-J4 (`SON` bit0, `CR` bit7, `ABSV` bit27) chưa đối chiếu manual.
2. Thời gian giữ CR ON và điều kiện servo cho phép ghi DI qua truyền thông.
3. Việc CR set-zero thực sự làm `ZeroPulse = 0` trên từng trục (chưa đo).
4. `Md.20 = 0` sau `9003` (chưa đọc live).
5. Checksum/khung thực tế của station 0..3 (tài liệu mới chỉ tính tay).
6. `M123` trên HMI/Device Test thực tế; chưa có coil ladder.

---

## 12. Cấu hình một lần (set-home) — QD75 + drive + CH2

Cấu hình dưới đây chuẩn bị cho chức năng GoHome, mã GoHome đã có trong §8 của `ABS_Home.st`. `ABS_QD75_Restore.st` chỉ là bản tham chiếu offline.

Theo biên bản `Docs/ABS_REAL_BENCH_RUN_2_20261112.md:16`, project hiện chỉ scan `MAIN1`, `MAIN`; `ABS_Home` **chưa** được đăng ký scan. Việc đăng ký/download là hành động riêng, **CHƯA XÁC MINH**.

### 12.1 QD75 Pr.1/2/3/4/12/13/14

| Trục | Pr.1 Unit | Pr.2 Pulses/rev | Pr.3 Movement/rev | Pr.4 Unit mag. | Pr.12 Upper | Pr.13 Lower | Pr.14 |
|---|---:|---:|---:|---:|---:|---:|---:|
| J1 | 2 (degree) | 10000 | 0.00300 | 1000 | 27000000 | 0 | 0 |
| J2 | 2 (degree) | 10000 | 0.00360 | 1000 | 27000000 | 0 | 0 |
| J3 | 2 (degree) | 10000 | 0.18000 | 1000 | 35000000 | 0 | 0 |
| J4 | 0 (mm) | 10000 | 900.0 µm | 10 | 2300000 | 0 | 0 |

- Đơn vị Pr.12/Pr.13: **0.00001°** cho J1–J3, **0.1 µm** cho J4.
- `Pr.12` = software stroke limit upper, `Pr.13` = lower; đọc tại `18/20 + 150 x (n-1)` (18/20, 168/170, 318/320, 468/470) theo `ABS_QD75_Restore.st:596-606`.
- `Pr.12 = Pr.13 = 0` (chưa đặt) phải bị coi là lỗi, không chạy (`ABS_QD75_Restore.st:608-611`).
- Ý nghĩa/giá trị `Pr.14` và quy đổi `Pr.3` theo `Pr.4`: **CHƯA XÁC MINH** với manual QD75.

### 12.2 Positioning data No.1 (mỗi trục)

| Trục | Base Da | Da.6 target | Control system | Operation | Accel/decel | Dwell | M code | Speed |
|---|---:|---:|---|---:|---:|---:|---:|---:|
| J1 | 2000 | 2006 | 2 = INC linear 1 | 0 | 0 | 100 | 0 | 60000 |
| J2 | 8000 | 8006 | 2 = INC linear 1 | 0 | 0 | 100 | 0 | 60000 |
| J3 | 14000 | 14006 | 2 = INC linear 1 | 0 | 0 | 100 | 0 | 60000 |
| J4 | 20000 | 20006 | 2 = INC linear 1 | 0 | 0 | 100 | 0 | 6000 |

- Bố cục 10 word/point và vị trí `Da.6` (`U0\G2006-7` / `G8006-7` / `G14006-7`) theo `PLC/Mitsubishi/Sources_20261019/Docs/Session2_Mitsubishi_Q_Guide.md:130-136`.
- `Da.6` là nơi GoHome ghi `diDelta := -Md.20` (32-bit, `DTO`) trước khi `Cd.3 := 1`; `9003` dùng `Cd.9` (1506/1606/1706/1806) theo `ABS_QD75_Restore.st:656-669`.
- Mã hóa bit-field của "control system 2" và đơn vị speed: **CHƯA XÁC MINH**.

### 12.3 Drive MR-J4-A

| Tham số | Giá trị | Ghi chú |
|---|---|---|
| `PA03` | `0002` | Chọn ABS theo truyền thông — **CHƯA XÁC MINH** live |
| `PC20` | `0..3` | Station J1..J4; phải khớp station khung truyền |
| `PC21` | `0010` | Baud 1 = 19200, delay 0 — **CHƯA XÁC MINH** live |

### 12.4 QJ71C24N CH2

| Mục | Giá trị |
|---|---|
| Protocol | Non procedure (`6H`) |
| Rate | 19200 (`07H`) |
| Frame | **8E1** (8 data, Even, 1 stop) |
| Station | 0..3 (J1..J4), khớp `PC20` |
| Chủ sở hữu | Một POU duy nhất; không chạy đồng thời |

Switch setting/detailed setting: xem §3. Mọi thay đổi là parameter PLC (CPU STOP), **CHƯA XÁC MINH** trên module thực tế.

### 12.5 M129/M130 — mode mặc định

- M129 phải nạp **mode J1–J3 = 2 (rotary no-wrap), J4 = 1 (linear)**; M130 áp cấu hình và tính lại checksum.
- `ABS_Home.st` (bản hợp nhất) đã có khối M129/M130 và nạp mode `2` cho J1–J3, `1` cho J4 (`ABS_Home.st:186-192`); bản tham chiếu `ABS_QD75_Restore.st:125-128` vẫn nạp `0/0/0/1`.
- Trạng thái: **CHƯA XÁC MINH**.

### 12.6 Checklist xác minh (1–8)

| # | Hạng mục | Tiêu chí đạt | Trạng thái |
|---:|---|---|---|
| 1 | Pr.1/2/3/4/12/13/14 bốn trục | Ghi đúng bảng §12.1, đọc lại khớp | CHƯA XÁC MINH |
| 2 | Positioning data No.1 bốn trục | INC linear 1, operation 0, dwell 100, M code 0, speed đúng | CHƯA XÁC MINH |
| 3 | Drive PA03/PC20/PC21 | `0002` / `0..3` / `0010`, power-cycle sau khi ghi | CHƯA XÁC MINH |
| 4 | CH2 19200 8E1, station 0..3 | `U8\G610=6`, `(U8\G611 AND HFF3F)=H070E`, một chủ sở hữu | CHƯA XÁC MINH |
| 5 | CR set-zero tại chốt pin | Servo OFF, không motion, khung §11.2–§11.5 đúng checksum, ACK `A` | CHƯA XÁC MINH |
| 6 | `ZeroPulse = 0`, `Md.20 = 0` qua `9003` | Cả bốn trục đọc `Md.20 = 0` | CHƯA XÁC MINH |
| 7 | M129/M130 mode 2/2/2/1 | Checksum hợp lệ, `bConfigOk = TRUE` | CHƯA XÁC MINH |
| 8 | GX Rebuild All | `Error = 0`, `Warning = 0`, `CheckWarning = 0`; không download/RUN | CHƯA XÁC MINH |

### 12.7 Ghi chú thiết kế GoHome — thay đổi so với kế hoạch đã duyệt

**Thiết bị giám sát:** GoHome chỉ dùng các device QD75 đã được chứng minh; **không đọc `Md.23` và `Md.26`**.

Lý do: bằng chứng trong repo mâu thuẫn — tài liệu ghi `U0\G806` là `Md.23` (= base+6), trong khi bản nháp giả định base+5; `Md.26` không có bằng chứng nào. Một POU có chuyển động không được dùng offset monitor chưa xác minh, nên thay bằng các bit fail-closed đã biết:

| Chức năng | J1 | J2 | J3 | J4 | Trạng thái |
|---|---:|---:|---:|---:|---|
| QD75 error | `X8` | `X9` | `XA` | `XB` | Đã dùng trong `ABS_QD75_Restore.st:421-425` |
| Busy | `XC` | `XD` | `XE` | `XF` | Đã dùng trong `ABS_QD75_Restore.st:692-707` |
| Start complete | `X10` | `X11` | `X12` | `X13` | Đã dùng trong `ABS_QD75_Restore.st:692-707` |
| Positioning complete | `X14` | `X15` | `X16` | `X17` | **Không dùng** trong kiểm tra §8; xác minh dựa trên vị trí `Md.20` (bit in-position có thể trễ) |
| Status word | `Md.31` base+17 | | | | `817/917/1017/1117`; bit3 = M-code ON (`ABS_QD75_Restore.st:757-768`) |
| Current feed | `Md.20` base+0 | | | | `800/900/1000/1100` (`ABS_QD75_Restore.st:722-732`) |

**Điều kiện tiên quyết mới:** `M120 = TRUE`, `M121 = FALSE`, `M122 = FALSE`, `GoHomeEnable = TRUE`, `Y0 AND X0`, `NOT X8..XB`, `NOT XC..XF`, `NOT M20`, `NOT M21`, `NOT M1000`, `NOT M105`, `SyncState = 50`. Bất kỳ `X8..XB` ON ⇒ `GoHomeError = 3`, không chạy. Không yêu cầu `X10..X13` OFF: trạng thái nghỉ của "start complete" chưa được chứng minh trong repo, và `XC..XF` OFF + không lỗi đã đủ chứng minh trục rảnh.

**Bước kiểm tra sau mỗi trục:** chờ BUSY `XC..XF` ON **hoặc** `|Md.20| <= 10` (dựa trên vị trí, không dùng mức `X10..X13`), rồi chờ BUSY OFF; xác minh lặp 40→35 cho đến khi hết ngân sách 30 s; `X8..XB` hoặc `Md.31` bit3 báo lỗi ngay (`GoHomeError = 5`); vượt 30 s ⇒ `GoHomeError = 4` ở bước chờ/`5` ở bước xác minh; thành công khi `|Md.20| <= 10` và BUSY OFF. Trục đã ở 0 thì bỏ qua chuyển động: không ghi `Da.6`, không ghi `Cd.3 := 1`, không bật `M11x`, và **không** khôi phục `Cd.3`.

**Dừng trục:** với `Robot_SCARA`, QD75D4 slot 0 sở hữu `Y4..Y7` là ngõ ra STOP từng trục (`Y4` = J1 … `Y7` = J4). Các dòng `Y4..Y6 := M105` là của project **Robot_GANTRY** (`Sources_20261019/Source/PLC_Q_Session2_Logic.st:196-198`), không phải SCARA. Grep `ABS_QD75_Restore_MAIN.txt`, `Conveyor.st`, `ABS_Home.st` và tài liệu MAIN của Robot_SCARA: **không có** nguồn SCARA nào ghi `Y4..Y7`. GoHome chỉ pulse `Y(n+3)` của đúng trục đang abort trong **một scan** rồi hạ.

**Ghi chú phạm vi:** khối `CASE GoHomeState` chỉ chạy khi `SyncState = 50`; không ghi `M120/M121/M122/M111..M114` ngoài bước trục của chính nó; khi xong phải để `M111..M114 = FALSE`, `Cd.3` đã khôi phục, `Y4..Y7 = FALSE`, `GoHomeBusy = FALSE`.

### 12.8 GoHome — state/step/error (theo code đã ship)

`CASE GoHomeState` trong §8 của `ABS_Home.st`; chỉ chạy khi `SyncState = 50`, thứ tự trục J4→J3→J2→J1.

| State | Ý nghĩa | Chuyển tiếp |
|---:|---|---|
| 0 | Idle; chờ sườn lên `GoHomeReq`; kiểm tra điều kiện tiên quyết | lỗi 1/2/3 nếu không đạt; đạt ⇒ 10 |
| 10 | Lưu `Cd.3` (`FROM`) + đọc `Md.20`/`Pr.12`/`Pr.13` + kiểm tra giới hạn; nếu `|Md.20| <= 10` thì bỏ qua (không ghi gì) | lỗi 3 nếu `Pr.12=Pr.13=0` hoặc ngoài giới hạn; đã ở 0 ⇒ 50; còn lại ⇒ 20 |
| 20 | `DTO` `Da.6 := -Md.20`, `Cd.3 := 1`, assert `M11x` (giữ ở state 30) | ⇒ 30 |
| 30 | Giữ `M11x`; đọc `Md.20`; tiến khi BUSY ON **hoặc** `|Md.20| <= 10` | ⇒ 35; hết 30 s ⇒ lỗi 4 |
| 35 | Clear `M111..M114`; chờ BUSY OFF | ⇒ 40; hết 30 s ⇒ lỗi 4 |
| 40 | Xác minh: `X8..XB`, `Md.31` bit3, `|Md.20| <= 10` và BUSY OFF; lặp 40→35 | lỗi 5 khi `X8..XB`/bit3/deadline; đạt ⇒ 50 |
| 50 | Khôi phục `Cd.3` từ `wGoPrevCd3` chỉ khi `GoHomeStep = 1`; trục kế tiếp hoặc Done | ⇒ 10 hoặc 0 |
| 90 | Pulse `Y(n+3)` đúng một scan; clear `M111..M114`; khôi phục `Cd.3` nếu `GoHomeStep = 1` | ⇒ 91 |
| 91 | Clear `Y4..Y7`, `M111..M114`, `GoHomeBusy` | ⇒ 0 |

| Mã | Ý nghĩa | Nguồn |
|---:|---|---|
| 0 | OK | Hoàn tất cả bốn trục |
| 1 | Disabled | `GoHomeEnable = FALSE` |
| 2 | Not restored | `M120` FALSE hoặc `M121`/`M122` TRUE |
| 3 | Precheck / limit | `Y0/X0` sai, `X8..XB`, `XC..XF`, `M20/M21`, `M1000/M105`, `SyncState <> 50`, `Pr.12=Pr.13=0`, hoặc `Md.20` ngoài `[Pr.13, Pr.12]` |
| 4 | Timeout | BUSY ON/OFF không xong trong 30 s mỗi trục |
| 5 | Verify | `X8..XB` ON, `Md.31` bit3 ON, `|Md.20| > 10`, hoặc quá hạn xác minh |
| 6 | Abort | `GoHomeAbort` sườn lên, mất enable, rời `SyncState = 50`, `M20/M21`, hoặc `M105` |

Toàn bộ hành vi phần cứng ở trên (start, BUSY, vị trí, stop `Y4..Y7`) là **CHƯA XÁC MINH**; GX Rebuild All cũng **CHƯA XÁC MINH**.

Không có nội dung nào trong §11–§12 là bằng chứng đã chạy thử phần cứng hay đã compile thành công.

---

## 13. ABS_Read_Only — bench chỉ đọc, kiểm tra 4 trục

- POU: `ABS_Read_Only [PRG] Program [ST]` — `PLC/Mitsubishi/ABS_Read_Only.st`
- Nhãn: `PLC/Mitsubishi/ABS_Read_Only_labels.csv` (UTF-16LE + BOM, tab-delimited, CRLF; đúng 52 nhãn, không trùng)
- Mục đích: **kiểm tra sau download** rằng giá trị encoder/ABS của **cả 4 trục** (station 0..3) đọc đúng. Poll vĩnh viễn lệnh `02` / data No. `91`, mỗi trạm phải có **hai mẫu liên tiếp bằng nhau** mới publish `PositionValid`.

**Không ghi gì vào QD75 và không gửi gì tới drive ngoài lệnh đọc `02`/`91`.** Không `TO(`/`DTO(`, không `9002`/`9003`, không `Cd.`/`Da.`, không `M11x`..`M13x`, không `Y`, không khung CR `92`/`60`/`12`/`80`, không `Md.20`, không SFC/OPR. First scan chỉ init nhãn + `U8\G324 := 1; U8\G325 := HFFFF;`.

> Cảnh báo §0 vẫn áp dụng nguyên vẹn: `02`/`91` **cũng đặt giá trị lệnh vị trí nội bộ** của amplifier. Servo OFF, không SON, không chuyển động, E-stop sẵn sàng; **power-cycle drive trước khi cho phép SON**. Đọc lại không hoàn tác hiệu ứng này. Việc power-cycle chỉ có hiệu lực khi POU đã ngừng scan — xem §13.6.

### 13.1 Import (offline)

1. `Robot_SCARA` > POU > Program: tạo `ABS_Read_Only [PRG] Program [ST]`.
2. Local Label > `Read from CSV File` → `PLC/Mitsubishi/ABS_Read_Only_labels.csv`; kiểm tra không lệch cột.
3. Dán thân POU; `Project > Rebuild All`; yêu cầu `Error / Warning / CheckWarning = 0`.
4. Thêm `ABS_Read_Only` vào **Scan Program**; **gỡ `ABS_Home` khỏi Scan Program** — CH2 chỉ có một chủ sở hữu.
5. **Download — đã được người vận hành uỷ quyền cho lần kiểm tra đọc này.** `Online > Write to PLC`: chỉ tick **Program** (không tick Parameter, không tick Device). Không RUN/STOP bằng tay trừ bước 6 dưới đây. Ghi Parameter hoặc Device có thể thay đổi cấu hình phần cứng đang đúng — không làm.
6. Nếu hộp thoại Write to PLC yêu cầu CPU STOP: cho phép STOP, ghi xong **RUN lại ngay**, rồi `Online > Monitor > Start Monitoring`.
7. Đọc và ghi lại `Position1..Position4` (và `PositionValid1..4`) của cả bốn trục.

### 13.2 Watch list

| Nhãn | Kiểu | Ý nghĩa |
|---|---|---|
| `Position1..Position4` | DINT | Vị trí ABS trục J1..J4 (station 0..3), xung lệnh |
| `PositionValid1..PositionValid4` | BOOL | TRUE khi trạm đó có 2 mẫu liên tiếp bằng nhau |
| `Station` | INT | Trạm đang poll 0..3 |
| `PollCount` | INT | Số chu kỳ poll đã bắt đầu |
| `State` | INT | 0/10/11/12/20/30/35/40/50/60/90 |
| `ErrorCode` | INT | Mã lỗi hiện hành |
| `Count` | INT | Số byte đã gom; kỳ vọng 14 |
| `Raw[0..13]` | ARRAY OF INT | Byte nhận của khung gần nhất |

Theo dõi thêm: `Position`, `PositionValid`, `ReadSuccess`, `LastError`, `Attempt`, `StartupReady`, `TxDone`, `RxDone`, `X89/X8A/X8B`.

### 13.3 Kỳ vọng

- Chuỗi `State`: `10 → 11 → 12 → 20 → 30 → 35 → 0`.
- `Count = 14`, `Raw[0] = 2`, `Raw[1] = '0' + Station`, `Raw[2] = 65` (`A`), `Raw[11] = 3`, `ErrorCode = 0`.
- `Position1..Position4` ổn định qua các lần poll (hai mẫu bằng nhau mới valid); `PollCount` tăng đều.
- Request station 0: `01 30 30 32 02 39 31 03 30 31`; station 1: `01 31 30 32 02 39 31 03 30 32`.
- Response 14 byte cho giá trị 0, station 0: `02 30 41 30 30 30 30 30 30 30 30 03 46 34`.
- Trạm lỗi được **bỏ qua và chuyển trạm kế tiếp** (station advance sau cả thành công lẫn thất bại).
- Trạm bị lỗi sẽ mất `PositionValidN` (không giữ giá trị cũ là 'valid'); `PositionN` vẫn giữ giá trị lần đọc tốt cuối cùng để tham chiếu.

### 13.4 Chẩn đoán ErrorCode

| Mã | Nguyên nhân khả dĩ | Xử lý |
|---:|---|---|
| 2 | G610/G611/G310/G324/G325/G449/G447/G448/G307/G333 lệch; station ngoài 0..3 | Kiểm tra switch setting + detailed setting CH2; CPU STOP để ghi; xem lại buffer monitor |
| 4 | `TxDone[1]` hoặc hết giờ ở State 20/50/40 | Kiểm tra cáp, module, `X89`; thử lại |
| 5 | State 30 hết 300 ms chưa có khung | Servo có nguồn? station/baud/parity? dây RX? USB đã rút? |
| 6 | `RxDone[1]` hoặc `RxControl[2]` ngoài 1..32 | Kiểm tra cấu hình nhận, nhiễu, kết cuối |
| 8 | `Raw[0]<>2`, `Raw[1]<>'0'+Station`, `Raw[Count-3]<>3`, hoặc `Count<>14` | **Station mismatch** (PC20 vs TX), sai frame, thiếu byte |
| 9 | Checksum tính lại khác 2 ký tự nhận | Nhiễu, sai parity/baud, cáp/kết cuối |
| 12 | Status `a` — servo alarm | **Dừng ngay**, xử lý alarm servo; không tiếp tục đọc |

### 13.5 CHƯA XÁC MINH

1. Cấu hình live CH2 (switch/detailed setting) — chưa đọc trên module.
2. Drive có ACK lệnh `02`/`91` hay không.
3. Giá trị `Position1..Position4` thực tế và việc đối chiếu với vị trí cơ khí/encoder độc lập.
4. Compile GX Works2 (`Rebuild All`) của `ABS_Read_Only` — **CHƯA XÁC MINH**.

### 13.6 Trình tự an toàn bắt buộc TRƯỚC khi test chuyển động

`ABS_Read_Only` poll `02/91` mỗi ~500 ms/trạm. Lệnh này **đặt lại giá trị lệnh vị trí nội bộ** của drive mỗi lần đọc, nên 'power-cycle rồi cho SON' **không đủ** khi POU còn được scan — lần poll kế tiếp sẽ áp lại sau khi power-cycle.

Thứ tự bắt buộc:

1. Đọc và ghi lại `Position1..Position4`, `PositionValid1..4`, `PollCount` (ảnh chụp màn hình watch).
2. **Gỡ `ABS_Read_Only` khỏi Scan Program** (hoặc đặt CPU về STOP) — xác nhận `PollCount` **ngừng tăng**.
3. Xác nhận `X89`, `X8A`, `X8B` đều OFF (CH2 rảnh).
4. **Power-cycle drive** (tắt/bật nguồn servo) để xoá giá trị lệnh vị trí nội bộ.
5. Chỉ sau bước 2–4 mới cho phép **SON / test chuyển động**.
6. Không scan lại `ABS_Read_Only` hay `ABS_Home` trong lúc test chuyển động; nếu cần đọc lại ABS thì lặp lại từ bước 1.

Vi phạm thứ tự này (còn poll khi cho SON) = drive nhận lệnh vị trí mới giữa lúc servo đang giữ — nguy cơ chuyển động ngoài ý muốn.

Không có nội dung nào trong §13 là bằng chứng đã chạy thử phần cứng, đã download hay đã compile thành công.

## 14. Ghi nhận GX Compile/Rebuild — ABS_Home (deployed)

- POU triển khai: `ABS_Home` (`PLC/Mitsubishi/ABS_Home.st`, 2316 dòng; GX program `ABS_Home [PRG] Program [ST]`); nhãn import từ `ABS_Home_labels_4sta_20261123.csv` (183 dòng, `iAxis`/`jLoop`, không còn `i`/`j`).
- `Compile`: Error 0, Warning 0.
- `Rebuild All`: Error 0, Warning 0, **CheckWarning 96** — toàn bộ `C9300 is double-coil`, mọi dòng quy cho program `ABS_Home` (không program nào khác trong project ghi các device này). Phân bổ: `M111`..`M114` 13 mỗi bit; `M120`/`M121` 11 mỗi bit; `M122` 10; `Y4`..`Y7` 3 mỗi bit.

**Quyết định chấp nhận (kèm rủi ro):** các lần ghi trùng nằm trong các nhánh `CASE` loại trừ lẫn nhau cộng khối init first-scan, nên đường thực thi chỉ ghi mỗi device một lần mỗi scan; SLT thi hành từ trên xuống và lần ghi cuối thắng. `M111`..`M114` được MAIN đọc để lái `Y10`..`Y13`; các lần ghi `Y4`..`Y7` chỉ là clear first-scan và xung fault GoHome (state 90/91).

**Rủi ro / theo dõi:** một chỉnh sửa sau này thêm nhánh song song ghi cùng bit có thể đổi hành vi mà không báo; vì vậy giữ check này hiển thị thay vì triệt tiêu — **KHÔNG** tắt tuỳ chọn duplicate-coil trong Rebuild All. `M120`/`M121`/`M122` vẫn là cờ restore-OK / fault / CR-busy được tiêu thụ ngoài POU.

**CHƯA XÁC MINH phần cứng:** bench test 3-8 của plan (CR set-zero trên drive thật, power-cycle ABS restore, thứ tự GoHome, abort, soft-limit rejection) — **CHƯA XÁC MINH**; không có gì được download hay chạy.
