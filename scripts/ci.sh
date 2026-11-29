#!/bin/sh
# Runs CalcUI checks.
#
#   ./scripts/ci.sh
#
# The examples and the picture tools link SDL3. Windows takes it from the
# compiler's vendor directory, so they always run there. Linux and macOS
# need a system SDL3 and only check the examples when it is not installed.

set -e

DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$DIR/.." && pwd)
BIN="$ROOT/bin"

if ! command -v odin >/dev/null 2>&1; then
    echo "odin was not found. Put the Odin compiler on the PATH." >&2
    exit 1
fi

mkdir -p "$BIN"
cd "$ROOT"

# Determine executable extension.
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
        EXE_EXT=".exe"
        ;;
    *)
        EXE_EXT=""
        ;;
esac

# Whether the SDL3 examples and tools can be built here. CALCUI_CI_SDL3
# overrides the guess: 0 skips them, 1 runs them.
HAVE_SDL3=auto
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
        HAVE_SDL3=1
        #* SDL3.dll sits next to the compiler, and Windows looks for DLLs on
        #* PATH. The Accessibility tests and the picture tools load it when
        #* they run, so it has to be found before the first test.
        sdl3_dir=$(dirname "$(command -v odin)")/vendor/sdl3
        if [ -d "$sdl3_dir" ]; then
            PATH="$sdl3_dir:$PATH"
            export PATH
        else
            echo "SDL3.dll was not found in $sdl3_dir; tests that load it may not start." >&2
        fi
        ;;
    *)
        if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists sdl3; then
            HAVE_SDL3=1
        else
            HAVE_SDL3=0
        fi
        ;;
esac
if [ "${CALCUI_CI_SDL3:-}" = "0" ]; then
    HAVE_SDL3=0
elif [ "${CALCUI_CI_SDL3:-}" = "1" ]; then
    HAVE_SDL3=1
fi

echo
echo "== Checking src/GUI"
odin check src/GUI -no-entry-point

echo
echo "== Checking src/GUI/NodeGraph"
odin check src/GUI/NodeGraph -no-entry-point

echo
echo "== Checking src/Tests"
odin check src/Tests -no-entry-point

echo
echo "== Testing src/Tests"
CALCUI_BENCH_BUDGET=0 \
CALCUI_BENCH_OUTPUT=docs/other/internalbenchmarks.md \
CALCUI_BENCH_BUILD=minimal \
odin test src/Tests -define:ODIN_TEST_THREADS=1

echo
echo "== Testing src/GUI/Accessibility"
odin test src/GUI/Accessibility -define:ODIN_TEST_THREADS=1

echo
echo "== Checking examples/09_node_graph/blueprint"
odin check examples/09_node_graph/blueprint -no-entry-point

echo
echo "== Checking examples/09_node_graph/features"
odin check examples/09_node_graph/features -no-entry-point

echo
echo "== Checking src/Platform"
odin check src/Platform -no-entry-point

echo
echo "== Checking src/GUI/Accessibility"
odin check src/GUI/Accessibility -no-entry-point

echo
echo "== Checking src/Backend"
odin check src/Backend -no-entry-point

if [ "$HAVE_SDL3" = "1" ]; then
    echo
    echo "== Building the examples"
    for EXAMPLE in examples/*/; do
        [ -f "$EXAMPLE/main.odin" ] || continue

        NAME=$(basename "$EXAMPLE")

        echo "Building $NAME"
        odin build "$EXAMPLE" -out:"$BIN/$NAME$EXE_EXT"
    done

    echo
    echo "== Rendering a picture"
    SDL_VIDEODRIVER=dummy odin run tools/shot -- "$BIN/shot.png"

    if [ ! -s "$BIN/shot.png" ]; then
        echo "The picture was not written." >&2
        exit 1
    fi

    echo
    echo "== Rendering the node graph picture"
    SDL_VIDEODRIVER=dummy odin run tools/shot_node_graph -- "$BIN/shot_node_graph.png"

    if [ ! -s "$BIN/shot_node_graph.png" ]; then
        echo "The node graph picture was not written." >&2
        exit 1
    fi

    echo
    echo "== Rendering the SDF picture and checking its pixels"
    odin run tools/shot_sdf -- "$BIN/shot_sdf.ppm"

    if [ ! -s "$BIN/shot_sdf.ppm" ]; then
        echo "The SDF picture was not written." >&2
        exit 1
    fi

    odin run tools/shot_sdf -- verify
    odin run tools/shot_sdf -- parity
else
    echo
    echo "== Checking the examples"
    echo "SDL3 was not found, so the examples are checked but not built."
    for EXAMPLE in examples/*/; do
        [ -f "$EXAMPLE/main.odin" ] || continue

        NAME=$(basename "$EXAMPLE")

        echo "Checking $NAME"
        odin check "$EXAMPLE"
    done
fi

echo
echo "Passed: src/GUI and src/GUI/NodeGraph, src/Tests, src/GUI/Accessibility, the blueprint"
echo "package and the examples, src/Platform and src/Backend."
if [ "$HAVE_SDL3" = "1" ]; then
    echo "The examples were built and the three pictures were rendered."
fi
