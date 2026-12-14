# Juno

Juno is a small scripting language for file system work. You write short scripts that
move, rename, copy, read, and check files. You can also write logic on top of that work:
conditions, loops over file lists, and small transformations.

One program is the whole toolchain and the whole library. It contains the scanner, the
parser, the analyzer, and the interpreter. It also keeps a catalog of your scripts, so
you can list them, inspect them, and run them from one place.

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

## Planned parts

| Part | Job | Status |
| --- | --- | --- |
| Scanner | Turns source text into tokens. | Planned |
| Parser | Turns tokens into a syntax tree. | Planned |
| Analyzer | Checks names, types, and effects before a script runs. | Planned |
| Interpreter | Builds a plan of file changes from the syntax tree. | Planned |
| Executor | Runs the plan against the disk. | Planned |
| Catalog | Stores, lists, inspects, and runs scripts. | Planned |
| Command line | The user's entry point to the catalog and the interpreter. | Planned |

## Status

Design stage. The repository holds documentation only, and the first version is defined
but not written. The syntax is settled for that version and can still change. See
[docs/language.md](docs/language.md) for what the first version has, and what waits.

## Documents

- [docs/](docs/README.md) - index of all documentation.
- [docs/language.md](docs/language.md) - language goals, planned surface, open questions.
- [docs/architecture.md](docs/architecture.md) - the stages, the plan, and the command line.
- [docs/catalog.md](docs/catalog.md) - how scripts are stored, found, and run.

## Build

The project uses Zeron 0.11.0 and needs JDK 25 or later.

The interpreter needs four file facts that the Zeron standard library does not expose:
name, extension, size, and modification time. The executor needs copy and move. Both get
them through one small Java facade,
`java/juno/host/HostFiles.java`, declared to Zeron in
`src/juno/host/host_files.zn`. Zeron does not compile Java sources: `java-sources` only
attaches them for editor navigation, so compile the facade before building the project.

```sh
javac -d java/classes java/juno/host/HostFiles.java
zeron build   # compile to dist/
zeron run     # compile and launch
zeron test    # compile and run the tests
```

This extra step is the known weak spot in Zeron's build process. The Java surface stays
deliberately tiny so the step stays small, and the interpreter otherwise uses only Zeron
and the standard library. The facade is called without `unsafe`; the interpreter never
reaches a general Java API.

The manifest is `zeron.toml`. The entry file is `src/juno.zn`.
