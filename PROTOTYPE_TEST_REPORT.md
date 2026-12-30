# NikSwitcher 0.1 – Prototype Test Report

Verification environment: macOS, arm64, Xcode and Swift 6.

## Build and core checks

| Verification | Result |
|---|---|
| `xcodebuild` Debug, macOS arm64 | Passed |
| `codesign --verify` | Successfully (ad-hoc debugging signature) |
| `swift test`, InputCore | 8 tests, 0 errors |
| Physical EN/RU conversion | Tested with physical keyboard test tables |
| Double Shift and Single Shift | Tested in deterministic unit tests |
| Token boundaries, spaces, Backspace, invalidation | Tested in unit tests |

## Testing in real applications

Accessibility and Input Monitoring must be provided to run the observer. It is necessary to start the assembled prototype and enable monitoring. Until the actual check, all lines below have the status of "waiting."

| Application / field | EN → RU | RU → EN | Undo | Preservation of text, cursor | Status |
|---|---|---|---|---|---|
| TextEdit, new document | — | — | — | — | Waiting |
| Chrome, Test Input and Textarea | — | — | — | — | Waiting |
| Chrome, address bar | — | — | — | — | Waiting |
| Google Docs, a test document | — | — | — | — | Waiting |
| Telegram, unsent test input | — | — | — | — | Waiting |

Planned scenarios include `ghbdtn` ↔ `привет`, `руддщ` ↔ `hello`, capital letters, one trailing space, fast switching between windows, single Shift, Shift+letter, undo, protected field and inaccessible AX context.

## Replacement strategy

Select the exact suffix through Accessibility or Shift + Left, verify the range, and insert Unicode in one operation. This avoids partial deletion if a series of Backspace events fails. Verify the resulting text in the same field before changing the layout. Stop on focus changes or inconclusive results.

## Verification limits

The initial tests did not establish global event handling or editor compatibility. The user controls all permission grants. The [0.1 acceptance criteria](PROTOTYPE_0.1.md) require integration evidence.

## Menu and single-instance checks

The menu bar icon now uses a fixed 15 × 12 pt NSStatusItem image. A native NSMenu with English and Russian labels replaces the diagnostic panel. A process lock and running-app check left one instance after a second launch with `open -n`. The build and eight core tests passed.

## Permission checks

System Settings showed Accessibility and Input Monitoring enabled. With Russian active, the physical keys `g h b d t n` produced `привет` in a blank TextEdit document. The automation tool could not press a modifier on its own, so this check did not validate Double Shift or undo.

## F18 retest

The arm64 Debug build and eight tests passed. Launching with `-correctionShortcut f18` revealed missing permissions after ad-hoc signing. TextEdit applied its own capitalization and F18 did not correct the word. A local Chrome fixture provided an input, textarea, contenteditable and secure field for further testing.

Subsequent changes added an explicit Accessibility request, automatic monitoring after approval and diagnostics that omit typed text. The AXSelectedText path checks its result. The Unicode fallback requires a confirmed selection and an unsupported direct edit. It checks posting permission only when needed.
