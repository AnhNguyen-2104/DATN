# Quy tắc địa chỉ module U8/U10 — Q06UDEH (2026-11-12)

## 1. Quy tắc

`Un = start XY (hex) / 16`. `Un` là tiền tố buffer memory (`Un\Gxxxx`), không phải label.
Sai một bậc `U` vẫn biên dịch được nhưng đọc/ghi buffer của module khác — không có lỗi cú pháp, chỉ sai dữ liệu.

## 2. Sơ đồ rack và giá trị U

| # | Module | Start XY (hex) | Un | Vai trò |
|---:|---|---:|---:|---|
| 1 | QD75D4 | `0000` | `U0` | Motion 4 trục |
| 2 | QY42P | `0020` | `U2` | Digital output |
| 3 | QX41 | `0060` | `U6` | Digital input |
| 4 | QJ71C24N | `0080` | `U8` | Serial CH2 cho ABS MR-J4-A |
| 5 | QJ61BT11N | `0100` | `U10` | CC-Link master cho inverter conveyor |

Kiểm tra: `0080h = 128`, `128/16 = 8` → `U8`; `0100h = 256`, `256/16 = 16` → `U10`.

## 3. POU nào dùng module nào

| POU | Module | Un | BFM tiêu biểu |
|---|---|---:|---|
| `PLC/Mitsubishi/ABS_Home.st` | QJ71C24N CH2 | `U8` | `G610`, `G611`, `G310`, `G324`, `G325`, `G328`, `G307`, `G333`, `G447`, `G448`, `G449`, `G2560` |
| `PLC/Mitsubishi/Conveyor.st` | QJ61BT11N | `U10` | `G224`, `G225`, `G352`, `G480`, `G481`, `G668`, `G680`, `G690` |

`ABS_Home` không dùng `U10`; `Conveyor` không dùng `U8`.
Lỗi thường gặp: giả định C24 là `U10` vì "module thứ 5". `U` lấy từ start XY, không lấy từ thứ tự slot.

## 4. Cách xác minh start XY trong GX Works2

| Cách | Nội dung |
|---|---|
| Intelligent Function Module tree | Hiển thị `0000:QD75D4`, `0080:QJ71C24N`; số trước dấu `:` là start XY hex |
| CC-Link | Network Parameter → module configuration; QJ61BT11N khai báo start I/O `0100` |
| I/O Assignment | Bảng I/O assignment của PLC cho start XY từng slot |

Đối chiếu chéo: `ABS_Home.st` chỉ có `U8\G...`, `Conveyor.st` chỉ có `U10\G...`.
Tài liệu này chỉ ghi quy tắc địa chỉ; không có hành vi phần cứng nào được kiểm chứng.
