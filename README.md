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
| Irrigation Control | Manual pump toggle + AI-threshold auto-irrigation mode + weather-aware hold banner with advisory |
| AI Crop Advisor | Claude-powered chatbot with live sensor + weather context, suggested questions, markdown replies |
| Crop Thresholds | FAO-56 sourced optimal ranges (soil, pH, temp, humidity) per crop type |
| Weather Forecast | OpenWeatherMap hourly + weekly forecast pinned to farm GPS location |
| Crop Management | Multi-crop support, device claiming (AGR code entry), crop profile editing |
| Weather-Aware Irrigation | Auto-pauses irrigation when rain ≥60% expected; restores when rain clears. Logs every hold/release event with duration saved |
| Weather Hold Log | History screen showing each hold event, reason, soil min, and total irrigation time saved |
| Push Notifications | FCM alerts for soil moisture (4 states), pH, temperature, humidity (device sensor), and rain (3 triggers: now / soon / today) |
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

## Roles & Relationship

The platform has two distinct roles — **Admin** (device seller / platform operator) and **Farmer** (end user). They operate on separate apps but their actions are deeply connected through Firebase.

```
╔══════════════════════════════╗          ╔══════════════════════════════╗
║         ADMIN                ║          ║         FARMER               ║
║   (Web Admin Panel)          ║          ║   (AgroEzuran Mobile App)    ║
╠══════════════════════════════╣          ╠══════════════════════════════╣
║                              ║          ║                              ║
║  SETUP PHASE                 ║          ║  ONBOARDING PHASE            ║
║  ─────────────               ║          ║  ────────────────            ║
║  · Generate AGR-XXXX-XXXX   ║─────────▶║  · Enter AGR code to claim  ║
║    codes in batch            ║  device  ║    device                    ║
║  · Copy firmware per device  ║  shipped ║  · Register account          ║
║  · Flash firmware to ESP32   ║          ║  · Set farm location on map  ║
║  · Ship physical device      ║          ║  · Grant permissions         ║
║                              ║          ║                              ║
╠══════════════════════════════╣          ╠══════════════════════════════╣
║                              ║          ║                              ║
║  MONITORING                  ║          ║  DAILY USE                   ║
║  ──────────                  ║          ║  ─────────                   ║
║  · View all farmers'         ║          ║  · Check live sensor tiles   ║
║    profiles, farms, crops    ║          ║    (soil, pH, temp, humidity)║
║  · View device status        ║◀ ─ ─ ─ ─║  · Monitor device online     ║
║    (claimed / available /    ║  data in ║    status                    ║
║     inactive)                ║ Firestore║  · Read weather forecast     ║
║  · Analytics: sensor graphs  ║          ║  · Review notification inbox ║
║    per device & time range   ║          ║                              ║
║                              ║          ║                              ║
╠══════════════════════════════╣          ╠══════════════════════════════╣
║                              ║          ║                              ║
║  NOTIFICATIONS               ║          ║  ALERTS RECEIVED             ║
║  ─────────────               ║          ║  ───────────────             ║
║  · Send immediate alert to   ║─────────▶║  · FCM push notification     ║
║    all users or one farmer   ║   FCM +  ║    appears on phone          ║
║  · Schedule future alerts    ║ Firestore║  · Notification inbox        ║
║  · Use quick templates       ║          ║    (tabbed: All / Critical / ║
║    (maintenance, downtime)   ║          ║     Devices / Weather / etc) ║
║                              ║          ║  · Swipe to archive          ║
║                              ║          ║                              ║
╠══════════════════════════════╣          ╠══════════════════════════════╣
║                              ║          ║                              ║
║  SUPPORT                     ║          ║  SUPPORT                     ║
║  ───────                     ║          ║  ───────                     ║
║  · See all open tickets      ║          ║  · Create support ticket     ║
║    with device + crop info   ║◀────────▶║    (device auto-attached)    ║
║  · Reply in real-time chat   ║  live    ║  · Chat with admin in        ║
║  · Mark resolved / reopen    ║  chat    ║    real time                 ║
║                              ║          ║  · See resolved status       ║
║                              ║          ║                              ║
╠══════════════════════════════╣          ╠══════════════════════════════╣
║                              ║          ║                              ║
║  PLATFORM SETTINGS           ║          ║  AI & AUTOMATION             ║
║  ─────────────────           ║          ║  ────────────────            ║
║  · Edit global crop          ║─────────▶║  · AI Advisor reads global   ║
║    thresholds (soil, pH,     ║  shared  ║    thresholds per crop type  ║
║    temp, humidity min/max)   ║ Firestore║  · Apply thresholds to       ║
║  · Deactivate defective /    ║          ║    irrigation auto-mode      ║
║    lost devices              ║          ║  · Manual or auto pump       ║
║  · Export database backup    ║          ║    control via RTDB command  ║
║                              ║          ║                              ║
╚══════════════════════════════╝          ╚══════════════════════════════╝
```

### Shared Firebase Layer

```
                        FIREBASE
          ┌──────────────────────────────────┐
          │                                  │
          │  Firestore                        │
          │  ├─ users/          ◀── admin reads, farmer writes profile  │
          │  ├─ devices/        ◀── admin creates, farmer claims        │
          │  ├─ crops/          ◀── farmer creates, admin reads         │
          │  ├─ notifications/  ◀── admin writes, farmer reads          │
          │  ├─ support_tickets/◀── farmer creates, admin replies       │
          │  └─ crop_thresholds/◀── admin edits, AI advisor reads       │
          │                                  │
          │  Realtime Database                │
          │  └─ sensors/{deviceId}/  ◀── ESP32 writes, farmer reads    │
          │       └─ history/        ◀── ESP32 writes, admin reads      │
          │                                  │
          │  FCM                              │
          │  └─ push tokens       ◀── admin triggers, farmer receives  │
          └──────────────────────────────────┘
```

---

## System Flow

### Farmer Journey

```
┌─────────────────────────────────────────────────────────────────────┐
│  ONBOARDING                                                          │
│                                                                      │
│  Download App → Register → Allow Permissions → View Onboarding      │
│       └─ Enter AGR-XXXX-XXXX code (printed on ESP32 device)         │
│            └─ Device claimed → Farm location pinned on map           │
│                 └─ Dashboard unlocked                                │
└──────────────────────────────┬──────────────────────────────────────┘
                               │
┌──────────────────────────────▼──────────────────────────────────────┐
│  DAILY MONITORING                                                    │
│                                                                      │
│  Open App                                                            │
│    ├─ Dashboard                                                      │
│    │    ├─ Soil Moisture · pH · Temperature · Humidity · Water Level │
│    │    ├─ Device online/offline status                              │
│    │    ├─ Weather widget (current + hourly)                         │
│    │    └─ Pump quick-action button                                  │
│    │                                                                 │
│    ├─ Sensors Tab                                                    │
│    │    └─ Full sensor cards + historical graph per reading type     │
│    │                                                                 │
│    └─ Push Notifications (FCM)                                       │
│         ├─ Soil critically dry / low / over-saturated               │
│         ├─ pH out of range, high/low temperature, humidity          │
│         ├─ Device offline, sensor failure                           │
│         └─ Rain now / rain soon (≥60% / 3h) / rain today (≥50%)    │
└──────────────────────────────┬──────────────────────────────────────┘
                               │
┌──────────────────────────────▼──────────────────────────────────────┐
│  IRRIGATION CONTROL                                                  │
│                                                                      │
│  Irrigation Tab                                                      │
│    ├─ Manual Mode                                                    │
│    │    └─ Tap pump button → command written to RTDB                 │
│    │         └─ ESP32 reads command → activates/deactivates pump     │
│    │                                                                 │
│    └─ Auto Mode                                                      │
│         ├─ Set soil_min / soil_max thresholds (from AI or manual)   │
│         │    └─ ESP32 checks thresholds → triggers pump autonomously │
│         ├─ Weather banner — shows rain advisory or hold status       │
│         └─ Weather Hold — auto-pauses if rain ≥60% expected          │
│              └─ Restores original threshold when rain clears          │
│                   └─ Hold history viewable in Weather Hold Log        │
└──────────────────────────────┬──────────────────────────────────────┘
                               │
┌──────────────────────────────▼──────────────────────────────────────┐
│  AI CROP ADVISOR                                                     │
│                                                                      │
│  AI Assistant Tab                                                    │
│    ├─ View crop-specific thresholds (soil, pH, temp, humidity)       │
│    ├─ Tap "Apply to Irrigation" → thresholds written to RTDB        │
│    └─ Open AI Chat                                                   │
│         ├─ Tap suggested question chip (crop-specific presets)       │
│         │    └─ Live sensor context injected → Claude responds       │
│         └─ Type custom question → markdown reply rendered            │
└──────────────────────────────┬──────────────────────────────────────┘
                               │
┌──────────────────────────────▼──────────────────────────────────────┐
│  SUPPORT                                                             │
│                                                                      │
│  More → Support                                                      │
│    └─ Create Ticket (device auto-attached)                           │
│         └─ Real-time chat with admin                                 │
│              └─ Admin marks resolved → input locked                  │
└─────────────────────────────────────────────────────────────────────┘
```

### Admin → Farmer Device Flow

```
ADMIN PANEL                              FARMER APP
─────────────────────────────────────────────────────────────
1. Generate AGR codes (batch up to 50)
   └─ Saved to Firestore devices/
        status: "available"
        unique_code: "AGR-XXXX-XXXX"
        
2. Copy Firmware per device
   └─ #define DEVICE_ID auto-filled       
        └─ Flash to ESP32
             └─ ESP32 pushes to
                  sensors/{DEVICE_ID}    
                                         3. Farmer enters AGR-XXXX-XXXX
                                              └─ App queries Firestore
                                                   └─ Gets doc ID → RTDB key
                                                        └─ Listens: sensors/{docId}
                                                             └─ Live data streams in

4. Admin can deactivate device
   └─ status: "inactive"
        └─ Blocks future claiming
             (does not affect live running devices)
```

---

## Screen Map

| Tab | Screens |
|---|---|
| Dashboard | Live sensor tiles, weather widget, pump quick-action, device status |
| Sensors | Full sensor cards with analytics graph history |
| Irrigation | Manual pump tab + Auto threshold rules tab |
| AI Assistant | Crop threshold cards, Apply to Irrigation CTA, AI chat with live sensor + weather context |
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

Uses **Claude API (claude-haiku-4-5-20251001)** with live sensor and weather context injected before each conversation. The model receives current crop type, soil moisture, pH, temperature, humidity, water level, pump status, current weather conditions, and rain forecast — enabling responses grounded in actual farm and weather conditions.

The system prompt uses a two-block caching strategy: the static block (app guide + rules) is cached via Anthropic's prompt caching API to reduce token costs; the dynamic block (live sensor + weather data) is sent fresh each request.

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
| `weather_hold_logs/{uid}/entries` | Log of every weather hold and release event per user |

---

*Part of the AgroEzuran IoT Smart Farm system*
