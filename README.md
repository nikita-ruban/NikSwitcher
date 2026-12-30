# NikSwitcher

NikSwitcher is an open-source menu bar utility for Apple Silicon Macs. It corrects words typed with the wrong keyboard layout and switches the input source for the next word. Processing stays on your Mac.

**Development prototype 0.3.1** supports English and Russian. Open Settings to configure automatic correction after a space, manual correction and undo, or a separate layout shortcut such as Control + Shift. The detector uses local word frequencies, short-word context and limited typo rules. Read the [0.2 evaluation](PROTOTYPE_0.2_TEST_REPORT.md) for historical results.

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

Source code is licensed under the [Apache License 2.0](LICENSE). Frequency dictionaries have [separate attribution and licensing terms](Packages/NikSwitcherCore/Sources/InputCore/Resources/LEXICON-LICENSE.md).
