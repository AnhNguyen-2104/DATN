# Evidence Integrity Note

This directory contains read-only extraction artifacts from the actual GX Works2 project
`PLC/Mitsubishi/DATN_LINE/Robot_GANTRY/_hdb`.

## Removed unsupported artifacts

The following files were removed because they were not produced by a validated decoder:

- `decoders/decode_tracking_res.py`
- `Tracking_Compiled_Device_Map.txt`

They contained a hardcoded device map, not a bytecode decode. Any address claims
derived from them (for example D12267..D12287 / M8178..M8191) are withdrawn and
must not be used.

`Tracking_res_stream13_hexdump_UNINTERPRETED.txt` is retained only as raw bytes for
provenance. Its instruction/device semantics are NOT decoded.

## What is genuine

- `Tracking_Program_pou_stream20_verbatim.txt` and `..._numbered.txt` are direct
  UTF-16LE text extraction from `Tracking.Program.pou` stream 20.
- `MAIN_Program_pou_stream18_hexdump.txt` is the raw 703-byte MAIN program stream.
- `Param_wpa_stream21_hexdump.txt` is the raw 784-byte PLC parameter stream.
- `MAIN_tsk_stream14_hexdump.txt` and `Tracking_tsk_stream15_hexdump.txt` are raw
  task streams; the visible UTF-16 tokens are recorded in the report.
- `DeviceAssignment_T_DeviceAssignment_schema.txt` records an offline ADODB query:
  table exists, 0 rows.
- `GX_editor_screenshot_20261106_1141.png` and its OCR text are a screenshot and
  OCR of the live GX Works2 window, not an export.
