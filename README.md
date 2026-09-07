# 🏝️ NotchHub

> Sleek, native Dynamic Island for macOS with Media Controls, YouTube & Spotify Integration, Interactive File Shelf, and Volume HUD.

![macOS](https://img.shields.io/badge/macOS-14.2%2B-black?style=flat&logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange?style=flat&logo=swift)
![License](https://img.shields.io/badge/License-MIT-blue?style=flat)

**NotchHub** transforms your MacBook's notch into a functional, beautiful Dynamic Island. On notchless Macs or external displays, it renders a sleek floating island capsule at the top of the screen.

---

## ✨ Features

- 🎵 **Unified Media Island**:
  - Seamlessly controls **Spotify**, **Apple Music**, and **Google Chrome (YouTube)**.
  - Native playback controls (Play / Pause, Next Track, Previous Track).
  - **Live Progress & Interactive Seeking**: Click or drag across the waveform bar to jump to any part of the song.
  - **One-click App Focus**: Click the album artwork or track title to instantly bring the music player or YouTube tab to the front.
- 📁 **Notch File Shelf**:
  - Drag and drop files directly onto the notch to temporarily stash them.
  - Drag files out to Finder, Mail, Slack, or any app when you need them.
- 🎨 **Customizable Display Styles**:
  - **💧 Under-Notch Chin (Recommended)**: Hangs minimally right below the physical notch without blocking menu bar items.
  - **🙈 Hidden in Notch**: Fully conceals inside the notch when idle, only revealing upon hover or notification.
  - **🎧 Wings (iOS Style)**: Two compact ears peeking out from the left and right of the notch.
- 🔊 **Non-intrusive Volume HUD**: Minimalist volume level indicator directly hugging the island.
- ⚡ **100% Native & Lightweight**: Built strictly in Swift, SwiftUI, and AppKit with zero third-party dependencies.

---

## 🚀 Getting Started

### Prerequisites
- macOS 14.2 (Sonoma) or newer
- Xcode 15 or 16 (or Command Line Tools)

### Build & Run
```bash
# Clone repository
git clone git@github.com:HEXRA0/NotchHub.git
cd NotchHub

# Build app bundle
./scripts/build_app.sh

# Launch NotchHub
open build/NotchHub.app
```

---

## 📜 License
MIT License. Created by [HEXRA0](https://github.com/HEXRA0).
