<!-- translated-from: docs/ko/HLD_ilibx.md blob dac15a5bf2f5 -->
# (HLD) ilibx

> **Korean version**: [ko/HLD_ilibx.md](../ko/HLD_ilibx.md). The Korean version is the authoring source, and this English version is translated from it. To change the content, edit the Korean version first.

| Date | Changes |
|---|---|
| 2026-12-15 | Initial draft |
| 2026-12-22 | iLib JS is now the porting source and the baseline for results (flutter_ilib is a secondary reference). Added Ubuntu 24.04 or later to the initial targets. Added the binding rules, the MCU term, the semver rules (including 0.x versions) and the C function naming rule. Refined BC03, QA03, QA07 and QA08. The porting rationale in AD02 and AD04 now refers to iLib JS. Added the first target of the native API scope. Chose JSON in the flutter_ilib form, generated with `ilib-assemble`, as the locale data source, and closed §7 #17. Closed §7 #19 after the PoC confirmed sharing |
| 2026-12-23 | Separated the OS-specific work from ilibx-ffi into platform packages (`ilibx-<platform>`). Aligned the platform layer and core terms, TC03–TC05, FR6-2, QA09, §5.1, §5.2, AD01, AD06 and §7 #21 with this. Decided to keep no global current locale and to use the system locale only when the caller does not pass one (FR1-2, FR1-3). Aligned QA07, Figure 4-1 and Figure 5-2 with this |
| 2026-12-24 | Moved data selection and custom data merging to `ilib-assemble`, and removed the exclusion list of datagen (FR16-1, QA10, AD01, Table 4-2) |
| 2026-12-29 | Decided to install the locale data as a data library (`libilibx_data.so`) that `libilibx.so` links dynamically (TC03, AD05), and to have no initialization function (FR1-1). Aligned QA02, QA04, QA07, §4, §5 and AD01 with this |

> **About this document**: This is the high-level design (HLD) of ilibx. It sets out the goals of ilibx, the reasons for choosing this structure, and the boundaries between components. Details such as component internals, sequences, the list of C functions and the data format are covered in the [LLD](LLD_ilibx.md). If the two documents disagree, fix this document first and then align the LLD.
>
> **The locale data source is JSON in the flutter_ilib form (one file per locale holding every kind of data).** It is generated from the iLib JS data with `ilib-assemble` (BC04).

<a id="document-descriptions"></a>
## 1. Document Descriptions

### 1.1 The Purpose of Document

ilibx is an i18n library for native apps such as Rust apps, LVGL apps and C apps. JS apps and Flutter apps get locale-appropriate date, number and time zone formatting from iLib JS and flutter_ilib respectively. The purpose of ilibx is to let native apps get the same results as these.

It is implemented by porting the logic of the original, iLib JS, to Rust, with flutter_ilib as a secondary reference. A device holds only one library and one data file, and all apps share them. Custom data needed for a platform or product is merged into the base locale data at build time.

In the long term, the goal is a next-generation iLib that replaces iLib regardless of language or platform. The first version covered by this document, however, targets only native apps and does not include other environments such as JS/TS or browsers. Even so, the core, the C ABI and the `locale.bin` format make no assumptions about a particular platform such as webOS. This is so that the structure does not have to be redesigned when the targets widen later.

This document describes the goals of ilibx and its architectural drivers (constraints, functional requirements, quality attributes), the system boundary, the relationships between components, and the main design decisions with their rationale. Detailed design is covered in the LLD and the review proposals, and none of them goes beyond the scope set by the HLD.

### 1.2 The Scope of Document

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

- The development and maintenance of iLib JS and flutter_ilib (ilibx uses iLib JS as the porting source and flutter_ilib as a secondary reference)
- The internals of CLDR and ilib-assemble
- Individual apps that use ilibx, LVGL itself, each platform (webOS and others) and its build system (Yocto and others)
- Support for languages and platforms outside native apps, which belongs to the long-term goal (§1.1)
- Handling of translated strings (ResBundle). On webOS, libwebosi18n handles this

### 1.3 The Organization of Document

| Chapter | Title | Contents |
|---|---|---|
| 1 | Document Descriptions | Purpose, scope, structure, terms |
| 2 | Project Overview | Goals and resulting structure |
| 3 | Architectural Drivers | Constraints, functional requirements, quality attributes |
| 4 | System Context | System boundary and external entities |
| 5 | Architecture Design | Components (static), execution flow (dynamic), deployment (physical), external interface principles |
| 6 | Design Decisions | Decisions, rationale, alternatives considered |
| 7 | Open Issues | Items not yet decided at the high level |
| 8 | Reference | Reference documents |

§1–§4 match the format and IDs of the same chapters in [LLD_flutter_ilib](https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md). flutter_ilib has no separate HLD and keeps this content in its LLD; ilibx separates the high-level design from the detailed design.

### 1.4 Terminology and Definitions

Terms about the internal structure of `locale.bin` (document, locale chain, value reference) are in [LLD §1.4](LLD_ilibx.md#document-descriptions).

| Term | Description |
|---|---|
| iLib | The JS i18n library of webOS. It has locale data processed from CLDR data and the formatting logic |
| flutter_ilib | An i18n package for Flutter that ports iLib to Dart. ilibx uses it as a secondary reference during porting and for comparing requirements (FR IDs) |
| CLDR | Unicode Common Locale Data Repository. The origin of iLib locale data |
| BCP-47 | The standard for locale tags (e.g. `ko-KR`, `zh-Hant-TW`) |
| Script | The writing system used to write a language. In a locale tag it is written as an ISO 15924 code (e.g. `Hant` in `zh-Hant-TW`) |
| C ABI | The C-style function calling convention. Almost every language can call other libraries this way, so it is used as the public interface of a shared library |
| Core, core logic | The logic ported from iLib JS: date and number formatting, calendar, time zone and plural calculation, and locale data lookup. It is in the ilibx-core package and does not depend on apps or the OS |
| Language binding | Code that lets an app's language call the C ABI. Examples: ilibx-rust, the Dart FFI binding. C / LVGL apps use `ilibx.h` directly and do not need it |
| Platform layer, platform package | The platform layer is the layer that provides the values obtained from the platform (an OS or an MCU environment). The small package that implements it for each platform is called a platform package (`ilibx-<platform>`), and it is separate from ilibx-ffi, which handles the C ABI. The initial version has only ilibx-linux, shared by webOS and Ubuntu; the MCU one is decided in §7 #18 |
| OS | The operating system from which the platform layer obtains values such as files, the clock, the time zone and the locale. Examples: webOS and Ubuntu (initial targets), other Linux distributions, macOS, Windows |
| MCU | Microcontroller unit. A small processor with little memory and storage, where programs run without an OS or on a small real-time OS (RTOS). The initial version does not support MCUs, but keeps the core separate from the OS so that they can be supported later (AD04, §7 #18) |
| Build machine | The PC or CI server that builds the library and the data, as opposed to the device on which apps run |
| crate / Cargo package | A unit of code that the Rust build tool (Cargo) builds as one unit |
| cdylib | The form of a Rust shared library exposed through the C ABI. `libilibx.so` takes this form |
| soname | The name of a shared library with its ABI version (`libilibx.so.1`) |
| `no_std` | A declaration that the code does not use `std`, the part of the Rust standard library that needs an OS, and uses only `core` (and `alloc` if needed). Files, time, threads and so on cannot be used |
| alloc | Heap allocation (`String`, `Vec` and so on) that is available even under `no_std` |
| mmap | An OS feature that maps a file into the memory address space. Processes that map the same file share its physical pages |
| `locale.bin` | The binary data file converted from locale JSON at build time. It is installed on the device inside the data library |
| Data library | The shared library that holds the contents of `locale.bin` as they are (`libilibx_data.so`). It contains no code, and `libilibx.so` links it dynamically |
| Dynamic loader | The OS component that finds the shared libraries a program depends on, maps them into memory and binds their symbols |
| PSS | Proportional Set Size. Memory usage where shared memory is divided by the number of processes sharing it |

<a id="project-overview"></a>
## 2. Project Overview

### 2.1 Goals

ilibx aims to be a native i18n library that meets all of the following six goals. The basic premise is to produce the same results as webOS's existing iLib (iLib JS) for the same locale and the same input (BC02).

1. Extensibility: easy to support new languages (Rust, C and so on) and new OSes. Also consider OS-less MCUs
2. Custom data: custom data for a platform or product can be merged on top of the base locale data at build time. Per-app overrides at runtime are not needed
3. Sharing: only one library and one data file per device, shared by all apps
4. Memory: low usage, managed safely
5. No ICU dependency: no ICU4C, no ICU4X-family crates, no ICU bindings
6. Single version: all apps use the same version of the library and data

### 2.2 Structure

The structure that follows from these goals is **one shared `.so` + C ABI + one shared data file + data merged with custom data at build time**, and the implementation language is Rust. The structure is decided before the language; the rationale per goal is in [§6 AD01](#design-decisions), and the rationale for the language in AD02.

<a id="architectural-drivers"></a>
## 3. Architectural Drivers

### 3.1 Constraints

#### 3.1.1 Business Constraints

**[Table 3-1]** Business Constraints

| ID | Constraint | Description |
|---|---|---|
| BC01 | Open-source license (Apache-2.0) | The repository is distributed under the Apache License 2.0. Contributions and redistribution follow the license |
| BC02 | Same results as iLib JS | For the same locale and the same input, produce the same results as iLib JS. Follow the iLib JS results even where they differ from real-world rules or from other libraries such as ICU (e.g. daylight saving time for past dates is calculated the same way as iLib JS). The baseline is the expectations of the iLib JS tests for features within the native API scope (§3.2). The flutter_ilib test expectations (21,527 cases) serve as a secondary check; where they differ from the iLib JS expectations, iLib JS wins. The exception is data where the webOS custom data differs from the iLib JS data: its expectations are written in flutter_ilib, so the flutter_ilib expectations are used for it. The expectations are updated only when a change in iLib JS is applied (BC04) |
| BC03 | Supported locales | Support the same locales as iLib JS. This includes every locale flutter_ilib supports. The locale list supported in the initial version targets the set of locales flutter_ilib supports |
| BC04 | Upstream version tracking | The current baseline is iLib JS v15.0.0 (based on CLDR 48.2), and the logic is ported from it. flutter_ilib, which ports the same version, serves as a secondary reference. The data source is JSON in the flutter_ilib form, generated from the iLib JS data of this version with `ilib-assemble`. The baseline is not fixed. When the logic or data of iLib JS changes, ilibx is updated based on that change. flutter_ilib is updated at the same time, so that no change is missed between the two libraries. Logic and data are updated together |

\*BC: Business Constraint

#### 3.1.2 Technical Constraints

The implementation rules for keeping each constraint, and how they are checked, are in [LLD §4](LLD_ilibx.md#implementation-rules).

**[Table 3-2]** Technical Constraints

| ID | Constraint | Description |
|---|---|---|
| TC01 | Implemented in Rust, no ICU dependency | The main language is Rust. ICU4C, ICU4X-family crates (including general utilities such as zerovec and yoke) and ICU bindings are not used anywhere in the build, linking or data |
| TC02 | Exposed through the C ABI | The only public interface is the C ABI. Rust apps also call the C ABI through ilibx-rust |
| TC03 | Shared library + one shared data file | One shared library (`libilibx.so`, cdylib) and one data library (`libilibx_data.so`) per device. Both are shipped in the same release and the same package. `libilibx.so` links the data library dynamically, and an app does not start if the data library is missing. This applies to Linux (webOS, Ubuntu); how data is placed on another platform is decided when that platform is to be supported |
| TC04 | Single version | Apps do not statically include the core logic. ilibx-rust does not have ilibx-core, ilibx-ffi or a platform package as Cargo dependencies; it holds only the C function declarations and links to `libilibx.so` dynamically at runtime |
| TC05 | Core is `no_std` + alloc | ilibx-core does not use OS features (files, mmap, clock, time zone, environment variables, threads) directly. Values that must come from the OS, such as the clock, the time zone and the system locale, are looked up by the platform layer and passed to ilibx-core as arguments. Locale data comes in only as `&[u8]`. Of the Rust standard library, only `core` and `alloc` are used |
| TC06 | Minimum Rust version | The minimum supported version (`rust-version`) is 1.85 and the edition is 2024 |
| TC07 | Target platform | The initial targets are webOS Linux (armv7) and Ubuntu 24.04 or later (x86_64). Ubuntu is included so that ilibx can be developed and used without a webOS device. Other native platforms (other Linux distributions, macOS, Windows and so on) are kept supportable by the structure but are outside the initial scope (§7 #21). MCUs are outside the initial scope (§7 #18) |
| TC08 | Minimal dependencies | Keep external crates to a minimum. Before adding one, first check whether it supports `no_std` and whether it depends on ICU, and pin `Cargo.lock` |
| TC09 | No JSON parser on the device | JSON is read only at build time, by datagen (the tool that converts locale JSON into `locale.bin`). `libilibx.so` on the device reads only data in the `locale.bin` format |

\*TC: Technical Constraint

### 3.2 Functional Requirements

The FR IDs of the flutter_ilib LLD (FR1–FR13) are reused as they are, so the requirements of the two libraries can be compared one to one. Requirements that only ilibx has start at FR14. The detailed behavior of FR2–FR13 is the same as iLib JS (BC02), so this table states them only at the feature level. The first target of the native API scope is to support every feature flutter_ilib provides; these are FR2–FR12 in the table below. The detailed scope and other iLib JS features are decided in §7 #1. The LLD sections and test scenarios for each requirement are in [LLD §3](LLD_ilibx.md#requirements-traceability).

**[Table 3-3]** Functional Requirements

| Group | ID | Function | Description |
|---|---|---|---|
| Data loading | FR1-1 | Initial data loading | There is no initialization function for apps to call and no "ready" state. The dynamic loader maps the locale data together with `libilibx.so` (TC03) |
| | FR1-2 | Locale change | There is no function to set a global current locale (an intentional difference from iLib JS). An object keeps using the locale set when it was created; when the locale changes, the app creates a new object |
| | FR1-3 | Default locale | If the caller passes a locale, that locale is used. The locale set in the OS (the system locale) is used only when the caller does not pass one. The platform layer reads the system locale in the way of each OS (LLD §6 #23) |
| | FR1-4 | Locale data lookup | Give the same result as the locale data merge in iLib JS. The details are TBD (LLD §5.2.5) |
| | FR1-5 | Releasing locale data | Not applicable. Apps do not need to release locale data |
| Locale | FR2-1 | BCP-47 parsing | Parse, normalize and validate locale tags |
| | FR2-2 | Available locales | Return the list of locales in `locale.bin` |
| Locale info | FR3-1 | Locale metadata | Return locale conventions such as clock, calendar, time zone, currency, separators and digits |
| Date format | FR4-1 | Date and time formatting | Turn a point in time into a string using locale patterns and options |
| | FR4-2 | Calendar-specific formatting | Format the date in the formatter's calendar |
| | FR4-3 | Localized names and digits | Use localized names of date components and native digits |
| | FR4-4 | Format metadata | Return the pattern, clock, calendar, component order and so on |
| Calendar | FR5-1 | Calendar rules | Number of months, month lengths and leap-year rules for the calendars that iLib JS supports and that fall within the native API scope (§3.2) |
| | FR5-2 | Conversion between calendars | Convert a date into a date of another calendar |
| | FR5-3 | Unsupported calendars | Report with an error code |
| Time zone | FR6-1 | Offset and daylight saving time | Compute offsets, daylight saving time and display names from iLib zoneinfo data. Not delegated to ICU |
| | FR6-2 | System time zone | `local` follows the system time zone of the OS. It does not use zoneinfo; it uses the offsets the OS gives (as iLib and flutter_ilib do). The platform layer reads it in the way of each OS |
| | FR6-3 | Time zone list | Return the list of time zone IDs (optionally by country) |
| Number format | FR7-1 | Number formatting | Format numbers according to options |
| | FR7-2 | Percent formatting | Use the locale percent pattern |
| | FR7-3 | Currency formatting | Format currency amounts |
| Currency | FR8-1 | Currency metadata | Code, name, symbol, number of decimal places |
| Duration format | FR9-1 | Duration formatting (text) | Format durations as text |
| | FR9-2 | Duration formatting (clock) | The hh:mm:ss form |
| | FR9-3 | RTL output | Output direction marks suitable for RTL locales |
| Country | FR10-1 | Country lookup | Country code ↔ localized name, and the list |
| Script | FR11-1 | Script metadata | Return script information (code, name, direction and so on) |
| Case | FR12-1 | Case conversion | Convert case following language-specific rules. How it is handled is decided in LLD §6 #8 |
| Version | FR13-1 | Version information | Return the library version and the data version (source information) |
| C ABI | FR14-1 | Formatter lifecycle | Formatters are handled through three functions: create, use and free |
| | FR14-2 | Returning results | Results are written as UTF-8 into a buffer supplied by the caller. Behavior when the buffer is too small is TBD |
| | FR14-3 | Reporting errors | Errors are reported as numeric codes. A panic never crosses the C ABI boundary |
| Rust apps | FR15-1 | ilibx-rust | Rust apps use ilibx through a safe Rust API without handling the C ABI directly |
| Data tools | FR16-1 | Data generation | Convert all data in the locale data source (JSON) into `locale.bin`. Selecting the data to include and merging custom data for a platform or product (§2.1 goal 2) are done by `ilib-assemble` when the source is generated |
| | FR16-2 | Data dump | Print the contents of `locale.bin` (`ilibx-dump`) |

### 3.3 Quality Attribute

The target value of each quality attribute, and the criteria for setting it, are not decided yet (TBD, §7 #15). The "reference" values in the table are given for comparison only and are not targets. Test cases and benchmark procedures are in [LLD §3.2](LLD_ilibx.md#requirements-traceability).

The quality attributes are grouped into seven categories (Transparency, Consistency, Reliability, Portability, Performance, Flexibility, Compatibility). The goals in §2.1 are the requirements ilibx must satisfy; this grouping gives the quality perspectives from which the result is checked. The two frames overlap (for example, goal 1 extensibility and Portability, goal 2 custom data and Flexibility, goal 4 memory and Performance, goal 6 single version and Consistency). The following categories are missing from the table or are also covered outside it.

- Transparency: has no quality attribute. Version information is covered in FR13-1, and documentation policy in the README and the contribution guide.
- Consistency: the baseline for matching results is BC02.
- Compatibility: compatibility with existing iLib options (API scope) is decided in §7 #1. This table holds only C ABI compatibility.

**[Table 3-4]** Quality Attributes

| ID | Category | Attribute | Scenario | Difficulty | Importance |
|---|---|---|---|---|---|
| QA01 | Performance | Memory (sharing effect) | When the number of running apps that do the same work goes from one to two, the increase in total PSS is smaller than with the JSON approach. Target TBD | TBD | TBD |
| QA02 | Performance | Performance (first call) | Time until the first API call completes, including the time to read the locale data from storage for the first time. Target TBD | TBD | TBD |
| QA03 | Performance | Performance (date formatting) | Average time of one non-initial `format()` call when the formatter is reused. Target TBD (reference: flutter_ilib v2.0 O26 309 µs/op; iLib JS (Node) to be measured) | TBD | TBD |
| QA04 | Performance | Size | Size of `libilibx.so` and the data library. Target TBD (measured after a real `locale.bin` is built) | TBD | TBD |
| QA05 | Reliability | Safety | Invalid data or input returns an error code without a panic | TBD | TBD |
| QA06 | Reliability | Test coverage | Test coverage of each package and file is at or above the target. Target TBD (reference: 80% in a review proposal) | TBD | TBD |
| QA07 | Reliability | Thread safety and re-entrancy | The C functions of `libilibx.so` are thread-safe and re-entrant: they are safe to call at the same time from different threads, and use no internal static buffers or hidden global mutable state, taking all the state they need through arguments (handles and caller-supplied buffers), so they return the same result for the same input. Results for the `local` time zone (FR6-2) may change with the OS time zone setting and the current time, and results when the caller does not pass a locale (FR1-3) may change with the system locale; this is not treated as a violation of this attribute. The scope of thread-safety guarantees for handles is decided in LLD §6 #11. Calling the C functions from a signal handler (a function that handles signals sent by the OS) is not supported | TBD | TBD |
| QA08 | Consistency | Matching results across bindings | Calling the C functions directly from C and calling them through ilibx-rust (and other bindings later) give the same results for the same test inputs (the BC02 expectations). The binding layer (string and buffer conversion) should not change results | TBD | TBD |
| QA09 | Portability | Portability | Supporting a new native OS only adds the platform package (`ilibx-<platform>`) of that OS. It does not change ilibx-core, the logic of ilibx-ffi or the C functions | TBD | TBD |
| QA10 | Flexibility | Data customization | A `locale.bin` that fits a platform or product can be built by changing only the input of `ilib-assemble` (module list, locale list, custom data), without code changes (FR16-1) | TBD | TBD |
| QA11 | Compatibility | C ABI compatibility | An app built against an older `.so` runs on a newer `.so` with the same soname without being rebuilt. Versions follow the semver rules (§5.4) | TBD | TBD |

<a id="system-context"></a>
## 4. System Context

ilibx spans two areas: build time and device runtime. At build time it converts the locale data source (JSON in the flutter_ilib form) into `locale.bin` and builds the data library that contains it; on the device, apps in several languages call the same `libilibx.so` through the C ABI.

**[Figure 4-1]** System Context Diagram

```mermaid
graph LR
    subgraph build["Build time (build machine, CI)"]
        SRC["Locale data source<br/>(flutter_ilib form JSON)"]
        GEN["ilibx datagen"]
        BIN["locale.bin"]
        SRC --> GEN
        GEN --> BIN
    end

    subgraph device["Device (native platform, initially webOS Linux and Ubuntu)"]
        RUST["Rust app<br/>(ilibx-rust)"]
        CAPP["C / LVGL app<br/>(ilibx.h)"]
        FLUT["Flutter app<br/>(Dart FFI, later)"]
        OTHER["Python, Node, etc.<br/>(later)"]
        SO["libilibx.so<br/>(ilibx)"]
        DATA["libilibx_data.so<br/>(locale data)"]
        OS_SETTINGS["OS settings<br/>(time zone, locale)"]

        RUST --> SO
        CAPP --> SO
        FLUT -.-> SO
        OTHER -.-> SO
        SO -->|dynamic linking| DATA
        SO -->|system time zone, system locale| OS_SETTINGS
    end

    BIN -->|built into the data library and installed| DATA
```

> **Notation**: Solid lines are relationships in the first version; dotted lines are relationships that may come later.

**[Table 4-1]** Entity Responsibility Catalog for System Context

| Entity | Responsibility |
|---|---|
| ilibx (`libilibx.so`) | The subject of this document. Provides locale-specific formatting and information for dates, numbers, time zones and so on through the C ABI |
| `locale.bin` | The locale data file built at build time. It is not installed on the device directly; its contents are put into the data library when that library is built |
| Data library (`libilibx_data.so`) | The shared library installed on the device that holds the contents of `locale.bin`. Read-only |
| Locale data source | Locale JSON in the flutter_ilib form. As in flutter_ilib `assets/locale/`, one file per locale holds every kind of data |
| datagen | The generator that converts JSON into `locale.bin`. Runs only on the build machine |
| Rust app | A native app that uses ilibx through ilibx-rust |
| C / LVGL app | An app that calls the C functions directly using `ilibx.h` |
| Flutter app, apps in other languages | Apps that may later use ilibx through a language binding |
| OS settings (time zone, locale) | Provide the system time zone and the system locale. The OS-specific lookup methods are covered in LLD §5.2.1 |

**[Table 4-2]** Relationship Responsibility Catalog for System Context

| Relationship | Responsibility |
|---|---|
| App → `libilibx.so` | C ABI function calls. Dynamic linking within the same process, with no IPC |
| `libilibx.so` → data library | Dynamic linking. The dynamic loader maps the data read-only, and multiple processes share the page cache |
| `libilibx.so` → OS settings | System time zone lookup, and system locale lookup when the caller does not pass a locale |
| Data source → datagen → `locale.bin` → data library | Data conversion at build time. Data is never updated separately on the device |

<a id="architecture-design"></a>
## 5. Architecture Design

### 5.1 Static Perspectives

ilibx consists of four Cargo packages and two tools used on the build machine (the data generator datagen and the data dump tool ilibx-dump) in one repository. The four packages are released together with the same version number. Package internals and the repository structure are covered in [LLD §5.1](LLD_ilibx.md#detailed-design).

**[Figure 5-1]** First Decomposition Diagram

```mermaid
graph TD
    RAPP["Rust app"]
    CAPP["C / LVGL app"]
    RS["ilibx-rust<br/>Rust binding"]
    FFI["ilibx-ffi<br/>C ABI layer"]
    PLAT["ilibx-linux<br/>platform layer"]
    CORE["ilibx-core<br/>core logic"]
    GEN["datagen<br/>locale.bin generator"]
    DUMP["ilibx-dump<br/>locale.bin dump tool"]

    RAPP --> RS
    RS -->|C ABI| FFI
    CAPP -->|C ABI| FFI
    FFI --> CORE
    FFI --> PLAT
    DUMP -.-> CORE
```

> **Notation**: The dotted line means a tool may use the core directly (see the dependency rules below). Whether datagen uses the core depends on the implementation language of datagen (LLD §6 #2).

**[Table 5-1]** Element Responsibility Catalog for First Decomposition

| Element | Responsibility | Output |
|---|---|---|
| ilibx-core | Core logic: formatting, calendars, time zones, plurals, looking up values in `locale.bin`. All logic ported from iLib JS lives here. Does not use OS features directly (TC05) | None. Built into `libilibx.so` together with ilibx-ffi |
| ilibx-ffi | The C ABI layer. The entry point every app calls: it exposes the C functions and converts input values into the form the core uses. It receives the values obtained from the OS from the platform layer and passes them to the core, and holds no OS-specific code | `libilibx.so` (cdylib) |
| ilibx-linux (platform layer) | Provides platform-specific functionality: passing on the location and size of the locale data (on Linux, in the data library mapped by the dynamic loader), and looking up the system time zone and the system locale. Everything that differs by OS lives in the platform layer. The interface is decided in LLD §6 #23 | None. Built into `libilibx.so` together with ilibx-ffi |
| ilibx-rust | A binding that lets Rust apps use ilibx without handling the C ABI directly. It handles string conversion, result buffer management and freeing. It holds no logic | None. Compiled into each Rust app executable |
| datagen | Data generator. Converts the locale data source into `locale.bin` (FR16-1) | Executable (used only on the build machine) |
| ilibx-dump | Data dump tool. Prints the contents of `locale.bin`, used to compare the generated result and looked-up values with the source JSON (FR16-2) | Executable (used only on the build machine) |

**Dependency rules**

- ilibx-rust does not have ilibx-core, ilibx-ffi or a platform package as Cargo dependencies (TC04). It uses ilibx features by calling the C functions of `libilibx.so` through dynamic linking. If they were Cargo dependencies, the core logic would be copied statically into apps, breaking sharing and the single version.
- ilibx-rust holds no logic. If decisions such as choosing defaults or interpreting locales were copied into each app, results could differ depending on when the app was built.
- ilibx-core does not use OS features directly and receives data only as `&[u8]` (TC05). The platform layer provides the values that must come from the OS, such as the clock, the time zone and the system locale, and the locale data, and ilibx-ffi passes them to ilibx-core.
- The C ABI and language bindings (ilibx-ffi, ilibx-rust and so on) are kept in separate packages from OS-specific functionality (the platform layer). `libilibx.so` contains ilibx-core, ilibx-ffi and the one platform package that matches the build target. The platform package is included only in `libilibx.so`, not in apps or language bindings.
- Tests and tools built in the same repository with the same version may use ilibx-core directly, because they are not apps installed on the device.

**Extension**: To support a new programming language, add a language binding; to support a new OS, add a platform package. Language bindings and platform packages do not affect each other, and adding either one does not change ilibx-core or the logic of ilibx-ffi.

| Target | What is newly built |
|---|---|
| C / LVGL app | Nothing. Call directly through `ilibx.h` |
| Rust app | ilibx-rust |
| Flutter app (later) | Dart binding (Dart FFI) |
| Python, Node, etc. (later) | A binding for that language |
| Other native OSes (macOS, Windows and others, later) | The platform package of that OS (e.g. `ilibx-macos`, QA09). The C functions and the core stay as they are |
| MCU (possibility) | An MCU platform package (§7 #18) |

The only language binding built in the initial version is ilibx-rust. C / LVGL apps use `ilibx.h` without a binding. How to bind another language is decided when supporting that language is decided (§7 #21). A binding for any language follows the same rules as ilibx-rust: it holds no logic, does not include ilibx-core or a platform package, and only calls the C functions of the shared `libilibx.so`.

The same applies to the OS: there is one platform package per OS, and it is used no matter which language makes the call. For example, even if a Dart or Node binding is added later, calls on Linux still use the ilibx-linux inside `libilibx.so`.

### 5.2 Dynamic Perspectives

**[Figure 5-2]** Component & Connector Diagram

```mermaid
graph LR
    RAPP["Rust app"] --> RS["ilibx-rust"]
    RS -->|C ABI| FFI["ilibx-ffi"]
    CAPP["C / LVGL app"] -->|C ABI| FFI
    FFI -->|requests, locale data| CORE["ilibx-core"]
    FFI -->|requests for OS values| PLAT["ilibx-linux"]
    PLAT -->|locale data reference| DATA["libilibx_data.so"]
    PLAT -->|system time zone, system locale| OS_SETTINGS["OS settings<br/>(time zone, locale)"]
```

**[Table 5-2]** Connection Responsibilities

| Connection | Responsibility |
|---|---|
| Rust app → ilibx-rust → ilibx-ffi | Rust apps call the C ABI through ilibx-rust. ilibx-rust is code inside the app executable, so at runtime it is the same as the app calling the functions of the `.so` directly |
| C / LVGL app → ilibx-ffi | C apps call the C ABI directly. Every app runs the same code in the same `.so`, so the results are the same |
| ilibx-ffi → ilibx-core | Passes requests received through the C ABI to the core logic, and hands over the locale data received from the platform layer as `&[u8]`. ilibx-core looks up and interprets the values in the locale data |
| ilibx-ffi → ilibx-linux | Requests the locale data and the values obtained from the OS, such as the system time zone and the system locale |
| ilibx-linux → data library, OS settings | Refers to the data in the data library mapped by the dynamic loader, and reads the system time zone and the system locale of the OS |

Sequences for initialization, formatting and data lookup, error handling and thread safety are covered in [LLD §5.2](LLD_ilibx.md#detailed-design).

### 5.3 Physical Perspectives

**[Table 5-3]** Deployment

| Location | What is placed there |
|---|---|
| Device | One `libilibx.so.1` (shared library, C ABI) and one `libilibx_data.so` (data library) (TC03) |
| App executable | For Rust apps, the ilibx-rust binding. The core logic and data are not included (TC04) |
| Build machine, CI | datagen, ilibx-dump, the locale data source, the iLib JS test expectations, the flutter_ilib test expectations (secondary) |

A PoC confirmed that two Rust apps share the same `libilibx.so.1`. Sharing of the data library is checked when the first C function that reads locale data is implemented. How to check sharing, and details such as install paths, package split and Yocto recipes, are covered in [LLD §5.3](LLD_ilibx.md#detailed-design).

### 5.4 External Interface Principles

ilibx has two contracts.

| Interface | Connects | Principles | Details |
|---|---|---|---|
| C ABI (`ilibx.h`) | App ↔ `libilibx.so` | Follows FR14-1–3 and TC02. In addition, there are no callbacks, and C function names are exposed unmangled, with the `ilibx_` prefix | LLD §5.4 |
| `locale.bin` | datagen ↔ `libilibx.so` | Only datagen and the `.so` from the same release need to match. Data is never updated separately on the device. The symbols of the data library are an internal interface used only by `libilibx.so` and are not part of the public C ABI (TC02) | LLD §5.5 |

**Compatibility**: Apps built earlier must be able to call a newer `.so`. Versions follow the Semantic Versioning (semver) rules. Backward compatibility is kept for as long as possible, and the major version changes only when an incompatible change occurs. Adding C functions is fine; changing or removing an existing function bumps the major version, together with the major version of the soname (`libilibx.so.1` → `libilibx.so.2`). Deprecated functionality is removed only at the start of a new major version.

**0.x versions**: Before 1.0.0, incompatible changes and the removal of deprecated functionality are allowed, but the minor version and the soname version are bumped together. Compatibility within the same soname is therefore kept in 0.x as well. When moving to 1.0.0, the soname stays the same if there is no incompatible change. For this reason, the soname number may differ from the major version of the library.

<a id="design-decisions"></a>
## 6. Design Decisions

This chapter collects the decisions and rationale from the earlier design reviews.

**[Table 6-1]** List of design decisions

| ID | Decision | Related |
|---|---|---|
| AD01 | Structure: one shared `.so` + C ABI + one shared data file + data merged with custom data at build time | §2, TC02, TC03 |
| AD02 | Implementation language: Rust | TC01 |
| AD03 | Rust apps also go through the C ABI (ilibx-rust) | TC02, TC04 |
| AD04 | The core is `no_std` + alloc | TC05 |
| AD05 | Locale data is converted into `locale.bin` and built into the data library at build time; the device only maps it | TC03, TC09, FR1-1 |
| AD06 | Name: ilibx; the package for Rust apps is ilibx-rust | — |

\*AD: Architecture Decision

### 6.1 AD01 Structure

The structure is decided before the language. Only one structure meets all six goals (§2.1).

| Goal | How this structure meets it |
|---|---|
| 1. Extensibility | The public interface is the C ABI. A new language only adds a binding and a new OS only adds a platform package, and the core stays as it is. MCUs are prepared for by separating the core from the OS (AD04) |
| 2. Custom data | At build time, `ilib-assemble` generates JSON with the custom data merged in, and datagen converts it into `locale.bin`. There is no logic that merges custom data at runtime |
| 3. Sharing | Only one `libilibx.so` and one data library. As with libwebosi18n (`.so` + a shared data directory), the library and the shared data are separate and there is one of each |
| 4. Memory | Unused data is left out, and read-only mapping lets processes share the page cache and removes parsing costs. Memory safety comes from the implementation language (AD02) |
| 5. No ICU dependency | iLib-family locale data and the ported code take over what ICU would do. Only the system time zone and the system locale are read from the OS |
| 6. Single version | All apps dynamically link the same `.so` and share the same data library. The versions of the two libraries are tied together as well (TC03) |

### 6.2 AD02 Implementation Language: Rust

The candidates were narrowed to C and Rust. C++ would still need a C ABI layer and has the same memory safety as C, so it gains nothing over them.

| Item | C | Rust | Better |
|---|---|---|---|
| Exposing the C ABI, shipping a `.so` | Supported natively | Needs an `extern "C"` layer and the cdylib setting (once) | C |
| Memory safety | Managed by hand | Guaranteed by the compiler. `unsafe` only at the C ABI boundary and in the data references and OS calls of the platform package | Rust |
| Reading the shared locale data | Offsets and bounds checked by hand | Slice bounds checks and lifetime checks prevent most errors | Rust |
| Porting effort | Large. String, map and pattern parsing all written by hand | Small. The code is ported while keeping the logic structure of the original (iLib JS) | Rust |
| Keeping results matched | Hard, because the structure differs from the original | Easy, because the structure is similar to the original | Rust |
| Unicode handling without ICU | Unicode tables (case mapping and so on) must be built in by hand | The standard library (`core`) has UTF-8 and case-mapping tables | Rust |
| Binary size | Smallest | Larger. Only one per device, so independent of the number of apps | C |
| OS-less MCU | Possible | Possible if the core is `no_std` | C |
| Team familiarity | High | Needs learning | C |

**Judgment**: Of the items where C is ahead, exposing the C ABI and shipping a `.so` are one-time setup costs, and the size difference does not grow with the number of apps in a shared setup. The difference that remains is safety. i18n code is mostly string and buffer handling, and a memory error in a shared `.so` used by many processes affects every app. Because matching results is a basic requirement, Rust, which allows porting while keeping the logic structure of the original, is also ahead in long-term maintenance cost.

**When to reconsider**: if there is an organizational restriction on using the Rust toolchain in Yocto, if the long-term maintainers have only C experience, or if flash space is so tight that a few hundred KB matters.

### 6.3 AD03 Rust Apps Also Go Through the C ABI

Exporting the Rust core through the C ABI and wrapping it in Rust again may look like a detour, but it follows directly from the goals. Keeping only one copy per device requires a dynamic library (goal 3); using the same version requires that apps do not include the core statically (goal 6); and supporting C, LVGL and Dart apps requires the C ABI as the public interface (goal 1). Rust has no ABI that is stable across compiler versions, so even Rust-to-Rust dynamic linking can only go through the C ABI.

| Approach | Code sharing | Data sharing | Problems | Decision |
|---|---|---|---|---|
| ① C ABI + ilibx-rust | Shared | Shared | A thin binding goes into each Rust app, and every call with a string argument or a string result converts and copies it as a C string | **Adopted** |
| ② Core linked statically + only data shared | Per app | Shared | Each app contains the core from its own build time, so apps on the same device may give different results | Rejected (goal 6) |
| ③ Rust dylib (`-C prefer-dynamic`) | Shared | Shared | The library and every app must be built with the same rustc version and options, and the Rust standard library `.so` must be shipped separately | Rejected |
| ④ A stable Rust-to-Rust ABI with abi_stable or similar | Shared | Shared | Adds an external crate dependency, and the C ABI is still needed, so two ABIs must be maintained | Rejected |
| ⑤ IPC service | One service | Inside the service | IPC cost on every call. Not suitable for frequently called features such as date formatting | Rejected |

The two-layer structure of a system library exposed through a C ABI plus language bindings is common (openssl, libgit2, sqlite and others), and in-house, libwebosi18n + webosi18n-rs works the same way.

### 6.4 AD04 The Core Is `no_std` + alloc

- MCUs are not in the current product plan (Rust, LVGL and C apps on webOS), but because they are a possibility, the core is `no_std` from the start. MCU support is decided in §7 #18. Using `std` inside the core is a compile error, so the rule is enforced at compile time, and when an MCU is needed only an MCU platform package has to be added.
- Heap allocation (alloc) is allowed. `String` and `Vec` can be used, so the code can be ported while keeping the logic structure of the original (iLib JS). If a heapless MCU has to be supported, the alloc dependency will be removed then; the rules to follow for that are in LLD §4.

### 6.5 AD05 Convert at Build Time, Install as a Data Library

- The JSON parser exists only in datagen, which runs at build time, and the device only maps the data read-only (TC09, FR1-1). The per-app cost of parsing JSON and the heap copies it creates go away, and processes that map the same file share its physical pages (QA01). Because there is no parsing, the asynchronous loading and "ready" notification of flutter_ilib are not needed.
- Three ways of placing `locale.bin` on the device were compared, and the data library (`libilibx_data.so`) was chosen (TC03). In all three, processes share the physical pages of the data, so memory usage is not a criterion.

  | Method | Advantage | Disadvantage | Decision |
  |---|---|---|---|
  | Separate `locale.bin` file | An error code can be returned when the file is missing | Locating the file, mapping it and checking its format version must be implemented in `libilibx.so` | Rejected |
  | Included in `libilibx.so` | There is a single file, and versions cannot differ | `libilibx.so` must be rebuilt each time product data changes (QA10) | Rejected |
  | Data library | The dynamic loader locates and maps it. The data can be changed and built on its own | An app does not start if the file is missing. It must be built for each CPU architecture | **Adopted** |

- It is accepted that an app does not start if the data library is missing. It is installed in the same package as `libilibx.so` (TC03), so a missing data library alone is an installation or packaging error.
- Custom data is merged at build time. Per-app runtime overrides are not required, so there are none.
- The format of `locale.bin`, how locales are merged and the generation steps are decided in the LLD.

### 6.6 AD06 Names

- The library is named ilibx. The name shows that it belongs to the iLib family without being tied to a platform (webOS) or a language (Rust).
- Identifiers are always the lowercase `ilibx`. In documents, iLibX may be used as the human-readable form.
- The package for Rust apps is ilibx-rust. As bindings for other languages are added, the language name can be appended in the same way so they are managed consistently.
- Platform packages are named after the OS, as in `ilibx-<platform>`. The initial version has only ilibx-linux.

| Target | Name |
|---|---|
| Whole library / repository / Yocto recipe | `ilibx` |
| Packages | `ilibx-core`, `ilibx-ffi`, `ilibx-linux`, `ilibx-rust` |
| Shared library | `libilibx.so.1` |
| C header | `ilibx.h` |
| C function and type prefixes | `ilibx_`, `Ilibx` |
| Data file / data library | `locale.bin` / `libilibx_data.so` |
| Tools | `ilibx-dump`, `datagen` |

Clashes of the name and of the C symbol prefix have not been checked yet (§7 #20).

<a id="open-issues"></a>
## 7. Open Issues

The open-issue numbers are shared by the HLD and [LLD §6](LLD_ilibx.md#open-issues). This table lists only the high-level items; the other numbers are in the LLD.

| # | Issue | Related sections |
|---|---|---|
| 1 | The detailed native API scope (options of each feature and so on), and whether and in what order to support iLib JS features beyond the first target (the features flutter_ilib provides) | §3.2 |
| 15 | Quality attribute targets, the criteria for setting them, and the benchmark procedure | §3.3, LLD §3.2 |
| 18 | Whether to support MCUs and, if so, the feature scope to provide on them | §2.1, TC07, §6.4 |
| 20 | Check for name clashes of ilibx (npm, crates.io, internal repositories) and of the C symbol prefix `ilibx_` | §5.4, §6.6 |
| 21 | Order and timing of widening support beyond the initial targets (webOS Linux, and Ubuntu 24.04 or later on x86_64) and the initial binding (ilibx-rust). Platforms: other Linux distributions, other architectures, macOS, Windows and so on. Language bindings: Dart, Go, Java and so on. A new OS is supported by adding a platform package (§5.1). Other languages and platforms of the long-term goal (§1.1), such as JS/TS and browsers/WASM, are decided after that | §1.1, TC07, §5.1 |

<a id="references"></a>
## 8. Reference

| Resource | Link |
|---|---|
| LLD ilibx | [LLD_ilibx.md](LLD_ilibx.md) |
| flutter_ilib | https://github.com/iLib-js/flutter_ilib |
| LLD flutter_ilib | https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md |
| iLib | https://github.com/iLib-js/iLib |
| CLDR | https://cldr.unicode.org/ |
