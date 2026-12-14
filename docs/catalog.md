# Catalog

The catalog is the part of Juno that knows which scripts exist. It is why the program
is not only an interpreter.

## Status

The name and path rules, source normalization, and metadata model are implemented in
`src/catalog/` and tested. The catalog commands and the command-line front end are still
planned. Until they land, `src/juno.zn` is a placeholder and there is no `juno` command.

## Jobs

- **Register.** A user adds a script once. Juno stores it and finds it later by name.
- **List.** A user asks which scripts are available and gets a short description and an
  effect badge for each.
- **Inspect.** A user reads one script before running it. Inspection shows the source,
  what the script does, and what it needs as input.
- **Run.** A user runs a script by name. The catalog finds the source, the analyzer
  checks it, and the interpreter builds the plan.

## Names

A name is the script name and the file stem. It uses lowercase ASCII letters, digits, and
underscores, starts with a letter, and is at most 200 characters. Uppercase is rejected,
not folded, because a case-insensitive file system would otherwise make two names one.
Also rejected: `.` `:` `@`, spaces, path separators, and the Windows device names `con`,
`prn`, `aux`, `nul`, `com1` through `com9`, and `lpt1` through `lpt9`.

`add` rejects a bad name instead of rewriting it. A name that is visibly close to the
requested one is worse than a clear error. Every catalog path is built from a validated
name, so a command argument cannot escape the catalog with `..` or a separator.

The name is `name@hash`-safe: `@` is reserved for pinned versions, and a name cannot
contain it.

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

The `.meta` file is plain text, one `key: value` per line. A user can read it. It is
advisory, not executable: the `.juno` source is authoritative, and a disagreement is
resolved in favor of the source. The metadata is a cache that Juno can rebuild.

## Metadata file

The format is versioned. The running program writes format `1` and refuses to interpret a
higher format. A higher format is unreadable, not malformed, and is never overwritten.

```text
format: 1
name: <name>
hash: sha256:<64 lowercase hex digits>
analyzer: <non-negative integer>
description: <escaped text>
param: <name>|<type>[|<default source text>]        repeatable
declared-reads: none|known|unknown
declared-writes: none|known|unknown
declared-moves: none|known|unknown
declared-deletes: none|known|unknown
declared-time: none|known|unknown
declared-path: <reads|writes|moves|deletes>|<path>  repeatable, known kinds only
observed-reads: true|false
observed-writes: true|false
observed-moves: true|false
observed-deletes: true|false
observed-time: true|false
observed-planned: <non-negative integer>
observed-executed: <non-negative integer>
last-run: <milliseconds since the Unix epoch>
last-status: ok|failed|error
```

`format`, `name`, `hash`, `analyzer`, `description`, and all five `declared-*` state keys
are always required. A missing declared key is malformed; absence never means false.
`name` must equal the file stem, or the file is malformed.

### Hash and normalization

`hash` always carries its scheme. The current scheme is `sha256`, over the UTF-8 bytes of
the normalized source. Normalization is exactly:

1. Drop a leading byte-order mark.
2. Replace `\r\n` with `\n`, then a lone `\r` with `\n`.
3. Change nothing else.

Trailing spaces and final newlines stay. They can change meaning inside a string literal,
and the hash must see what the scanner sees. An older scheme stays readable so an old
hash can be told apart from an edited source; it never matches current source.

### Params and declared effects

`param` is repeatable and its order is meaningful. A param is `name|type` with no
default, or `name|type|default` where the third field is the default's source text. A
repeated param name is malformed.

The five declared effect kinds are tri-state. `none` means the analyzer found no such
effect. `known` means the effect is present and every path of that kind is named.
`unknown` means the effect is present but at least one path is not known. `declared-path`
is repeatable, only for a `known` kind, and its order is meaningful. A `known` kind needs
at least one path; `none` and `unknown` must have none. Per-kind state keeps an unknown
path of one kind from hiding a known path of another.

### Runs

Before the first run, every `observed-*` and `last-*` key is omitted. Absence means never
run; it does not mean zeros. Once present, all of them are present together or the file
is malformed.

`observed-planned` is the number of plan entries the interpreter produced.
`observed-executed` is how many the executor completed. The executor stops at the first
failure, so one number cannot describe both.

`last-status` is one of:

- `ok`: every planned entry executed; `observed-executed` equals `observed-planned`.
- `failed`: execution stopped at a failing entry; `observed-executed` is less than
  `observed-planned`.
- `error`: the run failed before it could execute any entry; `observed-executed` is zero.

`last-run` uses the same millisecond clock as Juno's `now()`. A dry run and a declined
confirmation write no run record at all.

### Encoding rules

Every value uses one escape rule: `\` becomes `\\`, a line feed becomes `\n`, and a
carriage return becomes `\r`. Lines end with `\n`; a reader also accepts `\r\n`. A reader
splits each line at the first `:`, strips exactly one following space, and trims nothing
else, so leading and trailing spaces survive. Unknown keys at a known format are ignored.

Only `param` and `declared-path` may repeat. Any other repeated key is malformed.

Line count is not stored. It is derived from the source when it is needed, because a
stored count would be a cache of a cache.

### When metadata is rebuilt

A rebuild is safe when Juno already holds the source and has just analyzed it
successfully, and no file change is in flight. Those opportunities are `add`, `check`,
`verify`, and `run`. At one of them, Juno rebuilds the metadata when it is missing,
malformed, has a disagreeing name, has a hash that no longer matches the normalized
source, or has an analyzer version that differs from the running program. `run` also
writes the observed facts after execution.

`list` and `show` never rewrite metadata: inspection must work on a broken script and must
not require a successful analysis. A newer `format` is never overwritten, even at a safe
opportunity.

## Where scripts live

**Decided: copy the file in.** `add` copies the source into the catalog folder. The
catalog is the single source of truth, so a script keeps working when the original
moves. The cost is a copy, and that cost is small for a short script.

The file name is the script name. The description comes from the `script` header. The
metadata caches it so `list` need not parse every source, but the header wins if the two
disagree.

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
