#!/usr/bin/env bash
# Builds the IShell.TextKit QML plugin (real rich-text formatting for TextEdit). Needs cmake, g++, qt6-declarative headers.
# Output: lib/ishell-textkit/build/qml/IShell/TextKit (add lib/ishell-textkit/build/qml to QML_IMPORT_PATH; ishell-textedit does it).
set -e
D=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
cmake -S "$D/lib/ishell-textkit" -B "$D/lib/ishell-textkit/build" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$D/lib/ishell-textkit/build" 2>&1 | tail -3
ls "$D/lib/ishell-textkit/build/qml/IShell/TextKit"
