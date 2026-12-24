# Auto Service+

Auto Service+ is an internal macOS utility for requesting temporary administrator privileges through Jamf Self Service+. The default shortcut is **Control–Option–Shift–Command–Y** (Hyper+Y). The default reason is **setup**. Change either in Settings.

## Requirements

- Apple Silicon with macOS 27.3 or later.
- Self Service+ with the Jamf Connect menu and temporary administrator requests enabled for your account.
- Accessibility permission for Auto Service+.
- Xcode or Command Line Tools with a macOS 27.3 or newer SDK to build.

The automatic reason entry currently supports the English Jamf dialog. Jamf still controls eligibility, authentication, and session duration.

## Build

Open `AutoServicePlus.xcodeproj` in Xcode and build the shared **AutoServicePlus** scheme for **My Mac**, or run:

```sh
xcodebuild -project AutoServicePlus.xcodeproj -scheme AutoServicePlus \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/xcode build
```

The app is at `build/xcode/Build/Products/Release/Auto Service+.app`.

For a local build with Command Line Tools:

```sh
./Scripts/build-local
```

The script creates `build/Auto Service+.app` and applies an ad hoc signature. No developer certificate or third-party dependency is needed for either local build path.

## Install

1. Move the app to a stable location such as `~/Applications`, then open it.
2. In **System Settings → Privacy & Security → Accessibility**, add and enable the built app. If macOS stops recognizing the permission after a rebuild, remove the old entry and add the current app again.
3. Set an appropriate request reason and shortcut. The app submits the saved reason immediately when you trigger a request.
4. Turn on **Open at login** if desired. Approve the entry in **Login Items** if macOS asks.

Open the app again in Finder or Spotlight to reach Settings, even when **Show in menu bar** is off.

## Verify

1. In Settings, choose **Test Shortcut**, then press the configured shortcut. Settings should display **Shortcut received** without contacting Jamf.
2. With no active admin session, trigger the shortcut normally. Check the request result and timer in Self Service+.
3. Trigger it again during an active session. The session should continue and Auto Service+ should stay silent.

Auto Service+ first looks for **Request Admin Privileges**. If the English label is missing, it tries the second-to-last titled menu item. It skips disabled items, submenus, and known English actions that end privileges. It only fills and confirms a newly opened Jamf window when it recognizes the reason prompt, a single empty non-password field, and a single eligible confirmation button. If the prompt cannot be recognized, check Self Service+ and continue manually.

## Source layout

- `Sources/main.swift` handles startup, settings, and the menu bar.
- `Sources/SettingsView.swift` defines the Settings window.
- `Sources/Shortcut.swift` records and registers keyboard shortcuts.
- `Sources/Jamf.swift` handles the Jamf request through macOS Accessibility.
