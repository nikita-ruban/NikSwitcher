# NikSwitcher 1.0

> Historical design document. See the [README](README.md) for implemented features and current limitations.

## Product specification · revision 0.2

**Target platform** — macOS on Apple Silicon (arm64)

The [comparative study](RESEARCH.md) and user requirements informed this proposal.

## 1. Product overview

NikSwitcher is a free, open-source menu bar utility. It detects words typed with the wrong keyboard layout, reconstructs the intended text from physical keys and switches the input source for subsequent typing. The target languages are English, Russian, Ukrainian and Czech. Detection runs locally on the Mac.

The application works in the background, is controlled through the macOS menu bar and performs text recognition locally. It is designed for everyday multilingual correspondence, writing documents, searching and working with text in various applications.

### Problem

The user has to manually track the active layout, interrupt the thought when erroneously entered and re-type words. Existing utilities are either becoming obsolete, using a subscription model, or focusing primarily on two languages. An additional problem is the lack of sufficient control over external network connections and data processing.

### Product value

- Four languages in one automatic switch.
- Quickly correct the text directly in the active application.
- A small native application with simple settings.
- Free use of basic functions without subscription and registration.
- Open source application code and recognition rules.
- Local processing of all keyboard events and language data.

## 2. Purpose of Version 1.0 and Development Plan

Release a reliable automatic layout switch for Apple Silicon, which allows you to print in four languages during a normal working day and correct layout errors with minimal user involvement.

The main user scenario is that a person starts typing a word, the application notices an erroneous input source, restores the intended text, switches the system layout, and the user continues to type. With ambiguous recognition, it can manually specify the correct layout or cancel the last fix.

### Development phases

| Version | Purpose |
|---|---|
| 0.1 - Prototype | Manual conversion EN  ⁇  RU, undo, system integration check and minimum menu. |
| 0.2 | Automatic fix EN  ⁇  RU after testing the prototype. |
| 0.3 | Addition of the Ukrainian language. |
| 0.4 | Addition of the Czech language. |
| 0.5 | Settings, exclusions and improved accuracy. |
| 1.0 | Stable public release for four languages. |

The first phase is described in detail in [NikSwitcher 0.1](PROTOTYPE_0.1.md)next, in the [NikSwitcher 0.2 Automatic Correction Plan](PROTOTYPE_0.2.md). All of the features described below are within target 1.0, unless another step is explicitly specified.

## 3. Target users


- Users who regularly correspond in several languages.
- Russian-speaking and Ukrainian-speaking users living and working in the Czech Republic and other European countries.
- Students, professionals, developers and remote employees switching between languages throughout the day.
- Users who care about open source, autonomy and minimal data collection.

## 4. Features of NikSwitcher 1.0

| ID | Function | Appointment | Priority |
|---|---|---|---|
| NS-01 | Automatic correction of the layout | Identify the wrong source of input and correct the typed word. | I'm sure |
| NS-02 | Support for four languages | English, Russian, Ukrainian, Czech. | I'm sure |
| NS-03 | Manual correction of the word | Convert the current or last word to the user's command. | I'm sure |
| NS-04 | Undo of the correction | Restore text and previous layout after recognition error. | I'm sure |
| NS-05 | Manual language switching | Quickly go to the desired system source with a regular combination of macOS. | I'm sure |
| NS-06 | A pause in automatic mode | Suspend or resume automatic corrections. | I'm sure |
| NS-07 | Exceptions to applications | Disable interference in individual applications. | I'm sure |
| NS-08 | Exceptions to words | Remember a deliberately entered writing that is mistakenly transformed. | I'm sure |
| NS-09 | Indication and management | The macOS menu line with the current layout and state of automation. | I'm sure |
| NS-10 | Auto-start | Run the utility when the user enters the system for setting. | I'm sure |
| NS-11 | Working with macOS permissions | Obtaining the necessary permits, diagnosing input restrictions. | I'm sure |
| NS-12 | Autonomy | Full operation without network applications. The number of downloads is estimated according to the release site. | I'm sure |

## 5. Technical description of functions

### NS-01. Automatic correction of the layout

NikSwitcher tracks available keyboard events and forms a limited context for the current word. It determines in which system layout characters are entered, constructs alternative versions for allowed languages and tests their plausibility using local language models.

If one option significantly exceeds the rest in confidence, the application:

1. Checks that the active application and the input field remain the same.
2. Corrects the erroneously entered fragment with saving spaces, case and adjacent text.
3. Switches the system input source to the selected layout.
4. Stores short-term information about the operation for undo.

The first automatic mode (0.2) evaluates a word after a space or a validated separator arrives in the editor. The gap and other separators are preserved as a result. Recognition within a word is considered after measuring the quality and stability of basic processing.

If there is a matching or insufficient confidence between candidates, the application retains the original input. The priority of the first version is stability of keyboard input and minimization of false corrections.

### NS-02. Language and layout support

| Language | Code | Basic system layout |
|---|---|---|
| English | EN | U.S. / QWERTY |
| Russian | RU | Russian JCUKEN, selected system version |
| Ukrainian | UK | Ukrainian system layout |
| Czech | CS | Czech QWERTZ, with support for the selected Czech version of QWERTY with the correct display of keys |

When configuring, the user selects from two to four input sources installed in macOS. The rest of the sources retain normal systemic behavior. If necessary, the application indicates the missing system layout.

Language support includes its own local model of words, combinations of letters and alphabet, as well as accurate conversion of the physical sequence of keys taking into account layout options, modifiers, case and punctuation.

For four languages, you need to check all twelve directional combinations of source and target source. For example, EN → UK, CS → RU, RU → CS and in reverse directions.

#### Features of recognition

- RU and UK use similar Cyrillic alphabets. Some of the words are exactly the same in writing.
- EN and CS use the Latin alphabet. Czech diacritics, the order of Y/Z keys and the input through composite keys require precise matching to the source.
- Word language and active keyboard layout may differ. A word can be entered correctly even in a formally different source.
- Names, abbreviations, numbers and short words are often not enough to make a confident conclusion.
- For ambiguous cases, you can consider the limited context of the previous word in the current field, keeping the source code at low confidence.

Example: `привіт` It contains a characteristic Ukrainian letter `і` and `dobrý den` Signs of the Czech text. Word `test` It is acceptable in both English and Czech, so it does not provide sufficient grounds for automatic language change.

A set of language models and tables of input sources are part of the application version. Model formats and compatibility of dictionary licenses will be determined in the design of the implementation.

### NS-03. Manual correction of the word

The user calls a command from the keyboard when the application missed an error or intentionally saved ambiguous input.

In 0.1, the conversion is performed to the other of two configured layouts on an explicit user command. In subsequent versions, if a reliable alternative is found, it is applied. If there are several options, the system provides a compact choice with a language designation and a converted word. The user selects the target layout, after which the word is replaced and the source switched. The choice of language is valid for the current operation.

The approach maintains the speed of the usual manual conversion in four languages and gives the user control over ambiguous options.

### NS-04. Undo of the correction

After automatic or manual conversion, the last operation can be canceled with one key combination. Undo restores the original word and the previous input source if the current editing context allows the operation to be applied safely.

NikSwitcher only keeps a record of the last operation: the original fragment, the result, the source and target sources, the context identifier, and the status of success. The record is stored in RAM and reset when the context changes or the application ends.

After undo, the application temporarily eliminates repeated automatic correction of the same fragment to avoid cyclical conversion.

### NS-05. Manual language switching

For the usual change of system layout, the user uses regular macOS combinations. NikSwitcher executes a separate fix or cancel command with a double short Shift press. The single Shift retains the standard modifier role.

| Action | Proposed key |
|---|---|
| Correct the last word | Double short press of Shift |
| Cancel the last correction | Double short press of Shift immediately after fixing while operation is up to date |
| Enable or suspend automation | The command in the menu bar |

For 1.0, you will need the ability to reassign the fix/cancell command to avoid conflicts in applications. The double gesture recognizer does not delay normal typing and does not switch the source in a single Shift.

### NS-06. A pause in automatic mode

The user can with one click on the menu item temporarily turn off the automation and then restore it. In this mode, normal input and manual source switching continue to work, while manual fixing remains available in the permitted context.

At pause, the indicator clearly shows the condition. Switching to a different editor should not automatically cancel the global pause set by the user.

### NS-07. Exceptions to applications

In the settings, a list of applications is available, inside which automatic correction is turned off. The user can add the application from the list of installed or running and remove it from the exceptions.

The system defines the active application by the system identifier and applies the policy when changing focus. For excluded applications, the program does not form a text buffer and does not perform conversions. System manual language switching continues to work as usual.

The purpose of the function is to prevent interference with terminals, development environments, games, password managers and specialized programs. A preliminary list of terminal and IDE exceptions can be included in the editable supply.

### NS-08. Exceptions to words

After an erroneous conversion, the user can add the original word to the local exception list. In the future, the application stores this writing in the corresponding initial layout.

The list supports the addition and deletion of exact words. The exception is based on the original input source, so as not to accidentally prohibit the conversion of the same text in another layout. User exceptions are only stored locally.

### NS-09. Indication and management

The main interface is the menu element of macOS. It displays the short code of the current supported layout (`EN`, `RU`, `UK`, `CS`) and status of the programme.

Suggested conditions:

| Status | What the user sees |
|---|---|
| Automation on | Current language code and normal icon. |
| Automation on pause | Pause indicator. |
| Active annex removed | Suspension indicator in the current annex. |
| Secure macOS input or no permission | Warning and clear description of the cause. |
| Unsupported layout | Information on the availability of automatic processing. |

The program menu contains on / off automation, fix and cancel, add the current application to exceptions, open settings, version information and output.

A separate, permanently open window is not required. At the first run, a brief explanation of the program, verification of four languages and instructions for the necessary macOS permissions are displayed.

### NS-10. Auto-start

The user can enable the launch of NikSwitcher when logging in to macOS. The selected state is maintained between restarts. At the start, the utility restores the configured mode, checks the permissions and updates the indicator.

### NS-11. macOS Permits

At the first start, the application checks the necessary access to keyboard events and text input management. If permission is not granted, the interface informs about it and helps to open the corresponding section of system settings.

When a permission is revoked or Secure Input is triggered, the application stops processing in an inaccessible context. Temporary buffer and undo state are reset. The application automatically returns to work after restoring the permitted context, provided that the automation has been enabled.

### NS-12. Autonomy and proliferation assessment

NikSwitcher 0.1-1.0 is fully autonomous on the user's computer. The application lacks telemetry, network queries, third-party SDK analytics and associated settings or server components. Language resources are supplied with the application, new versions are downloaded manually by the user.

To assess interest in the project, the owner can use a public file download counter in GitHub Releases. The counter reflects downloads of the distribution, including repeated downloads. The number of unique installations and active users can not be reliably determined by it. [GitHub Releases API](https://docs.github.com/en/rest/releases/releases).

The possibility of entering voluntary statistics in future versions will require a separate decision by the project owner. The current concept is based on the complete absence of collection of personal data by the application. Before the public release, the actual autonomy should be checked and a description of the local data processing and applicable EU requirements published.

## 6. Interface settings version 1.0

One compact window with three semantic blocks is offered. All primary operations are available from the menu bar.

| Block | Parameters |
|---|---|
| General | Automatic fix, log-in start, manual fix/cancel combination. |
| Languages | Selected system sources, manual switching order. |
| Exceptions and privacy | A list of programs, a list of words, a link to an open repository and a description of local data processing. |

The initial setup uses supported input sources already installed on the Mac as much as possible. Recognition is activated as soon as the necessary permissions are issued and at least two sources are selected. Manual switching is available through regular system mechanisms regardless of automation.

## 7. Architectural principle

```mermaid
flowchart TD
  A[Keyboard events macOS] --> B[Check permissions and active app]
  B --> C{Processing allowed?}
  C -- No --> D[Pass event through]
  C -- Yes --> E[Buffer current word]
  E --> F[Check user exclusions]
  F --> G[Candidates EN · RU · UK · CS]
  G --> H[Local language scoring]
  H --> I{Confident?}
  I -- No --> D
  I -- Yes --> J[Correct word and switch source]
  J --> K[Update indicator and enable undo]
```

### Components

| Component | Responsibility |
|---|---|
| macOS integration | Keyboard events, system input sources, active window and resolutions. |
| Input buffer | The short-lived context and boundaries of the current word. Reset when changing field, navigation and indefinite context. |
| converter | Creating text variants using physical key matching. |
| Recognisor | Local assessment of the nature and plausibility of the variants in four languages. |
| Executive | Secure text replacement and system source switching. |
| Team manager | Shift gestures, fix, cancel and manage the mode. |
| Exclusion manager | Local word rules and application context. |
| Interface | Menu line, minimum settings and permission diagnostics. |

The development is focused on the native arm64-application macOS. Quartz Event Services, Text Input Sources and Accessibility are considered as possible systems integration mechanisms described in the engineering part of the initial study. The Swift stack, system APIs and compatibility check steps are defined in [technically](TECHNICAL_PLAN.md). Specific formats of language resources and the minimum version of macOS are specified based on the results of the prototype.

## 8. Non-functional requirements

- All conversion decisions are made locally, including when there is no Internet connection.
- The usual character set, the use of Shift and system hotkeys remain responsive.
- Correction is performed after a set of symbols sufficient for recognition in order to avoid noticeable delay to the user. Numerical criteria will be established based on the results of prototyping and measurement.
- If the focus changes or the operation is not safe to adjust, the operation is terminated.
- The word buffer, undo content and language context are stored temporarily in memory. In the permanent storage are settings and explicitly created by the user exception.
- An application failure should not block a regular keyboard or result in uncontrolled text editing.
- Language resources are available in the project repository or have publicly described sources and licenses that allow their distribution.
- The program does not initiate network connections. Installation of the new version is performed by the user through the selected distribution channel.
- The open source code and build process allow you to check what data the application processes locally.

## 9. Functions deferred beyond 1.0

To focus on the main user scenario, individual subsequent improvements can be:

- Correction of common typos, punctuation and spelling in four languages.
- Convert selected text or entire paragraphs.
- Customizable text snippets.
- Sound feedback.
- Single language switching over Shift if necessary and safe.
- Voluntary activity statistics with a separate decision of the project owner.
- Additional languages and layouts.
- Support for Intel Mac, Windows and Linux.

Long-term storage of typed text, clipboard history, cloud synchronization and user accounts are not included in the current product concept.

## 10. Release criteria

| ID | Verification | Expected output |
|---|---|---|
| A01 | All four tuned languages | Each language model and system layout is recognized, twelve directions are checked. |
| A02 | Wrong layout in the text editor | The unambiguous fragment is corrected and the subsequent input goes to the target source. |
| A03 | Correctly typed word | The word and source remain unchanged if there is no reason to change. |
| A04 | Ambiguous RU/UK and EN/CS | There is no random choice of language with insufficient certainty; manual fixing is available. |
| A05 | Manual correction and undo | The result corresponds to the selected source, the source text is restored. |
| A06 | Double Shift, Single Shift and Shift + Symbol | Only a double gesture triggers the command, the usual Shift works normally. |
| A07 | Deletion of word and annex | Selected rules are followed after the restart. |
| A08 | Changing the window and moving the cursor | There is no correction to an outdated text or other field. |
| A09 | Pause and Secure Input | The intervention is terminated, the status is explained to the user. |
| A10 | Internet down | Basic auto- and manual conversions remain available. |
| A11 | Checking network traffic | The application does not perform network requests, there are no SDK analytics and server dependency. |
| A12 | Distribution release | Download is available through a public release, source code and licenses published. |
| A13 | Restart the arm64 application | The state of the settings is restored, the system permissions are checked. |

The release is considered functionally ready after checking these scripts in several regular text editors, browsers and correspondence apps on the supported macOS Apple Silicon.

## 11. Brief positioning

**NikSwitcher is an open, free automatic layout switch for Mac with Apple Silicon.** It recognizes English, Russian, Ukrainian and Czech input, corrects errors directly during typing and allows you to quickly cancel the decision. The application works locally, uses a simple interface in the macOS menu bar and functions completely autonomously.
