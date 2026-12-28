# URJAA — Tri-Node Personal Safety Wearable

A modular three-node wearable safety prototype combining on-device sensor fusion, offline audio detection, cellular SOS alerts, and a cross-platform companion app.

## System Architecture

| Node | Hardware | Role |
| :--- | :--- | :--- |
| **Pendant Hub** | Raspberry Pi Zero 2 W (64-bit OS Lite), SIMCom A7670C 4G LTE Cat-1 (`3.3V` TTL), GY-GPS6MV2 / NEO-6M GPS, Mini USB 2.0 mic, MH-CD42 `5V 2A` boost/charger, `3.7V` 2000–2500mAh LiPo | Central hub, offline audio inference, local SQLite logging, 4G/SMS alerts |
| **Left-Hand Smartwatch** | M5Stack StopWatch Dev Kit (`C152`, ESP32-S3R8, 16MB Flash, 8MB PSRAM, 1.75" 466×466 AMOLED touch, BMI270 IMU, 450mAh battery), MAX30102 pulse/SpO2, Seeed Grove GSR | Biometric sensing, gesture flags, haptics, turn-by-turn safe route display |
| **Right-Hand Defense Band** | Seeed Studio XIAO ESP32-S3, MPU-6050 IMU, HW-518 optocoupler MOSFET switch, `400kV` DC 3–6V pulse module (isolated behind physical cutoff switch), `3.7V` 600–1000mAh LiPo + TP4056 | Defensive motion sensing and hardware-interlocked deterrent bay |

> **Hardware safety notes:** The `v1.0` M5Stack StopWatch rear pin silkscreened `BAT` is actually `5V IN`—do not wire a battery directly to it. The high-voltage module stays behind a physical cutoff switch and manual confirmation trigger; AI never auto-fires it.

## Software Stack

- **Pendant Backend (`pendant-backend/`):** Python, FastAPI, SQLite, WebSockets, ONNX Runtime (optional Vosk fallback)
- **ML Pipeline (`ml-models/`):** PyTorch training (PC/Colab) exported to quantized ONNX
- **Companion App (`app-flutter/`):** Flutter & Dart, Riverpod, Dio, Drift (Android, iOS, macOS, Windows)
- **Firmware (`firmware/`):** C++ / PlatformIO or Arduino for ESP32-S3 nodes

## Repository Layout

- `docs/` — shared JSON packet contracts (`telemetry.json`, `alert_event.json`) and build photos
- `pendant-backend/` — Pi Zero 2 W server, mock simulator, audio wrapper, BLE/UART drivers
- `ml-models/` — training notebooks and ONNX export scripts
- `app-flutter/` — cross-platform client app
- `firmware/` — M5Stack StopWatch (`C152`) and XIAO ESP32-S3 code

## Iteration Log

| Date | Milestone | Notes |
| :--- | :--- | :--- |
| 2026-12-28 | Repo initialized & architecture locked | Finalized tri-node BOM, Pi Zero 2 W hub, JSON data contract, and GitHub Pages site |
