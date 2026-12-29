# CLAUDE.md

## Project

ilibx is an i18n library for native apps (Rust, C/LVGL). It ports the logic of iLib JS (v15.0.0) to Rust so that native apps get the same locale-specific results (dates, numbers, time zones, …) as iLib. flutter_ilib, which ports the same version, is a secondary reference when porting. The design is in two documents: the HLD `docs/ko/HLD_ilibx.md` (goals, constraints BC/TC, requirements FR, quality attributes QA, components, design decisions AD) and the LLD `docs/ko/LLD_ilibx.md` (component internals, sequences, C ABI and `locale.bin` details, implementation rules). If this file and the design documents disagree, the design documents win; if the LLD and the HLD disagree, the HLD wins. IDs below are defined in the HLD.

Packages: `ilibx-core` (logic), `ilibx-ffi` (C ABI, built as the shared `libilibx.so`), `ilibx-<platform>` (platform layer: values from the OS; first `ilibx-linux`, not created yet), `ilibx-rust` (safe wrapper for Rust apps), plus build tools `datagen` (locale JSON → `locale.bin`) and `ilibx-dump`. On the device, the contents of `locale.bin` are installed as the data library `libilibx_data.so`, which `libilibx.so` links dynamically (HLD TC03; not built yet, details in LLD §6 #24).

### Rules that apply to every code change

- **Match iLib JS, not "correctness"** (BC02). The baseline is the iLib JS test expectations for features within the native API scope (HLD §3.2). The flutter_ilib expectations are a secondary check; where they differ, iLib JS wins, except where webOS custom data differs from the iLib JS data, which only flutter_ilib has expectations for. When ported behavior looks wrong but matches iLib JS, keep it.
- **No ICU in any form** (TC01): no ICU4C, no ICU4X-family crates (including zerovec, yoke), no ICU bindings. `deny.toml` and `scripts/check-no-icu.sh` enforce this.
- **`ilibx-core` is `no_std` + `alloc`** (TC05). No files, mmap, time or threads there; it takes data only as `&[u8]`. OS work belongs in the platform package (`ilibx-<platform>`), not in `ilibx-ffi` or a language binding (HLD §5.1). Its interface is undecided (LLD §6 #23).
- **`ilibx-rust` must not have `ilibx-core`, `ilibx-ffi` or a platform package as Cargo dependencies** (TC04). It still uses ilibx, but only at runtime: it declares the C functions and links to `libilibx.so` dynamically, so apps never contain the core logic.
- **The C ABI is the only public interface** (TC02, FR14): create/use/free functions, UTF-8 into caller-supplied buffers, numeric error codes, no callbacks, no panic across the boundary. Within a soname, do not change or remove existing C functions; add new ones. Changing or removing one requires a major soname bump (`libilibx.so.1` → `libilibx.so.2`) (HLD §5.4).
- **Minimum Rust 1.85, edition 2024** (TC06). Do not use features stabilized after 1.85. Follow the edition 2024 unsafe rules: `#[unsafe(no_mangle)]`, `unsafe extern "C" { ... }`, and `unsafe {}` blocks inside `unsafe fn`. New dependencies must support this version and `no_std` where needed (TC08); keep `Cargo.lock` pinned.
- **No JSON parsing on the device** (TC09). Only `datagen` reads JSON.
- Keep `unsafe` to the C ABI boundary (`ilibx-ffi`, `ilibx-rust`) and the data references and OS calls in the platform package (QA05).

Undecided items are listed in HLD §7 and LLD §6 (open issues; the numbers are shared). Do not settle one silently in code; point it out and ask.

## Branches

`main` is the only long-lived branch, and releases are made from it. Create feature branches from `main` and open PRs against `main`. Do not add a separate integration branch such as `develop`.

## Design documents

Korean documents follow the writing rules in `docs/writing_guide_ko.md` (style, terms, expressions). When a review settles a new wording rule, add it there. That file is Korean-only and sits outside `docs/ko/`, so it has no English edition. English editions follow `docs/writing_guide_en.md` (translation, phrasing, terms), which is English-only in the same way; add new English wording rules there.

Each language has its own directory with the same file names: `docs/ko/` (Korean) and `docs/en/` (English). `docs/ko/HLD_ilibx.md` and `docs/ko/LLD_ilibx.md` are the sources; `docs/en/HLD_ilibx.md` and `docs/en/LLD_ilibx.md` are translated from them. Put each change at the right level: goals, constraints, requirements, component boundaries and design decisions go in the HLD; anything inside a component goes in the LLD.

Review proposals (`docs/ko/API_proposal_ilibx.md`, `docs/ko/locale_data_lookup_proposal.md`) are drafts: they never override the HLD or the LLD, and only agreed items move into them. They follow the same Korean-source, English-translation pairing as the HLD and the LLD.

Links between documents use the bare file name (`LLD_ilibx.md#detailed-design`), so they read the same in both editions and stay inside the same language. Only the note at the top of each file links to its other edition (`../en/...`, `../ko/...`). The sync check fails on a link into the other language's directory or a broken link.

While a document is under review, both editions are kept, with the Korean file as the source. Whether the Korean editions are kept after review, and which language is the source if they are, is undecided; do not settle it on your own. If a Korean edition is dropped: delete `docs/ko/<name>.md`, and in `docs/en/<name>.md` drop the `translated-from` marker and the note linking to the Korean edition; edit the English file directly from then on. `docs/en/` stays where it is even if `docs/ko/` becomes empty; do not move the English files back to `docs/`.

Never edit an English edition alone while its Korean source exists: apply any change, including English review feedback, to the Korean source first. The one exception is an English-only wording fix (grammar, word choice, literal phrasing) that leaves the meaning of the Korean source unchanged: make it in the English file alone, keep the marker as it is, and list the fixes for the user. Each English file's first line records the source version: `<!-- translated-from: <ko path> blob <id> -->`. Keep inline code ASCII-only (e.g. `<item>`, not `<항목>`); the sync check compares inline code verbatim.

### Whenever you edit a `docs/ko/*.md` that has an English edition

Update the English edition (the same file name under `docs/en/`) in the same turn, unasked (also if it is already behind):

1. Translate only what changed since the recorded blob (`git diff <blob> $(git hash-object -w <ko path>)`; `-w` stores the current file as a blob so that `git diff` can read it), keeping headings, anchors, table IDs, code and links identical.
2. Set the marker to the new blob id (first 12 characters).
3. Run `python3 tools/check_doc_sync.py <en path> <ko path>`; check numbers in prose by eye.
4. Summarize the English changes in Korean.
