<!-- translated-from: docs/ko/locale_data_lookup_proposal.md blob 3f9a9e74645d -->
# (Proposal) Locale Data Lookup: Locale Chain and Merge

> **Korean version**: [ko/locale_data_lookup_proposal.md](../ko/locale_data_lookup_proposal.md). The Korean version is the authoring source, and this English version is translated from it. To change the content, edit the Korean version first.

| Date | Changes |
|---|---|
| 2026-12-15 | Initial draft |
| 2026-12-22 | Aligned with HLD BC02, which now uses iLib JS as the baseline for results. Refined Q5 |

> **About this document**: This is **a proposal for review**, not a final specification. It is a draft to fill [HLD](HLD_ilibx.md) FR1-4 (locale data lookup) and [LLD](LLD_ilibx.md) §5.2.5 (currently TBD), and it is tied to HLD §7 #17 (how locale data is handled). Only what is agreed in review moves into the LLD. This document alone does not close any open issue.
>
> The flutter_ilib behavior was checked in flutter_ilib 2.0.0 (`de16084`): `lib/ilib_init.dart` (`ILibLoader`), `lib/internal/ilib_utils.dart` (`normalizeLocale`, `getJSONDataPaths`, `isValidLocale`) and `assets/locale/`. The data source is assumed to be in the flutter_ilib form (§7 covers the iLib JS form separately).
>
> How the API is used is covered in the [API proposal](API_proposal_ilibx.md). Whichever option in this document is chosen, the functions that apps call do not change.

## 1. Purpose and Scope

### 1.1 Purpose

Mapping `locale.bin` (API proposal §2.3) and finding a value for a locale are separate steps. flutter_ilib collects a locale's data from several JSON files and **merges** them. ilibx must give the same results (BC02), so this document proposes **when and how** ilibx does that merge.

### 1.2 Scope

| In scope | Out of scope |
|---|---|
| Rules for computing the locale chain | Byte-level format of `locale.bin` (LLD §5.5, §6 #4) |
| Lookup rules that give the same results as the merge | Interpretation per kind of data (interpreting date format templates, etc.) |
| What `locale.bin` must provide for lookup | Deciding which sections to exclude (LLD §6 #7) |
| Storage location of chain information (related to LLD §6 #13) | Handling of the default locale (LLD §6 #10, API proposal D5) |
| How to verify that results match iLib JS (BC02) | |

### 1.3 Premises

| Premise | Effect on this document |
|---|---|
| **The `locale.bin` format does not need to have the same shape as the flutter_ilib data. Only the resulting values must be the same** (BC02) | How files are split and what is pre-merged can be chosen freely. The criterion is passing the comparison test in §6 |
| **`locale.bin` is built by datagen before distribution, and is installed on webOS in the same package as `libilibx.so`** (TC03). It is not built on the device or during the app build | One installed file must handle **every locale string** an app can pass. So combinations with no file (`en-KR` in §2.2) must also get their results from that file alone |

In this document, "at generation time" means the datagen run before distribution. At which stage (build / release) datagen runs is decided in LLD §6 #3.

### 1.4 Terms

The terms of HLD §1.4 and LLD §1.4 are used as they are.

| Term | Meaning |
|---|---|
| document | The value tree in `locale.bin` that corresponds to one source JSON file (`root`, `en`, `und-KR`, etc.) |
| locale chain | The list of documents visited when looking up data for a locale |
| path | The position of a value in a document. A sequence of keys (`ilib.data.localeinfo` → `numfmt` → `decimalChar`) |
| section | A top-level key of a document (`ilib.data.localeinfo`, `ilib.data.dateformats`, etc.) |
| merged view | The list of map nodes at the same position in several documents of the chain. Used to get the same results as the merge without building a merged copy (§4.2) |
| mmap | memory map. A POSIX call that maps a file into the process address space. Only the pages accessed are loaded, and processes that map the same file share physical memory |

## 2. Behavior of flutter_ilib

### 2.1 Data Source

`assets/locale/` has 252 JSON files (about 2.5 MB). Each file holds **only the values that change at that level**. For example, `en-US.json` holds only the values that differ from `en.json`.

| File kind | Example | Count |
|---|---|---|
| Common | `root.json` | 1 |
| Language | `en.json`, `ko.json` | — |
| Script or region only | `und-Latn.json`, `und-KR.json` | 98 (all `und-*`) |
| Language-script | `zh-Hant.json`, `sr-Latn.json` | — |
| Language-region, language-script-region | `en-US.json`, `zh-Hant-HK.json` | — |

The number of files that contain each section: `ilib.data.localeinfo` 217, `dateformats` 124, `sysres` 121, `ctryreverse` 140, `plurals` 67. `zoneinfo`, `astro`, `currency` and others are only in `root.json`.

### 2.2 Computing the Locale Chain

`getJSONDataPaths(locale)` builds the chain in order **from general to specific**. Before that, `getLocaleData` normalizes the locale with `normalizeLocale`.

**Normalization (`normalizeLocale`)**

| Input | Result |
|---|---|
| null, empty string, `C`, `POSIX`, `und` | `en-US` |
| Contains `_` (`ko_KR`) | Replaced with `-` (`ko-KR`) |
| Anything else | Unchanged |

**Chain (`getJSONDataPaths`)**

| Locale shape | Chain | Example |
|---|---|---|
| `isValidLocale` is false | Empty list | — |
| Region only (`KR`) | root → und-R | `root, und-KR` |
| Language | root → L | `root, ko` |
| Language-region | root → L → und-R → L-R | `root, en, und-KR, en-KR` |
| Language-script | root → L → und-S → L-S | `root, zh, und-Hant, zh-Hant` |
| Language-script-region | root → L → und-S → L-S → und-R → L-R → L-S-R | `root, zh, und-Hant, zh-Hant, und-HK, zh-HK, zh-Hant-HK` |

A chain has at most 7 documents. **Documents with no file are skipped.** For example, there is no `en-KR.json`, but the chain for `en-KR` works normally as `root, en, und-KR`.

### 2.3 Merge Rules (`_deepMerge`)

Starting from the front of the chain (the general documents), each document overwrites the result by the following rules.

| For the same key | Result |
|---|---|
| The existing value and the new value are **both maps** | Merged recursively |
| Anything else (string, number, boolean, list, only one side is a map) | **Replaced as a whole** by the new value |
| Key only in the new document | Added |

The merge result is cached per locale (`_localeDataMap`). Each object picks a section from the merged copy. For example, `ILibLocaleInfo` uses `getLocaleData(locale)?['ilib.data.localeinfo']`.

**Cases in the real data where the rules diverge**

There are 7 places where the same path is a map in some documents and not a map in others. All are in `ilib.data.dateformats`.

| Path (under `ilib.data.dateformats`) | `root` | More specific documents |
|---|---|---|
| `gregorian.order` | String `{date} {time}` | Map in 50 documents (`en`, etc.) |
| `gregorian.date.d` | String `dd` | Map in 90 documents |
| `gregorian.range.c30` | String | Map in 68 documents |
| `thaisolar` | String `gregorian` | Map in `th` |
| `persian` | String `gregorian` | Map in `fa` |
| `ethiopic.date.d` | String `d` | Map in `am` |
| `ethiopic.order` | **Map** | **String** `{date} {time}` in `am` |

Both directions occur.
- `gregorian.order` for `en-US` is the result of the map in `en` replacing the string in `root` as a whole.
- `ethiopic.order` for `am-ET` is the result of the string in `am` replacing the map in `root` as a whole.

The lookup rules must follow both cases exactly for the results to be the same (§4.2).

There are no JSON `null` values in the source (0 cases).

**Order of map keys**

A Dart `Map` keeps insertion order. So the key order of the merged copy is as follows.
- Keys from general documents come first, in their original order.
- Keys that first appear in a specific document are appended after them.

Some code depends on this order. Plural rules (`rules.entries` in `plural_utils.dart`) are checked in order and the first matching rule is used, and the reverse country-name lookup (`ilib_country.dart`) also iterates over keys. The LocaleInfo and DateFmt getters only read values by path, but the lookup approach must also match key order, to support later features.

### 2.4 When Data Is Missing

| Case | flutter_ilib behavior |
|---|---|
| Invalid locale (chain is an empty list) | `getLocaleData` returns null, and the object uses its own defaults (`ILibLocaleInfo._defaultInfo`, etc.) |
| Valid locale but almost no files (`en-KR`) | Only the existing documents are merged. `root` always exists, so the result is never empty |
| Path not in the merged copy | Each getter uses the default written in its code (`'.'` in `getDecimalSeparator`, etc.) |
| File exists but has not been read yet | `_mergeFromCache` returns null. This state comes from asynchronous loading and does not exist in ilibx (every document is mapped from the start) |

Except for the last case, ilibx must behave like **flutter_ilib after loading has finished**. The flutter_ilib test expectations are also results after loading has finished.

## 3. Approaches Considered

Because the format is free (§1.3), the options are divided by where the line falls between merging at generation time and combining on the device.

### 3.1 Option A1: Pre-merge Only Locales That Have a Source File (Unsuitable)

- **Approach:** datagen builds a merged copy for each locale that has a source file (`en-US`, `ko-KR`, etc.). The device finds one merged copy by locale name.
- **Why unsuitable:** Combinations with no file, such as `en-KR`, have no merged copy, so the results differ from flutter_ilib (BC02). Merging only those combinations on the device to fill the gap would mean implementing option B as well, and the benefit of pre-merging would be lost.

### 3.2 Option A2: Pre-merge Every Combination (Unsuitable)

- **Approach:** datagen builds merged copies for every combination whose results can differ (66 languages × scripts × 98 regions, 7,424 in total). A region not on the list has no effect on the result, so it is replaced by a shorter combination.
- **Advantage:** No merge rules on the device. The device finds one merged copy by locale name and only looks up paths.
- **Why unsuitable:**
  - `locale.bin` is about 4–5 times the size of option B (estimated 8.8 MB vs 1.9 MB, §3.4).
  - Each added language or region document multiplies the number of combinations.
  - Matching results is checked by the same §6 test anyway, so the size cost is large compared with the benefit of removing the device rules.

### 3.3 Option B: Runtime Chain Lookup (Proposed)

datagen puts each level of the chain (root, language, region documents such as `und-KR` …) into `locale.bin` **separately, without merging**. On the device, the chain is computed when an object is created, and values are looked up along the chain when read. No merged copy is built.

### 3.4 Comparison

Sizes are estimated from the flutter_ilib 2.0.0 data. Values and subtrees were deduplicated by content, and 8 bytes were added per map entry. This is not the real format (LLD §5.5), so **only the ratio between the two options** is meaningful.

| Item | Option A2: pre-merge every combination | Option B: runtime chain lookup |
|---|---|---|
| Built at generation time | 7,424 complete copies (language × script × region combinations and region-only combinations) | 252 chain-level documents |
| Estimated size | About 8.8 MB | About 1.9 MB |
| Combinations with no file (`en-KR`) | A complete copy exists | Handled with the same chain as flutter_ilib |
| Device behavior | Path lookup in one complete copy | Up to 7 documents checked per value |
| Merge rules on the device | None | The rules in §4 are needed |
| Checking that results match | §6 comparison test | §6 comparison test (the same test) |
| Runtime heap | None | None (the object stores only a few document positions) |
| On data updates | Adding one language or region multiplies the number of combinations | Only one document is added |

**Why option B is proposed**
- `locale.bin` is about 1/4 to 1/5 the size. For webOS packages and storage, we judge this difference to outweigh the complexity of the device merge rules.
- The device merge rules are about the size of §4, and the §6 comparison test checks that the results are the same across all data.
- If measurement shows that the lookup cost (Q3) is a problem, a compromise is possible: pre-merge only the frequently used front part (root + language) to cut the chain to 3 levels or fewer. This is also solved within the format, so it does not affect the API or the lookup rules.

## 4. Lookup Rules (Option B)

### 4.1 Flow

**[Figure 4-1]** Flow of object creation and getter calls

```
ilibx_localeinfo_new("en-KR")
  ① Normalize locale: same rules as normalizeLocale        → "en-KR"
  ② Compute chain: same rules as getJSONDataPaths
       [root, en, und-KR, en-KR]
  ③ Look up in the locale.bin document index. Drop missing documents
       [root, en, und-KR]                    (no en-KR document)
  ④ Store the list of document positions in the object (up to 7, most specific first)
       If the chain is empty (invalid locale): empty list → getters use defaults

ilibx_localeinfo_get_decimal_separator(li, ...)
  ⑤ Look up the path [ilib.data.localeinfo, numfmt, decimalChar]
     in the order und-KR → en → root (§4.2)
  ⑥ If found, that value; otherwise the flutter_ilib getter default ('.')
```

Chain computation (①–③) is done only once, when the object is created. Getters use only the stored list. Whether to add a process-wide cache of locale chains is decided in LLD §6 #13. This option works without that cache.

### 4.2 Path Lookup: Merged View

Lookup walks down "a list of nodes at the same position across several documents" (hereafter the **merged view**). The first merged view is the root nodes of the documents in the chain.

The rules for finding key `k` in a merged view are as follows. The nodes of the view are checked in order, **most specific first**.

| Value of `k` in the node | Action |
|---|---|
| Missing | Go to the next (more general) node |
| Not a map, and nothing found yet | **That value is the result.** Stop looking |
| A map, and nothing found yet | Put this map in the new view and go to the next node |
| A map, and a map was already found | Put this map in the new view too and go to the next node |
| Not a map, and a map was already found | **Stop here.** This value and the more general nodes were replaced as a whole by the more specific map |

After all nodes are checked, the result is "one value", "a new merged view of map nodes", or "missing". The next key of the path is looked up in the new merged view with the same rules.

**Example 1:** `dateformats.gregorian.order` for `en-US`

```
"order" in the dateformats.gregorian nodes of view [en-US, und-US, en, root]:
  en-US: missing → und-US: missing → en: map (put in new view) → root: string → stop
Result: view [order map of en]             ← same as the _deepMerge result
```

**Example 2:** When only some keys of a map are in a specific document

```
"numfmt" view = [numfmt of en-GB, numfmt of en, numfmt of root]
"decimalChar": not in en-GB → in en → result
```

These rules give the same result as `_deepMerge` for the following reasons.
- When `_deepMerge` meets a value that is not a map, it discards all earlier content of that key.
- Conversely, when a map comes after a value that is not a map, that map discards all earlier content.

So, seen from the specific side, "the first value that is not a map" is the boundary, and only the maps before the boundary are merged.

### 4.3 Handling by Value Kind

| Value kind | Handling | flutter_ilib |
|---|---|---|
| String, number, boolean | The value found, as is | Same |
| List (`scripts`, `dayPeriods`, etc.) | The list found is returned as a whole. Lists are not combined across documents | Lists are replaced in `_deepMerge` |
| When a whole map is needed (`getCurrencyFormats`) | Each needed key is looked up in the merged view one by one | Same result |
| Key existence check (`containsKey('native_numfmt')` in `getDigitsStyle`) | True if the key is found in the merged view | Same |
| Key iteration (plural rules, etc.) | Keys are listed in the §4.4 order | `Map` insertion order |

### 4.4 Key Listing Order

When the keys of a merged view are listed, the order is the same as `_deepMerge`.
1. List the keys of the **most general** node in the view, in their original order.
2. Then, from the next general node to the most specific, append keys not yet listed, in their original order.

For this, `locale.bin` must preserve the **original key order** of maps (§5).

### 4.5 Defaults

The defaults used when a path is not found are not in the data but in the **flutter_ilib code** (`_defaultInfo`, and values like `?? '.'` in each getter). These defaults are ported to each getter in ilibx-core with the same values as flutter_ilib. datagen does not put defaults into `locale.bin`.

### 4.6 Caching

**No merged copy is built.** What is done on demand is not building a merged copy but **looking up one value in the chain**, and that result is the same as the merge result (§4.2).

| | Build a merged copy and look up (flutter_ilib) | Look up one value in the chain (ilibx) |
|---|---|---|
| Work for one `getDecimalSeparator()` | Take `numfmt.decimalChar` from a tree that merges all chain documents | Look up only `numfmt.decimalChar`, starting from the most specific document |
| Cost | Heap allocation and copying when the merged copy is built | A few binary searches, no allocation |
| Result | Baseline | Same |

**Why flutter_ilib caches the merged copy:** In flutter_ilib, data exists only as heap `Map`s parsed from JSON. Building the merged copy is the way data gets into memory, and the cache (`_localeDataMap`) exists to avoid parsing and merging again. The `en-US` merged copy is about 818 KB as JSON. Most of it is `root` sections that do not depend on the locale (`localematch` 605 KB, `zoneinfo` 74 KB, etc.). This memory is allocated separately in each process.

**Why ilibx does not keep the same cache:** ilibx data is already in memory through mmap (memory map). mmap maps a file into the process address space: only the pages accessed are loaded, and processes that map the same file share the same physical memory (page cache). A merged-copy cache saves only the cost of a few more chain lookups, and in exchange it creates a heap copy per locale × process and loses the sharing benefit (HLD QA01). This does not mean the cache has zero benefit; the judgment is that the benefit is small compared with the cost. This judgment is to be confirmed by the Q3 measurement.

**Instead, needed values are looked up in advance when the object is created.** flutter_ilib also prepares frequently used values in its constructor. For example, the `ILibDateFmt` constructor takes out `_formats`, `_sysres` and `_dayPeriods`, and builds template tokens with `_initTemplate()` and `_tokenize`. ilibx does the same work at the same point.

| When | What ilibx does | What stays in the object |
|---|---|---|
| `ilibx_datefmt_new` | Compute the chain, choose and tokenize the template, decide calendar, clock and AM/PM style | Token list, references to values inside the mmap (strings are not copied) |
| `ilibx_datefmt_format` | Output by following the tokens. Only `sysres` values such as month names are looked up in the chain | — |
| LocaleInfo getter | Look up on every call | If needed, references to frequently used values are looked up in advance in `_new` |

`format()`, which is called repeatedly (HLD QA03), uses tokens that are already built, so it does almost no chain lookup.

**Summary by cache level**

| Level | Proposal | Related |
|---|---|---|
| ① Values looked up in advance inside the object (references) | **Keep.** At the same point as the flutter_ilib constructor | §4.1 |
| ② Process-wide cache of the chain per locale | Optional. Meaningful only when objects are created often | LLD §6 #13, Q2 |
| ③ Global cache of merged values | **Do not keep.** If measurement shows a specific path is a problem, add only references to that subtree to ① | HLD QA01, Q3 |

Every level affects only performance, not results (no effect on BC02).

### 4.7 Placement Inside ilibx-core

Chain computation and lookup rules are not built per feature. They live in one **common lookup layer** inside ilibx-core. Every feature object reads values through this layer. This structure is a proposal to fill LLD §5.1.2 (internal decomposition of ilibx-core, currently TBD).

**[Figure 4-2]** Layers inside ilibx-core (proposal)

```
Feature layer         LocaleInfo   DateFmt   (later NumFmt, TimeZone, …)
                        │ sections and paths to read, defaults, value interpretation
                        ▼
Lookup layer (common) normalize locale → compute chain → merged view lookup / key listing
                        │ all rules of §4.1–§4.4 (including the stop rule and key order)
                        ▼
Data layer (common)   read locale.bin: header, document index, decode map/list/value references
                        │ takes only &[u8] (TC05, no_std)
                        ▼
ilibx-ffi             mmap → pass &[u8]
```

| Common (implemented once) | Differs per feature |
|---|---|
| Chain computation identical to `normalizeLocale` and `getJSONDataPaths` | Sections to read (`ilib.data.localeinfo`, `dateformats`, `sysres` …) |
| Path lookup in the merged view, stop rule | Defaults used when a path is not found (§4.5) |
| Key listing order (`_deepMerge` order) | Interpretation of the values found (template tokenization, number patterns, etc.) |
| Distinguishing value kinds (string, number, boolean, list, map) | Values looked up in advance when the object is created (§4.6 ①) |
| Sections only in `root` (`zoneinfo`, `astro`) are handled by the same lookup. It is simply a case where `root` is the only document in the chain that has a value | |

flutter_ilib has the same structure. Each class picks only its section from the common `ILibLoader.getLocaleData()`, and each class has its own defaults and interpretation.

**Benefits of a common layer**
- **Verification is done once.** The §6 comparison test verifies the common layer across all data. Per-feature tests check only interpretation, against the BC02 expectations.
- **Adding a feature does not add lookup logic.** The next feature only needs to define its section, paths and defaults.
- **The effect of format changes stops at the data layer.** Even with size optimizations or the "root + language" pre-merge compromise (§3.4), nothing above the lookup layer changes.

## 5. What `locale.bin` Needs

The byte-level format is decided in LLD §5.5 (TBD). This section lists only what this proposal requires of the format.

| Requirement | Reason |
|---|---|
| Index from document name to document position (sorted so it can be searched by name) | Chain computation (§4.1 ③). Can also be used when the dump tool (FR16-2) prints the chain |
| Each chain-level document is stored separately. It does not have to match the source JSON files one to one (it may be split by section, etc.) | The premise of option B. The format is free (§1.3) |
| Fast lookup of a value by key in a map (sorted key numbers and binary search, etc.) | Path lookup (§4.2) |
| Preserve the original key order of maps | Key listing (§4.4). How to keep both a sorted search index and the original order is decided by the format |
| Distinguish for each value whether it is a map or not | Stop rule (§4.2). Can be expressed with the value reference of LLD §1.4 (low 3 bits for the kind) |
| Share strings and subtrees with the same content (deduplication) | Size (QA04). Source documents share many values. Same as LLD §5.2.8 (option under review: deduplication) |

## 6. Verification

The BC02 test expectations check only final results, so a mistake in the lookup rules can hide in paths that the tests do not cover. So a separate test **compares merge results with lookup results across all data**. This test runs on the build machine that can read JSON (the datagen side) (TC09).

| Step | Contents |
|---|---|
| 1. Reference merge | Build a merged copy per locale with a reference implementation that ports Dart's `normalizeLocale`, `getJSONDataPaths` and `_deepMerge` as they are |
| 2. Target locales | Every file name in the source, every locale in the iLib JS and flutter_ilib tests, combinations with no file (`en-KR`, `fr-KR`, etc.: language × `und-*` region), region-only locales (`KR`), invalid locales |
| 3. Comparison | For each locale, check that for **every path** in the reference merged copy, reading `locale.bin` with the ilibx-core lookup rules gives the same result. For maps, the key listing order is compared too |
| 4. Reverse direction | Check that looking up a path not in the reference merged copy gives "missing" (especially the 7 places in §2.3) |

This test also verifies chain computation (§2.2) and the `locale.bin` format (§5).

## 7. Relation to HLD §7 #17 (Data Source Form)

HLD §7 #17 is about the form of the **source that datagen reads**. The `locale.bin` format is independent of it (§1.3). Whichever source is chosen, if datagen converts it to the same `locale.bin` format, the lookup on the device does not change.

| Source form | What datagen does | What to check |
|---|---|---|
| flutter_ilib form (`assets/locale/<locale>.json`) | One file becomes one chain-level document | This document as is |
| iLib JS form (`locale/<locale>/<kind>.json` in the iLib JS release package) | Collect the per-kind files of the same locale into one chain-level document (or into per-section documents) | Whether the chain rules and merge rules give the same results as flutter_ilib (Q5) |

In either case, the reference implementation of the §6 test is fixed to **the flutter_ilib merge result**. This keeps the baseline from shifting with the choice of source. The flutter_ilib data is reproduced byte for byte from the iLib JS distribution package with ilib-assemble, and its merge rules are ported from iLib JS, so its merge result is taken to be the same as that of iLib JS. Whether the two sets of rules are actually the same is checked in Q5; any differences are checked and applied case by case. Even for the same key, the value may have a different type on each side (for example, the string `"12"` on one side and the number `12` on the other), and such cases are checked as well.

## 8. Open Issues in This Document

| # | Contents | Related |
|---|---|---|
| Q1 | Whether to adopt option B (runtime chain lookup). Judged on size and complexity against option A2 (pre-merge every combination) | HLD FR1-4, QA04, LLD §5.2.5 |
| Q2 | Whether to add a process-wide cache of locale chains (§4.6 ②). Computing it per object without a cache also works; this matters only for usage patterns that create objects often | LLD §6 #13 |
| Q3 | The target lookup cost of one getter call and how to measure it (binary searches: up to 7 documents × path depth) | HLD QA03, §7 #15 |
| Q4 | How to keep both the search index and the original key order of maps in `locale.bin` | LLD §5.5, §6 #4 |
| Q5 | Investigate whether the chain and merge rules are the same in iLib JS and flutter_ilib (any differences, including values of different types, are checked and applied case by case) | BC02, HLD §7 #17 |
| Q6 | Whether to adopt the same accepted range as the `isValidLocale` regular expression (the expression only needs the end of the string to match, so a string with other characters in front, such as `xyz-ko-KR`, also passes) | BC02, API proposal P7 |
