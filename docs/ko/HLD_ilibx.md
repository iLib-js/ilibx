# (HLD) ilibx

> **영어판**: [en/HLD_ilibx.md](../en/HLD_ilibx.md). 이 한국어판이 작성 원본이며, 영어판은 이 문서를 번역해 만든다. 내용을 고칠 때는 이 문서를 먼저 고친다.

| 날짜 | 변경 내용 |
|---|---|
| 2026-12-15 | 초안 |
| 2026-12-22 | iLib JS를 이식 원본과 결과 기준으로 바꿈(flutter_ilib은 보조 참고). 초기 대상에 Ubuntu 24.04 이상 추가. 바인딩 조건, MCU 용어, semver 규칙(0.x 버전 포함), C 함수 이름 규칙 추가. BC03, QA03, QA07, QA08 보완. AD02, AD04의 이식 근거를 iLib JS 기준으로 고침. Native API 범위의 1차 목표 추가. 로케일 데이터 원본을 `ilib-assemble`로 생성한 flutter_ilib 형태의 JSON으로 정하고 §7 #17을 닫음. PoC로 공유를 확인해 §7 #19를 닫음 |
| 2026-12-23 | OS별 기능을 ilibx-ffi에서 분리해 플랫폼 패키지(`ilibx-<platform>`)로 정함. 플랫폼 계층과 코어 용어, TC03~TC05, FR6-2, QA09, §5.1, §5.2, AD01, AD06, §7 #21을 이에 맞춤. 전역 현재 로케일을 두지 않고, 호출자가 로케일을 주지 않을 때만 시스템 로케일을 쓰기로 정함(FR1-2, FR1-3). QA07, 그림 4-1, 그림 5-2를 이에 맞춤 |
| 2026-12-24 | 데이터 선택과 커스텀 데이터 병합을 `ilib-assemble`로 옮기고, datagen의 제외 목록을 삭제함(FR16-1, QA10, AD01, 표 4-2) |
| 2026-12-29 | 로케일 데이터를 데이터 라이브러리(`libilibx_data.so`)로 설치하고 `libilibx.so`가 동적으로 링크하는 것으로 정함(TC03, AD05). 초기화 함수를 두지 않기로 정함(FR1-1). QA02, QA04, QA07, §4, §5, AD01을 이에 맞춤 |

> **이 문서에 대해**: ilibx의 상위 설계(HLD)다. 목표와 이 구성을 택한 이유, 구성 요소 사이의 경계를 정한다. 구성 요소 내부, 시퀀스, C 함수 목록, 데이터 형식 같은 세부는 [LLD](LLD_ilibx.md)에서 다룬다. 두 문서가 어긋나면 이 문서를 먼저 고치고 LLD를 맞춘다.
>
> **로케일 데이터 원본은 flutter_ilib 형태(로케일별 파일 하나에 모든 데이터 종류)의 JSON이다.** iLib JS 데이터에서 `ilib-assemble`로 생성한다(BC04).

<a id="document-descriptions"></a>
## 1. Document Descriptions

### 1.1 The Purpose of Document

ilibx는 Rust 앱, LVGL 앱, C 앱 같은 Native 앱을 위한 i18n 라이브러리다. JS 앱과 Flutter 앱은 각각 iLib JS와 flutter_ilib으로 로케일에 맞는 날짜, 숫자, 시간대 포맷을 얻는다. ilibx의 목적은 Native 앱도 이들과 같은 결과를 얻게 하는 것이다.

구현은 원본인 iLib JS의 로직을 Rust로 옮기는 방식으로 진행하며, flutter_ilib은 보조로 참고한다. 기기에는 라이브러리와 데이터 파일을 하나씩만 두고 모든 앱이 함께 사용한다. 플랫폼이나 제품에 따라 필요한 커스텀 데이터는 빌드 단계에서 기본 로케일 데이터에 합친다.

장기적으로는 언어와 플랫폼에 관계없이 iLib을 대체하는 차세대 iLib을 목표로 한다. 다만 이 문서에서 다루는 초기 버전은 Native 앱만 대상으로 하며, JS/TS나 브라우저 같은 다른 환경은 포함하지 않는다. 그 대신 코어와 C ABI, `locale.bin` 형식에는 webOS 같은 특정 플랫폼을 전제로 한 가정을 넣지 않는다. 나중에 대상을 넓히더라도 구조를 다시 설계하지 않기 위해서다.

이 문서에서는 ilibx의 목표와 아키텍처 동인(Architectural Drivers: 제약 사항, 기능 요구사항, 품질 속성), 시스템 경계, 구성 요소 간의 관계, 그리고 주요 설계 결정과 그 근거를 설명한다. 상세 설계는 LLD와 리뷰 제안서에서 다루며, 이들 문서는 HLD가 정한 범위를 벗어나지 않는다.

### 1.2 The Scope of Document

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

- iLib JS와 flutter_ilib의 개발과 유지보수 (ilibx는 iLib JS를 이식 원본으로, flutter_ilib을 보조 참고로 쓴다)
- CLDR과 ilib-assemble의 내부 동작
- ilibx를 쓰는 개별 앱, LVGL 자체, 각 플랫폼(webOS 등)과 그 빌드 시스템(Yocto 등)
- 장기 목표(§1.1)에 속하는 Native 밖의 언어·플랫폼 지원
- 번역 문자열(ResBundle) 처리. webOS에서는 libwebosi18n이 맡는다

### 1.3 The Organization of Document

| 장 | 제목 | 내용 |
|---|---|---|
| 1 | Document Descriptions | 목적, 범위, 구성, 용어 |
| 2 | Project Overview | 목표 조건과 구성 |
| 3 | Architectural Drivers | 제약 사항, 기능 요구사항, 품질 속성 |
| 4 | System Context | 시스템 경계와 외부 엔티티 |
| 5 | Architecture Design | 구성 요소(정적), 실행 흐름(동적), 배치(물리), 외부 인터페이스 원칙 |
| 6 | 주요 설계 결정 | 결정, 근거, 검토한 대안 |
| 7 | 미결 사항 | 상위 수준에서 정하지 않은 항목 |
| 8 | Reference | 참고 문서 |

§1~§4는 [LLD_flutter_ilib](https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md)의 같은 장과 형식·ID를 따른다. flutter_ilib은 HLD를 따로 두지 않고 LLD 한 문서에 이 내용을 담지만, ilibx는 상위 설계와 상세 설계를 나눈다.

### 1.4 Terminology and Definitions

`locale.bin` 내부 구조에 관한 용어(문서, 로케일 체인, 값 참조)는 [LLD §1.4](LLD_ilibx.md#document-descriptions)에 있다.

| 용어 | 설명 |
|---|---|
| iLib | webOS의 JS i18n 라이브러리. CLDR 데이터를 가공한 로케일 데이터와 포맷 로직을 가진다 |
| flutter_ilib | iLib을 Dart로 옮긴 Flutter용 i18n 패키지. ilibx에서는 이식할 때의 보조 참고와 요구사항 대조(FR ID)에 쓴다 |
| CLDR | Unicode Common Locale Data Repository. iLib 로케일 데이터의 원천 |
| BCP-47 | 로케일 태그 표준 (예: `ko-KR`, `zh-Hant-TW`) |
| 스크립트 | 언어를 적는 문자 체계(script). 로케일 태그에서는 ISO 15924 코드로 적는다 (예: `zh-Hant-TW`의 `Hant`) |
| C ABI | C 언어 방식의 함수 호출 규약. 거의 모든 언어에서 이 규약으로 다른 라이브러리를 호출할 수 있어 공용 라이브러리의 공개 인터페이스로 쓴다 |
| 코어, 코어 로직 | iLib JS에서 옮긴 로직: 날짜·숫자 포맷, 달력, 시간대, 복수형 계산과 로케일 데이터 조회. ilibx-core 패키지에 있으며, 앱이나 OS에 의존하지 않는다 |
| 언어 바인딩 | 앱의 언어에서 C ABI를 호출할 수 있게 하는 코드. 예: ilibx-rust, Dart FFI 바인딩. C / LVGL 앱은 `ilibx.h`를 바로 쓰므로 필요 없다 |
| 플랫폼 계층, 플랫폼 패키지 | 플랫폼 계층은 플랫폼(OS 또는 MCU 환경)에서 얻는 값을 제공하는 계층이다. 이를 플랫폼마다 구현한 작은 패키지를 플랫폼 패키지(`ilibx-<platform>`)라고 하며, C ABI를 맡는 ilibx-ffi와 구분한다. 초기 버전에는 webOS와 Ubuntu가 함께 쓰는 ilibx-linux만 두고, MCU용은 §7 #18에서 정한다 |
| OS | 플랫폼 계층이 파일, 시각, 시간대, 로케일 등의 정보를 얻어 오는 운영체제. 예: webOS와 Ubuntu(초기 대상), 그 밖의 Linux 배포판, macOS, Windows |
| MCU | Microcontroller Unit. 메모리와 저장 공간이 작고, OS 없이 또는 작은 실시간 OS(RTOS) 위에서 프로그램이 동작하는 소형 프로세서. 초기 버전은 MCU를 지원하지 않으며, 나중에 지원할 수 있게 코어를 OS와 분리해 둔다(AD04, §7 #18) |
| 빌드 머신 | 라이브러리와 데이터를 빌드하는 PC나 CI 서버. 앱이 실행되는 기기와 구분한다 |
| crate / Cargo 패키지 | Rust 빌드 도구(Cargo)의 빌드 단위가 되는 코드 묶음 |
| cdylib | C ABI로 공개되는 Rust 공유 라이브러리 형태. `libilibx.so`가 이 형태다 |
| soname | 공유 라이브러리의 ABI 버전이 붙은 이름 (`libilibx.so.1`) |
| `no_std` | Rust 표준 라이브러리 중 OS 기능에 의존하는 `std`를 쓰지 않고 `core`(필요하면 `alloc`)만 쓴다는 선언. 파일, 시간, 스레드 등을 쓸 수 없다 |
| alloc | `no_std`에서도 쓸 수 있는 힙 할당 기능(`String`, `Vec` 등) |
| mmap | 파일을 메모리 주소 공간에 매핑하는 OS 기능. 같은 파일을 매핑한 프로세스끼리 물리 페이지를 공유한다 |
| `locale.bin` | 로케일 JSON을 빌드 시점에 변환한 바이너리 데이터 파일. 기기에는 데이터 라이브러리에 담아 설치한다 |
| 데이터 라이브러리 | `locale.bin`의 내용을 그대로 담은 공유 라이브러리(`libilibx_data.so`). 코드는 들어 있지 않으며 `libilibx.so`가 동적으로 링크한다 |
| 동적 로더 | 프로그램이 의존하는 공유 라이브러리를 찾아 메모리에 매핑하고 심볼을 연결하는 OS의 구성 요소 |
| PSS | Proportional Set Size. 공유 메모리를 공유 프로세스 수로 나눠 계산한 메모리 사용량 |

<a id="project-overview"></a>
## 2. Project Overview

### 2.1 목표 조건

ilibx는 다음 여섯 조건을 모두 만족하는 Native i18n 라이브러리를 목표로 한다. 기본 전제는 같은 로케일과 입력에 대해 기존 webOS의 iLib(iLib JS)과 같은 결과를 내는 것이다(BC02).

1. 확장성: 새 언어(Rust, C 등)와 새 OS에 쉽게 대응. OS 없는 MCU 가능성도 고려
2. 커스텀 데이터: 기본 로케일 데이터 위에 플랫폼이나 제품에 맞춘 커스텀 데이터를 빌드 시점에 합칠 수 있음. 앱마다 런타임에 덮어쓸 필요는 없음
3. 공유: 기기에 라이브러리와 데이터를 하나만 두고 모든 앱이 공유
4. 메모리: 사용량이 적고 안전하게 관리됨
5. ICU 비의존: ICU4C, ICU4X 계열 crate, ICU 바인딩을 모두 쓰지 않음
6. 단일 버전: 모든 앱이 같은 버전의 라이브러리와 데이터를 씀

### 2.2 구성

이 조건들로부터 도출한 구성은 **공용 `.so` 하나 + C ABI + 공용 데이터 파일 하나 + 빌드 시점에 커스텀을 합친 데이터**이고, 구현 언어는 Rust다. 구성은 언어보다 먼저 정해지며, 조건별 근거는 [§6 AD01](#design-decisions), 언어 선택 근거는 AD02에 있다.

<a id="architectural-drivers"></a>
## 3. Architectural Drivers

### 3.1 Constraints

#### 3.1.1 Business Constraints

**[표 3-1]** Business Constraints

| ID | 제약 | 설명 |
|---|---|---|
| BC01 | 오픈소스 라이선스 (Apache-2.0) | 저장소는 Apache License 2.0으로 배포한다. 기여와 재배포는 라이선스를 따른다 |
| BC02 | iLib JS와 결과 일치 | 같은 로케일과 입력에 대해 iLib JS와 같은 결과를 낸다. 실제 규칙이나 다른 라이브러리(ICU 등)의 결과와 다르더라도 iLib JS의 결과를 따른다(예: 과거 날짜의 서머타임도 iLib JS와 같게 계산한다). 판단 기준은 iLib JS 테스트 중 Native API 범위(§3.2)에 드는 기능의 기대값이다. flutter_ilib 테스트 기대값(21,527건)은 보조 검증으로 쓰고, iLib JS 기대값과 다르면 iLib JS를 따른다. 다만 webOS 커스텀 데이터가 iLib JS 데이터와 다른 부분은 그 기대값이 flutter_ilib에 적혀 있으므로 flutter_ilib 기대값을 쓴다. 기대값은 iLib JS 수정을 반영할 때만 갱신한다(BC04) |
| BC03 | 지원 로케일 | iLib JS와 같은 로케일을 지원한다. flutter_ilib이 지원하는 로케일은 모두 여기에 포함된다. 초기 버전에서 지원하는 로케일 목록은 flutter_ilib이 지원하는 로케일 세트를 목표로 한다 |
| BC04 | 업스트림 버전 추종 | 현재 기준 버전은 iLib JS v15.0.0(CLDR 48.2 기준)이며, 로직은 여기서 옮긴다. 같은 버전을 옮긴 flutter_ilib은 보조로 참고한다. 데이터 원본은 이 버전의 iLib JS 데이터에서 `ilib-assemble`로 생성한 flutter_ilib 형태의 JSON이다. 기준 버전은 고정되어 있지 않다. iLib JS의 로직이나 데이터가 수정되면 그 수정을 기준으로 ilibx를 갱신한다. 이때 flutter_ilib도 함께 갱신해 두 라이브러리 사이에 누락되는 변경이 없게 한다. 로직과 데이터는 함께 갱신한다 |

\*BC: Business Constraint

#### 3.1.2 Technical Constraints

각 제약을 지키기 위한 구현 규칙과 그 확인 방법은 [LLD §4](LLD_ilibx.md#implementation-rules)에 있다.

**[표 3-2]** Technical Constraints

| ID | 제약 | 설명 |
|---|---|---|
| TC01 | Rust 구현, ICU 비의존 | 주 구현 언어는 Rust다. ICU4C, ICU4X 계열 crate(zerovec, yoke 등 범용 유틸리티 포함), ICU 바인딩을 빌드·링크·데이터 어디에도 쓰지 않는다 |
| TC02 | C ABI로 공개 | 공개 인터페이스는 C ABI 하나다. Rust 앱도 ilibx-rust를 거쳐 C ABI를 호출한다 |
| TC03 | 공유 라이브러리 + 공용 데이터 하나 | 공유 라이브러리(`libilibx.so`, cdylib)와 데이터 라이브러리(`libilibx_data.so`)를 기기에 하나씩 둔다. 둘은 같은 릴리스·같은 패키지로 배포한다. `libilibx.so`는 데이터 라이브러리를 동적으로 링크하며, 데이터 라이브러리가 없으면 앱이 시작되지 않는다. 이 구성은 Linux(webOS, Ubuntu)에 적용하고, 다른 플랫폼에서 데이터를 두는 방식은 해당 플랫폼을 지원하기로 할 때 정한다 |
| TC04 | 단일 버전 | 앱이 코어 로직을 정적으로 포함하지 않는다. ilibx-rust는 ilibx-core, ilibx-ffi, 플랫폼 패키지를 Cargo 의존성으로 두지 않고, C 함수 선언만 갖고 실행 시점에 `libilibx.so`를 동적 링크해 쓴다 |
| TC05 | 코어는 `no_std` + alloc | ilibx-core는 OS 기능(파일, mmap, 시각, 시간대, 환경 변수, 스레드)을 직접 쓰지 않는다. 시각, 시간대, 시스템 로케일처럼 OS에서 얻어야 하는 값은 플랫폼 계층이 조회하며, ilibx-core는 이를 인자로 전달받는다. 로케일 데이터는 `&[u8]`로만 받는다. Rust 표준 라이브러리 중 `core`와 `alloc`만 쓴다 |
| TC06 | 최소 Rust 버전 | 최소 지원 버전(`rust-version`)은 1.85, edition은 2024로 둔다 |
| TC07 | 대상 플랫폼 | 초기 대상은 webOS Linux (armv7)와 Ubuntu 24.04 이상 (x86_64). webOS 기기가 없어도 ilibx를 개발하고 쓸 수 있게 Ubuntu를 함께 둔다. 그 밖의 Native 플랫폼(그 밖의 Linux 배포판, macOS, Windows 등)은 구조상 지원할 수 있게 하되 초기 범위에는 넣지 않는다(§7 #21). MCU는 초기 범위에 넣지 않는다(§7 #18) |
| TC08 | 최소 의존 | 외부 crate는 최소로 둔다. 추가할 때는 `no_std` 지원 여부와 ICU 의존 여부를 먼저 확인하고 `Cargo.lock`을 고정한다 |
| TC09 | 기기에 JSON 파서 없음 | JSON은 빌드할 때 datagen(로케일 JSON을 `locale.bin`으로 변환하는 도구)만 읽는다. 기기의 `libilibx.so`는 `locale.bin` 형식의 데이터만 읽는다 |

\*TC: Technical Constraint

### 3.2 Functional Requirements

flutter_ilib LLD의 FR ID(FR1~FR13)를 그대로 써서 두 라이브러리의 요구사항을 1:1로 대조할 수 있게 한다. ilibx에만 있는 요구사항은 FR14부터 둔다. FR2~FR13의 세부 동작은 iLib JS와 같으므로(BC02) 이 표에는 기능 수준만 적는다. Native API 범위의 1차 목표는 flutter_ilib이 제공하는 기능을 모두 지원하는 것이며, 아래 표의 FR2~FR12가 그 기능이다. 세부 범위와 그 밖의 iLib JS 기능은 §7 #1에서 정한다. 요구사항별 LLD 절과 테스트 시나리오는 [LLD §3](LLD_ilibx.md#requirements-traceability)에 있다.

**[표 3-3]** Functional Requirements

| 그룹 | ID | 기능 | 설명 |
|---|---|---|---|
| 데이터 로딩 | FR1-1 | 초기 데이터 로딩 | 앱이 호출하는 초기화 함수와 "준비 완료" 상태를 두지 않는다. 로케일 데이터는 동적 로더가 `libilibx.so`와 함께 매핑한다(TC03) |
| | FR1-2 | 로케일 변경 | 전역 현재 로케일을 설정하는 함수를 두지 않는다(iLib JS와 의도적으로 다른 점). 객체는 생성할 때 정해진 로케일을 계속 쓰며, 로케일이 바뀌면 앱이 객체를 새로 만든다 |
| | FR1-3 | 기본 로케일 | 호출자가 로케일을 주면 그 로케일을 쓴다. 주지 않았을 때만 OS에 설정된 로케일(시스템 로케일)을 쓴다. 시스템 로케일은 플랫폼 계층이 OS별 방식으로 읽는다(LLD §6 #23) |
| | FR1-4 | 로케일 데이터 조회 | iLib JS의 로케일 데이터 병합과 같은 결과를 낸다. 세부 방식은 TBD (LLD §5.2.5) |
| | FR1-5 | 로케일 데이터 해제 | 해당 없음. 앱이 로케일 데이터를 해제할 필요가 없다 |
| 로케일 | FR2-1 | BCP-47 파싱 | 로케일 태그를 파싱·정규화·검증한다 |
| | FR2-2 | 사용 가능한 로케일 | `locale.bin`에 있는 로케일 목록을 반환한다 |
| 로케일 정보 | FR3-1 | 로케일 메타데이터 | 시계, 달력, 시간대, 통화, 구분 기호, 숫자 등 로케일 관례를 반환한다 |
| 날짜 포맷 | FR4-1 | 날짜·시간 포맷 | 로케일 패턴과 옵션으로 시각을 문자열로 바꾼다 |
| | FR4-2 | 달력별 포맷 | 포맷터의 달력으로 날짜를 포맷한다 |
| | FR4-3 | 이름과 숫자 현지화 | 날짜 구성 요소의 현지화된 이름과 현지 숫자를 쓴다 |
| | FR4-4 | 포맷 메타데이터 | 패턴, 시계, 달력, 구성 요소 순서 등을 반환한다 |
| 달력 | FR5-1 | 달력 규칙 | iLib JS가 지원하는 달력 중 Native API 범위(§3.2)에 드는 달력의 월 수, 월 길이, 윤년 규칙 |
| | FR5-2 | 달력 간 변환 | 날짜를 다른 달력의 날짜로 변환한다 |
| | FR5-3 | 지원하지 않는 달력 | 오류 코드로 알린다 |
| 시간대 | FR6-1 | 오프셋과 서머타임 | iLib zoneinfo 데이터로 오프셋, 서머타임, 표시 이름을 계산한다. ICU에 위임하지 않는다 |
| | FR6-2 | 시스템 시간대 | `local`은 OS의 시스템 시간대를 따른다. zoneinfo를 쓰지 않고 OS가 주는 오프셋을 쓴다(iLib·flutter_ilib과 같음). 플랫폼 계층이 OS별 방식으로 읽는다 |
| | FR6-3 | 시간대 목록 | 시간대 ID 목록을 반환한다(국가별 선택 가능) |
| 숫자 포맷 | FR7-1 | 숫자 포맷 | 옵션에 따라 숫자를 포맷한다 |
| | FR7-2 | 백분율 포맷 | 로케일 백분율 패턴을 쓴다 |
| | FR7-3 | 통화 포맷 | 통화 금액을 포맷한다 |
| 통화 | FR8-1 | 통화 메타데이터 | 코드, 이름, 기호, 소수 자릿수 |
| 기간 포맷 | FR9-1 | 기간 포맷 (텍스트) | 기간을 텍스트로 포맷한다 |
| | FR9-2 | 기간 포맷 (시계) | 시:분:초 형식 |
| | FR9-3 | RTL 출력 | RTL 로케일에 맞는 방향 표시를 출력한다 |
| 국가 | FR10-1 | 국가 조회 | 국가 코드 ↔ 현지화된 이름, 목록 |
| 스크립트 | FR11-1 | 스크립트 메타데이터 | 스크립트 정보(코드, 이름, 방향 등)를 반환한다 |
| 대소문자 | FR12-1 | 대소문자 변환 | 언어별 규칙에 따라 대소문자를 바꾼다. 처리 방식은 LLD §6 #8 |
| 버전 | FR13-1 | 버전 정보 | 라이브러리 버전과 데이터 버전(원본 정보)을 반환한다 |
| C ABI | FR14-1 | 포맷터 생명주기 | 포맷터는 생성·사용·해제 세 함수로 다룬다 |
| | FR14-2 | 결과 전달 | 결과는 호출자 버퍼에 UTF-8로 쓴다. 버퍼가 부족할 때의 동작 TBD |
| | FR14-3 | 오류 전달 | 오류는 숫자 코드로 알린다. panic은 C ABI 경계를 넘지 않는다 |
| Rust 앱 | FR15-1 | ilibx-rust | Rust 앱은 C ABI를 직접 다루지 않고 안전한 Rust API로 ilibx를 쓴다 |
| 데이터 도구 | FR16-1 | 데이터 생성 | 로케일 데이터 원본(JSON)에 있는 데이터를 모두 `locale.bin`으로 변환한다. 넣을 데이터를 고르고 플랫폼·제품용 커스텀 데이터(§2.1 조건 2)를 합치는 일은 원본을 생성할 때 `ilib-assemble`이 한다 |
| | FR16-2 | 데이터 덤프 | `locale.bin`의 내용을 출력한다 (`ilibx-dump`) |

### 3.3 Quality Attribute

각 품질 속성의 목표값과 그 결정 기준은 아직 정하지 않았다(TBD, §7 #15). 표의 "참고" 값은 비교용으로 적은 것이며 목표값이 아니다. 테스트 케이스와 벤치마크 절차는 [LLD §3.2](LLD_ilibx.md#requirements-traceability)에 있다.

품질 속성은 7가지 범주(Transparency, Consistency, Reliability, Portability, Performance, Flexibility, Compatibility)로 분류한다. §2.1의 목표 조건은 ilibx가 만족해야 할 요건이고, 이 분류는 그 결과를 확인하는 품질 관점이다. 두 기준은 일부 겹친다(예: 조건 1 확장성과 Portability, 조건 2 커스텀 데이터와 Flexibility, 조건 4 메모리와 Performance, 조건 6 단일 버전과 Consistency). 다음 범주는 표에 없거나 표 밖에서도 다룬다.

- Transparency: 별도 품질 속성을 두지 않는다. 버전 정보는 FR13-1에서, 문서 정책은 README와 기여 가이드에서 다룬다.
- Consistency: 결과 일치의 기준은 BC02다.
- Compatibility: 기존 iLib 옵션과의 호환(API 범위)은 §7 #1에서 정한다. 이 표에는 C ABI 호환성만 둔다.

**[표 3-4]** Quality Attributes

| ID | 분류 | 속성 | 시나리오 | 난이도 | 중요도 |
|---|---|---|---|---|---|
| QA01 | Performance | 메모리 (공유 효과) | 같은 기능의 앱을 1개에서 2개로 늘렸을 때 늘어나는 PSS 합계가 JSON 방식보다 작다. 목표값 TBD | TBD | TBD |
| QA02 | Performance | 성능 (첫 호출) | 첫 API 호출이 끝날 때까지 걸리는 시간. 로케일 데이터를 저장 장치에서 처음 읽는 시간을 포함한다. 목표값 TBD | TBD | TBD |
| QA03 | Performance | 성능 (날짜 포맷) | 포맷터를 재사용할 때, 첫 호출을 뺀 `format()` 한 번의 평균 실행 시간. 목표값 TBD (참고: flutter_ilib v2.0 O26 309 µs/op, iLib JS(Node) 측정 예정) | TBD | TBD |
| QA04 | Performance | 크기 | `libilibx.so`와 데이터 라이브러리의 크기. 목표값 TBD (실제 `locale.bin`을 만든 뒤 측정) | TBD | TBD |
| QA05 | Reliability | 안전성 | 잘못된 데이터나 입력이 주어져도 panic 없이 오류 코드를 반환한다 | TBD | TBD |
| QA06 | Reliability | 테스트 커버리지 | 패키지·파일별 테스트 커버리지가 목표값 이상이다. 목표값 TBD (참고: 리뷰 제안 80%) | TBD | TBD |
| QA07 | Reliability | 스레드 안전성·재진입성 | `libilibx.so`의 C 함수는 스레드 안전하고 재진입 가능하다. 즉 여러 스레드에서 동시에 호출해도 안전하며, 내부 정적 버퍼나 숨은 전역 가변 상태를 쓰지 않고 필요한 상태를 모두 인자(핸들, 호출자 버퍼)로 받아 같은 입력에 같은 결과를 낸다. `local` 시간대(FR6-2)의 결과는 OS의 시간대 설정과 현재 시각에 따라, 호출자가 로케일을 주지 않았을 때(FR1-3)의 결과는 시스템 로케일에 따라 달라질 수 있으며, 이는 이 속성의 위반으로 보지 않는다. 핸들의 스레드 안전성 보장 범위는 LLD §6 #11에서 정한다. 시그널 핸들러(OS가 보낸 시그널을 처리하는 함수) 안에서 C 함수를 호출하는 것은 지원하지 않는다 | TBD | TBD |
| QA08 | Consistency | 바인딩 간 결과 일치 | C에서 직접 호출할 때와 ilibx-rust(나중에 다른 바인딩)를 거쳐 호출할 때 같은 테스트 입력(BC02의 기대값)에 같은 결과를 낸다. 바인딩 계층(문자열·버퍼 변환)은 결과를 바꾸지 않아야 한다 | TBD | TBD |
| QA09 | Portability | 이식성 | 새 Native OS를 지원할 때는 해당 OS의 플랫폼 패키지(`ilibx-<platform>`)만 추가하고, ilibx-core와 ilibx-ffi의 로직 및 C 함수는 바꾸지 않는다 | TBD | TBD |
| QA10 | Flexibility | 데이터 커스터마이징 | 코드를 바꾸지 않고 `ilib-assemble`의 입력(모듈 목록, 로케일 목록, 커스텀 데이터)만 바꿔 플랫폼이나 제품에 맞는 `locale.bin`을 만들 수 있다(FR16-1) | TBD | TBD |
| QA11 | Compatibility | C ABI 호환성 | 이전 `.so`로 빌드한 앱이 재빌드 없이 같은 soname의 새 `.so`에서 동작한다. 버전은 semver 규칙을 따른다(§5.4) | TBD | TBD |

<a id="system-context"></a>
## 4. System Context

ilibx는 빌드 시점과 기기 런타임 두 영역에 걸쳐 있다. 빌드 시점에는 로케일 데이터 원본(flutter_ilib 형태의 JSON)을 `locale.bin`으로 변환하고 이를 담은 데이터 라이브러리를 생성하며, 기기에서는 여러 언어의 앱이 같은 `libilibx.so`를 C ABI로 호출한다.

**[그림 4-1]** System Context Diagram

```mermaid
graph LR
    subgraph build["빌드 시점 (빌드 머신·CI)"]
        SRC["로케일 데이터 원본<br/>(flutter_ilib 형태 JSON)"]
        GEN["ilibx datagen"]
        BIN["locale.bin"]
        SRC --> GEN
        GEN --> BIN
    end

    subgraph device["기기 (Native 플랫폼, 초기: webOS Linux, Ubuntu)"]
        RUST["Rust 앱<br/>(ilibx-rust)"]
        CAPP["C / LVGL 앱<br/>(ilibx.h)"]
        FLUT["Flutter 앱<br/>(Dart FFI, 나중에)"]
        OTHER["Python·Node 등<br/>(나중에)"]
        SO["libilibx.so<br/>(ilibx)"]
        DATA["libilibx_data.so<br/>(로케일 데이터)"]
        OS_SETTINGS["OS 설정<br/>(시간대, 로케일)"]

        RUST --> SO
        CAPP --> SO
        FLUT -.-> SO
        OTHER -.-> SO
        SO -->|동적 링크| DATA
        SO -->|시스템 시간대, 시스템 로케일| OS_SETTINGS
    end

    BIN -->|데이터 라이브러리로 만들어 설치| DATA
```

> **표기**: 실선은 초기 버전의 관계, 점선은 나중에 생길 수 있는 관계다.

**[표 4-1]** Entity Responsibility Catalog for System Context

| 엔티티 | 책임 |
|---|---|
| ilibx (`libilibx.so`) | 이 문서의 대상. C ABI로 날짜·숫자·시간대 등 로케일별 포맷과 정보를 제공한다 |
| `locale.bin` | 빌드 시점에 만든 로케일 데이터 파일. 기기에 직접 설치하지 않고, 데이터 라이브러리를 만들 때 그 안에 담는다 |
| 데이터 라이브러리 (`libilibx_data.so`) | `locale.bin`의 내용을 담아 기기에 설치하는 공유 라이브러리. 읽기 전용 |
| 로케일 데이터 원본 | flutter_ilib 형태의 로케일 JSON. flutter_ilib `assets/locale/`처럼 로케일별 파일 하나에 모든 데이터 종류를 담는다 |
| datagen | JSON을 `locale.bin`으로 변환하는 생성기. 빌드 머신에서만 실행 |
| Rust 앱 | ilibx-rust로 ilibx를 쓰는 Native 앱 |
| C / LVGL 앱 | `ilibx.h`를 포함해 C 함수를 직접 호출하는 앱 |
| Flutter 앱, 기타 언어 앱 | 나중에 언어 바인딩으로 ilibx를 쓸 수 있는 앱 |
| OS 설정 (시간대, 로케일) | 시스템 시간대와 시스템 로케일을 제공한다. OS별 조회 방법은 LLD §5.2.1에서 다룬다 |

**[표 4-2]** Relationship Responsibility Catalog for System Context

| 관계 | 책임 |
|---|---|
| 앱 → `libilibx.so` | C ABI 함수 호출. 같은 프로세스 안에서 동적 링크로 호출하며 IPC는 거치지 않는다 |
| `libilibx.so` → 데이터 라이브러리 | 동적 링크. 동적 로더가 데이터를 읽기 전용으로 매핑하며, 여러 프로세스가 페이지 캐시를 공유한다 |
| `libilibx.so` → OS 설정 | 시스템 시간대 조회, 호출자가 로케일을 주지 않았을 때의 시스템 로케일 조회 |
| 데이터 원본 → datagen → `locale.bin` → 데이터 라이브러리 | 빌드 시점의 데이터 변환. 기기에서는 데이터만 따로 갱신하지 않는다 |

<a id="architecture-design"></a>
## 5. Architecture Design

### 5.1 Static Perspectives

ilibx는 한 저장소의 Cargo 패키지 네 개와, 빌드 머신에서 쓰는 도구 두 개(데이터 생성기 datagen, 데이터 덤프 도구 ilibx-dump)로 이루어진다. 네 패키지는 같은 버전 번호로 함께 릴리스한다. 패키지 내부 구조와 저장소 구조는 [LLD §5.1](LLD_ilibx.md#detailed-design)에서 다룬다.

**[그림 5-1]** First Decomposition Diagram

```mermaid
graph TD
    RAPP["Rust 앱"]
    CAPP["C / LVGL 앱"]
    RS["ilibx-rust<br/>Rust 바인딩"]
    FFI["ilibx-ffi<br/>C ABI 계층"]
    PLAT["ilibx-linux<br/>플랫폼 계층"]
    CORE["ilibx-core<br/>코어 로직"]
    GEN["datagen<br/>locale.bin 생성기"]
    DUMP["ilibx-dump<br/>locale.bin 덤프 도구"]

    RAPP --> RS
    RS -->|C ABI| FFI
    CAPP -->|C ABI| FFI
    FFI --> CORE
    FFI --> PLAT
    DUMP -.-> CORE
```

> **표기**: 점선은 도구가 코어를 직접 쓸 수 있다는 뜻이다(아래 의존 규칙). datagen의 코어 사용 여부는 datagen의 구현 언어(LLD §6 #2)에 따라 정한다.

**[표 5-1]** Element Responsibility Catalog for First Decomposition

| 요소 | 책임 | 산출물 |
|---|---|---|
| ilibx-core | 코어 로직: 포맷, 달력, 시간대, 복수형, `locale.bin` 값 조회. iLib JS에서 옮긴 로직이 모두 여기 있다. OS 기능을 직접 쓰지 않는다(TC05) | 없음. ilibx-ffi와 함께 `libilibx.so`에 포함 |
| ilibx-ffi | C ABI 계층. 모든 앱이 호출하는 진입점으로, C 함수를 공개하고 입력값을 코어가 쓰는 형태로 변환해 전달한다. OS에서 얻는 값은 플랫폼 계층에서 받아 코어에 넘기며, OS별 코드는 두지 않는다 | `libilibx.so` (cdylib) |
| ilibx-linux (플랫폼 계층) | 플랫폼마다 다른 기능을 제공한다: 로케일 데이터의 위치와 크기 전달(Linux에서는 동적 로더가 매핑한 데이터 라이브러리), 시스템 시간대와 시스템 로케일 조회. OS마다 다른 부분은 모두 플랫폼 계층에 둔다. 인터페이스는 LLD §6 #23에서 정한다 | 없음. ilibx-ffi와 함께 `libilibx.so`에 포함 |
| ilibx-rust | Rust 앱이 C ABI를 직접 다루지 않고 ilibx를 쓰게 하는 바인딩. 문자열 변환, 결과 버퍼 관리, 해제를 대신 처리한다. 로직은 넣지 않는다 | 없음. 각 Rust 앱의 실행 파일에 포함 |
| datagen | 데이터 생성기. 로케일 데이터 원본을 `locale.bin`으로 변환한다(FR16-1) | 실행 파일 (빌드 머신에서만 사용) |
| ilibx-dump | 데이터 덤프 도구. `locale.bin`의 내용을 출력해, 생성 결과와 조회 값을 원본 JSON과 비교할 때 쓴다(FR16-2) | 실행 파일 (빌드 머신에서만 사용) |

**의존 규칙**

- ilibx-rust는 ilibx-core, ilibx-ffi, 플랫폼 패키지를 Cargo 의존성으로 두지 않는다(TC04). ilibx 기능은 `libilibx.so`의 C 함수를 동적 링크로 호출해 쓴다. Cargo 의존성으로 두면 코어 로직이 앱 안에 정적으로 복사되어 공유와 단일 버전이 깨진다.
- ilibx-rust에 로직을 넣지 않는다. 기본값 결정, 로케일 해석 같은 판단이 앱마다 복사되면 앱을 빌드한 시점에 따라 결과가 달라질 수 있다.
- ilibx-core는 OS 기능을 직접 쓰지 않고 데이터를 `&[u8]`로만 받는다(TC05). 시각, 시간대, 시스템 로케일처럼 OS에서 얻어야 하는 값과 로케일 데이터는 플랫폼 계층이 제공하고, ilibx-ffi가 이를 ilibx-core에 전달한다.
- C ABI와 언어 바인딩(ilibx-ffi, ilibx-rust 등)은 OS별 기능(플랫폼 계층)과 서로 다른 패키지로 분리한다. `libilibx.so`에는 ilibx-core, ilibx-ffi와 빌드 대상에 맞는 플랫폼 패키지 하나가 들어간다. 플랫폼 패키지는 `libilibx.so` 안에만 포함하며, 앱이나 언어 바인딩에는 포함하지 않는다.
- 같은 저장소에서 같은 버전으로 빌드하는 테스트와 도구는 ilibx-core를 직접 써도 된다. 기기에 설치되는 앱이 아니기 때문이다.

**확장**: 새 프로그래밍 언어를 지원하려면 언어 바인딩을 추가하고, 새 OS를 지원하려면 플랫폼 패키지를 추가한다. 언어 바인딩과 플랫폼 패키지는 서로 영향을 주지 않으며, 어느 쪽을 추가해도 ilibx-core와 ilibx-ffi의 로직은 바꾸지 않는다.

| 대상 | 새로 만드는 것 |
|---|---|
| C / LVGL 앱 | 없음. `ilibx.h`로 바로 호출 |
| Rust 앱 | ilibx-rust |
| Flutter 앱 (나중에) | Dart 바인딩 (Dart FFI) |
| Python, Node 등 (나중에) | 해당 언어용 바인딩 |
| 다른 Native OS (macOS, Windows 등, 나중에) | 해당 OS의 플랫폼 패키지(예: `ilibx-macos`, QA09). C 함수와 코어는 그대로 |
| MCU (가능성) | MCU용 플랫폼 패키지 (§7 #18) |

초기 버전에서 만드는 언어 바인딩은 ilibx-rust 하나다. C / LVGL 앱은 바인딩 없이 `ilibx.h`를 쓴다. 다른 언어의 바인딩 방식은 해당 언어를 지원하기로 정할 때 정한다(§7 #21). 어느 언어의 바인딩이든 ilibx-rust와 같은 조건을 따른다. 로직을 넣지 않고, ilibx-core와 플랫폼 패키지를 바인딩에 포함하지 않으며, 공용 `libilibx.so`의 C 함수만 호출한다.

OS도 마찬가지로, 한 OS의 플랫폼 패키지는 하나이며 어느 언어에서 호출하든 같은 것을 쓴다. 예를 들어 나중에 Dart나 Node 바인딩을 추가해도 Linux에서는 `libilibx.so`에 들어 있는 ilibx-linux를 그대로 쓴다.

### 5.2 Dynamic Perspectives

**[그림 5-2]** Component & Connector Diagram

```mermaid
graph LR
    RAPP["Rust 앱"] --> RS["ilibx-rust"]
    RS -->|C ABI| FFI["ilibx-ffi"]
    CAPP["C / LVGL 앱"] -->|C ABI| FFI
    FFI -->|요청, 로케일 데이터| CORE["ilibx-core"]
    FFI -->|OS 값 요청| PLAT["ilibx-linux"]
    PLAT -->|로케일 데이터 참조| DATA["libilibx_data.so"]
    PLAT -->|시스템 시간대, 시스템 로케일| OS_SETTINGS["OS 설정<br/>(시간대, 로케일)"]
```

**[표 5-2]** 연결 책임

| 연결 | 책임 |
|---|---|
| Rust 앱 → ilibx-rust → ilibx-ffi | Rust 앱은 ilibx-rust를 거쳐 C ABI를 호출한다. ilibx-rust는 앱 실행 파일에 포함된 코드이므로, 실행 시에는 앱이 `.so`의 함수를 직접 호출하는 것과 같다 |
| C / LVGL 앱 → ilibx-ffi | C 앱은 C ABI를 직접 호출한다. 어느 앱이든 같은 `.so`의 같은 코드가 실행되므로 결과가 같다 |
| ilibx-ffi → ilibx-core | C ABI로 받은 요청을 코어 로직으로 넘기고, 플랫폼 계층에서 받은 로케일 데이터를 `&[u8]`로 건넨다. 로케일 데이터에서 값을 조회하고 해석하는 것은 ilibx-core다 |
| ilibx-ffi → ilibx-linux | 로케일 데이터와, 시스템 시간대, 시스템 로케일 등 OS에서 얻는 값을 요청한다 |
| ilibx-linux → 데이터 라이브러리, OS 설정 | 동적 로더가 매핑한 데이터 라이브러리의 데이터를 참조하고, OS의 시스템 시간대와 시스템 로케일을 읽는다 |

초기화·포맷·데이터 조회의 시퀀스, 오류 처리, 스레드 안전성은 [LLD §5.2](LLD_ilibx.md#detailed-design)에서 다룬다.

### 5.3 Physical Perspectives

**[표 5-3]** 배치

| 위치 | 배치되는 것 |
|---|---|
| 기기 | `libilibx.so.1`(공유 라이브러리, C ABI)과 `libilibx_data.so`(데이터 라이브러리) 하나씩(TC03) |
| 앱 실행 파일 | Rust 앱이면 ilibx-rust 바인딩. 코어 로직과 데이터는 들어가지 않는다(TC04) |
| 빌드 머신·CI | datagen, ilibx-dump, 로케일 데이터 원본, iLib JS 테스트 기대값, flutter_ilib 테스트 기대값(보조) |

Rust 앱 2개가 같은 `libilibx.so.1`을 공유하는 것은 PoC로 확인했다. 데이터 라이브러리의 공유는 로케일 데이터를 읽는 C 함수를 구현할 때 확인한다. 확인 방법과 설치 경로, 패키지 분할, Yocto 레시피 등 세부는 [LLD §5.3](LLD_ilibx.md#detailed-design)에서 다룬다.

### 5.4 외부 인터페이스 원칙

ilibx의 계약은 두 가지다.

| 인터페이스 | 연결 대상 | 원칙 | 세부 |
|---|---|---|---|
| C ABI (`ilibx.h`) | 앱 ↔ `libilibx.so` | FR14-1~3과 TC02를 따른다. 그 밖에 콜백은 두지 않고, C 함수 이름은 mangle하지 않고 `ilibx_` 접두어를 붙인 그대로 공개한다 | LLD §5.4 |
| `locale.bin` | datagen ↔ `libilibx.so` | 같은 릴리스의 datagen과 `.so` 사이에서만 호환되면 된다. 기기에서 데이터만 따로 갱신하지 않는다. 데이터 라이브러리의 심볼은 `libilibx.so`만 쓰는 내부 인터페이스이며, 공개 C ABI(TC02)에 넣지 않는다 | LLD §5.5 |

**호환성**: 이전에 빌드한 앱도 새 `.so`를 호출할 수 있어야 한다. 버전은 Semantic Versioning(semver) 규칙을 따른다. 하위 호환은 가능한 한 오래 유지하고, 메이저 버전은 호환되지 않는 변경이 있을 때만 올린다. C 함수 추가는 허용하며, 기존 함수를 바꾸거나 지울 때는 메이저 버전을 올리고 soname의 메이저 버전도 함께 올린다(`libilibx.so.1` → `libilibx.so.2`). 지원 중단(deprecated)한 기능은 새 메이저 버전을 시작할 때만 지운다.

**0.x 버전**: 1.0.0 전에는 호환되지 않는 변경과 지원 중단한 기능의 삭제를 허용하되, 마이너 버전과 soname의 버전을 함께 올린다. 따라서 같은 soname 안의 호환은 0.x에서도 지킨다. 1.0.0으로 올릴 때 호환되지 않는 변경이 없으면 soname을 유지한다. 이 때문에 soname의 번호는 라이브러리의 메이저 버전과 다를 수 있다.

<a id="design-decisions"></a>
## 6. 주요 설계 결정 (Design Decisions)

기존 설계 검토에서 정한 결정과 근거를 정리한다.

**[표 6-1]** 설계 결정 목록

| ID | 결정 | 관련 |
|---|---|---|
| AD01 | 구성: 공용 `.so` 하나 + C ABI + 공용 데이터 하나 + 빌드 시점에 커스텀을 합친 데이터 | §2, TC02, TC03 |
| AD02 | 구현 언어: Rust | TC01 |
| AD03 | Rust 앱도 C ABI를 거친다 (ilibx-rust) | TC02, TC04 |
| AD04 | 코어는 `no_std` + alloc | TC05 |
| AD05 | 로케일 데이터는 빌드 시점에 `locale.bin`으로 변환하고 데이터 라이브러리로 만들어, 기기에서는 매핑만 한다 | TC03, TC09, FR1-1 |
| AD06 | 이름: ilibx, Rust 앱용 패키지는 ilibx-rust | — |

\*AD: Architecture Decision

### 6.1 AD01 구성

구성은 언어보다 먼저 정해진다. 여섯 조건(§2.1)을 모두 만족하는 구성은 하나뿐이다.

| 조건 | 이 구성에서 만족하는 방법 |
|---|---|
| 1. 확장성 | 공개 인터페이스를 C ABI로 둔다. 새 언어는 바인딩만, 새 OS는 플랫폼 패키지만 추가하고 코어는 그대로 둔다. MCU는 코어를 OS와 분리해 대비한다(AD04) |
| 2. 커스텀 데이터 | 빌드 시점에 `ilib-assemble`이 커스텀 데이터를 합친 JSON을 만들고, datagen이 이를 `locale.bin`으로 변환한다. 커스텀 데이터를 런타임에 합치는 로직은 두지 않는다 |
| 3. 공유 | `libilibx.so`와 데이터 라이브러리를 각각 하나만 둔다. 라이브러리와 공용 데이터를 나누어 하나씩 두는 것은 libwebosi18n(`.so` + 공용 데이터 디렉터리)과 같다 |
| 4. 메모리 | 쓰지 않는 데이터를 빼고, 읽기 전용 매핑으로 프로세스끼리 페이지 캐시를 공유하며 파싱 비용을 없앤다. 메모리 안전성은 구현 언어로 확보한다(AD02) |
| 5. ICU 비의존 | iLib 계열 로케일 데이터와 이식한 코드로 ICU가 하던 일을 대신한다. 시스템 시간대와 시스템 로케일만 OS에서 읽는다 |
| 6. 단일 버전 | 모든 앱이 같은 `.so`를 동적 링크하고 같은 데이터 라이브러리를 함께 쓴다. 두 라이브러리의 버전도 함께 묶는다(TC03) |

### 6.2 AD02 구현 언어: Rust

후보는 C와 Rust로 좁혔다. C++는 어차피 C ABI 계층이 필요하고 메모리 안전성도 C와 같아 얻는 이점이 없다.

| 항목 | C | Rust | 우세 |
|---|---|---|---|
| C ABI 공개, `.so` 배포 | 기본 지원 | `extern "C"` 계층과 cdylib 설정 필요(처음 한 번) | C |
| 메모리 안전 | 직접 관리 | 컴파일러 보장. `unsafe`는 C ABI 경계와 플랫폼 패키지의 데이터 참조·OS 호출에만 | Rust |
| 공용 로케일 데이터 읽기 | 오프셋·경계 검사를 직접 구현 | 슬라이스 경계 검사와 수명 검사로 대부분의 오류를 막음 | Rust |
| 이식 작업량 | 많음. 문자열·맵·패턴 파싱을 모두 직접 구현 | 적음. 원본(iLib JS)의 로직 구조를 유지하며 옮김 | Rust |
| 결과 일치 유지 | 원본과 구조가 달라 어려움 | 원본과 구조가 비슷해 쉬움 | Rust |
| ICU 없이 Unicode 처리 | Unicode 표(대소문자 등)를 직접 만들어 넣어야 함 | 표준 라이브러리(`core`)에 UTF-8과 대소문자 표가 있음 | Rust |
| 바이너리 크기 | 가장 작음 | 더 큼. 기기에 하나만 있으므로 앱 수와 무관 | C |
| OS 없는 MCU | 가능 | 코어를 `no_std`로 두면 가능 | C |
| 팀 친숙도 | 높음 | 학습 필요 | C |

**판단**: C가 앞서는 항목 중 C ABI 공개와 `.so` 배포는 처음 한 번의 설정 비용이고, 크기 차이는 공유 구성에서 앱 수에 비례하지 않는다. 남는 차이는 안전성이다. i18n 코드는 대부분 문자열·버퍼 처리이며, 여러 프로세스가 함께 쓰는 공용 `.so`에서 메모리 오류가 나면 모든 앱이 영향을 받는다. 결과 일치가 기본 요구사항이므로 원본의 로직 구조를 유지하며 옮길 수 있는 Rust가 장기 유지비에서도 앞선다.

**재검토 조건**: Yocto에서 Rust 툴체인 사용에 조직 차원의 제약이 있을 때, 장기 유지 인력이 C 경험자뿐일 때, 플래시 용량이 수백 KB도 문제가 될 만큼 빠듯할 때.

### 6.3 AD03 Rust 앱도 C ABI를 거친다

Rust 코어를 C ABI로 내보낸 뒤 다시 Rust로 감싸는 구조라 우회처럼 보이지만, 목표 조건에서 바로 도출되는 결과다. 기기에 하나만 두려면 동적 라이브러리여야 하고(조건 3), 같은 버전을 쓰려면 앱이 코어를 정적으로 넣으면 안 되며(조건 6), C·LVGL·Dart 앱도 쓰려면 공개 인터페이스는 C ABI여야 한다(조건 1). Rust에는 컴파일러 버전 간 안정 ABI가 없으므로, Rust끼리 동적 링크할 때도 C ABI를 쓸 수밖에 없다.

| 방법 | 코드 공유 | 데이터 공유 | 문제점 | 판단 |
|---|---|---|---|---|
| ① C ABI + ilibx-rust | 공유 | 공유 | Rust 앱마다 얇은 바인딩이 들어가고, 문자열 인자나 문자열 결과가 있는 호출마다 C 문자열로 변환·복사함 | **채택** |
| ② 코어 정적 링크 + 데이터만 공유 | 앱마다 | 공유 | 앱마다 빌드 시점의 코어가 포함되어, 같은 기기의 앱끼리도 결과가 다를 수 있음 | 제외 (조건 6) |
| ③ Rust dylib (`-C prefer-dynamic`) | 공유 | 공유 | 라이브러리와 모든 앱을 같은 rustc 버전·옵션으로 빌드해야 하고 Rust 표준 라이브러리 `.so`를 따로 배포해야 함 | 제외 |
| ④ abi_stable 등으로 Rust끼리 안정 ABI | 공유 | 공유 | 외부 crate 의존이 생기고 C ABI도 여전히 필요해 ABI 두 벌을 유지해야 함 | 제외 |
| ⑤ IPC 서비스 | 서비스 하나 | 서비스 내부 | 호출마다 IPC 비용. 날짜 포맷처럼 자주 호출하는 기능에 맞지 않음 | 제외 |

C ABI로 공개한 시스템 라이브러리 + 언어 바인딩의 2계층 구조는 openssl, libgit2, sqlite 등에서 흔히 쓰고, 사내에서도 libwebosi18n + webosi18n-rs가 같은 구조로 동작한다.

### 6.4 AD04 코어는 `no_std` + alloc

- MCU는 현재 제품 계획(webOS 기반의 Rust, LVGL, C 앱)에 없지만 가능성이 있어 코어를 처음부터 `no_std`로 둔다. MCU 지원 여부는 §7 #18에서 정한다. 코어 안에서 `std`를 쓰면 컴파일 오류가 나므로 규칙이 컴파일 단계에서 강제되고, MCU가 필요해지면 MCU용 플랫폼 패키지만 추가하면 된다.
- 힙 할당(alloc)은 허용한다. `String`, `Vec`을 쓸 수 있어 원본(iLib JS)의 로직 구조를 유지하며 옮길 수 있다. 힙이 없는 MCU를 지원해야 하면 그때 alloc 의존을 걷어내며, 이를 위해 지킬 규칙은 LLD §4에 있다.

### 6.5 AD05 빌드 시점에 변환, 데이터 라이브러리로 설치

- JSON 파서는 빌드할 때 실행하는 datagen에만 두고, 기기에서는 데이터를 읽기 전용으로 매핑만 한다(TC09, FR1-1). 앱마다 JSON을 파싱하는 비용과 힙 복사본이 없어지고, 같은 파일을 매핑한 프로세스끼리 물리 페이지를 공유한다(QA01). 파싱이 없으므로 flutter_ilib의 비동기 로딩과 "준비 완료" 알림이 필요 없다.
- `locale.bin`을 기기에 두는 방식으로 세 가지를 비교해 데이터 라이브러리(`libilibx_data.so`)를 택했다(TC03). 세 방식 모두 프로세스끼리 데이터의 물리 페이지를 공유하므로, 메모리 사용량은 선택 기준이 되지 않는다.

  | 방식 | 장점 | 단점 | 판단 |
  |---|---|---|---|
  | 별도 `locale.bin` 파일 | 파일이 없을 때 오류 코드를 반환할 수 있음 | 파일의 위치 결정, 매핑, 형식 버전 검사를 `libilibx.so`에 구현해야 함 | 제외 |
  | `libilibx.so`에 포함 | 파일이 하나이며 버전이 어긋나지 않음 | 제품별 데이터를 바꿀 때마다 `libilibx.so`를 다시 빌드해야 함(QA10) | 제외 |
  | 데이터 라이브러리 | 위치 결정과 매핑을 동적 로더가 맡음. 데이터만 바꿔 빌드할 수 있음 | 파일이 없으면 앱이 시작되지 않음. CPU 아키텍처별로 빌드해야 함 | **채택** |

- 데이터 라이브러리가 없으면 앱이 시작되지 않는 것을 허용한다. `libilibx.so`와 같은 패키지로 설치하므로(TC03), 데이터 라이브러리만 없는 것은 설치나 패키징의 오류다.
- 커스텀 데이터는 빌드 시점에 합친다. 앱별 런타임 오버라이드는 요구사항이 아니므로 두지 않는다.
- `locale.bin`의 형식, 로케일 병합 방식, 생성 단계는 LLD에서 정한다.

### 6.6 AD06 이름

- 라이브러리 이름은 ilibx로 한다. iLib 계열이면서 플랫폼(webOS)·언어(Rust)에 묶이지 않는 이름이다.
- 식별자는 모두 소문자 `ilibx`로 쓴다. 문서에서 사람이 읽는 표기로는 iLibX를 써도 된다.
- Rust 앱용 패키지는 ilibx-rust로 한다. 다른 언어용 바인딩이 늘어나도 같은 방식으로 언어 이름을 붙여 일관되게 관리할 수 있다.
- 플랫폼 패키지는 `ilibx-<platform>`처럼 OS 이름을 붙인다. 초기 버전에는 ilibx-linux만 둔다.

| 대상 | 이름 |
|---|---|
| 라이브러리 전체 / 저장소 / Yocto 레시피 | `ilibx` |
| 패키지 | `ilibx-core`, `ilibx-ffi`, `ilibx-linux`, `ilibx-rust` |
| 공유 라이브러리 | `libilibx.so.1` |
| C 헤더 | `ilibx.h` |
| C 함수·타입 접두어 | `ilibx_`, `Ilibx` |
| 데이터 파일 / 데이터 라이브러리 | `locale.bin` / `libilibx_data.so` |
| 도구 | `ilibx-dump`, `datagen` |

이름 중복과 C 심볼 접두어 충돌은 아직 확인하지 않았다(§7 #20).

<a id="open-issues"></a>
## 7. 미결 사항 (Open Issues)

미결 사항 번호는 HLD와 [LLD §6](LLD_ilibx.md#open-issues)이 함께 쓴다. 이 표에는 상위 수준 항목만 두고, 나머지 번호는 LLD에 있다.

| # | 내용 | 관련 절 |
|---|---|---|
| 1 | Native API의 세부 범위(기능별 옵션 등)와, 1차 목표(flutter_ilib이 제공하는 기능) 밖의 iLib JS 기능을 지원할지와 그 순서 | §3.2 |
| 15 | 품질 속성 목표값, 목표값을 정하는 기준, 벤치마크 절차 | §3.3, LLD §3.2 |
| 18 | MCU 지원 여부와, 지원한다면 제공할 기능 범위 | §2.1, TC07, §6.4 |
| 20 | ilibx 이름 중복(npm·crates.io·사내 저장소)과 C 심볼 접두어 `ilibx_` 충돌 확인 | §5.4, §6.6 |
| 21 | 초기 대상(webOS Linux, Ubuntu 24.04 이상 x86_64)과 초기 바인딩(ilibx-rust) 밖으로 지원을 넓히는 순서와 시점. 플랫폼은 그 밖의 Linux 배포판, 다른 아키텍처, macOS, Windows 등이고, 언어 바인딩은 Dart, Go, Java 등이다. 새 OS는 플랫폼 패키지를 추가해 지원한다(§5.1). 장기 목표(§1.1)의 다른 언어·플랫폼(JS/TS, 브라우저·WASM 등)은 그 뒤에 정한다 | §1.1, TC07, §5.1 |

<a id="references"></a>
## 8. Reference

| 자료 | 링크 |
|---|---|
| LLD ilibx | [LLD_ilibx.md](LLD_ilibx.md) |
| flutter_ilib | https://github.com/iLib-js/flutter_ilib |
| LLD flutter_ilib | https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md |
| iLib | https://github.com/iLib-js/iLib |
| CLDR | https://cldr.unicode.org/ |
