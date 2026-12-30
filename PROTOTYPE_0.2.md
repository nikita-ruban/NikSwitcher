# NikSwitcher 0.2 – Automatic Fix Plan

> Historical design document. See the [README](README.md) for implemented features and current limitations.

This iteration builds on [0.1](PROTOTYPE_0.1.md), the [product specification](PRODUCT_SPEC.md) and [technical plan](TECHNICAL_PLAN.md). It targets Apple Silicon and macOS 15 or later.

## 1. Goal

Let users alternate between English and Russian in a single document. On a space, reconstruct the preceding word from physical keys and switch the input source if the evidence supports a correction. Leave ambiguous words available for manual correction.

Start with English active.

| Action | Editor contents | Active layout |
|---|---|---|
| Entering `Hello ` | `Hello ` | EN |
| Entering `ghbdtn` | `Hello ghbdtn` | EN |
| Press Space | `Hello привет ` | RU |
| Entering `мир ` | `Hello привет мир ` | RU |
| Entering keys for `world` ru | `Hello привет мир цщкдв` | RU |
| Press Space | `Hello привет мир world ` | EN |

The intended result is two-way switching in mixed text without manual change of EN/RU. Development begins with a reliable correction at the word boundary; predicting a language before the end of a word will be a separate experiment after quality testing.

## 2. Status of the basic version

| Component | Pre-development status 0.2 |
|---|---|
| Keyboard system observer | It works; it recognizes the selected shortcut. |
| EN ↔ RU | Confirmed by actual corrections in TextEdit. Supported by ABC/U.S. and Russian/Russian - PC. |
| Executive | Proven selection, Unicode-insert via Core Graphics, an alternative direct replacement for AXSelectedText. |
| Undo | Recovery of text, layout and cursor in TextEdit has been confirmed. |
| Core | Nine InputCore tests were successful. |
| Other editors | The full matrix of Chrome, Telegram and Google Docs still needs verification. |
| Signed | Local ad-hoc signature; after rebuilds, macOS may require re-issuance of permits. |

First, the reproducible working build 0.1 is retained. Development of 0.2 is carried out by a separate branch; fixes to its system integration should not disrupt the manual mode.

## 3. Scope

| ID | Function | Preparedness criterion |
|---|---|---|
| A01 | Automatic correction EN  ⁇  RU | A single erroneous word is corrected after a space in both directions. |
| A02 | Automatic source switching | After the confirmed replacement, the actual configured source EN or RU is selected; the next input is in it. |
| A03 | Definition of language | Local frequency dictionaries, fixed rules and thresholds. |
| A04 | Preserve capitalization | Register, space, adjacent text and cursor position are retained. |
| A05 | Immediate undo | The selected hotkey cancels the last actual result and returns the previous source. |
| A06 | Manual mode | The shortcut continues to correct the missed word or highlight. |
| A07 | Automation pause | One menu item includes or disables automatic solutions; manual mode is available. |
| A08 | Safe exceptions | Protected, unsupported and ambiguous fields are missed. |
| A09 | Coexistence of layouts | Ukrainian is displayed as UK. There is no automatic fix when the UK is active; EN  ⁇  RU works if the UK is in the system. |
| A10 | Local quality assessment | Reproducible dictionary tests and time/accuracy metrics without writing personal text. |

Support for punctuation marks as a boundary will be added after the gap is checked, separately for each permitted mark. Enter can send a message or perform an action, so the initial step does not trigger an Enter correction. Automatic UK and CS fix is moved to 0.3 and 0.4 according to the roadmap.

## 4. Architecture

Swift 6, AppKit, Carbon/HIToolbox, Core Graphics and Accessibility are saved. Language logic is implemented in an independent Swift package NikSwitcherCore.

| Component | Work at 0.2 |
|---|---|
| `KeyboardEventTap` | Observes events, reports on the boundary of the word. The usual space is passed to the editor immediately. |
| `TypedToken` | Stores physical keys, visible word, source and one separator; gives an immutable picture at the border. |
| `LayoutService` | Builds an alternative through UCKeyTranslate for actually selected sources. |
| `LanguageDetector` (new) | Evaluates the original and alternative tokens, returns keep/correct with the reason for the decision. |
| `WordLexicon` (new) | Downloads two local frequency lists, provides normalized frequencies and data version information. |
| `InputCoordinator` | Manages the state of automation, audit checks, discarding outdated decisions and undo. |
| `TextContext` | Checks the active field, the exact token border, text and cursor. |
| `CorrectionExecutor` | Performs the already verified replacement transaction and confirms the result before changing the source. |
| `AppController` menu | Automation switch, status, existing shortcut selection. |

The recognition kernel receives only the data needed for a particular word and is independent of AX or applications. The data format includes the following languages, but 0.2 actually loads the EN and RU models.

## 5. Automatic recognition algorithm

### 5.1. Entering and building candidates

1. For ordinary letters, physical key codes, Shift/Caps Lock and system source ID are accumulated. The length is limited to 64 letters.
2. When the space is fixed a snapshot of the finished token. The space passes freely into the editor.
3. For the source language, the actually entered word is evaluated.
4. From the same physical keys, an alternative source option is built. For Russian, an installed Russian PC is used if it is configured by the user; if there are several options, a clearly defined system source is selected, its identifier is remembered.
5. If the variants match, are unsolvable or contain unsupported characters, the original input is saved.

The same keys produce `ghbdtn` on ABC and `привет` on Russian – PC. Score both candidates and preserve the original capitalization.

Manual correction retains the 0.1 fallback that reconstructs a visible word. Automatic correction normally uses an uninterrupted buffer of physical keys. In 0.2.1, the fallback requires a verified word and trailing space at the caret. Its length must match the observed keystrokes. When a physical snapshot exists, only a case change by the editor is acceptable.

### 5.2. First classifier

Start with simple frequency dictionaries supplied within the app. The trial version of the algorithm includes the following rules.

- For each language, the vocabulary of normalized words and their frequencies are stored in comparable units, for example per million corpus tokens.
- For comparison, the logarithm of the smoothed frequency is used: `score = log(1 + frequencyPerMillion)`. The absence of a word in the dictionary gives a zero vocabulary signal.
- The original register is stored in the image and restored after the decision is made. Lowercasing is used for dictionary search.
- The frequency dictionary should know the common word forms of the Russian language, not only the initial forms. Rare forms and names are conservatively evaluated.

The starting decision policy is shown in the table.

| Conditionalities | Decision |
|---|---|
| Length 1-2 letters | For common independent words, use the confirmed language of previous ordinary words. If the signal is insufficient, wait for confirmation from the next word; retain the plausible original. |
| Length 3-4 letters | Correct only a commonly used alternative candidate with an unknown original and an elevated threshold. |
| Length 5-64 letters | Correct a known alternative candidate with a weak original and sufficient margin. |
| Both words are known and believable | Save the original input. |
| Both words are unknown | Save the original input. |
| Mixed alphabet, numbers, unknown abbreviations, URL, e-mail, paths, code | Save the original input. For clearly known terms, allow verified compliance of layouts. |
| Unsupported source, unfinished word or unverified context | Save the original input. |

The absolute frequency thresholds and the minimum separation are selected on a separate calibration sample. Values are not considered universal prior to measurement.

Context 0.2.3 stores the last confidently defined language and up to three waiting tokens within 65 UTF-16 characters. The well-known names and abbreviations of Google, LinkedIn, Ads, CTR, ROI, LTV are neutral with respect to the language of the surrounding text. Missed words can be corrected along with the next word, with accurate confirmation of the original fragment. Shifting focus, manual source change and editing reset the waiting tokens.

Common EN/RU typos are corrected using a limited explicit dictionary, including after the layout is restored. For unknown words, it is allowed to rearrange adjacent letters or delete a repeated letter with a sufficiently strong frequency and context signal. The amendment in the current language does not change the system layout and supports immediate undo.

Compatibility is determined by the available editing capabilities and accurate verification of the original range, not the application ID. Protected, inaccessible and ambiguous fields are skipped. For successfully verified operations in the current process, the working method of replacement (AX or Unicode) is memorized.

If such a dictionary classifier does not reach the target completeness, add the symbolic 2–3-gram EN/RU as an additional signal. First, compare the accuracy of the dictionary, n-grams and the combined solution. An unknown alternative candidate is allowed to be automatically corrected only after a separate quality check.

### 5.3. Pseudocodone

```text
onWordBoundary(snapshot):
    if !automaticEnabled or !supportedSource(snapshot):
        return keep
    if !eligible(snapshot) or undoSuppressed(snapshot):
        return keep

    original = candidate(snapshot.keys, snapshot.source)
    alternative = candidate(snapshot.keys, alternativeSource)

    scores = detector.evaluate(original, alternative)

    if !passesAbsoluteThreshold(scores):
        return keep
    if !passesMarginThreshold(scores):
        return keep

    scheduleVerifiedCorrection(snapshot, alternative)
```

A weak language or context signal does not, by itself, trigger a system source change.

## 6. Safe fix on the fly

### 6.1. Order of events

In the first embodiment, callback event tap does not block normal events and does not delay the gap. Word normalization and vocabulary evaluation are performed outside of callback, without waiting for AX inside it.

After the gap is received, a transaction is performed.

1. The coordinator checks that the input audit, active process, field and source have not changed.
2. It is awaiting confirmation that the original word and space are actually present in front of the cursor. The inspection has a limited waiting period.
3. Transmits to the executor a range of the original word with a space and an alternative with the same space.
4. Re-confirms the selection, performs Unicode insert or testable AX replacement.
5. After checking the new text and cursor switches the system source.
6. Keeps a record of the operation until the first loss of relevance and returns to observation.

If it is impossible to confirm the state of the text, operations are terminated. If the replacement has taken place, and the switching of the source failed, the mechanism of safe recovery of the source text with an unchanged field and revision is maintained.

### 6.2. Quick input

The main risk is that the next symbol arrives before the replacement is completed. In the first embodiment, an outdated plan is discarded before changes are made; the operation started must not overwrite the new user input.

Real-world sequences measure the percentage of missed borders, delay and number of conflicts in continuous typing. If omissions interfere with mixed recruitment, the following measures are of priority.

- transfer the preliminary assessment of candidates at the time of accumulation of letters, so that after a space only perform context check and application;
- Reduce repeated AX calls by maintaining a security check immediately before the change
- to investigate separately the limited orderly processing of the following events only when reproducible need arises.

Any option should save all the keys and their order in case of failures and undo operations. Until these properties are confirmed, the delay and re-sending of normal characters is not included in the stable build.

### 6.3. Undo

The current selected hotkey works as an immediate undo as long as the recording is up to date. It restores the original word with a separator, cursor and previous source. Cancel temporarily suppresses the repeated automatic correction of the same result to the next word boundary or explicit change of context.

Audit, change of focus, manual change of layout, new text, secure input and inability to confirm the actual result cease the possibility of undo. If continued input makes the old record irrelevant, the shortcut becomes a manual correction command again.

## 7. Minimum interface

The menu line remains compact: brand name N. and the current source EN, RU or UK. When the automatics are turned off, the indicator shows an understandable pause state.

The following commands are available on the menu.

- Automatic fix - on/off.
- Current layout and status.
- The correction/undo key is an existing choice.
- Diagnostics, permits, exit.

In debugging builds, automation is turned on by the user after passing system tests. For the finished version 0.2, automatic mode can be enabled by default after initial system permissions are issued and dictionaries are successfully loaded. Selected settings are saved locally.

## 8. Dictionaries and privacy

- Separately select two EN/RU frequency sets with verifiable origin and redistribution permission. Verification of the license and the necessary indication of authorship is a condition for including the resource in the repository and application.
- Prepare a reproduced import script, source version, data manifest, frequency format and license list.
- In the first stage, use the usual Swift dictionaries. Optimize the storage format only based on measurement results.
- Models and rules are completely local. The dictionary loading error only disables automation; manual mode is maintained.
- There is no telemetry, server-side, cloud recognition, keyboarding, input history or user phrase recording.
- Current physical keys and the last undo record are stored temporarily in memory. Diagnostics captures technical statuses and impersonal performance metrics on control tests.

## 9. Work plan for the next iteration

The benchmark is two working sprints, up to ten working days for the first internal result with the availability of the test environment. The duration of public stabilization depends on the results of integration and the quality of dictionaries.

| Day | Phase | Result |
|---|---|---|
| 1 | Lock the base 0.1, complete the mandatory manual replacement matrix | TextEdit and Chrome playable checks, Telegram/Google Docs results, known unsupported fields. |
| 2 | Disassemble the signature, select data and format | Stable debugging signature plan; two documented frequency sets. |
| 3 | Import and test case | Local resources, generation of erroneous sequences through layout tables, separate sets of calibration and evaluation. |
| 4–5 | Automatic recognition core | `WordLexicon`, `LanguageDetector`Keep/correct rules, unit tests and first measurements. |
| 6 | Boundary event, binding to an existing performer | The first working automation after the gap in TextEdit in both directions. |
| 7 | Undo, suppression of repetitions, pause | Manual fixes and immediate undo operations are saved; the user controls the automation from the menu. |
| 8 | Chrome and other applications | Checked input/textarea/contenteditable, regular chat, limitations of protected and unsupported fields. |
| 9 | Check of mixed input, speed, calibration | Accuracy and delay reports, identified regressions eliminated. |
| 10 | Stabilization and decision on 0.2 | Working build, report, compatibility matrix and conditions of admission to further development. |

If the manual integration check for a particular editor is not passed, its automatic mode remains disabled until security is confirmed. The linguistic core and test data can be developed independently.

## 10. Checks and acceptance criteria

### 10.1. Language model

The test case includes correct EN/RU input, synthetic errors of both directed pairs, mixed phrases, rare word forms, names, abbreviations, technical tokens. The enclosures are separated by source/document between calibration and independent verification to prevent the reuse of evaluative examples.

| Metrica | Target 0.2 |
|---|---|
| Precision of Automatic Corrections | ≥ 99% on an independent set. |
| False positives among correct words | ≤ 0,1%. |
| Remembering unambiguous errors EN → RU and RU → | ≥ 85% individually for each direction. |
| Correctness of target source ID | ≥ 99% among corrected single-digit cases. |
| Preservation of the text and order of events | Lost and damaged symbols in integration regression. |
| Time of assessment | p95 ≤ 5 ms on the Apple M1 or separately publish the actual measurement of the available machine. |
| Time for correction | p95 ≤ 50 ms from sufficient confirmation of the token before the end of the transaction in simple editors. |

These are planning criteria, and the results have yet to be measured. In the report, indicate sample sizes, accuracy in directions and lengths, failure rate and actual skip frequency due to rapid input.

### 10.2. Control scenarios

| ID | Test | Expected |
|---|---|---|
| A01 | EN `ghbdtn` + Space | `привет ` RU, cursor after space. |
| A02 | RU `руддщ` + Space | `hello `EN, cursor after space. |
| A03 | `Hello ` in EN, `привет ` ru | Correct words are preserved, the source remains the same. |
| A04 | Continuous mixed phrase from section 1 | Both transitions occur automatically, all text is saved. |
| A05 | Immediate hotkey after autocorrection | The word, space and former layout were restored. There is no automatic response for the same result. |
| A06 | Name, short word, URL, code, numbers, abbreviation | Initial input is maintained with insufficient confidence. |
| A07 | Shift, Caps Lock, Backspace, highlight, insert, change windows | The register is saved, outdated tokens are reset. |
| A08 | New key during replacement preparation | There is no loss, permutation or duplication of symbols. |
| A09 | Password, Secure Input, unsupported editor | There is no interference; the temporary buffer is dropped. |
| A10 | ABC + Russian – PC + Ukrainian | EN/RU are corrected; in the UK, normal input and combinations are not intercepted for correction. |
| A11 | Automation pause, manual fix | Auto-correct is off, manual command is running. |
| A12 | Event Posting is not available with active AX/Input Monitoring | Confirmable AX replacement is used where it is supported; safe failure is used in other cases. |

### 10.3. Integration matrix

The first editors are TextEdit and a local HTML page in Chrome (input, textarea, contenteditable, password). Then Telegram and Google Docs on test documents, without sending messages. Chrome’s address bar is checked separately due to auto-addition. For each field, the result, supported strategy, text safety, delay and undo are recorded.

In fast tests, use reproducible physical sequences at different speeds (the 40, 80 and 120 word/min reference points) and real mixed phrases. Evaluate the entire sequence, including continuing to enter immediately after a source change.

## 11. Completion condition 0.2

NikSwitcher 0.2 is released as a working prototype of automation after running A01–A12 scripts in declared supported fields, measuring model quality and confirming continuous mixed input without loss of text. Manual mode 0.1 shall be maintained.

If security requirements are met but the proportion of corrected words or delay is insufficient, iteration remains internal until dictionaries and event order improve. After confirmation of 0.2, the next stage is 0.3 with the Ukrainian language model and resolution of RU/UK ambiguities.
