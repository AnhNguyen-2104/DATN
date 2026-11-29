# MR-J4-A / SCARA — Bằng chứng tham số servo từ file đã lưu (2026-11-12)

- Phạm vi: phân tích chỉ đọc hai file `PLC/Mitsubishi/Servo/Scara.prm2` và `PLC/Mitsubishi/Servo/Scara.mrc2`.
- Không kết nối phần cứng, không mở GX Works, không nạp/Run PLC, không đọc/ghi servo, không build.
- Mọi giá trị dưới đây là **giá trị đang lưu trong file dự án**, không phải giá trị đọc trực tiếp từ drive.

## 1. Nhận dạng file và metadata

### 1.1 `Scara.prm2`

| Trường | Giá trị nguyên văn | Vị trí XML |
|---|---|---|
| Ứng dụng | `MELSOFT MR Configurator2` version `1.165X` | `/Root/Application/@name`, `/Root/Application/@version` |
| fileType / dataType | `USERDATA` / `PARAMETER` | `/Root/Application/fileType`, `/Root/Application/dataType` |
| Ngôn ngữ | `en` | `/Root/Application/lang` |
| Kết nối khai báo | `USB` | `/Root/Application/connection` |
| Controller/connection | rỗng (`<connection/>`) | `/Root/Application/Controller/connection` |
| Controller/type | rỗng (`<type/>`) | `/Root/Application/Controller/type` |
| Trục | `no="1"` `nameNo="1"` | `/Root/Axes/Axis` |
| ampType | `MR-J4-A` | `/Root/Axes/Axis/ampType` |
| ampBaseType | `17` | `/Root/Axes/Axis/ampBaseType` |
| ampSoftwareNo | `BCD-B46W100 (factory setting)` | `/Root/Axes/Axis/ampSoftwareNo` |
| ampOptionUnitType | `No Connection` | `/Root/Axes/Axis/ampOptionUnitType` |
| AmpType (global) | `MR-J4-A` | `/Root/PARAMETER/AmpType` |
| AmpTypeName | `MR-J4-A (-RJ) Standard` | `/Root/PARAMETER/AmpTypeName` |

Ghi chú: `ampSoftwareNo` được ghi nguyên văn kèm chuỗi `(factory setting)`; không suy diễn đây là phiên bản firmware đang chạy trên drive.

### 1.2 `Scara.mrc2` — nhận dạng từ header

- 8 byte đầu: `D0 CF 11 E0 A1 B1 1A E1` → **Microsoft Compound File Binary (OLE2 structured storage)**, không phải XML.
- Sector 512 byte, mini-sector 64 byte; không có XML declaration tại offset 0, nên **không đọc được trực tiếp như XML**.
- Các stream bên trong: `Root Entry`, `checkout.xml`, `dataprotection.xml`, `history.xml`, `label.xml`, `labellink.xml`, `Project.mr2` (0 byte), `projectdatalist.xml`, `projectlist.xml`, `securitylevel.xml`, `storedhistory.xml`, `user.xml`, `_hdb`.
- Các stream XML nhúng là .NET `diffgr:diffgram` (DataSet), không phải nội dung tham số servo.
- Tham chiếu dữ liệu dự án: `Scara.prj`, `systemData.bin`, `AxisData.bin` (71 286 byte), `GenericData.bin` — dạng nhị phân, không có tên tham số `PA/PC` dạng văn bản.

## 2. Các tham số được yêu cầu

Cột `value` là trường thứ 4 của dòng CSV trong `/Root/PARAMETER/Parameters`. Với tham số kiểu `Hex`, chuỗi được lưu là 4 chữ số hex (ví dụ `0010` = 0x0010).

| Tham số | Giá trị lưu | Tên trong file | Nguồn (file + XML path) | Độ tin cậy |
|---|---|---|---|---|
| PA01 | `1000` | Operation mode | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 673 | Cao (trích trực tiếp) |
| PA02 | `0000` | Regenerative option | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 674 | Cao (trích trực tiếp) |
| PA03 | `0002` | Absolute position detection system | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 675 | Cao (trích trực tiếp) |
| PA04 | `2000` | Function selection A-1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 676 | Cao (trích trực tiếp) |
| PA08 | `0001` | Auto tuning mode | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 680 | Cao (trích trực tiếp) |
| PA09 | `16` | Auto tuning response | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 681 | Cao (trích trực tiếp) |
| PC20 | `0` | Station number setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 788 | Cao (trích trực tiếp) |
| PC21 | `0010` | RS-422 Communication function selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 789 | Cao (trích trực tiếp) |
| PC22 | `0000` | Function selection C-1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 790 | Cao (trích trực tiếp) |
| PC23 | `0000` | Function selection C-2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 791 | Cao (trích trực tiếp) |
| PC24 | `0000` | Function selection C-3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 792 | Cao (trích trực tiếp) |
| PC25 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 793 | Cao (trích trực tiếp) |

Giá trị thập phân tương ứng của các tham số kiểu Hex trong bảng trên:

| Tham số | Chuỗi lưu | Giá trị nguyên (thập phân) |
|---|---|---|
| PA01 | `1000` | 4096 |
| PA02 | `0000` | 0 |
| PA03 | `0002` | 2 |
| PA04 | `2000` | 8192 |
| PA08 | `0001` | 1 |
| PC21 | `0010` | 16 |
| PC22 | `0000` | 0 |
| PC23 | `0000` | 0 |
| PC24 | `0000` | 0 |
| PC25 | `0000` | 0 |

### 2.1 Diễn giải PA03 theo manual (không suy diễn bit)

PA03 = `0002` (Hex) → nguyên `2` thập phân. Trang 12.1.4 của MR-J4 Servo Amplifier Instruction Manual định nghĩa [Pr. PA03] là **lựa chọn hệ thống phát hiện vị trí tuyệt đối**:

- `0`: Disabled (incremental system)
- `1`: Enabled (absolute position detection system by DIO)
- `2`: Enabled (absolute position detection system by communication-based), khả dụng từ software version A3 trở lên

Vì vậy giá trị đã lưu `0002` tương ứng lựa chọn `2` — ABS theo giao tiếp. Manual mô tả đây là một **lựa chọn 0/1/2**, không đưa ra bit-field; tài liệu này không tự tạo phân rã bit.

> **Cảnh báo:** đây là giá trị như đã lưu trong file, **không phải đọc live từ drive**.

## 3. Danh sách đầy đủ PA/PB/PC/PD/PE

Tổng cộng 288 dòng: PA=32, PB=64, PC=80, PD=48, PE=64. Tất cả đều có đủ 6 trường `Number,Symbol,Name,Value,Unit,Range`.

| Tham số | Giá trị | Tên | Nguồn | Độ tin cậy |
|---|---|---|---|---|
| PA01 | `1000` | Operation mode | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 673 | Cao |
| PA02 | `0000` | Regenerative option | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 674 | Cao |
| PA03 | `0002` | Absolute position detection system | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 675 | Cao |
| PA04 | `2000` | Function selection A-1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 676 | Cao |
| PA05 | `10000` | Number of command input pulses per revolution | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 677 | Cao |
| PA06 | `1` | Elec. gear numerator (Cmd. pls. mult. factor num.) | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 678 | Cao |
| PA07 | `1` | Elec. gear denominator (Cmd. pls. mult. factor den.) | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 679 | Cao |
| PA08 | `0001` | Auto tuning mode | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 680 | Cao |
| PA09 | `16` | Auto tuning response | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 681 | Cao |
| PA10 | `100` | In-position range | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 682 | Cao |
| PA11 | `100.0` | Forward rotation torque limit | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 683 | Cao |
| PA12 | `100.0` | Reverse rotation torque limit | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 684 | Cao |
| PA13 | `0000` | Command pulse input status | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 685 | Cao |
| PA14 | `0` | Rotation direction selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 686 | Cao |
| PA15 | `10000` | Encoder output pulse | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 687 | Cao |
| PA16 | `1` | Encoder output pulse 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 688 | Cao |
| PA17 | `0000` | Servo motor series setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 689 | Cao |
| PA18 | `0000` | Servo motor type setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 690 | Cao |
| PA19 | `00AA` | Parameter block | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 691 | Cao |
| PA20 | `0000` | Tough drive setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 692 | Cao |
| PA21 | `1001` | Function selection A-3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 693 | Cao |
| PA22 | `0000` | Position control structure selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 694 | Cao |
| PA23 | `0000` | Drive recorder arbitrary alarm trigger setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 695 | Cao |
| PA24 | `0000` | Function selection A-4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 696 | Cao |
| PA25 | `0` | One-touch tuning - Overshoot permissible level | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 697 | Cao |
| PA26 | `0000` | Function selection A-5 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 698 | Cao |
| PA27 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 699 | Cao |
| PA28 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 700 | Cao |
| PA29 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 701 | Cao |
| PA30 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 702 | Cao |
| PA31 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 703 | Cao |
| PA32 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 704 | Cao |
| PB01 | `0000` | Adaptive tuning mode (Adaptive filter II) | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 705 | Cao |
| PB02 | `0000` | Vib. supp. ctrl. tuning mode (Adv. vib. supp. ctrl. II) | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 706 | Cao |
| PB03 | `0` | Pos. cmd. accel./decel. time const. (Pos. smoothing) | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 707 | Cao |
| PB04 | `0` | Feed forward gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 708 | Cao |
| PB05 | `500` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 709 | Cao |
| PB06 | `10.80` | Load inertia moment ratio | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 710 | Cao |
| PB07 | `14.0` | Model loop gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 711 | Cao |
| PB08 | `35.0` | Position loop gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 712 | Cao |
| PB09 | `1123` | Speed loop gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 713 | Cao |
| PB10 | `35.7` | Speed integral compensation | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 714 | Cao |
| PB11 | `980` | Speed differential compensation | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 715 | Cao |
| PB12 | `0` | Overshoot amount compensation | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 716 | Cao |
| PB13 | `4500` | Machine resonance suppression filter 1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 717 | Cao |
| PB14 | `0000` | Notch shape selection 1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 718 | Cao |
| PB15 | `4500` | Machine resonance suppression filter 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 719 | Cao |
| PB16 | `0000` | Notch shape selection 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 720 | Cao |
| PB17 | `0102` | Shaft resonance suppression filter | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 721 | Cao |
| PB18 | `3141` | Low-pass filter setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 722 | Cao |
| PB19 | `100.0` | Vib. supp. ctrl. 1 - Vibration frequency | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 723 | Cao |
| PB20 | `100.0` | Vib. supp. ctrl. 1 - Resonance frequency | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 724 | Cao |
| PB21 | `0.00` | Vib. supp. ctrl. 1 - Vibration frequency damping | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 725 | Cao |
| PB22 | `0.00` | Vib. supp. ctrl. 1 - Resonance frequency damping | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 726 | Cao |
| PB23 | `0000` | Low-pass filter selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 727 | Cao |
| PB24 | `0000` | Slight vibration suppression control | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 728 | Cao |
| PB25 | `0000` | Function selection B-1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 729 | Cao |
| PB26 | `0000` | Gain changing function | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 730 | Cao |
| PB27 | `10` | Gain changing condition | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 731 | Cao |
| PB28 | `1` | Gain changing time constant | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 732 | Cao |
| PB29 | `7.00` | Gain changing - Load inertia moment ratio | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 733 | Cao |
| PB30 | `0.0` | Gain changing position loop gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 734 | Cao |
| PB31 | `0` | Gain changing speed loop gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 735 | Cao |
| PB32 | `0.0` | Gain changing speed integral compensation | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 736 | Cao |
| PB33 | `0.0` | Vib. supp. ctrl. 1 - Vib. frq. after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 737 | Cao |
| PB34 | `0.0` | Vib. supp. ctrl. 1 - Res. frq. after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 738 | Cao |
| PB35 | `0.00` | Vib. supp. ctrl. 1 - Vib. frq. damping after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 739 | Cao |
| PB36 | `0.00` | Vib. supp. ctrl. 1 - Res. frq. damping after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 740 | Cao |
| PB37 | `1600` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 741 | Cao |
| PB38 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 742 | Cao |
| PB39 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 743 | Cao |
| PB40 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 744 | Cao |
| PB41 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 745 | Cao |
| PB42 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 746 | Cao |
| PB43 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 747 | Cao |
| PB44 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 748 | Cao |
| PB45 | `0000` | Command notch filter | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 749 | Cao |
| PB46 | `4500` | Machine resonance suppression filter 3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 750 | Cao |
| PB47 | `0000` | Notch shape selection 3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 751 | Cao |
| PB48 | `4500` | Machine resonance suppression filter 4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 752 | Cao |
| PB49 | `0000` | Notch shape selection 4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 753 | Cao |
| PB50 | `4500` | Machine resonance suppression filter 5 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 754 | Cao |
| PB51 | `0000` | Notch shape selection 5 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 755 | Cao |
| PB52 | `100.0` | Vib. supp. ctrl. 2 - Vibration frequency | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 756 | Cao |
| PB53 | `100.0` | Vib. supp. ctrl. 2 - Resonance frequency | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 757 | Cao |
| PB54 | `0.00` | Vib. supp. ctrl. 2 - Vibration frequency damping | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 758 | Cao |
| PB55 | `0.00` | Vib. supp. ctrl. 2 - Resonance frequency damping | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 759 | Cao |
| PB56 | `0.0` | Vib. supp. ctrl. 2 - Vib. frq. after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 760 | Cao |
| PB57 | `0.0` | Vib. supp. ctrl. 2 - Res. frq. after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 761 | Cao |
| PB58 | `0.00` | Vib. supp. ctrl. 2 - Vib. frq. damping after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 762 | Cao |
| PB59 | `0.00` | Vib. supp. ctrl. 2 - Res. frq. damping after gain chng | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 763 | Cao |
| PB60 | `0.0` | Gain changing model loop gain | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 764 | Cao |
| PB61 | `0.0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 765 | Cao |
| PB62 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 766 | Cao |
| PB63 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 767 | Cao |
| PB64 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 768 | Cao |
| PC01 | `0` | Accel. time constant | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 769 | Cao |
| PC02 | `0` | Decel. time constant | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 770 | Cao |
| PC03 | `0` | S-pattern accel./decel. time const. | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 771 | Cao |
| PC04 | `0` | Torque command time constant | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 772 | Cao |
| PC05 | `100` | Internal spd. cmd. 1/limit 1/Auto operation spd. 1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 773 | Cao |
| PC06 | `500` | Internal spd. cmd. 2/limit 2/Auto operation spd. 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 774 | Cao |
| PC07 | `1000` | Internal spd. cmd. 3/limit 3/Manual operation spd. 1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 775 | Cao |
| PC08 | `200` | Internal speed command 4/Internal speed limit 4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 776 | Cao |
| PC09 | `300` | Internal speed command 5/Internal speed limit 5 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 777 | Cao |
| PC10 | `500` | Internal speed command 6/Internal speed limit 6 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 778 | Cao |
| PC11 | `800` | Internal speed command 7/Internal speed limit 7 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 779 | Cao |
| PC12 | `0` | Analog speed command maximum speed | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 780 | Cao |
| PC13 | `100.0` | Analog torque command maximum output | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 781 | Cao |
| PC14 | `0000` | Analog monitor 1 output | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 782 | Cao |
| PC15 | `0001` | Analog monitor 2 output | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 783 | Cao |
| PC16 | `0` | Electromagnetic brake sequence output | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 784 | Cao |
| PC17 | `50` | Zero speed | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 785 | Cao |
| PC18 | `0000` | Alarm history clear | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 786 | Cao |
| PC19 | `0000` | Encoder output pulse selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 787 | Cao |
| PC20 | `0` | Station number setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 788 | Cao |
| PC21 | `0010` | RS-422 Communication function selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 789 | Cao |
| PC22 | `0000` | Function selection C-1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 790 | Cao |
| PC23 | `0000` | Function selection C-2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 791 | Cao |
| PC24 | `0000` | Function selection C-3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 792 | Cao |
| PC25 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 793 | Cao |
| PC26 | `0000` | Function selection C-5 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 794 | Cao |
| PC27 | `0000` | Function selection C-6 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 795 | Cao |
| PC28 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 796 | Cao |
| PC29 | `0000` | Function selection C-8 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 797 | Cao |
| PC30 | `0` | Acceleration time constant 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 798 | Cao |
| PC31 | `0` | Deceleration time constant 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 799 | Cao |
| PC32 | `1` | Command input pulse multiplication numerator 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 800 | Cao |
| PC33 | `1` | Command input pulse multiplication numerator 3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 801 | Cao |
| PC34 | `1` | Command input pulse multiplication numerator 4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 802 | Cao |
| PC35 | `100.0` | Internal torque limit 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 803 | Cao |
| PC36 | `0000` | Status display selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 804 | Cao |
| PC37 | `0` | Analog speed command offset | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 805 | Cao |
| PC38 | `0` | Analog torque command offset | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 806 | Cao |
| PC39 | `0` | Analog monitor 1 offset | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 807 | Cao |
| PC40 | `0` | Analog monitor 2 offset | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 808 | Cao |
| PC41 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 809 | Cao |
| PC42 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 810 | Cao |
| PC43 | `0` | Error excessive alarm detection level | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 811 | Cao |
| PC44 | `0000` | Function selection C-9 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 812 | Cao |
| PC45 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 813 | Cao |
| PC46 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 814 | Cao |
| PC47 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 815 | Cao |
| PC48 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 816 | Cao |
| PC49 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 817 | Cao |
| PC50 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 818 | Cao |
| PC51 | `100` | Forced stop deceleration time constant | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 819 | Cao |
| PC52 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 820 | Cao |
| PC53 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 821 | Cao |
| PC54 | `0` | Vertical ax.freefall prevention compensation amount | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 822 | Cao |
| PC55 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 823 | Cao |
| PC56 | `100` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 824 | Cao |
| PC57 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 825 | Cao |
| PC58 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 826 | Cao |
| PC59 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 827 | Cao |
| PC60 | `0000` | Function selection C-D | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 828 | Cao |
| PC61 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 829 | Cao |
| PC62 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 830 | Cao |
| PC63 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 831 | Cao |
| PC64 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 832 | Cao |
| PC65 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 833 | Cao |
| PC66 | `0` | Mark detection range+ | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 834 | Cao |
| PC67 | `0` | Mark detection range+ | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 835 | Cao |
| PC68 | `0` | Mark detection range- | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 836 | Cao |
| PC69 | `0` | Mark detection range- | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 837 | Cao |
| PC70 | `0` | Modbus-RTU Communication station number setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 838 | Cao |
| PC71 | `0000` | Function selection C-F selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 839 | Cao |
| PC72 | `0000` | Function selection C-G selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 840 | Cao |
| PC73 | `0` | Error excessive warning level | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 841 | Cao |
| PC74 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 842 | Cao |
| PC75 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 843 | Cao |
| PC76 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 844 | Cao |
| PC77 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 845 | Cao |
| PC78 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 846 | Cao |
| PC79 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 847 | Cao |
| PC80 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 848 | Cao |
| PD01 | `0000` | Input signal automatic on selection 1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 849 | Cao |
| PD02 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 850 | Cao |
| PD03 | `0202` | Input device selection 1L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 851 | Cao |
| PD04 | `0202` | Input device selection 1H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 852 | Cao |
| PD05 | `2100` | Input device selection 2L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 853 | Cao |
| PD06 | `2021` | Input device selection 2H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 854 | Cao |
| PD07 | `0704` | Input device selection 3L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 855 | Cao |
| PD08 | `0707` | Input device selection 3H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 856 | Cao |
| PD09 | `0805` | Input device selection 4L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 857 | Cao |
| PD10 | `0808` | Input device selection 4H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 858 | Cao |
| PD11 | `0303` | Input device selection 5L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 859 | Cao |
| PD12 | `3803` | Input device selection 5H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 860 | Cao |
| PD13 | `2006` | Input device selection 6L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 861 | Cao |
| PD14 | `3920` | Input device selection 6H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 862 | Cao |
| PD15 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 863 | Cao |
| PD16 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 864 | Cao |
| PD17 | `0A0A` | Input device selection 8L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 865 | Cao |
| PD18 | `0A00` | Input device selection 8H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 866 | Cao |
| PD19 | `0B0B` | Input device selection 9L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 867 | Cao |
| PD20 | `0B00` | Input device selection 9H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 868 | Cao |
| PD21 | `2323` | Input device selection 10L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 869 | Cao |
| PD22 | `2B23` | Input device selection 10H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 870 | Cao |
| PD23 | `0004` | Output device selection 1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 871 | Cao |
| PD24 | `000C` | Output device selection 2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 872 | Cao |
| PD25 | `0004` | Output device selection 3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 873 | Cao |
| PD26 | `0007` | Output device selection 4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 874 | Cao |
| PD27 | `0003` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 875 | Cao |
| PD28 | `0002` | Output device selection 6 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 876 | Cao |
| PD29 | `0004` | Input filter setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 877 | Cao |
| PD30 | `0000` | Function selection D-1 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 878 | Cao |
| PD31 | `0000` | Function selection D-2 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 879 | Cao |
| PD32 | `0000` | Function selection D-3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 880 | Cao |
| PD33 | `0000` | Function selection D-4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 881 | Cao |
| PD34 | `0000` | Function selection D-5 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 882 | Cao |
| PD35 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 883 | Cao |
| PD36 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 884 | Cao |
| PD37 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 885 | Cao |
| PD38 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 886 | Cao |
| PD39 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 887 | Cao |
| PD40 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 888 | Cao |
| PD41 | `0000` | Input signal automatic on selection 3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 889 | Cao |
| PD42 | `0000` | Input signal automatic on selection 4 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 890 | Cao |
| PD43 | `0000` | Input device selection 11L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 891 | Cao |
| PD44 | `0000` | Input device selection 11H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 892 | Cao |
| PD45 | `0000` | Input device selection 12L | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 893 | Cao |
| PD46 | `0000` | Input device selection 12H | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 894 | Cao |
| PD47 | `0000` | Output device selection 7 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 895 | Cao |
| PD48 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 896 | Cao |
| PE01 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 897 | Cao |
| PE02 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 898 | Cao |
| PE03 | `0003` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 899 | Cao |
| PE04 | `1` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 900 | Cao |
| PE05 | `1` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 901 | Cao |
| PE06 | `400` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 902 | Cao |
| PE07 | `100` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 903 | Cao |
| PE08 | `10` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 904 | Cao |
| PE09 | `0` | Level for Thermal overload warning 6 during operation | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 905 | Cao |
| PE10 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 906 | Cao |
| PE11 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 907 | Cao |
| PE12 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 908 | Cao |
| PE13 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 909 | Cao |
| PE14 | `0111` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 910 | Cao |
| PE15 | `20` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 911 | Cao |
| PE16 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 912 | Cao |
| PE17 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 913 | Cao |
| PE18 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 914 | Cao |
| PE19 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 915 | Cao |
| PE20 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 916 | Cao |
| PE21 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 917 | Cao |
| PE22 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 918 | Cao |
| PE23 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 919 | Cao |
| PE24 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 920 | Cao |
| PE25 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 921 | Cao |
| PE26 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 922 | Cao |
| PE27 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 923 | Cao |
| PE28 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 924 | Cao |
| PE29 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 925 | Cao |
| PE30 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 926 | Cao |
| PE31 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 927 | Cao |
| PE32 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 928 | Cao |
| PE33 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 929 | Cao |
| PE34 | `1` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 930 | Cao |
| PE35 | `1` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 931 | Cao |
| PE36 | `0.0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 932 | Cao |
| PE37 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 933 | Cao |
| PE38 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 934 | Cao |
| PE39 | `20` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 935 | Cao |
| PE40 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 936 | Cao |
| PE41 | `0000` | Function selection E-3 | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 937 | Cao |
| PE42 | `0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 938 | Cao |
| PE43 | `0.0` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 939 | Cao |
| PE44 | `0` | Lost motion positive side compen. value sel. | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 940 | Cao |
| PE45 | `0` | Lost motion negative side compen. value sel. | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 941 | Cao |
| PE46 | `0` | Lost motion filter setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 942 | Cao |
| PE47 | `0` | Torque offset | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 943 | Cao |
| PE48 | `0000` | Lost motion compensation function selection | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 944 | Cao |
| PE49 | `0` | Lost motion compensation timing | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 945 | Cao |
| PE50 | `0` | Lost motion compensation dead zone | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 946 | Cao |
| PE51 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 947 | Cao |
| PE52 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 948 | Cao |
| PE53 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 949 | Cao |
| PE54 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 950 | Cao |
| PE55 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 951 | Cao |
| PE56 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 952 | Cao |
| PE57 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 953 | Cao |
| PE58 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 954 | Cao |
| PE59 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 955 | Cao |
| PE60 | `0000` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 956 | Cao |
| PE61 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 957 | Cao |
| PE62 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 958 | Cao |
| PE63 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 959 | Cao |
| PE64 | `0.00` | For manufacturer setting | Scara.prm2 · `/Root/PARAMETER/Parameters` · dòng 960 | Cao |

## 4. Timestamp / serial / dấu vết kết nối trong `Scara.prm2`

| Hạng mục | Kết quả | Nguyên văn |
|---|---|---|
| Timestamp trong XML | KHÔNG CÓ TRONG FILE | `<WritTime><UnitSerialID/></WritTime>` (rỗng) |
| Serial drive | KHÔNG CÓ TRONG FILE | `<UnitSerialID/>` rỗng |
| Dấu vết kết nối | CÓ (chỉ khai báo giao diện) | `<connection>USB</connection>` |
| Controller kết nối | KHÔNG CÓ TRONG FILE | `<connection/>`, `<type/>` rỗng |

Không có ngày giờ, số serial hay thông tin vị trí nào khác trong nội dung XML. Ngoài nội dung XML, hệ thống tệp ghi nhận `Scara.prm2` có mtime `2026-11-11 13:28:33 +07:00`; đây là metadata filesystem, **không phải** bằng chứng bên trong file về thời điểm lưu.

## 5. Đối chiếu `Scara.mrc2` với `Scara.prm2`

- `Scara.mrc2` là OLE2/CFB; không có tên tham số `PA03`, `PC20`, `PC21`, `*ABS`, `*SOP`, `19200` ở cả UTF-16LE lẫn ASCII (0 lần xuất hiện).
- Metadata trục **trùng khớp**: chuỗi `Axis1`, `MR-J4-A`, `No Connection`, `BCD-B46W100 (factory setting)` xuất hiện trong `Scara.mrc2` và khớp `/Root/Axes/Axis` của `Scara.prm2`.
- Giá trị tham số `PA/PC` **không đọc được** từ các stream XML; dữ liệu nằm trong `AxisData.bin` nhị phân, không có nhãn tham số. Vì vậy không thể khẳng định trùng hay mâu thuẫn giá trị.
- Timestamp nhúng trong `history.xml` của `Scara.mrc2`: `dtCreateDate`/`dtUpdateDate` = `2026-11-11T18:22:51.265303+07:00` … `2026-11-11T18:22:51.3175164+07:00`; mtime filesystem `2026-11-11 18:22:51 +07:00`. Khác thời điểm mtime của `.prm2` (13:28:33), nên không thể coi hai lần lưu là cùng một thời điểm.

Kết luận đối chiếu: **KHÔNG ĐỦ DỮ LIỆU** để so sánh giá trị tham số; chỉ xác nhận trùng metadata model/software number.

## 6. Giới hạn

- Đây là **giá trị như đã lưu trong file dự án** (`Scara.prm2`), không phải giá trị đọc live từ servo amplifier.
- Không có bước nào trong tài liệu này xác minh phần cứng, firmware thực tế, hay trạng thái vận hành của drive.
- Không có nội dung nào trong tài liệu này cho phép ghi, nạp hoặc thay đổi bất kỳ tham số servo nào.
- `ampSoftwareNo` `BCD-B46W100 (factory setting)` chỉ là chuỗi lưu trong file; không đủ để kết luận drive đang chạy firmware A3 trở lên.
- `Scara.mrc2` không cung cấp giá trị tham số dạng đọc được; mọi suy luận từ `AxisData.bin` sẽ là suy đoán và không được đưa vào tài liệu này.

## 7. Đối chiếu với ABS socket test

Giả định của bài test: servo dùng ABS qua serial, station `0`, baud `19200`.

| Tham số | Giá trị lưu | Đối chiếu giả định | Lý do (giới hạn trong giá trị + nhãn manual) |
|---|---|---|---|
| PA03 | `0002` = 2 | **KHỚP** | Manual 12.1.4: `2` = ABS enabled by communication-based, đúng hướng "ABS qua serial". Điều kiện firmware A3+ **KHÔNG ĐỦ DỮ LIỆU** để xác nhận từ chuỗi `BCD-B46W100 (factory setting)`. |
| PC20 | `0` | **KHỚP** | Manual: Station No. setting, dải 0–31; giá trị lưu `0` đúng station 0. |
| PC21 | `0010` (Hex) | **KHỚP** | Manual: `_ _ x _` là chọn baud, `1` = 19200 bps; `0010` có nibble hàng 16^1 = 1. Nibble `_ x _ _` (response delay) = 0 → disabled; manual định nghĩa delay là trường riêng, không mâu thuẫn giả định baud. |

Lưu ý: các kết luận "KHỚP" chỉ là đối chiếu **giá trị đã lưu** với giả định của bài test; không xác nhận drive đang chạy đúng các giá trị đó tại thời điểm test.

## 8. Tóm tắt ngắn

- `Scara.prm2`: MR-J4-A, ampSoftwareNo `BCD-B46W100 (factory setting)`, connection `USB`, không có timestamp/serial trong XML.
- PA03 = `0002` (2), PC20 = `0`, PC21 = `0010` (0x0010; baud 19200, response delay disabled).
- `Scara.mrc2`: OLE2/CFB, metadata trục trùng `.prm2`, nhưng không có giá trị tham số đọc được → KHÔNG ĐỦ DỮ LIỆU để đối chiếu giá trị.

_Tài liệu chỉ đọc; không thay đổi file nào khác._
