#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
fixtures="$root/.local/speech-fixtures"
prompt='Namaskar. Mujhe baarish pasand magar weather report uncertain lagti. Udhar dekho. Please bring an umbrella.'
profile='(version 1)(allow default)(deny network*)'

if [ "$#" -eq 0 ]; then
    set -- "$root/.local/models/ggml-base.bin"
fi
for model in "$@"; do
    for fixture in mixed mixed2; do
        for language in auto hi; do
            for variant in plain prompted; do
                options=(-l "$language")
                if [ "$variant" = prompted ]; then options+=(--prompt "$prompt"); fi
                printf '\n%s | %s | %s | %s\n' "$(basename "$model")" "$fixture" "$language" "$variant"
                TMPDIR="$fixtures" /usr/bin/sandbox-exec -p "$profile" "$root/.local/whisper-cli" \
                    -m "$model" -f "$fixtures/$fixture.wav" -t 4 \
                    -np -otxt -of - "${options[@]}" 2>/dev/null
            done
        done
    done
done
