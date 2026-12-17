#!/usr/bin/env bash
# Generates the locale JSON: the iLib JS locale data merged into one JSON file
# per locale level (root.json, ko.json, und-KR.json, ...), the input of datagen.
#
# Runs ilib-assemble --mergeJson --splitByLocale --compressed with the pinned
# versions in data/SOURCE and the inputs in data/assemble/, as flutter_ilib
# does (scripts/assemble_ilib/generate_locale_json.sh). Give --overlay to
# build the webOS edition.
#
# Provisional: the generation approach is under review (HLD §7 #17).
# How to use it, and how to raise the baseline: data/README.md.
#
# Usage: scripts/generate-locale-json.sh [options]
#   --overlay DIR        merge custom locale data from DIR (webOS edition);
#                        DIR mirrors the iLib locale data layout
#   --out DIR            output directory (default: build/locale-json/oss,
#                        or build/locale-json/custom with --overlay)
#   --ilib-path DIR      use an installed ilib package instead of
#                        build/assemble (its version must match data/SOURCE)
#   --assemble-path DIR  use an installed ilib-assemble package instead of
#                        build/assemble (its version must match data/SOURCE)
#   --compare DIR        after generating, check that the output is
#                        byte-identical to DIR (for example flutter_ilib's
#                        assets/locale)
#
# Needs Node.js and npm. Without --ilib-path / --assemble-path, the pinned
# packages are installed into build/assemble on first use (needs network).
set -euo pipefail

cd "$(dirname "$0")/.."
root="$(pwd)"

die() { echo "error: $*" >&2; exit 1; }
log() { echo "== $*"; }

overlay=""
out=""
ilib_path=""
assemble_path=""
compare=""
while (( $# )); do
    case "$1" in
        --overlay)       overlay="${2:?--overlay needs a directory}"; shift 2 ;;
        --out)           out="${2:?--out needs a directory}"; shift 2 ;;
        --ilib-path)     ilib_path="${2:?--ilib-path needs a directory}"; shift 2 ;;
        --assemble-path) assemble_path="${2:?--assemble-path needs a directory}"; shift 2 ;;
        --compare)       compare="${2:?--compare needs a directory}"; shift 2 ;;
        -h|--help)       sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
        *)               die "unknown option: $1 (see --help)" ;;
    esac
done

command -v node >/dev/null || die "node is required"

# Pinned versions and input provenance.
# shellcheck source=/dev/null
. "$root/data/SOURCE"
: "${ILIB_VERSION:?missing in data/SOURCE}" "${ILIB_ASSEMBLE_VERSION:?missing in data/SOURCE}"

inc="$root/data/assemble/ilib-inc.js"
locales="$root/data/assemble/locales.json"
[[ -f "$inc" && -f "$locales" ]] || die "missing inputs in data/assemble/"

pkg_version() { node -p "require('$1/package.json').version" 2>/dev/null || true; }

# Installs the pinned packages into build/assemble unless they are already there.
tools="$root/build/assemble"
install_tools() {
    local mods="$tools/node_modules"
    if [[ "$(pkg_version "$mods/ilib")" == "$ILIB_VERSION" &&
          "$(pkg_version "$mods/ilib-assemble")" == "$ILIB_ASSEMBLE_VERSION" ]]; then
        return
    fi
    command -v npm >/dev/null || die "npm is required to install the pinned packages"
    log "install ilib@$ILIB_VERSION ilib-assemble@$ILIB_ASSEMBLE_VERSION into build/assemble"
    mkdir -p "$tools"
    [[ -f "$tools/package.json" ]] ||
        echo '{"name":"ilibx-assemble-tools","private":true}' > "$tools/package.json"
    (cd "$tools" && npm install --no-audit --no-fund --ignore-scripts \
        "ilib@$ILIB_VERSION" "ilib-assemble@$ILIB_ASSEMBLE_VERSION")
}

if [[ -z "$ilib_path" || -z "$assemble_path" ]]; then
    install_tools
fi
ilib_path="$(realpath "${ilib_path:-$tools/node_modules/ilib}")"
assemble_path="$(realpath "${assemble_path:-$tools/node_modules/ilib-assemble}")"

# A different version gives different data, so refuse it.
v="$(pkg_version "$ilib_path")"
[[ "$v" == "$ILIB_VERSION" ]] ||
    die "ilib at $ilib_path is '$v', data/SOURCE pins $ILIB_VERSION"
v="$(pkg_version "$assemble_path")"
[[ "$v" == "$ILIB_ASSEMBLE_VERSION" ]] ||
    die "ilib-assemble at $assemble_path is '$v', data/SOURCE pins $ILIB_ASSEMBLE_VERSION"
# A source tree holds only pre-build fragments (.jf) and gives too few files.
[[ -f "$ilib_path/assemble.mjs" && -d "$ilib_path/locale" ]] ||
    die "$ilib_path is not an ilib release package (needs assemble.mjs and locale/)"

bin="$(node -p "const p=require('$assemble_path/package.json'); typeof p.bin==='string' ? p.bin : p.bin['ilib-assemble']")"
bin="$assemble_path/$bin"
[[ -f "$bin" ]] || die "ilib-assemble entry point not found: $bin"

overlay_arg=()
if [[ -n "$overlay" ]]; then
    [[ -d "$overlay" ]] || die "overlay directory not found: $overlay"
    overlay_arg=(--customLocalePath "$(realpath "$overlay")")
    out="${out:-$root/build/locale-json/custom}"
else
    out="${out:-$root/build/locale-json/oss}"
fi

log "assemble (ilib $ILIB_VERSION, ilib-assemble $ILIB_ASSEMBLE_VERSION${overlay:+, overlay $overlay})"
rm -rf "$out"
mkdir -p "$out"
out="$(realpath "$out")"
node "$bin" --mergeJson --splitByLocale --compressed \
    --ilibPath "$ilib_path" --ilibincPath "$inc" --localefile "$locales" \
    "${overlay_arg[@]}" "$out" >/dev/null

count="$(find "$out" -maxdepth 1 -name '*.json' | wc -l)"
(( count > 0 )) || die "ilib-assemble produced no files"
log "wrote $count files to ${out#"$root"/}"

if [[ -n "$compare" ]]; then
    if diff -rq "$out" "$compare" >/dev/null; then
        log "PASS: byte-identical to $compare"
    else
        diff -rq "$out" "$compare" | head -20 >&2
        die "output differs from $compare"
    fi
fi
