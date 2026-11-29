# ABS_Home: AxisMax + wBfm refactor (2026-11-25)
> **2026-11-29 — path migration:** `Docs/_backup_*` → `Docs/backups/`. Đường dẫn bên dưới giữ nguyên bản gốc; xem `Docs/MIGRATION_20261129.md`.


File: `PLC/Mitsubishi/ABS_Home.st` (GX Works2, POU `ABS_Home`, project `DATN_LINE\Robot_SCARA`).

## Nhung gi da thay doi

- So dong: **2316 -> 1975** (chi giam bang cach gop cac nhanh BFM trung lap theo truc).
- Them 2 nhan cuc bo (khai bao trong bang Local Label cua GX): `AxisMax : INT`, `wBfm : INT`.
- Bon nhanh BFM lap lai theo tung truc duoc thay bang mot dia chi goc tinh toan `wBfm`. Bay cong thuc (n = so truc 1..4):
  1. `Pr.12` (32-bit): `wBfm := 18 + 150*(n-1);`
  2. `Pr.13` (32-bit): `wBfm + 2`
  3. `Md.20` (32-bit): `wBfm := 800 + 100*(n-1);`
  4. `Md.31` (16-bit): `wBfm + 17`
  5. `Cd.3` / start No. (16-bit): `wBfm := 1500 + 100*(n-1);`
  6. `Da.6` target (32-bit): `wBfm := 2000 + 6000*(n-1) + 6;`
  7. `Cd.19` (16-bit): `1500 + 100*(n-1) + 21`
- M129 (LOAD DEFAULTS) chi con ghi tham so tho, dung `CASE CfgIdx OF` cho Mode/GearNum/LeadUm; da xoa bon chuoi `IF CfgIdx = n` ghi `+14..17` va vong checksum trong block. ScaleNum/ScaleDen, Magic `16#A5C3` va checksum `+23` nay chi do block M130 (APPLY CONFIG) tinh, chay trong cung scan nho `bApplyCfg := TRUE;` dat o cuoi M129.
- `AxisMax` thay cho literal 4 trong cac vong `FOR` va cac gioi han (`< AxisMax`, `<= AxisMax`, `> AxisMax`), tru vong khoi tao mang `FOR iAxis := 1 TO 4` (mang `diQ/diAbsPulse/bAxisFresh` van khai bao 4 phan tu).
- M127 (J3) duoc chan them `AND (AxisMax >= 3)`, M128 (J4) chan them `AND (AxisMax >= 4)`; M125/M126 (J1/J2) giu nguyen.
- GoHome bat dau o truc cao nhat dang lap: `GoHomeAxis := AxisMax` (voi `AxisMax = 2` la J2 -> J1).
- Khong thay doi khung truyen, ma loi, y nghia `M`/`D`, khong them chuyen dong moi. Header L1-61 giu nguyen.

## Backup

`Docs/_backup_20261125_pre_abs_refactor/ABS_Home.st` — 2316 dong, md5 `558f367f799df6348e37e40dedce345d`.

## Kiem chung da lam (chi offline)

- `Select-String` dem `H0, 1800,` / `H0, 1700,` / `H0, 1600,` / `H0, 1500,` = 0.
- `H0, 18,` / `H0, 168,` / `H0, 318,` / `H0, 468,` = 0.
- Khong con `ELSIF CfgIdx = 2` (chuoi `ELSIF AxisIndex = 2` con lai duy nhat la anh xa xuat `Position1..4`, khong phai nhanh dia chi).
- `(Get-Content ...).Count` = 1975 dong.
- Da doc lai thu cong tung vung da sua; bieu thuc ghep 32-bit lo/hi va ten `M`/`D`/`awCfg` khong doi so voi backup.

## CHUA XAC MINH

- GX Works2 phai them hai nhan cuc bo `AxisMax : INT` va `wBfm : INT` vao bang Local Label.
- GX Works2 phai chap nhan toan hang tu (bien word) o tham so n2 cua `FROM`/`TO`. Neu GX tu choi toan hang bien, **dung lai va bao cao**; khong khoi phuc lai bon nhanh theo truc.
- Chua chay Rebuild All 0 error / 0 warning.

## Checklist thu cong GX / trien khai (nguoi dung lam, chua thuc hien)

1. Them nhan cuc bo `AxisMax : INT`, `wBfm : INT` trong GX Local Label.
2. Dan than chuong trinh vao POU `ABS_Home`.
3. Project > Rebuild All: yeu cau Error = 0, Warning = 0.
4. PLC Parameter > Latch range: `D3000..D3095`.
5. Scan Program chi gom `ABS_Home` (khong co chuong trinh khac dung CH2).
6. MAIN giu nhanh song song `M111..M114` -> `Y10..Y13`.
7. Write to PLC `192.168.3.40` (STOP neu RUN chan ghi) -> Verify -> RUN.

## Bench test sau khi deploy

- Bam M129, doi `bCfgDirty` ve FALSE, roi bam M130.
- Ky vong: `SyncState = 50`, `AbsError = 0`, `M120 = TRUE`, `PositionValid1/2 = TRUE`, `PositionValid3/4 = FALSE`.
- Servo OFF; quay tay J1 roi J2 khoang 1 do; `U0\G800/801` va `U0\G900/901` thay doi khoang 100000.
- `U0\G18-19` va `U0\G168-169` = 27000000.
- Khong bam M123, khong phat GoHomeReq.

## Ghi chu

- Khi doi `AxisMax` thanh 4 ve sau, phai chay lai M129/M130. Trong khi `AxisMax = 2`, khoi `D3000` cua J3/J4 khong bi dong toi.
