# Juno

Juno is a small scripting language for file system work. You write short scripts that
move, rename, copy, read, and check files. You can also write logic on top of that work:
conditions, iteration over file lists with `map`, `filter`, and `fold`, and small
transformations.

One program holds the whole toolchain and the language runtime. The build contains the
scanner, parser, analyzer, interpreter, executor, catalog, and command-line front end.

Juno is written in Zeron.

## Motivation

1. **File system work with logic.** The main job is general file system work. The
   language exists so a script can decide what to do, not only repeat fixed commands.
2. **One program.** The scanner, the parser, the analyzer, and the interpreter ship
   together. A user installs one program and gets the language, the runtime, and the
   catalog. There is no separate compiler step and no toolchain to assemble.
3. **A central script catalog.** Scripts are registered. A user can ask which scripts
   exist, read what each one does, and run one. The catalog is part of the program, not a
   folder the user must remember.
4. **Small, pure, and pipeline oriented.** The language should stay small. Values do not
   change. Work is a chain of steps that pass a value from one step to the next. The
   shape of a script should show its data flow.

## Parts

| Part | Job | Status |
| --- | --- | --- |
| Scanner | Turns source text into tokens. | Implemented |
| Parser | Turns tokens into a syntax tree. | Implemented |
| Analyzer | Checks names, types, and effects before a script runs. | Implemented |
| Interpreter | Evaluates a checked script and builds a plan of file changes. | Implemented |
| Executor | Runs the plan against the disk. | Implemented |
| Host facades | Tiny Java bridge for host file facts, copy/move, hashing, and terminal detection. | Implemented |
| Catalog | Stores, lists, inspects, and runs scripts. | Implemented |
| Command line | Reads command-line arguments and dispatches catalog commands. | Implemented |

The planned path-conflict checks in the analyzer are not implemented yet.

## Status

Working prototype. The five-stage language pipeline, the plan executor, the catalog
store operations, the run pipeline, and the command-line front end are implemented and
tested. `src/juno.zn` reads the arguments and hands them to `cliMain`.

## Usage

```sh
juno add ./clean_logs.juno          # check the script and register it
juno list                           # show the scripts, badges, and state
juno show clean_logs                # description, params, footprints, source
juno run --dry-run clean_logs --dir ./logs --days 7
juno run clean_logs --dir ./logs --days 7
juno run clean_logs --help          # the script's params and defaults
juno remove clean_logs              # move it into the catalog's .removed/
juno verify                         # report catalog problems
juno refresh                        # rebuild metadata from the sources
juno version                        # print the program version
juno help run                       # one command's help
```

A param is a flag after the script name: `--days 7` or `--days=7`. Juno's own flags come
before the name, so `juno run --dry-run clean_logs --days 7` gives the script the flag
`--days`. The catalog root comes from `--root`, then `JUNO_HOME`, then `~/.juno`.

The [guide](docs/guide.md) walks through the language and the concepts.

## Exit status

| Code | Meaning | Examples |
| --- | --- | --- |
| 0 | Success | `--dry-run`, "nothing to do", `help` |
| 1 | Run failed | the executor stopped partway |
| 2 | Usage error | a bad flag, a bad param value, an unknown command |
| 3 | Script rejected | an analysis or evaluation error |
| 4 | Refused | no terminal to confirm, the user declined, a plan that the analysis did not predict |
| 5 | Catalog error | not found, a name collision, an invalid name, `verify` findings |

A usage error prints one line and a hint on stderr. Data a command produces goes to
stdout; diagnostics, warnings, and the confirmation prompt go to stderr.

## Editor support

[editors/vscode](editors/vscode/README.md) holds a small VS Code extension for `.juno`
files. It adds syntax highlighting, `--` comment toggling, and bracket behavior. Try it
from a checkout with `code --extensionDevelopmentPath=editors/vscode sample_scripts`.

## Documents

- [docs/](docs/README.md) - index of all documentation.
- [docs/guide.md](docs/guide.md) - the guide: what Juno is, its concepts, and a first script.
- [docs/language.md](docs/language.md) - language goals, the implemented surface, and deferred scope.
- [docs/architecture.md](docs/architecture.md) - the pipeline, the plan, the host boundary, and the command line.
- [docs/catalog.md](docs/catalog.md) - the catalog: how scripts are stored, found, and run.
- [docs/packaging.md](docs/packaging.md) - the package: what ships, what a user needs, and how to build it.
- [docs/grammar.ebnf](docs/grammar.ebnf) - the grammar the parser implements.

## Build

The project uses Zeron 0.11.0 and needs JDK 25 or later.

The interpreter needs four file facts that the Zeron standard library does not expose:
name, extension, size, and modification time. The executor needs copy and move. The catalog
needs a content hash and a terminal check. They get them through two small Java facades in
`java/juno/host/`, declared to Zeron in `src/juno/host/`.

Zeron does not compile Java sources, and its manifest has no pre-build hook.
`java-sources` only attaches them for editor navigation. Run the wrapper script for the
platform; it compiles the facades and then forwards to Zeron.

```sh
./build.ps1          # Windows PowerShell: compile facades, then zeron build
./build.ps1 test     # compile facades, then zeron test
./build.ps1 run      # compile facades, then zeron run
```

```sh
./build.sh           # POSIX: compile facades, then zeron build
./build.sh test      # compile facades, then zeron test
```

With no arguments, each script runs `zeron build`. Any argument is passed through to
`zeron`, so a command cannot skip the facade compile.

`zeron run` starts `main` in `src/juno.zn` but does not pass arguments through. To give
Juno arguments, build first and then start the built classes with `java`. Point the
classpath at the output folder, the facade classes, and the Zeron `lib` folder
(`<zeron-home>` is the folder that holds Zeron's `bin/` and `lib/`):

```sh
# POSIX
./build.sh
java -cp "dist:java/classes:<zeron-home>/lib/*" juno list
```

```powershell
# Windows PowerShell
./build.ps1
java -cp "dist;java/classes;<zeron-home>/lib/*" juno list
```

The wrapper scripts keep the Java surface from falling behind: every Zeron command
recompiles the tiny facades first. Juno code uses the Zeron standard library and the two
facades. The only Java it names directly is `java.lang.System`, for the clock, the user
home, and the error stream. The facades are called without `unsafe`.

The manifest is `zeron.toml`. The entry file is `src/juno.zn`.

## Packaging

[package.sh](package.sh) (POSIX) and [package.ps1](package.ps1) (Windows) build a
ready-to-run package under `build/juno/` and one archive next to it:
`build/juno-<version>.tar.gz` or `build/juno-<version>.zip`. The package holds
`lib/juno.jar`, the Zeron runtime jars, the compiled Zeron standard library, the docs,
and two launchers: `bin/juno` and `bin/juno.cmd`.

A user needs Java 25 or later on `PATH`, unpacks the archive, and runs `bin/juno` (or
`bin\juno.cmd`). Zeron and the JDK are not needed. `juno version` prints the program
version. See [docs/packaging.md](docs/packaging.md) for the full story.

## Documentation

The [guide](docs/guide.md) mirrors the shape of this file: a first script, the design
philosophy, the language features, the concepts, and how to get started.

The [architecture document](docs/architecture.md) covers the five stages, the plan, the
host boundary, and the command line.

The [catalog document](docs/catalog.md) covers names, storage, the metadata file, the
store operations, and the run pipeline.
