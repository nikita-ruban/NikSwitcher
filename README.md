![NikSwitcher — keyboard layout correction for macOS by Nikita Ruban](Design/Release/nik-cover.png)

# NikSwitcher

**A native macOS app by [Nikita Ruban](https://nikitaruban.com/)** · Apple Silicon · macOS 15+ · Open source

You meant to type **привет** but got **ghbdtn**. NikSwitcher can recover the word from the keys you pressed and switch the layout for your next word. If you meant to keep the original, repeat the correction shortcut immediately.

[Visit the product page](https://nikitaruban.com/nikswitcher/) · [Build from source](#build-and-test) · [Read the design](PRODUCT_SPEC.md) · [Report an issue](https://github.com/nikita-ruban/NikSwitcher/issues)

## A look at 1.0

The release candidate runs locally. A public installer is pending Developer ID signing, notarization and clean-install testing. The images below show the candidate with sample preferences.

![General settings with automatic correction, Double Shift and Control + Shift](Design/Release/settings.png)

| While you type | What happens |
| --- | --- |
| Finish a word with a space | Automatic mode checks the word against your selected layouts. Ambiguous words can be left alone. |
| Tap Shift twice | Correct the last word or immediately undo a correction. Choose a different shortcut in Settings. |
| Press Control + Shift | Cycle through primary languages when this optional shortcut is enabled. |

The candidate supports English, Russian, Ukrainian and experimental Czech input. Choose the interface language independently. The app uses local dictionaries, with no account, subscription or telemetry.

<details>
<summary>First launch and privacy</summary>

![Quick start in dark mode with sample permission states](Design/Release/welcome.png)

Quick start explains macOS permissions and can be reopened in Settings. Input Monitoring detects keystrokes. Accessibility checks the active field and edits text. The app skips protected fields and edits it cannot verify. Editor support varies. Test in a scratch document before relying on correction in a new editor.

</details>

## Source availability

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
