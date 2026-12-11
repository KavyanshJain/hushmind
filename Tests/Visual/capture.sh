#!/bin/zsh
set -euo pipefail
cd -- "${0:A:h}/../.."

binary="$PWD/.build/visual-fixture/HushmindVisualFixture.app/Contents/MacOS/HushmindVisualFixture"
work="$(mktemp -d "$PWD/.build/visual-fixture/run.XXXXXX")"
result="$PWD/docs/screenshots"
pid=""
mkdir -p "$result"
trap '[[ -z "$pid" ]] || kill "$pid" 2>/dev/null || true' EXIT INT TERM

wait_for() {
    for i in {1..70}; do
        [[ -f "$1" ]] && return 0
        sleep 0.1
    done
    echo "Visual fixture did not report $1" >&2
    return 1
}

command_for() {
    printf '%s\n' "$1" > "$run/command.pending"
    mv "$run/command.pending" "$run/command"
}

capture() {
    local target="$result/$2.png"
    /usr/sbin/screencapture -x -o -l "$(<"$run/$1")" "$target"
    [[ -s "$target" ]]
}

for mode in light dark accessibility persistence; do
    run="$work/$mode"
    mkdir -p "$run"
    HUSHMIND_VISUAL_MODE="$mode" HUSHMIND_VISUAL_OUTPUT="$run" "$binary" > "$run/log" 2>&1 &
    pid=$!
    if [[ "$mode" == "persistence" ]]; then
        wait "$pid"
        pid=""
        if [[ -f "$run/failure" ]]; then
            cat "$run/failure" >&2
            exit 1
        fi
        cat "$run/persistence"
        echo
        continue
    fi
    wait_for "$run/journal"
    capture journal "journal-$mode"
    command_for open
    wait_for "$run/recorder"
    if [[ "$mode" == "light" ]]; then
        sleep 0.3
        capture recorder "recorder-ready-light"
    fi
    command_for record
    wait_for "$run/recorded"
    sleep 1.9
    if [[ "$(<"$run/recorded")" != keyboard ]]; then
        echo "Recorder did not react to Return in $mode." >&2
        exit 1
    fi
    capture recorder "recorder-$mode"
    command_for pause
    wait_for "$run/paused"
    [[ "$(<"$run/paused")" == keyboard ]]
    if [[ "$mode" == "dark" ]]; then
        capture recorder "recorder-paused-dark"
    fi
    command_for save
    wait_for "$run/saved"
    [[ "$(<"$run/saved")" == keyboard ]]
    if [[ "$mode" == "light" ]]; then
        command_for settle
        wait_for "$run/settling"
        sleep 1
        top -l 6 -s 1 -stats pid,command,cpu -pid "$pid" > "$work/idle-cpu.txt"
    fi
    command_for quit
    wait "$pid"
    pid=""
    echo "$mode: Return, Command-P, and Command-Return handled by native controls."
done

echo "Visual fixture results at $work"
