#!/usr/bin/env bash

set -euo pipefail

readonly version=v10.3.0
# shellcheck disable=SC2034
readonly darwin_amd64_sha=3a1d2225c7f7c98a0056b854b6bb7dd284d26dc100f49ccdbbc3a68365fcf38c
# shellcheck disable=SC2034
readonly darwin_arm64_sha=acd6c073fe7fba522e01493d624bef9ce10fb9792fc49edf8447a8e17983b2ac
# shellcheck disable=SC2034
readonly linux_amd64_sha=5593d3228f4b1d81a43d6f9672dccd9c09bb760352e5c990250475f03f541e0a
# shellcheck disable=SC2034
readonly linux_arm64_sha=fd1aac1714bd0beb9a905b780151e305ec550f0acf2e039677015f06703dea25
# shellcheck disable=SC2034
readonly windows_amd64_sha=65e88c94e1c332d7db7853f8c6e017af70970d732eaa0df5062af4e2992fbab3
# shellcheck disable=SC2034
readonly windows_arm64_sha=bfe33b852eec55b5e2903effb036d78cd10c3e5dd070376ad9434719eef1f6de

os=linux
extension=""
if [[ $OSTYPE == darwin* ]]; then
  os=darwin
elif [[ $OSTYPE == msys* || $OSTYPE == cygwin* || $OSTYPE == win32 ]]; then
  os=windows
  extension=".exe"
fi

arch=amd64
if [[ $(uname -m) == arm64 ]] || [[ $(uname -m) == aarch64 ]]; then
  arch=arm64
fi

readonly filename=buildifier-$os-${arch}${extension}
readonly default_base_url=https://github.com/bazelbuild/buildtools/releases/download/$version
readonly binary_dir="${XDG_CACHE_HOME:-$HOME/.cache}"/pre-commit/buildifier/$os-$arch-$version/buildifier
readonly binary=$binary_dir/buildifier-$1
shift

# Parse --buildifier-base-url argument if present.
base_url_arg=""
buildifier_args=()
for arg in "$@"; do
  if [[ $arg == --buildifier-base-url=* ]]; then
    base_url_arg="${arg#--buildifier-base-url=}"
  else
    buildifier_args+=("$arg")
  fi
done
# Replace positional args with filtered args (handles empty array safely with set -u).
set -- ${buildifier_args[@]+"${buildifier_args[@]}"}

readonly base_url=${base_url_arg:-${BUILDIFIER_BASE_URL:-$default_base_url}}
readonly url=$base_url/$filename

# Unset DISPLAY to prevent deprecation warning about selecting
# diff program via environment variables. WSL always sets DISPLAY.
unset DISPLAY

if [[ -x "$binary" ]]; then
  exec "$binary" "$@"
fi

readonly sha_accessor=${os}_${arch}_sha
readonly sha="${!sha_accessor}"

mkdir -p "$binary_dir"
# Create tmp_binary in the same directory as binary to make mv atomic.
tmp_binary="$(mktemp --tmpdir="$binary_dir")"
trap 'rm -f "$tmp_binary"' EXIT

download() {
  if which wget &> /dev/null; then
    wget --retry-connrefused --quiet --output-document "$2" "$1"
  else
    curl --fail --location --retry 5 --retry-connrefused --silent --output "$2" "$1"
  fi
}

if ! download "$url" "$tmp_binary"; then
  echo "error: failed to download buildifier" >&2
  exit 1
fi

shabin=shasum
if ! command -v "$shabin" >/dev/null; then
  shabin=sha256sum
fi

if echo "$sha  $tmp_binary" | $shabin --check --status; then
  chmod +x "$tmp_binary"
  mv "$tmp_binary" "$binary"
  exec "$binary" "$@"
else
  echo "error: buildifier sha mismatch" >&2
  rm -f "$binary"
  exit 1
fi
