<!-- translated-from: docs/ko/API_proposal_ilibx.md blob 1a82d3ee0c1a -->
# (Proposal) ilibx API usage: LocaleInfo, DateFmt

> **Korean version**: [ko/API_proposal_ilibx.md](../ko/API_proposal_ilibx.md). The Korean version is the authoring source, and this English version is translated from it. To change the content, edit the Korean version first.

| Date | Changes |
|---|---|
| 2026-12-15 | Initial draft |
| 2026-12-22 | Aligned with HLD BC02, which now uses iLib JS as the baseline for results. Added P14 |
| 2026-12-23 | Aligned with HLD §5.1, which separates the OS-specific work into platform packages. Settled D5 on option B to match HLD FR1-2 and FR1-3, and added P15 |

> **About this document**: This is **a proposal for review**, not a final specification. Each decision item lists options and a recommendation, and marks the related open issue number (LLD §6 #n, HLD §7 #n). Only what is agreed in review moves to [LLD](LLD_ilibx.md) §5.4 (interface specification) and [HLD](HLD_ilibx.md) §3.2 (FR). A decision in this document alone does not close an open issue.
>
> All ilibx function, type and constant names are **tentative**. flutter_ilib names and behavior were checked in `lib/ilib_localeinfo.dart`, `lib/ilib_datefmt.dart`, `lib/ilib_date.dart`, `lib/ilib_calendar.dart` and `lib/ilib_timezone.dart` of flutter_ilib 2.0.0 (`de16084`).

## 1. Purpose and Scope

### 1.1 Purpose

LocaleInfo (locale information) and DateFmt (date formatting) are **the first features to complete and settle** in ilibx. This document sketches the actual usage flow of C / LVGL apps and Rust apps with these two objects, and checks whether the API is easy to use. The shape decided for these two objects (object lifecycle, options, buffers, errors) is then applied to other features in the same way.

### 1.2 Target Features

| Object | FR | Contents |
|---|---|---|
| LocaleInfo | FR3-1 | Locale conventions such as clock, calendar, time zone, separators, digits and first day of the week |
| DateFmt | FR4-1~4 | Date and time formatting, calendar-specific formatting, localized names and digits, format metadata |
| Common | FR1-1, FR1-3, FR13-1, FR14-1~3, FR15-1 | Data loading, default locale, version, object lifecycle, passing results and errors, ilibx-rust |

### 1.3 Open Issues Covered

| Open issue | This document |
|---|---|
| LLD §6 #6 When `locale.bin` is missing or corrupt | D8 |
| LLD §6 #22 Whether there is an initialization function | §2.3, D8 |
| LLD §6 #11 Thread safety of handles | D7 |
| LLD §6 #12 C function list, error codes, handling of short buffers | D3, D4, §5 |
| HLD §7 #20 Clashes with the C symbol prefix `ilibx_` | D10 |

### 1.4 Out of Scope for Now

Number, currency and duration formatting; country and script information objects; case conversion; time zone offset and list APIs; the list of available locales. The full scope of the native API is decided in HLD §7 #1.

## 2. Design Principles and Call Structure

### 2.1 Design Principles

Every proposal in this document offers options only within the principles below. Items whose source is not the HLD or the LLD (†) are principles newly proposed by this document. If agreed, they are added to the HLD.

| Group | Principle | Source |
|---|---|---|
| Public scope | The only public interface is the C ABI | TC02 |
| | ilibx-rust is a thin wrapper on top of the C ABI. It does not have ilibx-core, ilibx-ffi or a platform package as Cargo dependencies and links dynamically to `libilibx.so` | TC04, FR15-1 |
| Calling rules | An object is handled as a create (`_new`) and free (`_free`) pair, and usage functions are called in between. Features that need no state (`ilibx_version` and so on) are called without an object | FR14-1 (HLD wording needs revision) |
| | Strings, both input and output, are NUL-terminated UTF-8. Output is written to a buffer supplied by the caller | FR14-2 |
| | Errors are reported as numeric codes. Panics do not cross the boundary | FR14-3, QA05 |
| | There are no callbacks | HLD §5.4 |
| Results and shape | For the same locale and the same input, produce the same result as iLib JS | BC02 |
| | **The features provided and how they are called follow iLib and flutter_ilib.** This covers the set of objects and features, function and option names (only the letter case follows the language), option values, defaults and fallback behavior, and how result values are expressed | † |
| | **How things are handled follows C and Rust conventions.** This covers memory management, error reporting, string passing and how "no value" is expressed | † |
| | ilibx differs from iLib only where the language makes it unavoidable or where the principles above require it. Every such difference is recorded in §2.4 | † |
| Compatibility | Within the same soname, published C functions, struct layouts and constant values are not changed or removed. When needed, new functions, fields and values are added | HLD §5.4, D10 |

### 2.2 Call Structure

C apps and Rust apps look different on the surface, but both call **the same C functions** in `libilibx.so`. A Rust app only has one more thin conversion layer (ilibx-rust) in between.

**[Figure 2-1]** Layers from the app code to the library

```
 ┌──────────── C / LVGL app binary ─────────────┐   ┌──────────────── Rust app binary ─────────────────┐
 │ ① App code                                   │   │ ① App code                                       │
 │    ilibx_datefmt_new(...)                    │   │    DateFmt::new(...)?.format(ms)?                │
 │    ilibx_datefmt_format(f, ms, buf, len, …)  │   │──────────────────────────────────────────────────│
 │                                              │   │ ② ilibx-rust (thin wrapper compiled into app)    │
 │    #include <ilibx.h>   ← declarations only  │   │    unsafe extern "C" {                           │
 │                                              │   │        fn ilibx_datefmt_format(...);             │
 │                                              │   │    }                                             │
 └──────────────────────┬───────────────────────┘   └────────────────────────┬─────────────────────────┘
                        │ ③ C ABI call (same function, same arguments)       │
                        ▼                                                    ▼
 ┌─────────────────────────────────── libilibx.so (one per device) ─────────────────────────────────────┐
 │ ④ ilibx-ffi : converts pointers, buffers and error codes; blocks panics                              │
 │    ilibx-linux (platform layer): mmaps locale.bin, reads the system time zone and locale             │
 │ ⑤ ilibx-core: the actual format logic (no_std, takes data only as &[u8])                             │
 └──────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

A C app calls ③ directly from ①. A Rust app has ② between ① and ③. Below ③, the two apps are identical. ② is built into the Rust app binary, but it has no format logic, so it does not break the single-version constraint (TC04).

#### Code at Each Layer (One Date Format)

The code below is a sketch to show the role of each layer. Names and details will change according to the decision items in §6.

**① Rust app code**

```rust
let fmt = DateFmt::new("ko-KR", DateFmtOpts { length: Some(Length::Full), ..Default::default() })?;
let text = fmt.format(now_ms)?;
```

**② ilibx-rust**: does the work a C app developer does by hand (preparing the buffer, checking the error code, freeing).

```rust
unsafe extern "C" {
    fn ilibx_datefmt_format(f: *const RawDateFmt, ms: i64,
                            buf: *mut c_char, len: usize, out_len: *mut usize) -> i32;
    fn ilibx_datefmt_free(f: *mut RawDateFmt);
}

impl DateFmt {
    pub fn format(&self, ms: i64) -> Result<String, Error> {
        let mut buf = [0u8; 128];
        let mut need = 0usize;
        let rc = unsafe {
            ilibx_datefmt_format(self.raw, ms, buf.as_mut_ptr().cast(), buf.len(), &mut need)
        };
        match rc {
            ILIBX_OK => Ok(utf8_to_string(&buf[..need])),
            ILIBX_ERR_BUFFER_TOO_SMALL => self.format_with_capacity(ms, need + 1), // retry once with a heap buffer
            e => Err(Error::from_code(e)),
        }
    }
}

impl Drop for DateFmt {
    fn drop(&mut self) { unsafe { ilibx_datefmt_free(self.raw) } }
}
```

**③ C ABI boundary**: the declarations in `ilibx.h` and the `unsafe extern "C"` declarations in ② refer to the same functions.

```c
int  ilibx_datefmt_format(const ilibx_datefmt *f, int64_t ms,
                          char *buf, size_t buf_len, size_t *out_len);
void ilibx_datefmt_free(ilibx_datefmt *f);
```

**④ ilibx-ffi**: the entry point of `libilibx.so`. It converts C values to Rust values and writes the result to the buffer following the D3 rules.

```rust
#[unsafe(no_mangle)]
pub extern "C" fn ilibx_datefmt_format(f: *const DateFmtHandle, ms: i64,
                                       buf: *mut c_char, buf_len: usize,
                                       out_len: *mut usize) -> i32 {
    guard(|| {                                       // catch_unwind → ILIBX_ERR_INTERNAL (D4)
        let f = unsafe { f.as_ref() }.ok_or(Error::InvalidArg)?;
        let s = f.core.format(ms)?;                  // calls ⑤
        write_out(&s, buf, buf_len, out_len)         // copy to buffer, record the required length (D3)
    })
}
```

**⑤ ilibx-core**: does the actual work. It does not depend on C types or OS features.

```rust
impl DateFmt {
    pub fn format(&self, ms: i64) -> Result<String, CoreError> {
        /* apply time zone, convert calendar, apply pattern … */
    }
}
```

#### What Is the Same and What Differs Between C and Rust

**[Table 2-1]** Differences by language

| Same (must be guaranteed) | Different (follows language conventions) |
|---|---|
| Object kinds, option items, defaults | Who prepares the buffer (C: the app / Rust: ②) |
| Format and lookup results | How errors are expressed (C: `int` error code / Rust: `Result`) |
| Kinds of errors | Freeing (C: call `_free` / Rust: `Drop`) |
| Locale data, library version | How "not specified" is written (C: 0 or `NULL` / Rust: `None`) |

The following rules keep results from depending on the language.

- Each ilibx-rust method corresponds to only one C function (or a fixed sequence of calls).
- ilibx-rust has no format or lookup logic. It only handles buffers, type conversion and freeing.
- The actual values of option defaults are decided by `libilibx.so`. In the C option struct, 0 and `NULL` mean "not specified"; in ilibx-rust, `None` (`Default`) does.

### 2.3 Data Loading Time

This document proposes having no initialization function and mapping `locale.bin` synchronously on the first call that needs data. Whether there is an initialization function is open (LLD §6 #22). This proposal and HLD FR1-5 (never released) translate into the API call flow below. The app does not call loading itself.

> This section covers when the single `locale.bin` file is **mapped**. How to look up a locale's values across several documents (root → language → … → language-region) and get the same result as the flutter_ilib merge is covered in the [locale data lookup proposal](locale_data_lookup_proposal.md) (P13). Whichever method is chosen, the functions the app calls are the same.

**[Figure 2-2]** `locale.bin` loading flow

```
App start ──(libilibx.so is linked but does nothing yet)
   │
   ├─ ilibx_version()                 → needs no data, so nothing is mapped
   │
   ├─ ilibx_localeinfo_new("ko-KR")   → ★ first call that needs data
   │     ├─ open /usr/share/ilibx/locale.bin and mmap it read-only
   │     ├─ check the header (magic number, format version; whether to check a CRC is decided in LLD §6 #5)
   │     └─ success: store in a global OnceLock / failure: ILIBX_ERR_DATA
   │
   ├─ ilibx_datefmt_new(...)          → uses the data already mapped
   ├─ ilibx_datefmt_format(...)       → only uses the data references the object holds
   │
Process exit ──(the mapping is not released; the OS cleans up)
```

**[Table 2-2]** Loading behavior

| Item | Contents | Basis |
|---|---|---|
| When | When the first function that needs data (`_new`, `ilibx_data_info`) is called. `ilibx_version` and `ilibx_strerror` do not map | Proposal (LLD §6 #22) |
| How | Synchronously. The calling thread maps the file on the spot, and the call returns only when mapping is done | Proposal (LLD §6 #22) |
| How often | Once per process. If several threads make the first call at the same time, `OnceLock` lets only one thread map and makes the others wait | D7 |
| Release | None. Objects the app creates only point to the mapped data | FR1-5 |
| Cost | The whole file is not read. Only the mapping and the header check are done; the OS reads actual pages when they are first accessed. Pages already read by other processes are shared | QA01, QA02 |
| Failure | `ILIBX_ERR_DATA`. Under the D4 rules, the app does not crash even if it skips the check. Retrying on the next call is undecided | LLD §6 #6 |
| Path | Fixed at `/usr/share/ilibx/locale.bin`. A way to change the path for development and testing is covered in D8 | TC03, D8 |

Why other times are not recommended:

| Alternative | Problem |
|---|---|
| When the library is loaded (app start, before `main`) | Processes that link ilibx but never use it also pay the cost. There is no way to report a failure to the app |
| An initialization function the app calls (`ilibx_init`) | Creates a "ready" state. What happens when the app forgets to call it (fail, or map on the first call) must be decided. On the other hand, settings such as the data path can be passed from code (D8 C). Whether to adopt it is decided in LLD §6 #22 |
| Mapping every time an object is created | The mapping is repeated, and each object may end up with a different data version |

**Data updates while running.** What happens when a package update changes `locale.bin` while a process is running depends on how the file is replaced.

| Replacement method | Running process |
|---|---|
| Write a new file, then replace it with rename | Safe. The process keeps mapping the old file, so it uses the old data until restarted. It also keeps using the old `.so`, so the library and data versions still match (TC03) |
| Overwrite the same file in place | The mapped contents change and results may be wrong; if the file shrinks, the process may crash with SIGBUS |

So at install time, `locale.bin` must be replaced by rename. This is a deployment rule, not an API matter, so it is proposed as an item for the LLD (P12).

### 2.4 Differences from iLib and flutter_ilib

This is the full list of differences made under the §2.1 "Results and shape" principle. The meaning of every result value is the same as in flutter_ilib. When a new difference is introduced, it is added to this table.

**[Table 2-3]** Differences from flutter_ilib

| flutter_ilib | ilibx | Reason |
|---|---|---|
| Named optional arguments (`ILibDateFmtOptions(length: 'full')`) | Option struct + `_INIT` macro (C) / `Default` struct (Rust) | Language: C has no named arguments (D2) |
| "Not specified" with `null` | 0 and `NULL` (C) / `None` (Rust) | Language: C integers have no `null` (D2) |
| Input kind distinguished by which `ILibDateOptions` fields are `null` | Stated explicitly with `ilibx_date.kind` | Language: same reason (D6) |
| Exceptions (`ArgumentError`, `UnimplementedError`) | Error codes (C) / `Result` (Rust) | Language (D4) |
| Automatic memory management | `_new`/`_free` (C) / `Drop` (Rust) | Language (D1) |
| Returns `String` | Caller's buffer (C) / `String` (Rust) | Language (D3) |
| Returns `List` (`getAllScripts`, `getMeridiemsRange`) | Count + lookup by index (C) / `Vec` (Rust) | Language (D9) |
| `getCurrencyFormats()` returns an object | One lookup function that takes a key (enum constant) | Language: C cannot return objects (§4.1) |
| `ILibLocaleInfo.getLocale()` returns an `ILibLocale` object | Locale tag string | Language: same reason (§4.1) |
| `ILibDateFmt.getCalendar()` returns an `ILibCalendar` object | Calendar name string | Language: the calendar object is not public (§4.3) |
| Option field `template` | `template_str` | Language: `template` is a C++ reserved word, so C++ apps could not use the header (§4.2) |
| `ILibLocaleInfo.getClock()` returns the string `'12'`/`'24'` | Integer 12/24 | flutter_ilib `ILibDateFmt.getClock()` already returns an integer, so ilibx matches that (§4.1) |
| Locale taken from `ILibDateFmtOptions.locale`; if omitted, the global current locale | Argument of `_new`; if `NULL`, the system locale. There is no global current locale | No global state is kept (HLD FR1-2, FR1-3, D5) |

## 3. Usability Scenarios

Each scenario is written in the order flutter_ilib (baseline) → C → Rust. In review, check them against the items in §3.7.

### 3.1 S1: Show Today's Date (Basic Flow)

```dart
// flutter_ilib
final fmt = ILibDateFmt(ILibDateFmtOptions(locale: 'ko-KR', length: 'full'));
final text = fmt.format(ILibDateOptions(dateTime: DateTime.now()));
```

```c
/* C / LVGL */
ilibx_datefmt *fmt = NULL;
ilibx_datefmt_opts opts = ILIBX_DATEFMT_OPTS_INIT;     /* fills only struct_size; the rest is 0 = default (D2) */
opts.length = ILIBX_LENGTH_FULL;

if (ilibx_datefmt_new("ko-KR", &opts, &fmt) == ILIBX_OK) {
    char buf[ILIBX_DATEFMT_BUF_HINT];
    if (ilibx_datefmt_format(fmt, now_ms, buf, sizeof buf, NULL) == ILIBX_OK)
        lv_label_set_text(label, buf);                  /* e.g. "2026년 11월 30일 월요일" */
    ilibx_datefmt_free(fmt);
}
```

```rust
// Rust
let fmt = DateFmt::new("ko-KR", DateFmtOpts { length: Some(Length::Full), ..Default::default() })?;
label.set_text(&fmt.format(now_ms)?);
```

The flutter_ilib defaults are `type = 'date'`, `length = 'short'`, `date = 'dmy'` and `time = 'ahm'`. ilibx also uses these values when options are not specified (§4.2).

### 3.2 S2: Clock Widget (LocaleInfo and DateFmt)

The settings screen shows the locale's default clock. If the user has not chosen 12- or 24-hour time, the formatter follows the locale default. The formatter is created once and reused every minute.

```dart
// flutter_ilib
final localeClock = ILibLocaleInfo('en-US').getClock();          // '12'
final clockFmt = ILibDateFmt(ILibDateFmtOptions(
    locale: 'en-US', type: 'time', time: 'ahm', clock: userPref)); // if userPref is null, the locale default
```

```c
/* Settings screen: show the locale default clock. Style that skips error checks (D4) */
ilibx_localeinfo *li = NULL;
int32_t locale_clock = 24;                                        /* on failure, this app default stays */
ilibx_localeinfo_new("en-US", &li);                               /* on failure, li = NULL */
ilibx_localeinfo_get_clock(li, &locale_clock);                    /* 12. if li is NULL, the value is left untouched */
ilibx_localeinfo_free(li);                                        /* does nothing if NULL */

/* Clock formatter */
ilibx_datefmt_opts opts = ILIBX_DATEFMT_OPTS_INIT;
opts.type  = ILIBX_DATEFMT_TIME;
opts.time  = "ahm";
opts.clock = user_clock_pref;                                     /* 0 means the locale default */

ilibx_datefmt *clock_fmt = NULL;
ilibx_datefmt_new("en-US", &opts, &clock_fmt);
/* On each timer tick: ilibx_datefmt_format(clock_fmt, now_ms, buf, sizeof buf, NULL);  "3:04 PM" */
```

```rust
let locale_clock = LocaleInfo::new("en-US")?.clock();             // Clock::H12
let clock_fmt = DateFmt::new("en-US", DateFmtOpts {
    kind: Some(DateFmtType::Time),
    time: Some("ahm"),
    clock: user_pref,                                             // None means the locale default
    ..Default::default()
})?;
```

Under D12, LocaleInfo does not fail even for a locale without data, so in practice it fails only when `locale.bin` is missing. That is why the style above can skip error checks and put the app default in place first. To log the cause, print the return value of `new` with `ilibx_strerror`. DateFmt, which can actually fail, checks the return value as in S4.

flutter_ilib `getClock()` returns a string (`'12'`/`'24'`), but ilibx returns the integer 12/24 so it is easy to use from C. The meaning of the value is the same.

### 3.3 S3: Locale Change

An object keeps using the locale it was created with (as in flutter_ilib). When the locale changes, the app creates the object again with the new locale.

```c
void on_locale_changed(const char *new_locale)
{
    ilibx_datefmt *next = NULL;
    if (ilibx_datefmt_new(new_locale, &g_opts, &next) != ILIBX_OK)
        return;                                         /* keep the existing formatter */
    ilibx_datefmt_free(g_fmt);
    g_fmt = next;
}
```

```rust
self.fmt = DateFmt::new(new_locale, self.opts.clone())?;   // the previous value is dropped
```

String pointers inside the option struct (`time`, `timezone` and so on) are copied inside `new`. The app may free those strings after calling `new` (D2).

### 3.4 S4: Other Calendars and Native Digits

```c
/* fa-IR: the locale's default calendar (Persian) and the locale's default digits */
ilibx_datefmt_new("fa-IR", NULL, &fmt);                 /* opts NULL = all defaults */
ilibx_datefmt_format(fmt, now_ms, buf, sizeof buf, NULL);

/* Gregorian calendar in the same locale */
ilibx_datefmt_opts opts = ILIBX_DATEFMT_OPTS_INIT;
opts.calendar = "gregorian";
ilibx_datefmt_new("fa-IR", &opts, &fmt2);

/* Unsupported calendars */
opts.calendar = "han";
rc = ilibx_datefmt_new("ko-KR", &opts, &fmt3);          /* ILIBX_ERR_UNSUPPORTED  (flutter_ilib: UnimplementedError) */
opts.calendar = "foo";
rc = ilibx_datefmt_new("ko-KR", &opts, &fmt3);          /* ILIBX_ERR_INVALID_ARG  (flutter_ilib: ArgumentError) */
```

The calendars flutter_ilib supports are `gregorian`, `thaisolar`, `julian`, `islamic`, `persian`, `persian-algo`, `ethiopic`, `coptic` and `hebrew`. In flutter_ilib, calendar errors occur when the formatter is created, so in ilibx `new` also returns the error.

### 3.5 S5: Time Zones

```c
opts.timezone = NULL;                 /* if a locale is given, its default time zone (ko-KR → Asia/Seoul). Same as flutter_ilib */
opts.timezone = "local";              /* the system time zone. ilibx-linux reads it from libc or /etc/localtime (FR6-2, LLD §5.2.1) */
opts.timezone = "Europe/Berlin";      /* explicit */
opts.timezone = "Mars/Olympus";       /* unknown ID: falls back to Etc/UTC without an error (same as flutter_ilib, D12) */
```

`NULL` (not specified) means **the locale's default time zone**, not the system time zone. An app that shows the device clock must specify `"local"` explicitly. App developers can easily get this difference wrong, so the header comments and the guide stress it (U9). However, if neither the locale nor the time zone is specified, `"local"` is used, as in iLib JS (BC02, D5).

### 3.6 S6: Date Picker UI

To draw a picker, the app needs **the order of the components, the AM/PM ranges and the first day of the week**, not a formatted string (FR4-4, FR3-1).

```dart
// flutter_ilib
final fmt = ILibDateFmt(ILibDateFmtOptions(locale: 'ko-KR'));
fmt.getDateComponentOrder();      // 'ymd'
fmt.getMeridiemsRange();          // [MeridiemsInfo(name: '오전', start: '00:00', end: '11:59'), …]
ILibLocaleInfo('ko-KR').getFirstDayOfWeek();   // 0
```

```c
ilibx_datefmt_new("ko-KR", NULL, &fmt);

char order[8];
ilibx_datefmt_get_date_component_order(fmt, order, sizeof order, NULL);   /* "ymd" → wheels in year, month, day order */

int32_t n = 0;
ilibx_datefmt_meridiems_count(fmt, &n);                          /* 2 (5 or 7 depending on the locale's meridiem style) */
for (int32_t i = 0; i < n; i++) {
    ilibx_datefmt_meridiems_get_name (fmt, i, name[i],  sizeof name[i],  NULL);   /* "오전"  */
    ilibx_datefmt_meridiems_get_start(fmt, i, start[i], sizeof start[i], NULL);   /* "00:00" */
    ilibx_datefmt_meridiems_get_end  (fmt, i, end[i],   sizeof end[i],   NULL);   /* "11:59" */
}

ilibx_localeinfo_get_first_day_of_week(li, &first);              /* 0 = Sunday */
```

```rust
let fmt = DateFmt::new("ko-KR", DateFmtOpts::default())?;
let order = fmt.date_component_order()?;                // "ymd"
let meridiems: Vec<Meridiem> = fmt.meridiems_range()?;  // name, start, end
let first = LocaleInfo::new("ko-KR")?.first_day_of_week();
```

**flutter_ilib has no lookup function for lists of month names or weekday names.** An app can get them by creating a formatter with the `template` option (for example, full month names `"MMMM"` or full weekday names `"EEEE"`) and formatting the relevant dates. The results of this approach can be checked against flutter_ilib. Whether to add list lookup functions that only ilibx has is decided in P3.

### 3.7 Checklist

| # | Point to check | Related |
|---|---|---|
| U1 | Can S1 be written in about 10 lines in C and 2 or 3 lines in Rust? | D2, D11 |
| U2 | When no options are specified (`opts = NULL` / `Default`), is the result the same as the flutter_ilib default? | D2, BC02 |
| U3 | Can LocaleInfo values be passed directly into DateFmt options (same types and values)? | §4, D13 |
| U4 | On a locale change, is "create a new one and free the old one" the only thing the app has to do? | S3, D1 |
| U5 | On failure, can the app decide what to show (is the error code alone enough)? | D4, D12 |
| U6 | Does a stack buffer of the recommended size cover most cases, and is a short buffer easy to handle? | D3 |
| U7 | For frequent calls such as a clock, is formatting done without allocation? | D3, QA03 |
| U8 | Can the same formatter be used from the LVGL UI thread and from another thread? | D7 |
| U9 | Do app developers keep the time zone `NULL` (locale default) and `"local"` (system) apart without confusion? | S5 |

## 4. API by Object (Mapped to flutter_ilib)

### 4.1 LocaleInfo

Matched one to one with the getters of flutter_ilib `ILibLocaleInfo`. C function names are `ilibx_localeinfo_get_<item>`, and Rust methods are `<item>()`.

Results take two forms: integers (`int32_t *out`) and strings (the D3 buffer rules). Getters that can return `null` in flutter_ilib (†) return an empty string, and ilibx-rust turns the empty string into `None`. flutter_ilib also treats an empty string the same as `null` in these getters, so no information is lost.

| Category | flutter_ilib | C item | Result |
|---|---|---|---|
| General | `getLanguageName` | `language_name` | String (English) |
| | `getRegionName` † | `region_name` | String (English) |
| | `getLocale` | `locale` | String (locale tag; flutter_ilib returns an `ILibLocale` object) |
| Date and time | `getClock` | `clock` | Integer 12 / 24 (flutter_ilib returns a string) |
| | `getCalendar` | `calendar` | String (`"gregorian"` and so on) |
| | `getTimeZone` | `timezone` | String (IANA ID) |
| | `getFirstDayOfWeek` | `first_day_of_week` | Integer 0 (Sun) to 6 (Sat) |
| | `getWeekEndStart` | `weekend_start` | Integer 0 to 6 |
| | `getWeekEndEnd` | `weekend_end` | Integer 0 to 6 |
| | `getMeridiemsStyle` | `meridiems_style` | String (`"gregorian"`, `"chinese"`, `"ethiopic"`) |
| Numbers | `getDecimalSeparator` | `decimal_separator` | String |
| | `getNativeDecimalSeparator` | `native_decimal_separator` | String |
| | `getGroupingSeparator` | `grouping_separator` | String |
| | `getNativeGroupingSeparator` | `native_grouping_separator` | String |
| | `getPrimaryGroupingDigits` | `primary_grouping_digits` | Integer |
| | `getSecondaryGroupingDigits` | `secondary_grouping_digits` | Integer |
| | `getPercentageFormat` | `percentage_format` | String (`"{n}%"` and so on) |
| | `getNegativePercentageFormat` | `negative_percentage_format` | String |
| | `getPercentageSymbol` | `percentage_symbol` | String |
| | `getNativePercentageSymbol` | `native_percentage_symbol` | String |
| | `getExponential` | `exponential` | String |
| | `getNativeExponential` | `native_exponential` | String |
| | `getNegativeNumberFormat` | `negative_number_format` | String |
| | `getDigitsStyle` | `digits_style` | String (`"western"`, `"optional"`, `"native"`) |
| | `getDigits` † | `digits` | String (10 characters) |
| | `getNativeDigits` † | `native_digits` | String (10 characters) |
| | `getRoundingMode` | `rounding_mode` | String |
| Currency | `getCurrency` | `currency` | String (ISO 4217) |
| | `getCurrencyFormats` | `currency_format` (keys: common / commonNegative / iso / isoNegative) | 4 strings. Provided as one function that takes the key as an enum constant |
| Script | `getScript` | `script` | String (ISO 15924) |
| | `getDefaultScript` | `default_script` | String |
| | `getAllScripts` | `scripts_count` / `scripts_get` | List (D9) |
| Other | `getUnits` | `units` | String (`"metric"`, `"uscustomary"` and so on) |
| | `getPaperSize` | `paper_size` | String (`"A4"` and so on) |
| | `getDelimiterQuotationStart` | `quotation_start` | String |
| | `getDelimiterQuotationEnd` | `quotation_end` | String |

If the locale data has no `localeinfo` section, flutter_ilib uses built-in defaults (calendar `gregorian`, clock 24, currency `USD`, time zone `Etc/UTC` and so on). ilibx uses the same defaults (D12).

### 4.2 DateFmt Options

Matched one to one with the fields of flutter_ilib `ILibDateFmtOptions`. `locale` is not an option; it is taken as an argument of `ilibx_datefmt_new` (D5).

| flutter_ilib field | C field | C value | When not specified (flutter_ilib default) |
|---|---|---|---|
| `length` | `length` | `ILIBX_LENGTH_SHORT / MEDIUM / LONG / FULL` | `short` |
| `type` | `type` | `ILIBX_DATEFMT_DATE / TIME / DATETIME` | `date` |
| `date` | `date` | `"dmy"`, `"dm"`, `"my"`, `"y"`, `"wdmy"` and so on | `"dmy"` |
| `time` | `time` | `"ahm"`, `"hm"`, `"ahms"` and so on | `"ahm"` |
| `clock` | `clock` | 12 / 24 | LocaleInfo's clock |
| `timezone` | `timezone` | IANA ID or `"local"` (system) | **LocaleInfo's time zone**. If the locale is not specified either, `"local"` (D5) |
| `calendar` | `calendar` | A calendar name from §3.4 | LocaleInfo's calendar |
| `meridiems` | `meridiems` | `"gregorian"`, `"chinese"`, `"ethiopic"` | LocaleInfo's meridiem style |
| `useNative` | `use_native` | `ILIBX_TRUE / ILIBX_FALSE` | The locale's digit setting |
| `template` | `template_str` | Pattern string | The locale's pattern |

In C fields, 0 (`ILIBX_*_DEFAULT`) and `NULL` mean "not specified". `template` is a C++ reserved word, so the field is named `template_str` so that C++ apps can use the header.

### 4.3 DateFmt Formatting and Lookups (FR4-1, FR4-4)

| flutter_ilib | C function (tentative) | Result |
|---|---|---|
| `format(ILibDateOptions(unixtime: …))` | `ilibx_datefmt_format(f, ms, …)` | String |
| `format(ILibDateOptions(year: …, month: …))` | `ilibx_datefmt_format_date(f, &date, …)` | String (D6) |
| `getCalendar()` | `ilibx_datefmt_get_calendar` | String (calendar name; flutter_ilib returns an `ILibCalendar` object) |
| `getClock()` | `ilibx_datefmt_get_clock` | Integer 12 / 24 |
| `getTemplate()` | `ilibx_datefmt_get_template` | String |
| `getDateComponentOrder()` | `ilibx_datefmt_get_date_component_order` | String (`"dmy"`, `"mdy"`, `"ymd"`) |
| `getMeridiemsRange()` | `ilibx_datefmt_meridiems_count` / `ilibx_datefmt_meridiems_get_name` / `_get_start` / `_get_end` | List: name, start, end. Start and end are `"HH:MM"` strings, as in flutter_ilib |

## 5. C ABI Function Shapes (Draft)

### 5.1 Naming Rules

| Target | Rule | Example |
|---|---|---|
| Functions | `ilibx_<object>_<action>` | `ilibx_datefmt_new`, `ilibx_localeinfo_get_clock` |
| Opaque types | `ilibx_<object>` | `ilibx_datefmt`, `ilibx_localeinfo` |
| Input structs | `ilibx_<object>_opts`, `ilibx_date` + `_INIT` macro | `ilibx_datefmt_opts` |
| Constants and error codes | Upper case with the `ILIBX_` prefix | `ILIBX_OK`, `ILIBX_ERR_UNSUPPORTED` |

### 5.2 Common Function Shape

```c
int  ilibx_datefmt_new   (const char *locale, const ilibx_datefmt_opts *opts, ilibx_datefmt **out);
int  ilibx_localeinfo_new(const char *locale, ilibx_localeinfo **out);

int  ilibx_<obj>_get_<item>(const ilibx_<obj> *obj, int32_t *out);                               /* integer */
int  ilibx_<obj>_get_<item>(const ilibx_<obj> *obj, char *buf, size_t buf_len, size_t *out_len); /* string */

void ilibx_<obj>_free(ilibx_<obj> *obj);
```

- The return value is always an `int` error code (except for `free`). Result values are returned through out arguments.
- String input is NUL-terminated UTF-8 `const char *`.
- If `locale` is `NULL`, the system locale is used (D5).
- If `opts` is `NULL`, every option is treated as not specified.
- `free(NULL)` does nothing.

### 5.3 Common Functions

| Function | Contents |
|---|---|
| `ilibx_version(buf, len, out_len)` | Library version (FR13-1) |
| `ilibx_data_info(key, buf, len, out_len)` | `locale.bin` header information: data source version (e.g. flutter_ilib commit), CLDR version, generator version (FR13-1, LLD §5.5) |
| `ilibx_strerror(code)` | English description of an error code. A static string, so it is not freed |

## 6. Decision Items

The **recommendation** for each item is a proposal with the status "under review". Only D5 is settled, as it is now in the HLD.

### D1. Object Lifecycle and Ownership

| Option | Contents |
|---|---|
| **A (recommended)** | Opaque pointer + `new`/`free`. The app owns the object and the app frees it |
| B | Integer handle (ID) + a table inside the library |

A matches C conventions (`fopen`/`fclose`, `sqlite3_open`/`sqlite3_close`, LVGL `lv_obj_create`/`lv_obj_delete`), and the library holds no global state such as a handle table. B can detect invalid handles, but the internal table needs a lock.

### D2. How Options Are Passed

| Option | Contents | Pros | Cons |
|---|---|---|---|
| **A (recommended)** | Option struct + first field `struct_size` + `_OPTS_INIT` macro | Created in one step, type-checked, existing binaries keep working when fields are added at the end | The app must initialize with the INIT macro |
| B | Setter functions after creation | Easiest ABI extension | More functions; the object changes, which conflicts with D7 (immutable) |
| C | Key-value string (`"length=full;type=datetime"`) | Uses flutter_ilib option names as they are | No type checking; string parsing on the device |

Details of A:

- Every field's values are chosen so that 0 and `NULL` mean "not specified". So the INIT macro fills only `struct_size`, and doing `memset(0)` then setting `struct_size` gives the same result.
- Fields are added only at the end of the struct. The library treats fields beyond `struct_size` as "not specified".
- Strings inside the options are copied inside `new`. After the call, the app may free those strings (S3).

```c
enum { ILIBX_LENGTH_DEFAULT = 0, ILIBX_LENGTH_SHORT, ILIBX_LENGTH_MEDIUM, ILIBX_LENGTH_LONG, ILIBX_LENGTH_FULL };
enum { ILIBX_DATEFMT_TYPE_DEFAULT = 0, ILIBX_DATEFMT_DATE, ILIBX_DATEFMT_TIME, ILIBX_DATEFMT_DATETIME };
enum { ILIBX_BOOL_DEFAULT = 0, ILIBX_TRUE, ILIBX_FALSE };

typedef struct {
    uint32_t     struct_size;
    int32_t      length;        /* ILIBX_LENGTH_*        */
    int32_t      type;          /* ILIBX_DATEFMT_*       */
    const char  *date;          /* "dmy" etc.            */
    const char  *time;          /* "ahm" etc.            */
    const char  *timezone;      /* NULL = locale default ("local" if the locale is also NULL), "local" = system */
    const char  *calendar;
    int32_t      clock;         /* 0 / 12 / 24           */
    int32_t      use_native;    /* ILIBX_BOOL_*          */
    const char  *template_str;
    const char  *meridiems;
} ilibx_datefmt_opts;

#define ILIBX_DATEFMT_OPTS_INIT { sizeof(ilibx_datefmt_opts) }
```

The constants are defined as enums, but the fields are declared as `int32_t`. In C, the compiler decides the size of an enum type, so declaring the fields with enum types could change the struct layout.

### D3. Result Buffers and Handling of Short Buffers (§6 #12)

| Option | Call shape | Contents |
|---|---|---|
| **A (recommended)** | `rc = f(..., buf, sizeof buf, &out_len)` | Error code + required length (out argument). If the buffer is too short, `ILIBX_ERR_BUFFER_TOO_SMALL` |
| B | `n = f(..., buf, sizeof buf)` | `snprintf` style. Negative means an error, `n >= sizeof buf` means the buffer is too short, otherwise it is the length |
| C | `rc = f(..., buf, &size)` | libuv (`uv_os_getenv`) style. `size` is the buffer size on the way in and the required size on the way out |
| D | `rc = f(..., &str)` + `ilibx_string_free(str)` | The library allocates |

- A: every function follows one rule: "the return value is the error code, the result is an out argument". It has the same shape as the integer getters (`get_clock(li, &clock)`).
- B: the most familiar to C developers, with one argument fewer. It mixes length and error in one return value, so its shape differs from the integer getters.
- C: an established style with one argument fewer. The app has to create a separate size variable each time, so it cannot pass `sizeof buf` directly.
- D: adds another free function, and freeing is easy to forget, so it does not fit FR14-2 (caller's buffer).

Details of A:

- On success, NUL-terminated UTF-8 is written to `buf`, and the length (excluding NUL) to `*out_len`.
- If the buffer is too short, only `buf[0] = '\0'` is written when `buf_len > 0`. This keeps a truncated string from reaching the screen. The required length is written to `*out_len`.
- `buf == NULL && buf_len == 0` asks only for the required length. `out_len` may be `NULL`.
- Recommended buffer size constants (`ILIBX_DATEFMT_BUF_HINT`, `ILIBX_LOCALEINFO_BUF_HINT`) are provided in `ilibx.h` (U6).

### D4. Error Codes (§6 #12)

| Option | Contents |
|---|---|
| **A (recommended)** | `0` is success, errors are negative. Values never change once set. `ilibx_strerror(code)` |
| B | A + a per-thread last error message (`ilibx_last_error_message`) |

| Code | Value | Meaning | flutter_ilib counterpart |
|---|---|---|---|
| `ILIBX_OK` | 0 | Success | |
| `ILIBX_ERR_INVALID_ARG` | -1 | `NULL` for an argument that does not allow it, invalid UTF-8, option out of range, unknown calendar name | `ArgumentError` |
| `ILIBX_ERR_INVALID_LOCALE` | -2 | Syntax error in the locale tag. flutter_ilib does not throw for string locales, so whether to introduce it is decided in P7 | (none) |
| `ILIBX_ERR_UNSUPPORTED` | -3 | Calendar not implemented (`han`) | `UnimplementedError` (FR5-3) |
| `ILIBX_ERR_BUFFER_TOO_SMALL` | -6 | Result buffer too short | |
| `ILIBX_ERR_DATA` | -7 | `locale.bin` is missing or corrupt (D8) | |
| `ILIBX_ERR_INTERNAL` | -99 | Internal error (including a caught panic) | |

-4 and -5 are left unused (currency and time zone errors in an earlier draft; an unknown time zone is not an error, D12).

Panic handling: every public function in ilibx-ffi is wrapped in `catch_unwind` and returns `ILIBX_ERR_INTERNAL`. This assumes a `panic = "unwind"` build (P4).

**Rules that keep unchecked errors safe.** The following is guaranteed so that the program does not crash even if the app skips checking return values.

1. When `new` fails, it always writes `NULL` to `*out`.
2. Every function that receives `NULL` in place of the object returns `ILIBX_ERR_INVALID_ARG` and leaves the result untouched. For string results, only `buf[0] = '\0'` is written when `buf_len > 0`.
3. `free(NULL)` does nothing.

With these rules the app chooses for itself whether to check. Errors can still be seen in the return value, so they are not hidden. The style that skips checks is in S2; the style that checks is in S1 and S4.

The approach where `new` never fails (returning an object with built-in defaults even without data) is not chosen. The app would never learn that `locale.bin` is missing, and the rules would differ from DateFmt, which must fail in some cases.

Out of memory is not reported with an error code. When allocation fails, Rust ends the process instead of returning an error.

### D5. Specifying the Locale and the Default Locale (FR1-2, FR1-3)

flutter_ilib keeps a global "current locale" and uses it when the locale is omitted from `ILibDateFmtOptions.locale` or `ILibLocaleInfo()`.

| Option | Contents |
|---|---|
| A | Always specify the locale in `new`. Passing `NULL` returns `ILIBX_ERR_INVALID_ARG` |
| **B (decided)** | If a locale is passed to `new`, that locale is used; if `NULL` is passed, the system locale read by the platform layer is used. There is no function to set a global current locale |
| C | A function that sets a global current locale, as in flutter_ilib (`ilibx_set_current_locale`). If a locale is passed to `new`, that locale is used; if `NULL` is passed, the current locale is used |

With B, the library keeps no global state, while keeping the iLib JS behavior of using the locale of the OS when the locale is omitted. A test that needs a specific locale passes it explicitly; the results are then the same as iLib JS, so BC02 verification is not affected. With A, every app that wants the system locale has to get it by itself. With C, apps call the library the same way as with iLib and flutter_ilib, but it adds global state, so rules are needed for changing and reading the current locale from several threads.

When both the locale and the time zone are omitted, iLib JS DateFmt uses `local`, not the locale's default time zone. ilibx does the same (BC02). To apply this rule, ilibx-core must know whether the locale was omitted, so when ilibx-ffi passes the system locale in place of `NULL`, it also tells ilibx-core that the locale was omitted.

How to get the user's locale on webOS, and which locale to use when the system locale cannot be read, are decided in LLD §6 #23. How Rust expresses an omitted locale is decided in P15.

### D6. Input Form of the Time to Format

flutter_ilib `ILibDateOptions` takes a time in two ways.

- Components: `year`, `month`, `day`, `hour`, `minute`, `second`, `millisecond`, `calendar` (or `type`), `timezone`, `locale`, `dst`
- Absolute time: `unixtime` (milliseconds), `dateTime`, `julianday`, `rd`. If an absolute time is given, it takes priority over the components

Most flutter_ilib tests give the time as components (in `test/date`, `year:` appears about 5,900 times and `unixtime:` 11 times). So the BC02 expectations cannot be verified with epoch milliseconds alone.

| Option | Contents |
|---|---|
| A | Epoch milliseconds `int64_t` only |
| **B (recommended)** | Both an epoch-millisecond function (`ilibx_datefmt_format`) and a struct function (`ilibx_datefmt_format_date`) in the first release |
| C | Only the struct function |

B keeps the common case (showing the current time) short, and handles tests and calendar date input with the struct.

```c
enum { ILIBX_DATE_COMPONENTS = 0, ILIBX_DATE_UNIXTIME, ILIBX_DATE_JULIANDAY, ILIBX_DATE_RD };

typedef struct {
    uint32_t     struct_size;
    int32_t      kind;          /* selects the fields that determine the time */
    int32_t      year, month, day, hour, minute, second, millisecond;  /* kind = COMPONENTS */
    int64_t      unixtime;      /* kind = UNIXTIME, milliseconds */
    double       julianday;     /* kind = JULIANDAY */
    double       rd;            /* kind = RD */
    const char  *calendar;      /* NULL = the locale's calendar, or gregorian if that is missing too */
    const char  *timezone;
    const char  *locale;
    int32_t      dst;           /* ILIBX_BOOL_* (disambiguates the overlapping hour when DST ends) */
} ilibx_date;

/* year/month/day of 0 would be an invalid date, so INIT fills in the flutter_ilib defaults (year 1, January 1) */
#define ILIBX_DATE_INIT { sizeof(ilibx_date), ILIBX_DATE_COMPONENTS, 1, 1, 1 }

int ilibx_datefmt_format_date(const ilibx_datefmt *f, const ilibx_date *date,
                              char *buf, size_t buf_len, size_t *out_len);
```

flutter_ilib expresses "not given" with `null` per field, but a C struct cannot, so `kind` states which fields to use. ilibx-rust requires year, month and day through a constructor such as `DateFields::ymd(2026, 11, 30)`, and fills the rest with the `..` syntax.

```rust
let text = fmt.format_date(&DateFields { hour: 15, minute: 4, ..DateFields::ymd(2026, 11, 30) })?;
```

The use of the `week` field, and how the components are interpreted when `timezone` is missing, need further checking (P5).

### D7. Thread Safety (§6 #11)

| Option | Contents |
|---|---|
| **A (recommended)** | Objects do not change after creation. The same object may be queried and used for formatting from several threads at once. Freeing must not happen at the same time as other calls. ilibx-rust types are `Send + Sync` |
| B | An object is used from only one thread. `Send` only |

To keep A, objects must hold no mutable cache, or must use a lock. The `locale.bin` mapping is done only once with `std::sync::OnceLock` (stabilized in Rust 1.70, within TC06).

### D8. Data Loading and Data Path (FR1-1, §6 #6, #22)

| Option | Contents |
|---|---|
| **A (recommended)** | The path is fixed at `/usr/share/ilibx/locale.bin`. Mapped on the first call; on failure, `ILIBX_ERR_DATA` |
| B | A + changing the path with an environment variable (e.g. `ILIBX_DATA_PATH`) (for development and testing) |
| C | A + explicit initialization with `ilibx_init(path)` |

The loading time and flow are in §2.3. Development PCs and tests need a way to change the path. C lets code set the path, but it creates a "ready" state, and what happens when the app forgets the call must be decided (LLD §6 #22). This document proposes considering B together with A. Whether to retry after a failure is decided in LLD §6 #6.

### D9. Form of List Results

This applies to cases that return several values, such as AM/PM ranges (S6) and the script list (§4.1).

| Option | Contents |
|---|---|
| **A (recommended)** | A count function + a lookup-by-index function (`_count`, `_get(i, …)`) |
| B | One string joined with a delimiter |
| C | A list object (`_list_new` / `_list_get` / `_list_free`) |

A needs no allocation and uses the D3 buffer rules as they are. ilibx-rust wraps it into a `Vec`.

### D10. ABI Versioning

- The soname is `libilibx.so.1`. The signatures and meanings of existing functions are not changed; new functions are added.
- Input structs are extended with the D2 `struct_size`.
- Enum constant values are fixed, and only new values are added. Unknown values give `ILIBX_ERR_INVALID_ARG`.
- `ilibx.h` defines `ILIBX_VERSION_MAJOR/MINOR/PATCH` so they can be compared with `ilibx_version()`.
- A version script exports only `ilibx_*` symbols. Prefix clashes are checked in HLD §7 #20.

### D11. Shape of ilibx-rust

| Item | Proposal |
|---|---|
| Linking | `unsafe extern "C"` declarations + `#[link(name = "ilibx")]` dynamic linking. Does not have ilibx-core, ilibx-ffi or a platform package as Cargo dependencies (TC04) |
| Declarations | TBD: write them by hand, or commit `bindgen` output to the repository. bindgen is not run at build time (TC08) (P6) |
| Types | `DateFmt`, `LocaleInfo`. `free` in `Drop` |
| Options | `DateFmtOpts` with `#[derive(Default)]`. Every field is an `Option`, and `None` becomes 0 or `NULL` in C. It holds no actual default values |
| Results | `Result<String, ilibx::Error>`. Calls first with a stack buffer, and if that is too short, calls again with the required size |
| LocaleInfo values | The clock is a `Clock` enum, and the † getters return `Option<String>`. Integer lookups that cannot fail on a valid object are returned without `Result` |
| Errors | An `ilibx::Error` enum, one to one with the error codes. Implements `std::error::Error` |
| Threads | If D7 is A, `unsafe impl Send + Sync` |

```rust
#[derive(Clone, Debug, Default)]
pub struct DateFmtOpts<'a> {
    pub length: Option<Length>,
    pub kind: Option<DateFmtType>,
    pub date: Option<&'a str>,
    pub time: Option<&'a str>,
    pub timezone: Option<&'a str>,     // None = locale default ("local" if the locale is also omitted), Some("local") = system
    pub calendar: Option<&'a str>,
    pub clock: Option<Clock>,
    pub use_native: Option<bool>,
    pub template: Option<&'a str>,
    pub meridiems: Option<&'a str>,
}
```

### D12. Input That Is Syntactically Valid but Has No Data

Behavior of flutter_ilib 2.0.0:

| Input | flutter_ilib |
|---|---|
| Unknown time zone ID | Falls back to `Etc/UTC` without an error (`ILibTimeZone`) |
| Locale without `localeinfo` data | Uses built-in defaults without an error (`ILibLocaleInfo`) |
| DateFmt for a locale without data | No exception. Continues with empty format data (actual output needs checking, P7) |

| Option | Contents |
|---|---|
| **A (recommended)** | Behave the same as flutter_ilib. Even when a fallback happens, return `ILIBX_OK` and the same result. Return an error code only where flutter_ilib throws |
| B | Always return an error code when data is missing |

B is clearer for the app, but conflicts with BC02 (matching results). Under A the app cannot tell whether a fallback happened (U5), so if that becomes necessary, a new lookup function that reports fallbacks will be added.

### D13. How LocaleInfo Is Queried

| Option | Contents | Pros | Cons |
|---|---|---|---|
| **A (recommended)** | One function per item (`ilibx_localeinfo_get_clock` and so on) | Clear types, one to one with flutter_ilib getters | As many functions as items (about 35 based on §4.1) |
| B | Fill all values into one struct (`ilibx_localeinfo_get(locale, &info)`) | One function, no object lifecycle to manage | The struct grows as items are added; buffer handling for string values is hard |
| C | Lookup by key (`ilibx_localeinfo_get_str(li, "decimal", …)`) | Fewest functions | No type checking; key names also become ABI |

Under A, LocaleInfo uses the same `new`/`free` pattern as DateFmt. Integer items return an `int` error code and write the value to `int32_t *out`, and do not fail on a valid object.

## 7. flutter_ilib API Mapping Table

Based on flutter_ilib 2.0.0 (`de16084`). When flutter_ilib tests are used as the secondary check for BC02, their inputs and options are converted into ilibx calls following this table. The mapping for the iLib JS tests, the BC02 baseline, is decided in P14.

| flutter_ilib | C ABI (tentative) | ilibx-rust (tentative) |
|---|---|---|
| `ILibLocaleInfo(locale)` | `ilibx_localeinfo_new(locale, &out)` | `LocaleInfo::new(locale)` |
| `ILibLocaleInfo.get<item>()` | `ilibx_localeinfo_get_<item>` (§4.1) | `LocaleInfo::<item>()` |
| `ILibDateFmt(ILibDateFmtOptions(locale: …, …))` | `ilibx_datefmt_new(locale, &opts, &out)` | `DateFmt::new(locale, DateFmtOpts)` |
| Fields of `ILibDateFmtOptions` | Fields of `ilibx_datefmt_opts` (§4.2) | Fields of `DateFmtOpts` |
| `ILibDateFmt.format(ILibDateOptions(unixtime: ms))` | `ilibx_datefmt_format(f, ms, …)` | `DateFmt::format(ms)` |
| `ILibDateFmt.format(ILibDateOptions(year: …, …))` | `ilibx_datefmt_format_date(f, &date, …)` | `DateFmt::format_date(&DateFields)` |
| `ILibDateFmt.getCalendar / getClock / getTemplate / getDateComponentOrder / getMeridiemsRange` | `ilibx_datefmt_get_*`, `ilibx_datefmt_meridiems_*` (§4.3) | `DateFmt::<item>()` |
| `MeridiemsInfo(name, start, end)` | `ilibx_datefmt_meridiems_get_name` / `_get_start` / `_get_end` | `Meridiem { name, start, end }` |
| `ArgumentError` / `UnimplementedError` | `ILIBX_ERR_INVALID_ARG` / `ILIBX_ERR_UNSUPPORTED` | `Error::InvalidArg` / `Error::Unsupported` |

## 8. Open Issues in This Document

| # | Contents | Related |
|---|---|---|
| P1 | Whether to adopt each recommendation in D1–D13, except D5 | LLD §6 #11, #12, #22 |
| P2 | ~~Check flutter_ilib names, fields and defaults~~ Done (2026-11-30, `de16084`) | BC02 |
| P3 | Whether to add lookups for lists of month and weekday names that only ilibx has (flutter_ilib has none, S6) | FR4-4, BC02 |
| P4 | `panic = "unwind"` / `"abort"` (D4) | QA04, QA05 |
| P5 | Use of the `week` field in `ILibDateOptions`, and interpretation of component input when `timezone` is missing (D6) | BC02 |
| P6 | How the ilibx-rust extern declarations are written (by hand / bindgen output committed to the repository) (D11) | TC08 |
| P7 | Check the actual output of flutter_ilib DateFmt for invalid locale strings and for locales without data, and whether to introduce `ILIBX_ERR_INVALID_LOCALE` (D4, D12) | BC02 |
| P8 | A way to change the data path for development and testing (D8) | LLD §6 #6 |
| P9 | ~~Format of the start and end of AM/PM ranges~~ Decided: `"HH:MM"` strings, as in flutter_ilib (2026-11-30, §2.1 "Results and shape") | FR4-4 |
| P10 | Where the source of truth for the public header (`ilibx.h`) and constant definitions lives (generated from ilibx-ffi / written by hand). Decided when implementation starts | D10, TC04 |
| P11 | Apply the † principles of §2.1 (results and shape) and the FR14-1 wording revision to the HLD. Compatibility is already in HLD §5.4 | HLD §3.2, §5.4 |
| P12 | Updating `locale.bin` while running: add rename-based replacement at install time to the LLD open issues as a deployment rule (§2.3) | LLD §5.3, §6 #6, HLD TC03 |
| P13 | Locale chain merging: reviewed in the [locale data lookup proposal](locale_data_lookup_proposal.md) (does not affect the API shape) | HLD FR1-4, LLD §5.2.5 |
| P14 | The comparisons in this document (§2.4, §3, §4, §7) were written against flutter_ilib 2.0.0. Since the BC02 baseline is now iLib JS, check the same points again against iLib JS, and define the mapping that converts the inputs and options of iLib JS tests into ilibx calls | BC02, HLD §7 #1 |
| P15 | How ilibx-rust expresses an omitted locale (an `Option` argument / a separate constructor, and so on) (D5) | FR1-3, FR15-1 |
