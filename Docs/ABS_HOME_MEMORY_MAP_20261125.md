# ABS_Home memory map (2026-11-25)

Pham vi: project `DATN_LINE\Robot_SCARA`, POU `ABS_Home` (Program [ST]), CPU `Q06UDEHCPU`, duong truyen `Host-192.168.3.40`.
Tai lieu nay chot ban do bo nho sau refactor `AxisMax`/`wBfm` (source `PLC/Mitsubishi/ABS_Home.st`, 1975 dong, md5 `169a7d10d46c71571e70d8207539ed4e`). Khong co thao tac GX/PLC nao duoc thuc hien khi viet.

## 1. Quyet dinh

| Vung | Dia chi | Latched | Ghi chu |
|---|---|---|---|
| `awCfg` (config 4 truc x 24 word) | **D3000..D3095** | **CO** (PLC Parameter latch range `D3000`, 96 points) | Device tuong minh trong CSV nhap nhan, khong auto-assign |
| Auto-assign word VAR | **D6144..D12287** (6144 points) | KHONG | Phai clear truoc RUN |
| Auto-assign bit VAR | **M4096..M8191** (4096 points) | KHONG | Phai clear truoc RUN |
| Interface coil co dinh | `M111..M114`, `M120..M123`, `M129..M131` | KHONG | Device literal trong ST, khong nam trong pool auto |

`awCfg` la label duy nhat co Device/Address tuong minh (`"D"`/`"3000"`); moi label con lai de GX auto-assign vao hai pool tren.

## 2. Config block `awCfg` = D3000..D3095

4 khoi x 24 word. Khoi truc n dat tai `D3000 + 24*(n-1)`; offset trong bang la offset word trong khoi (dung nhu header source `+0..+23`).

### J1: D3000..D3023

| Address | Tag | Meaning |
|---|---|---|
| D3000 | `ABS_J1_MODE` | axis mode: 0 rotary-wrap, 1 linear, 2 rotary no-wrap |
| D3001 | `ABS_J1_STATION` | MR-J4 station 0..9 used in the ABS frame |
| D3002 | `ABS_J1_PULSES_LO` | 32-bit MotorPulsesPerRev low word |
| D3003 | `ABS_J1_PULSES_HI` | 32-bit MotorPulsesPerRev high word |
| D3004 | `ABS_J1_GEARNUM_LO` | 32-bit GearNum low word |
| D3005 | `ABS_J1_GEARNUM_HI` | 32-bit GearNum high word |
| D3006 | `ABS_J1_GEARDEN_LO` | 32-bit GearDen low word |
| D3007 | `ABS_J1_GEARDEN_HI` | 32-bit GearDen high word |
| D3008 | `ABS_J1_LEAD_LO` | 32-bit LeadUm low word |
| D3009 | `ABS_J1_LEAD_HI` | 32-bit LeadUm high word |
| D3010 | `ABS_J1_ZEROPULSE_LO` | 32-bit ZeroPulse low word |
| D3011 | `ABS_J1_ZEROPULSE_HI` | 32-bit ZeroPulse high word |
| D3012 | `ABS_J1_HOME_LO` | 32-bit HomeValue low word |
| D3013 | `ABS_J1_HOME_HI` | 32-bit HomeValue high word |
| D3014 | `ABS_J1_SCALENUM_LO` | 32-bit ScaleNum low word (M130) |
| D3015 | `ABS_J1_SCALENUM_HI` | 32-bit ScaleNum high word (M130) |
| D3016 | `ABS_J1_SCALEDEN_LO` | 32-bit ScaleDen low word (M130) |
| D3017 | `ABS_J1_SCALEDEN_HI` | 32-bit ScaleDen high word (M130) |
| D3018 | `ABS_J1_LASTABS_LO` | 32-bit last ABS pulse low word |
| D3019 | `ABS_J1_LASTABS_HI` | 32-bit last ABS pulse high word |
| D3020 | `ABS_J1_STATUS` | config status: 0 init, 1 OK, 2 fault |
| D3021 | `ABS_J1_ERROR` | last config/conversion error code |
| D3022 | `ABS_J1_MAGIC` | block-valid marker 16#A5C3 (-23101) |
| D3023 | `ABS_J1_CHECKSUM` | sum of +0..+17 plus Magic, mod 65536 |

### J2: D3024..D3047

| Address | Tag | Meaning |
|---|---|---|
| D3024 | `ABS_J2_MODE` | axis mode: 0 rotary-wrap, 1 linear, 2 rotary no-wrap |
| D3025 | `ABS_J2_STATION` | MR-J4 station 0..9 used in the ABS frame |
| D3026 | `ABS_J2_PULSES_LO` | 32-bit MotorPulsesPerRev low word |
| D3027 | `ABS_J2_PULSES_HI` | 32-bit MotorPulsesPerRev high word |
| D3028 | `ABS_J2_GEARNUM_LO` | 32-bit GearNum low word |
| D3029 | `ABS_J2_GEARNUM_HI` | 32-bit GearNum high word |
| D3030 | `ABS_J2_GEARDEN_LO` | 32-bit GearDen low word |
| D3031 | `ABS_J2_GEARDEN_HI` | 32-bit GearDen high word |
| D3032 | `ABS_J2_LEAD_LO` | 32-bit LeadUm low word |
| D3033 | `ABS_J2_LEAD_HI` | 32-bit LeadUm high word |
| D3034 | `ABS_J2_ZEROPULSE_LO` | 32-bit ZeroPulse low word |
| D3035 | `ABS_J2_ZEROPULSE_HI` | 32-bit ZeroPulse high word |
| D3036 | `ABS_J2_HOME_LO` | 32-bit HomeValue low word |
| D3037 | `ABS_J2_HOME_HI` | 32-bit HomeValue high word |
| D3038 | `ABS_J2_SCALENUM_LO` | 32-bit ScaleNum low word (M130) |
| D3039 | `ABS_J2_SCALENUM_HI` | 32-bit ScaleNum high word (M130) |
| D3040 | `ABS_J2_SCALEDEN_LO` | 32-bit ScaleDen low word (M130) |
| D3041 | `ABS_J2_SCALEDEN_HI` | 32-bit ScaleDen high word (M130) |
| D3042 | `ABS_J2_LASTABS_LO` | 32-bit last ABS pulse low word |
| D3043 | `ABS_J2_LASTABS_HI` | 32-bit last ABS pulse high word |
| D3044 | `ABS_J2_STATUS` | config status: 0 init, 1 OK, 2 fault |
| D3045 | `ABS_J2_ERROR` | last config/conversion error code |
| D3046 | `ABS_J2_MAGIC` | block-valid marker 16#A5C3 (-23101) |
| D3047 | `ABS_J2_CHECKSUM` | sum of +0..+17 plus Magic, mod 65536 |

### J3: D3048..D3071

| Address | Tag | Meaning |
|---|---|---|
| D3048 | `ABS_J3_MODE` | axis mode: 0 rotary-wrap, 1 linear, 2 rotary no-wrap |
| D3049 | `ABS_J3_STATION` | MR-J4 station 0..9 used in the ABS frame |
| D3050 | `ABS_J3_PULSES_LO` | 32-bit MotorPulsesPerRev low word |
| D3051 | `ABS_J3_PULSES_HI` | 32-bit MotorPulsesPerRev high word |
| D3052 | `ABS_J3_GEARNUM_LO` | 32-bit GearNum low word |
| D3053 | `ABS_J3_GEARNUM_HI` | 32-bit GearNum high word |
| D3054 | `ABS_J3_GEARDEN_LO` | 32-bit GearDen low word |
| D3055 | `ABS_J3_GEARDEN_HI` | 32-bit GearDen high word |
| D3056 | `ABS_J3_LEAD_LO` | 32-bit LeadUm low word |
| D3057 | `ABS_J3_LEAD_HI` | 32-bit LeadUm high word |
| D3058 | `ABS_J3_ZEROPULSE_LO` | 32-bit ZeroPulse low word |
| D3059 | `ABS_J3_ZEROPULSE_HI` | 32-bit ZeroPulse high word |
| D3060 | `ABS_J3_HOME_LO` | 32-bit HomeValue low word |
| D3061 | `ABS_J3_HOME_HI` | 32-bit HomeValue high word |
| D3062 | `ABS_J3_SCALENUM_LO` | 32-bit ScaleNum low word (M130) |
| D3063 | `ABS_J3_SCALENUM_HI` | 32-bit ScaleNum high word (M130) |
| D3064 | `ABS_J3_SCALEDEN_LO` | 32-bit ScaleDen low word (M130) |
| D3065 | `ABS_J3_SCALEDEN_HI` | 32-bit ScaleDen high word (M130) |
| D3066 | `ABS_J3_LASTABS_LO` | 32-bit last ABS pulse low word |
| D3067 | `ABS_J3_LASTABS_HI` | 32-bit last ABS pulse high word |
| D3068 | `ABS_J3_STATUS` | config status: 0 init, 1 OK, 2 fault |
| D3069 | `ABS_J3_ERROR` | last config/conversion error code |
| D3070 | `ABS_J3_MAGIC` | block-valid marker 16#A5C3 (-23101) |
| D3071 | `ABS_J3_CHECKSUM` | sum of +0..+17 plus Magic, mod 65536 |

### J4: D3072..D3095

| Address | Tag | Meaning |
|---|---|---|
| D3072 | `ABS_J4_MODE` | axis mode: 0 rotary-wrap, 1 linear, 2 rotary no-wrap |
| D3073 | `ABS_J4_STATION` | MR-J4 station 0..9 used in the ABS frame |
| D3074 | `ABS_J4_PULSES_LO` | 32-bit MotorPulsesPerRev low word |
| D3075 | `ABS_J4_PULSES_HI` | 32-bit MotorPulsesPerRev high word |
| D3076 | `ABS_J4_GEARNUM_LO` | 32-bit GearNum low word |
| D3077 | `ABS_J4_GEARNUM_HI` | 32-bit GearNum high word |
| D3078 | `ABS_J4_GEARDEN_LO` | 32-bit GearDen low word |
| D3079 | `ABS_J4_GEARDEN_HI` | 32-bit GearDen high word |
| D3080 | `ABS_J4_LEAD_LO` | 32-bit LeadUm low word |
| D3081 | `ABS_J4_LEAD_HI` | 32-bit LeadUm high word |
| D3082 | `ABS_J4_ZEROPULSE_LO` | 32-bit ZeroPulse low word |
| D3083 | `ABS_J4_ZEROPULSE_HI` | 32-bit ZeroPulse high word |
| D3084 | `ABS_J4_HOME_LO` | 32-bit HomeValue low word |
| D3085 | `ABS_J4_HOME_HI` | 32-bit HomeValue high word |
| D3086 | `ABS_J4_SCALENUM_LO` | 32-bit ScaleNum low word (M130) |
| D3087 | `ABS_J4_SCALENUM_HI` | 32-bit ScaleNum high word (M130) |
| D3088 | `ABS_J4_SCALEDEN_LO` | 32-bit ScaleDen low word (M130) |
| D3089 | `ABS_J4_SCALEDEN_HI` | 32-bit ScaleDen high word (M130) |
| D3090 | `ABS_J4_LASTABS_LO` | 32-bit last ABS pulse low word |
| D3091 | `ABS_J4_LASTABS_HI` | 32-bit last ABS pulse high word |
| D3092 | `ABS_J4_STATUS` | config status: 0 init, 1 OK, 2 fault |
| D3093 | `ABS_J4_ERROR` | last config/conversion error code |
| D3094 | `ABS_J4_MAGIC` | block-valid marker 16#A5C3 (-23101) |
| D3095 | `ABS_J4_CHECKSUM` | sum of +0..+17 plus Magic, mod 65536 |

Voi `AxisMax = 2`, chi khoi J1/J2 duoc M129/M130 ghi; D3048..D3095 giu nguyen gia tri cu (khong bi dong toi) cho den khi `AxisMax` doi thanh 4 va chay lai M129/M130.

## 3. Tag dung chung (khong phai device)

| Tag | Gia tri | Meaning |
|---|---|---|
| `ABS_CFG_BASE` | `D3000` | dia chi bat dau mang `awCfg` (alias cua `ABS_J1_MODE`) |
| `ABS_CFG_WORDS_PER_AXIS` | `24` | so word moi khoi truc |
| `ABS_CFG_AXES_WORDS` | `96` | tong so word (4 x 24) = so point latch |
| `ABS_CFG_MAGIC_VALUE` | `16#A5C3` (`-23101`) | gia tri Magic hop le |
| `ABS_CFG_LATCH_RANGE` | `D3000..D3095` | range phai bat trong PLC Parameter (Latch (1), 96 points) |

## 4. Interface coil co dinh

| Device | Tag | Meaning |
|---|---|---|
| M111 | `ABS_IF_START_J1` | start request J1 -> MAIN rung -> Y10 |
| M112 | `ABS_IF_START_J2` | start request J2 -> MAIN rung -> Y11 |
| M113 | `ABS_IF_START_J3` | start request J3 -> MAIN rung -> Y12 |
| M114 | `ABS_IF_START_J4` | start request J4 -> MAIN rung -> Y13 |
| M120 | `ABS_IF_DONE` | restore / set-home sequence complete |
| M121 | `ABS_IF_FAULT` | sequence fault latch (AbsError is set) |
| M122 | `ABS_IF_BUSY` | config gate / cycle in progress |
| M123 | `ABS_IF_CRSETZERO` | one-time CR set-zero pulse request |
| M129 | `ABS_IF_LOAD_DEFAULTS` | load default raw config pulse |
| M130 | `ABS_IF_APPLY_CONFIG` | recompute scale/magic/checksum pulse |
| M131 | `ABS_IF_RESET` | reset fault and SyncState |

MAIN giu quyen ghi `Y10..Y13` (nhanh `M111..M114`); ABS_Home chi ghi `Y4..Y7` cho xung STOP cua GoHome. Khong program nao khac duoc ghi cac bit nay.

## 5. Vi sao D3000

- CSV nhap nhan chinh thuc `PLC/Mitsubishi/ABS_Home_labels_4sta_20261123.csv` dong 143: `"VAR" "awCfg" "ARRAY [0..95] OF INT" "" "D" "3000" "retentive config D3000..D3095"` (UTF-16LE + tab).
- Header source `ABS_Home.st:19-20` va `:50-53` ghi ro config retentive D3000..D3095 va offset `+0..+23`.
- PLC Parameter phai bat latch range `D3000`, 96 points; neu khong, lan RUN dau se bao `AbsError 903` do checksum/magic khong hop le.
- Monitor file co san `PLC/Mitsubishi/D3000_96.gwm` (ASCII `.gwm`, `DeviceNameList=D3000,SM400`) xac nhan vung 96 word nay.
- Auto-assign word pool bat dau tai `D6144`, nen mot label auto khong the roi vao D3000..D3095; vi vay `awCfg` bat buoc phai co device tuong minh.

## 6. Vi sao hai pool auto la disposable

- Hai pool duoc GX cap cho label **khong** co device tuong minh: word `D6144..D12287`, bit `M4096..M8191` (doc tu `Device/Label Automatic-Assign Setting`, luu tai `_scratch/20261125/work/E_automatic_assign_bases.txt`).
- `VAR_RETAIN(Latch1)` cho D va M deu **OFF**, nen khong co label auto nao nam trong vung latched. Gia tri trong hai pool chi la scratch tam thoi cua program.
- Sau `Rebuild All`, GX co the gan lai label sang device khac; gia tri cu trong device cu se con lai va GX tu choi online program change. Clear hai pool ve 0 la cach thoa canh bao nay ma khong dung toi du lieu production.
- Clearing chi hai pool la du vi chung la toan bo cac range auto-assign dang bat. `D3000..D3095` la device tuong minh, nam ngoai pool, va duoc latch — khong bi clear.
- Luu y: pool dung chung cho **moi program** trong project (MAIN, MAIN1, POU_01, Conveyor, ABS_Home). Clear pool se reset scratch cua ca cac program do; day la du lieu khong latch va duoc khoi tao lai khi RUN. Khong clear `D3000..D3095`, khong clear device data cua PLC.

## 7. Ghi chu van hanh

- `AxisMax` va `wBfm` la local VAR (khong retain) nen nam trong pool auto; sau clear chung = 0 nhung `AxisMax` duoc gan `2` ngay o first-scan (va `IF SM402 OR NOT bInit` cung chay lai vi `bInit` bi clear).
- Khong hard-code dia chi auto cua `SyncState`/`AbsError`/`PositionValid1..4`: chung doi theo tung lan Rebuild All. Doc bang ten trong POU inline monitor.
- Cac interface coil `M111..M114`, `M120..M123`, `M129..M131` co dia chi co dinh `< M4096`, nen clear pool `M4096..M8191` khong xoa chung; truoc RUN van phai kiem tra chung dang OFF.
- Timer/Counter auto range (`T64..T2047`, `C512..C1023`) nam ngoai hai pool D/M; chu ky TON duoc nap lai moi scan nen khong bat buoc clear. **CHUA XAC MINH** lieu GX co doi clear ca T/C truoc RUN hay khong.

## 8. CHUA XAC MINH

- Toan bo so do tren la doc offline tu file/CSV/evidence; chua mo GX de doi chieu bang Local Label table hay PLC Parameter.
- Viec GX chap nhan import file device comment (Task 3) va cap nhat dung comment cho tung device chua duoc thu (desktop dang lock).
- Dia chi auto-assign thuc te sau lan Rebuild ke tiep chua biet; chi biet hai pool.
