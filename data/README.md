# data

Locale data input for ilibx.

> The locale JSON is generated with `ilib-assemble` (HLD BC04). Whether the
> generated JSON is committed is still open (LLD §6 #16).

## Contents

| Path | Content |
|---|---|
| `SOURCE` | Pinned versions of the npm packages `ilib` and `ilib-assemble`, and the flutter_ilib commit the inputs were copied from (HLD BC04). The locale JSON generation script reads the versions from here |
| `assemble/ilib-inc.js` | Data type list: the iLib modules whose data goes into the JSON. Copied from flutter_ilib, never edited by hand |
| `assemble/locales.json` | Locale list. Copied from flutter_ilib, never edited by hand |

The generated JSON is not stored in the repository for now; whether to commit
it is undecided (LLD §6 #16). It is written to `build/` (ignored by git), and the
locale JSON generation script can recreate it at any time.

## How the data is made

```
iLib JS data (npm ilib) [+ overlay, webOS edition only]
  -> scripts/generate-locale-json.sh (runs ilib-assemble)
  -> build/locale-json/<edition>/*.json   one file per locale level
  -> datagen                              (not implemented yet)
  -> locale.bin
  -> data library (libilibx_data.so)      (not implemented yet, LLD §6 #24)
```

This is how flutter_ilib makes its `assets/locale`. With the pinned versions,
the open-source output is byte-identical to flutter_ilib `assets/locale`
(252 files), and the output with the webOS TV overlay is byte-identical to
the webOS edition of flutter_ilib (265 files).

## Generating the JSON

Needs Node.js and npm (only for this step).

```sh
scripts/generate-locale-json.sh
```

- On first use, the script installs the versions pinned in `SOURCE` into
  `build/assemble/` (needs network). Later runs reuse them. If `build/` is
  deleted, they are installed again.
- Output: `build/locale-json/oss/`.
- The script refuses packages whose version differs from `SOURCE`, and an
  iLib source tree (it holds only pre-build `.jf` fragments).

Where packages cannot be installed, point the script at installed ones. Their
versions must still match `SOURCE`:

```sh
scripts/generate-locale-json.sh \
    --ilib-path /path/to/node_modules/ilib \
    --assemble-path /path/to/node_modules/ilib-assemble
```

Run `scripts/generate-locale-json.sh --help` for all options.

### webOS edition

The webOS overlay is in-house data and is not stored in this repository. The
in-house build passes it with `--overlay`; the overlay directory mirrors the
iLib locale data layout:

```sh
scripts/generate-locale-json.sh --overlay /path/to/customlocale/tv
```

Output: `build/locale-json/custom/`. Pin the overlay version in the in-house
build as well: a different overlay version gives different data.

## Checking the result

`--compare` checks that the output is byte-identical to another directory,
for example flutter_ilib `assets/locale` at the commit in `SOURCE`:

```sh
scripts/generate-locale-json.sh --compare /path/to/flutter_ilib/assets/locale
```

Byte-identical output also has the same key order, which affects results
(for example, which currency a shared symbol maps to).

## Raising the baseline

Logic and data are updated together, and flutter_ilib is updated with them
(HLD BC04).

1. Change `ILIB_VERSION` (and `ILIB_ASSEMBLE_VERSION` if needed) in `SOURCE`.
2. Copy `ilib-inc.js` and `locales.json` from the matching flutter_ilib commit
   into `assemble/`, and update `INPUTS_COMMIT`.
3. Run the script with `--compare` against that flutter_ilib commit's
   `assets/locale`. It must pass.
4. Build `locale.bin` and run the tests.
