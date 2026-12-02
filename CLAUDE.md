# CLAUDE.md

## Project

ilibx is an i18n library for native apps (Rust, C/LVGL). It ports the logic of flutter_ilib v2.0 (Dart) to Rust so that native apps get the same locale-specific results (dates, numbers, time zones, …) as iLib and flutter_ilib. The design is in two documents: the HLD `docs/HLD_ilibx.ko.md` (goals, constraints BC/TC, requirements FR, quality attributes QA, components, design decisions AD) and the LLD `docs/LLD_ilibx.ko.md` (component internals, sequences, C ABI and `locale.bin` details, implementation rules). If this file and the design documents disagree, the design documents win; if the LLD and the HLD disagree, the HLD wins. IDs below are defined in the HLD.

Packages: `ilibx-core` (logic), `ilibx-ffi` (C ABI, built as the shared `libilibx.so`), `ilibx-rust` (safe wrapper for Rust apps), plus build tools `datagen` (locale JSON → `locale.bin`) and `ilibx-dump`.

### Rules that apply to every code change

- **Match flutter_ilib, not "correctness"** (BC02). The baseline is the flutter_ilib test expectations. When ported behavior looks wrong but matches flutter_ilib, keep it.
- **No ICU in any form** (TC01): no ICU4C, no ICU4X-family crates (including zerovec, yoke), no ICU bindings. `deny.toml` and `scripts/check-no-icu.sh` enforce this.
- **`ilibx-core` is `no_std` + `alloc`** (TC05). No files, mmap, time or threads there; it takes data only as `&[u8]`. OS work belongs in `ilibx-ffi`.
- **`ilibx-rust` must not have `ilibx-core` or `ilibx-ffi` as Cargo dependencies** (TC04). It still uses ilibx, but only at runtime: it declares the C functions and links to `libilibx.so` dynamically, so apps never contain the core logic.
- **The C ABI is the only public interface** (TC02, FR14): create/use/free functions, UTF-8 into caller-supplied buffers, numeric error codes, no callbacks, no panic across the boundary. Within a soname, do not change or remove existing C functions; add new ones. Changing or removing one requires a major soname bump (`libilibx.so.1` → `libilibx.so.2`) (HLD §5.4).
- **Minimum Rust 1.85, edition 2024** (TC06, provisional). Do not use features stabilized after 1.85. Follow the edition 2024 unsafe rules: `#[unsafe(no_mangle)]`, `unsafe extern "C" { ... }`, and `unsafe {}` blocks inside `unsafe fn`. New dependencies must support this version and `no_std` where needed (TC08); keep `Cargo.lock` pinned.
- **No JSON parsing on the device** (TC09). Only `datagen` reads JSON.
- Keep `unsafe` to the C ABI boundary and the mmap loader (QA05).

Undecided items are listed in HLD §7 and LLD §6 (open issues; the numbers are shared). Do not settle one silently in code; point it out and ask.

## Design documents

`docs/HLD_ilibx.ko.md` and `docs/LLD_ilibx.ko.md` (Korean) are the sources; `docs/HLD_ilibx.md` and `docs/LLD_ilibx.md` (English) are translated from them. Put each change at the right level: goals, constraints, requirements, component boundaries and design decisions go in the HLD; anything inside a component goes in the LLD.

Review proposals (`docs/API_proposal_ilibx.ko.md`, `docs/locale_data_lookup_proposal.ko.md`) are drafts: they never override the HLD or the LLD, and only agreed items move into them. They follow the same Korean-source, English-translation pairing as the HLD and the LLD.

The Korean editions are temporary. While a document is under review, both editions are kept, with the Korean file as the source. Once a document (the HLD, the LLD or a proposal) is settled, only the English edition is kept: delete the Korean file, drop the `translated-from` marker, and edit the English file directly from then on.

Never edit an English edition alone while its Korean source exists: apply any change, including English review feedback, to the Korean source first. Each English file's first line records the source version: `<!-- translated-from: <ko path> blob <id> -->`. Keep inline code ASCII-only (e.g. `<item>`, not `<항목>`); the sync check compares inline code verbatim.

### Whenever you edit a `docs/*.ko.md` that has an English edition

Update the English edition (same name without `.ko`) in the same turn, unasked (also if it is already behind):

1. Translate only what changed since the recorded blob (`git diff <blob> $(git hash-object <ko path>)`), keeping headings, anchors, table IDs, code and links identical.
2. Set the marker to the new blob id (first 12 characters).
3. Run `python3 tools/check_doc_sync.py <en path> <ko path>`; check numbers in prose by eye.
4. Summarize the English changes in Korean.
