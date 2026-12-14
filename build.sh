#!/usr/bin/env sh
# Zeron has no pre-build hook, so compile the Java facades before every Zeron command.
# With no arguments this runs `zeron build`; otherwise it forwards the arguments, such as
# `./build.sh test` or `./build.sh run`.
set -eu

cd "$(dirname "$0")"
mkdir -p java/classes
javac -d java/classes java/juno/host/*.java

if [ "$#" -eq 0 ]; then
    set -- build
fi
exec zeron "$@"
