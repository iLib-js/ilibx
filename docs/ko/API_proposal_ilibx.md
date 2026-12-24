# (제안) ilibx API 사용 형태: LocaleInfo, DateFmt

> **영어판**: [en/API_proposal_ilibx.md](../en/API_proposal_ilibx.md). 이 한국어판이 작성 원본이며, 영어판은 이 문서를 번역해 만든다. 내용을 고칠 때는 이 문서를 먼저 고친다.

| 날짜 | 변경 내용 |
|---|---|
| 2026-12-15 | 초안 |
| 2026-12-22 | 결과 기준을 iLib JS로 바꾼 HLD BC02에 맞춤. P14 추가 |
| 2026-12-23 | OS별 기능을 플랫폼 패키지로 분리한 HLD §5.1에 맞춤. HLD FR1-2, FR1-3에 맞춰 D5를 B안으로 정하고, P15 추가 |

> **이 문서의 성격**: 확정 명세가 아니라 **검토용 제안서**다. 결정 항목마다 선택지와 추천안을 적고, 관련 미결 사항 번호(LLD §6 #n, HLD §7 #n)를 표시한다. 리뷰에서 합의한 내용만 [LLD](LLD_ilibx.md) §5.4(인터페이스 명세)와 [HLD](HLD_ilibx.md) §3.2(FR)로 옮기고, 이 문서에서 정한 것만으로 미결 사항을 닫지 않는다.
>
> ilibx 쪽 함수·타입·상수 이름은 모두 **가칭**이다. flutter_ilib 쪽 이름과 동작은 flutter_ilib 2.0.0(`de16084`)의 `lib/ilib_localeinfo.dart`, `lib/ilib_datefmt.dart`, `lib/ilib_date.dart`, `lib/ilib_calendar.dart`, `lib/ilib_timezone.dart`에서 확인했다.

## 1. 목적과 범위

### 1.1 목적

LocaleInfo(로케일 정보)와 DateFmt(날짜 포맷)는 ilibx에서 **가장 먼저 완성하고 정리할 기능**이다. 이 문서는 두 객체로 C / LVGL 앱과 Rust 앱의 실제 사용 흐름을 그려 보고, API 형태가 쓰기 편한지 확인한다. 두 객체에서 정한 형태(객체 생명주기, 옵션, 버퍼, 오류)는 이후 다른 기능에도 같은 틀로 적용한다.

### 1.2 대상 기능

| 객체 | FR | 내용 |
|---|---|---|
| LocaleInfo | FR3-1 | 시계, 달력, 시간대, 구분 기호, 숫자, 주의 시작 요일 등 로케일 관례 |
| DateFmt | FR4-1~4 | 날짜·시간 포맷, 달력별 포맷, 이름과 숫자 현지화, 포맷 메타데이터 |
| 공통 | FR1-1, FR1-3, FR13-1, FR14-1~3, FR15-1 | 데이터 로딩, 기본 로케일, 버전, 객체 생명주기, 결과·오류 전달, ilibx-rust |

### 1.3 다루는 미결 사항

| 미결 사항 | 이 문서 |
|---|---|
| LLD §6 #6 `locale.bin`이 없거나 깨졌을 때 | D8 |
| LLD §6 #22 초기화 함수 유무 | §2.3, D8 |
| LLD §6 #11 핸들의 스레드 안전성 | D7 |
| LLD §6 #12 C 함수 목록, 오류 코드, 버퍼 부족 처리 | D3, D4, §5 |
| HLD §7 #20 C 심볼 접두어 `ilibx_` 충돌 | D10 |

### 1.4 이번 범위에서 제외하는 것

숫자·통화·기간 포맷, 국가, 스크립트 정보 객체, 대소문자 변환, 시간대 오프셋·목록 API, 사용 가능한 로케일 목록. Native API 전체 범위는 HLD §7 #1에서 정한다.

## 2. 설계 원칙과 호출 구조

### 2.1 설계 원칙

이 문서의 모든 제안은 아래 원칙 안에서만 선택지를 둔다. 출처가 HLD·LLD가 아닌 항목(†)은 이 문서가 새로 제안하는 원칙이며, 합의되면 HLD에 반영한다.

| 묶음 | 원칙 | 출처 |
|---|---|---|
| 공개 범위 | 공개 인터페이스는 C ABI 하나다 | TC02 |
| | ilibx-rust는 C ABI 위의 얇은 래퍼다. ilibx-core, ilibx-ffi, 플랫폼 패키지를 Cargo 의존성으로 두지 않고 `libilibx.so`에 동적 링크한다 | TC04, FR15-1 |
| 호출 규칙 | 객체는 생성(`_new`)과 해제(`_free`)를 한 쌍으로 다루고, 그 사이에 사용 함수를 호출한다. 상태가 필요 없는 기능(`ilibx_version` 등)은 객체 없이 호출한다 | FR14-1 (HLD 문구 수정 필요) |
| | 문자열은 입력과 출력 모두 NUL로 끝나는 UTF-8이다. 출력은 호출자 버퍼에 쓴다 | FR14-2 |
| | 오류는 숫자 코드로 알린다. panic은 경계를 넘지 않는다 | FR14-3, QA05 |
| | 콜백을 두지 않는다 | HLD §5.4 |
| 결과와 형태 | 같은 로케일과 입력에 대해 iLib JS와 같은 결과를 낸다 | BC02 |
| | **제공하는 기능과 호출 방식은 iLib·flutter_ilib을 따른다.** 객체·기능 구성, 함수·옵션 이름(대소문자 표기만 언어에 맞춤), 옵션 값, 기본값과 대체 동작, 결과 값의 표현이 여기에 해당한다 | † |
| | **다루는 방식은 C·Rust 관례를 따른다.** 메모리 관리, 오류 전달, 문자열 전달, "값 없음" 표현이 해당된다 | † |
| | iLib과 다르게 만드는 것은 언어 특성상 피할 수 없거나 위 원칙에 따른 경우로 한정한다. 다른 점은 모두 §2.4에 기록한다 | † |
| 호환성 | 같은 soname 안에서는 공개한 C 함수, 구조체 배치, 상수 값을 바꾸거나 지우지 않는다. 필요하면 새 함수·필드·값을 추가한다 | HLD §5.4, D10 |

### 2.2 호출 구조

C 앱과 Rust 앱은 코드 형태가 다르지만, 둘 다 `libilibx.so`의 **같은 C 함수**를 호출한다. Rust 앱에는 그 사이에 얇은 변환 계층(ilibx-rust)이 하나 더 있을 뿐이다.

**[그림 2-1]** 앱 코드에서 라이브러리까지의 계층

```
 ┌──────────── C / LVGL 앱 바이너리 ────────────┐   ┌──────────────── Rust 앱 바이너리 ────────────────┐
 │ ① 앱 코드                                    │   │ ① 앱 코드                                        │
 │    ilibx_datefmt_new(...)                    │   │    DateFmt::new(...)?.format(ms)?                │
 │    ilibx_datefmt_format(f, ms, buf, len, …)  │   │ ──────────────────────────────────────────────── │
 │                                              │   │ ② ilibx-rust (앱에 같이 컴파일되는 얇은 래퍼)     │
 │    #include <ilibx.h>   ← 함수 선언만         │   │    unsafe extern "C" {                           │
 │                                              │   │        fn ilibx_datefmt_format(...);             │
 │                                              │   │    }                                             │
 └──────────────────────┬───────────────────────┘   └────────────────────────┬─────────────────────────┘
                        │ ③ C ABI 호출 (같은 함수, 같은 인자)                  │
                        ▼                                                     ▼
 ┌──────────────────────────────── libilibx.so (기기에 하나) ───────────────────────────────┐
 │ ④ ilibx-ffi : 포인터·버퍼·오류 코드 변환, panic 차단                                      │
 │    ilibx-linux (플랫폼 계층): locale.bin mmap, 시스템 시간대·로케일 읽기                  │
 │ ⑤ ilibx-core: 실제 포맷 로직 (no_std, 데이터는 &[u8]로만 받음)                             │
 └──────────────────────────────────────────────────────────────────────────────────────────┘
```

C 앱은 ①에서 ③을 직접 호출하고, Rust 앱은 ①과 ③ 사이에 ②가 있다. ③ 아래는 두 앱이 같다. ②는 Rust 앱 바이너리에 들어가지만 포맷 로직은 없으므로 단일 버전 조건(TC04)을 깨지 않는다.

#### 계층별 코드 (날짜 포맷 한 번)

아래 코드는 계층의 역할을 보여 주기 위한 예시 코드다. 이름과 세부는 §6의 결정 항목에 따라 바뀐다.

**① Rust 앱 코드**

```rust
let fmt = DateFmt::new("ko-KR", DateFmtOpts { length: Some(Length::Full), ..Default::default() })?;
let text = fmt.format(now_ms)?;
```

**② ilibx-rust**: C 앱 개발자가 직접 하는 일(버퍼 준비, 오류 코드 확인, 해제)을 대신 처리한다.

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
            ILIBX_ERR_BUFFER_TOO_SMALL => self.format_with_capacity(ms, need + 1), // 힙 버퍼로 한 번 더
            e => Err(Error::from_code(e)),
        }
    }
}

impl Drop for DateFmt {
    fn drop(&mut self) { unsafe { ilibx_datefmt_free(self.raw) } }
}
```

**③ C ABI 경계**: `ilibx.h`의 선언과 ②의 `unsafe extern "C"` 선언은 같은 함수를 가리킨다.

```c
int  ilibx_datefmt_format(const ilibx_datefmt *f, int64_t ms,
                          char *buf, size_t buf_len, size_t *out_len);
void ilibx_datefmt_free(ilibx_datefmt *f);
```

**④ ilibx-ffi**: `libilibx.so`의 진입점. C 값을 Rust 값으로 바꾸고 결과를 D3 규칙대로 버퍼에 쓴다.

```rust
#[unsafe(no_mangle)]
pub extern "C" fn ilibx_datefmt_format(f: *const DateFmtHandle, ms: i64,
                                       buf: *mut c_char, buf_len: usize,
                                       out_len: *mut usize) -> i32 {
    guard(|| {                                       // catch_unwind → ILIBX_ERR_INTERNAL (D4)
        let f = unsafe { f.as_ref() }.ok_or(Error::InvalidArg)?;
        let s = f.core.format(ms)?;                  // ⑤ 호출
        write_out(&s, buf, buf_len, out_len)         // 버퍼 복사, 필요한 길이 기록 (D3)
    })
}
```

**⑤ ilibx-core**: 실제 처리를 맡는다. C 타입과 OS 기능에 의존하지 않는다.

```rust
impl DateFmt {
    pub fn format(&self, ms: i64) -> Result<String, CoreError> {
        /* 시간대 적용, 달력 변환, 패턴 적용 … */
    }
}
```

#### C와 Rust에서 같은 것과 다른 것

**[표 2-1]** 언어별 차이

| 같은 것 (보장해야 함) | 다른 것 (언어 관례를 따른 것) |
|---|---|
| 객체 종류, 옵션 항목, 기본값 | 버퍼 준비 주체 (C: 앱 / Rust: ②) |
| 포맷·조회 결과 | 오류 표현 (C: `int` 오류 코드 / Rust: `Result`) |
| 오류의 종류 | 해제 (C: `_free` 호출 / Rust: `Drop`) |
| 로케일 데이터, 라이브러리 버전 | "지정하지 않음" 표기 (C: 0 또는 `NULL` / Rust: `None`) |

결과가 언어에 따라 달라지지 않도록 다음 규칙을 둔다.

- ilibx-rust의 메서드 하나는 C 함수 하나(또는 정해진 순서의 호출)에만 대응한다.
- ilibx-rust에는 포맷·조회 로직을 두지 않는다. 버퍼 처리, 타입 변환, 해제만 한다.
- 옵션 기본값의 실제 값은 `libilibx.so`가 정한다. C 옵션 구조체에서는 0과 `NULL`이, ilibx-rust에서는 `None`(`Default`)이 "지정하지 않음"을 뜻한다.

### 2.3 데이터 로딩 시점

이 문서는 초기화 함수를 두지 않고, 데이터가 필요한 첫 호출에서 동기로 `locale.bin`을 매핑하는 방식을 제안한다. 초기화 함수 유무는 미결이다(LLD §6 #22). 이 제안과 HLD FR1-5(해제하지 않음)를 API 호출 흐름으로 나타내면 다음과 같다. 앱은 로딩을 직접 호출하지 않는다.

> 여기서 다루는 것은 `locale.bin` 파일 하나를 **매핑**하는 시점이다. 한 로케일의 값을 여러 문서(root → 언어 → … → 언어-지역)에서 찾아 flutter_ilib의 병합과 같은 결과를 내는 방법은 [로케일 데이터 조회 제안서](locale_data_lookup_proposal.md)에서 다룬다(P13). 어느 방법이든 앱이 호출하는 함수는 같다.

**[그림 2-2]** `locale.bin` 로딩 흐름

```
앱 시작 ──(libilibx.so는 링크되어 있지만 아직 아무 일도 하지 않음)
   │
   ├─ ilibx_version()                 → 데이터가 필요 없으므로 매핑하지 않음
   │
   ├─ ilibx_localeinfo_new("ko-KR")   → ★ 데이터가 필요한 첫 호출
   │     ├─ /usr/share/ilibx/locale.bin을 열고 읽기 전용으로 mmap
   │     ├─ 헤더 검사 (매직 넘버, 형식 버전, CRC 여부는 LLD §6 #5)
   │     └─ 성공: 전역 OnceLock에 저장 / 실패: ILIBX_ERR_DATA
   │
   ├─ ilibx_datefmt_new(...)          → 이미 매핑된 데이터를 사용
   ├─ ilibx_datefmt_format(...)       → 객체가 가진 데이터 참조만 사용
   │
프로세스 종료 ──(매핑을 해제하지 않음. OS가 정리)
```

**[표 2-2]** 로딩 동작

| 항목 | 내용 | 근거 |
|---|---|---|
| 시점 | 데이터가 필요한 첫 함수(`_new`, `ilibx_data_info`)를 호출할 때. `ilibx_version`, `ilibx_strerror`는 매핑하지 않는다 | 제안 (LLD §6 #22) |
| 방식 | 동기. 호출한 스레드에서 바로 매핑하고, 매핑이 끝난 뒤 반환한다 | 제안 (LLD §6 #22) |
| 횟수 | 프로세스당 한 번. 여러 스레드가 동시에 처음 호출해도 `OnceLock`이 한 스레드만 매핑하게 하고 나머지는 기다리게 한다 | D7 |
| 해제 | 하지 않는다. 앱이 만든 객체는 매핑된 데이터를 가리키기만 한다 | FR1-5 |
| 비용 | 파일 전체를 읽지 않는다. 매핑과 헤더 검사만 하고, 실제 페이지는 처음 접근할 때 OS가 읽는다. 다른 프로세스가 이미 읽은 페이지는 공유한다 | QA01, QA02 |
| 실패 | `ILIBX_ERR_DATA`. D4의 규칙에 따라 앱이 확인을 생략해도 비정상 종료되지 않는다. 다음 호출에서의 재시도 여부는 미정 | LLD §6 #6 |
| 경로 | `/usr/share/ilibx/locale.bin` 고정. 개발·테스트용 경로 변경 수단은 D8 | TC03, D8 |

다른 시점을 추천하지 않는 이유:

| 대안 | 문제 |
|---|---|
| 라이브러리가 로드될 때(앱 시작, `main` 이전) | ilibx를 링크만 하고 쓰지 않는 프로세스도 비용을 부담한다. 실패를 앱에 알릴 방법이 없다 |
| 앱이 호출하는 초기화 함수(`ilibx_init`) | "준비 완료" 상태가 생긴다. 호출을 빠뜨렸을 때의 동작(실패로 둘지, 첫 호출에서 매핑할지)을 정해야 한다. 대신 데이터 경로 같은 설정을 코드에서 넘길 수 있다(D8 C). 채택 여부는 LLD §6 #22 |
| 객체를 만들 때마다 매핑 | 매핑이 반복되고, 객체마다 데이터 버전이 달라질 수 있다 |

**실행 중 데이터 갱신.** 프로세스가 실행 중일 때 패키지 업데이트로 `locale.bin`이 바뀌는 경우의 동작은 교체 방식에 따라 다르다.

| 교체 방식 | 실행 중인 프로세스 |
|---|---|
| 새 파일을 만든 뒤 rename으로 교체 | 안전하다. 이전 파일을 계속 매핑하므로 재시작 전까지 이전 데이터를 쓴다. `.so`도 이전 버전을 쓰므로 라이브러리와 데이터의 버전이 일치한다(TC03) |
| 같은 파일에 덮어쓰기 | 매핑된 내용이 바뀌어 잘못된 결과가 나오거나, 파일 크기가 줄면 프로세스가 SIGBUS로 비정상 종료될 수 있다 |

따라서 설치할 때 `locale.bin`은 rename 방식으로 교체해야 한다. 이는 API가 아니라 배포 규칙이므로 LLD에서 다룰 항목으로 제안한다(P12).

### 2.4 iLib·flutter_ilib과 다른 점

§2.1 "결과와 형태"에 따라 다르게 만든 곳의 전체 목록이다. 결과 값의 뜻은 모두 flutter_ilib과 같다. 새로 다르게 만드는 곳이 생기면 이 표에 추가한다.

**[표 2-3]** flutter_ilib과 다른 점

| flutter_ilib | ilibx | 이유 |
|---|---|---|
| 이름 있는 선택 인자 (`ILibDateFmtOptions(length: 'full')`) | 옵션 구조체 + `_INIT` 매크로 (C) / `Default` 구조체 (Rust) | 언어: C에는 이름 있는 인자가 없음 (D2) |
| `null`로 "지정하지 않음" | 0·`NULL` (C) / `None` (Rust) | 언어: C 정수에 `null`이 없음 (D2) |
| `ILibDateOptions`의 필드별 `null`로 입력 방식 구분 | `ilibx_date.kind`로 명시 | 언어: 같은 이유 (D6) |
| 예외 (`ArgumentError`, `UnimplementedError`) | 오류 코드 (C) / `Result` (Rust) | 언어 (D4) |
| 자동 메모리 관리 | `_new`/`_free` (C) / `Drop` (Rust) | 언어 (D1) |
| `String` 반환 | 호출자 버퍼 (C) / `String` (Rust) | 언어 (D3) |
| `List` 반환 (`getAllScripts`, `getMeridiemsRange`) | 개수 + 인덱스 조회 (C) / `Vec` (Rust) | 언어 (D9) |
| `getCurrencyFormats()`가 객체 반환 | 키(열거 상수)를 받는 조회 함수 하나 | 언어: C에 객체 반환이 없음 (§4.1) |
| `ILibLocaleInfo.getLocale()`이 `ILibLocale` 객체 반환 | 로케일 태그 문자열 | 언어: 같은 이유 (§4.1) |
| `ILibDateFmt.getCalendar()`가 `ILibCalendar` 객체 반환 | 달력 이름 문자열 | 언어: 달력 객체를 공개하지 않음 (§4.3) |
| 옵션 필드 `template` | `template_str` | 언어: `template`은 C++ 예약어라 C++ 앱에서 헤더를 쓸 수 없음 (§4.2) |
| `ILibLocaleInfo.getClock()`이 문자열 `'12'`/`'24'` | 정수 12/24 | flutter_ilib `ILibDateFmt.getClock()`이 이미 정수라서 그쪽과 맞춤 (§4.1) |
| 로케일을 `ILibDateFmtOptions.locale`로 받고, 생략하면 전역 현재 로케일 | `_new`의 인자로 받고, `NULL`이면 시스템 로케일. 전역 현재 로케일은 없음 | 전역 상태를 두지 않음 (HLD FR1-2, FR1-3, D5) |

## 3. 사용성 확인 시나리오

각 시나리오는 flutter_ilib(비교 기준) → C → Rust 순서로 적는다. 리뷰에서는 §3.7의 확인 항목을 기준으로 검토한다.

### 3.1 S1: 오늘 날짜 표시 (기본 흐름)

```dart
// flutter_ilib
final fmt = ILibDateFmt(ILibDateFmtOptions(locale: 'ko-KR', length: 'full'));
final text = fmt.format(ILibDateOptions(dateTime: DateTime.now()));
```

```c
/* C / LVGL */
ilibx_datefmt *fmt = NULL;
ilibx_datefmt_opts opts = ILIBX_DATEFMT_OPTS_INIT;     /* struct_size만 채우고 나머지는 0 = 기본값 (D2) */
opts.length = ILIBX_LENGTH_FULL;

if (ilibx_datefmt_new("ko-KR", &opts, &fmt) == ILIBX_OK) {
    char buf[ILIBX_DATEFMT_BUF_HINT];
    if (ilibx_datefmt_format(fmt, now_ms, buf, sizeof buf, NULL) == ILIBX_OK)
        lv_label_set_text(label, buf);                  /* "2026년 11월 30일 월요일" 형태 */
    ilibx_datefmt_free(fmt);
}
```

```rust
// Rust
let fmt = DateFmt::new("ko-KR", DateFmtOpts { length: Some(Length::Full), ..Default::default() })?;
label.set_text(&fmt.format(now_ms)?);
```

flutter_ilib 기본값은 `type = 'date'`, `length = 'short'`, `date = 'dmy'`, `time = 'ahm'`이다. ilibx도 옵션을 지정하지 않으면 이 값을 쓴다(§4.2).

### 3.2 S2: 시계 위젯 (LocaleInfo와 DateFmt)

설정 화면에는 로케일 기본 시계를 보여 주고, 사용자가 12/24시간제를 고르지 않았으면 포맷터는 로케일 기본을 따른다. 포맷터는 한 번 만들어 매분 재사용한다.

```dart
// flutter_ilib
final localeClock = ILibLocaleInfo('en-US').getClock();          // '12'
final clockFmt = ILibDateFmt(ILibDateFmtOptions(
    locale: 'en-US', type: 'time', time: 'ahm', clock: userPref)); // userPref가 null이면 로케일 기본
```

```c
/* 설정 화면: 로케일 기본 시계 표시. 오류 확인을 생략하는 방식 (D4) */
ilibx_localeinfo *li = NULL;
int32_t locale_clock = 24;                                        /* 실패하면 이 앱 기본값이 남는다 */
ilibx_localeinfo_new("en-US", &li);                               /* 실패하면 li = NULL */
ilibx_localeinfo_get_clock(li, &locale_clock);                    /* 12. li가 NULL이면 값을 건드리지 않음 */
ilibx_localeinfo_free(li);                                        /* NULL이면 아무것도 안 함 */

/* 시계 포맷터 */
ilibx_datefmt_opts opts = ILIBX_DATEFMT_OPTS_INIT;
opts.type  = ILIBX_DATEFMT_TIME;
opts.time  = "ahm";
opts.clock = user_clock_pref;                                     /* 0이면 로케일 기본 */

ilibx_datefmt *clock_fmt = NULL;
ilibx_datefmt_new("en-US", &opts, &clock_fmt);
/* 타이머마다: ilibx_datefmt_format(clock_fmt, now_ms, buf, sizeof buf, NULL);  "3:04 PM" */
```

```rust
let locale_clock = LocaleInfo::new("en-US")?.clock();             // Clock::H12
let clock_fmt = DateFmt::new("en-US", DateFmtOpts {
    kind: Some(DateFmtType::Time),
    time: Some("ahm"),
    clock: user_pref,                                             // None이면 로케일 기본
    ..Default::default()
})?;
```

LocaleInfo는 D12에 따라 없는 로케일에서도 실패하지 않으므로, 실패는 사실상 `locale.bin`이 없을 때뿐이다. 그래서 위처럼 오류 확인을 생략하고 앱 기본값을 먼저 넣어 두는 방식을 쓸 수 있다. 원인을 로그로 남기려면 `new`의 반환값을 `ilibx_strerror`로 출력한다. 실제로 실패하는 경우가 있는 DateFmt는 S4처럼 반환값을 확인한다.

flutter_ilib의 `getClock()`은 문자열(`'12'`/`'24'`)을 반환하지만, ilibx는 C에서 쓰기 쉽도록 정수 12/24로 반환한다. 값의 뜻은 같다.

### 3.3 S3: 로케일 변경

객체는 생성할 때 받은 로케일을 계속 쓴다(flutter_ilib과 같음). 로케일이 바뀌면 앱이 새 로케일로 객체를 다시 만든다.

```c
void on_locale_changed(const char *new_locale)
{
    ilibx_datefmt *next = NULL;
    if (ilibx_datefmt_new(new_locale, &g_opts, &next) != ILIBX_OK)
        return;                                         /* 기존 포맷터를 그대로 둔다 */
    ilibx_datefmt_free(g_fmt);
    g_fmt = next;
}
```

```rust
self.fmt = DateFmt::new(new_locale, self.opts.clone())?;   // 이전 값은 Drop
```

옵션 구조체 안의 문자열 포인터(`time`, `timezone` 등)는 `new` 안에서 복사한다. 앱은 `new` 호출 뒤 그 문자열을 해제해도 된다(D2).

### 3.4 S4: 다른 달력과 현지 숫자

```c
/* fa-IR: 로케일 기본 달력(페르시아력)과 로케일 기본 숫자 */
ilibx_datefmt_new("fa-IR", NULL, &fmt);                 /* opts NULL = 모두 기본값 */
ilibx_datefmt_format(fmt, now_ms, buf, sizeof buf, NULL);

/* 같은 로케일에서 그레고리력으로 */
ilibx_datefmt_opts opts = ILIBX_DATEFMT_OPTS_INIT;
opts.calendar = "gregorian";
ilibx_datefmt_new("fa-IR", &opts, &fmt2);

/* 지원하지 않는 달력 */
opts.calendar = "han";
rc = ilibx_datefmt_new("ko-KR", &opts, &fmt3);          /* ILIBX_ERR_UNSUPPORTED  (flutter_ilib: UnimplementedError) */
opts.calendar = "foo";
rc = ilibx_datefmt_new("ko-KR", &opts, &fmt3);          /* ILIBX_ERR_INVALID_ARG  (flutter_ilib: ArgumentError) */
```

flutter_ilib이 지원하는 달력은 `gregorian`, `thaisolar`, `julian`, `islamic`, `persian`, `persian-algo`, `ethiopic`, `coptic`, `hebrew`다. 달력 오류는 flutter_ilib에서 포맷터를 만들 때 발생하므로 ilibx에서도 `new`가 오류를 반환한다.

### 3.5 S5: 시간대

```c
opts.timezone = NULL;                 /* 로케일을 지정했으면 로케일 기본 시간대 (ko-KR → Asia/Seoul). flutter_ilib과 같음 */
opts.timezone = "local";              /* 시스템 시간대. ilibx-linux가 libc 또는 /etc/localtime으로 읽음 (FR6-2, LLD §5.2.1) */
opts.timezone = "Europe/Berlin";      /* 지정 */
opts.timezone = "Mars/Olympus";       /* 알 수 없는 ID: 오류 없이 Etc/UTC로 대체 (flutter_ilib과 같음, D12) */
```

`NULL`(지정하지 않음)은 시스템 시간대가 아니라 **로케일의 기본 시간대**다. 기기 시계를 표시하는 앱은 `"local"`을 명시해야 한다. 이 차이는 앱 개발자가 혼동하기 쉬우므로 헤더 주석과 가이드에 강조한다(U9). 다만 로케일과 시간대를 모두 지정하지 않으면 iLib JS와 같게 `"local"`을 쓴다(BC02, D5).

### 3.6 S6: 날짜 선택기(picker) UI

선택기를 그리려면 포맷 결과 문자열이 아니라 **구성 요소 순서, 오전·오후 구간, 주의 시작 요일**이 필요하다(FR4-4, FR3-1).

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
ilibx_datefmt_get_date_component_order(fmt, order, sizeof order, NULL);   /* "ymd" → 년·월·일 순서로 휠 배치 */

int32_t n = 0;
ilibx_datefmt_meridiems_count(fmt, &n);                          /* 2 (로케일 표기 방식에 따라 5 또는 7) */
for (int32_t i = 0; i < n; i++) {
    ilibx_datefmt_meridiems_get_name (fmt, i, name[i],  sizeof name[i],  NULL);   /* "오전"  */
    ilibx_datefmt_meridiems_get_start(fmt, i, start[i], sizeof start[i], NULL);   /* "00:00" */
    ilibx_datefmt_meridiems_get_end  (fmt, i, end[i],   sizeof end[i],   NULL);   /* "11:59" */
}

ilibx_localeinfo_get_first_day_of_week(li, &first);              /* 0 = 일요일 */
```

```rust
let fmt = DateFmt::new("ko-KR", DateFmtOpts::default())?;
let order = fmt.date_component_order()?;                // "ymd"
let meridiems: Vec<Meridiem> = fmt.meridiems_range()?;  // name, start, end
let first = LocaleInfo::new("ko-KR")?.first_day_of_week();
```

**월 이름·요일 이름 목록은 flutter_ilib에 조회 함수가 없다.** 앱은 `template` 옵션(예: 월 이름 전체 `"MMMM"`, 요일 이름 전체 `"EEEE"`)으로 포맷터를 만들고 해당 날짜를 포맷해 얻을 수 있다. 이 방식은 flutter_ilib에서도 같은 결과로 검증할 수 있다. 목록 조회 함수를 ilibx에만 따로 둘지는 P3에서 정한다.

### 3.7 확인 항목

| # | 확인할 점 | 관련 |
|---|---|---|
| U1 | S1을 C에서 10줄 안팎, Rust에서 2~3줄로 쓸 수 있는가 | D2, D11 |
| U2 | 옵션을 지정하지 않으면(`opts = NULL` / `Default`) flutter_ilib 기본 결과와 같은가 | D2, BC02 |
| U3 | LocaleInfo 값을 DateFmt 옵션에 그대로 넣을 수 있는가(타입·값이 같은가) | §4, D13 |
| U4 | 로케일을 변경할 때 앱이 할 일이 "새로 만들고 이전 것 해제" 하나뿐인가 | S3, D1 |
| U5 | 실패했을 때 앱이 무엇을 표시할지 판단할 수 있는가 (오류 코드만으로 충분한가) | D4, D12 |
| U6 | 권장 크기의 스택 버퍼로 대부분 끝나고, 부족한 경우를 쉽게 처리할 수 있는가 | D3 |
| U7 | 시계처럼 자주 호출하는 경우 할당 없이 포맷되는가 | D3, QA03 |
| U8 | LVGL UI 스레드와 다른 스레드에서 같은 포맷터를 써도 되는가 | D7 |
| U9 | 시간대 `NULL`(로케일 기본)과 `"local"`(시스템)의 차이를 앱 개발자가 헷갈리지 않는가 | S5 |

## 4. 객체별 API (flutter_ilib 대응)

### 4.1 LocaleInfo

flutter_ilib `ILibLocaleInfo`의 getter와 1:1로 맞춘다. C 함수 이름은 `ilibx_localeinfo_get_<item>`, Rust 메서드는 `<item>()`이다.

결과 형태는 정수(`int32_t *out`)와 문자열(D3의 버퍼 규칙) 두 가지다. flutter_ilib에서 `null`을 반환할 수 있는 getter(†)는 빈 문자열을 반환하고, ilibx-rust는 빈 문자열을 `None`으로 바꾼다. flutter_ilib도 이 getter들에서 빈 문자열을 `null`과 같게 다루므로 정보가 손실되지 않는다.

| 분류 | flutter_ilib | C 항목 | 결과 |
|---|---|---|---|
| 일반 | `getLanguageName` | `language_name` | 문자열 (영어) |
| | `getRegionName` † | `region_name` | 문자열 (영어) |
| | `getLocale` | `locale` | 문자열 (로케일 태그. flutter_ilib은 `ILibLocale` 객체) |
| 날짜·시간 | `getClock` | `clock` | 정수 12 / 24 (flutter_ilib은 문자열) |
| | `getCalendar` | `calendar` | 문자열 (`"gregorian"` 등) |
| | `getTimeZone` | `timezone` | 문자열 (IANA ID) |
| | `getFirstDayOfWeek` | `first_day_of_week` | 정수 0(일)~6(토) |
| | `getWeekEndStart` | `weekend_start` | 정수 0~6 |
| | `getWeekEndEnd` | `weekend_end` | 정수 0~6 |
| | `getMeridiemsStyle` | `meridiems_style` | 문자열 (`"gregorian"`, `"chinese"`, `"ethiopic"`) |
| 숫자 | `getDecimalSeparator` | `decimal_separator` | 문자열 |
| | `getNativeDecimalSeparator` | `native_decimal_separator` | 문자열 |
| | `getGroupingSeparator` | `grouping_separator` | 문자열 |
| | `getNativeGroupingSeparator` | `native_grouping_separator` | 문자열 |
| | `getPrimaryGroupingDigits` | `primary_grouping_digits` | 정수 |
| | `getSecondaryGroupingDigits` | `secondary_grouping_digits` | 정수 |
| | `getPercentageFormat` | `percentage_format` | 문자열 (`"{n}%"` 등) |
| | `getNegativePercentageFormat` | `negative_percentage_format` | 문자열 |
| | `getPercentageSymbol` | `percentage_symbol` | 문자열 |
| | `getNativePercentageSymbol` | `native_percentage_symbol` | 문자열 |
| | `getExponential` | `exponential` | 문자열 |
| | `getNativeExponential` | `native_exponential` | 문자열 |
| | `getNegativeNumberFormat` | `negative_number_format` | 문자열 |
| | `getDigitsStyle` | `digits_style` | 문자열 (`"western"`, `"optional"`, `"native"`) |
| | `getDigits` † | `digits` | 문자열 (10글자) |
| | `getNativeDigits` † | `native_digits` | 문자열 (10글자) |
| | `getRoundingMode` | `rounding_mode` | 문자열 |
| 통화 | `getCurrency` | `currency` | 문자열 (ISO 4217) |
| | `getCurrencyFormats` | `currency_format` (키: common / commonNegative / iso / isoNegative) | 문자열 4개. 키를 열거 상수로 받는 함수 하나로 둔다 |
| 스크립트 | `getScript` | `script` | 문자열 (ISO 15924) |
| | `getDefaultScript` | `default_script` | 문자열 |
| | `getAllScripts` | `scripts_count` / `scripts_get` | 목록 (D9) |
| 기타 | `getUnits` | `units` | 문자열 (`"metric"`, `"uscustomary"` 등) |
| | `getPaperSize` | `paper_size` | 문자열 (`"A4"` 등) |
| | `getDelimiterQuotationStart` | `quotation_start` | 문자열 |
| | `getDelimiterQuotationEnd` | `quotation_end` | 문자열 |

로케일 데이터에 `localeinfo` 섹션이 없으면 flutter_ilib은 내장 기본값(달력 `gregorian`, 시계 24, 통화 `USD`, 시간대 `Etc/UTC` 등)을 쓴다. ilibx도 같은 기본값을 쓴다(D12).

### 4.2 DateFmt 옵션

flutter_ilib `ILibDateFmtOptions`의 필드와 1:1로 맞춘다. `locale`은 옵션이 아니라 `ilibx_datefmt_new`의 인자로 받는다(D5).

| flutter_ilib 필드 | C 필드 | C 값 | 지정하지 않았을 때 (flutter_ilib 기본) |
|---|---|---|---|
| `length` | `length` | `ILIBX_LENGTH_SHORT / MEDIUM / LONG / FULL` | `short` |
| `type` | `type` | `ILIBX_DATEFMT_DATE / TIME / DATETIME` | `date` |
| `date` | `date` | `"dmy"`, `"dm"`, `"my"`, `"y"`, `"wdmy"` 등 | `"dmy"` |
| `time` | `time` | `"ahm"`, `"hm"`, `"ahms"` 등 | `"ahm"` |
| `clock` | `clock` | 12 / 24 | LocaleInfo의 시계 |
| `timezone` | `timezone` | IANA ID 또는 `"local"`(시스템) | **LocaleInfo의 시간대**. 로케일도 지정하지 않으면 `"local"` (D5) |
| `calendar` | `calendar` | §3.4의 달력 이름 | LocaleInfo의 달력 |
| `meridiems` | `meridiems` | `"gregorian"`, `"chinese"`, `"ethiopic"` | LocaleInfo의 오전·오후 표기 방식 |
| `useNative` | `use_native` | `ILIBX_TRUE / ILIBX_FALSE` | 로케일 숫자 설정 |
| `template` | `template_str` | 패턴 문자열 | 로케일 패턴 |

C 필드에서 0(`ILIBX_*_DEFAULT`)과 `NULL`은 "지정하지 않음"이다. `template`은 C++ 예약어라 C++ 앱에서 헤더를 쓸 수 있도록 `template_str`로 한다.

### 4.3 DateFmt 포맷과 조회 (FR4-1, FR4-4)

| flutter_ilib | C 함수 (가칭) | 결과 |
|---|---|---|
| `format(ILibDateOptions(unixtime: …))` | `ilibx_datefmt_format(f, ms, …)` | 문자열 |
| `format(ILibDateOptions(year: …, month: …))` | `ilibx_datefmt_format_date(f, &date, …)` | 문자열 (D6) |
| `getCalendar()` | `ilibx_datefmt_get_calendar` | 문자열 (달력 이름. flutter_ilib은 `ILibCalendar` 객체) |
| `getClock()` | `ilibx_datefmt_get_clock` | 정수 12 / 24 |
| `getTemplate()` | `ilibx_datefmt_get_template` | 문자열 |
| `getDateComponentOrder()` | `ilibx_datefmt_get_date_component_order` | 문자열 (`"dmy"`, `"mdy"`, `"ymd"`) |
| `getMeridiemsRange()` | `ilibx_datefmt_meridiems_count` / `ilibx_datefmt_meridiems_get_name` / `_get_start` / `_get_end` | 목록: 이름, 시작, 끝. 시작·끝은 flutter_ilib과 같은 `"HH:MM"` 문자열 |

## 5. C ABI 함수 형태 (안)

### 5.1 이름 규칙

| 대상 | 규칙 | 예 |
|---|---|---|
| 함수 | `ilibx_<object>_<action>` | `ilibx_datefmt_new`, `ilibx_localeinfo_get_clock` |
| 불투명 타입 | `ilibx_<object>` | `ilibx_datefmt`, `ilibx_localeinfo` |
| 입력 구조체 | `ilibx_<object>_opts`, `ilibx_date` + `_INIT` 매크로 | `ilibx_datefmt_opts` |
| 상수·오류 코드 | `ILIBX_` 대문자 | `ILIBX_OK`, `ILIBX_ERR_UNSUPPORTED` |

### 5.2 공통 함수 형태

```c
int  ilibx_datefmt_new   (const char *locale, const ilibx_datefmt_opts *opts, ilibx_datefmt **out);
int  ilibx_localeinfo_new(const char *locale, ilibx_localeinfo **out);

int  ilibx_<obj>_get_<항목>(const ilibx_<obj> *obj, int32_t *out);                               /* 정수 */
int  ilibx_<obj>_get_<항목>(const ilibx_<obj> *obj, char *buf, size_t buf_len, size_t *out_len); /* 문자열 */

void ilibx_<obj>_free(ilibx_<obj> *obj);
```

- 반환값은 항상 `int` 오류 코드다(`free` 제외). 결과 값은 out 인자로 반환한다.
- 문자열 입력은 NUL로 끝나는 UTF-8 `const char *`다.
- `locale`이 `NULL`이면 시스템 로케일을 쓴다(D5).
- `opts`가 `NULL`이면 모든 옵션을 지정하지 않은 것으로 본다.
- `free(NULL)`은 아무것도 하지 않는다.

### 5.3 공통 함수

| 함수 | 내용 |
|---|---|
| `ilibx_version(buf, len, out_len)` | 라이브러리 버전 (FR13-1) |
| `ilibx_data_info(key, buf, len, out_len)` | `locale.bin` 헤더 정보: 데이터 원본 버전(예: flutter_ilib 커밋), CLDR 버전, 생성기 버전 (FR13-1, LLD §5.5) |
| `ilibx_strerror(code)` | 오류 코드의 영어 설명. 정적 문자열이라 해제하지 않음 |

## 6. 결정 항목

각 항목의 **추천**은 제안이며, 상태는 "검토 중"이다. D5만 HLD에 반영되어 정해졌다.

### D1. 객체 생명주기와 소유권

| 선택지 | 내용 |
|---|---|
| **A (추천)** | 불투명 포인터 + `new`/`free`. 앱이 소유하고 앱이 해제한다 |
| B | 핸들 정수(ID) + 라이브러리 내부 표 |

A는 C 관례(`fopen`/`fclose`, `sqlite3_open`/`sqlite3_close`, LVGL의 `lv_obj_create`/`lv_obj_delete`)와 같고 라이브러리가 핸들 표 같은 전역 상태를 갖지 않는다. B는 잘못된 핸들을 검사할 수 있지만 내부 표에 잠금이 필요하다.

### D2. 옵션 전달 방식

| 선택지 | 내용 | 장점 | 단점 |
|---|---|---|---|
| **A (추천)** | 옵션 구조체 + 첫 필드 `struct_size` + `_OPTS_INIT` 매크로 | 한 번에 생성, 타입 검사, 필드를 뒤에 추가해도 기존 바이너리가 동작 | 앱이 INIT 매크로로 초기화해야 함 |
| B | 생성 후 setter 함수 | ABI 확장이 가장 쉬움 | 함수 수 증가, 객체가 변경되어 D7(불변)과 충돌 |
| C | 키-값 문자열 (`"length=full;type=datetime"`) | flutter_ilib 옵션 이름을 그대로 씀 | 타입 검사 없음, 기기에서 문자열 파싱 |

A의 세부:

- 모든 필드는 0과 `NULL`이 "지정하지 않음"이 되도록 값을 정한다. 그래서 INIT 매크로는 `struct_size`만 채우고, `memset(0)` 후 `struct_size`를 넣어도 같다.
- 필드는 구조체 끝에만 추가한다. 라이브러리는 `struct_size`보다 뒤의 필드를 "지정하지 않음"으로 본다.
- 옵션 안의 문자열은 `new` 안에서 복사한다. 호출 뒤 앱은 그 문자열을 해제해도 된다(S3).

```c
enum { ILIBX_LENGTH_DEFAULT = 0, ILIBX_LENGTH_SHORT, ILIBX_LENGTH_MEDIUM, ILIBX_LENGTH_LONG, ILIBX_LENGTH_FULL };
enum { ILIBX_DATEFMT_TYPE_DEFAULT = 0, ILIBX_DATEFMT_DATE, ILIBX_DATEFMT_TIME, ILIBX_DATEFMT_DATETIME };
enum { ILIBX_BOOL_DEFAULT = 0, ILIBX_TRUE, ILIBX_FALSE };

typedef struct {
    uint32_t     struct_size;
    int32_t      length;        /* ILIBX_LENGTH_*        */
    int32_t      type;          /* ILIBX_DATEFMT_*       */
    const char  *date;          /* "dmy" 등              */
    const char  *time;          /* "ahm" 등              */
    const char  *timezone;      /* NULL = 로케일 기본 (로케일도 NULL이면 "local"), "local" = 시스템 */
    const char  *calendar;
    int32_t      clock;         /* 0 / 12 / 24           */
    int32_t      use_native;    /* ILIBX_BOOL_*          */
    const char  *template_str;
    const char  *meridiems;
} ilibx_datefmt_opts;

#define ILIBX_DATEFMT_OPTS_INIT { sizeof(ilibx_datefmt_opts) }
```

열거 상수는 enum으로 주고 필드는 `int32_t`로 둔다. C에서 enum 타입의 크기는 컴파일러가 정하므로, 필드를 enum 타입으로 두면 구조체 배치가 달라질 수 있다.

### D3. 결과 버퍼와 버퍼 부족 처리 (§6 #12)

| 선택지 | 호출 형태 | 내용 |
|---|---|---|
| **A (추천)** | `rc = f(..., buf, sizeof buf, &out_len)` | 오류 코드 + 필요한 길이(out 인자). 부족하면 `ILIBX_ERR_BUFFER_TOO_SMALL` |
| B | `n = f(..., buf, sizeof buf)` | `snprintf`식. 음수는 오류, `n >= sizeof buf`이면 부족, 그 외에는 길이 |
| C | `rc = f(..., buf, &size)` | libuv(`uv_os_getenv`)식. `size`는 입력 시 버퍼 크기, 출력 시 필요한 크기 |
| D | `rc = f(..., &str)` + `ilibx_string_free(str)` | 라이브러리가 할당 |

- A: 모든 함수가 "반환값은 오류 코드, 결과는 out 인자"라는 한 규칙을 따른다. 정수 getter(`get_clock(li, &clock)`)와 형태가 같다.
- B: C 개발자에게 가장 익숙하고 인자가 하나 적다. 반환값 하나에 길이와 오류를 섞어 정수 getter와 형태가 다르다.
- C: 실제 사용 사례가 있는 방식이고 인자가 하나 적다. 앱이 매번 크기 변수를 따로 만들어야 해서 `sizeof buf`를 바로 넣을 수 없다.
- D: 해제 함수가 하나 더 생기고 해제를 잊기 쉬워 FR14-2(호출자 버퍼)와 맞지 않는다.

A의 세부:

- 성공하면 `buf`에 NUL로 끝나는 UTF-8을 쓰고, `*out_len`에 길이(NUL 제외)를 쓴다.
- 부족하면 `buf_len > 0`일 때 `buf[0] = '\0'`만 쓴다. 잘린 문자열이 그대로 화면에 출력되지 않게 한다. `*out_len`에는 필요한 길이를 쓴다.
- `buf == NULL && buf_len == 0`으로 필요한 길이만 조회할 수 있다. `out_len`은 `NULL`을 허용한다.
- 권장 버퍼 크기 상수(`ILIBX_DATEFMT_BUF_HINT`, `ILIBX_LOCALEINFO_BUF_HINT`)를 `ilibx.h`에 둔다(U6).

### D4. 오류 코드 (§6 #12)

| 선택지 | 내용 |
|---|---|
| **A (추천)** | `0`은 성공, 오류는 음수. 값은 한 번 정하면 바꾸지 않는다. `ilibx_strerror(code)` |
| B | A + 스레드별 마지막 오류 메시지 (`ilibx_last_error_message`) |

| 코드 | 값 | 뜻 | flutter_ilib 대응 |
|---|---|---|---|
| `ILIBX_OK` | 0 | 성공 | |
| `ILIBX_ERR_INVALID_ARG` | -1 | 허용하지 않는 인자에 준 `NULL`, 잘못된 UTF-8, 범위 밖 옵션, 알 수 없는 달력 이름 | `ArgumentError` |
| `ILIBX_ERR_INVALID_LOCALE` | -2 | 로케일 태그 문법 오류. flutter_ilib은 문자열 로케일에 예외를 내지 않으므로, 도입 여부는 P7에서 정한다 | (없음) |
| `ILIBX_ERR_UNSUPPORTED` | -3 | 구현하지 않은 달력(`han`) | `UnimplementedError` (FR5-3) |
| `ILIBX_ERR_BUFFER_TOO_SMALL` | -6 | 결과 버퍼 부족 | |
| `ILIBX_ERR_DATA` | -7 | `locale.bin`이 없거나 깨짐 (D8) | |
| `ILIBX_ERR_INTERNAL` | -99 | 내부 오류 (panic을 잡은 경우 포함) | |

-4와 -5는 비워 둔다(이전 초안의 통화·시간대 오류. 알 수 없는 시간대는 오류가 아니다, D12).

panic 처리: ilibx-ffi의 모든 공개 함수는 `catch_unwind`로 감싸고 `ILIBX_ERR_INTERNAL`을 반환한다. `panic = "unwind"` 빌드를 전제로 한다(P4).

**오류를 확인하지 않아도 안전한 규칙.** 앱이 반환값 확인을 생략해도 프로그램이 비정상 종료되지 않도록 다음을 보장한다.

1. `new`가 실패하면 `*out`에 항상 `NULL`을 쓴다.
2. 모든 함수는 객체 자리에 `NULL`을 받으면 `ILIBX_ERR_INVALID_ARG`를 반환하고 결과 자리는 건드리지 않는다. 문자열 결과는 `buf_len > 0`일 때 `buf[0] = '\0'`만 쓴다.
3. `free(NULL)`은 아무것도 하지 않는다.

이 규칙에 따라 앱은 오류 확인 여부를 스스로 정할 수 있다. 오류는 여전히 반환값으로 알 수 있으므로 숨겨지지 않는다. 확인을 생략하는 방식은 S2, 확인하는 방식은 S1·S4에 있다.

`new`가 아예 실패하지 않게(데이터가 없어도 내장 기본값 객체를 반환하게) 하는 방식은 택하지 않는다. `locale.bin`이 없다는 사실이 앱에 드러나지 않고, 실패해야 하는 경우가 있는 DateFmt와 규칙이 달라지기 때문이다.

메모리 부족은 오류 코드로 알리지 않는다. Rust는 할당에 실패하면 오류를 반환하지 않고 프로세스를 종료한다.

### D5. 로케일 지정과 기본 로케일 (FR1-2, FR1-3)

flutter_ilib은 전역 "현재 로케일"을 두고, `ILibDateFmtOptions.locale`이나 `ILibLocaleInfo()`의 로케일을 생략하면 그 값을 쓴다.

| 선택지 | 내용 |
|---|---|
| A | `new`에 로케일을 항상 명시한다. `NULL`은 `ILIBX_ERR_INVALID_ARG` |
| **B (결정)** | `new`에 로케일을 주면 그 값을 쓰고, `NULL`이면 플랫폼 계층이 읽은 시스템 로케일을 쓴다. 전역 현재 로케일 설정 함수는 두지 않는다 |
| C | flutter_ilib처럼 전역 현재 로케일 설정 함수 (`ilibx_set_current_locale`). `new`에 로케일을 주면 그 값을, `NULL`이면 현재 로케일을 쓴다 |

B는 라이브러리가 전역 상태를 두지 않으면서, 로케일을 생략하면 OS의 로케일을 쓰는 iLib JS의 동작을 유지한다. 특정 로케일이 필요한 테스트는 로케일을 명시하며, 이때 결과는 iLib JS와 같으므로 BC02 검증에는 영향이 없다. A는 시스템 로케일을 쓰려는 앱마다 그 값을 직접 얻어야 한다. C는 호출 방식이 iLib·flutter_ilib과 같지만 전역 상태가 생기므로, 여러 스레드에서 현재 로케일을 바꾸고 읽을 때의 규칙이 필요하다.

iLib JS의 DateFmt는 로케일과 시간대를 모두 생략하면 로케일의 기본 시간대가 아니라 `local`을 쓴다. ilibx도 같게 한다(BC02). ilibx-core가 이 규칙을 적용하려면 로케일이 생략되었는지 알아야 하므로, ilibx-ffi는 `NULL` 대신 시스템 로케일을 넘길 때 로케일이 생략되었다는 사실도 함께 전달한다.

webOS에서 사용자의 로케일을 얻는 방법과 시스템 로케일을 읽지 못했을 때 쓸 로케일은 LLD §6 #23에서 정한다. Rust에서 로케일 생략을 나타내는 방식은 P15에서 정한다.

### D6. 포맷할 시각의 입력 형태

flutter_ilib `ILibDateOptions`는 시각을 두 방식으로 받는다.

- 구성 요소: `year`, `month`, `day`, `hour`, `minute`, `second`, `millisecond`, `calendar`(또는 `type`), `timezone`, `locale`, `dst`
- 절대 시각: `unixtime`(밀리초), `dateTime`, `julianday`, `rd`. 절대 시각이 있으면 구성 요소보다 우선한다

flutter_ilib 테스트는 대부분 구성 요소로 시각을 준다(`test/date`에서 `year:` 약 5,900회, `unixtime:` 11회). 따라서 epoch 밀리초만으로는 BC02 기대값을 검증할 수 없다.

| 선택지 | 내용 |
|---|---|
| A | epoch 밀리초 `int64_t`만 |
| **B (추천)** | epoch 밀리초 함수(`ilibx_datefmt_format`) + 구조체 함수(`ilibx_datefmt_format_date`) 둘 다 1차에 둔다 |
| C | 구조체 함수 하나만 |

B는 흔한 경우(현재 시각 표시)를 간결하게 작성할 수 있게 하고, 테스트와 달력 날짜 입력은 구조체로 처리한다.

```c
enum { ILIBX_DATE_COMPONENTS = 0, ILIBX_DATE_UNIXTIME, ILIBX_DATE_JULIANDAY, ILIBX_DATE_RD };

typedef struct {
    uint32_t     struct_size;
    int32_t      kind;          /* 시각을 정하는 기준 필드 */
    int32_t      year, month, day, hour, minute, second, millisecond;  /* kind = COMPONENTS */
    int64_t      unixtime;      /* kind = UNIXTIME, 밀리초 */
    double       julianday;     /* kind = JULIANDAY */
    double       rd;            /* kind = RD */
    const char  *calendar;      /* NULL = locale의 달력, 그것도 없으면 gregorian */
    const char  *timezone;
    const char  *locale;
    int32_t      dst;           /* ILIBX_BOOL_* (서머타임이 끝나는 겹치는 시간의 구분) */
} ilibx_date;

/* year/month/day가 0이면 잘못된 날짜가 되므로, INIT은 flutter_ilib 기본값(1년 1월 1일)을 채운다 */
#define ILIBX_DATE_INIT { sizeof(ilibx_date), ILIBX_DATE_COMPONENTS, 1, 1, 1 }

int ilibx_datefmt_format_date(const ilibx_datefmt *f, const ilibx_date *date,
                              char *buf, size_t buf_len, size_t *out_len);
```

flutter_ilib은 필드마다 `null`로 "지정하지 않음"을 표현하지만 C 구조체는 그럴 수 없어, `kind`로 사용할 필드를 명시한다. ilibx-rust는 `DateFields::ymd(2026, 11, 30)` 같은 생성자로 년·월·일을 반드시 받게 하고, 나머지는 `..` 문법으로 채운다.

```rust
let text = fmt.format_date(&DateFields { hour: 15, minute: 4, ..DateFields::ymd(2026, 11, 30) })?;
```

`week` 필드의 쓰임과, 구성 요소의 `timezone`이 없을 때의 해석 규칙은 확인이 더 필요하다(P5).

### D7. 스레드 안전성 (§6 #11)

| 선택지 | 내용 |
|---|---|
| **A (추천)** | 객체는 생성 후 변경되지 않는다. 같은 객체를 여러 스레드에서 동시에 조회·포맷해도 된다. 해제는 다른 호출과 동시에 하지 않는다. ilibx-rust 타입은 `Send + Sync` |
| B | 한 객체는 한 스레드에서만 쓴다. `Send`만 |

A를 지키려면 객체 안에 변경 가능한 캐시를 두지 않거나 잠금을 써야 한다. `locale.bin` 매핑은 `std::sync::OnceLock`(Rust 1.70 안정화, TC06 범위 안)으로 한 번만 한다.

### D8. 데이터 로딩과 데이터 경로 (FR1-1, §6 #6, #22)

| 선택지 | 내용 |
|---|---|
| **A (추천)** | 경로는 `/usr/share/ilibx/locale.bin` 고정. 처음 호출할 때 매핑하고, 실패하면 `ILIBX_ERR_DATA` |
| B | A + 환경 변수(예: `ILIBX_DATA_PATH`)로 경로 변경 (개발·테스트용) |
| C | A + `ilibx_init(path)` 명시 초기화 |

로딩 시점과 흐름은 §2.3에 있다. 개발 PC와 테스트에서는 경로를 바꿀 수단이 필요하다. C는 경로를 코드에서 정할 수 있지만 "준비 완료" 상태가 생기고, 호출을 빠뜨렸을 때의 동작을 정해야 한다(LLD §6 #22). 이 문서는 A에 B를 함께 검토할 것을 제안한다. 실패 후 재시도 여부는 LLD §6 #6에서 정한다.

### D9. 목록 반환 형태

오전·오후 구간(S6), 스크립트 목록(§4.1)처럼 여러 값을 반환하는 경우.

| 선택지 | 내용 |
|---|---|
| **A (추천)** | 개수 함수 + 인덱스 조회 함수 (`_count`, `_get(i, …)`) |
| B | 구분자로 이은 문자열 하나 |
| C | 목록 객체 (`_list_new` / `_list_get` / `_list_free`) |

A는 할당이 없고 D3의 버퍼 규칙을 그대로 쓴다. ilibx-rust는 이를 `Vec`으로 묶는다.

### D10. ABI 버전 관리

- soname은 `libilibx.so.1`. 기존 함수의 시그니처나 의미를 바꾸지 않고 새 함수를 추가한다.
- 입력 구조체는 D2의 `struct_size`로 확장한다.
- 열거 상수는 값을 고정하고 새 값만 추가한다. 알 수 없는 값은 `ILIBX_ERR_INVALID_ARG`.
- `ilibx.h`에 `ILIBX_VERSION_MAJOR/MINOR/PATCH`를 두고 `ilibx_version()`과 비교할 수 있게 한다.
- 버전 스크립트로 `ilibx_*` 심볼만 내보낸다. 접두어 충돌은 HLD §7 #20에서 확인한다.

### D11. ilibx-rust 형태

| 항목 | 제안 |
|---|---|
| 링크 | `unsafe extern "C"` 선언 + `#[link(name = "ilibx")]` 동적 링크. ilibx-core, ilibx-ffi, 플랫폼 패키지를 Cargo 의존성으로 두지 않음(TC04) |
| 선언 | 직접 작성한다 / `bindgen` 결과를 저장소에 넣는다 중 TBD. 빌드 시점에 bindgen을 실행하지 않음(TC08) (P6) |
| 타입 | `DateFmt`, `LocaleInfo`. `Drop`에서 `free` |
| 옵션 | `#[derive(Default)]`인 `DateFmtOpts`. 모든 필드가 `Option`이고 `None`은 C의 0·`NULL`로 바뀐다. 실제 기본값은 갖지 않는다 |
| 결과 | `Result<String, ilibx::Error>`. 스택 버퍼로 먼저 호출하고, 부족하면 필요한 크기로 다시 호출한다 |
| LocaleInfo 값 | 시계는 `Clock` 열거형, †표 getter는 `Option<String>`. 객체가 유효하면 실패하지 않는 정수 조회는 `Result` 없이 반환한다 |
| 오류 | `ilibx::Error` 열거형, 오류 코드와 1:1. `std::error::Error` 구현 |
| 스레드 | D7이 A이면 `unsafe impl Send + Sync` |

```rust
#[derive(Clone, Debug, Default)]
pub struct DateFmtOpts<'a> {
    pub length: Option<Length>,
    pub kind: Option<DateFmtType>,
    pub date: Option<&'a str>,
    pub time: Option<&'a str>,
    pub timezone: Option<&'a str>,     // None = 로케일 기본 (로케일도 생략하면 "local"), Some("local") = 시스템
    pub calendar: Option<&'a str>,
    pub clock: Option<Clock>,
    pub use_native: Option<bool>,
    pub template: Option<&'a str>,
    pub meridiems: Option<&'a str>,
}
```

### D12. 문법은 맞지만 데이터가 없는 입력

flutter_ilib 2.0.0의 동작:

| 입력 | flutter_ilib |
|---|---|
| 알 수 없는 시간대 ID | 오류 없이 `Etc/UTC`로 대체 (`ILibTimeZone`) |
| `localeinfo` 데이터가 없는 로케일 | 오류 없이 내장 기본값 사용 (`ILibLocaleInfo`) |
| 데이터가 없는 로케일의 DateFmt | 예외 없음. 포맷 데이터를 빈 값으로 두고 진행 (실제 출력은 확인 필요, P7) |

| 선택지 | 내용 |
|---|---|
| **A (추천)** | flutter_ilib과 같게 동작한다. 대체가 일어나도 `ILIBX_OK`와 같은 결과를 낸다. flutter_ilib이 예외를 내는 경우만 오류 코드 |
| B | 데이터가 없으면 항상 오류 코드 |

B가 앱 입장에서는 더 명확하지만 BC02(결과 일치)와 어긋난다. A를 따르면 앱이 대체되었는지 알 수 없으므로(U5), 필요해지면 대체 여부를 알려 주는 조회 함수를 새로 추가한다.

### D13. LocaleInfo 조회 방식

| 선택지 | 내용 | 장점 | 단점 |
|---|---|---|---|
| **A (추천)** | 항목별 함수 (`ilibx_localeinfo_get_clock` 등) | 타입이 분명, flutter_ilib getter와 1:1 | 항목 수만큼 함수가 필요 (§4.1 기준 약 35개) |
| B | 구조체 하나에 모든 값을 채움 (`ilibx_localeinfo_get(locale, &info)`) | 함수 하나, 객체 생명주기 관리 없음 | 항목을 더하면 구조체가 커짐, 문자열 값의 버퍼 처리가 어려움 |
| C | 키로 조회 (`ilibx_localeinfo_get_str(li, "decimal", …)`) | 함수 수 최소 | 타입 검사 없음, 키 이름도 ABI가 됨 |

A를 따르면 LocaleInfo도 DateFmt와 같은 `new`/`free` 틀을 쓴다. 정수 항목은 `int` 오류 코드 + `int32_t *out`이며, 객체가 유효하면 실패하지 않는다.

## 7. flutter_ilib API 대응표

flutter_ilib 2.0.0(`de16084`) 기준. BC02의 보조 검증으로 flutter_ilib 테스트를 쓸 때, 그 입력·옵션을 이 표대로 ilibx 호출로 옮긴다. BC02의 기준인 iLib JS 테스트와의 대응은 P14에서 정한다.

| flutter_ilib | C ABI (가칭) | ilibx-rust (가칭) |
|---|---|---|
| `ILibLocaleInfo(locale)` | `ilibx_localeinfo_new(locale, &out)` | `LocaleInfo::new(locale)` |
| `ILibLocaleInfo.get<item>()` | `ilibx_localeinfo_get_<item>` (§4.1) | `LocaleInfo::<item>()` |
| `ILibDateFmt(ILibDateFmtOptions(locale: …, …))` | `ilibx_datefmt_new(locale, &opts, &out)` | `DateFmt::new(locale, DateFmtOpts)` |
| `ILibDateFmtOptions`의 필드 | `ilibx_datefmt_opts`의 필드 (§4.2) | `DateFmtOpts`의 필드 |
| `ILibDateFmt.format(ILibDateOptions(unixtime: ms))` | `ilibx_datefmt_format(f, ms, …)` | `DateFmt::format(ms)` |
| `ILibDateFmt.format(ILibDateOptions(year: …, …))` | `ilibx_datefmt_format_date(f, &date, …)` | `DateFmt::format_date(&DateFields)` |
| `ILibDateFmt.getCalendar / getClock / getTemplate / getDateComponentOrder / getMeridiemsRange` | `ilibx_datefmt_get_*`, `ilibx_datefmt_meridiems_*` (§4.3) | `DateFmt::<item>()` |
| `MeridiemsInfo(name, start, end)` | `ilibx_datefmt_meridiems_get_name` / `_get_start` / `_get_end` | `Meridiem { name, start, end }` |
| `ArgumentError` / `UnimplementedError` | `ILIBX_ERR_INVALID_ARG` / `ILIBX_ERR_UNSUPPORTED` | `Error::InvalidArg` / `Error::Unsupported` |

## 8. 이 문서의 미결 사항

| # | 내용 | 관련 |
|---|---|---|
| P1 | D5를 뺀 D1~D13 각 추천안 채택 여부 | LLD §6 #11, #12, #22 |
| P2 | ~~flutter_ilib 이름·필드·기본값 확인~~ 완료 (2026-11-30, `de16084`) | BC02 |
| P3 | 월 이름·요일 이름 목록 조회를 ilibx에만 따로 둘지 (flutter_ilib에 없음, S6) | FR4-4, BC02 |
| P4 | `panic = "unwind"` / `"abort"` (D4) | QA04, QA05 |
| P5 | `ILibDateOptions`의 `week` 필드 쓰임, 구성 요소 입력에서 `timezone`이 없을 때의 해석 (D6) | BC02 |
| P6 | ilibx-rust extern 선언의 작성 방식 (직접 작성 / bindgen 결과를 저장소에 포함) (D11) | TC08 |
| P7 | 잘못된 로케일 문자열과 데이터가 없는 로케일에 대한 flutter_ilib DateFmt의 실제 출력 확인, `ILIBX_ERR_INVALID_LOCALE` 도입 여부 (D4, D12) | BC02 |
| P8 | 데이터 경로를 바꾸는 개발·테스트용 수단 (D8) | LLD §6 #6 |
| P9 | ~~오전·오후 구간의 시작·끝 형식~~ flutter_ilib과 같은 `"HH:MM"` 문자열로 정함 (2026-11-30, §2.1 "결과와 형태") | FR4-4 |
| P10 | 공개 헤더(`ilibx.h`)와 상수 정의의 원본 위치 (ilibx-ffi에서 생성 / 직접 작성). 구현을 시작할 때 정함 | D10, TC04 |
| P11 | §2.1의 † 원칙(결과와 형태)과 FR14-1 문구 수정을 HLD에 반영. 호환성은 HLD §5.4에 이미 있음 | HLD §3.2, §5.4 |
| P12 | 실행 중 `locale.bin` 갱신: 설치할 때의 rename 방식 교체를 배포 규칙으로 LLD 미결 사항에 추가 (§2.3) | LLD §5.3, §6 #6, HLD TC03 |
| P13 | 로케일 체인 병합 방식: [로케일 데이터 조회 제안서](locale_data_lookup_proposal.md)에서 검토 (API 형태에는 영향 없음) | HLD FR1-4, LLD §5.2.5 |
| P14 | 이 문서의 비교(§2.4, §3, §4, §7)는 flutter_ilib 2.0.0을 기준으로 적었다. BC02의 기준이 iLib JS로 바뀌었으므로, 같은 내용을 iLib JS와 다시 대조하고 iLib JS 테스트의 입력·옵션을 ilibx 호출로 옮기는 대응표를 정한다 | BC02, HLD §7 #1 |
| P15 | ilibx-rust에서 로케일 생략을 나타내는 방식 (`Option` 인자 / 별도 생성 함수 등) (D5) | FR1-3, FR15-1 |
