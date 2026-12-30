![NikSwitcher for macOS. Free, open source and fully offline. Фрщо → Ahoj](https://raw.githubusercontent.com/nikita-ruban/NikSwitcher/main/Design/Release/nik-cover.png)

# NikSwitcher

**Free, open-source keyboard layout correction for macOS.** NikSwitcher runs entirely offline. Your typing stays on your Mac. No telemetry, no account, no subscription.

[Product page](https://nikitaruban.com/nikswitcher/) · [Build from source](#build-and-test) · [Report an issue](https://github.com/nikita-ruban/NikSwitcher/issues)

## Why I built it

I kept getting halfway through a sentence before noticing I was typing in the wrong layout. I tried several switchers. They solved the typing problem, but I kept seeing data sent to remote servers, sometimes in countries where I wasn’t comfortable having my data processed.

I wanted a keyboard utility I could use with the network disconnected and whose code anyone could inspect. That’s why I built NikSwitcher.

— [Nikita Ruban](https://nikitaruban.com/)

## Meet NikSwitcher 1.0

**Фрщо → Ahoj**. Those are the same four keys on Ukrainian and Czech keyboards. With automatic correction enabled, pressing Space lets NikSwitcher check the word and switch the layout for the next one. If the spelling is ambiguous, it can leave the word alone.

Choose **any pair** of **English, Czech, Ukrainian and Russian**, or enable more than two. Only your selected languages take part in correction and switching. You can set the interface language separately. I plan to add more languages.

![NikSwitcher General settings showing automatic correction and keyboard shortcuts](https://raw.githubusercontent.com/nikita-ruban/NikSwitcher/main/Design/Release/settings.png)

| Action | How it works |
| --- | --- |
| Correct a word | Tap Shift twice or set a different shortcut, such as Tab. |
| Undo a correction | Repeat the shortcut immediately to restore the previous text and layout. |
| Switch layouts | Enable Control + Shift to cycle through your chosen languages. |

## Privacy built into the app

- **Fully offline.** The app checks words against dictionaries bundled on your Mac. It doesn’t send keystrokes or text to a server.
- **No telemetry.** No tracking, analytics or usage reports. No account or subscription.
- **No typing history.** A short-lived buffer in memory supports correction and undo. You can pause monitoring from the menu bar.
- **You decide what to allow.** Input Monitoring detects keystrokes. Accessibility checks the active field and lets NikSwitcher replace text. Protected fields are skipped.

<details>
<summary>Quick start and macOS permissions</summary>

![Quick start showing the Ahoj example and macOS permission checklist](https://raw.githubusercontent.com/nikita-ruban/NikSwitcher/main/Design/Release/welcome.png)

Open Quick start again from Settings to review access. Editor support varies. Try a scratch document before relying on correction in a new editor.

</details>

## Availability

NikSwitcher 1.0 is a release candidate for Apple Silicon Macs running macOS 15 or later. The screenshots show that candidate with example settings. A public installer is not available yet.

This branch currently contains **0.3.1** (automatic correction and settings). The [development branch](https://github.com/nikita-ruban/NikSwitcher/tree/development/0.2) tracks earlier public builds. The four-language features above belong to 1.0.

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
