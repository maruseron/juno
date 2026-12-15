# Packaging

Juno ships as one folder. The folder holds the program, its runtime, and two launchers.
A user unpacks the folder and runs `bin/juno` (POSIX) or `bin\juno.cmd` (Windows). No
other step is needed.

## What the package holds

```text
juno/
  bin/juno                       POSIX launcher
  bin/juno.cmd                   Windows launcher
  lib/juno.jar                   the program: analyzer, interpreter, executor, catalog,
                                 command line, and the two host facades
  lib/zeron.jar                  the Zeron runtime
  lib/zeron-stdlib-index-*.jar   the Zeron standard library index
  lib/stdlib/                    the compiled Zeron standard library
  README.md
  docs/                          these documents
```

Each launcher starts `java -jar ../lib/juno.jar`. The jar manifest names the other `lib`
entries on its class path, so the launchers need no path setup. `juno version` prints the
program version, and the jar manifest carries the same text as `Implementation-Version`.

## What a user needs

- Java 25 or later on `PATH`. A runtime is enough. Zeron and the JDK are not needed.
- Nothing else. The first command that writes creates the catalog at `~/.juno`, or
  `JUNO_HOME`, or the folder `--root` names.

## Install and upgrade

1. Unpack `juno-<version>.zip` (Windows) or `juno-<version>.tar.gz` (POSIX) into a folder
   you choose. The archive holds a single `juno/` folder.
2. Run `juno/bin/juno`, or add `juno/bin` to `PATH`. On Windows, add `juno\bin` to `PATH`
   or call `juno\bin\juno.cmd`.
3. To upgrade, replace the `juno/` folder. The catalog stays. Script metadata carries the
   analyzer version: when a newer program reads older metadata, the row shows
   `(meta rebuilt)` or `(stale)`, and `juno refresh` rebuilds it. A catalog with a newer
   format is refused, not damaged.

The language, the runtime, and the catalog ship in one version. There is no compiler and
runtime pair to match, and no script build step to repeat after an upgrade.

## Build a package

Both scripts compile the Java facades, run `zeron build`, and assemble `build/juno/`.
They then write one archive next to it:

- `./package.sh` writes `build/juno-<version>.tar.gz`.
- `./package.ps1` writes `build/juno-<version>.zip`.

Both scripts need Zeron 0.11.0 and JDK 25 or later. They find Zeron from `ZERON_HOME`,
then from the `zeron` command on `PATH`. The Zeron jars and the compiled standard library
are copied from that Zeron install, so the package matches the compiler that built it.

Both archives use `/` as the path separator and hold one `juno/` folder. The launchers
read only the folder that holds the package, so the folder may move and may be unpacked
anywhere. `build/` is output, not source.

## Version

The version lives in one place: `src/cli/version.zn`. Both package scripts and
`juno version` read that line. The archive name follows it.

The catalog format has its own number, separate from the program version (see
[catalog.md](catalog.md)). A new program version that reads the same format uses the
existing catalog without a rebuild.

## Open questions

- Code signing and a checksum file: not decided.
- An installer (MSI, deb, rpm): not planned for now.
- A self-contained runtime image so the user needs no Java install: possible later; it
  makes the package much larger.
