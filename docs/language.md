# Language

## Status

The scanner, parser, analyzer, interpreter, and executor are implemented. The catalog and
command-line front end are not, so a user cannot yet register or run a script through Juno.
The language surface below is the implemented first slice, except where a point is marked
planned.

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
  [grammar.ebnf](grammar.ebnf).
- **Two error types.** `Result a FsError` for a file step that can fail, and `Option a`
  for a value that may be missing. There is no nullable type.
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
- **Local values.** `let name = expr in body` names a value inside a function.
- **Short functions.** `\x -> expr`, or `\x, y -> expr`. The types come from the place
  where the function is used.
- **Records.** `{ path: Path, size: Int }` is a type, `{ path = p, size = 3 }` is a
  value, and `.size` reads a field.
- **Loops.** There is no loop statement. `map`, `filter`, and `fold` iterate. `fold` is
  the general form.
- **Params from the command line.** Each flag names a param: `--days 7` or `--days=7`
  sets `days`. A `Bool` param uses the bare `--name` for true and `--name=false` for
  false. An unknown, repeated, or missing required flag is an error that names the param.
  Integer text is strict: a sign is allowed, but overflow, whitespace, and trailing junk
  are not. A `Path` argument resolves against the directory the user ran the command in,
  not the catalog.
- **Required params.** A param with no default must be supplied. A param with a default
  may be omitted. `--help` is handled before binding, so it works with missing required
  params.
- **Command flags.** `--yes`, `--dry-run`, and `--help` belong to the run command, not to
  a script. A script param may not use those names.
- **Output (planned).** `run` prints a value as text. A list prints one item per line. A
  record prints one `field: value` per line.
- **One script is one unit.** A script cannot call another script.
- **File name (planned).** A script is a `<name>.juno` file. The file name is the script
  name.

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

The language is called Juno. The implementation stays in Zeron, in `src/`.

## Deferred

These wait for a later version: modules, JSON output, groups or tags, a run history, and
pinned runs of an old script version.
