<!-- translated-from: docs/ko/HLD_ilibx.md blob e9f6a2a0bea5 -->
# (HLD) ilibx

> **Korean version**: [ko/HLD_ilibx.md](../ko/HLD_ilibx.md). The Korean version is the authoring source, and this English version is translated from it. To change the content, edit the Korean version first.

| Date | Changes |
|---|---|
| 2026-12-02 | First draft |
| 2026-12-03 | Added the long-term goal; generalized the target from webOS native apps to native apps (the initial target is webOS Linux). Added a category to the quality attributes and added QA06–QA11; added overlays to FR16-1. Reworded "zero ICU dependency" as "no ICU dependency" |

> **About this document**: This is the high-level design (HLD) of ilibx. It decides what is built and why it has this structure, and where the boundaries between components lie. Details such as component internals, sequences, the list of C functions and the data format are covered in the [LLD](LLD_ilibx.md). If the two documents disagree, fix this document first and then align the LLD.
>
> **How locale data is handled is undecided (TBD, [§7 #17](#open-issues))**. It needs review and further investigation whether the source should be in the flutter_ilib form (one file per locale holding every kind of data) or in the iLib JS form (one file per kind of data under each locale directory). The structure in this document is the same for either form; parts that depend on the form are marked where they appear.

<a id="document-descriptions"></a>
## 1. Document Descriptions

### 1.1 Purpose

ilibx is an i18n library for native apps (Rust, C/LVGL and others). It lets native apps get the same locale-specific results for dates, numbers, time zones and so on that iLib-family libraries (iLib JS, flutter_ilib) provide, to the same specification. It ports the logic of flutter_ilib v2.0 (pure Dart) to Rust, and all apps share one common library and one data file. It is structured so that custom data for a platform or product can be merged on top of the base locale data at build time.

The long-term goal is a next-generation iLib that replaces iLib in every language and on every platform. The scope of the first version covered by this document is native apps; other languages and platforms (JS/TS, browsers and so on) are out of scope. Even so, the core, the C ABI and the `locale.bin` format contain no assumptions tied to a particular platform (webOS or any other), so that the structure does not have to change when the scope widens.

This document describes the goals of ilibx, its architectural drivers (constraints, functional requirements, quality attributes), the system boundary, the components and their relationships, and the main design decisions with their rationale. The LLD and the review proposals decide the details within the scope set here.

### 1.2 Scope

Target: the first version of ilibx (planned as v0.1.0).

**In scope**

- The goals and the structure that follows from them
- Architectural drivers: business and technical constraints (BC, TC), functional requirements (FR), quality attributes (QA)
- System context: the boundary between build time and device runtime, and the external entities
- Responsibilities of the components (packages, tools, outputs), dependency rules, call flow and deployment
- Principles of the external interface (C ABI)
- Main design decisions and the alternatives considered

**Out of scope (covered in the LLD)**: details inside the components. The scope is in [LLD §1.2](LLD_ilibx.md#document-descriptions).

**Out of scope (outside this project)**

- The internal implementation of iLib JS and flutter_ilib (referenced only as the baseline for matching results)
- The internals of CLDR and ilib-assemble
- Individual apps that use ilibx, LVGL itself, each platform (webOS and others) and its build system (Yocto and others)
- Support for languages and platforms outside native apps, which belongs to the long-term goal (§1.1)
- Handling of translated strings (ResBundle). On webOS, libwebosi18n handles this

### 1.3 Document Structure

| Chapter | Title | Contents |
|---|---|---|
| 1 | Document Descriptions | Purpose, scope, structure, terms |
| 2 | Project Overview | Goals and resulting structure |
| 3 | Architectural Drivers | Constraints, functional requirements, quality attributes |
| 4 | System Context | System boundary and external entities |
| 5 | Architecture Overview | Components (static), execution flow (dynamic), deployment (physical), external interface principles |
| 6 | Design Decisions | Decisions, rationale, alternatives considered |
| 7 | Open Issues | Items not yet decided at the high level |
| 8 | References | Reference documents |

§1–§4 match the format and IDs of the same chapters in [LLD_flutter_ilib](https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md). flutter_ilib has no separate HLD and keeps this content in its LLD; ilibx separates the high-level design from the detailed design.

### 1.4 Terms and Definitions

Terms about the internal structure of `locale.bin` (document, locale chain, value reference, exclusion list) are in [LLD §1.4](LLD_ilibx.md#document-descriptions).

| Term | Description |
|---|---|
| iLib | The JS i18n library of webOS. It has locale data processed from CLDR data and the formatting logic |
| flutter_ilib | An i18n package for Flutter that ports iLib to Dart. The baseline that ilibx results must match |
| CLDR | Unicode Common Locale Data Repository. The origin of iLib locale data |
| BCP-47 | The standard for locale tags (e.g. `ko-KR`, `zh-Hant-TW`) |
| C ABI | The C-style function calling convention. Almost every language can call other libraries this way, so it is used as the entry point of a shared library |
| crate / Cargo package | A unit of code that the Rust build tool (Cargo) builds at once |
| cdylib | The form of a Rust shared library exposed through the C ABI. `libilibx.so` takes this form |
| soname | The name of a shared library with its ABI version (`libilibx.so.1`) |
| `no_std` | A declaration that the code does not use the parts of the Rust standard library that need an OS (files, time, threads and so on) |
| alloc | Heap allocation (`String`, `Vec` and so on) that is available even under `no_std` |
| mmap | An OS feature that maps a file into the memory address space. Processes that map the same file share its physical pages |
| `locale.bin` | The binary data file converted from locale JSON at build time. One copy per device |
| PSS | Proportional Set Size. Memory usage where shared memory is divided by the number of processes sharing it |

<a id="project-overview"></a>
## 2. Project Overview

### 2.1 Goals

ilibx aims to be a native i18n library that meets all of the following six goals. The basic premise is to produce the same results as iLib and flutter_ilib on webOS for the same locale and the same input (BC02).

1. Extensibility: easy to support new native platforms such as Rust and LVGL. Also consider OS-less MCUs
2. Custom data: custom data for a platform or product can be merged on top of the base locale data at build time. Per-app overrides at runtime are not needed
3. Sharing: one copy of the library and data per device, shared by all apps
4. Memory: low usage and safe management
5. No ICU dependency: no ICU4C, no ICU4X-family crates, no ICU bindings
6. Single version: all apps use the same version of the library and data

### 2.2 Structure

The structure that follows from these goals is **one shared `.so` + C ABI + one shared data file + data merged with custom data at build time**, and the implementation language is Rust (decided on 11-19). The structure is decided before the language; the rationale per goal is in [§6 AD01](#design-decisions), and the rationale for the language in AD02.

<a id="architectural-drivers"></a>
## 3. Architectural Drivers

### 3.1 Constraints

#### 3.1.1 Business Constraints

**[Table 3-1]** Business constraints

| ID | Constraint | Description |
|---|---|---|
| BC01 | Open-source license (Apache-2.0) | The repository is distributed under the Apache License 2.0. Contributions and redistribution follow the license |
| BC02 | Same results as iLib and flutter_ilib | For the same locale and the same input, produce the same results as iLib and flutter_ilib. Matching takes priority over accuracy (e.g. daylight saving time for past dates must also match iLib). The baseline is the flutter_ilib test expectations (21,527 cases). The expectations do not change with the data source form (§7 #17); whichever form is chosen must pass them. The expectations are updated, together with flutter_ilib, only when a change in iLib JS is applied (BC04) |
| BC03 | Supported locales | Support the same locales as flutter_ilib. The final locale list is TBD (252 data files in the flutter_ilib form) |
| BC04 | Upstream version alignment | The current baseline is flutter_ilib v2.0 (based on iLib JS v15.0.0 and CLDR 48.2), and the logic is ported from it. The data source (flutter_ilib `assets/locale/` / iLib JS `js/data/locale/`) is TBD (§7 #17). The baseline is not fixed. iLib JS is the original, so when its logic or data changes, ilibx is updated based on that change. flutter_ilib is updated at the same time, so that no change is missed between the two libraries and the results keep matching (BC02). Logic and data are updated together |

\*BC: Business Constraint

#### 3.1.2 Technical Constraints

How each constraint is kept and checked in the code and in CI is in [LLD §4](LLD_ilibx.md#implementation-rules).

**[Table 3-2]** Technical constraints

| ID | Constraint | Description |
|---|---|---|
| TC01 | Implemented in Rust, no ICU dependency | The main language is Rust. ICU4C, ICU4X-family crates (including general utilities such as zerovec and yoke) and ICU bindings are not used anywhere in the build, linking or data |
| TC02 | Exposed through the C ABI | The only public interface is the C ABI. Rust apps also call the C ABI through ilibx-rust |
| TC03 | Shared library + one copy of shared data | One shared library (`libilibx.so`, cdylib) and one `locale.bin` per device. Both are shipped in the same release and the same package. On Linux, `locale.bin` is at `/usr/share/ilibx/locale.bin`; on other OSes, ilibx-ffi sets the location per OS |
| TC04 | Single version | Apps do not statically include the core logic. ilibx-rust does not have ilibx-core or ilibx-ffi as Cargo dependencies; it holds only the C function declarations and links to `libilibx.so` dynamically at runtime |
| TC05 | Core is `no_std` + alloc | ilibx-core uses no OS features. It receives data only as `&[u8]`; files, mmap and time lookups are handled by the entry packages |
| TC06 | Minimum Rust version | Follow the Yocto rustc version of webOS, the initial target platform (TC07). As of 2026-11-27, the rustc of webOS appears to be 1.75 (to be confirmed), but that version is from December 2023 and is expected to be upgraded, so the minimum supported version (`rust-version`) is 1.85 and the edition is 2024 (provisional). Features stabilized after 1.85 are not used (LLD §4). The rationale is on the Collab page "Rust 최소 지원 버전 1.75 → 1.85 변경 근거" |
| TC07 | Target platform | The initial target is webOS Linux (armv7). Development and testing on x86_64 Linux. Other native platforms (other Linux distributions, macOS, Windows and so on) are kept supportable by the structure but are outside the initial scope (§7 #21). MCUs are only considered as a possibility |
| TC08 | Minimal dependencies | Keep external crates to a minimum (libm and similar). Before adding one, first check that it supports `no_std` and does not depend on ICU, and pin `Cargo.lock` |
| TC09 | No JSON parser on the device | JSON is read only by the generator on the build machine. The `.so` on the device reads only `locale.bin` |

\*TC: Technical Constraint

### 3.2 Functional Requirements

The FR IDs of the flutter_ilib LLD (FR1–FR13) are reused as they are, so the requirements of the two libraries can be compared one to one. Requirements that only ilibx has start at FR14. The native API scope is not decided yet (§7 #1), so the table below is a list of candidates. The LLD sections and test scenarios for each requirement are in [LLD §3](LLD_ilibx.md#requirements-traceability).

**[Table 3-3]** Functional requirements

| Group | ID | Function | Description |
|---|---|---|---|
| Data loading | FR1-1 | Initial data loading | Map `locale.bin` synchronously on the first API call. There is no "ready" state (flutter_ilib loads asynchronously and then notifies) |
| | FR1-2 | Locale change | The library does not remember the current locale. When the locale changes, the app (or a platform-specific layer) creates new formatters |
| | FR1-3 | Default locale | Because the C ABI holds no state, how to handle the default locale is TBD (given on every call / read from the system locale) |
| | FR1-4 | Locale data lookup | Follow the locale chain and look up the most specific data first, giving the same result as the merge in iLib and flutter_ilib. The details depend on the data source form and are TBD (LLD §5.2.5, §7 #17) |
| | FR1-5 | Releasing locale data | Not applicable. The mapping is kept until the process ends and is never released |
| Locale | FR2-1 | BCP-47 parsing | Parse, normalize and validate locale tags |
| | FR2-2 | Available locales | Return the list of locales in `locale.bin` |
| Locale info | FR3-1 | Locale metadata | Return locale conventions such as clock, calendar, time zone, currency, separators and digits |
| Date format | FR4-1 | Date and time formatting | Turn a point in time into a string using locale patterns and options |
| | FR4-2 | Calendar-specific formatting | Convert the date to the formatter's calendar before formatting (e.g. the Persian calendar for fa-IR) |
| | FR4-3 | Localized names and digits | Use month, weekday, era and AM/PM names and native digits |
| | FR4-4 | Format metadata | Return the pattern, clock, calendar, component order and so on |
| Calendar | FR5-1 | Calendar rules | Number of months, month lengths and leap-year rules for the calendars flutter_ilib supports |
| | FR5-2 | Conversion between calendars | Convert dates between calendars |
| | FR5-3 | Unsupported calendars | Report with an error code (corresponds to `UnimplementedError`·`ArgumentError` in flutter_ilib) |
| Time zone | FR6-1 | Offset and daylight saving time | Compute offsets, daylight saving time and display names from iLib zoneinfo data. Not delegated to ICU |
| | FR6-2 | System time zone | `local` follows the system time zone of the OS. The entry package (ilibx-ffi) reads it in the way of each OS (Linux: libc, `/etc/localtime`) |
| | FR6-3 | Time zone list | Return the list of time zone IDs (optionally by country) |
| Number format | FR7-1 | Number formatting | Format numbers with options such as separators, grouping, digits and rounding |
| | FR7-2 | Percent formatting | Use the locale percent pattern |
| | FR7-3 | Currency formatting | Use the currency symbol or code and the number of decimal places. An error if the currency code is missing or unknown |
| Currency | FR8-1 | Currency metadata | Code, name, symbol, number of decimal places |
| Duration format | FR9-1 | Duration formatting (text) | Format durations with the locale plural rules |
| | FR9-2 | Duration formatting (clock) | The hh:mm:ss form |
| | FR9-3 | RTL output | Add U+200F for RTL locales |
| Country | FR10-1 | Country lookup | Country code ↔ localized name, and the list |
| Script | FR11-1 | Script metadata | ISO 15924 code, number, name, direction, whether an IME is needed, whether it has letter case |
| Case | FR12-1 | Case conversion | Convert case, including language-specific exceptions (Turkish i, German ß, Greek final sigma). How it is handled is LLD §6 #8 |
| Version | FR13-1 | Version information | Return the library version and the data version (source information) |
| C ABI | FR14-1 | Formatter lifetime | Formatters are handled through three functions: create, use and free |
| | FR14-2 | Returning results | Results are written as UTF-8 into a buffer supplied by the caller. Behavior when the buffer is too small is TBD |
| | FR14-3 | Reporting errors | Errors are reported as numeric codes. A panic never crosses the C ABI boundary |
| Rust apps | FR15-1 | ilibx-rust | Rust apps use ilibx without handling pointers, buffers or freeing |
| Data tools | FR16-1 | Data generation | Convert the locale data source into `locale.bin` and report the size of each kind of data. Data in the exclusion list, if given, is left out. Overlays (custom data for a platform or product), if given, are merged on top of the base data (§2.1 goal 2). The overlay format and merge rules are TBD |
| | FR16-2 | Data dump | Print the header of `locale.bin` and its values by locale and by path (`ilibx-dump`) |

### 3.3 Quality Attributes

The target value of each quality attribute, and the criteria for setting it, are not decided yet (TBD, §7 #15). The "reference" values in the table are given for comparison only and are not targets. Test cases and benchmark procedures are in [LLD §3.2](LLD_ilibx.md#requirements-traceability).

The quality attributes are grouped under seven values (Transparency, Consistency, Reliability, Portability, Performance, Flexibility, Compatibility). The goals in §2.1 set what must be satisfied; this grouping sorts the qualities by which the result is checked. The two frames overlap (for example, goal 1 extensibility and Portability, goal 2 custom data and Flexibility, goal 4 memory and Performance, goal 6 single version and Consistency). The following values are also covered outside this table.

- Transparency: has no quality attribute. Version information is covered in FR13-1, and documentation policy in the README and the contribution guide.
- Consistency: the baseline for matching results is BC02.
- Compatibility: compatibility with existing iLib options (API scope) is decided in §7 #1. This table holds only C ABI compatibility.

**[Table 3-4]** Quality attributes

| ID | Category | Attribute | Scenario | Difficulty | Importance |
|---|---|---|---|---|---|
| QA01 | Performance | Memory (sharing effect) | With one and two apps of the same function running, the increase in total PSS is smaller than with the JSON approach. Target TBD | TBD | TBD |
| QA02 | Performance | Performance (first call) | Time until the first API call completes (including data mapping). Target TBD | TBD | TBD |
| QA03 | Performance | Performance (date formatting) | Average time of `format()` on a reused formatter. Target TBD (reference: flutter_ilib v2.0 O26 309 µs/op; iLib JS (Node) to be measured) | TBD | TBD |
| QA04 | Performance | Size | Size of `libilibx.so` and `locale.bin`. Target TBD (measured after a real `locale.bin` is built) | TBD | TBD |
| QA05 | Reliability | Safety | `unsafe` appears only at the C ABI boundary and in the mmap loader. Invalid data or input returns an error code without a panic | TBD | TBD |
| QA06 | Reliability | Test coverage | Test coverage of each package and file is at or above the target. Target TBD (reference: 80% in a review proposal) | TBD | TBD |
| QA07 | Portability | Thread safety and re-entrancy | The C functions of `libilibx.so` are safe to call at the same time from different threads, and return the same result for the same input. No hidden global mutable state is kept. The exceptions are the one-time data mapping initialization (FR1-1) and, if one is adopted, a global chain cache (LLD §6 #13); both are synchronized and do not affect results. Whether one handle may be shared across threads is decided in LLD §6 #11. Async-signal safety is not guaranteed | TBD | TBD |
| QA08 | Consistency | Matching results across bindings | Calling C directly and going through ilibx-rust (and other bindings later) give the same results for the same test vectors (flutter_ilib expected values). The binding layer (string and buffer conversion) does not change results | TBD | TBD |
| QA09 | Portability | Portability | Supporting a new native OS changes only the OS-specific parts of ilibx-ffi (file mapping, system time zone, location of `locale.bin`), not ilibx-core or the C functions | TBD | TBD |
| QA10 | Flexibility | Data customization | A reduced `locale.bin` or a custom `locale.bin` is built from datagen input alone (exclusion list, overlays, FR16-1), without code changes | TBD | TBD |
| QA11 | Compatibility | C ABI compatibility | An app built against an older `.so` runs on a newer `.so` with the same soname without being rebuilt (§5.4) | TBD | TBD |

<a id="system-context"></a>
## 4. System Context

ilibx spans two areas: build time and device runtime. At build time it turns the locale data source (form TBD, §7 #17) into `locale.bin`; on the device, apps in several languages call the same `libilibx.so` through the C ABI.

**[Figure 4-1]** System context diagram

```mermaid
graph LR
    subgraph build["Build time (build machine, CI)"]
        SRC["Locale data source (TBD)<br/>flutter_ilib form / iLib JS form"]
        GEN["ilibx datagen"]
        SRC --> GEN
    end

    subgraph device["Device (native platform, initially webOS Linux)"]
        RUST["Rust app<br/>(ilibx-rust)"]
        CAPP["C / LVGL app<br/>(ilibx.h)"]
        FLUT["Flutter app<br/>(Dart FFI, later)"]
        OTHER["Python, Node, etc.<br/>(later)"]
        SO["libilibx.so<br/>(ilibx)"]
        BIN[("/usr/share/ilibx/<br/>locale.bin")]
        LIBC["libc<br/>/etc/localtime"]

        RUST --> SO
        CAPP --> SO
        FLUT -.-> SO
        OTHER -.-> SO
        SO -->|mmap| BIN
        SO -->|system time zone| LIBC
    end

    GEN -->|installed as a package| BIN
```

> **Notation**: Solid lines are relationships in the first version; dotted lines are relationships that may come later. libc and `/etc/localtime` are the Linux case.

**[Table 4-1]** Entities

| Entity | Responsibility |
|---|---|
| ilibx (`libilibx.so`) | The subject of this document. Provides locale-specific formatting and information for dates, numbers, time zones and so on through the C ABI |
| `locale.bin` | Locale data built at build time. Read-only, one copy per device |
| Locale data source | Locale JSON. Either flutter_ilib `assets/locale/` (one file per locale) or iLib JS `js/data/locale/` (one file per kind of data under each locale directory); TBD |
| datagen | The generator that turns JSON into `locale.bin`. Runs only on the build machine |
| Rust app | A native app that uses ilibx through ilibx-rust |
| C / LVGL app | An app that calls the C functions directly using `ilibx.h` |
| Flutter app, apps in other languages | Apps that may later use ilibx through language-specific calling code |
| libc | Provides the system time zone (`localtime_r`, `/etc/localtime`) (Linux; other OSes use their own time zone API) |

**[Table 4-2]** Relationships

| Relationship | Responsibility |
|---|---|
| App → `libilibx.so` | C ABI function calls. Dynamic linking within the same process, with no IPC |
| `libilibx.so` → `locale.bin` | Read-only mmap. Multiple processes share the page cache |
| `libilibx.so` → libc | System time zone lookup |
| Data source → datagen → `locale.bin` | Data selection and conversion at build time. Data is never updated separately on the device |

<a id="architecture-overview"></a>
## 5. Architecture Overview

### 5.1 Components (Static Perspective)

ilibx consists of three Cargo packages and two tools used on the build machine (the data generator datagen and the data dump tool ilibx-dump) in one repository. The three packages are released together with the same version number. Package internals and the repository structure are covered in [LLD §5.1](LLD_ilibx.md#detailed-design).

**[Figure 5-1]** First-level decomposition

```mermaid
graph TD
    RAPP["Rust app"]
    CAPP["C / LVGL app"]
    RS["ilibx-rust<br/>calling code for Rust apps"]
    FFI["ilibx-ffi<br/>C ABI layer"]
    CORE["ilibx-core<br/>actual logic"]
    GEN["datagen<br/>locale.bin generator"]
    DUMP["ilibx-dump<br/>locale.bin dump tool"]

    RAPP --> RS
    RS -->|C ABI| FFI
    CAPP -->|C ABI| FFI
    FFI --> CORE
    DUMP -.-> CORE
```

> **Notation**: The dotted line means a tool may use the core directly (see the dependency rules below). Whether datagen uses the core depends on the implementation language of the generator (LLD §6 #2).

**[Table 5-1]** Component responsibilities

| Element | Responsibility | Output / where it goes |
|---|---|---|
| ilibx-core | The actual logic: formatting, calendars, time zones, plurals, looking up values in `locale.bin`. Everything ported from the flutter_ilib Dart code lives here. Uses no OS features (TC05) | No separate file. Built into `libilibx.so` together with ilibx-ffi |
| ilibx-ffi | The C ABI layer. The entry point every app calls: it exposes the C functions and converts received values into the core's form. It also opens `locale.bin` (mmap) and reads the system time zone. Everything that differs by OS lives here | `libilibx.so` (cdylib, one copy per device) |
| ilibx-rust | Calling code that lets Rust apps use ilibx without handling the C ABI directly. It handles string conversion, result buffers and freeing. It holds no logic | Compiled into each Rust app executable |
| datagen | Data generator. Converts the locale data source into `locale.bin` (FR16-1) | Runs only on the build machine |
| ilibx-dump | Data dump tool. Prints the header of `locale.bin` and its values by locale and by path, used to compare the generated result and looked-up values with the source JSON (FR16-2) | Runs only on the build machine |

**Dependency rules**

- ilibx-rust does not have ilibx-core or ilibx-ffi as Cargo dependencies (TC04). It uses ilibx features by calling the C functions of `libilibx.so` through dynamic linking. If they were Cargo dependencies, the core logic would be copied statically into apps, breaking sharing and the single version.
- ilibx-rust holds no logic. If decisions such as choosing defaults or interpreting locales were copied into each app, results could differ depending on when the app was built.
- ilibx-core uses no OS features and receives data only as `&[u8]` (TC05). Files, mmap and time lookups are handled by the entry packages (ilibx-ffi, and later an MCU entry).
- Tests and tools built in the same repository with the same version may use ilibx-core directly, because they are not apps installed on the device.

**Extension**: Because language-specific calling code sits on top of one C ABI entry point, ilibx-core and ilibx-ffi stay as they are when targets are added.

| Target | What is newly built |
|---|---|
| C / LVGL app | Nothing. Call directly through `ilibx.h` |
| Rust app | ilibx-rust |
| Flutter app (later) | Dart-side calling code (Dart FFI) |
| Python, Node, etc. | A calling module for that language |
| Other native OSes (macOS, Windows and others, later) | The OS-specific parts of ilibx-ffi (file mapping, system time zone, location of `locale.bin`). The C functions and the core stay as they are |
| MCU (possibility) | An MCU entry package (same C function names, static library) and a `locale.bin` reduced for the product |

### 5.2 Execution Flow (Dynamic Perspective)

**[Figure 5-2]** Call flow

```mermaid
graph LR
    RAPP["Rust app"] --> RS["ilibx-rust"]
    RS -->|C ABI| FFI["ilibx-ffi"]
    CAPP["C / LVGL app"] -->|C ABI| FFI
    FFI --> CORE["ilibx-core"]
    FFI -->|mmap| BIN[("locale.bin")]
```

**[Table 5-2]** Connection responsibilities

| Connection | Responsibility |
|---|---|
| Rust app → ilibx-rust → ilibx-ffi | Rust apps call the C ABI through ilibx-rust. ilibx-rust is code inside the app executable, so at runtime it is the same as the app calling the functions of the `.so` directly |
| C / LVGL app → ilibx-ffi | C apps call the C ABI directly. Every app runs the same code in the same `.so`, so the results are the same |
| ilibx-ffi → ilibx-core | Passes requests received through the C ABI to the core logic, and hands over the mapped `locale.bin` as `&[u8]` |

Sequences for initialization, formatting and data lookup, error handling and thread safety are covered in [LLD §5.2](LLD_ilibx.md#detailed-design).

### 5.3 Deployment (Physical Perspective)

**[Table 5-3]** Deployment

| Location | What is placed there |
|---|---|
| Device | One `libilibx.so.1` (shared library, C ABI) and one `locale.bin` (locale data; on Linux, `/usr/share/ilibx/locale.bin`). Both are shipped in the same release and the same package (TC03) |
| App executable | For Rust apps, the ilibx-rust calling code. The core logic and data are not included (TC04) |
| Build machine, CI | datagen, ilibx-dump, the locale data source, the flutter_ilib test expectations |

Whether sharing actually works is confirmed with a PoC (§7 #19). How to check it, and details such as install paths, package split and Yocto recipes, are covered in [LLD §5.3](LLD_ilibx.md#detailed-design).

### 5.4 External Interface Principles

ilibx has two contracts.

| Interface | Between | Principles | Details |
|---|---|---|---|
| C ABI (`ilibx.h`) | App ↔ `libilibx.so` | Follows FR14-1–3 and TC02. In addition, there are no callbacks, and C function names use the `ilibx_` prefix | LLD §5.4 |
| `locale.bin` | datagen ↔ `libilibx.so` | Only datagen and the `.so` from the same release need to match. Data is never updated separately on the device | LLD §5.5 |

**Compatibility**: Apps built earlier must be able to call a newer `.so`. Adding C functions is fine; changing or removing an existing function bumps the major version of the soname (`libilibx.so.1` → `libilibx.so.2`).

<a id="design-decisions"></a>
## 6. Design Decisions

This chapter collects the decisions and rationale from the earlier design reviews (11-11 structure direction, 11-13 to 11-19 initial design).

**[Table 6-1]** List of design decisions

| ID | Decision | Related |
|---|---|---|
| AD01 | Structure: one shared `.so` + C ABI + one shared data file + data merged with custom data at build time | §2, TC02, TC03 |
| AD02 | Implementation language: Rust (11-19) | TC01 |
| AD03 | Rust apps also go through the C ABI (ilibx-rust) | TC02, TC04 |
| AD04 | The core is `no_std` + alloc (11-17) | TC05 |
| AD05 | Locale data is converted into `locale.bin` at build time; the device only maps it | TC09, FR1-1 |
| AD06 | Name: ilibx (11-17); the package for Rust apps is ilibx-rust (11-19) | — |

### 6.1 AD01 Structure

The structure is decided before the language. Only one structure meets all six goals (§2.1).

| Goal | How this structure meets it |
|---|---|
| 1. Extensibility | The public interface is the C ABI. A new platform only adds calling code for its language, and the core stays as it is. MCUs are prepared for by separating the core from the OS (AD04) |
| 2. Custom data | Overlays are merged at build time to produce `locale.bin`. There is no runtime merge logic |
| 3. Sharing | Only one copy each of the core `.so` and the data file. This follows the same webOS convention as libwebosi18n (`.so` + a shared data directory) |
| 4. Memory | Unused data is left out, and read-only mmap lets processes share the page cache and removes parsing costs. Safety is decided by the language (AD02) |
| 5. No ICU dependency | iLib-family locale data and the ported code take over what ICU would do. Only the system time zone is read from the OS (libc) |
| 6. Single version | All apps use the same `.so` and the same data file dynamically. The `.so` and `locale.bin` are shipped in the same package, so their versions are tied as well |

### 6.2 AD02 Implementation Language: Rust

The candidates were narrowed to C and Rust. C++ would still need a C ABI layer and has the same memory safety as C, so it gains nothing over them.

| Item | C | Rust | Better |
|---|---|---|---|
| Exposing the C ABI, shipping a `.so` | As is | Needs an `extern "C"` layer and the cdylib setting (once) | C |
| Memory safety | Managed by hand | Guaranteed by the compiler. `unsafe` only at the C ABI boundary and in the mmap loader | Rust |
| Reading shared data (mmap) | Offsets and bounds checked by hand | Slice bounds checks and lifetime checks prevent most errors | Rust |
| Porting effort (about 10,300 lines of Dart) | Large. String, map and pattern parsing all written by hand | Small. The Dart structure is ported almost as is (pilot: 1,000 lines → 590 lines) | Rust |
| Keeping results matched | Hard, because the structure differs from the original | Easy, because the structure is similar to the original | Rust |
| Unicode handling without ICU | Unicode tables (case mapping and so on) must be built in by hand | The standard library (`core`) has UTF-8 and case-mapping tables | Rust |
| Binary size | Smallest | Larger. One copy per device, so independent of the number of apps | C |
| OS-less MCU | Possible | Possible if the core is `no_std` | C |
| Team familiarity | High | Needs learning | C |

**Judgment**: Of the items where C is ahead, exposing the C ABI and shipping a `.so` are one-time setup costs, and the size difference does not grow with the number of apps in a shared setup. The difference that remains is safety. i18n code is mostly string and buffer handling, and a memory error in a shared `.so` used by many processes affects every app. Because matching results is a basic requirement, Rust, which can port the original structure almost as is, is also ahead in long-term maintenance cost.

**When to reconsider**: if there is an organizational restriction on using the Rust toolchain in Yocto, if the long-term maintainers have only C experience, or if flash space is so tight that a few hundred KB matters.

### 6.3 AD03 Rust Apps Also Go Through the C ABI

Exporting the Rust core through the C ABI and wrapping it in Rust again follows directly from the goals. Keeping one copy per device requires a dynamic library (goal 3); using the same version requires that apps do not include the core statically (goal 6); and supporting C, LVGL and Dart apps requires the C ABI as the public interface (goal 1). Rust has no ABI that is stable across versions, so even Rust-to-Rust dynamic linking can only go through the C ABI.

| Approach | Code sharing | Data sharing | Problems | Decision |
|---|---|---|---|---|
| ① C ABI + ilibx-rust | One copy | One copy | Thin calling code goes into each app, and strings are copied on each call | **Adopted** |
| ② Core linked statically + only data shared | Per app | One copy | Each app contains the core from its own build time, so apps on the same device may give different results | Rejected (goal 6) |
| ③ Rust dylib (`-C prefer-dynamic`) | One copy | One copy | The library and every app must be built with the same rustc version and options, and the Rust standard library `.so` must be shipped separately | Rejected |
| ④ A stable Rust-to-Rust ABI with abi_stable or similar | One copy | One copy | Adds an external crate dependency, and the C ABI is still needed, so two ABIs must be maintained | Rejected |
| ⑤ IPC service | One service | Inside the service | IPC cost on every call. Not suitable for frequently called features such as date formatting | Rejected |

The two-layer structure of a system library's C function list plus language-specific calling code is common (openssl, libgit2, sqlite and others), and internally libwebosi18n + webosi18n-rs already works the same way.

### 6.4 AD04 The Core Is `no_std` + alloc

- There is no plan for MCUs yet, but because it is a possibility (11-16), the core is `no_std` from the start. Using an OS feature inside the core is a compile error, so the rule keeps itself, and when an MCU is needed only an MCU entry has to be added.
- Heap allocation (alloc) is allowed (11-17). `String` and `Vec` can be used, so the Dart code structure can be ported almost as is. If a requirement for a heapless MCU appears, alloc will be removed then; the rules to follow for that are in LLD §4.

### 6.5 AD05 Convert at Build Time, mmap on the Device

- The JSON parser exists only in the generator on the build machine, and the device only maps `locale.bin` read-only (TC09, FR1-1). The per-app cost of parsing JSON and the heap copies it creates go away, and processes that map the same file share its physical pages (QA01). Because there is no parsing, the asynchronous loading and "ready" notification of flutter_ilib are not needed.
- Custom data is merged at build time. Per-app runtime overrides are not required, so there are none.
- The format of `locale.bin`, how locales are merged and the generation steps are decided in the LLD, together with the data source form (§7 #17).

### 6.6 AD06 Names

- The library is named ilibx (11-17). The name shows that it belongs to the iLib family without being tied to a platform (webOS) or a language (Rust). The temporary name used during review was dropped because it was easy to confuse with the existing libwebosi18n.
- Identifiers are always the lowercase `ilibx`. In documents, iLibX may be used as the human-readable form.
- The package for Rust apps is ilibx-rust (11-19). As calling code for other languages is added, the language name can be appended so they line up side by side.

| Target | Name |
|---|---|
| Whole library / repository / Yocto recipe | `ilibx` |
| Packages | `ilibx-core`, `ilibx-ffi`, `ilibx-rust` |
| Shared library | `libilibx.so.1` |
| C header | `ilibx.h` |
| C function and type prefixes | `ilibx_`, `Ilibx` |
| Data file | `/usr/share/ilibx/locale.bin` |
| Tools | `ilibx-dump`, `datagen` |

Name clashes and clashes of the C symbol prefix have not been checked yet (§7 #20).

<a id="open-issues"></a>
## 7. Open Issues

The open-issue numbers are shared by the HLD and [LLD §6](LLD_ilibx.md#open-issues). This table lists only the high-level items; the other numbers are in the LLD.

| # | Issue | Related sections |
|---|---|---|
| 1 | Decide the native API scope (FR list) | §3.2 |
| 14 | Confirm that webOS Yocto provides rustc 1.85 or later (appears to be 1.75 as of 2026-11-27). If it does, finalize 1.85 and edition 2024 in TC06; if not, decide TC06 again | TC06 |
| 15 | Quality attribute targets, the criteria for setting them, and the benchmark procedure | §3.3, LLD §3.2 |
| 17 | **How to handle locale data: the flutter_ilib form (one file per locale holding every kind of data) / the iLib JS form (one file per kind of data under each locale directory).** Needs review and further investigation. Criterion: pass the flutter_ilib expectations (BC02). If the iLib JS form is chosen, use iLib JS data of the same version as the current baseline in BC04 | BC02, BC04, FR1-4, §4, §6.5, LLD §5.1.2, §5.2.5, §5.2.8, §5.5 |
| 18 | Feature scope to provide on MCUs | §2.1, §6.4 |
| 19 | PoC of the Rust sharing setup: confirm that sharing works with cdylib + ilibx-rust + two apps (how to check is in LLD §5.3) | §5.3, TC03 |
| 20 | Check for name clashes of ilibx (npm, crates.io, internal repositories) and of the C symbol prefix `ilibx_` | §5.4, §6.6 |
| 21 | Order and timing of widening the supported platforms beyond the initial target (webOS Linux): other Linux distributions, macOS, Windows and so on. Other languages and platforms of the long-term goal (§1.1), such as JS/TS and browsers/WASM, are decided after that | §1.1, TC07, §5.1 |

<a id="references"></a>
## 8. References

| Resource | Link |
|---|---|
| LLD ilibx | [LLD_ilibx.md](LLD_ilibx.md) |
| flutter_ilib | https://github.com/iLib-js/flutter_ilib |
| LLD flutter_ilib | https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md |
| iLib | https://github.com/iLib-js/iLib |
| CLDR | https://cldr.unicode.org/ |
