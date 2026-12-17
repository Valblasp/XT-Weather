# 🌤️ XT Weather

[![Platform](https://img.shields.io/badge/Platform-Xteink%20X4%20Pro-black?style=flat-square)](https://xteink.com)
[![Firmware](https://img.shields.io/badge/OS-XTOS%20Licorice-orange?style=flat-square)](https://github.com/Valblasp/XT-Weather)
[![Screen](https://img.shields.io/badge/Display-4.3%22%20E--Ink%20(480x800)-lightgrey?style=flat-square)](https://github.com/Valblasp/XT-Weather)
[![Version](https://img.shields.io/badge/Version-v1.6.3-green?style=flat-square)](https://github.com/Valblasp/XT-Weather/releases)
[![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

A clean, native weather forecast application for the **Xteink X4 Pro** e-reader running the official **XTOS Licorice** firmware.

> **Note on Origins & Fork:** XT Weather originated as an enhanced fork of the open-source Weather mini-app from [touch-licorice-apps](https://github.com/omer-faruq-xteink/touch-licorice-apps) by **Omer Faruk Inel**. XT Weather extends the original with a complete **Liquid Glass** visual redesign, expanded 5-day / 12-hour forecasts, inline header layouts, an interactive options menu, and in-app OTA download updates.

Redesigned in **v1.4.1+** around the **Liquid Glass** design: frosted glass surfaces, large rounded numerals, refined typography scale, an opaque modal sheet and a floating glass toolbar.

---

## 🌈 What's New in v1.6.3
- **Simplified lock screen redesigned**: centered layout, weather icon, big temperature, condition, today's hi/lo, rain probability and data age; adapted to landscape (icon on the right).
- **Update flow corrected**: one tap downloads to App Files and guides the install (the firmware does not allow an app to overwrite itself).
- Restored the degree signs that were showing as `?` in the unit toggle and the lock screen.

---

## 🌈 What's New in v1.6.0

### ✨ XTOS Licorice SDK 2.x features
- **Recent cities** - your last searched places are saved and reopen with one tap (`ctx.storage` / `ctx.files`).
- **QR location** - generate a scannable QR of the current city's Open-Meteo coordinates (`ctx.qr:encode`).
- **Live clock + battery in the header** - device time and battery percentage stay visible on the weather screen (`ctx.clock:now`, `ctx.device:battery`).
- **Configurable lock-screen refresh** - 15 min, 30 min, 1 h, 3 h, 6 h or manual; the lock screen honours the setting.
- **Real pressure + moon phase** - pressure now comes from Open-Meteo `pressure_msl` and the moon phase is calculated from the date; no more fixed `1013 hPa` / "New Moon" placeholders.
- **Toast feedback** - actions confirm on screen through `ctx.dialog:toast` when the firmware supports it.
- **Clearer network errors** - friendly Wi-Fi / timeout / DNS messages instead of raw error strings.

### 🔄 In-app update (one tap, guided install)
- Checks GitHub automatically after each forecast refresh and from **Menu > Check updates**.
- One tap downloads the new package into **App Files** (verified after writing) and shows the install steps.
- Install on the device: `All Files -> .xtapp -> Install`, then reopen XT Weather - no PC or USB needed.
- The XTOS Licorice sandbox does not let an app replace its own code, so the final install is done by the system installer.

### 💧 Layout refinements carried in from v1.5.6.x
- Compact, single centered **Menu** button; the full-width glass bar is gone.
- Tighter weather rows, roomier Details columns beside the centered button and a centered status line.
- Details strip on the landscape view and a full Details card on the lock screen.
- Barcelona, Catalunya is the default city until you save another one.
- The lock screen shows how old the cached forecast is ("updated N min / N h ago").

---

## 🌈 What's New in v1.5.5

### 📱 iPhone-Style E-Ink Design

- **Cleaner layout**: city + updated time header, big temperature, centered condition label, inlined metrics (feels/humidity/wind).
- **Compact hourly strip**: 6 hours justified across the width, no overlap.
- **5-Day Outlook**: compact rows with day, icon, lo/hi and right-aligned rain %.
- **Details card**: UV, humidity, wind, pressure, sunrise, sunset — with a **large moon glyph in the center** and info columns on each side.

---

## 🌈 What's New in v1.5

### ☀️ Brand New App Icon: Bold Sun

- Replaced the placeholder icon with a brand new, handcrafted **full-bleed bold sun** glyph.
- Optimized specifically for the 1-bpp e-ink display on the Xteink X4 Pro Ink App grid.

### 🔒 In-App Lock Screen Controls
- Direct **"Set as Lock Screen"** toggle in the floating Menu.
- In-app confirmation with step-by-step guidance (`Settings > Display > Off wallpaper` = **Default**).
- Background hourly refresh to keep lockscreen glance fresh while preserving battery.

---

## 🌙 What's New in v1.4.2

### 🔒 Lock Screen / Wallpaper Support

- XT Weather can now run as the **device lock screen / sleep wallpaper** via the XTOS Licorice lockscreen API.
- When the device sleeps, it automatically shows current temperature, weather icon, 3-day outlook and a data-age footer.
- The lock screen is a completely standalone script (no gamekit) that reads the same cached forecast written by the app.

### ⏱️ Hourly Network Refresh

- The lock screen and app now refresh weather data **once every hour** (reduced from 30 minutes) to preserve battery life.
- Network is kept alive only for the duration of the request and released immediately after.

### 🏙️ City Label in Menu

- The **Place** button in the options menu has been renamed to **City** for clarity.

### 🧭 Text Alignment Polish

- Weather description, section headers ("Hourly", "5-Day Outlook") are now **centered** for a cleaner look.
- Rain percentage in daily rows is **right-aligned** for consistent column layout in both portrait and landscape.

---

## ✨ Features

- **Liquid Glass Design**: frosted glass panels, hairline separators, large rounded temperature numerals, SF-style type scale and a floating glass action bar.
- **Hourly Forecast**: Step-by-step projection for the next 12 hours with temperature and chance of rain.
- **4-Day Outlook**: Daily low / high temperature ranges and precipitation probabilities.
- **Standalone Wi-Fi**: Fetches live weather data and geocoding directly via the **Open-Meteo API** (free, no account or API keys required). Disables Wi-Fi immediately after syncing to preserve battery life.
- **Global Place Search**: Search any city, town, or location worldwide using the built-in firmware keyboard.
- **Unit Toggle**: One-tap toggle between Celsius (`°C`) and Fahrenheit (`°F`).
- **Instant Launch**: Caches your last forecast locally for instantaneous loading upon opening.
- **OTA Auto-Updates**: Detects and downloads new versions directly over Wi-Fi — no PC or USB cable required.

---

## 🚀 What's New in v1.4.2

### 🧭 Menu Button

- The settings entry is now a **Menu** button on the floating glass bar.
- Inside: **Place**, **unit switch** (`°C` / `°F`), **Check updates**, app version and **Close**.

### 📲 Download-Only Updates

- The app **never installs automatically**: it downloads the `.xtapp` file to **App Files** and shows an on-screen prompt explaining where to install it.
- When an update is detected you choose **Download** or **Later**.

### 🔄 Automatic Update Check

- After every weather refresh, the app also checks for a new version — no need to open the menu.

### 🍏 Liquid Glass Redesign & New Icon

- Complete visual overhaul with the **Liquid Glass** design language: frosted glass surfaces, large rounded numerals, refined typography and a floating glass toolbar.
- **New app icon** reflecting the new era of the app.
- Forecast engine, cache, icons and drawing routines rebuilt as a fresh implementation.

---

## 🚀 What's New in v1.4.1.1

- **Opaque Modal Sheets**: Integrated upstream paper-fill rendering in gamekit.lua so the Menu and update dialogs are completely opaque on e-ink, preventing background ghosting.
- **Project Origins & Attribution**: Documented full project heritage and credit to Omer Faruk Inel's foundational 	ouch-licorice-apps.
- **Landscape & Portrait Fine-Tuning**: Polished contrast, panel lines, and spacing across orientations.

---

## 📋 Changelog

| Version | Highlights |
|---|---|
| **v1.6.3** | Simplified lock screen redesign; update flow saves to App Files with an install guide; degree-sign fixes |
| **v1.6.0** | SDK 2.x features (recent cities, QR location, clock/battery, configurable lock refresh, real pressure/moon phase, toasts), clearer network errors, one-tap self-update, compact centered-menu layout |
| **v1.5.5** | iPhone-style e-ink design: details card with moon in center, compacted hourly/10-day |
| **v1.5.4** | Robust update check via GitHub API; redirect-following download; auto-apply |
| **v1.5.3** | Auto-apply update: writes new code to app folder; restart to apply |
| **v1.5.2** | Menu button; burn-in protection for lock screen |
| **v1.5.1** | Burn-in protection for lock screen (content shifts over time) |
| **v1.5** | New bold sun icon; in-app lock screen toggle; hourly lockscreen refresh |
| **v1.4.6** | Opaque modal sheets (no e-ink bleed-through) |
| **v1.4.3** | More distinct Liquid Glass look: larger temperature, glass panels, clearer layout |
| **v1.4.2** | Menu button; download-only updates with prompt; auto update check after refresh |
| v1.4.1 | Liquid Glass redesign + new icon; fresh implementation |
| v1.3.5 | OTA download to App Files with guided install prompt |
| v1.3.4 | Compact header (city + updated time on one line), 5-day forecast fixed |
| v1.3.2 | Menu (Place, °C/°F, version, Check Updates) |
| v1.3.1 | City name displayed bolder |
| v1.3.0 | OTA update system, auto-refresh on launch, hardware Home/Back exit, portrait & landscape modes |

---

## 📥 Installation

### 1. Download
Grab the latest release from the [Releases](https://github.com/Valblasp/XT-Weather/releases/latest) section:

- 👉 **[xtweather.xtapp](https://github.com/Valblasp/XT-Weather/releases/latest)** — Portrait edition *(~36 KB)*
- 👉 **[xtweatherland.xtapp](https://github.com/Valblasp/XT-Weather/releases/latest)** — Landscape edition *(~36 KB)*

### 2. Transfer to Device
1. Connect your **Xteink X4 Pro** to your computer via USB.
2. Copy `xtweather.xtapp` (and/or `xtweatherland.xtapp`) directly to the **root** of your SD card / internal storage.
3. Eject the device safely.

### 3. Install on XTOS Licorice
1. **Unlock Developer Mode (first time only)**:
   - On your Xteink, go to **Settings** ➔ **About**.
   - Tap **"Model" 10 times consecutively**. A notification will confirm that the **Ink App** drawer is now unlocked.
2. **Install**:
   - Open **All Files** on your device.
   - Tap the `.xtapp` file and select **Install**.
3. **Launch**:
   - Open the **Ink App** drawer from the side menu and tap **XT Weather**!

---

## 🧭 How to Use

- **Refresh**: Tap **Refresh** to reconnect to Wi-Fi and fetch the latest forecast. It also checks for a new app version.
- **Menu**: Tap **Menu** to open the settings sheet:
  - **Place** — Search for any city or town worldwide.
  - **Switch to °C / °F** — Toggle temperature units.
  - **Check updates** — Look for a new version manually.
  - **Close** — Dismiss the menu.
- **Exit**: Press the central **Home pad** or the **Back key** to return to the reader menu.
- **Update**: When a new version is detected, choose **Download**. The file is saved to **App Files** (never installed automatically), and a prompt tells you to open **All Files**, tap the `.xtapp` and choose **Install**.

---

## 🛠️ Tech Stack & Architecture

- **Runtime**: Native Lua mini-app host built into XTOS Licorice (API 2.0+).
- **Resolution**: Native 480 × 800 px and 800 × 480 px monochrome rasterization with e-ink refresh optimizations.
- **Weather API**: Powered by [Open-Meteo.com](https://open-meteo.com) (licensed under CC BY 4.0).
- **OTA Updates**: Version check via `version.json` hosted on GitHub. File downloads to device App Files storage.

---

## 📄 License & Acknowledgments

This project is open-source under the [MIT License](LICENSE).  

### Acknowledgments & Credits
- **Original Project & Author:** Originally based on and forked from the Weather mini-app by [Omer Faruk Inel](https://github.com/omer-faruq-xteink/touch-licorice-apps) (	ouch-licorice-apps), licensed under MIT. We gratefully acknowledge his pioneering work creating the initial Licorice app ecosystem.
- **Weather API:** Weather forecasts and geocoding courtesy of [Open-Meteo.com](https://open-meteo.com) (CC BY 4.0).
