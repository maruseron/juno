# Catalog

The catalog is the part of Juno that knows which scripts exist. It is why the program
is not only an interpreter.

## Status

The name and path rules, source normalization, metadata model, catalog store operations,
and the run pipeline are implemented in `src/catalog/` and `src/run/` and tested. The
store exposes `add`, `load`, `list`, `show`, `remove`, `verify`, and `refresh`; the run
pipeline loads, checks, binds params, evaluates, confirms, executes, and records one run.
The command-line front end is in `src/cli/` and calls these operations.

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
  .removed/
    clean_logs-<number>.juno
    clean_logs-<number>.meta
```

The `<number>` in a removed name is a suffix that no kept file uses. `remove` starts from
the clock in milliseconds and adds one until the name is free.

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
observed-read-count: <non-negative integer>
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
repeated param name is malformed. The current store writes the name and canonical type
and omits the default field; the source remains authoritative for defaults.

The five declared effect kinds are tri-state. `none` means the analyzer found no such
effect. `known` means the effect is present and every path of that kind is named.
`unknown` means the effect is present but at least one path is not known. `declared-path`
is repeatable, only for a `known` kind, and its order is meaningful. A `known` kind needs
at least one path; `none` and `unknown` must have none. Per-kind state keeps an unknown
path of one kind from hiding a known path of another.

The analyzer currently proves the union of paths without saying which kind owns each one.
The store records those paths as `known` only when exactly one disk kind is present. When
several disk kinds are present it records the kinds correctly and marks each present disk
kind `unknown`, rather than attributing a path to the wrong kind. Time has no paths.

### Runs

Before the first run, every `observed-*` and `last-*` key is omitted. Absence means never
run; it does not mean zeros. Once present, all of them are present together or the file
is malformed. The run pipeline writes a new record after execution. It writes nothing
for a dry run, a declined confirmation, a usage error, or an analysis failure.

`observed-read-count` is the size of the evaluation snapshot: how many snapshot reads the
interpreter performed. A clock read is `observed-time`, not a snapshot read.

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

### Run pipeline

`runScript` runs one catalog entry in this order: load, analyze the current source, bind
params, evaluate, check the plan, optionally preview or confirm, execute, record.

- The source on disk is authoritative. A hash mismatch rebuilds the metadata at record
  time and drops the old observed run. A newer metadata format is not overwritten; the
  script still runs and the run record is skipped.
- A failed analysis stops before anything runs and writes nothing.
- `--help` is answered before params are bound, so it works when a required param is
  missing.
- The plan is checked against the fresh analysis. A plan step the analysis did not
  predict is refused as an analyzer bug; metadata is never the authority.
- `--dry-run` prints the plan and stops. It does not prompt, execute, or record.
- Confirmation is asked only when the plan deletes, moves, or writes over an existing
  file. `--yes` skips the prompt. With no interactive terminal and no `--yes`, the run
  refuses instead of hanging. A declined prompt writes nothing.
- An empty plan skips the prompt and records an `ok` run. It prints the value of the
  action, or `Nothing to do.` for a `Unit` action.
- Execution stops at the first failure and records `failed`. A stale precondition, such
  as a file that disappeared after the snapshot, is a failure, not something to skip.
- A metadata write failure warns and keeps the run result. Concurrent runs use
  temp-and-rename, so the last writer wins.

### Encoding rules

Every value uses one escape rule: `\` becomes `\\`, a line feed becomes `\n`, and a
carriage return becomes `\r`. Lines end with `\n`; a reader also accepts `\r\n`. A reader
splits each line at the first `:`, strips exactly one following space, and trims nothing
else, so leading and trailing spaces survive. Unknown keys at a known format are ignored.

Only `param` and `declared-path` may repeat. Any other repeated key is malformed.

Line count is not stored. It is derived from the source when it is needed, because a
stored count would be a cache of a cache.

### When metadata is rebuilt

Three operations write metadata, and each writes it after a successful analysis:

- `add` writes it when a script is registered or replaced.
- `refresh` rebuilds it from the current source.
- A finished run records its result in it. The record also carries the fresh analysis.
  A dry run, a declined confirmation, a usage error, and an analysis failure write no
  record.

Each is a safe opportunity: Juno holds the source, a new analysis succeeded, and no file
change is in flight. A newer `format` is never overwritten.

`load`, `list`, `show`, and `verify` never rewrite metadata. They report a stale state
instead: missing, malformed, a hash that no longer matches the normalized source, an
analyzer version that differs from the running program, or a newer format. Inspection
must work on a broken script and must not require a successful analysis.

`add` writes the source before the metadata, so the source stays authoritative if the
second write fails. `refresh` writes only the metadata unless normalization changes the
source, in which case it writes the normalized source first. A failed analysis in
`refresh` writes nothing, leaving the prior metadata byte-identical.

A run record survives `refresh` when the content hash did not change. A changed hash
drops every `observed-*` and `last-*` key, because the old run belongs to different
source. An analyzer-only change keeps the run.

`refresh` also deletes orphan metadata: a `*.meta` file with no matching `*.juno` source
under the catalog root. It deletes only metadata, never a source. It leaves `.removed/`
and unrelated files alone.

## Where scripts live

**Decided: copy the file in.** `add` copies the source into the catalog folder. The
catalog is the single source of truth, so a script keeps working when the original
moves. The cost is a copy, and that cost is small for a short script.

The source file stem is the script name, and the `script` header must declare the same
name. `add` rejects a file whose header disagrees. The description comes from the `script`
header. The metadata caches it as a fallback, and `list` prefers the header when the
source parses.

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

## Store operations

These operations are implemented in `src/catalog/store.zn`. The commands in `src/cli/`
call them.

| Operation | What it does |
| --- | --- |
| `add <file> [--replace]` | Scans, parses, and analyzes the script. Rejects it when it does not check. Copies the normalized source in and records the declared facts. The same content is a no-op; different content under an existing name is an error unless `--replace` is given. |
| `load <name>` | Reads one source and the state of its metadata. Never writes. |
| `list` | Every valid `*.juno` directly under the root, sorted by name. Gives the description, line count, and metadata state. Skips invalid file names. Never writes. |
| `show <name>` | The source, description, line count, metadata state, and cached facts. Never writes and works on a script that does not check. |
| `verify` | Returns findings for missing, malformed, stale, or newer metadata, orphan metadata, unreadable sources, invalid file names, and scripts that do not check. Never writes and does not return a boolean. |
| `refresh` | Rebuilds metadata from the current source, deletes orphan metadata, and reports what it could not do. This is the only operation that blesses hand edits. |
| `remove <name>` | Moves the source and, when it exists, the metadata into `.removed/` as `<name>-<number>.juno` and `<name>-<number>.meta`. Never deletes a source and never overwrites an earlier removed file. |

The commands also offer `run <name>`, `run --dry-run`, `run --yes`, and `help`. `check`
waits: `add` runs the check and reports its result. See [architecture.md](architecture.md)
for the command-line rules and exit statuses.

`add` and `refresh` analyze the source, because the language can change under a stored
script. Analysis is cheap.

`remove` moves the source first and the metadata second. The source defines whether a
script exists, so once the source has moved the script is gone from the catalog. If the
metadata move then fails, `remove` reports it, and the leftover `.meta` is orphan
metadata: `verify` reports it and `refresh` deletes it.

## Read-only guarantees

`load`, `list`, `show`, and `verify` never create, rewrite, or delete a file. Tests
snapshot the catalog before and after each one. `show` still returns the source of a
broken script, so inspection never depends on a successful analysis.

`refresh` is the only operation that accepts a hand edit as the new truth. It rewrites
metadata only after a successful analysis and leaves the previous metadata untouched
otherwise. A newer metadata format is never overwritten.

## Effect badges

The cached declared footprint has a state for each kind: reads, writes, deletes, moves,
and clock reads. A badge built from it is a warning, not a proof:

- The badge comes from the analyzer, so it can be partial. A path that depends on a
  value is shown as unknown.
- The badge carries the analyzer version. When the version differs from the running
  program, `list` reports the metadata as stale until `refresh` rebuilds it.

## Inspection

Inspection must be safe. Reading a script must not run it, and must not need the
analyzer to succeed. A broken script still has text a user can read.

## Decisions for the first version

| Question | Decision |
| --- | --- |
| Names and groups | Flat names. The file name is the name. |
| Safety | `run` asks before a plan that deletes, moves, or writes over an existing file, when the terminal is interactive. `--yes` skips the question. `--dry-run` never writes, so it never asks. |
| History | The sidecar keeps the last run only: when it ran, how it ended, and the observed footprint. |

## Deferred

Groups or tags, a full run log, storage of old versions, and pinned runs.
