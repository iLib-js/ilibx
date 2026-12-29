# ilibx

iLib-compatible native i18n library, written in Rust.

ilibx gives native apps (Rust, C/C++, LVGL, and later others) the same
results as iLib (iLib JS) for the same locale and input. It has no
dependency on ICU (ICU4C, ICU4X or any ICU4X-project crate).

On a device there is exactly one copy of the library and one copy of the data:

```
/usr/lib/libilibx.so.1          shared library, C ABI (header: ilibx.h)
/usr/lib/libilibx_data.so       data library: locale data only, shared by all apps
```

`libilibx.so` links the data library dynamically, so the dynamic loader finds
and maps it when an app starts (HLD TC03).

> Status: skeleton only. No functionality yet; the data library is not built yet.

## Layout

| Path | What | Output |
|---|---|---|
| `crates/ilibx-core` | All i18n logic (ported from iLib JS). `no_std` + `alloc`, no OS access | linked into `libilibx.so` |
| `crates/ilibx-ffi` | C ABI entry point: exposes the C functions and converts values. No OS-specific code | `libilibx.so` (cdylib) |
| `crates/ilibx-<platform>` (planned, first `ilibx-linux`) | Platform layer: provides the locale data (from the data library) and values from the OS (system time zone, system locale) | linked into `libilibx.so`, one per build target |
| `crates/ilibx-rust` | Thin Rust API for Rust apps; calls `libilibx.so`. Holds no logic and does **not** have the core as a Cargo dependency | compiled into each Rust app |
| `include/` | C header `ilibx.h` (generated or hand-written: TBD, API proposal P10) | |
| `tools/datagen` | Build-time converter: locale data source → `locale.bin` (JSON in the flutter_ilib form, HLD BC04). The data library is built from `locale.bin`; the tool for that step is undecided (LLD §6 #24) | build machine only |
| `tools/ilibx-dump` | Prints the contents of a `locale.bin` | build machine only |
| `data/` | Locale data input: pinned versions (`SOURCE`) and the `ilib-assemble` inputs (`assemble/`). How to rebuild the data: `data/README.md` | generated JSON goes to `build/` (not committed) |
| `tests/` | Compatibility tests against iLib JS expected values (flutter_ilib expected values as a secondary check) | |
| `scripts/` | `check-no-icu.sh`, `generate-locale-json.sh` (runs ilib-assemble; see `data/README.md`) | |
| `docs/en/` | Design documents: HLD, LLD and review proposals (English) | |
| `docs/ko/` | Korean sources of the documents above (whether they are kept after review is undecided) | |
| `tools/check_doc_sync.py` | Checks that each English doc matches its Korean source and that links stay within one language | |
| `CLAUDE.md` | Rules for every code change and for editing the docs | |

## Prerequisites

- [rustup](https://rustup.rs). The pinned toolchain (see `rust-toolchain.toml`)
  is installed automatically on the first `cargo` command in this repository.
- `cargo-deny`, built with the latest stable toolchain. It is a host tool and is
  not bound by the project's minimum Rust version; without `+stable`, the pinned
  toolchain is used and recent releases may fail to build.

  ```sh
  cargo +stable install cargo-deny --locked
  ```

## Build

These are the checks CI runs (`.github/workflows/ci.yml`):

```sh
cargo fmt --all --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --locked
./scripts/check-no-icu.sh        # no ICU-related crates in the dependency graph
cargo deny check                 # licenses + banned crates (deny.toml)

# ilibx-core must stay no_std: build it for a target with no OS.
rustup target add thumbv7em-none-eabi
cargo build --locked -p ilibx-core --target thumbv7em-none-eabi
```

When you edit a document in `docs/`, CI (`.github/workflows/docs-sync.yml`)
also checks each English edition against its Korean source:

```sh
for ko in docs/ko/*.md; do
  python3 tools/check_doc_sync.py "docs/en/${ko#docs/ko/}" "$ko"
done
```

## Branches

`main` is the only long-lived branch, and releases are made from it. Create feature
branches from `main` and merge them back into `main` through a PR.

## C ABI conventions

- Functions are named `ilibx_*`, types `Ilibx*`. Strings are UTF-8.
- Results are written to a caller-supplied buffer. The return value is the
  full length needed (without NUL), or a negative error code (proposed;
  undecided in LLD §6 #12).
- Objects use `*_new` / use / `*_free`. No callbacks.
- Existing functions never change within a soname; changing or removing one
  bumps `libilibx.so.1` → `.so.2`.

## License

Apache-2.0. Locale data comes from iLib / CLDR (Unicode License).
