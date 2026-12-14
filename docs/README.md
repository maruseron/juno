# Juno documents

This folder holds the design of Juno. Each document has one job.

| Document | Contents |
| --- | --- |
| [language.md](language.md) | What the language is for, its planned surface, and the open questions. |
| [grammar.ebnf](grammar.ebnf) | Tentative grammar in ISO/IEC 14977 EBNF. |
| [architecture.md](architecture.md) | The scanner, parser, analyzer, interpreter, and the command line. |
| [catalog.md](catalog.md) | How scripts are stored, listed, inspected, and run. |

## Rules for these documents

- Write one idea in each section. Keep sentences short.
- Mark a decision as **Decided** only when the project agrees on it.
- Keep every open question in a list at the end of its document. Delete a question when
  the answer is written into the body.
- Do not describe code that does not exist yet. Use "planned" for future behavior.
