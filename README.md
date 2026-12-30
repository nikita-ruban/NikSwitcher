![NikSwitcher for macOS. Free, open source and fully offline. Фрщо → Ahoj](https://raw.githubusercontent.com/nikita-ruban/NikSwitcher/main/Design/Release/nik-cover.png)

# NikSwitcher

I built NikSwitcher to fix words I type with the wrong keyboard layout on my Mac. It’s a free, open-source menu bar app that works offline and keeps what you type on your Mac.

[Product page](https://nikitaruban.com/nikswitcher/) · [Build from source](#build-and-test) · [Report an issue](https://github.com/nikita-ruban/NikSwitcher/issues)

## Why I built it

I’m [Nikita Ruban](https://nikitaruban.com/), a performance marketer based in Prague. I often switch languages halfway through a message, especially when I’m talking about Google Ads. By the time I spotted the first word in the wrong alphabet, I’d usually typed another three.

I wanted a switcher I could leave running without wondering where my keystrokes went. I used AI to help me write Swift and work through the awkward cases, like what happens if I keep typing while the app fixes the previous word. That’s also why undo restores both the text and the keyboard layout.

I use NikSwitcher on my own Mac now. The part I like most is how rarely I have to think about it. I’ve shared the source so you can see how the app works and adapt it to the way you type.

## How it works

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

## Source versions

The screenshots show NikSwitcher 1.0 on Apple Silicon with example settings. This repository provides source code for building locally.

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
