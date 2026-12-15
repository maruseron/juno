# Architecture

One program holds every part of Juno. The program has five stages, the catalog metadata
model and its store operations, and a thin command line on top.

## The pipeline

```text
source -> scanner -> parser -> analyzer -> interpreter -> action plan -> executor
```

| Stage | Input | Output | Job |
| --- | --- | --- | --- |
| Scanner | Source text | Tokens | Splits text into names, numbers, strings, and symbols. |
| Parser | Tokens | Syntax tree | Checks the grammar and builds a tree. |
| Analyzer | Syntax tree | Checked tree and effect summary | Resolves names, checks types, and infers effects. |
| Interpreter | Checked tree | Values and action plan | Reads the disk for snapshot values and writes each change into the plan. |
| Executor | Action plan | Result or failure | Runs the plan against the disk, in order. |

Each stage reports its own errors with the line and column of the source text. A stage
stops when it finds an error, so a later stage receives valid input only.

## Why all five stages ship together

- **No user build step.** The program scans and parses when the user runs a script.
- **Early errors.** The analyzer catches a broken script before it touches a file. A
  script that deletes files must not fail halfway because of a typo.
- **One version.** The language, the runtime, and the catalog ship together in one
  package (see [packaging.md](packaging.md)), so they cannot get out of step.

## The plan

A step never touches the disk. A step that changes a file adds one entry to a plan. The
executor runs the plan after the interpreter finishes. This is why `delete(f)` deletes
nothing.

The plan holds four kinds of entry:

| Entry | Meaning |
| --- | --- |
| `Write(Path, Str)` | Put text into a file. |
| `Move(Path, Path)` | Move or rename a file. |
| `Delete(Path)` | Remove a file. |
| `Copy(Path, Path)` | Copy a file. |

A copy is a read and a write. The plan has no `Read` entry, because a read happens at
once and returns a value (see below). The plan has no text bytes, because a script
writes text and nothing else.

**`Action` is internal.** The `Action` type is part of the interpreter, not the
language, in the same way it has no `Bytes` type. A script cannot name it, store it,
pass it to a function, or compare it. The plan is a log that the interpreter appends to
in evaluation order. So the order of the entries is the order of the steps, and a step
that works on a list, such as `map delete`, appends in list order. A script cannot
rearrange or repeat plan entries.

## Snapshot reads

Some steps need to know what the disk holds now: `files(dir)` and `stat(f)`. The
interpreter runs them during evaluation and gives back a plain value. The plan is not
involved. `now()` reads the clock in the same way.

- **Reads are effects.** The effect summary lists them. `now()` has the effect `time`,
  so the summary shows why two runs can give different results.
- **A dry run also reads.** It prints the plan computed from the disk as it is now. It is
  a preview, not a promise.
- **Reads are counted.** The interpreter stops a run that passes a limit on snapshot
  reads, and the error names the step that hit the limit. The limit stops a script that
  walks a large tree.

## Host boundary

Juno runs on the JVM and reaches the host in two ways: through the Zeron standard library
and through two small Java facades. The standard library covers text files, path listing,
directory creation, and deletion. It does not report a file's name, extension, size, or
modification time, and it has no copy or move. The interpreter needs those facts for a
`File` value, the executor needs copy and move, and the catalog needs a content hash and
a terminal check.

### The facades

| Facade | Declared in | Implemented by | Methods |
| --- | --- | --- | --- |
| `juno.host.HostFiles` | `src/juno/host/host_files.zn` | `java/juno/host/HostFiles.java` | `name`, `fileExtension`, `size`, `modified`, `isDirectory`, `copy`, `move`, `copyReplace`, `moveReplace`, `describe` |
| `juno.host.HostRuntime` | `src/juno/host/host_runtime.zn` | `java/juno/host/HostRuntime.java` | `interactive`, `sha256`, `formatTime` |

Every method is static. `HostFiles` maps `IOException` to `IoFailure`, so a file failure
is a typed effect in Zeron, not an unchecked exception. `HostRuntime` has no fallible
operation. Both are called without `unsafe`. The alternative, a direct `unsafe` Java call,
would hide the host boundary and make every file operation an unchecked exception. The
facades keep that boundary named, typed, and small.

### Who calls what

| Caller | Facade | Methods |
| --- | --- | --- |
| Interpreter (`src/interpret/eval.zn`) | `HostFiles` | `name`, `fileExtension`, `size`, `modified`, `isDirectory`, `describe` |
| Interpreter (`src/interpret/eval.zn`) | `HostRuntime` | `formatTime` |
| Executor (`src/execute/execute.zn`) | `HostFiles` | `copy`, `move`, `describe` |
| Catalog store (`src/catalog/store.zn`) | `HostFiles` | `name`, `moveReplace`, `describe` |
| Command dispatch (`src/cli/dispatch.zn`) | `HostFiles` | `name` |
| Catalog model (`src/catalog/model.zn`) | `HostRuntime` | `sha256` |
| Console (`src/run/console.zn`) | `HostRuntime` | `interactive` |

### Direct Java calls

Four uses of Java remain in Juno code, and each has a reason:

- `java.lang.System.currentTimeMillis` gives the clock for `now()`, for the run record,
  and for the suffix of a removed file.
- `java.lang.System.getProperty("user.home")` gives the default catalog root.
- `java.lang.System.err` writes the error stream and the confirmation prompt.
- `java.io.IOException` appears only as the type of a mapped `IoFailure`, passed back to
  `HostFiles.describe`.

No other Java type is named in `src/`. The Java surface of Juno is the two facades plus
the clock, the user home, the error stream, and the mapped exception type.

### Building the facades

Zeron does not compile Java sources. `[dependencies].java-sources` only tells the language
server where to navigate, so the facade classes must be compiled to `java/classes` before
`zeron build` or `zeron test`; `zeron.toml` names that folder in `java-classpath`. That
separate `javac` step is the one weak part of Zeron's build process for this project.
Zeron's manifest has no pre-build hook, so `build.ps1` and `build.sh` compile the facades
and then forward to `zeron`; the README gives the commands.

## Order and conflicts

- Plan entries keep evaluation order.
- The planned analyzer rejects a script that reads a path that an earlier step writes or
  deletes. A read sees the disk as it was at the start, so the order would be a lie.
- The planned analyzer rejects a write followed by a move of one path, and two deletions
  of one path.
- The planned analyzer can only do this when it can prove the path. When a path is
  unknown, the check is skipped, and the effect summary marks the path as unknown.

These checks are not implemented yet. The analyzer currently infers effects but does not
reject plan order. The plan order is available now, so the checks no longer wait for
another stage.

## Failure

The plan is not a transaction. Juno does not promise that the disk is unchanged after a
failure.

- The executor stops at the first failing step.
- It reports the steps that ran and the steps that did not.

## The analyzer

The analyzer does three jobs, in this order:

1. **Name resolution.** Each name points to one declaration, and each use is in scope.
2. **Type checking.** As simple as possible. See below.
3. **Effect inference.** Collects the reads, writes, deletes, moves, and clock reads, and
   the paths where they are known. The result is stored in the catalog entry, so `list`
   and `show` can say that a script deletes files before a user runs it.

### The checked tree

The analyzer does not annotate the syntax tree. A syntax node is an immutable value with
no identity, so it cannot carry a note, and a side table keyed by a node would not work.
The analyzer builds a second tree with the same shape. Each node holds its type, and each
name holds where it comes from: a param, a def, a local, or a built-in step. The
interpreter reads the checked tree and never looks a name up again.

The effect pass then walks that tree once and adds up footprints. The result is one
footprint for the script and one for each def.

### Type checking

- A `def` states its argument types and its result type. The analyzer checks the body
  against them. It does not infer them, for now.
- A binding infers its type from its value.
- The built-in steps have generic signatures, such as
  `map: (List a, a -> b) -> List b`. The analyzer fills in `a` and `b` at each call
  site. This monomorphized form is the starting point.
- Full Hindley-Milner inference comes later, and only if a real script needs it.
- A def may state a type variable, as in `keep(xs: List a) -> List a`. The definition
  quantifies it and each call site fills it in. A script `param` may not use one,
  because nothing would fill it.
- A string literal may stand where a `Path` is needed, so `param dir: Path = "."` works.
  Any other `Str` value may not, so the two types stay apart.
- The check is bidirectional: a value is checked against the type its place expects. A
  short function takes the types of its names from the step that receives it, and an
  empty list takes its item type the same way. A short function with no such place is an
  error, not a guess.
- A `match` checks each pattern against the value's type and requires every case, or an
  arm that fits every value. All arms have one type.

### What the check settles

- **A pipe becomes a call.** `a |> f b` is a call to `f` with `a` as the first argument,
  so the interpreter has one shape to run.
- **Every name points at one declaration.** A name is a param, a def, a local, or a
  built-in step. A built-in step is also a value, so `map delete` can pass one along.
- **Arguments sit at their parameter.** The checked call keeps its arguments in parameter
  order and drops the names, so `files recursive = true` and
  `files(recursive = true)` give one tree.
- **A def may not reuse a built-in name.** Two meanings for one name would be a trap.
- **A call needs a name.** Calling a stored function value waits for a later version.
  `map`, `filter`, and `fold` receive a function, and nothing calls one directly yet.
- **A top-level value becomes a `let`.** `let name = expr` before the action folds into
  nested `let` around the action, so the checked tree keeps one shape and the effect
  walk needs no new case.
- **A param default sees only earlier params.** A default that names a later param, or
  the param itself, is rejected before the script is stored. A required param also needs
  a type the command line can supply, so `juno add` rejects a required `File` or `Time`
  param; a default satisfies the rule.

### Effect rules

- A built-in step has a fixed effect. `delete` deletes, `stat` reads, `now` reads the
  clock.
- **A call carries the effect of the functions it applies.** `map delete` deletes,
  because it applies `delete`. `filter stale` reads, because `stale` reads `f.modified`.
  A def cannot apply a function argument yet, so a def's effect is fixed by its body, and
  a built-in that applies a function takes the effect of the value it applies.
- Without this rule the summary would be wrong: it would show a script that deletes as
  free. A wrong badge is worse than no badge.
- An `if` takes the effect of both branches. A `match` takes the effect of its value
  and of every arm. The declared footprint is a warning, so it lists a branch or arm
  that may not run.
- The kind of effect is reliable. The path is a bonus: the analyzer gives a path only
  when it can prove one, and writes `unknown` otherwise.

- **A def's effect comes from its body.** A def may call a def that calls it back, so the
  analyzer fills the table in rounds and stops when nothing changes.
- **Only what runs counts.** The footprint covers the param defaults and the action. A def
  that nothing calls adds nothing. A def that `map` applies adds its effect through that
  call.
- **A path needs a literal.** `write "./out.txt" "hi"` names its path. When the argument
  is a param or a field, the kind is still reliable and the summary says `paths unknown`.

### Two footprints

| Footprint | Source | Use |
| --- | --- | --- |
| Declared | The analyzer, before a run | The warning that `list` and `show` display. |
| Observed | The last run: the plan entries and the read log | The facts. `show` displays them. |

The declared footprint can be partial. Observed tracking, when it lands, will be exact but
old.

## Command line

The command line is a thin shell. `src/cli/parse.zn` turns the arguments into an
`Invocation` and never touches the disk. `src/cli/dispatch.zn` runs one command and
returns an `Outcome`, and `exitFor` maps it to a process status. `src/juno.zn` only reads
the arguments and calls `cliMain`.

| Command | Job |
| --- | --- |
| `juno list` | Show the registered scripts, with their effect badges and metadata state. |
| `juno show <name>` | Print one script: description, state, line count, params, declared and observed footprints, source. |
| `juno run <name> [args]` | Run a registered script. |
| `juno run --dry-run <name> [args]` | Print the plan and change nothing. |
| `juno run --yes <name> [args]` | Run without the confirmation prompt. |
| `juno add <path>` | Check and register a script. The same content is a no-op; `--replace` accepts a change. |
| `juno verify` | Report findings for every registered script without writing. |
| `juno refresh` | Rebuild catalog metadata from the current sources. |
| `juno version` | Print the program version. |
| `juno remove <name>` | Move a script's source and metadata to `.removed/`. |
| `juno help [command]` | Show general help or one command's help. |

Rules:

- Juno's flags come before a script name. Everything after the name belongs to the
  script. `juno run --dry-run clean_logs --days 7` passes `--days 7` to the script.
- `--` ends Juno flag parsing for the current command.
- `--help` before a name shows the command's help. `juno run <name> --help` shows the
  script's help: its params and defaults.
- The root comes from `--root`, then `JUNO_HOME`, then `~/.juno`. It is resolved once,
  before dispatch. A missing root is an empty catalog: read-only commands report nothing
  and create nothing, and `add` creates the root when it needs it.
- A script name may not equal a command name. That keeps a future `juno <name> args`
  form from having to guess.
- stdout carries the data a command produces. stderr carries diagnostics, warnings, and
  the confirmation prompt.
- A metadata problem shows on the row: `(stale)` or `(meta newer)`. `add` and `refresh`
  rebuild metadata, so `(meta rebuilt)` is a state those commands report.

Exit statuses are frozen:

| Code | Meaning |
| --- | --- |
| 0 | Success, including `--dry-run`, "nothing to do", and `help` |
| 1 | Run failed: the executor stopped partway |
| 2 | Usage error: a bad flag, a bad param value, an unknown command |
| 3 | Script rejected: an analysis or evaluation error |
| 4 | Refused: no terminal to confirm, a declined prompt, a plan that the analysis did not predict |
| 5 | Catalog error: not found, a name collision, an invalid name, `verify` findings |

`juno run <name>@<hash>` waits for stored versions and is not part of the first slice.
`juno check <path>` waits too; `juno add` runs the check and reports its result.

See [catalog.md](catalog.md) for what the commands read and write.

## Source layout

```text
src/
  juno.zn            entry point: reads the arguments, calls cliMain
  scan/              scanner
  parse/             parser and syntax tree
  analyze/           names, types, and effects
  interpret/         interpreter, snapshot reads, and the plan
  execute/           plan executor
  juno/host/         Zeron declarations for the Java facades
  catalog/           names and paths, source hashing, metadata, and store operations
  run/               param binding, the run pipeline, the console, and the plan check
  cli/               command parsing, dispatch, output, and the process status
java/juno/host/      the two Java facades, HostFiles and HostRuntime
docs/                design documents
```

The layout follows the stages, so a change stays in one folder.

## Decisions for the first version

Items marked planned are not implemented yet.

| Question | Decision |
| --- | --- |
| Entry point | `main` reads the arguments and calls `cliMain`, which parses, dispatches, and returns the status. |
| Built-ins | A fixed set of steps that belongs to the language. The analyzer knows each signature and each effect. A script cannot add a new built-in step. |
| Script cache | None. Juno checks a script on each run. A short script is cheap to check. |
| Recursion | 128 nested calls, then an error. |
| Snapshot reads | 100,000 per run, then an error that names the step. |
| Output (planned) | 10,000 lines from one step, then an error. |
| Plan preview (planned) | One line per entry, with the source position: `1  delete  ./a.log  (clean_logs.juno:9:5)`. |

The limits are constants in the program. Make one a setting only when a user asks.

## Deferred

Not in the first version: a script cache, a step defined in a script, modules, a setting
for each limit, a plan preview of more than one line per entry, and the path conflict
checks.
