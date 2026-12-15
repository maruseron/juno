# Juno

Juno is a small scripting language for file system work. You write short scripts that
move, rename, copy, read, and check files. You can also write logic on top of that work:
conditions, loops over file lists, and small transformations.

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

## Documents

- [docs/](docs/README.md) - index of all documentation.
- [docs/language.md](docs/language.md) - language goals, the implemented surface, and deferred scope.
- [docs/architecture.md](docs/architecture.md) - the pipeline, the plan, the host boundary, and the planned command line.
- [docs/catalog.md](docs/catalog.md) - the catalog: how scripts are stored, found, and run.

## Build

The project uses Zeron 0.11.0 and needs JDK 25 or later.

The interpreter needs four file facts that the Zeron standard library does not expose:
name, extension, size, and modification time. The executor needs copy and move. The catalog
needs session facts and content hashing. They get them through small Java facades in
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

`zeron run` starts `main` in `src/juno.zn`. It does not pass arguments through, so to
give Juno arguments, build first and then start the built classes with `java`.

The scripts keep the Java surface from falling behind: every Zeron command recompiles the
tiny facades first. Juno code otherwise uses only Zeron and the standard library. The
facades are called without `unsafe`; Juno never reaches a general Java API.

The manifest is `zeron.toml`. The entry file is `src/juno.zn`.
