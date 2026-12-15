# Language

## Status

The scanner, parser, analyzer, interpreter, executor, catalog, and command-line front end
are implemented, so a user can register and run a script through Juno. The language surface
below is the implemented first slice, except where a point is marked planned.

## Goal

Juno is a small language for file system scripts. A script does general file system
work: list, read, write, copy, move, and delete. A script can also do logic on top of
that work: test a value, choose a step, loop over a list, and combine results.

A script must be short enough to read in one screen. If a task needs a large program,
Juno is the wrong tool.

## Non-goals

- **No general application language.** Juno does not aim to build services, user
  interfaces, or long-lived programs.
- **No build step for the user.** A script runs from its source text. The user does not
  compile a script before running it.
- **No separate toolchain.** The language and the catalog live in the same program. See
  [architecture.md](architecture.md).
- **No large standard library.** Juno grows only when a file system task needs it.

## Surface

These points follow from the motivation. They are the shape the language has.
The [grammar](grammar.ebnf) writes down the syntax settled for the first version.

- **Pure values.** A binding cannot change after it is made. A step produces a new value
  instead of changing an old one.
- **Pipelines.** A chain of steps reads from left to right. Each step receives the result
  of the step before it.
- **Functions as values.** A step can be a named function or a short inline function.
- **Errors as values.** A file operation that can fail says so in its type. A script
  chooses where to handle the failure. There are no hidden exceptions.
- **No mutable state.** There are no variables to update and no shared state between
  steps. This keeps a script easy to read and easy to run twice.
- **Text and paths are ordinary values.** A script can build a path, read a file, and
  pass the text to the next step.

## Target style

This script is the reference for the syntax. It is the shape the grammar supports.

```text
script clean_logs "Delete logs older than N days"

param dir:  Path = "."
param days: Int  = 30

def stale(f: File) -> Bool =
  f.ext is "log" and f.modified < now() - days.days

dir |> files recursive = true |> filter stale |> map delete
```

A script has a header, params with defaults, definitions, and one action pipeline. A
pipeline starts with a value, then each step states one operation. The result of the
last step is the result of the script.

Decided already:

- **No currying.** Every function takes an argument list. A pipeline step receives the
  piped value as its first argument.
- **Words where a symbol is unclear.** Logic uses `and`, `or`, and `not`. Tests use `is`.
- **`param` and `def`.** A script declares inputs and functions with these two words.
- **Actions are not values.** A step that changes a file adds an entry to a plan. Only
  the executor in the interpreter runs the plan. The language has no `Action` type, so
  a script cannot store, pass, or compare one. See [architecture.md](architecture.md).
- **`Path` is its own type.** A path is not text. A step converts text to a path with a
  written conversion. This keeps `"a" + 1` out of the language and lets the analyzer
  see paths.
- **`File` is a record.** It holds `path`, `name`, `ext`, `size`, `modified`, `kind`.
  The language has the record type and record literal this needs. See
  [grammar.ebnf](grammar.ebnf). `kind` is a `FileKind`, and its values are `File` and
  `Directory`.
- **Two error types.** `Result a FsError` for a file step that can fail, and `Option a`
  for a value that may be missing. There is no nullable type. An `FsError` has one
  field, `message: Str`.
- **Type arguments follow the name.** A type constructor takes its arguments like a
  call: `List File`, `Option (List File)`, `Result Str FsError`. A lowercase name is a
  type variable: `List a`. One function argument needs no parentheses, so a built-in
  reads `map: (List a, a -> b) -> List b`.
- **A script may be a query.** When the pipeline changes nothing, the script returns a
  value, such as a count. When it changes something, it returns the result of the plan.
  Both cases are one shape.

## Implemented surface

The implemented slice reads a script, checks it, builds a plan, and runs it. These calls
are settled for it.

- **Calls.** `f(x)` and `f x` are the same call.
- **Conditionals.** `if cond then a else b` is an expression. Both branches return the
  same type.
- **Local values.** `let name = expr in body` names a value inside an expression. A
  top-level `let name = expr` before the action names a value once for the whole script.
- **Short functions.** `\x -> expr`, or `\x, y -> expr`. The types come from the place
  where the function is used.
- **Records.** `{ path: Path, size: Int }` is a type, `{ path = p, size = 3 }` is a
  value, and `.size` reads a field.
- **Value calls.** A dot on a value calls it: `text.trim()`, `n.toString()`,
  `dir.join("out.txt")`. See the table below.
- **Match.** `match value { Some(n) -> ..., None -> ... }` reads an `Option`, a `Result`,
  a `FileKind`, a `Bool`, or any value by literal. See the table below.
- **Loops.** There is no loop statement. `map`, `filter`, and `fold` iterate. `fold` is
  the general form.
- **Params from the command line.** Each flag names a param: `--days 7` or `--days=7`
  sets `days`. A `Bool` param uses the bare `--name` for true and `--name=false` for
  false. A `List` param takes the flag once per item: `--ext log --ext txt` gives a list
  of two items. An unknown, repeated, or missing required flag is an error that names
  the param. Integer text is strict: a sign is allowed, but overflow, whitespace, and
  trailing junk are not. `Duration` text is one or more count-and-unit parts, as `7d`,
  `2h`, `30m`, `10s`, or `1d3h`; a leading `-` makes it negative. A `Path` argument
  resolves against the directory the user ran the command in, not the catalog, and so
  does each item of a `List Path` param.
- **Required params.** A param with no default must be supplied. A param with a default
  may be omitted. `--help` is handled before binding, so it works with missing required
  params. A default may use a def and the params declared before it. A default that
  uses a later param, or itself, is an error. A required param needs a type the command
  line can give a value: `Int`, `Float`, `Str`, `Bool`, `Path`, `Duration`, or a `List`
  of one of those. Another type needs a default.
- **Command flags.** `--yes`, `--dry-run`, and `--help` belong to the run command, not to
  a script. A script param may not use those names.
- **Output.** `run` prints the value of a query as text. A scalar prints on one line, a
  list prints one item per line, and a record prints one `field: value` per line. A
  string prints as its text, without quotes. A path prints as its path text, a time as
  UTC ISO text, and a duration as `2d 3h`. An `Option` prints the item or `none`; a
  `Result` prints the item or `error: <message>`. A `Unit` action with no plan prints
  `Nothing to do.`. A plan prints its entries and the status line; a value follows the
  plan when the action gives one.
- **Named values.** A top-level `let name = expr` before the action names a computed
  value once. It may use params, defs, and earlier named values. A named value may bind
  a `Unit` step, as `let saved = write(out, text)`: its plan entry comes before the
  action's. The effect of every named value counts in the footprint.
- **One script is one unit.** A script cannot call another script.
- **File name.** A script is a `<name>.juno` file. The file name is the script name.

### Built-in steps

A pipe passes the value on its left as the first argument, so the first parameter of a
step is the value it works on.

| Step | Type | Effect |
| --- | --- | --- |
| `files(dir: Path, recursive: Bool = false)` | `List File` | read |
| `stat(path: Path)` | `Result File FsError` | read |
| `read(file: File)` | `Result Str FsError` | read |
| `write(path: Path, text: Str)` | `Unit` | write |
| `copy(from: Path, to: Path)` | `Unit` | read, write |
| `move(from: Path, to: Path)` | `Unit` | move |
| `delete(file: File)` | `Unit` | delete |
| `now()` | `Time` | time |
| `map(items: List a, step: a -> b)` | `List b` | the step |
| `filter(items: List a, keep: a -> Bool)` | `List a` | the keep function |
| `fold(items: List a, start: b, step: (b, a) -> b)` | `b` | the step |

A step that changes a file returns `Unit`. It adds one entry to the plan, and only the
executor can fail. A step that reads the disk at once returns a `Result`, because it can
fail while the script runs.

### Calls on a value

A call on a value uses a dot. The value on the left is the receiver. The receiver is not
one of the arguments.

```text
" a,b ".trim().split(",").length()
```

A call is pure: it reads or makes a value, and it adds no effect. A call takes positional
arguments only. Inside parentheses an argument is any expression, so
`startsWith("a" + "b")` and `f(-1)` work. After a name without parentheses, an argument
is one value: `f a + b` means `(f a) + b`. To pass `a + b` to `f` that way, write
`f (a + b)`.

| Receiver | Call | Result |
| --- | --- | --- |
| `Str` | `length()` | `Int` |
| `Str` | `trim()` | `Str` |
| `Str` | `toLowerCase()` | `Str` |
| `Str` | `toUpperCase()` | `Str` |
| `Str` | `startsWith(text: Str)` | `Bool` |
| `Str` | `endsWith(text: Str)` | `Bool` |
| `Str` | `contains(text: Str)` | `Bool` |
| `Str` | `split(separator: Str)` | `List Str` |
| `Str` | `replace(from: Str, to: Str)` | `Str` |
| `Str` | `toInt()` | `Option Int` |
| `Str`, `Int`, `Float`, `Bool`, `Time`, `Duration`, `Path` | `toString()` | `Str` |
| `Path` | `join(child: Str)` | `Path` |
| `Path` | `parent()` | `Option Path` |
| `List a` | `length()` | `Int` |

- `split` splits on literal text. An empty separator gives a list with the whole text.
  Empty parts stay, so `"a,b,".split(",")` has three items.
- `replace` replaces every occurrence of the literal text.
- `toInt()` is strict: no whitespace and no trailing text. Text that is not an integer
  gives `Option.None()`.
- `toString()` on a `Time` is UTC ISO-8601 text with second precision, such as
  `2026-12-15T13:52:21Z`. On a `Duration` it is `2d 3h 4m 5s`. Zero parts are left out,
  and a zero duration is `0s`.
- `join` resolves the child against the path and normalizes the result. An absolute child
  replaces the base.
- `parent()` gives `Option.None()` when the path has no parent, such as a bare name `a`.
- An `Option` result, such as the one from `toInt()` or `parent()`, is read with
  `match`.
- A field is not a call. `f.size` reads a field; `text.length()` calls. The check names
  the right form when the two are swapped.

### Match

`match` tests one value against patterns in order. The first pattern that fits runs its
body, and no other arm runs.

```text
match "42".toInt() {
  Some(n) -> n + 1,
  None -> 0
}
```

- Shape: `match value { pattern -> body, pattern -> body }`. A comma separates the arms,
  and a comma before `}` is allowed.
- The value is one value with its postfixes: a name, a call, a field, or a literal. Write
  `match (a + b) { ... }` with parentheses for a larger expression.
- `match` is an expression, so it works anywhere a value goes: `f(match x { ... })`.
- Every arm has the same type. That type is the type of the `match`.
- A name in a pattern is visible only in that arm.

| Pattern | Meaning |
| --- | --- |
| `_` | matches any value and binds nothing |
| `other` | a lowercase name binds the whole value |
| `"a"`, `1`, `-1`, `true`, `()` | a literal matches that value |
| `None`, `File`, `Directory` | a capital name matches that case |
| `Some(x)`, `Ok(text)`, `Err(e)` | a case with one name, or `_` |

- A name in a pattern that starts with a capital is a case. A lowercase name binds.
- The cases of `Option` are `Some(x)` and `None`. The cases of `Result` are `Ok(x)` and
  `Err(e)`, and `e` is an `FsError`. The cases of `FileKind` are `File` and
  `Directory`.
- The check requires every case, or an arm that fits every value:
  - `Option a`: `Some` and `None`.
  - `Result a e`: `Ok` and `Err`.
  - `FileKind`: `File` and `Directory`.
  - `Bool`: `true` and `false`.
  - `Unit`: `()`.
  - `Str`, `Int`, `List`, records, `File`: a catch-all arm such as `other -> ...` is
    needed.
- An arm after one that fits every value, or a repeated case, is an error: `this arm of
  "match" can never run`. A missing case is an error: `this match can miss None`.
- The effect of a `match` is the effect of its value and of every arm, because the
  analyzer cannot know which arm runs. At run time, only the chosen arm runs.

The language is called Juno. The implementation stays in Zeron, in `src/`.

## Deferred

These wait for a later version: modules, JSON output, groups or tags, a run history, and
pinned runs of an old script version.
