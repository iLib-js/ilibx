#!/usr/bin/env bash
# Sharing PoC (HLD §5.3, LLD §5.3): checks that two Rust apps built with
# ilibx-rust share one libilibx.so.1.
#
#   1. Each app's dynamic dependencies (NEEDED) include libilibx.so.1.
#   2. No app contains core symbols (ilibx_core, ilibx_* definitions).
#   3. Both running apps map the same libilibx.so.1 file (same device and
#      inode), and the PSS of its code shows that the pages are shared.
#
# Sharing of the data library (libilibx_data.so) is not checked yet: it is
# added together with the first C function that reads locale data.
#
# Usage: scripts/poc-check-sharing.sh [--release]
# Linux only (reads /proc). Exits non-zero if a check fails.
set -euo pipefail

cd "$(dirname "$0")/.."

profile=debug
cargo_flags=()
if [[ "${1:-}" == "--release" ]]; then
    profile=release
    cargo_flags=(--release)
fi

target="target/$profile"
stage="target/poc-sharing"
apps=(app_a app_b)
fail=0

pass() { echo "  PASS  $*"; }
bad() { echo "  FAIL  $*"; fail=1; }

echo "== build ($profile)"
# ilibx-ffi first: ilibx-rust links to its output but has no Cargo
# dependency on it (TC04), so Cargo does not order them.
cargo build --locked -q "${cargo_flags[@]}" -p ilibx-ffi
cargo build --locked -q "${cargo_flags[@]}" -p ilibx-rust --examples

# Stage the library under its soname, as it would be installed on a device.
rm -rf "$stage"
mkdir -p "$stage/lib"
cp "$target/libilibx.so" "$stage/lib/libilibx.so.1"
lib="$(realpath "$stage/lib/libilibx.so.1")"

echo "== 1. NEEDED"
for app in "${apps[@]}"; do
    bin="$target/examples/$app"
    if readelf -d "$bin" | grep -q 'NEEDED.*\[libilibx\.so\.1\]'; then
        pass "$app needs libilibx.so.1"
    else
        bad "$app does not need libilibx.so.1"
    fi
done

echo "== 2. no core in the app"
for app in "${apps[@]}"; do
    bin="$target/examples/$app"
    # Core symbols (mangled names contain the crate name) or a definition of
    # any exported C function would mean the core was linked in statically.
    core_syms="$(nm "$bin" | grep -c 'ilibx_core' || true)"
    defined="$(nm --defined-only "$bin" | grep -cE ' ilibx_[a-z_]+$' || true)"
    if [[ "$core_syms" == 0 && "$defined" == 0 ]]; then
        pass "$app has no ilibx_core symbols and defines no ilibx_* function"
    else
        bad "$app: $core_syms ilibx_core symbols, $defined ilibx_* definitions"
    fi
done

echo "== 3. shared mapping"
pids=()
outs=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; }
trap cleanup EXIT

for app in "${apps[@]}"; do
    out="$stage/$app.out"
    LD_LIBRARY_PATH="$stage/lib" "$target/examples/$app" 60 > "$out" 2>&1 &
    pids+=("$!")
    outs+=("$out")
done

for i in "${!apps[@]}"; do
    for _ in $(seq 100); do
        grep -q '^ready$' "${outs[$i]}" 2>/dev/null && break
        kill -0 "${pids[$i]}" 2>/dev/null || break
        sleep 0.1
    done
    if ! grep -q '^ready$' "${outs[$i]}"; then
        bad "${apps[$i]} did not start:"
        sed 's/^/        /' "${outs[$i]}"
        exit 1
    fi
    echo "  ${apps[$i]}: $(head -1 "${outs[$i]}")"
done

# Prints "dev inode" of the mapping of file $2 in process $1.
map_id() { awk -v f="$2" '$6 == f { print $4, $5; exit }' "/proc/$1/maps"; }

# Prints "rss_kb pss_kb" summed over the code (r-xp) mappings of file $2 in
# process $1. Writable and relocated segments are private to each process
# by design, so only the code is expected to be shared.
map_mem() {
    awk -v f="$2" '
        /^[0-9a-f]+-[0-9a-f]+ / { cur = ($6 == f && $2 == "r-xp") }
        cur && $1 == "Rss:" { rss += $2 }
        cur && $1 == "Pss:" { pss += $2 }
        END { print rss + 0, pss + 0 }' "/proc/$1/smaps"
}

ids=()
for i in "${!apps[@]}"; do
    ids+=("$(map_id "${pids[$i]}" "$lib")")
done
if [[ -n "${ids[0]}" && "${ids[0]}" == "${ids[1]}" ]]; then
    pass "both apps map the same libilibx.so.1 (dev:inode ${ids[0]// /:})"
else
    bad "libilibx.so.1 mappings differ: '${ids[0]}' vs '${ids[1]}'"
fi
for i in "${!apps[@]}"; do
    read -r rss pss < <(map_mem "${pids[$i]}" "$lib")
    echo "        ${apps[$i]} libilibx.so.1 code: Rss ${rss} kB, Pss ${pss} kB"
    # Two processes sharing the code pages each get about half of them.
    if (( rss == 0 || pss * 10 > rss * 7 )); then
        bad "${apps[$i]} libilibx.so.1: code pages are not shared"
    fi
done

if (( fail )); then
    echo "== RESULT: FAIL"
    exit 1
fi
echo "== RESULT: PASS"
