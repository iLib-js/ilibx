<!-- translated-from: docs/ko/LLD_ilibx.md blob c6a2969dbb79 -->
# (LLD) ilibx

> **Korean version**: [ko/LLD_ilibx.md](../ko/LLD_ilibx.md). The Korean version is the authoring source, and this English version is translated from it. To change the content, edit the Korean version first.

| Date | Changes |
|---|---|
| 2026-12-15 | Initial draft |
| 2026-12-22 | §6 #9 and #10 now compare against iLib JS, #22 adds how to use a `locale.bin` outside the default location, and #16 adds how to compare against the expectations. Refined QA08 and QA11. Aligned the locale data source form with the HLD |
| 2026-12-23 | Reflected the split into platform packages and added their interface as §6 #23. Closed §6 #10, as there is no global current locale. Added partial generation of `locale.bin` for development and testing to §5.2.8 and §6 #22 |
| 2026-12-24 | Removed the term exclusion list, and aligned TC-QA10, §5.2.8 and §6 #7 with HLD FR16-1 |
| 2026-12-29 | Aligned with HLD TC03, which installs the locale data as a data library (`libilibx_data.so`) (QA05, QA07, §5.2.2, §5.2.7, §5.2.8, §5.3, §5.5). Narrowed §6 #6, #22 and #23, and added the details of the data library as #24 |

> **About this document**: This is the detailed design (LLD) of ilibx. The goals, constraints, requirements, components and their boundaries are decided in the [HLD](HLD_ilibx.md); within that scope, this document decides component internals, sequences, interfaces and data format, and implementation rules. Because ilibx is not implemented yet, measurements, test links and some design items are left as **TBD**.
>
> **The locale data source is JSON in the flutter_ilib form, generated with `ilib-assemble` (HLD BC04).** The related sections (§5.2.5, §5.2.8, §5.5) are not filled in yet (TBD).

<a id="document-descriptions"></a>
## 1. Document Descriptions

### 1.1 Purpose

This document describes the detailed design that the implementation, verification and review of ilibx all refer to. The goals of ilibx and the reasons for choosing this structure are in [HLD §1–§2](HLD_ilibx.md#project-overview).

### 1.2 Scope

Target: the first version of ilibx (planned as v0.1.0). The locale data source is JSON in the flutter_ilib form, generated with `ilib-assemble` (HLD BC04). Earlier analysis was based on flutter_ilib `assets/locale/` (2.0.0 `de16084`).

**In scope**

- Details of the public interface: the list of C functions, error codes and buffer handling (`ilibx.h`), and the ilibx-rust API
- Internal structure of the core logic (ilibx-core): formatting, calendars, time zones, plurals, locale data lookup
- The format of the data file `locale.bin`, its generator (datagen) and its dump tool (ilibx-dump)
- Sequences of runtime behavior (data loading, locale chain lookup)
- Repository and package structure, distribution and packaging details, test and CI structure
- Traceability and testing of functional requirements and quality attributes, and the implementation rules that keep the HLD constraints

**Out of scope**

- Goals, constraints, requirement definitions, the system boundary and the main design decisions (covered in the HLD)
- Items that HLD §1.2 places outside this project

### 1.3 Document Structure

| Chapter | Title | Contents |
|---|---|---|
| 1 | Document Descriptions | Purpose, scope, structure, terms |
| 2 | Relation to the HLD | Where this document covers the details of each HLD item |
| 3 | Requirements Traceability | LLD sections, test scenarios and benchmarks per FR and QA |
| 4 | Implementation Rules | How the HLD constraints are kept in the code and in CI |
| 5 | Detailed Design | Static (module), dynamic (C&C: Component & Connector) and physical (deployment) perspectives, interface and data format |
| 6 | Open Issues | Items not yet decided at the detailed level |
| 7 | References | Reference documents |

The perspectives in §5 follow the architecture design chapter of [LLD_flutter_ilib](https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md). However, because for ilibx the C ABI is the contract with apps and ilibx also defines its own data file format, §5.4 (interface specification) and §5.5 (data format) are added. The FMEA review and product-line considerations chapters of the flutter_ilib LLD are not included.

### 1.4 Terms and Definitions

The terms of [HLD §1.4](HLD_ilibx.md#document-descriptions) are used as they are. This document also uses the following terms.

| Term | Description |
|---|---|
| document | The value tree in `locale.bin` that corresponds to one source JSON file (`root`, `ko`, `und-KR` and so on) |
| locale chain | The list of documents visited when looking up data for a locale (root → lang → … → lang-script-region) |
| value reference | A 32-bit integer in `locale.bin` that points to one value (low 3 bits for the kind + 29 bits for the value or position) |

<a id="hld-relation"></a>
## 2. Relation to the HLD

| HLD item | This document |
|---|---|
| §3.1 Constraints (BC, TC) | §4 Implementation rules |
| §3.2 Functional requirements (FR) | §3.1 Requirements traceability |
| §3.3 Quality attributes (QA) | §3.2 Quality attribute tests |
| §5.1 Components | §5.1 Static perspectives |
| §5.2 Execution flow | §5.2 Dynamic perspectives |
| §5.3 Deployment | §5.3 Physical perspectives |
| §5.4 External interface principles | §5.4 Interface specification, §5.5 Data format |
| §7 Open issues | §6 Open issues (numbers are shared) |

If this document disagrees with the HLD, fix the HLD first and then align this document.

<a id="requirements-traceability"></a>
## 3. Requirements Traceability

### 3.1 Functional Requirements

The functional requirements are defined in [HLD §3.2](HLD_ilibx.md#architectural-drivers). The detailed native API scope is not decided yet (HLD §7 #1), so the test scenarios are TBD.

**[Table 3-1]** Functional requirement traceability

| Group | ID | LLD section | Test scenario |
|---|---|---|---|
| Data loading | FR1-1 | §5.2.2, §5.2.7 | TBD |
| | FR1-2 | §5.2.3 | TBD |
| | FR1-3 | §5.2.1, §5.4 (§6 #23) | TBD |
| | FR1-4 | §5.2.5 | TBD |
| | FR1-5 | §5.2.7 | — |
| Locale | FR2-1 | §5.1.2 | TBD |
| | FR2-2 | §5.1.2, §5.5 | TBD |
| Locale info | FR3-1 | §5.1.2 | TBD |
| Date format | FR4-1 | §5.2.4 | TBD |
| | FR4-2 | §5.2.4 | TBD |
| | FR4-3 | §5.2.4 | TBD |
| | FR4-4 | §5.2.4 | TBD |
| Calendar | FR5-1 | §5.1.2 | TBD |
| | FR5-2 | §5.1.2 | TBD |
| | FR5-3 | §5.1.2, §5.4 | TBD |
| Time zone | FR6-1 | §5.1.2 | TBD |
| | FR6-2 | §5.2.1 | TBD |
| | FR6-3 | §5.1.2 | TBD |
| Number format | FR7-1 | §5.2.6 | TBD |
| | FR7-2 | §5.2.6 | TBD |
| | FR7-3 | §5.2.6 | TBD |
| Currency | FR8-1 | §5.1.2 | TBD |
| Duration format | FR9-1 | §5.2.6 | TBD |
| | FR9-2 | §5.2.6 | TBD |
| | FR9-3 | §5.2.6 | TBD |
| Country | FR10-1 | §5.1.2 | TBD |
| Script | FR11-1 | §5.1.2 | TBD |
| Case | FR12-1 | §5.1.2 (§6 #8) | TBD |
| Version | FR13-1 | §5.4, §5.5 | TBD |
| C ABI | FR14-1 | §5.4 | TBD |
| | FR14-2 | §5.4 | TBD |
| | FR14-3 | §5.4 | TBD |
| Rust apps | FR15-1 | §5.4 | TBD |
| Data tools | FR16-1 | §5.2.8 | TBD |
| | FR16-2 | §5.2.8, §5.5 | TBD |

### 3.2 Quality Attribute Tests

The quality attribute scenarios are in [HLD §3.3](HLD_ilibx.md#architectural-drivers). Targets and measurement procedures are TBD (HLD §7 #15).

**[Table 3-2]** Quality attribute test cases

| ID | Test case | Measurement |
|---|---|---|
| QA01 | TC-QA01 | TBD |
| QA02 | TC-QA02 | TBD |
| QA03 | TC-QA03 | TBD |
| QA04 | TC-QA04 | TBD |
| QA05 | TC-QA05 | §4 |
| QA06 | TC-QA06 | §4. Measurement tool TBD |
| QA07 | TC-QA07 | TBD (a test that calls from several threads at the same time) |
| QA08 | TC-QA08 | TBD (run the same test inputs as a C test and as an ilibx-rust test; how the test inputs and expectations are brought in is decided in §6 #16) |
| QA09 | TC-QA09 | A code review checks that OS-specific code is only in the platform package. ilibx-core, ilibx-ffi and language bindings hold no OS-specific code. The exact check is decided together with §6 #23 |
| QA10 | TC-QA10 | Check that a `locale.bin` built with a changed module list, locale list or custom data contains the changes. The check method is TBD |
| QA11 | TC-QA11 | §4 |

#### 3.2.1 Benchmark Test Cases

TBD.

<a id="implementation-rules"></a>
## 4. Implementation Rules

This chapter describes how the technical constraints of the HLD are kept in the code and in CI. The constraints themselves are in [HLD §3.1](HLD_ilibx.md#architectural-drivers); this table lists only the additional rules not in the HLD and how each constraint is checked. The CI configuration is in `.github/workflows/ci.yml`.

**[Table 4-1]** Implementation rules

| Basis | Additional rule | How it is checked |
|---|---|---|
| TC01 | — | In CI: `cargo deny check` (the ban list in `deny.toml`), `scripts/check-no-icu.sh` (name prefix check), and `readelf -d` to confirm that `libilibx.so` does not reference `libicu*` |
| TC03 | `libilibx.so` has the soname `libilibx.so.1` | In CI: check SONAME with `readelf -d` |
| TC04 | ilibx-core, ilibx-ffi and platform packages must not appear in the dependency graph of ilibx-rust. This covers not only direct dependencies in `Cargo.toml` but also indirect dependencies through another crate | Checked in code review. The automatic check method is TBD (e.g. check the whole graph with `cargo tree -p ilibx-rust`) |
| TC05 | — | In CI: build ilibx-core for a target with no OS (`thumbv7em-none-eabi`) |
| TC05 | So that removing alloc later stays inside the core, follow three rules: results are written into a buffer supplied by the caller, data is borrowed from `locale.bin` rather than copied, and alloc is used only for intermediate computation (HLD AD04) | Code review |
| TC06 | Follow the edition 2024 unsafe rules (`#[unsafe(no_mangle)]`, `unsafe extern "C"`, `unsafe {}` inside `unsafe fn`). For reference, 1.85 is the earliest version with edition 2024 and the MSRV-aware resolver (v3), and it includes FFI-related features such as `c"..."` literals, `offset_of!`, `&raw` pointers and `unsafe extern` | `rust-toolchain.toml` pins 1.85.0, and every CI job runs with 1.85.0 |
| TC08 | — | In CI: build and test with `--locked` |
| TC09 | — | Code review |
| QA05 | `unsafe` appears only at the C ABI boundary (ilibx-ffi, ilibx-rust) and in the data references and OS calls of the platform package | Checked in code review. The automatic check method is TBD |
| QA06 | — | In CI: measure coverage. Tool and threshold TBD (HLD §7 #15) |
| QA07 | There is no global mutable state. If a global chain cache (§6 #13) is adopted, it is the only exception and is synchronized. The system time zone is read with re-entrant functions (`localtime_r` and so on) | Code review |
| QA11 | Within a soname, existing C functions are not changed or removed. Deprecated functions also stay until the next major version (in 0.x, the next minor version that bumps the soname) (HLD §5.4) | The SONAME check of TC03. The method for automatically comparing the list of public symbols with the previous release is TBD |

<a id="detailed-design"></a>
## 5. Detailed Design

### 5.1 Static Perspectives

#### 5.1.1 First-Level Decomposition

The first-level decomposition (four packages and two tools), the responsibilities of each element and the dependency rules are in [HLD §5.1](HLD_ilibx.md#architecture-design). Package details (crate-type, tools and test layout) are TBD.

#### 5.1.2 Second-Level Decomposition (inside ilibx-core)

TBD. To be filled in during implementation.

Option under review: as in flutter_ilib, conversion between calendars goes through Rata Die / Julian Day (FR5-2).

#### 5.1.3 Repository Structure

TBD. Nothing is decided beyond keeping the four packages in one repository.

### 5.2 Dynamic Perspectives

#### 5.2.1 Runtime Components

The call flow and connection responsibilities are in [HLD §5.2](HLD_ilibx.md#architecture-design). Detailed behavior such as data loading, value conversion, error handling and thread safety is TBD.

Option under review: ilibx-linux gets the system time zone (`local`) from libc `localtime_r` or reads `/etc/localtime` (TZif) directly (FR6-2).

How to get the system locale, used when the caller does not pass a locale (FR1-3), is decided in §6 #23.

Option under review: unless specified otherwise, the platform package is selected by the OS of the build target, and Linux (webOS, Ubuntu) uses ilibx-linux. If there is no matching package, the build fails (§6 #23).

#### 5.2.2 Initialization Sequence

TBD. To be filled in during implementation.

There is no initialization code that maps the locale data (HLD FR1-1, TC03). When an app starts, the dynamic loader maps `libilibx.so` and the data library and binds the data symbol. The data is not read in full at this point; the OS reads the pages needed when they are first accessed.

An app does not start if the data library is missing, or if it does not have the data symbol that `libilibx.so` looks for. In an app that opens `libilibx.so` while running (e.g. Dart FFI), the app does not exit; opening `libilibx.so` fails. In either case no ilibx code has run yet, so no error code can be returned.

Whether to check CRC is decided in §6 #5.

#### 5.2.3 Locale Change Sequence

TBD. To be filled in during implementation. There is no global current locale; when the locale changes, the app creates a new object (FR1-2).

#### 5.2.4 Date Formatting Sequence

TBD. The sequence diagram and step table will be filled in during implementation.

#### 5.2.5 Locale Data Lookup

TBD. To be filled in once the lookup method is decided.

Option under review: follow the locale chain and look up the most specific data first (FR1-4).

#### 5.2.6 Number and Duration Formatting

TBD. The sequence diagram and step table will be filled in during implementation.

#### 5.2.7 Mapping State

TBD. To be filled in during implementation.

The dynamic loader manages the mapping of the data library, which is kept as long as `libilibx.so` is loaded. ilibx does not release the mapping (FR1-5).

#### 5.2.8 Data Generation Pipeline (Build Time)

TBD. To be filled in during implementation.

Option under review: read the JSON, remove duplicate data, then convert the result into the `locale.bin` format and save it (FR16-1). `locale.bin` is the same for every CPU architecture.

The next step builds the data library, which holds the contents of `locale.bin` unchanged, for each target CPU architecture (HLD TC03). The tool for this step is decided in §6 #24. The ilibx-core tests and ilibx-dump read `locale.bin` directly, without the data library.

Option under review (for development and testing): generate a small `locale.bin` from scratch with only the locales a test needs and their parent locales. It uses the same code as the full generation, so there is no cache or partial update to maintain. CI also generates and checks the full `locale.bin` (§6 #22).

### 5.3 Physical Perspectives

TBD. The deployment direction is in [HLD §5.3](HLD_ilibx.md#architecture-design); distribution and packaging details are not decided.

Location of the data library: it is installed in a system library path that the dynamic loader searches, as `libilibx.so` is (HLD TC03). ilibx does not handle the path of the data.

To use data other than the installed data during development and testing, set `LD_LIBRARY_PATH` to the directory that contains the data library. Option under review: `libilibx.so` in development builds sets `RUNPATH` to `$ORIGIN`, so that it finds the data library in the same directory without further setup (§6 #24).

How to check sharing: confirm that `libilibx.so.1` is in the app's dynamic dependencies (NEEDED), that the app has no core symbols, and that several apps map the same `libilibx.so` and data library. Everything except the data library is checked with `scripts/poc-check-sharing.sh`.

### 5.4 Interface Specification (C ABI)

TBD. The C function design principles (create, use and free; UTF-8; caller-supplied buffers; numeric error codes; no callbacks) and the compatibility rule are in [HLD §5.4](HLD_ilibx.md#architecture-design).

### 5.5 Data Format (`locale.bin`)

TBD. To be filled in during implementation.

Option under review: the header holds source information (data source version, CLDR version, datagen version) (FR13-1).

Option under review: put the format version in the symbol name of the data library (e.g. `ilibx_data_v1`). If the format versions of `libilibx.so` and the data library differ, the symbol is not found, and the dynamic loader reports an error at load time. If the format changes but the symbol name does not, the difference cannot be detected, so the symbol name is generated from the format version automatically (§6 #24).

<a id="open-issues"></a>
## 6. Open Issues

The open-issue numbers are shared by this document and [HLD §7](HLD_ilibx.md#open-issues). This table lists only the detailed-level items; #1, #15, #18, #20 and #21 are in the HLD.

| # | Issue | Related sections |
|---|---|---|
| 2 | Implementation language of datagen (Rust / Python) | §5.2.8 |
| 3 | When to generate (at build time / at release time) | §5.2.8 |
| 4 | Width of key numbers (u16 / u32) | §5.5 |
| 5 | Whether to check CRC32 of the locale data, and when | §5.2.2 |
| 6 | Handling when the locale data is corrupt. When the data library is missing, an app does not start (decided in HLD TC03) | §5.2.2 |
| 7 | Scope of the data included in `locale.bin`. The current baseline is the flutter_ilib module list (`data/assemble/ilib-inc.js`), which contains only the required modules. Decide what further data to exclude, depending on the native API scope and MCU support | FR16-1, HLD §7 #1, #18 |
| 8 | Case conversion method | FR12-1 |
| 9 | Whether libm trigonometric results match iLib JS | FR4-2 |
| 11 | Scope of thread-safety guarantees for handles (`Send`/`Sync`) | §5.2.1 |
| 12 | List of C functions, error codes, handling of buffers that are too small | §5.4 |
| 13 | Whether to have a global chain cache | §5.2.4 (TBD) |
| 16 | How to bring the data source and expectations into the repository. This also covers how to extract inputs and expectations from the iLib JS tests (the baseline) and the flutter_ilib tests (the secondary check and the webOS exception) and compare them with ilibx results | §5.1.3, HLD BC02 |
| 22 | How to avoid regenerating the full `locale.bin` each time locale data or lookup logic changes slightly during development and testing. There is no initialization function and no "ready" state (decided in HLD FR1-1) | §5.2.8 |
| 23 | The interface of the platform layer (`ilibx-<platform>`): the form (a trait, functions and so on) and scope in which it provides ilibx-ffi with the system time zone and offsets, the locale data, the system locale and so on. Also decide how to handle differences between webOS and Ubuntu, and how to select the platform package that matches the build target. For the system locale, also decide how to get the user's locale on webOS, which locale to use when the system locale cannot be read (iLib JS uses `en-US`), and when to read the system locale (each time an object is created, or only once; iLib JS keeps using the value it read first) | FR1-3, §5.2.1, HLD §5.1, QA09 |
| 24 | Details of the data library (`libilibx_data.so`): the rule for its soname, the symbol name and format version, how the size of the data is passed, the tool that builds the data library from `locale.bin`, and how development builds find it. Also confirm that this structure works with a `libilibx.so` built in Rust and in the webOS (Yocto) build | HLD TC03, AD05, §5.2.8, §5.3, §5.5 |

<a id="references"></a>
## 7. References

| Resource | Link |
|---|---|
| HLD ilibx | [HLD_ilibx.md](HLD_ilibx.md) |
| flutter_ilib | https://github.com/iLib-js/flutter_ilib |
| LLD flutter_ilib | https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md |
| iLib | https://github.com/iLib-js/iLib |
| CLDR | https://cldr.unicode.org/ |
