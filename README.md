# Coax client downloads

**[Download Coax 0.1.6 for Android, TV, desktop and web](https://github.com/keithah/coax-clients/releases/tag/v0.1.6)** · [All releases](https://github.com/keithah/coax-clients/releases)

The release page lists available test builds, installation instructions and checksums. Each client needs a coax server.

- **Android, Android TV and Fire TV** — [Download the APK](https://raw.githubusercontent.com/keithah/coax-clients/main/android/coax.apk). For updates to a sideloaded copy, open **Settings → This device**. Store installs use their store for updates.
- **iPhone, iPad and Apple TV** — [Join the TestFlight beta](https://testflight.apple.com/join/HgF397SK). External beta availability depends on Apple review.
- **Browser** — Extract the web download into the coax data directory, then open `/tv/` on the server.

The Android app checks [versions.json](versions.json) for new builds. The [Android folder](android/) includes the matching FFmpeg source and build script.
