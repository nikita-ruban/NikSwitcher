# NikSwitcher 1.0 – Technical Development Plan

> Historical design document. See the [README](README.md) for implemented features and current limitations.

**Revision:** 0.2 (agreed after architectural review) · 27 December 2026

**Status:** architecture and implementation plan

**Related documents:** [Product concept](PRODUCT_SPEC.md), [Competitor research](RESEARCH.md), [prototype plan 0.1](PROTOTYPE_0.1.md).

## 0. Adopted development strategy

First validate manual EN/RU conversion, undo and the macOS input pipeline in 0.1. Then evaluate automatic correction after a space. The original roadmap scheduled Ukrainian for 0.3 and Czech for 0.4. The README tracks actual delivery.

The [prototype plan](PROTOTYPE_0.1.md) proposed testing Backspace and Unicode insertion with context checks. Measure ordering and latency before intercepting delimiters. Exclude single Shift and telemetry. Defer complex models, storage optimizations and delivery estimates until prototype results are available.

## 1. Summary decision


NikSwitcher 1.0 is offered as a native macOS application on Swift 6 for Apple Silicon. The interface is SwiftUI and AppKit. The application runs on a single user process, without network components, keyboard drivers or a privileged demon.

Automatic correction is performed by a local hybrid algorithm: accurate reconstruction of clicks through system layouts, frequency dictionaries for four languages, symbolic statistical model and conservative confidence assessment. This approach allows you to recognize short words, distinguish close languages, explain the solution, test it independently of the operating system and distribute the algorithm along with language resources.

| Decision | Choice 1.0 |
|---|---|
| Platform | macOS 15+ (offered minimum), arm64, Apple M1 and newer |
| Main language | Swift 6, strict concurrency checking |
| Interface | SwiftUI, AppKit, macOS menu bar |
| Build | Xcode, Xcode project, and Swift Package Manager |
| Keyboard events | Quartz Event Services / Core Graphics |
| Input sources | HIToolbox / Text Input Sources, `UCKeyTranslate` |
| Context and editing | NSWorkspace and Accessibility for context verification; synthetic Backspace + Unicode via Core Graphics, after PoC validation |
| Recognizing | Own local core: dictionaries + symbol n-grams + rules |
| Language resources | Versioned resource set EN, RU, UK, CS, reproducible generator |
| Model build tools | Python 3, isolated environments, fixed dependency versions |
| Storage | UserDefaults and local JSON for configuration, resources and exceptions |
| Auto-start | ServiceManagement, `SMAppService.mainApp` |
| Spreading | GitHub Releases or public repository of the project, signed and notarized `.app` ZIP/DMG |
| License of code | Offered Apache-2.0; language data licensed separately by origin |
| Distribution statistics | GitHub Releases Public Download Counter, without an application network client |
| Tests | Swift Testing/XCTest, synthetic keyboard events, manual integration checks |

The proposed macOS 15 minimum is chosen as a compromise between the modern stack and the reach of early Apple Silicon. It must be fixed after checking the system APIs on the minimum version. On 27.12.2026, the available desktop computer reports macOS 26.2 and arm64, but `xcode-select` It does not find active development tools. Prior to the first prototype, you will need to install Xcode and determine the SDK. The actual compatibility of the interception and replacement mechanism with the editors has not yet been verified.

## 2. Stack and rationale

### 2.1. Swift and System APIs

Swift is convenient for native arm64 application and direct access to Apple frameworks. The recognition core remains a regular Swift module without dependence on UI and keyboard interception. System adapters isolate platform features.

| Layer | Technology | Appointment |
|---|---|---|
| Core | Swift, Foundation | Types of Events, Rules, Tokenization, Evaluation and Decision |
| UI | SwiftUI `MenuBarExtra`, `Settings`, AppKit `NSPanel` if necessary | Menu, settings, non-activating language selection |
| Focus | `NSWorkspace`, `AXUIElement` | Active application, focused element and supported attributes |
| Events | `CGEvent.tapCreate`, `CGEvent`, `CFMachPort` and `CFRunLoop` | Access to permitted key events and context changes |
| Permits | `AXIsProcessTrustedWithOptions` CG functions for listen/post access | Definition and request of access in accordance with the OS |
| Layouts | TIS API and `UCKeyTranslate` | Source list, current source selection, physical key translation to Unicode |
| Launch | `SMAppService.mainApp` | Registration and deletion of login item |
| Diagnostics | `OSLog` and `os_signpost` | State, duration, reasons for omission without user text |

The exact TIS signatures and permission check functions are checked against the SDK headers after Xcode is installed. Support `UCKeyTranslate` Core Graphics events, `AXUIElement` SMAppService is confirmed by Apple directories. [CGEvent](https://developer.apple.com/documentation/coregraphics/cgevent), [UCKeyTranslate](https://developer.apple.com/documentation/coreservices/1390584-uckeytranslate), [AXUIElement](https://developer.apple.com/documentation/applicationservices/axuielement_h), [Accessibility trust](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions), [MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra), [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice).

### 2.2. Why Your Own Language Model

The first version needs to recognize intent by one short word and physical keys. General-purpose language classifiers usually evaluate a string rather than matching possible layouts. A small vocabulary of frequencies and n-grams allows you to compare all four converted candidates under the same conditions, apply user rules, calibrate thresholds, and publish model data.

`NaturalLanguage.NLLanguageRecognizer` It can evaluate the language of a fragment and generate hypotheses with probabilities. It should be included only as an experimental comparative classifier in the study of quality. The core solution 1.0 depends on the reproducible open model, not on the closed weights of the system recognizer. [Apple NLLanguageRecognizer](https://developer.apple.com/documentation/naturallanguage/nllanguagerecognizer).

Core ML, large neural networks, external LLMs and cloud queries for language processing are not required for the selected architecture. The efficiency threshold of the basic statistical model will be tested before deciding on a more complex model.

### 2.3. Build and distribution

Recommended regular Xcode app target with arm64, constant bundle identifier and `LSUIElement=true`. The kernel is designed as a local Swift Package. Direct use of the macOS API remains in a separate module. For the first release, all runtime dependencies should be limited to system frameworks unless the prototype shows the need for an additional library.

From the first prototype, a permanent bundle identifier and stable builds signature via Xcode are secured to reduce the risk of repeated TCC requests after rebuilds. At the local stage, you can use a free Apple Developer account and a suitable signature for debugging. A paid Apple Developer Program membership (US$99 per year, regional price may vary) is required for Developer ID and public distribution. [Signature requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), [Apple Developer enrollment](https://developer.apple.com/help/account/membership/program-enrollment).

Releases are distributed directly. Public release requires Developer ID Application, Hardened Runtime, secure CI credentials, notarization and Gatekeeper verification. The choice of direct distribution simplifies the experiment with global input, while not removing the system permissions of the user. [Apple: Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

A separate auto-update mechanism is not required in version 1.0. The user can install new versions manually from the public release page. The program retains full autonomy when manually installing updates.

## 3. Architecture

### 3.1. Components of the application

```mermaid
flowchart LR
    A[macOS: CGEvent] --> B[KeyboardEventTap]
    C[macOS: AX and NSWorkspace] --> D[ContextMonitor]
    E[macOS: TIS and UCKeyTranslate] --> F[LayoutService]
    B --> G[InputCoordinator]
    D --> G
    F --> G
    G --> H[InputCore]
    H --> I[CandidateGenerator]
    I --> J[LanguageScorer]
    K[Lexicons and n-grams] --> J
    J --> L[DecisionEngine]
    M[Preferences / Exceptions] --> L
    L --> G
    G --> N[CorrectionExecutor]
    N --> O[Active application]
    N --> F
    N --> P[UndoRecord]
    Q[SwiftUI / AppKit] <--> G
    Q <--> M
```

### 3.2. Limits of responsibility

| Module | Responsibility |
|---|---|
| `NikSwitcherApp` | Application life cycle, composition root, menu, settings, permission request, onboarding |
| `InputCore` | Clean models, entry processing, candidate generation, rules, language scores and decision |
| `MacIntegration` | Event tap, layouts, context, AX, patch execution, system adapters |
| `SettingsStore` | Validated configuration, schema versions, local exceptions |
| `LanguageResources` | Data packet, manifest, integrity control and downloaders |
| `ModelBuilder` | Reproducible generation of dictionaries and n-grams in the development phase |
| `Evaluation` | Separate enclosure and CLI to evaluate accuracy, completeness, performance |

`InputCore` It does not import AppKit, Accessibility, Core Graphics or network APIs. The application lacks network modules, analytics integrations and telemetry.

### 3.3. Proposed repository structure

```text
NikSwitcher/
├── RESEARCH.md
├── PRODUCT_SPEC.md
├── TECHNICAL_PLAN.md
├── PROTOTYPE_0.1.md
├── NikSwitcher.xcodeproj/
├── App/
│   ├── NikSwitcherApp.swift
│   ├── AppController.swift
│   ├── Menu/
│   ├── Settings/
│   ├── Onboarding/
│   └── Resources/
├── Packages/
│   └── NikSwitcherCore/
│       ├── Package.swift
│       ├── Sources/
│       │   ├── InputCore/
│       │   ├── LanguageResources/
│       │   └── SettingsStore/
│       └── Tests/
├── MacIntegration/
│   ├── KeyboardEventTap.swift
│   ├── LayoutService.swift
│   ├── KeyboardTranslator.swift
│   ├── ContextMonitor.swift
│   ├── PermissionService.swift
│   ├── InputCoordinator.swift
│   └── CorrectionExecutor.swift
├── Tools/
│   ├── ModelBuilder/
│   └── Evaluation/
├── Models/
│   ├── manifest.json
│   ├── en/
│   ├── ru/
│   ├── uk/
│   └── cs/
├── Tests/
│   ├── Fixtures/
│   ├── MacIntegrationTests/
│   └── Evaluation/
├── LICENSE
└── THIRD_PARTY_NOTICES.md
```

It's a plan to organize the source code. Project files and development tools will be created during the implementation phase. Module directories should be entered as appropriate code becomes available.

### 3.4. Execution model and concurrency

- UI and the creation/closure of system windows – MainActor
- Event tap is a dedicated sequential run loop. Its callback performs only minimal synchronous actions and transmits data to the coordinator. Normal input is instantaneous; classification and execution do not block callback.
- `InputCoordinator` He has a state of input in the same consecutive queue. Context changes, new events, manual commands and correction confirmations are handled in an orderly manner.
- Resource loading, model preparation and Accessibility operations potentially blocking callback occur outside of event tap; results have context and audit identifiers to protect against the application of an outdated solution.
- Models are immutable during analysis. The updated rule table or configuration is replaced entirely.

A separate system hook must return within a tight time budget. If the budget is exceeded, a specific correction is missed. If macOS disables event tap by timeout, the input state is cleared, the program reports an error and makes a limited recovery attempt. [Apple: CGEventTapEnable](https://developer.apple.com/documentation/coregraphics/cgevent/tapenable%28tap%3Aenable%3A%29).

## 4. macOS System Integration

### 4.1. Receiving events

For the normal user process used `CGEventTapCreate` / `CGEvent.tapCreate` level `.cgSessionEventTap` Not root-only HID tap. For 0.1, a surveillance mode sufficient to recognize the Double Shift gesture is first used if the PoC confirms this. The active filter is considered only when necessary. Regular input, including space and Shift, is completed without waiting or changing.

Observable types: `keyDown`, `keyUp`, `flagsChanged`Click events to determine the change in the input area, disabling event tap. Mouse events are only needed to disable context. No click history or coordinates are stored outside the current operation.

Normalized event:

```swift
struct KeyStroke: Sendable {
    let keyCode: UInt16
    let modifiers: KeyModifiers
    let keyboardType: UInt32
    let isRepeat: Bool
    let timestamp: UInt64
}
```

In addition to these values, the adapter extracts the observed Unicode event string, current source identifier, and context generation. Physical clicks are needed only during the current token. Synthetic app events are provided with a session-unique technical marker and are recognized to prevent recursion. The marker is only used locally to distinguish the source of an event. [Apple: Core Graphics event tap](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29?language=objc).

### 4.2. Permits and protected input

`PermissionService` Verifies Accessibility and access to observation/sending events through the mechanisms of the selected SDK. The application requests exactly the permissions that are used. The first run opens the necessary settings sections and explains the reason for the request.

When access is denied or revoked, blocked/protected input and context observability is lost, the service ceases to form a buffer and send conversions. In protected AX fields, the operation is prohibited. Open AX attributes are not readable in such fields. An additional state check of Secure Event Input must be experimentally verified with the SDK; if an event is unavailable, the architecture proceeds from a processing stop. Status can be displayed by available signs without assuming the exact reason for the blocking.

The system does not require root access, system extension or virtual keyboard.

### 4.3. Sources of key input and translation

The main rule is that the layout is determined by the system identifier of the source of macOS input, and the language is the model label. `LayoutService` receives an active source, a list of user-selected sources and their Unicode keyboard-layout data. Used for switching `TISSelectInputSource`The result is verified by reading the actual source selected and notifications of change.

`KeyboardTranslator` exploit `UCKeyTranslate` To convert physical codes from Shift, Caps Lock, Option and keyboard type. Each candidate layout has its own state of dead keys. Unicode is brought to the NFC for analysis, but the text intended for insertion retains correct spelling and register.

The entry event must match what actually hit the field. If the reconstruction of the original layout and the observed Unicode string are incompatible, an automatic replacement is not performed. This is important for composite input, system substitutions and special editors. Properties of sources without available Unicode layout data, IME and randomly changing layouts in 1.0 are not automatically processed.

`UCKeyTranslate` It is documented by Apple as a mechanism for displaying virtual keycode + modifiers in Unicode with a dead key state. [Apple's Handbook](https://developer.apple.com/documentation/coreservices/1390584-uckeytranslate).

### 4.4. Context definition

`ContextMonitor` Stores the identifier of the application, active window and focused item where it is available. Bundle identifier is used for exceptions. In the absence of a stable field identifier, only processing in pre-verified types of editors with known context is allowed.

Context generation increases when an application/window/field changes, clicks, cursor moves, manual source changes, text insertion, selection changes, protected mode appears, or loss of access. A belated decision with the previous generation is discarded.

The AX adapter receives only the necessary attributes and a limited text range of the current token, if the editor supports such operations. Automatic collection of the contents of open documents is not used. [AXUIElementCopyAttributeValue](https://developer.apple.com/documentation/applicationservices/1462085-axuielementcopyattributevalue).

## 5. Recognition algorithm EN, RU, UK, CS

### 5.1. Setting the task

For each word, it is necessary to determine not only the language, but also the intention of the user to switch to a specific source. There are cases when the correct word of one language is entered in another source with matching characters. Automatics should not treat the difference between a particular language and an active source as an error automatically.

Let's go `K` a sequence of physical keys, `s0` - the initial layout, `S` - configured sources. For everyone `s ∈ S` reconstruction is being carried out `text(s, K)`. The need to replace the source text is then assessed `text(s0, K)`.

| Reference layout | Possible targets |
|---|---|
| EN | RU, UK, CS |
| RU | EN, UK, CS |
| UK | EN, RU, CS |
| CS | EN, RU, UK |

All 12 combinations are built by one universal algorithm. There is no need to create 12 separate matching dictionaries or pairwise classifiers. The CZ QWERTY/QWERTZ and the Russian keyboard differ in the system ID of the source; the language designations use CS (CS)`cs` in the model.

### 5.2. conveyor

```mermaid
flowchart TD
  A[Current token and physical keys] --> B{Context valid and correction enabled?}
  B -- No --> X[Keep original input]
  B -- Yes --> C[Original and alternate layout candidates]
  C --> D[Unicode NFC, check modifiers, alphabet and boundaries]
  D --> E[Word frequency EN RU UK CS]
  D --> F[Character n-grams]
  D --> G[Exceptions and structural features]
  E --> H[Score candidates]
  F --> H
  G --> H
  H --> I{Clear winner above threshold?}
  I -- No --> X
  I -- Yes --> J{Change text or input source?}
  J -- No --> X
  J -- Yes --> K[Plan correction]
  K --> L[Revalidate and apply]
```

### 5.3. Tokenization

The buffer stores a maximum of 64 physical keys and two recent tokens of the current field in one entry session. Limits are the starting parameters and can be reduced after testing. Each token stores a sequence of taps, visible text, source, state of borders, context ID and revision.

The word consists of letters, permissible internal apostrophes and hyphens. Czech diacritics and Ukrainian variants of the apostrophe are counted as part of the language form. Numbers, URLs, e-mails, paths, code identifiers, and long inaccessible sequences are handled conservatively, without automatic replacement. Short words of 1-2 letters are omitted. For the first release, the boundary of decision-making is the space and verified word ending signs.

Important case: the sign in the source can be a letter in the candidate, for example, Czech letters on the digital series or Ukrainian characters. The tokenizer takes into account not only the visible symbol, but also the class of the physical key in all configured sources. Fully digital value is retained. Mixed options that require a complex ambiguous boundary first complete the token only by space and a verified separator. Later, they are covered with separate scenarios; in case of doubt, the word remains uncorrected.

Backspace corrects the buffer only if the expected deletion of the observed character is known. Complex deletion, autorepeat with divergence, paste, undo editor, cursor navigation, highlighting and unknown composed-input disable the buffer. Incomplete dead-key sequences do not become correction targets.

### 5.4. Candidate generator

For each customized layout:

1. Get its exact system Unicode layout.
2. Reproduce `K` In the initial order, keeping the dead keys state separate for each candidate.
3. Check the completeness of the composition. Miss an unsupported or incomplete result.
4. Set aside a convertible token and preserve the natural ledger.
5. Form `Candidate(text, language, sourceID, features)`.

with the same text, for example `test` Introduced in English or Czech layout, the hypotheses are combined by text. If the source gives the same correct result, the automation saves it - the language indicator does not become a reason to change the keyboard. If two alternative sources produce the same alt text but cannot be reliably distinguished, the application also refrains from automatically selecting the source. The manual command shows the available options.

### 5.5. Language data

The initial set is four frequency dictionaries and four models of symbolic n-grams (n from 2 to 4, with the possibility of backoff to unigrams). The Frequency Dictionary contains a normalized word and an approximate probability/Zipf frequency. For languages with rich word change, vocabulary is supplemented by n-grams. Basic spelling rules are used in moderation because borrowings, names and mixed text are permissible.

Recommended source for the first experiment `wordfreq` The project supports English, Russian, Ukrainian and Czech, provides frequency data and exported word lists. Its code is Apache-2.0, and the data has separate conditions including CC BY-SA 4.0 according to NOTICE. The baseline data reflect usage up to about 2021 and their relevance needs to be assessed. Model build should record the specific version, source, license and attribution of each resource. [wordfreq README](https://github.com/rspeer/wordfreq/blob/master/README.md), [language-support](https://github.com/rspeer/wordfreq/blob/master/CHANGELOG.md), [terms](https://github.com/rspeer/wordfreq/blob/master/NOTICE.md).

It is recommended to use Python only in the preparation of resources. Early PoCs generate up to 100,000 words per language, if the source provides that amount; the exact number and size of the model are selected according to quality, speed and license. N-grams are calculated from these words with frequency weights and word boundaries. Hunspell dictionaries can be considered for additional word forms, but their inclusion requires a separate license and quality check for each language. [LibreOffice dictionaries](https://github.com/LibreOffice/dictionaries).

In step 0.2, the working data is UTF-8/JSON or a simple TSV loaded into regular Swift dictionaries. The manifesto reflects data versions, format, language and attribution. The Python builder is created as needed and only for reproducible model preparation. Binary mmap index and separate verification of SHA-256 resources within the signed application are implemented only when proven necessary. For derivative resources `wordfreq` baseline conditions must be verified and adhered to, including the Robyn Speer attribution and applicable CC BY-SA 4.0 requirements; the application code is licensed separately. [wordfreq NOTICE](https://github.com/rspeer/wordfreq/blob/master/NOTICE.md).

### 5.6. Symbolic model

For every language `l` Frequency estimates of letter sequences are calculated taking into account boundaries `^` and `$`. The probability of the n-gram is calculated conditionally from the preceding symbols. In unknown sequence, smoothing or transition to less n is used. The estimation of the word is normalized by the number of characters, which reduces the distortion when comparing different lengths.

Simplified form:

```text
N_l(w) = (1 / length(w)) × Σ log P_l(char_i | previous characters)
```

Next `N_l` is translated into a comparable range according to the statistics of the calibration set of the corresponding language. This is essential for comparing Russian, Ukrainian and Czech, which have different alphabets, available dictionaries and morphology. An n-gram does not prove the existence of a word.

### 5.7. Combined evaluation

The working hypothesis for the first classifier:

```text
Score(w, l, s) =
    a × LexicalFrequency_l(w)
  + b × NormalizedNGramLikelihood_l(w)
  + c × ScriptCompatibility_l(w)
  + d × ContextPrior_l
  - e × StructuralPenalty(w)
  - f × SwitchingCost(s, s0)
```

| Component | Meaning |
|---|---|
| `LexicalFrequency` | Frequency of the word found. For an unknown word, the agreed lower value is used. |
| `NormalizedNGramLikelihood` | How much combinations of letters are characteristic of the language. |
| `ScriptCompatibility` | Compatibility with writing and character letters; moderate assessment, taking into account foreign names. |
| `ContextPrior` | Weak preference for the language of the last two confidently recognized tokens of the same field. |
| `StructuralPenalty` | Signs of machine string, mixed alphabets, inappropriate punctuation. |
| `SwitchingCost` | A small advantage of keeping the current source at close estimates. |

For 0.2, the initial signs are normalized by a simple fixed conversion, weights and thresholds are set manually and selected on a separate set. First, vocabulary matching and frequency scores are checked, then n-grams are connected if necessary. Logistic regression is considered only after comparing the quality of simple rules. The candidate in each group is evaluated against the actually reconstructed text.

It is important to assess the credibility of the source text not only in the language of the current source, but in all four languages. This allows you to save the English word entered by a Czech source, if the visible result is already correct. The target version requires high compatibility with the language of its source. Interlingual words with the same text give grounds for abstinence in a situation where the choice of source is ambiguous.

### 5.8. Decision-making policy

The input group is one initial variant and 0-3 alternatives. After checking for exceptions:

- `baseline` Maximum language evaluation of the source text; with an exact user exclusion, the solution is immediately equal `keep`.
- `best` The best valid alternative hypothesis.
- `runnerUp` The following alternative hypothesis with a different target source/text.
- `marginOriginal = best.score - baseline`.
- `marginAlternative = best.score - runnerUp.score`.

Automatic conversion is allowed if absolute confidence in the best candidate is sufficient `marginOriginal` and `marginAlternative` There is no conflict with the rules, and the executor can safely apply the change. In the absence of `runnerUp` The alternatives separation test applies only to existing competitors. If two sources have the same text and equal ratings, the choice is postponed.

Initial hyperparameters for experiments:

| Parameter | Start-up policy |
|---|---|
| Minimum length of automatic word | 3 letters |
| Words 3-4 letters | Only a high-frequency/dictionary candidate with an elevated threshold and a large margin |
| Words from 5 letters | Dictionary plus n-grams; unknown candidate requires significantly stronger language base |
| Weak context | Do not initiate a change of source by yourself |
| RU UK and EN  ⁇  CS | Increased threshold relative to interalphabetic directions |
| End of word | In stable initial implementation disabled; late stage experiment |
| Protection after manual undo | Up to the next correct boundary or field change |

The initial thresholds are fixed speed and are selected on the test case. A probabilistic classifier can be investigated later if simple scoring is insufficient.

### 5.9. Complicated Cases of the Four Languages

| Group | Example | Processing |
|---|---|---|
| EN ↔ RU | `ghbdtn` → `привет` standard-paired | Strong vocabulary and symbol signal. |
| EN ↔ UK | `ghbdsn` → `привіт` for the relevant Ukrainian source | Comparison of RU and UK candidates, characteristic `і` reinforces the UK hypothesis. |
| RU ↔ UK | `мова`, `мама`, `так` | The number of words coincides; with an equal assessment, maintain the initial state. |
| RU ↔ UK | `ї`, `є`, `і`, `ґ` either `ы`, `э`, `ъ`, `ё` | Signs of the language with an acceptable form and the actual display of keys. |
| EN ↔ CS | `test` | General Latin text. It doesn't require a switch by itself. |
| EN ↔ CS | Czech `č`, `ř`, `ě`, `ů` | Strong CS evidence if the candidate forms a plausible word. |
| CS QWERTY ↔ QWERTZ | Different physical Y/Z | Use a real system source, check the tables. |
| CS composite input | Dead key + letter | Support the composition state; do not correct the incomplete input word. |
| Code and URL | `user_id`, links, paths, mixed tokens | Miss the automatic replacement. |
| Names and abbreviations | `API`, `ČVUT` | Increased threshold, exclusion or manual correction. |
| Changing the language in the middle of a phrase | `Ahoj, как дела?` | Each token is valued independently, the context is a weak signal. |

Examples of correspondences depend on the selected version of the keyboard. When implemented, they are confirmed by integration golden fixtures obtained from the system converter. They are not the results of a test on original products.

### 5.10. The pseudo-decision

```text
onObservedKey(event):  // coordinator outside the event tap callback
    if event.isSyntheticOrigin: return passThrough
    context = currentContext()
    if !context.allowsInputProcessing: resetBuffer(); return passThrough
    command = gestureRecognizer.consume(event)
    if command exists: return handle(command)
    updateBuffer(event, context)
    if event.invalidatesContext: resetToken(); return passThrough
    if !automaticEnabled or !event.isReliableWordBoundary: return passThrough

    snapshot = captureTokenAndContext()
    if isExcluded(snapshot) or isProtectedStructure(snapshot): return passThrough
    candidates = generator.reconstruct(snapshot.keys, enabledSources)
    if originalTextDoesNotMatchObserved(snapshot, candidates): return passThrough
    decision = engine.rankAndDecide(candidates, snapshot, previousContext)
    if decision == keep: return passThrough
    if !executor.canApply(decision, snapshot): return passThrough
    scheduleCorrectionAfterNormalBoundary(decision, snapshot, boundaryEvent)
    return passThrough
```

In future recognition within a word, it is possible to reuse the calculated estimates without changing the basic model. Intraversal intervention will be included only after verification, since it requires distinguishing prefixes correct for several languages from final words.

## 6. Mechanism for correct text modification

### 6.1. Problem

Since NikSwitcher works between the user and the external application, the physical execution of the operation can be interrupted by a window change, system restriction, fast next input or feature of the editor. A simple sequence of “remove N characters → paste” without checking the context can damage someone else’s text.

### 6.2. Transaction of correction

```text
CorrectionPlan
  contextID, contextRevision, tokenRevision
  originalText, replacementText
  originalSourceID, targetSourceID
  originalRange / expected cursor anchor
  boundaryEvent (optional)
  mode: auto | manual | undo
```

Before execution, permissions, generational relevance, initial layout, focus and confirmed cursor position are checked. For 0.1, the manual conversion is started after the user enters a word; the word boundary, if it is already typed, is counted separately.

The main performer for verification is synthetic Backspace, followed by Unicode input via Core Graphics. AX is used to check the active field, range, protected input and result where the editor provides reliable data. For a simple manual replacement in 0.1, the exact token and cursor position are known. The space, case, length, focus, auto-complement and the absence of new events are checked. In address bars and other fields with unpredictable Backspace, automatic operations are allowed only after a separate test. AX range replacement remains an alternative strategy for proven field types when key emulation does not work. Clipboard operations are not part of the basic approach.

In step 0.2, the original separator must pass normally into the editor. Next, the fix plan removes the confirmed token along with the already delivered separator and inserts the fix with the same separator. Execution is started only in case of proven relevance and the expected order of events. When the next user event arrives before a valid replacement, the decision is discarded. Callback event tap does not wait 30ms and does not absorb space for the sake of subsequent delivery. Any more complex buffering is considered separately based on the PoC results.

After replacement, the executor checks the result in an accessible reliable way and switches the selected system source. In case of partial failure, the reverse operation is permissible only in the current context and confirmed text. If the condition is unknown, the synthetic events stop and the user is informed of the error. The utility does not imply universal atomicity of external editors.

### 6.3. Prototyping of execution

First prototype 0.1 checks manual conversion `ghbdtn` → `привет` and reverse direction on Double Shift without model. Mandatory environments are TextEdit, Chrome (input and textarea), Google Docs and Telegram. For each, the supported strategy, replacement result, cursor, space, undo, behavior during rapid input and change of focus are recorded. Separately checked the field with auto-addition, protected entry and refusal of permissions. [Prototype plan 0.1](PROTOTYPE_0.1.md).

In step 0.2, the execution time after natural boundary passage is compared. Proof of the order of events and safe failure when changing context are required. In callback there are no blocking AX calls, waiting for timers, input-output or response of another queue.

### 6.4. Undo

`UndoRecord` It contains only one successfully completed operation, before and after text, context, sources, and confirmed range. The manual team checks that the recording relates to the current editing. After undo, a temporary exemption is applied to prevent a new cycle. When you move to another text or to another field, the record is deleted. If the user has started typing additional text, the possibility of undo is retained only as long as it is possible to reliably refer to the original range. For the first implementation, a safe limitation is canceling immediately after correction with a known separator.

## 7. Shortcuts and condition management

### 7.1. Shift gestures

It works independently of the language classifier. He distinguishes `idle`, `shiftDown`, `waitingSecondTap`, `secondShiftDown` and `cancelledGesture`. Pressing other keys with Shift, holding over timeout, auto-repeat, changing focus or system combination invalidate the candidate gesture. Modifier events for normal input go into the system.

The pre-window is 250 ms after the release of the first Shift. If a second self-pressing is recognized within the window, a manual conversion or undo is performed. Exhaustion of the window simply resets the temporary state of the recognizer. A single Shift is always transmitted to the system without delay and does not change the source. Other keys and standard combinations are also not delayed. A single gesture can only perform one operation. For 1.0, a reassignment of the correction/undo combination is provided.

### 7.2. Status of the application

| Status | Automation | Manual conversion |
|---|---|---|
| `starting` | No | No |
| `ready` | Yes | Yes |
| `pausedByUser` | No | Yes, in a permitted field |
| `excludedApp` | No | No processing of text |
| `unsupportedLayout` | No | No processing of text |
| `permissionMissing` | No | No processing of text |
| `secureInput` | No | No processing of text |
| `applyingCorrection` | Temporarily depressed | Next team after completion |
| `degraded` | No in an inaccessible context | Only verified safe teams |

Components receive state from a single source, including an indicator and menu. The global pause is maintained when the application is changed. The status of the system source can be observed and displayed separately from the word buffer if the required API is available.

### 7.3. Manual selection from four sources

If a manual correction has an unambiguous candidate, it is applied immediately. For several candidates, a compact non-activating `NSPanel` with a candidate language and string where the user can press 1-3 or Esc. The panel should not activate another text field and destroy the context. Candidate photos are stored only until the panel is selected/closed. The focus has changed - the plan is dropped.

## 8. Configuration, resources and data

| Object | Fields and politics |
|---|---|
| `AppSettings` | schemaVersion, autoEnabled, enabledSourceIDs, sourceOrder, hotkey, launchAtLogin |
| `ApplicationException` | bundleID, displayName - locally |
| `WordException` | NormalizedWord, sourceID – only explicit user records |
| `LanguageSpec` | languageCode, bundledModelVersion, supportedSourceIDs |
| `Candidate` | text, sourceID, language, features, scores – memory of the current operation |
| `TypingContext` | contextID, revision, currentSourceID, focusedElementReference |
| `TokenSnapshot` | physicalKeys, visibleString, sourceID, contextRevision |
| `CorrectionPlan/UndoRecord` | original/result, ranges, sources, revision – memory before invalidation |

Simple settings are saved in UserDefaults. Exceptions are the versioned Codable JSON, writing through atomic file substitution in the Application Support directory. The migration of the scheme must be determined prior to updates. If the configuration is damaged, the application reports the need for resave and loads with a safe state of automation.

Language models are delivered as immutable application resources. The manifest and the supported version of the format are verified when downloaded; a separate runtime hash of resources is not required for the first release. The model failure causes automatic recognition to be disabled, while the available verified manual system commands can continue to work.

## 9. Distribution metrics and offline operation

All versions from 0.1 to 1.0 work without application network calls. There is no telemetry client, server endpoint, installation identifiers, external analytics SDKs, and network dependency recognition. Language resources are supplied with an application. Updates are downloaded manually by the user through public releases.

The owner of the project receives a rough estimate of interest on public counters downloading artifacts GitHub Releases. These numbers do not identify unique installations or active users. [GitHub Releases API](https://docs.github.com/en/rest/releases/releases).

Privacy checks include no network requests, no input text in diagnostics and settings files, resetting operational context and correct response to Secure Input. A separate solution would be needed for any future telemetry. Prior to the public release, the actual implementation and applicable EU requirements are checked.

## 10. Quality check of the language model

### 10.1. corps

Independent correct text sets for all four languages, short phrases, mixed correspondence, terms and names are needed. The hulls are selected with documented origin and permission for the method of distribution used. Training, calibration and test kits are divided by source/document or stable hash. Simply breaking down random individual repeating words is unacceptable because of leaked grades.

1. **Traditional input.** Correct physical sequence for source language, expected operation `keep`.
2. **Artificial layout error.** Generate physical keys for the target text, then get erroneous visible text in each of the other three sources. The goal is to restore the source code and the corresponding source ID. Records without unambiguous physical display are marked as unrepresentable for this test.
3. **Mixed phrases.** Alternate EN/RU/UK/CS, including natural common words, borrowings, abbreviations, number sequences.
4. **Non-standard tokens.** URL, e-mail, code, passwords/test secrets, articles, diacriticism and unfinished words.
5. **Regression.** A short versioned set of manually verified examples for all 12 destinations, identical candidates, Shift, Caps Lock, apostrophes and CS variants.

No enclosure is built from a hidden accumulation of user input. In the future, voluntary provision of examples through a repository will require separate explicit consent and data cleanup.

### 10.2. Metrics and target criteria

| Metrica | Formula/criteria | Proposed RC objective |
|---|---|---|
| Precision of Automatic Corrections | Correct Transformations / All Automatic Transformations | ≥ 99% on an independent test case |
| False positives | Unnecessary conversions/correct tokens | ≤ 0.1% on the correct input housing |
| Recall | Corrected errors / all correctable unambiguous errors | ≥ 85% for severe interalphabetic cases, measured separately for each pair |
| Close languages | individual RU ⁇ UK, EN ⁇ CS, including general words | Publish actual coverage and failures; precision prioritizes completeness |
| Correctness of the target source | Proportion of corrections to expected source ID | ≥ 99% among corrected single-digit cases |
| Preservation of text | Lost or affected characters outside the range | 0 in the integration regression set |
| Delay in evaluation | p95 from obtaining a sufficient token before the decision | ≤ 5 ms on the minimum target Apple M1, heated model |
| Delay in correction | p95 from confirmation of candidate to completion of safe operation | ≤ 50 ms in simple supported editors |
| Load in idleness | Average in 5 minutes without input | Practically zero; suggested reference < 0.5% CPU |
| Memory | RSS applications with four downloaded models | Measure; initial budget ≤ 100MB |

The objectives are project guidelines, the results have not yet been measured. The estimate should include confidence intervals or sample size, the number of corrections and the error matrix for 12 directional pairs. If accuracy is not achieved, thresholds are raised and data are adjusted; the deterioration of completeness is published in the report. Particularly important is the actual proportion of abstinences for the same type of Cyrillic and Latin languages.

### 10.3. Method of weight and threshold selection

1. Form candidates by system layout fixtures in an offline tool.
2. Extract vocabulary frequency, symbolic evaluations, contextual and structural features.
3. Evaluate the basic models separately: only the dictionary, only n-grams, combined classifier.
4. On the calibration part, select fixed weights and absolute/relative thresholds in languages and length.
5. On a closed test set, measure the final quality once. If you need to adjust, the old holdout is saved as a regression, a new independent check is created.
6. Export parameters, metrics report, data version and reproducible manifest to the repository.
7. Repeat the measurement of time and memory in the native Swift core, compare solutions on Golden fixtures with Python/reference calculations.

## 11. Application testing

### Unit testing

- Comparison of physical pressing and Unicode display, all 12 directions and variants of Czech QWERTY/QWERTZ.
- Normalization of Unicode, Ukrainian apostrophe and Czech combining marks.
- Tokenization, deletion, spaces, navigation, reset when changing the source.
- Ranking of four candidates, same lines, conflicting rules and boundary thresholds.
- Manual/automatic operation policy, pause, exceptions.
- Double Shift Recognition, Normal Shift without Conversion, Caps Lock, Auto Repeat, Timeouts for Fake Watches.
- Failure of storage and migration, atomic settings, lack of text in the diagnosis.
- Autonomy: The absence of a network client and application network requests.

### Integration testing of macOS

| Area | Checks |
|---|---|
| Editors | TextEdit, Chrome, Google Docs, Telegram, Notes, browser input/textarea/contenteditable, Electron and affordable office editor |
| OS compatibility | Minimum macOS 15.x on Apple M1, working 26.x and up-to-date 27.x on Apple Silicon |
| Set | RU/UK/EN/CS, mixed phrases, Czech composite keys, several physical keyboards |
| Boundaries | Space, punctuation, Enter/Tab, clicks, highlights, arrows and paste |
| Concurrency | Fast typing, switching windows during an edit, unexpected synthetic events |
| Permits | Failure, recall, Secure Input, screen lock, unavailable AX field |
| Exceptions | IDE, Terminal, active and excluded window, return to normal processing |
| Stability | Long typing session, event tap disabling, sleep and system wake-up |
| Deployment | Launch of the signed distribution, Gatekeeper, login element, update without loss of settings |
| Privacy | Verification of Application Support files, diagnostic messages and lack of application network traffic |

Integration tests that require system resolutions and real external windows are performed on a dedicated Mac. Unit tests and event simulations should be available in CI without a custom desktop.

## 12. Implementation plan and checkpoints

The first tangible result is the manual conversion EN  ⁇  RU. Before it is checked, there is no estimate of the timing of version 1.0. The preliminary horizon for the first iteration is about a week after Xcode is prepared. Detailed scenario in [PROTOTYPE_0.1.md](PROTOTYPE_0.1.md). The plan for the next iteration, taking into account the confirmed implementation of manual replacement and undo, is given in the following section: [PROTOTYPE_0.2.md](PROTOTYPE_0.2.md).

| Version | Result | Condition of transition |
|---|---|---|
| 0.1 - Prototype | Build arm64, stable bundle ID/signature, menu, macOS events, manual fix EN  ⁇  RU and cancel by Double Shift | TextEdit, Chrome, Google Docs, Telegram tests; successful replacement security assessment |
| 0.2 | Simple EN/RU frequency dictionaries, fixed rules and thresholds, self-correction after a normal boundary | Quality and stability measured, initial input in case of doubt is maintained |
| 0.3 | Ukrainian source, RU/UK models and rules of ambiguity | New directions and common Cyrillic tokens tested |
| 0.4 | Czech source, EN/CS, QWERTY/QWERTZ and composite keys | Checked all 12 directions, the structure of the physical transformation |
| 0.5 | Pause, exceptions, language selection, auto-start, minimum settings, improved accuracy | Stable beta, data and models documented |
| 1.0 | Full QA, Autonomy, Licenses, signed and notarized release | PRODUCT_SPEC criteria passed and compatibility matrix published |

### 12.1. First sprint (0.1)

| Responsibility | Ending criterion |
|---|---|
| Preparation of Xcode | Selected and tested version of the tools, native Debug build with a minimum goal macOS 15. |
| Signature and permissions | Persistent bundle ID and stable signature, verified issuance and revocation of accesses on the rebuild. |
| Menu bar skeleton | Without Dock, the current source and access status indicator is output. |
| Event tap | Callback observes unsecured input, recognizes Double Shift and does not delay normal events. |
| Layout service | System identifiers EN and RU were obtained, both directions of physical conversion were confirmed. |
| Correction PoC | Manual correction and immediate undo with text and source restoration, Backspace + Unicode method. |
| PoC report | Results of TextEdit, Chrome, Google Docs, Telegram, quick window change, regular Shift, input restrictions. |

## 13. Major technical uncertainties

| Question | Decision / verification in the phase |
|---|---|
| Real resolutions and behavior of event tap on macOS 15/26/27 | Check M1 on the selected SDK and target versions of the OS. |
| Backspace and Unicode may behave differently in separate editors | Check field types; AX for context, range replacement is a verifiable alternative. |
| The choice of RU/UK or EN/CS is ambiguous in short words | Control of the difference in assessments, the rule of abstinence, manual selection. |
| Composite keys in the Czech layout | Dead key status, Swift ⁇ macOS Unicode check, fixtures. |
| Double Shift may conflict with custom combinations | Check gesture and conventional modifier, reassignment to 1.0. |
| Overheads of a large model | Start with the Swift dictionary, evaluate optimization after measurements. |
| Licenses and Origin of Frequency Data | Verify a specific version and individual licenses before data is included. |
| GitHub does not reflect an active audience | Use only as an indicator of downloads. |
| Timely recognition within a word | Optional experiment after a reliable solution at the word boundary. |

## 14. References

1. [Apple CGEvent](https://developer.apple.com/documentation/coregraphics/cgevent) Keyboard events and Quartz interfaces.
2. [Apple CGEventTapCreate](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29?language=objc) Selection of event tap level and active/passive character.
3. [Apple CGEventTapEnable](https://developer.apple.com/documentation/coregraphics/cgevent/tapenable%28tap%3Aenable%3A%29) - reactivation after shutdown.
4. [Apple UCKeyTranslate](https://developer.apple.com/documentation/coreservices/1390584-uckeytranslate) Translation of keys and the state of the composition.
5. [Apple Accessibility](https://developer.apple.com/documentation/applicationservices/axuielement_h) Inspection and management of accessibility attributes.
6. [Apple AXIsProcessTrustedWithOptions](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) Request accessibility permission.
7. [Apple MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) The native interface of the menu line.
8. [Apple SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice) Registration of the launch at the entrance.
9. [Apple NLLanguageRecognizer](https://developer.apple.com/documentation/naturallanguage/nllanguagerecognizer) A classifier for comparative evaluation.
10. [Apple Notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) Signature and notarization of the application.
11. [wordfreq README](https://github.com/rspeer/wordfreq/blob/master/README.md) - description of frequencies and body.
12. [wordfreq CHANGELOG](https://github.com/rspeer/wordfreq/blob/master/CHANGELOG.md) A history of language support.
13. [wordfreq LICENSE](https://github.com/rspeer/wordfreq/blob/master/LICENSE.txt) and [NOTICE](https://github.com/rspeer/wordfreq/blob/master/NOTICE.md) Separate licenses of program code and data.
14. [LibreOffice dictionaries](https://github.com/LibreOffice/dictionaries) Potential additional language dictionaries.

15. [Apple Code Signing Requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements) Stable identity of builds and permissions.
16. [Apple Developer enrollment](https://developer.apple.com/help/account/membership/program-enrollment) Conditions of participation and annual cost.
17. [Apple, release of macOS 27](https://www.apple.com/newsroom/2026/09/major-updates-for-apples-software-platforms-are-now-available/) Updating the system matrix.
18. [GitHub Releases API](https://docs.github.com/en/rest/releases/releases) - release file download counters.
