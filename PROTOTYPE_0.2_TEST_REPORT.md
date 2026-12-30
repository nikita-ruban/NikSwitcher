# NikSwitcher 0.2 – Internal Verification Report

## Status

Implemented the first automatic EN/RU classifier, fix after a normal space, local frequency resources, separate automatic switch, manual command saving and immediate undo. Version 0.2.0 remains an internal prototype until system tests and continuous typing testing are completed.

The working version 0.1 is saved as a separate development base. The automatic mode is initially activated by explicit setting.

## Language resources

The two dictionaries contain 100,000 English and 150,000 Russian word forms. The frequencies are derived from wordfreq 3.1.1 and are represented in hundredths of Zipf. Resources are compressed for storage, the usual Swift dictionaries are used at load time.

- [wordfreq](https://github.com/rspeer/wordfreq), by Robyn Speer.
- [Description of licenses and attributions](https://github.com/rspeer/wordfreq/blob/master/NOTICE.md).
- [Resource manifest](Packages/NikSwitcherCore/Sources/InputCore/Resources/lexicon-manifest.json) and [generation script](Scripts/generate_lexicons.py).

The code is distributed under Apache-2.0, derivative vocabulary resources - under CC BY-SA 4.0 with separate authorship notices. The application loads models locally, there are no network requests from the application for recognition.

## Calibration and independent evaluation

The dev and test sections of 2.17 Universal Dependencies are used: [English EWT](https://universaldependencies.org/treebanks/en_ewt/) and [Russian GSD](https://universaldependencies.org/treebanks/ru_gsd/index.html).

Calibration is performed on dev, test score on a separate test section. For errors, whole words (3-64 letters, ordinary case) are artificially converted via ANSI/Russian – PC. Correct input is verified on surface source tokens, including punctuation. The evaluation is performed by the same Swift classifier that uses the application. The possible intersection of open source wordfreq with UD source code has not been verified. These ratings are not supplied in the application and do not contain hidden collected user input.

Thresholds in hundredths of Zipf are fixed after calibration: 360 for short words, 210 for long and at least 250 for candidates with punctuation corresponding to the physical keys of Russian letters. The well-known original or believable English segment is retained. When calibrating, a false case was detected and corrected `it.` → `шею` Short initial words are protected when punctuated.

### Final test set

| Direction | Eligible test cases | Corrected | Recall | Precision |
|---|---:|---:|---:|---:|
| EN → RU | 5 571 | 4 784 | 85,87% | 100,00% |
| RU → EN | 13 454 | 12 954 | 96,28% | 100,00% |

| Benchmark | Result |
|---|---:|
| Correct EN tokens | 21 533 |
| Correct RU tokens | 9 446 |
| False corrections on verified correct tokens | 0 out of 30,979 |
| p95 evaluation of EN vocabulary solution | 0.005 ms |
| p95 evaluation of dictionary solution RU | 0.007 ms |

The 100% precision result is relevant to this sample and does not guarantee that there will be no false corrections in the text. Time is rated separately from AX, text insertion and input source change.

### Repeated evaluation

Receive dev and test sections from the official Universal Dependencies repositories tagged r2.17, saving them to a local directory as `en-dev.conllu`, `en-test.conllu`, `ru-dev.conllu`, `ru-test.conllu`.

```bash
swift run --package-path Packages/NikSwitcherCore LexiconBenchmark CORPUS_DIRECTORY dev
swift run --package-path Packages/NikSwitcherCore LexiconBenchmark CORPUS_DIRECTORY test
```

Source files:
- https://github.com/UniversalDependencies/UD_English-EWT/tree/r2.17
- https://github.com/UniversalDependencies/UD_Russian-GSD/tree/r2.17

## Verification of implementation

| Verification | Result |
|---|---|
| SwiftPM, 13 core tests | Passed, 0 errors |
| Xcode, Debug arm64 | Successful build |
| Signature of the application | Checked, local ad-hoc |
| Downloading the language model from application resources | Confirmed at launch |
| Automatic replacement and undo of TextEdit | Confirmed in 0.2.0 by a one-time integration test |
| Chrome: input, textarea, contenteditable | Integration audit is expected |
| Telegram, Google Docs | Compatibility checks are expected |
| Continuous mixed set, speed, safety of events | Systemic verification is required |
| Revocation and issuance of permits after a new signature | Required to re-access the current debugging build |

In the initial 0.2.0, automation was limited to TextEdit and Chrome fields. In 0.2.1, support is extended to verifiable editable multi-line fields and fields of known chat applications. Address bar, terminals, code editors, protected input and active Ukrainian layout are excluded from automatic mode. The manual command remains available in previously supported contexts.

The usual space is passed to the editor without delay. The automatic operation begins the change only after the word and separator are confirmed. Upon receipt of a new event prior to application, the outdated plan is discarded. It remains to check the proportion of omissions and text safety at high typing speed.

## Corrections 0.2.1

The 0.2.0 automatic algorithm check call in TextEdit successfully corrected the space word, switched the input source and restored the text code when canceled. One operation took 84 ms; the p95 target of 50 ms has not yet been confirmed. After the undo, the editor could use its own capitalization, so a check of the same word with the changed register was added.

In 0.2.1, support is extended to verifiable editable multi-line fields and fields of known chat applications, including ChatGPT and Telegram. The filtering of the assignment of physical events and the processing of the token after cleaning or highlighting the text have been changed. If the physical image is lost, it is allowed to restore the word immediately before the cursor with a confirmed space only if its length is equal to the number of continuous letter presses observed. Diagnostics captures the stage of failure without a user text.

Assembling 0.2.1 and 13 core tests passed. The physical input check in ChatGPT must be repeated after the system permissions are restored.

## Verification 0.2.2

In 0.2.1, a successful automatic correction is confirmed by normal physical input. Individual operations in real fields took between 67 and 134 ms; the p95 target has not yet been confirmed.

In 0.2.2, contextual short words, neutral marketing terms and precise transformations of CTR, ROI, LTV are added. One ambiguous short token can expect confirmation from the next word; when combining an operation, the exact original fragment is necessarily confirmed. Added a clear limited amendment to the Googlle option when restoring Google from an incorrect layout. This does not apply to other typos.

To speed up automation, direct replacement of AXSelectedText is used with immediate verification of its actual result. Unicode insert is used to save the original selection and secure backup scenario. The manual command retains the tried-and-true old strategy.

| Verification | Result |
|---|---|
| Unit kernel tests | 14 out of 14 |
| Regression of the previous control building | EN→RU 85.87%; RU→EN 96.28%; 0 false fixes out of 30,979 control tokens |
| Separate scenarios | Contextual b/i, z/i, f/a, yt/not, CTR, ROI, LTV, Google, LinkedIn, Ads |
| Xcode, Debug arm64 | Successful build of 0.2.2 |
| Testing the combined short word, terms and speed in real editors | Expected after the restoration of system access to the new build |

Debugging control scenarios for plain text, a short word followed by a token, an abbreviation and an accurate marketing option have been prepared. They use a full-time fix and undo transaction, limited to fixed test words in TextEdit and Chrome.


## Verification 0.2.3

Automatic correction and consolidation of a short word with subsequent confirmation by physical input in the chat editor on 0.2.2. There were also shortfalls in fast typing and instances where AX reported success without an actual replacement, after which Unicode input was triggered.

In 0.2.3, local typo rules are added, conservative restoration of repeated and rearranged letters, combining up to three waiting tokens, and choosing a confirmed replacement method for the process. Removed lists of allowed and excluded applications. The tolerance is determined by field capabilities, exact source code, cursor position and lack of secure input. Verification of specific editors continues.

| Verification | Result |
|---|---|
| Unit kernel tests | 15 out of 15 |
| EN→RU | Completeness 85.87% |
| RU→EN | Completeness 96.27% |
| Mistaken change of layout on correct tokens | 0 out of 30,979 |
| Spelling corrections on control tokens | 3 EN, 0 RU; separate manual quality assessment required |
| Xcode, Debug arm64 | Successful build |

The corpus valuation measures the classification of individual tokens. It does not prove the compatibility of all editors or the quality of correcting all spelling errors.
