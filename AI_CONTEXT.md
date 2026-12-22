# Rules for AI agents

These rules apply to code in this repository. [CONTRIBUTING_AI.md](CONTRIBUTING_AI.md) describes the workflow, and [CODE_STRUCTURE.md](CODE_STRUCTURE.md) the layout.

- Put comments on their own line, and only where the code does not explain itself.
- Keep `import` lines sorted, and check that none is missing.
- Keep state in the reducer and out of the view.
- Do not edit `blackhawk.swift`, `BlackhawkRtc.swift` or `L10n.swift` by hand. They are generated.
- Native code lives in [Blackhawk](https://github.com/nighthawk-apps/blackhawk). A change to its interface affects Android, iOS and desktop.
- Never log a recovery phrase, key, PIN, memo or message.
- Do not raise a SwiftLint limit to make code pass. Split the function.
- A new string goes into every `*.lproj/Localizable.strings` with the same format specifiers. `Nighthawk`, `DarkFi`, `UnifOMR v3` and `NHID` stay untranslated.
