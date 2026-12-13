# Bassdrive Radio App

A cross-platform application for listening to Bassdrive Internet radio (24/7 Drum & Bass) and archived shows. Built with Flutter for iOS, Android, macOS, Windows, Linux, and Web.

[![Latest Release](https://img.shields.io/github/v/release/v3rm0n/bassdrive-app?label=latest%20release&style=for-the-badge)](https://github.com/v3rm0n/bassdrive-app/releases/latest)
[![GitHub Workflow Status](https://img.shields.io/github/actions/workflow/status/v3rm0n/bassdrive-app/release.yml?style=for-the-badge)](https://github.com/v3rm0n/bassdrive-app/actions)

## Downloads

[![Web PWA](https://img.shields.io/badge/Web_PWA-151413?style=for-the-badge&logo=googlechrome&logoColor=white)](https://radio.maido.io/)
[![Android APK](https://img.shields.io/badge/Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/v3rm0n/bassdrive-app/releases/latest/download/app-release.apk)
[![macOS DMG](https://img.shields.io/badge/macOS-000000?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/v3rm0n/bassdrive-app/releases/latest/download/Bassdrive-Radio-macOS.dmg)
[![Windows Installer](https://img.shields.io/badge/Windows-0078D6?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/v3rm0n/bassdrive-app/releases/latest/download/Bassdrive-Radio-Windows-Setup.exe)
[![Linux AppImage](https://img.shields.io/badge/Linux_AppImage-FCC624?style=for-the-badge&logo=linux&logoColor=black)](https://github.com/v3rm0n/bassdrive-app/releases/latest/download/Bassdrive-Radio-Linux.AppImage)
[![Linux DEB](https://img.shields.io/badge/Linux_DEB-A81D33?style=for-the-badge&logo=debian&logoColor=white)](https://github.com/v3rm0n/bassdrive-app/releases/latest/download/Bassdrive-Radio-Linux.deb)

Portable Windows `.zip`, Windows `.msix`, Linux `.tar.gz`, Android Play `.aab`, and checksums are also attached to every [GitHub Release](https://github.com/v3rm0n/bassdrive-app/releases/latest). See [docs/distribution.md](docs/distribution.md) for signing, store publishing, and package manager setup.

Or install on macOS via Homebrew:

```bash
brew install --cask v3rm0n/tap/bassdrive-radio
```

<p float="left">
  <img src="screenshots/IMAGE1.PNG" alt="Live radio with the current show and next broadcast" width="19%" />
  <img src="screenshots/IMAGE5.PNG" alt="Broadcast schedule in local time" width="19%" />
  <img src="screenshots/IMAGE2.PNG" alt="Monday archive with a mini player" width="19%" />
  <img src="screenshots/IMAGE3.PNG" alt="Show episodes with listening progress" width="19%" />
  <img src="screenshots/IMAGE4.PNG" alt="Archive player with the Switch to live button" width="19%" />
</p>

<img src="screenshots/DESKTOP.PNG" alt="Desktop archive with the live radio player alongside it" width="98%" />

## Features

- **24/7 Live Radio**: Stream Bassdrive's round-the-clock Drum & Bass radio feed with a show poster, local broadcast times and a beat-reactive wordmark
- **Broadcast Schedule**: See what is on air now and up next in your local time, browse upcoming days, jump into matched show archives, and spot followed shows at a glance
- **Weekly Archive**: Browse by weekday or **Following**, or open [**Latest**](screenshots/LATEST.PNG) for new sets across the week. Tap a show to browse it, or use its play button to start the newest set without leaving the list
- **Show Pages**: Explore show archives with a quick **Play latest** action, date-stamped episode rows, air-date metadata, and episode search
- **Mini Player**: Control active live or archive playback while browsing Archive, Favourites, or Downloads
- **Progress & History Tracking**: Automatically saves your playback position every 5 seconds, resumes where you left off, and marks completed episodes
- **Favourites**: Save individual episodes with a heart from any list or the player, with instant search and sort/show filters
- **Offline Downloads**: Automatically caches played episodes for offline listening, with manual download support and a 2.0 GB storage limit
- **Listening Stats**: Track total listening time and split between live radio and archived shows, plus top shows and completion counts
- **Background Playback**: Continue listening with native lock-screen and media notification controls
- **Adaptive Cross-Platform Design**: Bundled offline typography (`Big Shoulders` + `Instrument Sans`), mobile bottom navigation, and a full player beside your library on wide desktop windows

### Saved moments

Tap **Save moment** during live playback. Open **Player options** (•••) for saved moments, the sleep timer, sharing and Settings. Add a note from the confirmation or return to **Saved moments** later. Bassdrive keeps the time, title and available schedule details on this device. It records no audio. Opening the list loads available archive days and checks the show and UTC broadcast start date. Choose a recording manually when the show is missing or several sets match. Playback starts ten seconds before the estimated point. Use the ten-second controls to adjust for edits or delay.

### Sync across devices

In Settings, choose **Sync across devices** and **Create library**. Use **Show pairing code** to back up the code privately. Anyone with the code can read or change your synced library. On another device, scan the QR code on iOS or Android, or enter the recovery code and choose **Restore**. See [sync storage, migration and measurements](docs/sync.md).

See [car integration checks and provisioning](docs/car-playback.md) for the status of Android Auto and CarPlay.

## Getting Started

### Prerequisites

- Flutter SDK pinned in [mise.toml](mise.toml)
- Dart SDK (3.0.0 or higher)
- Android Studio / Xcode (for mobile builds and simulators)

### Installation

```bash
git clone https://github.com/v3rm0n/bassdrive-app.git
cd bassdrive-app
flutter pub get
```

### Running the App

On a physical iPhone, launch debug builds through Xcode or `flutter run`. For an app you can reopen from the Home Screen, run `flutter devices`, then `flutter run --release -d <device-id>` with your iPhone's ID. You can install over a debug build signed by the same team without deleting the app.

```bash
# iOS development
flutter run -d <device-id>

# Android
flutter run -d android

# macOS
flutter run -d macos

# Windows
flutter run -d windows

# Linux
flutter run -d linux
```

### Building for Production

```bash
# iOS
flutter build ios --release

# Android
flutter build apk --release
# or
flutter build appbundle --release

# macOS
flutter build macos --release

# Windows
flutter build windows --release

# Linux
flutter build linux --release
```

## Architecture

The app is built using:

- **Flutter**: Cross-platform UI framework (Material 3 dark theme with custom broadcast theme extensions)
- **just_audio** and **audio_service** provide audio streaming, offline file playback, and media notification controls.
- **audio_service**: Background audio handling
- **dio**: HTTP client for archive API requests, live metadata polling, and episode downloads
- **shared_preferences**: Local persistence for listening progress, favourites, downloads index, and telemetry
- **google_fonts**: Bundled offline `Big Shoulders` and `Instrument Sans` font families
- **Service-oriented + ChangeNotifier**: Reactive state management across playback, downloads, and storage

### Project Structure

```
lib/
├── main.dart                 # App entry point and root navigation shell
├── models/                   # API and local state data models
├── services/                 # Playback, archive API, download, and storage services
├── screens/                  # Live, Archive, Show Detail, Favourites, Downloads, and Stats screens
├── ui/
│   ├── player/               # Speaker cone, live badge, timeline, and transport primitives
│   └── theme/                # Design tokens and ThemeExtension definitions
├── widgets/                  # Adaptive navigation, full player, mini player dock, and list items
└── utils/                    # Theme configuration and platform detection utilities
```

## Data Source

The app uses the Bassdrive JSON API:
- API endpoint: `https://bd.maido.io/api.json`
- Live stream URL is sourced from the API `live` field
- Archive data is sourced from the API `archive` field

## Platform Support

### Mobile (iOS & Android)
- Bottom navigation bar with prominent center Player deck button
- Persistent Now-Playing transport dock across browse tabs
- Touch-optimized controls and swipe-to-delete download management

### Desktop (macOS, Windows & Linux)
- 264px navigation sidebar with live speaker indicator
- 960px readable column with persistent bottom mini player
- Mouse and keyboard friendly layout scaling

## Permissions

### iOS
- Optional camera access to scan a pairing code
- Audio background mode (for playback when app is in background)

### Android
- Optional camera access to scan a pairing code
- Internet access
- Wake lock (prevent sleep during playback)
- Foreground service (for background playback)

### macOS
- Network client entitlement (for API and streaming)
- App Transport Security configured for HTTP streams
- App sandbox enabled

### Linux
- No special permissions required
- Tested on Ubuntu 22.04+
- Requires GTK3 and libsecret development libraries for building and a desktop keyring for sync

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

This project is open source and available under the MIT License.

## Acknowledgments

- [Bassdrive.com](https://bassdrive.com) for the 24/7 Drum & Bass radio stream
- The Flutter team for the framework
- All the DJs and shows featured in the archive

## Support

For issues, release history, or feature requests, see [GitHub Releases](https://github.com/v3rm0n/bassdrive-app/releases) or open an issue on GitHub.
