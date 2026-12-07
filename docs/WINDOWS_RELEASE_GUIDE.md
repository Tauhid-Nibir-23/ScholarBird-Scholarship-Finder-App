# ScholarBird — Windows Desktop Release & Installer Guide

**Target:** `apps/desktop` (`apps/desktop/windows`)

---

## 1. Toolchain Prerequisite Check (Current Workstation Status)

Running `flutter doctor -v` and `flutter build windows --release` on the current workstation reported:
- `[X] Visual Studio - develop Windows apps`
- Error (`exit code 1`): `Unable to find suitable Visual Studio toolchain. Please run flutter doctor for more details.` (`Visual Studio not installed; install "Desktop development with C++" workload`).

> **Honest Status Notice:** Because Visual Studio + C++ Desktop development components are not installed on this local machine, native Windows `.exe` compilation and Inno Setup installer generation **have not executed locally** and cannot be signed off from this machine. Automated Windows build verification is configured on GitHub Actions (`runs-on: windows-latest`) in `.github/workflows/ci.yml` and `.github/workflows/release.yml`.

---

## 2. Configured Windows Metadata & Packaging Assets

1. **Application Identity & Version Resource (`apps/desktop/windows/runner/Runner.rc`):**
   - Updated `CompanyName` (`ScholarBird`), `ProductName` (`ScholarBird`), `FileDescription` (`ScholarBird — Fly Towards Your Future`), `LegalCopyright`, and `VERSION_AS_STRING` bound from `apps/desktop/pubspec.yaml` (`1.0.0+1`).
   - Window caption configured in `apps/desktop/windows/runner/main.cpp` (`ScholarBird — Fly Towards Your Future`, initial size `1280x760`).
2. **Application Icon:** `apps/desktop/windows/runner/resources/app_icon.ico` (`33,772` bytes) linked as `IDI_APP_ICON`.
3. **Runtime Dependencies:**
   - Flutter Windows release output (`apps/desktop/build/windows/x64/runner/Release/`) includes `scholarbird.exe`, `flutter_windows.dll`, compiled C++ plugin DLLs (`app_links`, `file_selector`, `printing`, `url_launcher`, etc.), and `data/` (`flutter_assets`, `icudtl.dat`, `app.so`).
   - Target Windows 10/11 client PCs require the Microsoft Visual C++ 2015–2022 Redistributable (`x64`) installed (standard on updated Windows 10/11 systems or bundled/checked by the installer).

---

## 3. Building on a Equipped Windows Machine / CI Runner

### Prerequisites
- Visual Studio 2022 with **"Desktop development with C++"** workload (MSVC v143 toolset, Windows 10/11 SDK, CMake)
- [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`ISCC.exe`) for creating the end-user setup executable

### Commands
```powershell
flutter config --enable-windows-desktop
flutter pub get
Push-Location apps\desktop
flutter build windows --release --dart-define-from-file=../../config/env/production.json
Pop-Location
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" apps\desktop\windows\installer\scholarbird_setup.iss
```
Installer output: `apps/desktop/windows/installer/Output/ScholarBird-Setup-1.0.0-x64.exe` (gitignored).

### Code Signing Note
Before distributing outside controlled internal testers, sign both `scholarbird.exe` and `ScholarBird-Setup-*.exe` with an organization EV/OV Authenticode certificate using `signtool.exe` to prevent Windows SmartScreen warnings.
