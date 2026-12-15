#!/usr/bin/env sh
# Builds a ready-to-run Juno package under build/juno and a tar.gz archive next to it.
# The package holds the program (lib/juno.jar), the Zeron runtime jars, the compiled
# Zeron standard library, and two launchers: bin/juno (POSIX) and bin/juno.cmd (Windows).
# Zeron is found from ZERON_HOME or from the zeron command on PATH.
set -eu

cd "$(dirname "$0")"

version=$(sed -n 's/^public fn programVersion(): String = "\(.*\)";$/\1/p' src/cli/version.zn)
if [ -z "$version" ]; then
    echo "error: cannot read the version from src/cli/version.zn" >&2
    exit 1
fi

if [ -n "${ZERON_HOME:-}" ]; then
    zeron_home=$ZERON_HOME
else
    zeron_bin=$(command -v zeron || true)
    if [ -z "$zeron_bin" ]; then
        echo "error: zeron is not on PATH; install Zeron 0.11.0 or set ZERON_HOME" >&2
        exit 1
    fi
    zeron_home=$(cd "$(dirname "$zeron_bin")/.." && pwd)
fi

zeron_lib="$zeron_home/lib"
index=""
for candidate in "$zeron_lib"/zeron-stdlib-index-*.jar; do
    if [ -f "$candidate" ]; then
        index=$(basename "$candidate")
        break
    fi
done
if [ ! -f "$zeron_lib/zeron.jar" ] || [ ! -d "$zeron_lib/stdlib" ] || [ -z "$index" ]; then
    echo "error: the Zeron runtime is incomplete under $zeron_lib; check ZERON_HOME ($zeron_home)" >&2
    exit 1
fi

./build.sh

stage=build/juno
rm -rf "$stage"
mkdir -p "$stage/bin" "$stage/lib"

manifest=build/manifest.txt
cat > "$manifest" <<EOF
Main-Class: juno
Class-Path: zeron.jar $index stdlib/
Implementation-Version: $version
EOF

jar --create --file "$stage/lib/juno.jar" --manifest "$manifest" \
    -C dist . -C java/classes .
rm -f "$manifest"

cp "$zeron_lib/zeron.jar" "$zeron_lib/$index" "$stage/lib/"
cp -R "$zeron_lib/stdlib" "$stage/lib/stdlib"
cp README.md "$stage/README.md"
cp -R docs "$stage/docs"

cat > "$stage/bin/juno" <<'EOF'
#!/usr/bin/env sh
# Runs the packaged Juno program. Needs Java 25 or later on PATH.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec java -jar "$here/../lib/juno.jar" "$@"
EOF
chmod +x "$stage/bin/juno"

cat > "$stage/bin/juno.cmd" <<'EOF'
@echo off
rem Runs the packaged Juno program. Needs Java 25 or later on PATH.
java -jar "%~dp0..\lib\juno.jar" %*
exit /b %ERRORLEVEL%
EOF

archive="build/juno-$version.tar.gz"
tar -czf "$archive" -C build juno

echo "package: $stage"
echo "archive: $archive"
