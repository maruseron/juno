# Juno

Juno is a small scripting language for file system work, bundled with a catalog that
keeps your scripts in one place. You write a short script, register it once, and run it
by name from anywhere, without hunting for the folder it lives in.

I built it because I kept having to flip a game between DX11 and DX12 by editing a config
file, and I wanted that to be one command. It grew a little from there.

```juno
script clean_logs "Delete logs older than N days"

param dir: Path = "."
param days: Int = 30

def stale(f: File) -> Bool =
  f.ext is "log" and f.modified < now() - days.days

dir |> files recursive = true |> filter stale |> map delete
```

```sh
juno add ./clean_logs.juno
juno run --dry-run clean_logs --dir ./logs --days 7    # see what it would do
juno run clean_logs --dir ./logs --days 7              # then do it
```

## What you get

- **A small language.** Values don't change and there are no loops. Scripts fits on one
  screen. You build transformation pipelines with `map`, `filter` and `fold`, and you branch with
  `if` and `match`. The ever-gracious pipe operator (`|>`) helps you with this.
- **Checked before it runs.** Names, types and effects are verified up front, so a typo
  can't leave you halfway through a delete.
- **Plans instead of side effects.** A step like `delete`, `write`, `copy` or `move`
  doesn't touch the disk. It adds an entry to a plan, and the plan runs after your script
  has finished thinking. By default, Juno will ask before it deletes anything.
- **Badges for what a script can do.** The analyzer works out whether a script reads,
  writes, moves or deletes, so `juno list` can warn you before you run something. You
  never write effects yourself; they're inferred by the static analyzer.
- **Single program.** The scanner, parser, analyzer, interpreter, executor and catalog all
  ship together. There's no separate compile step.

## Using it

```sh
juno add ./clean_logs.juno      # check the script and register it
juno list                       # scripts, badges, and whether their metadata is current
juno show clean_logs            # description, params, what it can touch, and the source
juno run clean_logs --help      # the script's own params and defaults
juno remove clean_logs          # moves it into the catalog's .removed/ folder
juno verify                     # report anything odd in the catalog
juno refresh                    # rebuild metadata from the stored sources
juno help run                   # help for one command
```

Script params are flags after the script's name: `--days 7` or `--days=7`. Juno's own
flags go *before* the name, so `juno run --dry-run clean_logs --days 7` passes `--days` to
the script and `--dry-run` to Juno.

When a plan would delete, move or overwrite something, `juno run` asks first. If there's
no terminal to answer, it refuses unless you pass `--yes`.

The catalog lives in `~/.juno` by default. Point it somewhere else with `JUNO_HOME` or
`--root`, in that order of increasing priority.

### Exit status

| Code | Meaning |
| --- | --- |
| 0 | Success, including `--dry-run`, "nothing to do" and `help` |
| 1 | The run failed partway |
| 2 | Usage error (bad flag, bad param value, unknown command) |
| 3 | The script was rejected by analysis or evaluation |
| 4 | Refused: no terminal to confirm, you declined, or the plan did something the analysis didn't predict |
| 5 | Catalog error (not found, name collision, invalid name, `verify` findings) |

Output you might want to pipe goes to stdout. Warnings, errors and the confirmation prompt
go to stderr.

## Install

Grab a package (I'll ship releases at some point?), unpack it, and run `bin/juno` (or
`bin\juno.cmd` on Windows). You only need Java 25 or later on your `PATH`. You don't
need Zeron or a JDK to *use* Juno.

To build a package yourself, see [docs/packaging.md](docs/packaging.md).

## Building from source

Juno is written in [Zeron](https://github.com/maruseron/zeron) and builds with Zeron
0.11.0 and JDK 25 or later.

The Zeron standard library doesn't expose a few things Juno needs: a file's size and
modification time, copy and move, a content hash, and a "is there a terminal?" check.
Those come from two tiny Java facades in `java/juno/host/`. Zeron has no pre-build hook,
so use the wrapper scripts, which compile the facades and then forward to `zeron`:

```sh
./build.sh            # POSIX: build
./build.sh test       # POSIX: run the tests
./build.ps1           # Windows PowerShell: build
./build.ps1 test      # Windows PowerShell: run the tests
```

`zeron run` doesn't pass arguments through, so to try the built program, start it with
`java` and point the classpath at the build output, the facade classes and Zeron's `lib`
folder:

```sh
java -cp "dist:java/classes:<zeron-home>/lib/*" juno list          # POSIX
java -cp "dist;java/classes;<zeron-home>/lib/*" juno list          # Windows
```

## Rough edges

Juno does what I wanted it to, and it has limits worth knowing about:

- **A plan isn't a transaction.** The executor stops at the first failing step. Steps that
  already ran stay done.
- **Overwrites aren't atomic.** A write over an existing file replaces it in place, so a
  crash in the middle can leave it truncated.
- **No path-conflict checks yet.** The analyzer doesn't catch a plan that writes the same
  file twice, or deletes something it later moves.

## Editor support

[editors/vscode](editors/vscode/README.md) has a small VS Code extension for `.juno` files:
syntax highlighting, `--` comment toggling and bracket handling. Try it from a checkout:

```sh
code --extensionDevelopmentPath=editors/vscode sample_scripts
```

`sample_scripts/` also has the script that started all this, `swap_to_dx11`.

## Docs

- [Guide](docs/guide.md): what Juno is, its ideas, and a first script
- [Language](docs/language.md): the implemented surface and what's deliberately left out
- [Architecture](docs/architecture.md): the five stages, the plan, the Java boundary, the CLI
- [Catalog](docs/catalog.md): names, storage, metadata, and the run pipeline
- [Packaging](docs/packaging.md): what ships and how to build it
- [Grammar](docs/grammar.ebnf): the grammar the parser implements
