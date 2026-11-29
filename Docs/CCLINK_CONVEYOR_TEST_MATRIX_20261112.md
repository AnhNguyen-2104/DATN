# Ma trận kiểm thử Conveyor CC-Link (2026-11-12)

**Trạng thái tài liệu:** phân tích tĩnh từ mã nguồn. Không nạp PLC, không RUN/STOP, không force I/O, không chạy GX Simulator, không thực thi test case nào. Mọi kết luận dưới đây là suy ra từ `PLC/Mitsubishi/Conveyor.st`; không có kết quả đo.

**Nguồn:**
- `PLC/Mitsubishi/Conveyor.st` (logic chuẩn, 131 dòng)
- `PLC/Mitsubishi/Conveyor_labels.csv` (UTF-16LE, tab, 34 label)
- `Docs/CCLINK_INVERTER_CONVEYOR_20261112.md` (thiết kế/mapping)

**Quy ước:** `Lx` là dòng trong `Conveyor.st`. `T#` là thời gian timer, không phải thời gian thực đã đo. "RwOutWord = 1" nghĩa là `H0001`; ST ghi giá trị này vào `U10\G352` mỗi scan (L127) nhưng giá trị BFM thực tế chỉ xác minh được khi có module.

**Baseline cho bảng test (trừ khi ghi khác):**

| Tín hiệu | Giá trị baseline |
|---|---|
| `ConveyorEnable` | TRUE |
| `ConfigVerified` | TRUE |
| `RefreshVerified` | TRUE |
| `UseSetpoint` | FALSE |
| `SetpointVerified` | FALSE |
| `SetpointRaw` | 0 |
| `LinkOk` / `StationOk` / `ModuleComOk` | TRUE / TRUE / TRUE |
| `FaultInput` | FALSE |
| `RunFeedback` | FALSE |
| `ConveyorStop` | FALSE |
| `ConveyorReset` | FALSE |
| `State` | 0 |
| `ErrorCode` / `LastError` | 0 / 0 |
| `FaultLatched` | FALSE |
| `Busy` | FALSE |
| `PrevStart` | FALSE |

Ghi chú baseline: `FaultInput`/`RunFeedback`/`LinkOk`/... là biến dẫn xuất (L16-23), không phải label có thể gán trực tiếp trong Watch; muốn đặt giá trị phải đặt đúng nguồn `RxW0`/`RxW1`/BFM hoặc dùng hook mô phỏng (mục 4).

---

## 1. Kiểm tra nhất quán tĩnh

### 1.1. Đếm label

File `Conveyor_labels.csv` giải mã UTF-16LE có 36 dòng: dòng 1 là tên project `"Robot_SCARA"`, dòng 2 là header, dòng 3-36 là **34 label dữ liệu**. Đếm được **34 label**, khớp với `Docs/CCLINK_INVERTER_CONVEYOR_20261112.md` §14 ("34 label").

### 1.2. Đối chiếu 34 label với mã nguồn

| # | Tên | Kiểu khai báo | Dùng như | Dòng dùng | Kết luận |
|---:|---|---|---|---|---|
| 1 | `ConveyorEnable` | BOOL | BOOL, điều kiện | L42 | OK |
| 2 | `ConveyorStart` | BOOL | BOOL, cạnh lên | L25 | OK |
| 3 | `ConveyorStop` | BOOL | BOOL, điều kiện mức cao | L35, L91, L119, L121 | OK |
| 4 | `ConveyorReset` | BOOL | BOOL, điều kiện mức cao | L35, L119 | OK |
| 5 | `RefreshVerified` | BOOL | BOOL, điều kiện | L53, L126 | OK |
| 6 | `UseSetpoint` | BOOL | BOOL, điều kiện | L31, L54, L128 | OK |
| 7 | `StartEdge` | BOOL | BOOL, ghi nội bộ rồi đọc | ghi L25, đọc L49 | OK |
| 8 | `PrevStart` | BOOL | BOOL, ghi nội bộ rồi đọc | ghi L26, đọc L25 | OK |
| 9 | `Busy` | BOOL | BOOL, trạng thái | L35, L45, L49, L58, L106, L116 | OK |
| 10 | `RunRequested` | BOOL | BOOL, yêu cầu nội bộ | L43, L59, L70, L74, L79, L86, L92, L95, L99, L114, L121 | OK |
| 11 | `RunCommand` | BOOL | BOOL, lệnh nội bộ | L44, L71, L75, L80, L104, L115, L121, L126 | OK |
| 12 | `RunFeedback` | BOOL | BOOL, phản hồi | L21, L29-30, L83, L105 | OK |
| 13 | `FaultInput` | BOOL | BOOL, lỗi | L22-23, L52, L78, L98, L122 | OK |
| 14 | `FaultLatched` | BOOL | BOOL, latch | L36, L52, L64, L110, L118 | OK |
| 15 | `LinkOk` | BOOL | BOOL, trạng thái link | L18, L51, L73, L94, L121 | OK |
| 16 | `StationOk` | BOOL | BOOL, trạng thái station | L19, L51, L73, L94, L121 | OK |
| 17 | `ModuleComOk` | BOOL | BOOL, trạng thái module | L20, L51, L122 | OK |
| 18 | `ConfigVerified` | BOOL | BOOL, cờ commissioning | L50 | OK |
| 19 | `SetpointVerified` | BOOL | BOOL, cờ commissioning | L31 | OK |
| 20 | `SetpointValid` | BOOL | BOOL, dẫn xuất | ghi L31, đọc L33, L54 | OK |
| 21 | `StartTimerQ` | BOOL | BOOL, ngõ ra TON | L29, L85 | OK |
| 22 | `StopTimerQ` | BOOL | BOOL, ngõ ra TON | L30, L108 | OK |
| 23 | `State` | INT | INT, chọn CASE / gán 0/10/20/30/90 | L29-30, L39, L46, L60, L65, L68, L77, L82, L84, L88, L93, L97, L101, L107, L111, L119, L122 | OK |
| 24 | `ErrorCode` | INT | INT, mã lỗi | L37, L47, L50-54, L56, L62-63, L76, L81, L87, L96, L100, L109, L117 | OK |
| 25 | `LastError` | INT | INT, lưu mã lỗi | L38, L57, L63, L117 | OK (ghi, không đọc trong logic) |
| 26 | `SetpointRaw` | INT | INT, so sánh biên | L31-33 | OK |
| 27 | `SetpointHz100` | INT | INT, giá trị đã validate | ghi L33, đọc L130 | OK |
| 28 | `RxW0` | WORD | WORD, mặt nạ bit | L16, L21, L22 | OK |
| 29 | `RxW1` | WORD | WORD, mặt nạ bit | L17, L22-23 | OK |
| 30 | `RwOutWord` | WORD | WORD, ghi BFM | ghi L125-126, đọc L127 | OK |
| 31 | `StartWait` | TIME | TIME, PT của TON | L27, L29 | OK |
| 32 | `StopWait` | TIME | TIME, PT của TON | L28, L30 | OK |
| 33 | `StartTimer` | TON | TON, gọi với IN/PT/Q | L29 | OK |
| 34 | `StopTimer` | TON | TON, gọi với IN/PT/Q | L30 | OK |

### 1.3. Kết luận kiểm tra nhất quán

- **Dùng nhưng chưa khai báo:** không có (0).
- **Khai báo nhưng không dùng:** không có (0).
- **Sai kiểu:** không có (0).
- **Đếm label:** 34.

Các token không phải label, đã loại khỏi phép đối chiếu:

| Token | Bản chất | Ghi chú |
|---|---|---|
| `U10` | Tiền tố module BFM | Không phải label; địa chỉ thiết bị trực tiếp |
| `G224`, `G225` | BFM `U10\G` | Đọc RX word 0/1 (L16-17) |
| `G668`, `G680`, `G690` | BFM `U10\G` | SW0068/SW0080/SW0090 (L18-20) |
| `G352` | BFM `U10\G` | Ghi RY word 0 (L127) |
| `G480`, `G481` | BFM `U10\G` | RWw0/RWw1 khi `UseSetpoint` (L128-131) |
| `IN`, `PT`, `Q` | Tham số hình thức của TON | L29-30 |

### 1.4. Quan sát nhất quán bổ sung (suy ra từ mã)

| # | Quan sát | Dòng chứng minh | Hệ quả |
|---:|---|---|---|
| O1 | Nhánh State 0 **không** xóa `ErrorCode`; chỉ khối reset và khối start mới ghi 0 | L69-71 vs L35-40, L56 | Sau khi disarm (`ErrorCode=1`), enable lại mà không trigger thì `ErrorCode` vẫn là 1, không tự về 0 |
| O2 | `ModuleComOk` chỉ được kiểm tra lúc start và trong công thức `RunCommand` | L51, L122 | Mất SW0068 khi đang chạy không sinh mã lỗi nhưng làm `RunCommand=FALSE` |
| O3 | `FaultInput` gồm cả điều kiện "RX1B ready = 0" | L22-23 | Thiếu bit ready bị coi là lỗi, không chỉ RX7/RX1A |
| O4 | `U10\G352` được ghi **mỗi scan**, kể cả khi disable | L125-127 | Disable ghi 0 liên tục; không phụ thuộc nhánh CASE |
| O5 | `U10\G480`/`U10\G481` ghi mỗi scan khi `UseSetpoint=TRUE`, kể cả khi disable/đang lỗi | L128-131 | Setpoint vẫn được ghi dù không chạy; `SetpointHz100=0` khi setpoint không hợp lệ (L33) |
| O6 | Reset bị chặn khi `Busy` hoặc `ConveyorStop` | L35 | Trong State 10/20 `Busy=TRUE` nên reset không tác dụng; khi dừng mà `ConveyorStop` còn TRUE cũng không reset được |
| O7 | Reset chạy trước kiểm tra enable | L35-40 vs L42-47 | Reset khi đang disarm xóa lỗi nhưng L47 đặt lại `ErrorCode=1` ngay trong cùng scan |
| O8 | State 10/20 chỉ kiểm tra `LinkOk`/`StationOk`, không kiểm tra `ModuleComOk` | L73, L94 | Mất module comm không đổi State, không đặt mã lỗi |
| O9 | `LastError := ErrorCode` nằm trong nhánh 90 | L117 | Khi vào 90 từ một nhánh CASE (3/4/5/6), `ErrorCode` đổi ngay trong scan đó nhưng `LastError` chỉ cập nhật ở scan kế tiếp vì CASE đã chọn nhánh trước khi `State` đổi. Riêng lỗi từ khối start (2/3/4/8/7) đã gán `LastError` tại L63 trước CASE nên cập nhật ngay |
| O10 | `RunCommand` không phụ thuộc `RefreshVerified`, nhưng `RwOutWord` thì có | L121-122 vs L126 | `RefreshVerified` rớt khi đang chạy: `RunCommand` vẫn TRUE nhưng ngõ ra về 0, không có mã lỗi |
| O11 | Chỉ ghi `U10\G352`; không ghi `U10\G353` (RY word 1) | L127 | RY1..RY1F không bị ST điều khiển; mapping tài liệu có nhắc G353 nhưng mã không dùng |
| O12 | `LastError` chỉ được ghi, không được đọc trong logic | L38, L57, L63, L117 | Là dữ liệu chẩn đoán, không tham gia quyết định |
| O13 | `SetpointHz100` (INT) gán vào BFM `U10\G481`; `RwOutWord` (WORD) gán vào `U10\G352` | L127, L130 | Cả hai là 16-bit; ST/BFM chấp nhận chuyển đổi ngầm, nhưng cần đối chiếu dấu/giá trị khi `SetpointRaw` âm hoặc > 32767 (rejected bởi L31-32, nên trên thực tế chỉ 100..2500) |

**Danh sách identifier không đạt kiểm tra nhất quán: none.**

---

## 2. Ma trận chuyển trạng thái (suy ra từ mã)

### 2.1. Bảng cạnh chuyển trạng thái

| Từ | Đến | Điều kiện | Hành động trong nhánh | Dòng |
|---|---|---|---|---|
| 0 | 10 | `StartEdge AND NOT Busy AND State=0` và toàn bộ điều kiện start đạt | `ErrorCode=0`, `LastError=0`, `Busy=TRUE`, `RunRequested=TRUE`, `State=10` | L49-61 |
| 0 | 90 | Như trên nhưng một điều kiện start sai | `ErrorCode` = 2/3/4/8/7, `LastError=ErrorCode`, `FaultLatched=TRUE`, `State=90` | L50-54, L62-66 |
| 10 | 20 | `RunFeedback=TRUE` | `State=20` (giữ `RunRequested=TRUE`) | L83-84 |
| 10 | 90 | `NOT LinkOk OR NOT StationOk` | `RunRequested=FALSE`, `RunCommand=FALSE`, `ErrorCode=3`, `State=90` | L73-77 |
| 10 | 90 | `FaultInput=TRUE` | `RunRequested=FALSE`, `RunCommand=FALSE`, `ErrorCode=4`, `State=90` | L78-82 |
| 10 | 90 | `StartTimerQ=TRUE` (500 ms, không feedback) | `RunRequested=FALSE`, `ErrorCode=5`, `State=90` | L85-88 |
| 20 | 30 | `ConveyorStop=TRUE` | `RunRequested=FALSE`, `State=30` | L91-93 |
| 20 | 90 | `NOT LinkOk OR NOT StationOk` | `RunRequested=FALSE`, `ErrorCode=3`, `State=90` | L94-97 |
| 20 | 90 | `FaultInput=TRUE` | `RunRequested=FALSE`, `ErrorCode=4`, `State=90` | L98-101 |
| 30 | 0 | `NOT RunFeedback` | `Busy=FALSE`, `State=0` | L105-107 |
| 30 | 90 | `StopTimerQ=TRUE` — **không đạt được** vì L30 chỉ đếm khi `NOT RunFeedback`, mà khi đó L105 đã về 0 trước (xem 3.1) | `ErrorCode=6`, `FaultLatched=TRUE`, `State=90` (nhánh có trong mã nhưng không thể kích hoạt) | L108-111 |
| 90 | 0 | `NOT ConveyorStop AND ConveyorReset` (và reset hợp lệ ở L35) | `State=0`; khối L35-40 xóa `FaultLatched/ErrorCode/LastError` | L119, L35-40 |

### 2.2. Bảng theo từng trạng thái

| State | Điều kiện vào | Tín hiệu ghi trong scan ở trạng thái này | Điều kiện ra | Mã lỗi có thể đặt |
|---:|---|---|---|---|
| 0 | Khởi tạo; reset L39; disable L46; stop xong L107; reset trong 90 L119 | `RunRequested=FALSE` (L70), `RunCommand=FALSE` (L71) | Cạnh lên start + đủ điều kiện → 10 (L49-61); lỗi start → 90 (L62-66); ngược lại ở 0 | 1 (disable, L47); 2/3/4/8/7 (khối start, L50-54) |
| 10 | Thành công khối start: `ErrorCode=0`, `Busy=TRUE`, `RunRequested=TRUE` (L55-60) | Nhánh link/station: `RunRequested=FALSE`, `RunCommand=FALSE`, `ErrorCode=3`, `State=90` (L73-77). Nhánh fault: như trên với 4 (L78-82). Nhánh timeout: `RunRequested=FALSE`, `ErrorCode=5`, `State=90` (L85-88). Nhánh feedback: `State=20` (L83-84) | `RunFeedback` → 20; link/station lỗi → 90; fault → 90; `StartTimerQ` → 90 | 3 (L76), 4 (L81), 5 (L87) |
| 20 | `RunFeedback=TRUE` trong State 10 (L83-84) | Stop: `RunRequested=FALSE`, `State=30` (L91-93). Link/station: `RunRequested=FALSE`, `ErrorCode=3`, `State=90` (L94-97). Fault: `RunRequested=FALSE`, `ErrorCode=4`, `State=90` (L98-101) | Stop → 30; link/station lỗi → 90; fault → 90 | 3 (L96), 4 (L100) |
| 30 | `ConveyorStop=TRUE` trong State 20 (L91-93) | `RunCommand=FALSE` (L104); feedback rớt: `Busy=FALSE`, `State=0` (L105-107); nhánh timeout `ErrorCode=6`, `FaultLatched=TRUE`, `State=90` (L108-111) **không thể chạy** vì `StopTimerQ` cần feedback đã rớt, mà khi đó nhánh trước đã về 0 | `NOT RunFeedback` → 0; `StopTimerQ` → 90 (không đạt được) | 6 (L109, dead path) |
| 90 | Lỗi từ khối start (L65); 3/4/5 từ 10 (L77/L82/L88); 3/4 từ 20 (L97/L101); 6 từ 30 (L111) | `RunRequested=FALSE` (L114), `RunCommand=FALSE` (L115), `Busy=FALSE` (L116), `LastError=ErrorCode` (L117), `FaultLatched=TRUE` (L118); reset hợp lệ: `State=0` (L119) | `NOT ConveyorStop AND ConveyorReset` → 0; ngược lại ở 90 | Không đặt mã mới; `LastError` phản chiếu `ErrorCode` |

### 2.3. Tín hiệu ghi toàn cục mỗi scan (ngoài CASE)

| Bước | Nội dung | Dòng |
|---|---|---|
| 1 | Đọc `RxW0`, `RxW1`; tính `LinkOk`, `StationOk`, `ModuleComOk`, `RunFeedback`, `FaultInput` | L16-23 |
| 2 | Tính `StartEdge`, cập nhật `PrevStart` | L25-26 |
| 3 | Gọi `StartTimer` (IN = State 10 và NOT feedback), `StopTimer` (IN = State 30 và NOT feedback) | L29-30 |
| 4 | Tính `SetpointValid`, `SetpointHz100` | L31-33 |
| 5 | Khối reset (nếu đủ điều kiện) | L35-40 |
| 6 | Khối enable/disable và CASE | L42-123 |
| 7 | Tính lại `RunCommand` sau `END_CASE` | L121-122 |
| 8 | `RwOutWord` và ghi `U10\G352` | L125-127 |
| 9 | Ghi `U10\G480`/`U10\G481` nếu `UseSetpoint` | L128-131 |

### 2.4. `RunCommand` được tính lại sau `END_CASE`

Công thức (L121-122):

```text
RunCommand := RunRequested AND NOT ConveyorStop AND LinkOk AND StationOk
  AND ModuleComOk AND NOT FaultInput AND (State <> 30) AND (State <> 90);
```

Hệ quả trực tiếp:

- Đây là phép gán **sau** CASE, nên nó ghi đè mọi giá trị `RunCommand` đã gán bên trong CASE (ví dụ L75, L80, L104, L115). Giá trị cuối cùng của scan là giá trị tại L121.
- Ở State 30 và State 90, điều kiện `(State <> 30) AND (State <> 90)` cưỡng bức `RunCommand=FALSE`, bất kể `RunRequested` còn sót hay `ConveyorStop` đã về FALSE. Vì vậy khi stop, ngõ ra tắt ngay trong scan chuyển sang 30, không chờ feedback.
- Ở State 10, ngay scan vào state (L59 đặt `RunRequested=TRUE`), `RunCommand=TRUE` và `RwOutWord=1` (nếu `RefreshVerified`) trước khi có `RunFeedback`; đây là điều kiện để inverter chạy và trả feedback.
- Ở State 20, `RunCommand` phụ thuộc tín hiệu comm/fault **hiện tại** mỗi scan, không chỉ trạng thái. Mất `ModuleComOk` làm `RunCommand=FALSE` dù State vẫn 20 và không có mã lỗi (O2).
- `RefreshVerified` **không** nằm trong L121; nó chỉ tham gia L126. Vì vậy `RunCommand` có thể TRUE trong khi `RwOutWord=0` nếu `RefreshVerified` rớt sau khi đã start (O10).
- Khi `ConveyorStop=TRUE` mức cao, L121 cưỡng bức `RunCommand=FALSE` ngay trong scan đó: CASE đã chọn nhánh 20 và đặt `State=30` (L91-93), nên L121 thấy `State=30` và `ConveyorStop=TRUE` → FALSE; nhánh 30 (L104) chỉ chạy ở scan kế tiếp. Ngõ ra tắt ngay trong scan chuyển tiếp.

---

## 3. Bảng test case

Cột "Đường mã" là chuỗi dòng tối thiểu chứng minh kết quả. "Pulse" = giữ TRUE đúng một scan để tạo cạnh lên; "level" = giữ mức.

| ID | Điều kiện đầu (khác baseline) | Hành động | State | ErrorCode | RunCommand | RwOutWord | Đường mã chứng minh |
|---|---|---|---:|---:|---|---:|---|
| T1 | `ConveyorEnable=FALSE` (các cờ khác bất kỳ, `State` trước đó bất kỳ) | Giữ mức `ConveyorEnable=FALSE` | 0 | 1 | FALSE | 0 | L42-47 ép `RunRequested=FALSE`, `RunCommand=FALSE`, `Busy=FALSE`, `State=0`, `ErrorCode=1`; CASE L68-120 bị bỏ qua; L125-127 luôn ghi `RwOutWord=0` → `U10\G352=0`. `LastError` không đổi (L47 không ghi `LastError`) |
| T2 | `ErrorCode=0`, `LastError=0`; không có cạnh start | Giữ `ConveyorEnable=TRUE`, `ConveyorStart=FALSE` (level) | 0 | 0 | FALSE | 0 | L42 FALSE → ELSE; L49 không có `StartEdge`; nhánh 0: L70-71 xóa `RunRequested`/`RunCommand`; L121-122 giữ FALSE; L125-127 ghi 0. Lưu ý O1: nếu `ErrorCode` đang là 1 từ lần disable trước, nhánh 0 **không** xóa nên kết quả sẽ là 1, không phải 0 |
| T3 | `ConfigVerified=FALSE`; link/station/module TRUE; `FaultInput=FALSE` | Pulse `ConveyorStart` 1 scan | 90 | 2 | FALSE | 0 | L25 tạo `StartEdge`; L49 đúng; L50 `NOT ConfigVerified` → `ErrorCode=2`; L62-66 đặt `LastError=2`, `FaultLatched=TRUE`, `State=90`; nhánh 90 L114-118 xóa lệnh, latch; L121-122 FALSE; L126-127 ghi 0 |
| T4 | `ConfigVerified=TRUE`, `RefreshVerified=FALSE` | Pulse `ConveyorStart` 1 scan | 90 | 8 | FALSE | 0 | L50 FALSE → L51 FALSE (comm OK) → L52 FALSE → L53 `NOT RefreshVerified` → `ErrorCode=8`; L62-66 latch/State 90; L121-122 FALSE; L126-127 ghi 0. (Trong simulator thuần, L52 chặn trước vì `FaultInput=TRUE`, xem mục 4) |
| T5 | `LinkOk=FALSE` hoặc `StationOk=FALSE` hoặc `ModuleComOk=FALSE`; các cờ còn lại TRUE; `FaultInput=FALSE` | Pulse `ConveyorStart` 1 scan | 90 | 3 | FALSE | 0 | L51 `NOT LinkOk OR NOT StationOk OR NOT ModuleComOk` → `ErrorCode=3`; L62-66 latch/State 90; L121-122 FALSE; L126-127 ghi 0. Ưu tiên: 3 đứng trước 4/8/7 nên `FaultInput` phải FALSE để thấy 3 |
| T6 | `FaultInput=TRUE` tại thời điểm cạnh lên (nguồn: RX7=1 hoặc RX1A=1 hoặc RX1B=0 theo L22-23); `ConfigVerified=TRUE`, `RefreshVerified=TRUE`, comm OK | Pulse `ConveyorStart` 1 scan | 90 | 4 | FALSE | 0 | L49 đúng → L50 FALSE → L51 FALSE → L52 `FaultInput OR FaultLatched` → `ErrorCode=4`; L62-66 latch/State 90; L121-122 FALSE; L126-127 ghi 0 |
| T7 | `UseSetpoint=TRUE`, `SetpointVerified=TRUE`, `SetpointRaw=50` (ngoài 100..2500), comm OK, `FaultInput=FALSE`, `RefreshVerified=TRUE` | Pulse `ConveyorStart` 1 scan | 90 | 7 | FALSE | 0 | L31-32 `SetpointValid=FALSE` → L33 `SetpointHz100=0`; L54 `UseSetpoint AND NOT SetpointValid` → `ErrorCode=7`; L62-66 latch/State 90; L121-122 FALSE; L126-127 ghi 0; L128-131 ghi `G480=0`, `G481=0`. (Biến thể: `SetpointVerified=FALSE` cũng cho 7) |
| T8 | Start hợp lệ và `FaultInput=FALSE` (cần hook ngoài simulator thuần); `RunFeedback` không bao giờ TRUE | Pulse `ConveyorStart`; sau đó giữ `ConveyorStart=FALSE`, `RunFeedback=FALSE` | Scan cạnh: 10; sau ≥500 ms: 90 | Scan cạnh: 0; sau timeout: 5 | Scan cạnh: TRUE; sau timeout: FALSE | Scan cạnh: 1; sau timeout: 0 | L49-61: `State=10`, `Busy=TRUE`, `RunRequested=TRUE`, `ErrorCode=0`; L121-122 TRUE; L126 → 1. L29 `StartTimer(IN=(State=10) AND NOT RunFeedback, PT=500ms)`; khi `StartTimerQ=TRUE`: L85-88 `RunRequested=FALSE`, `ErrorCode=5`, `State=90`; L121-122 FALSE; L126-127 ghi 0; `LastError=5` ở scan kế tiếp (L117, O9) |
| T9 | Start hợp lệ; `RunFeedback` đến trước 500 ms: `RxW0` bit0 (H0001) và bit2 (H0004) = 1, đồng thời `RxW1` bit `H0800` (RX1B ready) = 1 và RX7/RX1A = 0 để `FaultInput=FALSE` | Pulse `ConveyorStart`; sau đó đặt `RxW0=H0005`, `RxW1` bit `H0800`=1 | 20 | 0 | TRUE | 1 | L21 `RunFeedback=TRUE`; L83-84 `State=20` (giữ `RunRequested=TRUE`); CASE 20 không đổi gì khi không stop/lỗi; L121-122 TRUE; L126 → 1; L127 ghi `H0001` vào `U10\G352`. **Bắt buộc** `FaultInput=FALSE` (L22-23) vì L78 kiểm tra fault trước L83; nếu RX1B=0 thì ra 4, không ra 20 |
| T10 | Đang State 20, `RunFeedback=TRUE` | Đặt `ConveyorStop=TRUE` (level); sau đó cho `RunFeedback=FALSE` | 30 (ngay); 0 khi feedback rớt | 0 | FALSE (ngay) | 0 (ngay) | L91-93: `RunRequested=FALSE`, `State=30`; L121-122 có `(State<>30)` và `NOT ConveyorStop` → FALSE; L126-127 ghi 0. CASE đã chọn nhánh 20 trong scan đó nên nhánh 30 chạy ở scan kế tiếp: L104 `RunCommand=FALSE`; khi `NOT RunFeedback`: L105-107 `Busy=FALSE`, `State=0`. `StopTimer` L30 có IN = State 30 **và** `NOT RunFeedback`, nên trong lúc feedback còn TRUE timer không đếm (xem 3.1) |
| T11 | Đang State 30, `ConveyorStop=TRUE`, `RunFeedback` giữ TRUE liên tục | Giữ `RunFeedback=TRUE` > 2000 ms | 30 (giữ nguyên, không đổi) | 0 (không đặt) | FALSE | 0 | **Kỳ vọng "mã 6 sau 2000 ms" KHÔNG được mã hỗ trợ.** L30 `StopTimer(IN := (State=30) AND NOT RunFeedback)` chỉ đếm khi feedback **đã rớt**; nếu feedback còn TRUE thì IN=FALSE, timer không bao giờ đạt PT. L105-111: feedback còn TRUE → nhánh `ELSIF StopTimerQ` không bao giờ đúng → ở lại 30, không lỗi. Nếu feedback rớt → L105-107 về 0 ngay, cũng không lỗi. Vì vậy mã 6 là dead path; xem 3.1 |
| T12 | Đang State 20, `RunFeedback=TRUE` | Đặt `LinkOk=FALSE` (hoặc `StationOk=FALSE`) | 90 | 3 | FALSE | 0 | L94-97: `RunRequested=FALSE`, `ErrorCode=3`, `State=90`; L121-122 FALSE (cả `LinkOk`/`StationOk` và `State=90`); L126-127 ghi 0 ngay trong cùng scan |
| T13 | Đang State 90, `FaultLatched=TRUE`, `ErrorCode=2`, `LastError=2`, `Busy=FALSE`, `ConveyorStop=FALSE` | Pulse (hoặc level) `ConveyorReset=TRUE` | 0 | 0 | FALSE | 0 | L35 `ConveyorReset AND NOT Busy AND NOT ConveyorStop` → L36-39 `FaultLatched=FALSE`, `ErrorCode=0`, `LastError=0`, `State=0`; L42 FALSE → ELSE; L49 không có cạnh; nhánh 0 L70-71 xóa lệnh; L121-122 FALSE; L126-127 ghi 0. Nếu `ConveyorStop=TRUE` hoặc `Busy=TRUE`, L35 không chạy và L119 cũng chặn → vẫn ở 90 |

### 3.1. Ghi chú bắt buộc cho T11 (không được bỏ qua)

Mã nguồn đặt `StopTimer(IN := (State = 30) AND NOT RunFeedback, ...)` (L30). Vì vậy timer **chỉ đếm khi feedback đã rớt**, không đếm khi feedback còn TRUE. Nhánh State 30 (L105-108) lại kiểm tra `IF NOT RunFeedback THEN ... ELSIF StopTimerQ THEN ...`: nếu feedback rớt, nhánh đầu chuyển ngay về 0 và timer không bao giờ đạt 2000 ms. Do đó **theo đúng mã hiện tại, `ErrorCode=6` là không thể đạt tới** (dead path): feedback rớt → State 0; feedback còn → timer không chạy. Kết luận này suy ra trực tiếp từ L29-30, L105-111. T11 phải được ghi là **KHÔNG ĐẠT ĐƯỢC THEO MÃ HIỆN TẠI**, không phải "chờ 2000 ms rồi lỗi 6". Đây là phát hiện tĩnh, không phải kết quả chạy.

### 3.2. Ghi chú bổ sung (hành vi suy ra, không nằm trong 13 case tối thiểu)

| ID | Tình huống | Kết quả suy ra | Đường mã |
|---|---|---|---|
| T2b | Trước đó disable (`ErrorCode=1`), sau đó `ConveyorEnable=TRUE`, không trigger | State 0 nhưng `ErrorCode` vẫn 1 | L42-47 không chạy; L69-71 không xóa `ErrorCode`; chỉ L35-40 hoặc L56 xóa |
| T10b | `ModuleComOk` rớt khi đang State 20 | State vẫn 20, không mã lỗi, nhưng `RunCommand=FALSE`, `RwOutWord=0` | L94 chỉ kiểm tra Link/Station; L122 có `ModuleComOk`; L126 |
| T9b | `RefreshVerified` rớt khi đang State 20 | `RunCommand` vẫn TRUE, `RwOutWord=0`, không mã lỗi | L121 không chứa `RefreshVerified`; L126 |
| T13b | Reset khi `ConveyorStop=TRUE` hoặc `Busy=TRUE` | Không reset, vẫn ở 90 | L35, L119 |
| T13c | Reset khi đang disable | `ErrorCode` bị L47 đặt lại 1 ngay trong scan | L35-40 rồi L42-47 |
| T6b | Start khi `FaultLatched=TRUE` nhưng `FaultInput=FALSE` | `ErrorCode=4` (latch cũ) | L52 `FaultInput OR FaultLatched` |
| T13d | Reset ngay trong scan vừa vào State 90 từ State 10/20/30 | Có thể bị chặn 1 scan vì `Busy` còn TRUE (chưa kịp L116); reset chỉ ăn từ scan sau. Với lỗi từ khối start, reset cùng scan không ngăn được latch vì L35 chạy trước L49-66 | L35, L58, L116, L49-66 |

### 3.3. Độ ưu tiên mã lỗi tại thời điểm start

Thứ tự kiểm tra là 2 → 3 → 4 → 8 → 7 (L50-54). Vì vậy:

- `ConfigVerified=FALSE` luôn cho 2, che 3/4/8/7.
- Comm lỗi cho 3, che 4/8/7.
- Fault/latch cho 4, che 8/7.
- `RefreshVerified=FALSE` cho 8, che 7.
- Chỉ khi tất cả trên đạt mới xét 7.

Đây là lý do các test T4/T7 phải giữ `FaultInput=FALSE` và comm OK; nếu không, kết quả sẽ là 4 hoặc 3 thay vì mã mong đợi.

---

## 4. GX Simulator chứng minh được gì và không chứng minh được gì

### 4.1. Chứng minh được (trong phạm vi logic, không phải phần cứng)

- POU biên dịch/đăng ký đúng kiểu (chỉ sau khi POU được đăng ký vào chương trình; xem tài liệu §14, hiện POU chưa đăng ký). Điều kiện: simulator trả 0 cho `U10\G...` và không dừng scan; nếu truy cập BFM báo lỗi thì ngay cả T1-T3 cũng không chạy được.
- Chuỗi disable → `ErrorCode=1`, `RunCommand=FALSE`, `RwOutWord=0` (T1), vì các nhánh này không phụ thuộc BFM.
- Không trigger thì State 0, `RunCommand=FALSE`, `RwOutWord=0` (T2), **với điều kiện** `ErrorCode` khởi tạo 0 (O1).
- `ConfigVerified=FALSE` → 2 → State 90 (T3), vì L50 đứng trước mọi kiểm tra comm/fault.
- Ưu tiên mã lỗi 2→3→4→8→7 về mặt thứ tự nhánh, nếu có hook đặt được các cờ.
- Logic cạnh lên `StartEdge`/`PrevStart`, `Busy`, điều kiện reset (T13) khi đã latch bằng T3.
- Diễn biến timer TON trong miền thời gian mô phỏng **nếu** vào được State 10/30.
- Giá trị biến nội bộ `RwOutWord`; **không** chứng minh giá trị BFM thực.

### 4.2. Không chứng minh được

- Đọc/ghi thật `U10\G224`, `U10\G225`, `U10\G668`, `U10\G680`, `U10\G690`, `U10\G352`, `U10\G480`, `U10\G481` khi không có QJ61BT11N; simulator không thay thế module CC-Link.
- Mapping RX/RY/RWw, refresh, station number, tốc độ truyền, terminating resistor, `Pr.544`.
- Tác động thật của RY0 lên inverter, chiều quay, tần số, đèn/báo lỗi inverter.
- Thời gian thực 500 ms/2000 ms (phụ thuộc thời gian scan và timer của simulator).
- An toàn (E-STOP/MRS), fail-safe khi mất comm.
- Đường thành công T9 (cần `RunFeedback=TRUE` từ RX0/RX2 thật).
- T8, T10, T11, T12 (cần vào State 10/20/30, tức cần T9 hoặc hook).
- T4 (8) và T7 (7) trong simulator thuần, vì `FaultInput` luôn TRUE chặn ở L52 trước L53/L54.
- T5 (3) trong simulator thuần, vì các cờ comm đọc 0 lại được hiểu là "bình thường".
- Hành vi của `ModuleComOk`/`RefreshVerified` khi rớt giữa chừng (O2, O10) nếu không có hook.

### 4.3. Hệ quả cụ thể khi không có module CC-Link (phải nêu rõ)

Không có module QJ61BT11N, các lệnh đọc `U10\G...` trả 0 hoặc không khả dụng. Suy ra đúng theo mã:

| Biểu thức | Giá trị khi BFM đọc 0 | Dòng |
|---|---|---|
| `LinkOk := (U10\G690 = 0)` | TRUE (0 = bình thường) | L18 |
| `StationOk := (U10\G680 AND H0001) = 0` | TRUE (`0 AND 1 = 0`) | L19 |
| `ModuleComOk := (U10\G668 = 0)` | TRUE | L20 |
| `RxW0`/`RxW1` | 0 | L16-17 |
| `RunFeedback := (RxW0 AND H0005) = H0005` | FALSE | L21 |
| `FaultInput` | **TRUE** vì `(RxW1 AND H0800) = 0` | L22-23 |

Do đó:

- **T9 (đường thành công) KHÔNG THỂ thực hiện trong mô phỏng như mã hiện tại.** `RunFeedback` luôn FALSE vì RX0/RX2 đọc 0. Không có module hoặc hook mô phỏng tạm thì không có cách nào đạt State 20.
- **T8 cũng không thể**: mặc dù `RunFeedback=FALSE` là điều kiện timeout, nhưng `FaultInput=TRUE` chặn ngay tại L52 khi start, cho `ErrorCode=4` và không bao giờ vào State 10. T8 cần hook ép `FaultInput=FALSE`.
- **T4 (8) và T7 (7) không thể** trong simulator thuần: L52 (`FaultInput`) đứng trước L53/L54, nên luôn ra 4.
- **T5 (3) không thể** tạo bằng trạng thái module thật: các cờ comm đọc 0 nghĩa là "bình thường"; muốn test phải ép `LinkOk/StationOk/ModuleComOk=FALSE` bằng hook.
- **T6 chứng minh được cơ chế mã 4**, nhưng nguồn `FaultInput` là RX1B=0 do thiếu module, **không phải lỗi inverter thật**. Không được ghi nhận T6 là bằng chứng ánh xạ bit fault.
- **T1, T2, T3, T13** có thể kiểm tra trong simulator thuần (T13 sau khi latch bằng T3).
- **T10, T11, T12** không thể vì cần State 20.

Kết luận: muốn kiểm thử đầy đủ T4-T12 phải có module thật **hoặc** một hook mô phỏng tạm được ghi rõ (ví dụ thay khối L16-23 bằng biến Watch/giả lập). Mọi kết quả từ hook chỉ chứng minh logic ST, **không** chứng minh CC-Link/inverter.

---

## 5. Manifest bằng chứng cần thu thập cho mỗi case

Không case nào đã được thực thi. Bảng dưới là khuôn mẫu; mọi ô bằng chứng để trống và đánh dấu `CHƯA THỰC HIỆN`.

### 5.1. Trường bắt buộc mỗi mẫu

`Thời điểm` (đồng hồ PLC hoặc timestamp GX + wall clock), `State`, `ErrorCode`, `LastError`, `RunCommand`, `RunRequested`, `RwOutWord`, `Busy`. Ghi thêm nếu đọc được: `RxW0`, `RxW1`, `U10\G352`, `U10\G481`, thời gian scan.

| Case | Thời điểm (PLC / wall clock) | State | ErrorCode | LastError | RunCommand | RunRequested | RwOutWord | Busy | Trạng thái |
|---|---|---|---:|---:|---|---|---:|---|---|
| T1 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T2 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T3 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T4 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T5 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T6 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T7 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T8 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T9 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T10 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T11 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T12 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |
| T13 | CHƯA THỰC HIỆN | — | — | — | — | — | — | — | CHƯA THỰC HIỆN |

### 5.2. Quy trình thu mẫu (khi được phép chạy)

1. Ghi mốc "trước hành động": đủ 8 trường bắt buộc.
2. Ghi mốc "scan có cạnh/mức thay đổi": đủ 8 trường; kèm `RxW0`, `RxW1`.
3. Với T8/T11: ghi tại thời điểm timer đáng lẽ đạt PT (500/2000 ms) và ngay sau đó; ghi rõ thời gian scan để chứng minh timer đã đếm.
4. Với T9/T10/T12: ghi mỗi scan quanh lần chuyển trạng thái, không chỉ ảnh chụp cuối.
5. Ghi `U10\G352`/`U10\G481` nếu đọc được; nếu không đọc được thì ghi "không đọc được", không suy đoán giá trị.
6. Ghi `LastError` ở **scan sau** khi vào State 90 (O9), không chỉ scan lỗi đầu tiên.
7. Mọi mẫu phải kèm mã case, phiên bản `Conveyor.st`, và tên project/POU.

---

## 6. Giới hạn của tài liệu

- Toàn bộ là phân tích tĩnh; không có test nào được chạy, không có ảnh GX, không có log.
- Không xác minh phần cứng, không đo tín hiệu, không hiệu chuẩn Hz → mm/s.
- Không khẳng định POU đã biên dịch native; tài liệu §14 ghi POU chưa được đăng ký.
- Các kết luận về BFM/CC-Link dựa trên giả định mapping trong tài liệu thiết kế, vẫn ở trạng thái CHƯA XÁC MINH phần cứng.
