# Juno documents

This folder holds the design of Juno. Each document has one job.

| Document | Contents |
| --- | --- |
| [guide.md](guide.md) | The guide: what Juno is, its concepts, a first script, and how to start. |
| [language.md](language.md) | What the language is for, its surface, its implementation status, and its deferred scope. |
| [grammar.ebnf](grammar.ebnf) | The grammar the parser implements, in ISO/IEC 14977 EBNF. |
| [architecture.md](architecture.md) | The implemented pipeline, the plan, the host boundary, and the command line. |
| [catalog.md](catalog.md) | Catalog names, storage, metadata, store operations, and the run pipeline. |
| [packaging.md](packaging.md) | The package: what ships, what a user needs, install and upgrade, and how to build it. |

## Rules for these documents

- Write one idea in each section. Keep sentences short.
- Mark a decision as **Decided** only when the project agrees on it.
- Keep every open question in a list at the end of its document. Delete a question when
  the answer is written into the body.
- Do not describe code that does not exist yet. Use "planned" for future behavior.
