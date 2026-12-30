# NikSwitcher 0.1 – System Prototype Plan

> Historical design document. See the [README](README.md) for implemented features and current limitations.

**Status:** The agreed first stage of development.

**Platform:** Apple Silicon, macOS, native build arm64.

**Target version of the product:** [NikSwitcher 1.0](PRODUCT_SPEC.md), [technical architecture](TECHNICAL_PLAN.md).

## 1. Purpose

Verify that a keyboard shortcut can correct the last word in the focused editor, switch the active input source and reverse both changes immediately.

With English active, type `ghbdtn` and tap Shift twice. The word should become `привет` and the input source should switch to Russian. Repeat the gesture without moving the test Macet to restore the original text and English layout.

Use the system keyboard maps for all supported physical sequences. The example is a test case.

## 2. Boundaries of the prototype

| Included | Delayed |
|---|---|
| EN and RU, both directions | UK and CS (0.3 and 0.4) |
| Manual conversion of current or last confirmed word | Automatic recognition (0.2) |
| Immediate undo of the last manual operation | Entry history |
| Double Shift without delaying the usual keys | Single Shift |
| Minimum menu bar, access status, output | Full Settings, Exclusions and Auto-Start window (0.5) |
| Context Checking and Safe Failure | Complex language models |
| Complete local work | Telemetry and Network Server (not included in 1.0) |

## 3. System components

| Component | Responsibility |
|---|---|
| `NikSwitcherApp` | SwiftUI MenuBarExtra, layout code, permission status, Quit command. |
| `PermissionService` | Verification of required system permissions, response to recall and Secure Input. |
| `KeyboardEventTap` | Obtaining available key events and modifiers; callback does not delay normal input. |
| `LayoutService` | Receiving the current and two configured system sources, translating physical keys through `UCKeyTranslate`, verifiable switching. |
| `InputCore` | Limited buffer of the current token, its invalidation, Double Shift status, creation of a conversion plan. |
| `ContextMonitor` | Identification of the application and input field, change of focus, signs of protected input. |
| `CorrectionExecutor` | Backspace + Unicode in Confirmed Context, Update and Verify the Source. |
| `UndoRecord` | Brief information about the successfully completed recovery operation. |

Use one Xcode target and a small, testable Swift module.

## 4. Manual operation algorithm

1. The user is typing the word. NikSwitcher temporarily stores only the necessary physical keystrokes and the actually obtained token within the current context.
2. The Double Shift gesture is determined after two short self-clicks. Single Shift, Shift + symbol, auto-repeat and system combinations retain normal behavior.
3. If there is a fresh confirmed `UndoRecord` In the same context, the team applies undo. Otherwise, the conversion is formed into the other of the two supported layouts.
4. The system translator reproduces physical keystrokes in the target source, saving the letter case. If the buffer is lost, with an explicit manual command, limited reading of the verified or explicitly highlighted word and unambiguous matching from system layouts are allowed. In case of unsupported source, unfinished composition or inability to confirm the integrity of the word, the operation is canceled.
5. The original token, the current focus and the absence of a new input changing the position of the cursor are checked. For a protected or unclear field, the conversion is not performed.
6. This method is used by Backspace + Unicode. In a simple case, only the confirmed word is deleted and the target text is entered. If the word is already completed with a space, processing takes into account the exact previously delivered separator and stores it; for 0.1 this is allowed only with the verified behavior of the field.
7. The system source is switched, the result is checked. If successful, a temporary entry is retained for immediate undo.
8. When the focus changes or the result is uncertain, the synthetic action stops. If the replacement has already been performed, the reverse operation is permissible only with a confirmed changed range.

Backspace + Unicode is a testable first strategy. AX is used for context checking and, if necessary, is explored as an alternative way to edit a specific field. If the correctness of the editor cannot be proved, the prototype does not interfere with it. The automatic mode will appear in 0.2, where the separator must first pass normally.

## 5. Shortcut

- Selected from the Fix and Immediate Cancel button menu: Double Shift (default), F12, F18, Ctrl + Shift + Space, Ctrl + Shift + F12. The setting is stored locally. When selecting a separate key or combination, the system observer intercepts only the selected combination.
- The offered window for the second short press is 250 ms.
- The normal Shift goes straight into the system. Exhaustion of the window simply cleanses the state of the recognizer.
- Entering other keys, a long Shift or changing context cancels an unfinished gesture.

## 6. First sprint

| All right | Responsibility | Result |
|---|---|---|
| 1 | Preparation of Xcode | Selected tools and SDK, debug application arm64 starts. |
| 2 | Creating a permanent application identity | Bundle ID, a consistent way of debugging signatures, rebuilds with the same identity. |
| 3 | Minimum menu and permissions | Source status, input availability, output. |
| 4 | Receipt and translation of events | Both layouts are detected and switched, test sequences are created. |
| 5 | Manual conversion/undo | An arbitrary EN/RU-supported token with Double Shift works, without a language dictionary. |
| 6 | Integration audits | TextEdit, Chrome, Google Docs, Telegram, secure input, auto-addition and change of focus. |
| 7 | Report and decision on transition | Results, delays, failures and confirmed field types are recorded; plan 0.2 is specified. |

Preliminary horizon - about a week on the prepared environment. This is a reference point for technical risk testing; the timing of subsequent versions is specified after the prototype.

A free Apple Developer account is available for the local prototype. From day one, a permanent bundle ID and a stable signature scheme are used. A 1.0 public release requires Developer ID and notarization, and an Apple Developer Program membership costs $99 per year (local pricing may vary). [Signature and identity](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), [Apple Developer enrollment](https://developer.apple.com/help/account/membership/program-enrollment).

## 7. Meaningful test cases

| ID | Verification | Expected output |
|---|---|---|
| P01 | EN `ghbdtn` → Double Shift | `привет`, system layout RU. |
| P02 | RU `руддщ` → Double Shift | `hello`, English layout. |
| P03 | Other words with mixed capitalization | Convert to actual physical keys, case preserved. |
| P04 | Immediate Double Shift after fix | Both text and input source are restored. |
| P05 | Single Shift and Shift+letter | Do not start the conversion; normal input is not delayed. |
| P06 | A word after another text and a space after the word | Only the permissible range has been changed, the adjacent text and space have been saved. |
| P07 | Backspace in front of manual command | Use the current token or skip the edit safely. |
| P08 | Moving the cursor, inserting, highlighting | The outdated token is reset. |
| P09 | Change the application or fast next input | Correction of the old context does not apply in the new field. |
| P10 | Auto-addition of the Chrome address bar | Backspace should not delete someone else's text; in case of doubt, the operation is skipped. |
| P11 | Inaccessible or protected field | There is no processing or saving of the input word. |
| P12 | Withdrawal of permission, deactivation of event tap | The usual keyboard works, the condition is explained in the menu. |
| P13 | Re-build with the same signature | Systemic identity and permissions are checked. |
| P14 | Working without the Internet | All prototype functions remain available. |
| P15 | Network surveillance and diagnostics | There are no outgoing requests, words are not saved in logs and on disk. |

### Wednesday matrix

| Annex/field | EN → RU | RU → EN | Undo | Neighbouring text/focus | Status |
|---|---|---|---|---|---|
| TextEdit | — | — | — | — | Pending |
| Chrome input / textarea | — | — | — | — | Pending |
| Chrome address bar | — | — | — | — | Upcoming, including auto-completion |
| Google Docs | — | — | — | — | Pending |
| Telegram | — | — | — | — | Pending |

Starter is the current macOS on Apple Silicon after installing Xcode. For later versions, macOS 15.x, 26.x and 27.x are used in the full matrix. Actual versions and availability of test machines are recorded in the report.

## 8. Criteria for transition to 0.2

TextEdit, Chrome (regular text fields), Google Docs, and Telegram have tested at least one secure strategy for converting both ways and immediately cancelling, without losing neighboring characters and conflicts with conventional input. If a particular type of field is not supported, it is recorded in the report. Then a decision is made to continue, adjust the executor or limit the declared compatibility.

Until this test is completed, the development of self-correction on full-scale models does not begin. After 0.1, version 0.2 uses regular Swift structures, EN/RU frequency lists, simple thresholds, and false positive measurements. The data and format are selected based on the results of the model experiment.
