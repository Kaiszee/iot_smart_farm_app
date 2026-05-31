# AgroEzuran — Mobile App

A Flutter mobile application for real-time IoT farm monitoring, intelligent irrigation control, and AI-powered crop advisory. Part of the AgroEzuran IoT Smart Farm platform.

![Flutter](https://img.shields.io/badge/Flutter-3.44.0-02569B?logo=flutter)
![Firebase](https://img.shields.io/badge/Firebase-Enabled-FFCA28?logo=firebase)
![ESP32](https://img.shields.io/badge/ESP32-Arduino-E7352C?logo=arduino)
![Claude AI](https://img.shields.io/badge/Claude_AI-Haiku-8B5CF6)

---

## Tech Stack

| Layer | Technology | Version |
|---|---|---|
| Mobile Framework | Flutter | 3.44.0 |
| Language | Dart | 3.12.0 |
| Authentication | Firebase Auth (Email/Password) | ^5.7.0 |
| Live Data | Firebase Realtime Database | ^11.3.10 |
| Persistent Data | Cloud Firestore | ^5.6.12 |
| File Storage | Firebase Storage | ^12.4.10 |
| Push Notifications | Firebase Cloud Messaging | ^15.2.10 |
| AI Advisory | Claude API (claude-haiku-4-5-20251001) | Anthropic |
| Weather | OpenWeatherMap API | REST |
| Mapping | flutter_map + OpenStreetMap | ^6.2.1 |
| Location | geolocator | ^10.1.1 |
| Icons | font_awesome_flutter | ^11.0.0 |
| IoT Hardware | ESP32 (Arduino) | — |

---

## Features

| Feature | Description |
|---|---|
| Real-Time Dashboard | Live sensor readings streamed via Firebase RTDB with per-sensor health indicators |
| Irrigation Control | Manual pump toggle + AI-threshold auto-irrigation mode with optimistic UI |
| AI Crop Advisor | Claude-powered chatbot with live sensor context, suggested questions, markdown replies |
| Crop Thresholds | FAO-56 sourced optimal ranges (soil, pH, temp, humidity) per crop type |
| Weather Forecast | OpenWeatherMap hourly + weekly forecast pinned to farm GPS location |
| Crop Management | Multi-crop support, device claiming (AGR code entry), crop profile editing |
| Push Notifications | FCM alerts for device offline, sensor breaches, pump overtime, extreme weather |
| Notification Inbox | Tabbed feed: All / Critical / Devices / Water / Crops / Weather / System / Archived |
| Farm Location | GPS pin-drop on interactive map (flutter_map + OpenStreetMap tiles) |
| Sensor Analytics | Historical sensor graphs per reading type |
| Support System | Ticket creation with real-time per-ticket chat, device info auto-attached |
| Bilingual UI | English and Bahasa Malaysia with live switching |
| Dark / Light Mode | System-aware theme with manual toggle |
| Onboarding Flow | 4-slide onboarding shown once on first launch |
| Permission Setup | Notification + location permission request after registration |
| Profile Completion | Progressive profile setup with completion card |

---

## System Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                     AgroEzuran Flutter App                    │
│  Dashboard │ Sensors │ Irrigation │ AI Advisor │ More        │
│  Crop Mgmt │ Weather │ Analytics  │ Support    │ Onboarding  │
└───────────────────────┬──────────────────────────────────────┘
                        │ Firebase SDK
          ┌─────────────┴───────────────┐
          │                             │
┌─────────▼───────┐         ┌───────────▼──────────┐
│  Firebase RTDB  │         │  Cloud Firestore       │
│  live sensors   │         │  users, crops,         │
│  pump commands  │         │  irrigation_rules,     │
│  device status  │         │  notifications,        │
└─────────▲───────┘         │  support_tickets,      │
          │ WiFi             │  crop_thresholds       │
┌─────────┴───────────────┐ └──────────────────────┘
│      ESP32 Hardware      │
│  DHT11 (Temp/Humidity)  │
│  Soil ADC (GPIO36)      │
│  pH ADC (GPIO39)        │
│  Water ADC (GPIO32)     │
│  Pump Motor (GPIO14/27) │
│  OLED Display           │
└─────────────────────────┘

External APIs:
  Anthropic (Claude Haiku) ── AI Crop Advisor
  OpenWeatherMap ──────────── Weather Forecast
  OpenStreetMap ───────────── Map Tiles
```

---

## User Flow

```
Install
  └─ Splash Screen (always shown on cold open, min 1.8s)
       └─ Register (Email + Password)
            └─ Permission Setup (notifications + location)
                 └─ Onboarding (4 slides, shown once)
                      └─ Claim Device (AGR-XXXX-XXXX code entry)
                           └─ Farm Location (map pin)
                                └─ Main App (Dashboard)
       └─ Login (returning user → Dashboard directly)
```

---

## Screen Map

| Tab | Screens |
|---|---|
| Dashboard | Live sensor tiles, weather widget, pump quick-action, device status |
| Sensors | Full sensor cards with analytics graph history |
| Irrigation | Manual pump tab + Auto threshold rules tab |
| AI Assistant | Crop threshold cards, Apply to Irrigation CTA, AI chat bottom sheet |
| More | Profile, Farm Details, Farm Location, Notifications, Preferences, Support |

---

## Device Connection Architecture

```
Admin Panel
  └─ Generates AGR-XXXX-XXXX code → saved to Firestore devices/{docId}
       └─ Farmer enters AGR code in app → ClaimDeviceScreen
            └─ Query: where unique_code == AGR && status == available
                 └─ Gets Firestore docId → used as RTDB key
                      └─ LiveSensorService listens: sensors/{docId}
                           └─ ESP32 firmware pushes to same sensors/{docId}
```

Device IDs are Firestore auto-generated document IDs. ESP32 firmware must use the same ID as the RTDB path. The admin panel provides a per-device **Copy Firmware** button that pre-fills `#define DEVICE_ID` with the correct value.

---

## Setup & Installation

### Prerequisites

- Flutter SDK ≥ 3.44.0
- Android Studio or VS Code with Flutter extension
- Firebase project (`iot-smartfarm-system` or your own)
- Anthropic API key (for AI Advisor)
- OpenWeatherMap API key (free tier)

### 1. Install dependencies

```bash
flutter pub get
```

### 2. Configure Firebase

- Enable: Authentication (Email/Password), Firestore, Realtime Database, Storage, Messaging
- Download `google-services.json` → place in `android/app/`
- Download `GoogleService-Info.plist` → place in `ios/Runner/`

### 3. Add API keys

- `lib/services/weather_service.dart` → replace `_apiKey` with OpenWeatherMap key
- `lib/services/claude_service.dart` → replace `_apiKey` with Anthropic key

### 4. Firestore Indexes

Required composite indexes (Firebase Console → Firestore → Indexes):

| Collection | Fields |
|---|---|
| `crops` | `farmer_id` ASC + `status` ASC |
| `notifications/{uid}/items` | `isArchived` ASC + `timestamp` DESC |
| `support_tickets` | `farmer_uid` ASC + `updated_at` DESC |

### 5. Run

```bash
flutter run
```

### Build for Release

```bash
# Android APK
flutter build apk --release

# Android App Bundle (Play Store)
flutter build appbundle --release

# iOS
flutter build ios --release
```

---

## ESP32 Firmware

### Prerequisites

- Arduino IDE 2.x
- Libraries: `Firebase ESP32 Client`, `DHT sensor library`, `Adafruit SH110X` (OLED)

### Hardware Wiring

| Component | GPIO Pin |
|---|---|
| DHT11 (Temp/Humidity) | GPIO 17 |
| Soil Moisture ADC | GPIO 36 |
| pH Sensor ADC | GPIO 39 |
| Water Level ADC | GPIO 32 |
| Pump Motor A | GPIO 14 |
| Pump Motor B | GPIO 27 |
| OLED SDA | GPIO 21 |
| OLED SCL | GPIO 22 |

### Configuration

The admin panel generates firmware with `DEVICE_ID` pre-filled per device. Copy it from the Device Inventory → Firmware button. Set your credentials:

```cpp
#define WIFI_SSID     "your_wifi_ssid"
#define WIFI_PASSWORD "your_wifi_password"
#define DEVICE_ID     "your_firestore_device_doc_id"
```

Flash to `ESP32 Dev Module` via Arduino IDE.

---

## AI Advisor

Uses **Claude API (claude-haiku-4-5-20251001)** with live sensor context injected before each conversation. The model receives current crop type, soil moisture, pH, temperature, humidity, water level, and pump status — enabling responses grounded in actual farm conditions.

Suggested questions are crop-specific and auto-sent on tap. Responses are rendered as rich text (bold, bullets, headings) via a custom markdown parser.

---

## Firestore Collections

| Collection | Used For |
|---|---|
| `users/{id}` | User profile, role, settings |
| `users/{id}/farm/details` | Farm info |
| `users/{id}/farm/location` | GPS coordinates |
| `crops/{id}` | Crop records per farmer |
| `devices/{id}` | IoT device registry (unique_code, status, claimed_by) |
| `irrigation_rules/{id}` | Auto-irrigation thresholds per crop |
| `notifications/{uid}/items` | Per-user personal notifications |
| `notifications/{id}` | Admin-broadcast notifications |
| `support_tickets/{id}` | Support ticket headers |
| `support_tickets/{id}/messages` | Per-ticket chat messages |
| `crop_thresholds/{crop}` | Global optimal sensor ranges per crop type |

---

*Part of the AgroEzuran IoT Smart Farm system*
