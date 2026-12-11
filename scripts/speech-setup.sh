#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
local_dir="$root/.local"
version=1.9.6
archive="$local_dir/whisper-v$version.tar.gz"
source_dir="$local_dir/whisper.cpp-$version"
model="$local_dir/models/ggml-base.bin"

mkdir -p "$local_dir/models"

verify() {
    printf '%s  %s\n' "$1" "$2" | /usr/bin/shasum -a 256 -c -
}

download() {
    local digest="$1" target="$2" url="$3"
    if [ -f "$target" ] && verify "$digest" "$target"; then
        return
    fi
    /usr/bin/curl --fail --location --silent --show-error --retry 2 --proto '=https' \
        --output "$target.partial" "$url"
    verify "$digest" "$target.partial"
    mv -f "$target.partial" "$target"
}

download 7ab15dc88022d2425ad94dcffd8abbf1b6d7018089b4e48d6b40780738e0b445 \
    "$archive" "https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v$version"
download 60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe \
    "$model" 'https://huggingface.co/ggerganov/whisper.cpp/resolve/fb5ed9369c26eaf08392504d8446da431e0fffb9/ggml-base.bin'

if command -v cmake >/dev/null; then
    cmake_command=(cmake)
elif command -v uv >/dev/null; then
    export UV_CACHE_DIR="$local_dir/uv-cache" UV_TOOL_DIR="$local_dir/uv-tools"
    cmake_command=(uv tool run --from 'cmake==4.3.0' cmake)
else
    printf '%s\n' 'Install CMake or uv, then rerun scripts/speech-setup.sh.' >&2
    exit 1
fi

/usr/bin/tar -xzf "$archive" -C "$local_dir"
"${cmake_command[@]}" -S "$source_dir" -B "$local_dir/whisper-build" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
    -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_BACKEND_DL=OFF \
    -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON \
    -DWHISPER_CURL=OFF -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_EXAMPLES=ON -DWHISPER_BUILD_SERVER=OFF
"${cmake_command[@]}" --build "$local_dir/whisper-build" --config Release --target whisper-cli -j 4
/usr/bin/install -m 755 "$local_dir/whisper-build/bin/whisper-cli" "$local_dir/whisper-cli"

printf '%s\n' "Offline speech helper: $local_dir/whisper-cli" "Multilingual model: $model"
