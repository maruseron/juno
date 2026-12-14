# Catalog

The catalog is the part of Juno that knows which scripts exist. It is why the program
is not only an interpreter.

## Status

Planned, not implemented. This document is the design for the catalog and command-line
slice. Until that slice lands, `src/juno.zn` is a placeholder and there is no `juno`
command.

## Jobs

- **Register.** A user adds a script once. Juno stores it and finds it later by name.
- **List.** A user asks which scripts are available and gets a short description and an
  effect badge for each.
- **Inspect.** A user reads one script before running it. Inspection shows the source,
  what the script does, and what it needs as input.
- **Run.** A user runs a script by name. The catalog finds the source, the analyzer
  checks it, and the interpreter builds the plan.

## Stored data

| Item | Why |
| --- | --- |
| Name | How the user asks for the script. |
| Source | What the interpreter runs and what inspection shows. |
| Content hash | One version of a script. An edit makes a new version. |
| Description | The line from the `script` header that `list` shows. |
| Params | The inputs the script expects, and their defaults. |
| Declared footprint | The effect badge. The analyzer writes it. |
| Observed footprint | What the last run really did. |
| Analyzer version | Stops an old badge from looking current. |

The name must be unique. The source and the facts sit side by side:

```text
catalog/
  clean_logs.juno        the source that runs
  clean_logs.meta        name, hash, description, params, footprints, analyzer version
  removed/
    clean_logs-<timestamp>.juno
```

The `.meta` file is plain text, one `key: value` per line. A user can read it. When it is
lost, Juno rebuilds it from the source and a fresh analysis.

## Where scripts live

**Decided: copy the file in.** `add` copies the source into the catalog folder. The
catalog is the single source of truth, so a script keeps working when the original
moves. The cost is a copy, and that cost is small for a short script.

The file name is the script name. The description comes from the `script` header, so
the catalog does not store it twice.

**Decided: no index file at first.** Juno reads the folder when it needs the list. A few
hundred scripts cost a few hundred small reads. An index is a cache that can be wrong,
so it comes only if `list` gets slow. When it comes, it is a cache that a user can
delete, not the source of truth.

SQLite is not used. It adds a dependency and a binary format for a problem that a folder
already solves.

## Versions

- One version is one content hash. An edit makes a new hash and never changes an old one.
- `run` uses the current file for the name.
- Keeping every old version, and running one with `run <name>@<hash>`, comes after the
  first slice.

## Commands

| Command | What it does |
| --- | --- |
| `juno add <file>` | Scans, parses, and analyzes the script. Rejects it when it does not check. Copies it in and records the declared footprint. An existing name is updated in place. |
| `juno list` | Name, description, line count, params, and effect badges. |
| `juno show <name>` | Header, typed signature, declared and observed footprint, and source. |
| `juno run <name> [args]` | Checks the script again, runs it, and records the observed footprint. |
| `juno run <name> [args] --dry-run` | Prints the plan. Changes nothing. |
| `juno run <name>@<hash> [args]` | Runs one stored version. Later, not in the first slice. |
| `juno check <path>` | Analyzes a script without running it. |
| `juno verify` | Analyzes every registered script. |
| `juno remove <name>` | Unregisters the name and moves the source to `removed/`. The source is kept. |

`run` analyzes again even when `add` accepted the script, because the language can
change under a stored version. Analysis is cheap.

`remove` unregisters the name and moves the source into `removed/` inside the catalog.
Deleting a user's script is a surprise, so `remove` never deletes it. A separate command
can, if the project wants one.

## Effect badges

`list` shows a badge for each kind of effect in the declared footprint: reads, writes,
deletes, moves, clock reads. A badge is a warning, not a proof:

- The badge comes from the analyzer, so it can be partial. A path that depends on a
  value is shown as unknown.
- The badge carries the analyzer version. When the version differs from the running
  program, `list` marks it as old until `check` or `run` refreshes it.

## Inspection

Inspection must be safe. Reading a script must not run it, and must not need the
analyzer to succeed. A broken script still has text a user can read.

## Decisions for the first version

| Question | Decision |
| --- | --- |
| Names and groups | Flat names. The file name is the name. |
| Safety | `run` asks before a plan that deletes or moves a file, when the terminal is interactive. `--yes` skips the question. `--dry-run` never writes, so it never asks. |
| History | The sidecar keeps the last run only: when it ran, how it ended, and the observed footprint. |

## Deferred

Groups or tags, a full run log, storage of old versions, and pinned runs.
