# Juno guide

Juno is a small, statically checked scripting language for file system work. A script
lists, reads, writes, copies, moves, or deletes files, and puts the logic you need around
that work. The program checks a script before it runs. A step that changes a file adds to
a plan, and the plan runs last. One program holds the language and the catalog of your
scripts.

This script is the shape of the language: a header, two params with defaults, one def, and
a pipeline.

```text
script clean_logs "Delete logs older than N days"

param dir: Path = "."
param days: Int = 30

def stale(f: File) -> Bool =
  f.ext is "log" and f.modified < now() - days.days

dir |> files recursive = true |> filter stale |> map delete
```

## Design philosophy

Juno makes a few promises. None of them is new on its own. Together they make a short
script easy to read and safe to run.

### The plan is the work

A step that changes a file changes nothing yet. `delete(f)` adds one entry to a plan.
`write`, `copy`, and `move` do the same. The executor runs the plan after the interpreter
finishes. So a script can see the whole list of files, decide, and only then change the
disk.

- **A read happens at once.** `files` and `stat` give the script the disk as it is now. A
  dry run also reads: it is a preview, not a promise.
- **A failure stops the plan.** The plan is not a transaction. The executor stops at the
  first step that fails and reports the steps that ran and the steps that did not.
- **A plan entry is not a value.** No script can store, pass, or reorder an entry. The
  plan has one order: the order of the steps.

### Nothing important happens behind your back

- **Effects are inferred, not written.** A script has no effect syntax. `delete`
  deletes, `stat` reads, `now()` reads the clock, and `map` takes the effect of the
  function it applies. The analyzer adds this up, so `juno list` can tell you that a
  script deletes files before you run it.
- **The check runs first.** Names, types, and effects are checked before the script makes
  a plan. A typo does not fail halfway through a delete.
- **Errors are values.** `stat` and `read` give a `Result`, so the script says where it
  handles a missing file. A step that changes a file gives `Unit`, because only the
  executor can fail.
- **Data and diagnostics stay apart.** The data a command produces goes to stdout.
  Warnings, errors, and the confirmation question go to stderr.

### Read the script, then run it

A catalog entry is the source text. Juno stores the source, shows the source, and runs
the source. The metadata beside it holds the description, the declared effect badge, and
the result of the last run. The metadata is a cache. When it disagrees with the source,
the source wins, and `juno refresh` rebuilds it.

`juno run --dry-run` prints the plan and changes nothing. `juno run` asks before a plan
that deletes, moves, or replaces a file. With no terminal to answer, it refuses unless
you pass `--yes`.

### Small on purpose

A script fits on one screen. There are no loops, no mutable variables, and no shared
state. `map`, `filter`, and `fold` do the iteration. There is no build step: the program
scans, parses, and checks the script when you run it. If a task needs a large program,
Juno is the wrong tool.

## Language features

The implemented language includes:

- A `script` header with a name and a description, `param` declarations with defaults,
  `def` declarations, and one action expression.
- Pure bindings, `if ... then ... else ...` as an expression, `let ... in ...` for a local
  value, and short functions such as `\f -> f.size`.
- Application with `f(x)` or `f x`, named arguments with `f(x = 1)`, and the pipe `|>`,
  which passes the value on its left as the first argument.
- Record types such as `{ total: Int, note: Str }`, record values, and field access such
  as `f.ext`.
- Value calls such as `text.trim()`, `n.toString()`, and `dir.join("out.txt")`: pure
  calls on a value, with the receiver on the left of the dot. The table is in
  [language.md](language.md).
- `match` on an `Option`, a `Result`, a `FileKind`, a `Bool`, or any value by literal,
  with the patterns `Some(x)`, `None`, `Ok(v)`, `Err(e)`, `File`, and `Directory`. The
  check requires every case, or an arm that fits every value.
- The types `Int`, `Float`, `Str`, `Bool`, `Unit`, `Path`, `Time`, `Duration`, `File`,
  `List a`, `Option a`, and `Result a FsError`. A type takes its arguments by
  juxtaposition: `List File`, `List (List File)`.
- Bidirectional checking: a short function takes the types of its names from the place
  that receives it, and an empty list takes its item type the same way.
- Eleven built-in steps: `files`, `stat`, `read`, `write`, `copy`, `move`, `delete`,
  `now`, `map`, `filter`, and `fold`. A built-in step is also a value, so `map delete`
  works.
- Effects inferred by the analyzer: reads, writes, moves, deletes, and clock reads, with
  the paths where the analyzer can prove them.
- A plan of writes, copies, moves, and deletes; a dry run; a confirmation question; and
  an executor that stops at the first failure.

## Concepts

### Values and types

A value never changes. A binding names a value, and a step makes a new value. Logic uses
words: `and`, `or`, `not`, and `is`. A test compares values of one type.

A `File` is a record with `path`, `name`, `ext`, `size`, `modified`, and `kind`. `size`
is an `Int`. `modified` is a `Time`. `kind` is a `FileKind`: `File` or `Directory`. A
number has duration fields, so `days.days` is a `Duration` and `now() - days.days` is a
`Time`.

`Path` is its own type, not text. A string literal may stand where a `Path` is needed, so
`param dir: Path = "."` works. Any other `Str` value may not, so a path cannot hide
inside text. To make a new path, call `join`: `dir.join("out.txt")` is a `Path`.

Text changes with calls: `" a ".trim()` is `"a"`, and `"a,b".split(",").length()` is
`2`. Text and numbers meet through calls: `"42".toInt()` gives an `Option Int`, and
`n.toString()` turns a number into `Str`. Every value call is pure and adds no effect.

### Steps and pipes

A pipe passes the value on its left as the first argument of the step on its right, so
the first parameter of a built-in step is the value it works on.

```text
dir |> files recursive = true |> filter stale |> map delete
```

That line is the same as `map(filter(files(dir, recursive = true), stale), delete)`. The
pipe only changes where the value is written.

`map`, `filter`, and `fold` take a function. The function can be a `def` or a short
function. This script writes a report with one line of text, and uses `if`, `fold`, and
`filter` to choose that text:

```text
script log_report "Write a short report about one folder"

param dir: Path = "."
param report: Path = "./report.txt"

def isLog(f: File) -> Bool = f.ext is "log"

def summary(items: List File) -> Str =
  if fold(filter(items, isLog), 0, \total, f -> total + 1) > 0 then "log files found" else "no log files"

write(report, summary(files(dir)))
```

A `let` names a value inside a function. The body follows `in` on the same line. With
the same `isLog` helper, this def returns the names of the log files:

```text
def names(items: List File) -> List Str =
  let logs = filter(items, isLog) in map(logs, \f -> f.name)
```

A top-level `let` names a value the whole script can use. A value that is a `Unit` step
puts that step in the plan before the action. This script writes the names to a file and
then returns a line of text. `run` prints the text after the plan:

```text
script report "Write the names and say how many"

param dir: Path = "."

let names = files(dir) |> map (\f -> f.name)
let count = fold(names, 0, \acc, n -> acc + 1)
let saved = write(dir.join("names.txt"), fold(names, "", \acc, n -> acc + n + "\n"))

"wrote " + count.toString() + " names"
```

`match` reads a value that may be missing or may fail. `read(f)` gives a `Result`, so one
arm handles the text and one arm handles the error:

```text
def firstLine(f: File) -> Str =
  match read(f) {
    Ok(text) -> text.trim(),
    Err(e) -> "unreadable: " + e.message
  }
```

`match` also tells files from folders. A `File` value has `kind`, which is a `FileKind`:
`File` or `Directory`. The two arms cover every case, so an entry list can keep files
alone:

```text
let filesOnly = filter(items,  -> match f.kind { File -> true, Directory -> false })
```

Or it can label each entry:

```text
map(items,  -> match f.kind { File -> f.name + ": file", Directory -> f.name + ": directory" })
```

A script may also be a query: an action that changes nothing and returns a value. `run`
prints that value. A scalar prints on one line, a list prints one item per line, and a
record prints one `field: value` per line. `--dry-run` prints it too, because a query
changes nothing.

```text
dir |> files |> map firstLine
```

### Effects

The analyzer works out what a script can do. It reads the steps, and for a step that
applies a function, it reads the effect of that function. `map delete` deletes because
`delete` deletes. `filter stale` reads the clock because `stale` calls `now()`.

The kind of effect is reliable. A path is a bonus: the analyzer names a path when it can
prove one, and says `paths unknown` otherwise. A script that deletes files from a list
knows it deletes, not which files.

`juno list` shows the badge for each script:

```text
clean_logs  [reads] [deletes] [time]  Delete logs older than N days
log_report  [reads] [writes]  Write a short report about one folder
```

### The catalog

A script lives in the catalog under its file name. `juno add` checks the script, copies
the source in, and writes the metadata. `juno list` and `juno show` read. `juno run` runs
one script by name. `juno remove` moves a script into the catalog's `.removed/` folder,
so a removed script is kept, not deleted.

A param is a flag on the command line: `--days 7` or `--days=7`. Everything after the
script name belongs to the script. Juno's own flags, such as `--dry-run` and `--yes`, come
before the name.

A `Duration` param takes text with units: `--age 1d2h`. A `List` param takes the flag once
per item: `--ext log --ext txt`. A param of a type that a flag cannot supply, such as
`File` or `Option Str`, needs a default. `juno add` rejects a required param of such a
type.

## Get started

Build the program with `./build.sh` (POSIX) or `./build.ps1` (Windows). The README has
the command that starts the built program with arguments.

```sh
# Check and register a script. The name is the file stem.
juno add ./clean_logs.juno

# See what is registered, and read one script.
juno list
juno show clean_logs

# See the plan without changing anything.
juno run --dry-run clean_logs --dir ./logs --days 7

# Run the plan. The question goes to stderr; answer y to continue.
juno run clean_logs --dir ./logs --days 7

# Ask for the help of the script: its params and defaults.
juno run clean_logs --help

# Ask for the help of a command.
juno help run

# The catalog lives in ~/.juno. Point it elsewhere with --root or JUNO_HOME.
juno --root ./my-catalog list
```

The catalog root comes from `--root`, then `JUNO_HOME`, then `~/.juno`. A root that does
not exist yet is an empty catalog: `list` prints nothing, and `add` creates it.

Exit statuses are fixed: 0 success, 1 run failed, 2 usage error, 3 script rejected,
4 refused, 5 catalog error. See [architecture.md](architecture.md) for the command-line
rules and the status table.

## Limits

- 128 nested calls, then an error.
- 100,000 snapshot reads in one run, then an error.

## Documents

- [language.md](language.md) - the language goals, the surface, and the deferred scope.
- [grammar.ebnf](grammar.ebnf) - the grammar the parser implements.
- [architecture.md](architecture.md) - the pipeline, the plan, the host boundary, and the
  command line.
- [catalog.md](catalog.md) - the catalog: names, storage, metadata, and the run pipeline.
