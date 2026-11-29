# DATN Flowcharts — 2026-11-04

Source reviewed READ-ONLY on AML-IPC at E:\Orca\DATN:
- App/Vision/App.xaml.cs (single process Mutex)
- App/Vision/MainWindow.xaml.cs (75 ms OnTick, 600 ms OnAdsTick, ProcessFrame, RecordTrigger)
- App/Vision/StationOverview.cs and Dashboard.cs (mode selector, interlocks, manual belt/line requests)
- App/Vision/Vision/StationCameraController.cs (Station 1 Basler USB; Station 2 Hikrobot GigE)
- App/Vision/TwinCAT/AdsFifoBenchBridge.cs (BENCH-only ADS FIFO; not Gantry commands)
- PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU (MD200 and HMI mailbox logic)
- Docs/CONVEYOR_CALIBRATION_MODE_20261101.md and AGENTS.md

Five diagrams have been inserted as pages 21-25 in the native Google Slides file "Bản trình bày không có tiêu đề" (ID 1HuCqQ92ksgk9yV_MbrgZE1qcW6CMbw8xHh81OycasGU), using the Phenikaa styling derived from PUS2026-A29.pptx.

These Mermaid sources are editable diagram definitions. Flowchart statements about PLC-Q/Gantry correspond to the SOURCE contract; actual Production AUTO commissioning remains pending. Image START TRACKING is detection only. Conveyor Calibration is independent of camera, with physical safety chain unchanged.

No PLC, ADS, MC, servo, camera runtime, or physical equipment commands were issued during preparation.

## 2026-11-04 — Native diagrams.net / draw.io flowcharts
- Input: user requested professional flowcharts for both cameras + full system including SCARA; explicitly NOT PowerPoint drawing.
- Generated: DATN_CAM1_CAM2_SCARA_SYSTEM_EDITABLE.drawio — four editable pages: CAMERA 1 Basler Vision; CAMERA 2 Hikrobot + SCARA reserved; whole line (TwinCAT, PLC-Q, Gantry, SCARA, conveyor, safety); operator modes.
- Exported previews: DATN_PREVIEW_01..04.svg and .png via Edge headless. XML parses and all pages/graph cells/edge references were checked by export_preview.py.
- Camera source truth: AGENTS.md, StationCameraController.cs, MainWindow.xaml.cs, Dashboard.cs, StationOverview.cs. Camera 1 = Basler USB production detection; Camera 2 = Hikrobot GigE display only; SCARA future integration / RESERVED, not commissioned.
- Existing PLC motion pipeline D100..D114/M1000/M1001 is SOURCE CONTRACT / commissioning pending, not verified Gantry motion.
- Changes only to Docs/FLOWCHART_20261104; no HMI/PLC source edits, downloads, ADS writes, servo movement, real equipment actions.
- Draw.io Desktop, Visio and Graphviz executables not found at checked default paths on AML. To edit native file, open diagrams.net web File → Open From → Device; no installation was performed.
