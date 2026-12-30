# Punto Switcher and Caramba Switcher - functional and technical documentation

**Edition 1.0 · Research as of 27 December 2026**

This comparison covers layout detection, text replacement, undo, privacy and compatibility. It includes a test plan for an independently implemented macOS utility.

## 1. Scope and evidence

Sources include Yandex product pages, the Caramba developer’s posts, release notes, a Mac App Store listing and historical third-party guides. Older features may differ by version. The review did not involve installing or instrumenting either product. Sections 8–12 describe a proposed design. The sources do not establish which algorithms, dictionaries or system APIs the original products use.

## 2. Purpose and terminology

A user can press the right physical keys with the wrong input source active. On standard US and Russian layouts, `vjcrdf` maps to `москва` and `цщкл` maps to `work`.

| term | Meaning |
|---|---|
| Input/layout source | Displaying physical keys and modifiers into symbols, such as US QWERTY or Russian JCUKEN. |
| Conversion of layout | Replacement of symbols according to the correspondence of the keys of two layouts: `vjcrdf` → `москва`. |
| Switching layouts | Change the system source of subsequent input. |
| Auto-switching | Recognition of an erroneous layout with text correction and switching the input source. |
| Transliteration | Transmission of writing by means of another alphabet: `Москва` → `Moskva`. |
| Autocorrection | Correction of typos, case, punctuation and other errors within the language. |
| Auto-replacement | Expand a user-defined abbreviation into a preset string. |
| Exclusion | A condition in which automatic processing is restricted to a word or application. |
| Shortcut | A combination or characteristic sequence of taps that triggers a command. |

Differences between conversion, system language change, transliteration and pattern disclosure are essential for text processing and product design.

## 3. Products and versions

| Parameter | Punto Switcher | Caramba Switcher |
|---|---|---|
| Origins | Utility of Sergey Moskalev, later a product of Yandex | The independent project of the same author, publicly presented in 2018. |
| Main specialization | Layout management and additional text tools | Automatic layout, autocorrection and minimization of user actions |
| OS | Windows, macOS | Windows, macOS |
| License | Free of charge | Classic - free Windows edition, Pro - commercial, Corporate - corporate Windows edition |
| Public versions studied in the study | Windows 4.4 and macOS 2.1 (Yandex release logs) | Windows Classic 2026.12.24, macOS Pro 2026.12.17 (store card) |
| Automatic recognition languages | Russian and English | Russian and English, officially highlighted US, Russian and Russian PC |

Punto numbers reflect available release log texts and do not by themselves prove the installer’s latest build number. Caramba's historic German-language launch has been mentioned in earlier publications, however the current product description is RU/EN-focused. Application localization and supported language models are different characteristics.

Sources: [Yandex Windows](https://yandex.ru/soft/punto/win/), [Yandex Mac](https://yandex.ru/soft/punto/mac/), [Punto 4.4](https://yandex.ru/project/set/punto/release/win/0), [Punto 2.1](https://yandex.ru/project/set/punto/release/mac/0), [Caramba](https://caramba-switcher.com/), [Classic - Updates](https://caramba-switcher.com/update/), [Mac App Store](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

## 4. Punto Switcher

### 4.1. Basic cycle of work

The utility runs in the background and shows the current layout in the system area. When typing, it evaluates the combination of letters and when an erroneous source of input is found, corrects the typed word. Simple cases can be recognized until the end of the word, ambiguous - after its completion. The user continues to print in the corrected layout. Automation can be turned off via the menu, keeping manual text operations where they are supported.

Example: in English layout, the user enters `cgjcb,j`, and the application converts the sequence into `спасибо`.

The public description explains the result, but does not disclose the exact thresholds and recognition algorithm. [Official page](https://yandex.ru/soft/punto/win/), [history](https://vellisa.ru/punto-switcher).

### 4.2. Manual operations and Windows hotkeys

| Team team | Historic default combination | Conduct |
|---|---|---|
| Conversion of the last word / undo | Pause/Break | Recodes the last word, allows you to reverse the erroneous auto-switch. |
| Conversion of highlighted text | Shift + Pause/Break | Changes the layout of the selected fragment. |
| Changing the letter case | Alt + Pause/Break | Inverts the letter case of selected letters. |
| Transliteration | Alt + Scroll Lock | Transforms the alphabet of the selected text. |
| Switching the language with one key | Tune in | For example, a separate Ctrl if the appropriate option is enabled. |
| Automation control | Tune in | Includes or suspends auto-corrections. |
| Working with a diary and buffer | Tune in | Calling the appropriate team. |

The keys can be reassigned. On compact keyboards, it is convenient to choose an alternative to Break. 4.4 reported the removal of Win support in appointments due to changes to Windows 10. These defaults refer to the historical Windows interface, macOS uses its own combinations. [Shortcuts and examples](https://vellisa.ru/punto-switcher), [release 4.4](https://yandex.ru/project/set/punto/release/win/0).

### 4.3. General settings and switching rules

Historical Windows versions provide the following categories:

| Category | Contents |
|---|---|
| General | Autostart, enable automation, display and control the switching of one key. |
| Additional parameters | Behavior with abbreviations, key processing and indicator, additional automatic actions. |
| Shortcuts | Assignment, change and deactivation of individual combinations. |
| Switching rules | Manual conditions for recognizing words and combinations of letters: coincidence, beginning, entry. |
| Exclusion programmes | Suspend processing in the selected application or window. |
| Resolving problems | Limitation of processing with Russian and English layouts, compatibility with editors. |
| Auto-replacement | Custom pairs are shortened to an extended line. |
| Sounds | Set up event notifications. |
| Diary | Storage of input text and optionally buffer content. |

When setting the rules, the user sets a condition for the sequence of symbols and the desired direction of behavior. This allows you to take into account professional terms and false positives. Among the conflict resolution parameters, there are separate settings for limiting tracked layouts and permissible automatic transitions. [Overview of settings](https://puntos.ru/news/6-nastrojki-programmy-punto-switcher.html), [instruction](https://nastroyvse.ru/programs/review/kak-nastroit-punto-switcher.html).

### 4.4. Exceptions to applications

In Windows, you can specify an executable file or a window header. The utility limits automatic corrections when working with the corresponding application. In some builds there is a stricter mode of refusal to interact with excluded programs, in which manual conversion commands are not available. Such a mechanism is useful for games, IDEs, terminals and specialized editors. [Documentation by MANGO OFFICE](https://docs.mango-office.ru/ru/3_produkty-i-prilozheniya/3_kontakt-tsentr/24_prilozhenie_7_vzaimodeystvie.html), [Journal of Punto 4.4](https://yandex.ru/project/set/punto/release/win/0).

### 4.5. Auto-replacement (snippets)

The user assigns an abbreviation and a full line, for example `подп` → `С уважением, Александр`. In the historical interface, you can choose how to activate the replacement and view the created records. Typical appointments: details, greetings, addresses, signatures, response templates, long technical expressions. Snippets should be distinguished from language rules because the user explicitly determines the result of the disclosure. [Yandex](https://yandex.ru/soft/punto/mac/), [guide](https://www.bestfree.ru/soft/sys/keyboardswitcher.php).

### 4.6. Text Transformations and Exchange Buffer

Historical Windows builds additionally describe register change, transliteration, manual selection conversion, work with buffer history, converting numbers into words, accessing spelling checks through MS Word and running an Internet search for text. Some of the older menus included integrations with social services. The efficiency of external integrations on modern systems has not been tested. Operations on the buffer change or return its text content. [Management](https://vellisa.ru/punto-switcher).

### 4.7. Diary

The additional Windows tool allows you to explicitly save typed text, view records for a period, delete them and determine the shelf life. Historically, there is a password for viewing and an optional record of buffer content. In 4.4, a separate setting appeared to save the buffer in exception programs. The presence of a password does not in itself confirm the cryptographic encryption of diary files. For confidential workplaces, it is necessary to check the admissibility of such storage. [Diary parameters](https://nastroyvse.ru/programs/review/kak-nastroit-punto-switcher.html), [Punto 4.4](https://yandex.ru/project/set/punto/release/win/0).

### 4.8. Indication and feedback

The Windows version uses the system notification area, language designation, menu and floating indicator. In the settings, you can manage sound events and status display. In 4.4, the automatic concealment of the floating indicator was corrected. In a typical scenario, the user distinguishes between a change in input source and a disconnected automation over the interface. [Punto 4.4](https://yandex.ru/project/set/punto/release/win/0), [survey](https://public-pc.com/punto-switcher-chto-eto-za-programma/).

### 4.9. Features of macOS

The official page confirms RU/EN conversion, matching configuration and auto-replacement. The release log 2.1 also includes a customizable search bar for sites and updated recognition rules. The full match of Windows and Mac functions is not established. On modern macOS, you should separately check permissions, selection conversions, combinations and overall compatibility. [Punto Mac](https://yandex.ru/soft/punto/mac/), [release 2.1](https://yandex.ru/project/set/punto/release/mac/0).

## 5. Caramba Switcher

### 5.1. Editorial and distribution

Since September 2026, the developer calls Pro the main edition. Free Classic for Windows provides three basic activities: Auto Switching, Single Shift and Double Shift. Pro for Windows and macOS complements them with typos, advanced exception management, sounds, revision and updating of rules. Corporate for Windows is announced by the developer as an editorial office without a network module for organizations, with the purchase of license packages. Pro is distributed with a trial period and an annual subscription, the cost depends on the store and the current offer. [Official website](https://caramba-switcher.com/), [Classic](https://caramba-switcher.com/update/), [App Store](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

### 5.2. Lay-out management

| Action | Management | Result |
|---|---|---|
| Automatic correction | In print | Corrects the erroneous set and selects the appropriate input source. |
| Single Shift | Single tap of Shift | Starts manual system language change when the function is turned on. |
| Double Shift | Two consecutive Shift presses | Corrects the last word or cancels an error conversion. |
| Alternative to Double Shift | Pause/Break | Manual undo/conversion in supported configurations. |
| Automation control | Application menu | Suspension and resumption of automatic processing. |
| Selection conversion | Alt+Shift Historically | Described in early reviews, current default and availability by editorial staff should be confirmed separately. |

One of the technically important features is the need to distinguish between a single Shift key, a double gesture and the usual use of Shift as a modifier. For example, entering a capital letter should not accidentally trigger a Single Shift. [Description of Caramba](https://caramba-switcher.com/).

### 5.3. Word recognition and exclusions

The language model determines the plausibility of the input sequence. The product takes into account the letter case and some abbreviations. Words that are erroneously converted by automatics can be added to the Pro exclusion list. The addition of some common words, abbreviations and single letters is limited to maintain consistency in the model.

Historical versions were automatically trained on re-typing after deleting the wrongly corrected word. In the magazine macOS Pro dated September 22, 2026 explicitly stated to disable such automatic exception creation. Existing exceptions are retained, further words are added by the user himself. This is confirmed for the specified macOS branch, the behavior of the current Windows Classic/Pro in this scenario requires a separate test. [App Store – Version History](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

Classic 2026.12.24 update improves the processing of English abbreviations entered in lowercase letters. Improvements to the model are confirmed by the journal, but the accuracy of individual terms is not guaranteed. [Classic](https://caramba-switcher.com/update/).

### 5.4. Autocorrection Pro

The developer gives the following classes of corrections, illustrating the functionality:

| Class class | Example of verification | Expected behaviour |
|---|---|---|
| Errorous initial register | `ДОбрый` | Correction of the accidentally held Shift. |
| Typical typos | `пожалуста` | Correction of model supported words. |
| Missing the gap | `книгаАвтора` | Separation of words in recognized anomaly. |
| Number instead of sign | `ура1` | Possible replacement for an exclamation point. |
| Misguided Shift near brackets | `9текст0` | Possible bracket correction. |
| Punctuation of other layouts | `словоб` | Correction of known semicolon and point combinations. |
| Particles and hyphens | `когдаже`, `гдето` | Correction of known forms of separate and hyphen writing. |
| Ephification | `елка` | Installation `ё` where the model determines the desired writing. |

These are illustrative inputs for designing tests, not test results. The developer separately demonstrates some cases of punctuation marks, erroneous Shift and particles in the blog. Evolution allows for user exceptions, including for names and names. [Developer's blog](https://caramba-switcher.com/blog/macos-typing-corrections/), [Mac history](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

### 5.5. Context of applications

Built-in exceptions reduce interference with IDEs, games, and separate specialized software. Pro allows you to edit the list and return the selected application to processing mode. The developer also describes a special folder `Games` in the context of exceptions. The ability to recognize all applications and all browser windows is limited, so it’s important to check each target editor. [Caramba](https://caramba-switcher.com/en/mac/).

### 5.6. Passwords, CAPTCHA, limited access to the keyboard

According to the published description, Caramba can recognize sequences similar to a password longer than six characters, containing a combination of registers, numbers or characters, and switch them to English. It is a heuristic that depends on the context and availability of the keyboard event.

On macOS with active Secure Input, the system access of a third-party program to key events is blocked. Caramba displays a state error. This happens when working with password managers and electronic signature tools. For conventional unsecured fields, work is restored after Secure Input is released by the application that holds it. [Help Secure Input](https://caramba-switcher.com/help/secure-input/).

For CAPTCHA, the user can temporarily turn off the automation. The classification of CAPTCHA and passwords in the public description does not guarantee universal processing. [Official description](https://caramba-switcher.com/).

### 5.7. Compatibility and limitations

The developer warns about incomplete coverage of typos, abbreviations, artificially distorted words, programming languages and umlauts. RDP is not supported according to the official page. Historical and contemporary teams may differ on the platform. Mac Pro magazine dated October 2026 noted the exclusion of automation with Tab and Shift+Tab for transition between fields. The minimum specified for the current Mac Pro in the store is macOS 15.2. [Restrictions](https://caramba-switcher.com/en/mac/), [Mac App Store](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

### 5.8. Privacy and renewal

Corporate, according to the manufacturer, operates without a network module. Pro regularly receives improvements in language rules. The Mac App Store listing indicates the ability to process the device ID for the functionality of the application, according to the developer's declaration. Public sources do not provide sufficient information to infer specific network packets, store all exceptions, or completely omit any other data. [Corporate](https://caramba-switcher.com/contact/), [App Store](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

## 6. Consolidated functional matrix

`Yes` Confirmed in open documentation. `Historical` Described for historical versions. `—` A separate function has not been confirmed. `?` Verify the specific edition and behavior.

| Function | Punto Windows | Punto macOS | Caramba Classic Win | Caramba Pro Win/macOS |
|---|---|---|---|---|
| RU ↔ EN auto-correction | Yes | Yes | Yes | Yes |
| Manual layout switching | Yes | Yes | Yes | Yes |
| Last-word conversion | Yes | ? | Yes | Yes |
| Undo automatic correction | Yes | ? | Yes | Yes |
| Convert selected text | Yes | ? | Historical | ? |
| Bulk clipboard conversion | Historical | ? | — | — |
| Custom shortcuts | Yes | Yes | ? | ? |
| Single-key switching | Yes | ? | Yes | Yes |
| Double Shift | ? | ? | Yes | Yes |
| Pattern-based rules | Yes | ? | ? | Exceptions/model rules |
| Editable word exceptions | Yes | ? | ? | Yes |
| Learn exceptions automatically | ? | ? | Historical | In Mac Pro from 09.2026 removed |
| App exclusions | Yes | ? | Basic contextual processing - ? | Yes |
| Natural language typo correction | Historical, limited | ? | — | Yes |
| Case correction | Historical | ? | ? | Yes |
| Automatic restoration of ё | — | — | — | Yes |
| Custom snippets | Yes | Yes | — | — |
| Transliteration | Historical | ? | — | — |
| Spell check via Word | Historical | — | — | — |
| Numbers to words / web search | Historical | Search, yes | — | — |
| Clipboard history | Historical | ? | — | — |
| Typing diary | Yes | ? | — | — |
| Audio cues | Yes | ? | ? | Yes |
| System indicator | Yes | Yes | Yes | Yes |
| Vendor advertises an offline edition | — | — | — | Corporate Win separately |

The clarifications from the table should be used when planning to check a particular build. Generalizing the capabilities of different editions in one column does not confirm their equal implementation.

## 7. Practical application

### 7.1. Installation and initial setup

1. Download the installer for the desired OS from the manufacturer's website or from the official store.
2. Install the application, make sure that it is running in the system area.
3. Check for Russian and English system input sources. On a Mac, check the version of the Russian layout separately, since punctuation in different versions may differ.
4. On macOS, provide the required access through “System Settings → Privacy & Security → Universal Access”, following the app’s prompts. Caramba specifies this procedure in the macOS version log.
5. Enable auto-switching and perform a test fix in a simple text editor.
6. Check for manual conversion, undo and combinations in the applications used.
7. Customize exceptions, auto-replacements and additional features according to your workflow.

[Download Punto](https://yandex.ru/soft/punto/win/), [Punto for Mac](https://yandex.ru/soft/punto/mac/), [Caramba](https://caramba-switcher.com/), [Mac App Store – Permissions](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12).

### 7.2. Scripts

| Script | User problem | Suitable function |
|---|---|---|
| Bilingual correspondence | Random layout at the beginning of the phrase | Automatic conversion of both utilities |
| Work on the document | The paragraph is typed with incorrect keys | Convert selected text in a supported Punto build. |
| Editorial work | Error particles, case, gaps | Caramba Pro, auto-correction and case correction |
| Customer support | Continuous repetition of long answers | Custom Punto auto-replacements. |
| Translator, analyst | Terms and proper names are mixed with Russian text | Exclusion lists. |
| Development and administration | Code, paths, CLI commands and system combinations | Exceptions for IDEs and terminals, manual operations if necessary. |
| Games | WASD and other hotkeys are similar to words | Suspend automatic processing in the game. |
| Formation of the English-language representation of the name | Requires the writing of Cyrillic text in Latin | Transliteration of Punto Windows in supported build. |
| Loss of text in the editor | You need to restore the previously entered fragment | Punto diary with pre-on and authorized storage. |
| Controlled corporate network | Requirements for the absence of a network module | Review Corporate Windows and verify organizational requirements. |

### 7.3. Diagnostics

| Symptom | Check it out |
|---|---|
| The indicator is there, but the words are not corrected | Automation status, exception list, supported layouts, system permissions. |
| It works in the editor, but not in the browser | Context of a specific field, special browser mode, focus, exception profile. |
| Stopped working after entering a password on the Mac | Secure Input status, mode retention application, system dialogue. |
| False corrections of abbreviations | Add an exception, check the letter case, use manual undo. |
| Break is missing on the laptop | Reassign the team if it is supported. For Caramba, check out the Double Shift. |
| Ambiguous signs during conversion | Check the compliance of specific input sources, such as US and Russian PC. |
| Failure after update | Check the change log and settings, check the latest supported build. |
| Does not work with RDP | For Caramba to consider the officially stated lack of RDP support. |

## 8. Independent engineering model of the switch

Below is an application architecture of a similar class derived from user scripts. It serves as the basis for the specification and does not describe a confirmed internal device Punto or Caramba.

```mermaid
flowchart TD
  A[Keyboard event] --> B[Active window and field]
  B --> C{Processing allowed?}
  C -- No --> D[Pass event through]
  C -- Yes --> E[Buffer current token]
  E --> F[Check shortcuts and rules]
  F --> G[Score layout candidates]
  G --> H{Correction needed?}
  H -- No --> D
  H -- Yes --> I[Verify focus and edit text]
  I --> J[Switch input source]
  J --> K[Feedback and undo]
```

### 8.1. Modules and responsibilities

| Module | Appointment | Entrance |
|---|---|---|
| OS adapter | Observation of permitted keyboard events, active application and current source. | A normalized event is a normalized event. |
| Contextual determinant | Selection of policy for application, protected field, special mode. | Application ID, window, availability → policy. |
| Tokenizer | Storage of limited word context and input boundaries. | Symbols, deletion, cursor movement → token. |
| Converter of layouts | Constructing candidates by tables/system key displays. | Token + source/target source → candidate string. |
| Language assessment | Evaluation of the credibility of the source text and candidates. | Tokens → evaluations and solutions. |
| User rules | Support for exceptions, coercive rules and auto-replacement templates. | Token, context → permission/prohibition/substitution. |
| Autocorrection | Controlled spelling, case and punctuation correction. | Text → proposal of correction. |
| Team manager | Manual combinations and gestures with the distinction of single and double pressing. | The sequence of events → the team. |
| Executive | Safe application of the correction in the previous field, change of layout. | The plan of the operation means success or failure. |
| Undo | A snapshot of the last operation to recover. | Original / new text and context → reverse operation. |
| Settings and interface | Manage functions, permissions, profiles and state display. | User choice is the policy of processing. |
| Warehouse | Persistent settings and exceptions, optional user data. | Typed records → saving/reading. |
| Updates | Delivery of current models and application versions with integrity control. | Package → Verified version. |

### 8.2. Algorithm of decision-making

The possible implementation of the language model uses dictionaries, statistics of combinations of symbols, word forms and combinations of these features. Important parameters are the minimum confidence of the candidate and an advantage over the source code. The specific method should be checked on the case of normal bilingual typing.

```text
onKey(event):
    determine current input source and editable context
    if context is blocked: clear transient state; return
    if event belongs to this utility: return
    if event triggers a manual command: execute command; return
    update token and validate editing history
    if automatic mode is disabled: return
    if token has a protection rule: return
    generate candidates for permitted layouts
    rank original token and converted candidates
    if decision confidence is insufficient: preserve typing; return
    if focus or text has changed: discard correction; return
    replace token in target field
    if replacement succeeded: select new source and store undo record
```

Rules should have predictable priority: OS access restrictions and context-processing prohibition are the highest priority; then manual command in permitted context, automation mode, precise user exceptions, explicitly specified transformations, language heuristics. Auto-replacement and auto-correction can conflict, so their order needs to be explicitly fixed and checked.

### 8.3. Status model

| Status | Automation | Manual commands | Transitional conditions |
|---|---|---|---|
| Initialization | No | No | Obtaining permissions, reading settings and layouts. |
| Active | Yes | Yes | Context cleared, program ready. |
| Suspension by user | No | On setup | The command is on the menu or the combination. |
| Excluded annex | No | By profile | Change the active application. |
| Secure input / no access | No | No in the field | Restrictions of OS that are missing permissions. |
| Implementation of the corrigendum | Temporarily depressed | With lockdown/queue processing | Use of one operation. |
| Compatibility error | No for an ongoing operation | Available | The focus changed or the editor rejected the input. |

Changing windows or fields, manually switching the OS, Undo, cursor navigation, insertion, deletion and undo should invalidate outdated candidates. The policy should be re-applyed with each significant change in context.

### 8.4. System integration

For Windows, the possible architecture uses low-level keyboard event mechanisms, active window identification, system input sources, and permitted programmatically sending keyboard events. It is mandatory to check different process privileges and types of text fields.

On macOS, keyboard events are possible through Quartz Event Services, managing the selected source through Text Input Source mechanisms and obtaining information about the active application. Accessibility can supplement the processing of selected text. It is necessary to take into account the issuance and revocation of TCC permissions, Secure Input, features of different editors. These are API candidates for their own design and they do not confirm the original utility API.

### 8.5. Application of a correction as an operation

The operation must contain the original fragment, the new fragment, the previous and target sources, the field/context identifier, and a sign of success. Events created by the utility itself are excluded from reprocessing. When the focus changes, the adjustment is canceled. If the application provides a secure editing API, it is preferable to use it. It is possible to emulate removal and input or insert through a buffer, but for the latter you need to take into account the change of the buffer by an external application and restore the former content in the available volume. Undo is permissible only as long as the original operation still relates to the current editable context.

### 8.6. Data model

| The essence | Key fields |
|---|---|
| Settings | automaticEnabled, launchAtLogin, enabledLayouts, sounds, indicator, privacyOptions. |
| Layout | system identifier, language, layout option, key display. |
| Hotkey | command, keys, modifiers, type of gesture, state of activity. |
| AppPolicy | bundle ID or process path, optional title template, available operations. |
| WordRule | source word / pattern, type of coincidence, action, directions, case sensitivity. |
| Snippet | abbreviation, full text, trigger, context, state of activity. |
| Correction | Original, candidate, type of operation, input sources, context, time within the session. |
| LexiconVersion | Language, version ID, update time, integrity control. |
| OptionalJournalEntry | local date, permitted context, text, retention policy. |

These entities describe design data interfaces. Transfer of settings between versions should take into account migrations, unknown fields and redundancy. The default work texts and transaction history themselves do not require permanent storage for basic switching.

## 9. Single functional specification

The requirements below describe the complete set of possible functions of the two products studied. When developing an independent solution, they can be implemented independently by priority.

| ID | Opportunity | Verified criterion |
|---|---|---|
| F01 | Background | The utility is launched, shows the status, allows you to complete the work. |
| F02 | Auto-start control | The user switches on and off the start when logging in. |
| F03 | Definition of layout | The correct system input source is displayed. |
| F04 | Transformation RU EN | The text is converted by an exact pair of configured layouts. |
| F05 | Automatic conversion | The wrongly typed word is converted, further input goes to the target source. |
| F06 | Controlling confidence | If the user’s intention is ambiguous, the original text is retained. |
| F07 | Manual correction | The team converts the current or last confirmed token. |
| F08 | Manual change of layout | The command changes the system input source without editing the text. |
| F09 | Undo | The last adjustment is applied if the context coincides. |
| F10 | Highlighted text | The command converts only the selected range. |
| F11 | Shortcuts | Teams are assigned, turned off and checked for conflict. |
| F12 | Single/Double Shift | Self-guests vary and do not break the characters input from Shift. |
| F13 | Global shutdown | Disables automatic operations until explicitly enabled. |
| F14 | Deletion of the application | The policy applies when receiving the focus of the relevant application. |
| F15 | Deletion of the word | The saved rule prevents this false correction. |
| F16 | Switching rules | Manual conditions have documented action. |
| F17 | snippets | The full text is inserted by exact trigger, creation, editing and deletion are available. |
| F18 | Correction of the letter case | Known erroneous register patterns are corrected by a reversible operation. |
| F19 | Autocorrection | The model-supported typos are corrected with the possibility of turning off. |
| F20 | Ephification | Known forms are converted with user exceptions. |
| F21 | Punctuation | Correct known errors of signs with context control. |
| F22 | Transliteration | The explicit command converts the selected or copied text from the selected table. |
| F23 | Exchange buffer | The explicit command processes the buffer text and returns the result. |
| F24 | Management of buffer history | When the function is enabled, the user sees, pastes and deletes his own records. |
| F25 | Entering journal | With the allowed function, viewing, search, shelf life and cleaning are available. |
| F26 | Indication | Distinguished layout, pause, exclusion and loss of permissions. |
| F27 | Sounds | The sounds of certain actions are played. |
| F28 | Treatment of protected fields | When the OS access is restricted, automatic and manual interventions in the field are stopped. |
| F29 | Updating the model | The tested rule package is installed without loss of settings and exceptions. |
| F30 | Autonomous regime | Basic conversion is available with local language resources. |
| F31 | Compatibility with multiple layouts | An unknown or prohibited source is left without automatic conversion. |
| F32 | Conflict of editors | If you change focus, range or unavailable API, the operation is safely terminated. |
| F33 | Text utilities | Explicit commands to change case, numbers into words, search or spell check are executed in a supported environment. |
| F34 | Data configuration | The user can manage applicable exceptions and settings, including deletion. |

## 10. Non-functional requirements for self-implementation

- **Speed.** The input from the keyboard should remain responsive. The purpose of the initial check is to process most events within a few milliseconds, fixing them after making a decision without noticeable delay. Specific budgets are set by measurements on target OSes.
- **Reliability.** In case of recognition error, it is more important to keep the possibility of input and rollback; a failure of the utility should not leave the keyboard locked.
- **Integrity of text.** Do not lose spaces, neighboring symbols, selection and the original fragment during a partially performed operation.
- **Privacy.** For basic processing, the limited context of current input is sufficient. Longer text storage is only required for explicitly selected functions, with separate shelf life management and deletion.
- **Offline.** For a project of the same class, basic recognition should be possible without a live network request if a local model is used.
- **Compatibility.** Test simple editors, office applications, browsers, Electron, terminals, Unicode, non-standard layouts and OS limitations.
- **Observation.** Diagnose the causes of omission and error operations without necessarily saving the contents of typed words.
- **Availability.** Control via menus and hotkeys, readable status indication and support for system themes.

## 11. Functional testing plan

Tests are proposed scenarios for testing the original applications and future implementation. The status of all tests in this study is not performed on binary versions.

| ID | Precondition/entry | Criteria for success |
|---|---|---|
| T01 | US; `vjcrdf` | Correction to `москва`, further introduction to RU. |
| T02 | RU; `цщкл` | Correction to `work`, further introduction to EN. |
| T03 | RU; `добрый день` | Absence of unnecessary conversion. |
| T04 | EN; `hello world` | Absence of unnecessary conversion. |
| T05 | Ambiguous tokens, for example `on` | The text is retained without a solid basis. |
| T06 | Automatic fix: Undo switcher | Restoration of the source text and layout. |
| T07 | Highlight `vjcrdf` elsewhere | The selected range is changed when the function is present. |
| T08 | Selection with signs, transfers, emojis | Non-target symbols are saved, the result is in the same range. |
| T09 | Single Shift | Only the Single Shift action is performed when the function is enabled. |
| T10 | Double Shift | Double Shift is performed without side switching. |
| T11 | Shift + letter | It turns out a capital letter, the gesture does not start. |
| T12 | Shift + IDE combination | The system/application combination retains the effect. |
| T13 | Set an exception for the IDE; enter the code | Automation doesn't change the code. |
| T14 | Return from IDE to Editor | Automation is restored according to the policy of the editor. |
| T15 | Add, then delete the word exception | After each action, the actual policy matches the setting. |
| T16 | Add a one-character or prohibited exception to Caramba Pro | The interface correctly reflects the documented limitation. |
| T17 | Create a snippet; introduce a reduction with a trigger | The full line opens. |
| T18 | Snippet as part of another word | The replacement corresponds to the given boundaries and trigger. |
| T19 | Enter `ДОбрый` | Correct register in the supported model, rollback is available. |
| T20 | Check it out `гдето` and `когдаже` | The actual result of particle correction is recorded. |
| T21 | Check the form with e and exclude the surname | Equation and user restriction work according to the model. |
| T22 | Tap Tab after an incomplete word | There is no unintended substitution in the next field. |
| T23 | Move the cursor inside the word | There is no fix for the outdated last word buffer. |
| T24 | Backspace, selection and manual replacement | Tracking the context does not damage the text. |
| T25 | Quickly change the active window during correction | The operation does not go into a new window. |
| T26 | Protected field with test line | The utility complies with the limitations of the OS; the test line is not saved in the diagnosis. |
| T27 | Disable Accessibility on Mac | The program correctly informs about the inaccessibility of processing. |
| T28 | Insert the third layout | Processing follows the Authorized Sources Policy. |
| T29 | Run without network access | The availability of local conversion and correctness of license/update errors are checked. |
| T30 | Restart the application and OS | Settings, exclusions and autostart correspond to saved ones. |
| T31 | Run a Windows application with a different privilege level | The availability of operations is recorded, without circumventing restrictions. |
| T32 | Mix RU/EN in one sentence | Correct fragments are not overwritten automatically. |
| T33 | Process the buffer text | The outcome and policy of the story correspond to the chosen operation. |
| T34 | Turn on and off the diary, clear the records | Storage of the allowed test fragments corresponds to the setting, cleaning is performed. |
| T35 | Re-setting the wrongly corrected word in Caramba macOS Pro after 2026.09.22 | There is no automatic exception addition according to the log version, manual addition is available. |
| T36 | Intensive 1000+ character set, including auto-repeat | Measure delays, omissions, doubles, false switches. |

### 11.1. Metrics of evaluation

| Metrica | How to measure |
|---|---|
| Accuracy of automatic corrections | Correct transformations / all automatic transformations. |
| Completeness of incorrect layout detection | Corrected errors / all inserted layout errors. |
| Frequency of false positives | Error conversions / number of correct tokens. |
| Delayed reaction | Time from the event sufficient to make a decision until the end of the replacement; median and p95. |
| Preservation of text | Proportion of operations in which the result has not lost unaffected characters. |
| Cancel success | Number of correct transactions / all permissible undo attempts. |
| Compatibility | Share of successfully completed scripts for editors, platforms and layouts. |
| The effect on working hours | Difference in the time of execution of the same bilingual task when the utility is turned on and off. |

Metrics should be measured on identical enclosures and applications for comparability. Caramba’s time-saving marketing statement requires independent measurement for a specific user or organization.

## 12. Priorities of functional coverage for a similar utility

| Phase | Functions | Result |
|---|---|---|
| Basic | F01–F09, F11, F13–F16, F26, F28, F31–F32 | Completely controlled bilingual correction. |
| Expanded | F02, F10, F12, F17–F21, F27, F29–F30, F34 | Convenience of daily work, context and text quality. |
| Additional tools | F22–F25, F33 | Transliteration, buffer, history and other text commands. |

Functions depend on each other. Manual conversion and reliable application of the operation form the basis for automatic mode. The undo mechanism, context definition, and compliance with system constraints must be checked at the same time as automation is introduced.

## 13. Findings of the study

Punto Switcher combines language management with a set of word processing tools, most documented in detail for Windows. Its characteristic features are customizable combinations, rules, software exceptions, auto-replacement, selection conversion and additional operations with a buffer and diary.

The Caramba Switcher stands out for automatic input assessment, Shift gestures and the development of autocorrection. Pro adds custom exception management, error correction, and refixing. Classic and Corporate present separate distribution and exploitation options. The current exception mechanism requires taking into account the September 2026 changes in macOS Pro.

The overall technical objective of both products is to determine the user’s intent in the current context and carefully apply text and input source changes, while retaining control and undoability. The structured functional matrix above allows the study to be used as a requirement base, and test scenarios for future comparison of actual behavior.

## 14. Sources

### Primary sources

1. [Yandex – Punto Switcher for Windows](https://yandex.ru/soft/punto/win/)
2. [Yandex - Punto Switcher for Mac](https://yandex.ru/soft/punto/mac/)
3. [Yandex - Punto 4.4 magazine](https://yandex.ru/project/set/punto/release/win/0)
4. [Yandex - Punto 2.1 magazine](https://yandex.ru/project/set/punto/release/mac/0)
5. [Yandex - release of Punto 3.0](https://yandex.ru/company/news/2008-0909)
6. [Yandex – launch of Mac OS X version](https://yandex.ru/company/news/2009-0702)
7. [Caramba Switcher – functionality and editorial board](https://caramba-switcher.com/)
8. [Caramba Switcher - Classic Windows Update](https://caramba-switcher.com/update/)
9. [Caramba Switcher - text correction, examples of the developer](https://caramba-switcher.com/blog/macos-typing-corrections/)
10. [Caramba Switcher – Secure Input in macOS](https://caramba-switcher.com/help/secure-input/)
11. [Caramba Switcher – information about organizations and support](https://caramba-switcher.com/contact/)
12. [Mac App Store – Caramba Switcher Pro, compatibility and version history](https://apps.apple.com/ru/app/caramba-switcher-pro/id1565826179?mt=12)

### Additional historical and applied sources

13. [Puntos.ru - settings Punto Switcher](https://puntos.ru/news/6-nastrojki-programmy-punto-switcher.html) - an unofficial website.
14. [Vellisa – Punto Switcher, hotkeys and tools](https://vellisa.ru/punto-switcher) The historical Windows version guide.
15. [Setup Everything - settings and diary](https://nastroyvse.ru/programs/review/kak-nastroit-punto-switcher.html) - historical guide.
16. [Bestfree – Rules, Snippets and Diary](https://www.bestfree.ru/soft/sys/keyboardswitcher.php) - third-party guide.
17. [MANGO OFFICE – Punto Compatibility and Exclusions](https://docs.mango-office.ru/ru/3_produkty-i-prilozheniya/3_kontakt-tsentr/24_prilozhenie_7_vzaimodeystvie.html) Documentation of the third-party integrable product.
18. [Public-PC - Punto settings](https://public-pc.com/punto-switcher-chto-eto-za-programma/) - historical review.
