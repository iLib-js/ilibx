# (HLD) ilibx

> **영어판**: [en/HLD_ilibx.md](../en/HLD_ilibx.md). 이 한국어판이 작성 원본이며, 영어판은 이 문서를 번역해 만든다. 내용을 고칠 때는 이 문서를 먼저 고친다.

| 날짜 | 변경 내용 |
|---|---|
| 2026-12-02 | 초안 |
| 2026-12-03 | 장기 목표 추가, 대상을 webOS Native 앱에서 Native 앱으로 일반화(초기 대상은 webOS Linux). 품질 속성에 분류를 두고 QA06~QA11 추가, FR16-1에 오버레이 추가. "ICU 의존 0" 표현을 "ICU 비의존"으로 정리 |

> **이 문서에 대해**: ilibx의 상위 설계(HLD)다. 무엇을, 왜 이 구성으로 만드는지와 구성 요소 사이의 경계를 정한다. 구성 요소 내부, 시퀀스, C 함수 목록, 데이터 형식 같은 세부는 [LLD](LLD_ilibx.md)에서 다룬다. 두 문서가 어긋나면 이 문서를 먼저 고치고 LLD를 맞춘다.
>
> **로케일 데이터 처리 방식은 미정이다(TBD, [§7 #17](#open-issues))**. 원본을 flutter_ilib 형태(로케일별 파일 하나에 모든 데이터 종류)로 쓸지, iLib JS 형태(로케일 디렉터리 아래 데이터 종류별 파일)로 쓸지 검토와 추가 조사가 필요하다. 이 문서의 구성은 어느 형태든 같으며, 형태에 따라 달라지는 부분은 따로 표시했다.

<a id="document-descriptions"></a>
## 1. 문서 설명 (Document Descriptions)

### 1.1 문서의 목적

ilibx는 Native 앱(Rust, C/LVGL 등)용 i18n 라이브러리다. iLib 계열 라이브러리(iLib JS, flutter_ilib)가 제공하는 날짜·숫자·시간대 등의 로케일별 결과를 Native 앱에서도 같은 사양으로 얻게 한다. flutter_ilib v2.0(순수 Dart)의 로직을 Rust로 옮기고, 공용 라이브러리 하나와 데이터 파일 하나를 모든 앱이 공유한다. 기본 로케일 데이터 위에 플랫폼이나 제품에 맞춘 커스텀 데이터를 빌드 때 합칠 수 있는 구조로 한다.

장기 목표는 모든 언어와 플랫폼에서 iLib을 대신하는 차세대 iLib이다. 이 문서가 다루는 초기 버전의 범위는 Native 앱이며, 그 밖의 언어·플랫폼(JS/TS, 브라우저 등)은 범위 밖이다. 다만 코어, C ABI, `locale.bin` 형식에는 특정 플랫폼(webOS 등)에 묶인 가정을 넣지 않아, 범위를 넓힐 때 구조를 바꾸지 않게 한다.

이 문서는 ilibx의 목표, 아키텍처 동인(제약·기능 요구사항·품질 속성), 시스템 경계, 구성 요소와 그 관계, 주요 설계 결정과 근거를 정리한다. LLD와 리뷰 제안서는 이 문서에서 정한 범위 안에서 세부를 정한다.

### 1.2 문서의 범위

대상: ilibx 초기 버전(v0.1.0 예정).

**포함**

- 목표 조건과 그로부터 나온 구성
- 아키텍처 동인: 비즈니스·기술 제약(BC, TC), 기능 요구사항(FR), 품질 속성(QA)
- 시스템 컨텍스트: 빌드 시점과 기기 런타임의 경계, 외부 엔티티
- 구성 요소(패키지·도구·산출물)의 책임, 의존 규칙, 호출 흐름, 배치
- 외부 인터페이스(C ABI)의 원칙
- 주요 설계 결정과 검토한 대안

**제외 (LLD에서 다룸)**: 구성 요소 내부의 세부. 범위는 [LLD §1.2](LLD_ilibx.md#document-descriptions)에 있다.

**제외 (이 프로젝트 밖)**

- iLib JS와 flutter_ilib의 내부 구현 (결과 일치의 기준으로만 참조)
- CLDR과 ilib-assemble의 내부 동작
- ilibx를 쓰는 개별 앱, LVGL 자체, 각 플랫폼(webOS 등)과 그 빌드 시스템(Yocto 등)
- 장기 목표(§1.1)에 속하는 Native 밖의 언어·플랫폼 지원
- 번역 문자열(ResBundle) 처리. webOS에서는 libwebosi18n이 맡는다

### 1.3 문서의 구성

| 장 | 제목 | 내용 |
|---|---|---|
| 1 | 문서 설명 | 목적, 범위, 구성, 용어 |
| 2 | 프로젝트 개요 | 목표 조건과 구성 |
| 3 | 아키텍처 동인 | 제약 사항, 기능 요구사항, 품질 속성 |
| 4 | 시스템 컨텍스트 | 시스템 경계와 외부 엔티티 |
| 5 | 아키텍처 개요 | 구성 요소(정적), 실행 흐름(동적), 배치(물리), 외부 인터페이스 원칙 |
| 6 | 주요 설계 결정 | 결정, 근거, 검토한 대안 |
| 7 | 미결 사항 | 상위 수준에서 정하지 않은 항목 |
| 8 | 참고 자료 | 참고 문서 |

§1~§4는 [LLD_flutter_ilib](https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md)의 같은 장과 형식·ID를 맞춘다. flutter_ilib은 HLD를 따로 두지 않고 LLD 한 문서에 이 내용을 담지만, ilibx는 상위 설계와 세부 설계를 나눈다.

### 1.4 용어와 정의

`locale.bin` 내부 구조에 관한 용어(문서, 로케일 체인, 값 참조, 제외 목록)는 [LLD §1.4](LLD_ilibx.md#document-descriptions)에 있다.

| 용어 | 설명 |
|---|---|
| iLib | webOS의 JS i18n 라이브러리. CLDR 데이터를 가공한 로케일 데이터와 포맷 로직을 가진다 |
| flutter_ilib | iLib을 Dart로 옮긴 Flutter용 i18n 패키지. ilibx의 결과 일치 기준 |
| CLDR | Unicode Common Locale Data Repository. iLib 로케일 데이터의 원천 |
| BCP-47 | 로케일 태그 표준 (예: `ko-KR`, `zh-Hant-TW`) |
| C ABI | C 언어 방식의 함수 호출 규약. 거의 모든 언어가 이 방식으로 다른 라이브러리를 부를 수 있어 공용 라이브러리의 입구로 쓴다 |
| crate / Cargo 패키지 | Rust 빌드 도구(Cargo)가 한 번에 빌드하는 코드 묶음 |
| cdylib | C ABI로 공개되는 Rust 공유 라이브러리 형태. `libilibx.so`가 이 형태다 |
| soname | 공유 라이브러리의 ABI 버전이 붙은 이름 (`libilibx.so.1`) |
| `no_std` | Rust 표준 라이브러리 중 OS가 필요한 부분(파일, 시간, 스레드 등)을 쓰지 않는다는 선언 |
| alloc | `no_std`에서도 쓸 수 있는 힙 할당 기능(`String`, `Vec` 등) |
| mmap | 파일을 메모리 주소 공간에 매핑하는 OS 기능. 같은 파일을 매핑한 프로세스끼리 물리 페이지를 공유한다 |
| `locale.bin` | 로케일 JSON을 빌드 때 변환한 바이너리 데이터 파일. 기기에 한 벌 |
| PSS | Proportional Set Size. 공유 메모리를 공유 프로세스 수로 나눠 계산한 메모리 사용량 |

<a id="project-overview"></a>
## 2. 프로젝트 개요 (Project Overview)

### 2.1 목표 조건

ilibx는 다음 여섯 조건을 모두 만족하는 Native i18n 라이브러리를 목표로 한다. 기본 전제는 기존 webOS의 iLib, flutter_ilib과 같은 로케일·같은 입력에 같은 결과를 내는 것이다(BC02).

1. 확장성: Rust, LVGL 등 새 Native 플랫폼에 쉽게 대응. OS 없는 MCU 가능성도 고려
2. 커스텀 데이터: 기본 로케일 데이터 위에 플랫폼이나 제품에 맞춘 커스텀 데이터를 빌드 때 합칠 수 있음. 앱마다 런타임에 덮어쓸 필요는 없음
3. 공유: 기기에 라이브러리와 데이터를 한 벌만 두고 모든 앱이 공유
4. 메모리: 사용량이 적고 관리가 안전함
5. ICU 비의존: ICU4C, ICU4X 계열 crate, ICU 바인딩을 모두 쓰지 않음
6. 단일 버전: 모든 앱이 같은 버전의 라이브러리와 데이터를 씀

### 2.2 구성

이 조건에서 나온 구성은 **공용 `.so` 하나 + C ABI + 공용 데이터 파일 한 벌 + 빌드 때 커스텀을 합친 데이터**이고, 구현 언어는 Rust다(11-19 결정). 구성은 언어보다 먼저 정해지며, 조건별 근거는 [§6 AD01](#design-decisions), 언어 선택 근거는 AD02에 있다.

<a id="architectural-drivers"></a>
## 3. 아키텍처 동인 (Architectural Drivers)

### 3.1 제약 사항

#### 3.1.1 비즈니스 제약

**[표 3-1]** 비즈니스 제약

| ID | 제약 | 설명 |
|---|---|---|
| BC01 | 오픈소스 라이선스 (Apache-2.0) | 저장소는 Apache License 2.0으로 배포한다. 기여와 재배포는 라이선스를 따른다 |
| BC02 | iLib·flutter_ilib과 결과 일치 | 같은 로케일·같은 입력에 iLib·flutter_ilib과 같은 결과를 낸다. 정확도보다 일치가 우선이다(예: 과거 날짜 서머타임도 iLib과 같게). 판단 기준은 flutter_ilib 테스트 기대값(21,527건). 기대값은 데이터 원본 형태(§7 #17)에 따라 바꾸지 않으며, 어느 형태를 고르든 이 기대값을 통과해야 한다. 기대값은 iLib JS 수정을 반영할 때만 flutter_ilib과 함께 갱신한다(BC04) |
| BC03 | 지원 로케일 | flutter_ilib과 같은 로케일을 지원한다. 로케일 목록 확정 TBD (flutter_ilib 형태 기준 데이터 파일 252개) |
| BC04 | 업스트림 버전 정렬 | 현재 기준 버전은 flutter_ilib v2.0(iLib JS v15.0.0, CLDR 48.2 기준)이며, 로직은 여기서 옮긴다. 데이터 원본(flutter_ilib `assets/locale/` / iLib JS `js/data/locale/`)은 TBD(§7 #17). 기준 버전은 고정이 아니다. 원본은 iLib JS이므로, iLib JS의 로직이나 데이터가 수정되면 그 수정을 기준으로 ilibx를 갱신한다. 이때 flutter_ilib도 함께 갱신해 두 라이브러리 사이에 빠지는 변경이 없게 하고 결과 일치(BC02)를 유지한다. 로직과 데이터는 함께 갱신한다 |

\*BC: Business Constraint

#### 3.1.2 기술 제약

각 제약을 코드와 CI에서 어떻게 지키고 검사하는지는 [LLD §4](LLD_ilibx.md#implementation-rules)에 있다.

**[표 3-2]** 기술 제약

| ID | 제약 | 설명 |
|---|---|---|
| TC01 | Rust 구현, ICU 비의존 | 주 언어는 Rust. ICU4C, ICU4X 계열 crate(zerovec, yoke 등 범용 유틸리티 포함), ICU 바인딩을 빌드·링크·데이터 어디에도 쓰지 않는다 |
| TC02 | C ABI로 공개 | 공개 인터페이스는 C ABI 하나다. Rust 앱도 ilibx-rust를 거쳐 C ABI를 부른다 |
| TC03 | 공유 라이브러리 + 공용 데이터 한 벌 | 공유 라이브러리(`libilibx.so`, cdylib)와 `locale.bin`을 기기에 한 벌씩 둔다. 둘은 같은 릴리스·같은 패키지로 배포한다. `locale.bin`의 위치는 Linux에서 `/usr/share/ilibx/locale.bin`이며, 다른 OS의 위치는 ilibx-ffi가 OS별로 정한다 |
| TC04 | 단일 버전 | 앱이 코어 로직을 정적으로 포함하지 않는다. ilibx-rust는 ilibx-core·ilibx-ffi를 Cargo 의존성으로 두지 않고, C 함수 선언만 가진 채 실행 때 `libilibx.so`에 동적 링크해 쓴다 |
| TC05 | 코어는 `no_std` + alloc | ilibx-core는 OS 기능을 쓰지 않는다. 데이터는 `&[u8]`로만 받고, 파일·mmap·시간 조회는 입구 패키지가 맡는다 |
| TC06 | 최소 Rust 버전 | 초기 대상 플랫폼(TC07)인 webOS의 Yocto rustc 버전에 맞춘다. 2026-11-27 기준 webOS의 rustc는 1.75로 보이지만(확인 필요) 2023년 12월 버전이라 업그레이드될 것으로 보고, 최소 지원 버전(`rust-version`)은 1.85, edition은 2024로 둔다(잠정). 1.85 이후에 안정화된 기능은 쓰지 않는다(LLD §4). 근거는 Collab 페이지 "Rust 최소 지원 버전 1.75 → 1.85 변경 근거"에 있다 |
| TC07 | 대상 플랫폼 | 초기 대상은 webOS Linux (armv7). 개발·테스트는 x86_64 Linux. 그 밖의 Native 플랫폼(다른 Linux 배포판, macOS, Windows 등)은 구조상 지원할 수 있게 두되 초기 범위 밖이다(§7 #21). MCU는 가능성만 고려 |
| TC08 | 최소 의존 | 외부 crate는 최소로 둔다(libm 등). 추가 시 `no_std`를 지원하는지, ICU에 의존하지 않는지를 먼저 확인하고 `Cargo.lock`을 고정한다 |
| TC09 | 기기에 JSON 파서 없음 | JSON은 빌드 머신의 생성기에서만 읽는다. 기기의 `.so`는 `locale.bin`만 읽는다 |

\*TC: Technical Constraint

### 3.2 기능 요구사항

flutter_ilib LLD의 FR ID(FR1~FR13)를 그대로 써서 두 라이브러리의 요구사항을 1:1로 맞춰 볼 수 있게 한다. ilibx에만 있는 요구사항은 FR14부터 둔다. Native API 범위는 아직 확정하지 않았으므로(§7 #1) 아래 표는 후보 목록이다. 요구사항별 LLD 절과 테스트 시나리오는 [LLD §3](LLD_ilibx.md#requirements-traceability)에 있다.

**[표 3-3]** 기능 요구사항

| 그룹 | ID | 기능 | 설명 |
|---|---|---|---|
| 데이터 로딩 | FR1-1 | 초기 데이터 로딩 | 첫 API 호출 때 `locale.bin`을 동기로 매핑한다. "준비 완료" 상태가 없다 (flutter_ilib은 비동기 로딩 후 알림) |
| | FR1-2 | 로케일 변경 | 라이브러리는 현재 로케일을 기억하지 않는다. 로케일이 바뀌면 앱(또는 플랫폼별 계층)이 포맷터를 새로 만든다 |
| | FR1-3 | 기본 로케일 | C ABI가 상태를 갖지 않으므로 기본 로케일 처리 방식 TBD (호출마다 명시 / 시스템 로케일 조회) |
| | FR1-4 | 로케일 데이터 조회 | 로케일 체인을 따라 구체적인 데이터부터 찾아 iLib·flutter_ilib의 병합과 같은 결과를 낸다. 세부 방식은 데이터 원본 형태에 따라 TBD (LLD §5.2.5, §7 #17) |
| | FR1-5 | 로케일 데이터 해제 | 해당 없음. 매핑은 프로세스가 끝날 때까지 유지하고 해제하지 않는다 |
| 로케일 | FR2-1 | BCP-47 파싱 | 로케일 태그를 파싱·정규화·검증한다 |
| | FR2-2 | 사용 가능한 로케일 | `locale.bin`에 있는 로케일 목록을 돌려준다 |
| 로케일 정보 | FR3-1 | 로케일 메타데이터 | 시계, 달력, 시간대, 통화, 구분 기호, 숫자 등 로케일 관례를 돌려준다 |
| 날짜 포맷 | FR4-1 | 날짜·시간 포맷 | 로케일 패턴과 옵션으로 시각을 문자열로 바꾼다 |
| | FR4-2 | 달력별 포맷 | 포맷 전에 포맷터의 달력으로 날짜를 바꾼다 (예: fa-IR 페르시아력) |
| | FR4-3 | 이름과 숫자 현지화 | 월·요일·연호·오전오후 이름과 현지 숫자를 쓴다 |
| | FR4-4 | 포맷 메타데이터 | 패턴, 시계, 달력, 구성 요소 순서 등을 돌려준다 |
| 달력 | FR5-1 | 달력 규칙 | flutter_ilib이 지원하는 달력의 월 수, 월 길이, 윤년 규칙 |
| | FR5-2 | 달력 간 변환 | 달력 간 날짜를 바꾼다 |
| | FR5-3 | 지원하지 않는 달력 | 오류 코드로 알린다 (flutter_ilib의 `UnimplementedError`·`ArgumentError`에 해당) |
| 시간대 | FR6-1 | 오프셋과 서머타임 | iLib zoneinfo 데이터로 오프셋, 서머타임, 표시 이름을 계산한다. ICU에 위임하지 않는다 |
| | FR6-2 | 시스템 시간대 | `local`은 OS의 시스템 시간대를 따른다. 입구 패키지(ilibx-ffi)가 OS별 방식으로 읽는다(Linux: libc, `/etc/localtime`) |
| | FR6-3 | 시간대 목록 | 시간대 ID 목록을 돌려준다(국가별 선택 가능) |
| 숫자 포맷 | FR7-1 | 숫자 포맷 | 구분 기호, 그룹, 숫자, 반올림 등 옵션으로 숫자를 포맷한다 |
| | FR7-2 | 백분율 포맷 | 로케일 백분율 패턴을 쓴다 |
| | FR7-3 | 통화 포맷 | 통화 기호·코드와 소수 자릿수를 쓴다. 통화 코드가 없거나 모르면 오류 |
| 통화 | FR8-1 | 통화 메타데이터 | 코드, 이름, 기호, 소수 자릿수 |
| 기간 포맷 | FR9-1 | 기간 포맷 (텍스트) | 로케일 복수형 규칙으로 기간을 포맷한다 |
| | FR9-2 | 기간 포맷 (시계) | 시:분:초 형식 |
| | FR9-3 | RTL 출력 | RTL 로케일에 U+200F를 붙인다 |
| 국가 | FR10-1 | 국가 조회 | 국가 코드 ↔ 현지화된 이름, 목록 |
| 스크립트 | FR11-1 | 스크립트 메타데이터 | ISO 15924 코드, 번호, 이름, 방향, IME 필요 여부, 대소문자 유무 |
| 대소문자 | FR12-1 | 대소문자 변환 | 언어별 예외(터키어 i, 독일어 ß, 그리스어 마지막 시그마)를 포함해 대소문자를 바꾼다. 처리 방식은 LLD §6 #8 |
| 버전 | FR13-1 | 버전 정보 | 라이브러리 버전과 데이터 버전(원본 정보)을 돌려준다 |
| C ABI | FR14-1 | 포맷터 수명 | 포맷터는 만들기·쓰기·해제 세 함수로 다룬다 |
| | FR14-2 | 결과 전달 | 결과는 호출한 쪽 버퍼에 UTF-8로 쓴다. 버퍼가 부족할 때의 동작 TBD |
| | FR14-3 | 오류 전달 | 오류는 숫자 코드로 알린다. panic은 C ABI 경계를 넘지 않는다 |
| Rust 앱 | FR15-1 | ilibx-rust | Rust 앱이 포인터·버퍼·해제를 다루지 않고 ilibx를 쓴다 |
| 데이터 도구 | FR16-1 | 데이터 생성 | 로케일 데이터 원본을 `locale.bin`으로 변환하고 데이터 종류별 크기를 보고한다. 제외 목록을 주면 해당 데이터는 뺀다. 오버레이(플랫폼·제품용 커스텀 데이터)를 주면 기본 데이터 위에 합친다(§2.1 조건 2). 오버레이 형식과 병합 규칙은 TBD |
| | FR16-2 | 데이터 덤프 | `locale.bin`의 헤더와 로케일별·경로별 값을 출력한다 (`ilibx-dump`) |

### 3.3 품질 속성

각 품질 속성의 목표값과, 목표값을 정하는 기준은 아직 정하지 않았다(TBD, §7 #15). 표의 "참고" 값은 비교용으로 적은 것이며 목표값이 아니다. 테스트 케이스와 벤치마크 절차는 [LLD §3.2](LLD_ilibx.md#requirements-traceability)에 있다.

품질 속성은 일곱 가치(Transparency, Consistency, Reliability, Portability, Performance, Flexibility, Compatibility)로 분류한다. §2.1의 목표 조건은 무엇을 만족해야 하는지를 정하고, 이 분류는 그 결과를 어떤 품질로 확인하는지를 묶는다. 두 틀은 서로 겹친다(예: 조건 1 확장성과 Portability, 조건 2 커스텀 데이터와 Flexibility, 조건 4 메모리와 Performance, 조건 6 단일 버전과 Consistency). 다음 가치는 이 표 밖에서도 다룬다.

- Transparency: 품질 속성을 두지 않는다. 버전 정보는 FR13-1에서, 문서 정책은 README와 기여 가이드에서 다룬다.
- Consistency: 결과 일치의 기준은 BC02다.
- Compatibility: 기존 iLib 옵션과의 호환(API 범위)은 §7 #1에서 정한다. 이 표에는 C ABI 호환성만 둔다.

**[표 3-4]** 품질 속성

| ID | 분류 | 속성 | 시나리오 | 난이도 | 중요도 |
|---|---|---|---|---|---|
| QA01 | Performance | 메모리 (공유 효과) | 같은 기능의 앱 1개·2개를 띄웠을 때 PSS 합계 증가가 JSON 방식보다 작다. 목표값 TBD | TBD | TBD |
| QA02 | Performance | 성능 (첫 호출) | 첫 API 호출(데이터 매핑 포함)까지 걸리는 시간. 목표값 TBD | TBD | TBD |
| QA03 | Performance | 성능 (날짜 포맷) | 재사용하는 포맷터의 `format()` 평균 시간. 목표값 TBD (참고: flutter_ilib v2.0 O26 309 µs/op, iLib JS(Node) 측정 예정) | TBD | TBD |
| QA04 | Performance | 크기 | `libilibx.so`와 `locale.bin` 크기. 목표값 TBD (실제 `locale.bin`을 만든 뒤 측정) | TBD | TBD |
| QA05 | Reliability | 안전성 | `unsafe`는 C ABI 경계와 mmap 로더에만 둔다. 잘못된 데이터·입력에서 panic 없이 오류 코드를 돌려준다 | TBD | TBD |
| QA06 | Reliability | 테스트 커버리지 | 패키지·파일별 테스트 커버리지가 목표값 이상이다. 목표값 TBD (참고: 리뷰 제안 80%) | TBD | TBD |
| QA07 | Portability | 스레드 안전성·재진입성 | `libilibx.so`의 C 함수는 다른 스레드에서 동시에 불러도 안전하며, 같은 입력에 같은 결과를 낸다. 숨은 전역 가변 상태를 두지 않는다. 예외는 한 번만 하는 데이터 매핑 초기화(FR1-1)와, 두기로 한다면 체인 전역 캐시(LLD §6 #13)이며, 둘 다 동기화하고 결과에 영향을 주지 않는다. 같은 핸들을 여러 스레드가 공유할 수 있는지는 LLD §6 #11에서 정한다. async-signal-safe는 보장하지 않는다 | TBD | TBD |
| QA08 | Consistency | 바인딩 간 결과 일치 | C에서 바로 부를 때와 ilibx-rust(나중에 다른 바인딩)를 거칠 때 같은 테스트 벡터(flutter_ilib 기대값)에 같은 결과를 낸다. 바인딩 계층(문자열·버퍼 변환)이 결과를 바꾸지 않는다 | TBD | TBD |
| QA09 | Portability | 이식성 | 새 Native OS를 지원할 때 ilibx-ffi의 OS별 부분(파일 매핑, 시스템 시간대, `locale.bin` 위치)만 바꾸고 ilibx-core와 C 함수는 바꾸지 않는다 | TBD | TBD |
| QA10 | Flexibility | 데이터 맞춤 | 코드를 바꾸지 않고 datagen 입력(제외 목록, 오버레이, FR16-1)만으로 줄인 `locale.bin`이나 커스텀 `locale.bin`을 만든다 | TBD | TBD |
| QA11 | Compatibility | C ABI 호환성 | 예전 `.so`로 빌드한 앱이 같은 soname의 새 `.so`에서 다시 빌드하지 않고 동작한다(§5.4) | TBD | TBD |

<a id="system-context"></a>
## 4. 시스템 컨텍스트 (System Context)

ilibx는 빌드 시점과 기기 런타임 두 영역에 걸쳐 있다. 빌드 시점에는 로케일 데이터 원본(형태 TBD, §7 #17)을 `locale.bin`으로 바꾸고, 기기에서는 여러 언어의 앱이 같은 `libilibx.so`를 C ABI로 부른다.

**[그림 4-1]** 시스템 컨텍스트 다이어그램

```mermaid
graph LR
    subgraph build["빌드 시점 (빌드 머신·CI)"]
        SRC["로케일 데이터 원본 (TBD)<br/>flutter_ilib 형태 / iLib JS 형태"]
        GEN["ilibx datagen"]
        SRC --> GEN
    end

    subgraph device["기기 (Native 플랫폼, 초기: webOS Linux)"]
        RUST["Rust 앱<br/>(ilibx-rust)"]
        CAPP["C / LVGL 앱<br/>(ilibx.h)"]
        FLUT["Flutter 앱<br/>(Dart FFI, 나중에)"]
        OTHER["Python·Node 등<br/>(나중에)"]
        SO["libilibx.so<br/>(ilibx)"]
        BIN[("/usr/share/ilibx/<br/>locale.bin")]
        LIBC["libc<br/>/etc/localtime"]

        RUST --> SO
        CAPP --> SO
        FLUT -.-> SO
        OTHER -.-> SO
        SO -->|mmap| BIN
        SO -->|시스템 시간대| LIBC
    end

    GEN -->|패키지로 설치| BIN
```

> **표기**: 실선은 초기 버전의 관계, 점선은 나중에 생길 수 있는 관계다. libc와 `/etc/localtime`은 Linux의 경우다.

**[표 4-1]** 엔티티

| 엔티티 | 책임 |
|---|---|
| ilibx (`libilibx.so`) | 이 문서의 대상. C ABI로 날짜·숫자·시간대 등 로케일별 포맷과 정보를 제공한다 |
| `locale.bin` | 빌드 때 만든 로케일 데이터. 읽기 전용, 기기에 한 벌 |
| 로케일 데이터 원본 | 로케일 JSON. flutter_ilib `assets/locale/`(로케일별 파일) 또는 iLib JS `js/data/locale/`(로케일 디렉터리 아래 데이터 종류별 파일) 중 TBD |
| datagen | JSON을 `locale.bin`으로 바꾸는 생성기. 빌드 머신에서만 실행 |
| Rust 앱 | ilibx-rust로 ilibx를 쓰는 Native 앱 |
| C / LVGL 앱 | `ilibx.h`를 보고 C 함수를 바로 부르는 앱 |
| Flutter 앱, 기타 언어 앱 | 나중에 언어별 호출 코드로 ilibx를 쓸 수 있는 앱 |
| libc | 시스템 시간대(`localtime_r`, `/etc/localtime`)를 제공 (Linux. 다른 OS는 그 OS의 시간대 API) |

**[표 4-2]** 관계

| 관계 | 책임 |
|---|---|
| 앱 → `libilibx.so` | C ABI 함수 호출. 같은 프로세스 안의 동적 링크이며 IPC가 없다 |
| `libilibx.so` → `locale.bin` | 읽기 전용 mmap. 여러 프로세스가 페이지 캐시를 공유한다 |
| `libilibx.so` → libc | 시스템 시간대 조회 |
| 데이터 원본 → datagen → `locale.bin` | 빌드 때 데이터 선택과 변환. 기기에서는 데이터만 따로 갱신하지 않는다 |

<a id="architecture-overview"></a>
## 5. 아키텍처 개요 (Architecture Overview)

### 5.1 구성 요소 (정적 관점)

ilibx는 한 저장소의 Cargo 패키지 세 개와, 빌드 머신에서 쓰는 도구 두 개(데이터 생성기 datagen, 데이터 덤프 도구 ilibx-dump)로 이루어진다. 세 패키지는 같은 버전 번호로 함께 릴리스한다. 패키지 내부 구조와 저장소 구조는 [LLD §5.1](LLD_ilibx.md#detailed-design)에서 다룬다.

**[그림 5-1]** 1차 분해

```mermaid
graph TD
    RAPP["Rust 앱"]
    CAPP["C / LVGL 앱"]
    RS["ilibx-rust<br/>Rust 앱용 호출 코드"]
    FFI["ilibx-ffi<br/>C ABI 레이어"]
    CORE["ilibx-core<br/>실제 동작 코드"]
    GEN["datagen<br/>locale.bin 생성기"]
    DUMP["ilibx-dump<br/>locale.bin 덤프 도구"]

    RAPP --> RS
    RS -->|C ABI| FFI
    CAPP -->|C ABI| FFI
    FFI --> CORE
    DUMP -.-> CORE
```

> **표기**: 점선은 도구가 코어를 직접 쓸 수 있다는 뜻이다(아래 의존 규칙). datagen이 코어를 쓸지는 생성기 구현 언어(LLD §6 #2)에 따라 정한다.

**[표 5-1]** 구성 요소 책임

| 요소 | 책임 | 산출물 / 들어가는 곳 |
|---|---|---|
| ilibx-core | 실제 동작 코드: 포맷, 달력, 시간대, 복수형, `locale.bin`에서 값 찾기. flutter_ilib Dart 코드를 옮긴 부분이 모두 여기 있다. OS 기능을 쓰지 않는다(TC05) | 따로 파일로 나오지 않음. ilibx-ffi와 함께 `libilibx.so` 안으로 들어감 |
| ilibx-ffi | C ABI 레이어. 모든 앱이 부르는 입구로, C 함수를 공개하고 받은 값을 코어 형태로 바꿔 넘긴다. `locale.bin` 열기(mmap)와 시스템 시간대 읽기도 맡는다. OS마다 다른 부분은 모두 여기에 둔다 | `libilibx.so` (cdylib, 기기에 한 벌) |
| ilibx-rust | Rust 앱이 C ABI를 직접 다루지 않고 ilibx를 쓰게 하는 호출 코드. 문자열 변환, 결과 버퍼, 해제를 대신 한다. 로직은 넣지 않는다 | Rust 앱 실행 파일 안에 들어감 (앱마다) |
| datagen | 데이터 생성기. 로케일 데이터 원본을 `locale.bin`으로 변환한다(FR16-1) | 빌드 머신에서만 실행 |
| ilibx-dump | 데이터 덤프 도구. `locale.bin`의 헤더와 로케일별·경로별 값을 출력해, 생성 결과와 조회 값을 원본 JSON과 비교할 때 쓴다(FR16-2) | 빌드 머신에서만 실행 |

**의존 규칙**

- ilibx-rust는 ilibx-core·ilibx-ffi를 Cargo 의존성으로 두지 않는다(TC04). ilibx 기능은 `libilibx.so`의 C 함수를 동적 링크로 호출해 쓴다. Cargo 의존성으로 두면 코어 로직이 앱 안에 정적으로 복사되어 공유와 단일 버전이 깨진다.
- ilibx-rust에 로직을 넣지 않는다. 기본값 결정, 로케일 해석 같은 판단이 앱마다 복사되면 앱을 빌드한 시점에 따라 결과가 달라질 수 있다.
- ilibx-core는 OS 기능을 쓰지 않고 데이터를 `&[u8]`로만 받는다(TC05). 파일·mmap·시간 조회는 입구 패키지(ilibx-ffi, 나중에 MCU용 입구)가 맡는다.
- 같은 저장소에서 같은 버전으로 빌드하는 테스트와 도구는 ilibx-core를 직접 써도 된다. 기기에 설치되는 앱이 아니기 때문이다.

**확장**: C ABI 입구 하나에 언어별 호출 코드를 얹는 구조라, 대상이 늘어도 ilibx-core·ilibx-ffi는 그대로 둔다.

| 대상 | 새로 만드는 것 |
|---|---|
| C / LVGL 앱 | 없음. `ilibx.h`로 바로 호출 |
| Rust 앱 | ilibx-rust |
| Flutter 앱 (나중에) | Dart 쪽 호출 코드 (Dart FFI) |
| Python, Node 등 | 그 언어용 호출 모듈 |
| 다른 Native OS (macOS, Windows 등, 나중에) | ilibx-ffi의 OS별 부분(파일 매핑, 시스템 시간대, `locale.bin` 위치). C 함수와 코어는 그대로 |
| MCU (가능성) | MCU용 입구 패키지(같은 C 함수 이름, 정적 라이브러리)와 제품에 맞게 줄인 `locale.bin` |

### 5.2 실행 흐름 (동적 관점)

**[그림 5-2]** 호출 흐름

```mermaid
graph LR
    RAPP["Rust 앱"] --> RS["ilibx-rust"]
    RS -->|C ABI| FFI["ilibx-ffi"]
    CAPP["C / LVGL 앱"] -->|C ABI| FFI
    FFI --> CORE["ilibx-core"]
    FFI -->|mmap| BIN[("locale.bin")]
```

**[표 5-2]** 연결 책임

| 연결 | 책임 |
|---|---|
| Rust 앱 → ilibx-rust → ilibx-ffi | Rust 앱은 ilibx-rust를 거쳐 C ABI를 부른다. ilibx-rust는 앱 실행 파일 안의 코드라, 실행 중에는 앱이 `.so`의 함수를 바로 부르는 것과 같다 |
| C / LVGL 앱 → ilibx-ffi | C 앱은 C ABI를 바로 부른다. 어느 앱이든 같은 `.so` 안의 같은 코드가 돌므로 결과가 같다 |
| ilibx-ffi → ilibx-core | C ABI로 받은 요청을 코어 로직으로 넘기고, 매핑한 `locale.bin`을 `&[u8]`로 건넨다 |

초기화·포맷·데이터 조회의 시퀀스, 오류 처리, 스레드 안전성은 [LLD §5.2](LLD_ilibx.md#detailed-design)에서 다룬다.

### 5.3 배치 (물리 관점)

**[표 5-3]** 배치

| 위치 | 놓이는 것 |
|---|---|
| 기기 | `libilibx.so.1`(공유 라이브러리, C ABI)과 `locale.bin`(로케일 데이터, Linux: `/usr/share/ilibx/locale.bin`) 한 벌씩. 둘은 같은 릴리스·같은 패키지로 배포한다(TC03) |
| 앱 실행 파일 | Rust 앱이면 ilibx-rust 호출 코드. 코어 로직과 데이터는 들어가지 않는다(TC04) |
| 빌드 머신·CI | datagen, ilibx-dump, 로케일 데이터 원본, flutter_ilib 테스트 기대값 |

공유가 실제로 되는지는 PoC로 확인한다(§7 #19). 확인 방법과 설치 경로, 패키지 분할, Yocto 레시피 등 세부는 [LLD §5.3](LLD_ilibx.md#detailed-design)에서 다룬다.

### 5.4 외부 인터페이스 원칙

ilibx의 계약은 두 가지다.

| 인터페이스 | 사이 | 원칙 | 세부 |
|---|---|---|---|
| C ABI (`ilibx.h`) | 앱 ↔ `libilibx.so` | FR14-1~3과 TC02를 따른다. 그 밖에 콜백은 두지 않고, C 함수 이름은 `ilibx_` 접두어를 쓴다 | LLD §5.4 |
| `locale.bin` | datagen ↔ `libilibx.so` | 같은 릴리스의 datagen과 `.so`만 서로 맞으면 된다. 기기에서 데이터만 따로 갱신하지 않는다 | LLD §5.5 |

**호환성**: 예전에 빌드한 앱도 새 `.so`를 부를 수 있어야 한다. C 함수 추가는 괜찮고, 기존 함수를 바꾸거나 지울 때는 soname의 메이저 버전을 올린다(`libilibx.so.1` → `libilibx.so.2`).

<a id="design-decisions"></a>
## 6. 주요 설계 결정 (Design Decisions)

기존 설계 검토(11-11 구성 방향, 11-13~11-19 초기 설계)에서 정한 결정과 근거를 정리한다.

**[표 6-1]** 설계 결정 목록

| ID | 결정 | 관련 |
|---|---|---|
| AD01 | 구성: 공용 `.so` 하나 + C ABI + 공용 데이터 한 벌 + 빌드 때 커스텀을 합친 데이터 | §2, TC02, TC03 |
| AD02 | 구현 언어: Rust (11-19) | TC01 |
| AD03 | Rust 앱도 C ABI를 거친다 (ilibx-rust) | TC02, TC04 |
| AD04 | 코어는 `no_std` + alloc (11-17) | TC05 |
| AD05 | 로케일 데이터는 빌드 때 `locale.bin`으로 변환하고 기기에서는 mmap만 한다 | TC09, FR1-1 |
| AD06 | 이름: ilibx (11-17), Rust 앱용 패키지는 ilibx-rust (11-19) | — |

### 6.1 AD01 구성

언어보다 구성이 먼저 정해진다. 여섯 조건(§2.1)을 모두 만족하는 구성은 하나다.

| 조건 | 이 구성에서 어떻게 만족하는가 |
|---|---|
| 1. 확장성 | 공개 인터페이스를 C ABI로 둔다. 새 플랫폼은 그 언어용 호출 코드만 추가하고 코어는 그대로 둔다. MCU는 코어를 OS와 분리해 대비한다(AD04) |
| 2. 커스텀 데이터 | 빌드 때 오버레이를 합쳐 `locale.bin`을 만든다. 런타임 병합 로직은 두지 않는다 |
| 3. 공유 | 코어 `.so`와 데이터 파일을 각각 한 벌만 둔다. libwebosi18n(`.so` + 공용 데이터 디렉터리)과 같은 webOS 관례다 |
| 4. 메모리 | 쓰지 않는 데이터를 빼고, 읽기 전용 mmap으로 프로세스끼리 페이지 캐시를 공유하며 파싱 비용을 없앤다. 안전성은 언어가 정한다(AD02) |
| 5. ICU 비의존 | iLib 계열 로케일 데이터와 이식한 코드로 ICU가 하던 일을 대신한다. 시스템 시간대만 OS(libc)에서 읽는다 |
| 6. 단일 버전 | 모든 앱이 같은 `.so`와 같은 데이터 파일을 동적으로 쓴다. `.so`와 `locale.bin`은 같은 패키지로 배포해 둘의 버전도 묶는다 |

### 6.2 AD02 구현 언어: Rust

후보는 C와 Rust로 좁혔다. C++는 결국 C ABI 계층이 필요하고 메모리 안전성은 C와 같아 따로 얻는 것이 없다.

| 항목 | C | Rust | 우세 |
|---|---|---|---|
| C ABI 공개, `.so` 배포 | 그대로 | `extern "C"` 계층과 cdylib 설정 필요(처음 한 번) | C |
| 메모리 안전 | 직접 관리 | 컴파일러 보장. `unsafe`는 C ABI 경계와 mmap 로더에만 | Rust |
| 공용 데이터(mmap) 읽기 | 오프셋·경계 검사를 직접 | 슬라이스 경계 검사, 수명 검사로 대부분 막힘 | Rust |
| 이식 작업량 (Dart 약 10,300줄) | 많음. 문자열·맵·패턴 파싱을 모두 직접 구현 | 적음. Dart 구조를 거의 그대로 옮김 (시범 1,000줄 → 590줄) | Rust |
| 결과 일치 유지 | 원본과 구조가 달라 어려움 | 원본과 구조가 비슷해 쉬움 | Rust |
| ICU 없이 Unicode 처리 | Unicode 표(대소문자 등)를 직접 만들어 넣어야 함 | 표준 라이브러리(`core`)에 UTF-8과 대소문자 표가 있음 | Rust |
| 바이너리 크기 | 가장 작음 | 더 큼. 기기에 한 벌이라 앱 수와 무관 | C |
| OS 없는 MCU | 가능 | 코어를 `no_std`로 두면 가능 | C |
| 팀 친숙도 | 높음 | 학습 필요 | C |

**판단**: C가 앞서는 항목 중 C ABI 공개와 `.so` 배포는 처음 한 번의 설정 비용이고, 크기 차이는 공유 구성에서 앱 수에 비례하지 않는다. 남는 차이는 안전성이다. i18n 코드는 대부분 문자열·버퍼 처리이며, 여러 프로세스가 함께 쓰는 공용 `.so`에서 메모리 오류가 나면 모든 앱이 영향을 받는다. 결과 일치가 기본 요구라서 원본 구조를 거의 그대로 옮길 수 있는 Rust가 장기 유지비에서도 앞선다.

**다시 검토할 경우**: Yocto에서 Rust 툴체인 사용에 조직 차원의 제약이 있을 때, 장기 유지 인력이 C 경험자뿐일 때, 플래시 용량이 수백 KB도 문제가 될 만큼 빠듯할 때.

### 6.3 AD03 Rust 앱도 C ABI를 거친다

Rust 코어를 C ABI로 내보낸 뒤 다시 Rust로 감싸는 구조지만, 조건에서 바로 나오는 결과다. 기기에 한 벌만 두려면 동적 라이브러리여야 하고(조건 3), 같은 버전을 쓰려면 앱이 코어를 정적으로 넣으면 안 되며(조건 6), C·LVGL·Dart 앱도 쓰려면 공개 인터페이스는 C ABI여야 한다(조건 1). Rust는 버전 간 안정 ABI가 없어 Rust끼리도 동적 링크하려면 C ABI밖에 없다.

| 방법 | 코드 공유 | 데이터 공유 | 문제점 | 판단 |
|---|---|---|---|---|
| ① C ABI + ilibx-rust | 한 벌 | 한 벌 | 앱마다 얇은 호출 코드가 들어가고 호출 때 문자열을 복사함 | **채택** |
| ② 코어 정적 링크 + 데이터만 공유 | 앱마다 | 한 벌 | 앱마다 빌드 시점의 코어가 들어가 같은 기기에서 앱끼리 결과가 다를 수 있음 | 제외 (조건 6) |
| ③ Rust dylib (`-C prefer-dynamic`) | 한 벌 | 한 벌 | 라이브러리와 모든 앱을 같은 rustc 버전·옵션으로 빌드해야 하고 Rust 표준 라이브러리 `.so`를 따로 배포해야 함 | 제외 |
| ④ abi_stable 등으로 Rust끼리 안정 ABI | 한 벌 | 한 벌 | 외부 crate 의존이 생기고 C ABI도 여전히 필요해 ABI를 두 벌 유지 | 제외 |
| ⑤ IPC 서비스 | 서비스 하나 | 서비스 안 | 호출마다 IPC 비용. 날짜 포맷처럼 자주 부르는 기능에 맞지 않음 | 제외 |

시스템 라이브러리의 C 함수 목록 + 언어별 호출 코드 두 겹 구조는 openssl, libgit2, sqlite 등에서 흔히 쓰고, 사내에서도 libwebosi18n + webosi18n-rs가 같은 구조로 동작한다.

### 6.4 AD04 코어는 `no_std` + alloc

- MCU는 당장 계획이 없지만 가능성이 있어(11-16) 코어를 처음부터 `no_std`로 둔다. 코어 안에서 OS 기능을 쓰면 컴파일 오류가 나므로 규칙이 저절로 지켜지고, MCU가 필요해질 때 MCU용 입구만 더하면 된다.
- 힙 할당(alloc)은 허용한다(11-17). `String`, `Vec`을 쓸 수 있어 Dart 코드 구조를 거의 그대로 옮길 수 있다. 힙이 없는 MCU 요구가 생기면 그때 걷어내며, 이를 위해 지킬 규칙은 LLD §4에 있다.

### 6.5 AD05 빌드 때 변환, 기기에서는 mmap

- JSON 파서는 빌드 머신의 생성기에만 두고, 기기에서는 `locale.bin`을 읽기 전용으로 매핑만 한다(TC09, FR1-1). 앱마다 JSON을 파싱하는 비용과 힙 복사본이 없어지고, 같은 파일을 매핑한 프로세스끼리 물리 페이지를 공유한다(QA01). 파싱이 없으므로 flutter_ilib의 비동기 로딩과 "준비 완료" 알림이 필요 없다.
- 커스텀 데이터는 빌드 때 합친다. 앱별 런타임 오버라이드는 요구되지 않아 두지 않는다.
- `locale.bin`의 형식, 로케일 병합 방식, 생성 단계는 데이터 원본 형태(§7 #17)와 함께 LLD에서 정한다.

### 6.6 AD06 이름

- 라이브러리 이름은 ilibx로 한다(11-17). iLib 계열이면서 플랫폼(webOS)·언어(Rust)에 묶이지 않는 이름이다. 검토 중 임시로 쓴 이름은 기존 libwebosi18n과 헷갈려 쓰지 않는다.
- 식별자는 모두 소문자 `ilibx`로 쓴다. 문서에서 사람이 읽는 표기로는 iLibX를 써도 된다.
- Rust 앱용 패키지는 ilibx-rust로 한다(11-19). 다른 언어용 호출 코드가 늘어날 때 언어 이름을 붙여 나란히 정리할 수 있다.

| 대상 | 이름 |
|---|---|
| 라이브러리 전체 / 저장소 / Yocto 레시피 | `ilibx` |
| 패키지 | `ilibx-core`, `ilibx-ffi`, `ilibx-rust` |
| 공유 라이브러리 | `libilibx.so.1` |
| C 헤더 | `ilibx.h` |
| C 함수·타입 접두어 | `ilibx_`, `Ilibx` |
| 데이터 파일 | `/usr/share/ilibx/locale.bin` |
| 도구 | `ilibx-dump`, `datagen` |

이름 중복과 C 심볼 접두어 충돌은 아직 확인하지 않았다(§7 #20).

<a id="open-issues"></a>
## 7. 미결 사항 (Open Issues)

미결 사항 번호는 HLD와 [LLD §6](LLD_ilibx.md#open-issues)이 함께 쓴다. 이 표에는 상위 수준 항목만 두고, 나머지 번호는 LLD에 있다.

| # | 내용 | 관련 절 |
|---|---|---|
| 1 | Native API 범위 확정 (FR 목록) | §3.2 |
| 14 | webOS Yocto가 rustc 1.85 이상을 제공하는지 확인(2026-11-27 기준 1.75로 보임). 제공되면 TC06의 1.85·edition 2024를 확정하고, 제공되지 않으면 TC06을 다시 정한다 | TC06 |
| 15 | 품질 속성 목표값, 목표값을 정하는 기준, 벤치마크 절차 | §3.3, LLD §3.2 |
| 17 | **로케일 데이터 처리 방식: flutter_ilib 형태(로케일별 파일 하나에 모든 데이터 종류) / iLib JS 형태(로케일 디렉터리 아래 데이터 종류별 파일).** 검토와 추가 조사 필요. 판단 기준: flutter_ilib 기대값(BC02) 통과. iLib JS 형태를 고르면 BC04의 현재 기준 버전과 같은 iLib JS 데이터를 쓴다 | BC02, BC04, FR1-4, §4, §6.5, LLD §5.1.2, §5.2.5, §5.2.8, §5.5 |
| 18 | MCU에서 제공할 기능 범위 | §2.1, §6.4 |
| 19 | Rust 공유 구성 PoC: cdylib + ilibx-rust + 앱 2개로 공유가 되는지 확인 (확인 방법은 LLD §5.3) | §5.3, TC03 |
| 20 | ilibx 이름 중복(npm·crates.io·사내 저장소)과 C 심볼 접두어 `ilibx_` 충돌 확인 | §5.4, §6.6 |
| 21 | 초기 대상(webOS Linux) 밖으로 지원 플랫폼을 넓히는 순서와 시점(다른 Linux 배포판, macOS, Windows 등). 장기 목표(§1.1)의 다른 언어·플랫폼(JS/TS, 브라우저·WASM 등)은 그 뒤에 정한다 | §1.1, TC07, §5.1 |

<a id="references"></a>
## 8. 참고 자료 (References)

| 자료 | 링크 |
|---|---|
| LLD ilibx | [LLD_ilibx.md](LLD_ilibx.md) |
| flutter_ilib | https://github.com/iLib-js/flutter_ilib |
| LLD flutter_ilib | https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md |
| iLib | https://github.com/iLib-js/iLib |
| CLDR | https://cldr.unicode.org/ |
