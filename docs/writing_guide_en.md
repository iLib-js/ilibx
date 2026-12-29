# ilibx English Writing Guide

| Date | Changes |
|---|---|
| 2026-12-15 | Initial draft, from the English review of the HLD, LLD and both review proposals |
| 2026-12-22 | Added the rule on change logs and PR numbers (§2.5). Added the rule on mentioning flutter_ilib (§2.6) |
| 2026-12-23 | Added the rule on unclear references (§2.7) and the term "programming language" (§3) |
| 2026-12-24 | Added the term "code review" (§3), and the rules on open-issue tables (§2.3), change-log entries (§2.5) and specific wording (§2.8) |
| 2026-12-29 | Added the terms "convert" and "datagen" (§3) |

> **Applies to**: the English editions under `docs/en/`. While a Korean source exists, these files are translations of it, so this guide covers how to translate; the Korean wording rules are in `docs/writing_guide_ko.md`. This guide is English-only and has no Korean edition.
>
> When a review settles a new English wording rule, add it here.

## 1. Translation and Sync

- Translate the meaning, not the Korean sentence structure. Keep headings, anchors, table IDs, inline code and links identical to the Korean source (see `CLAUDE.md`).
- Content changes go to the Korean source first, then to the English edition.
- English-only fixes are allowed when the meaning of the Korean source does not change: grammar, word choice, literal phrasing. Leave the `translated-from` marker as it is, and report the fixes separately.
- If an English review finds a content problem (a wrong caption, a wrong fact), fix the Korean source first.

## 2. Phrasing

### 2.1 References to Other Sections

A Korean "~는 §N에서 정한다 / 다룬다" is not "is §N".

| Do not write | Write |
|---|---|
| How it is handled is LLD §6 #8 | How it is handled is decided in LLD §6 #8 |
| A way to change the path is D8 | A way to change the path is covered in D8 |

### 2.2 Words That Do Not Translate Directly

| Korean | Do not write | Write |
|---|---|---|
| 그 대신 (contrast, "but at the same time") | In return | Even so / On the other hand |
| 같은 기능의 앱 | apps of the same function | apps that do the same work |

### 2.3 Undecided Items

Do not state undecided work in the plain present tense, which reads as already decided or already done.

| Do not write | Write |
|---|---|
| This judgment is confirmed by the Q3 measurement | This judgment is to be confirmed by the Q3 measurement |
| If needed, a new lookup function is added | If needed, a new lookup function will be added |

In an open-issue table everything is undecided, so do not add "TBD". Write "Decide what further data to exclude", not "Any further data to exclude is TBD".

### 2.4 Sentences

- Write full sentences in prose. A fragment such as "Development and testing on x86_64 Linux." becomes "Development and testing are done on x86_64 Linux." Table cells and list items may stay short.
- Do not use "we". Use the passive or name the actor (datagen, the app, the library).
- When a subject could be read two ways, name it: "If a locale is passed to `new`, that locale is used", not "If `new` is given a locale it uses that".
- Two `whether` clauses joined with "and" take a plural verb: "Whether X, and whether Y, are TBD".

### 2.5 Change Logs and PR Numbers

- Do not write PR numbers or PR links in the documents, including the change logs.
- In a change log, state only what was added or changed. Do not start with a phrase such as "Applied review feedback". Reasons and comparisons with the previous approach go in the body: "Moved data selection to `ilib-assemble`", not "Decided that `ilib-assemble`, not datagen, selects the data".

### 2.6 Mentioning flutter_ilib

Refer to flutter_ilib by name only, without its version (v2.0) or a description such as "pure Dart". Give the version only where it records what was measured or which code or data was checked, as in "Based on flutter_ilib 2.0.0 (`de16084`)".

### 2.7 Unclear References

Use "such values", "this" or "it" only when the reference is clear. If the previous sentence lists several kinds of items, name them again or give an example: "values that must come from the OS, such as the clock and the time zone", not "such values".

### 2.8 Specific Wording

Do not use a broad word such as "input" or "encoding" on its own. Name what it refers to or what is done.

| Do not write | Write |
|---|---|
| a change to the input of `ilib-assemble` | a changed module list, locale list or custom data |
| deduplication and encoding | remove duplicate data, then convert the result into the `locale.bin` format |

## 3. Terms

Use the same word for the same concept across all English editions.

| Write | Do not write | Notes |
|---|---|---|
| clash (name clash, prefix clash) | conflict | HLD §7 #20 |
| corrupt | corrupted | "missing or corrupt" |
| a buffer that is too small | small buffer | Headings that already say "short buffers" keep their wording, since changing them changes the anchor |
| a buffer supplied by the caller / caller-supplied buffer / caller's buffer | — | Korean 호출자 버퍼 |
| Rust apps, LVGL apps and C apps | apps written in Rust, C/LVGL | LVGL is a GUI library, not a language. The component name "C / LVGL app" stays as it is |
| create, use and free | make, use and release | The three steps of an object |
| convert | turn into | When data or values change format, as in "converts JSON into `locale.bin`" |
| datagen | the generator (on its own) | Phrases that introduce the tool, such as "the data generator datagen", stay as they are |
| programming language | language (on its own) | Avoids confusion with human languages. "language binding" stays as it is |
| code review | review (on its own) | When it is how a rule is checked in the code. "review" stays as it is for document reviews and "under review" |
| lifecycle | lifetime | For objects. Rust lifetimes are the exception |

Within one document, use either "and so on" or "etc.", not both.

## 4. Titles and Captions

- Chapter and section titles and figure and table captions taken from the design guide keep the guide's English wording, even where it reads oddly (for example, "The Purpose of Document").
- Captions use Title Case, as in "Connection Responsibilities". Do not add words that the Korean caption does not have.
