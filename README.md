# NikSwitcher

NikSwitcher is an open-source menu bar utility for Apple Silicon Macs. It corrects words typed with the wrong keyboard layout and switches the input source for the next word. Processing stays on your Mac.

**This branch contains the 0.1 manual prototype.** It supports English and Russian with immediate undo. The [development branch](https://github.com/nikita-ruban/NikSwitcher/tree/development/0.2) adds automatic correction and a settings window. This repository contains development builds. Editor compatibility is still being tested.

The menu lets you replace Double Shift with F12, F18, Control + Shift + Space or Control + Shift + F12. The same shortcut undoes a correction.

## Keyboard permissions

Run the app and click its menu bar icon. In **System Settings → Privacy & Security**, enable NikSwitcher under **Accessibility** to verify and edit text and **Input Monitoring** to detect keystrokes. Return to the app and check Diagnostics. Restart if macOS asks. You can pause monitoring from the menu.

## Try a correction

1. Enable English and Russian input sources in macOS. Open a blank TextEdit document and choose English.
2. Type `ghbdtn` using the keyboard. Tap Shift twice without pressing another key. The word should become `привет` and the input source should switch to Russian.
3. Repeat the shortcut immediately to restore the original word and English layout. Try `руддщ` with Russian active to get `hello`.

Use a scratch document. Some editors do not expose enough text or selection information for a safe replacement. Secure fields and unverified edits are skipped.

## Build and test

Use macOS 15 or later, Apple Silicon and Xcode with Swift 6. Open `NikSwitcher.xcodeproj` and select the NikSwitcher scheme, or build from the repository root.

```sh
xcodebuild -project NikSwitcher.xcodeproj -scheme NikSwitcher \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath .build-cache/Xcode build
swift test --package-path Packages/NikSwitcherCore
```

The Debug app is in `.build-cache/Xcode/Build/Products/Debug/NikSwitcher.app`. Core tests do not require keyboard access. For integration tests, use one consistently signed installation. Changing its signature or running a different copy can cause macOS to request access again.

## Project guide

- [Product goals](PRODUCT_SPEC.md) and [technical design](TECHNICAL_PLAN.md) describe the proposed 1.0 release.
- [Comparative research](RESEARCH.md) covers Punto Switcher and Caramba Switcher.
- [Manual correction plan](PROTOTYPE_0.1.md), [early test results](PROTOTYPE_TEST_REPORT.md) and [automatic correction plan](PROTOTYPE_0.2.md) trace the first two milestones.
- AppKit manages the menu bar in `App/`. System integration lives in `MacIntegration/`. The standalone Swift package in `Packages/NikSwitcherCore/` contains the input logic and tests.

## License

Source code is licensed under the [Apache License 2.0](LICENSE).
