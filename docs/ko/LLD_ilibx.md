# (LLD) ilibx

> **영어판**: [en/LLD_ilibx.md](../en/LLD_ilibx.md). 이 한국어판이 작성 원본이며, 영어판은 이 문서를 번역해 만든다. 내용을 고칠 때는 이 문서를 먼저 고친다.

| 날짜 | 변경 내용 |
|---|---|
| 2026-12-15 | 초안 |
| 2026-12-22 | §6 #9, #10의 비교 대상을 iLib JS로 바꾸고, #22에 기본 위치가 아닌 `locale.bin`을 쓰는 방법, #16에 기대값 대조 방법 추가. QA08, QA11 보완. 로케일 데이터 원본 형태를 HLD에 맞춤 |
| 2026-12-23 | 플랫폼 패키지 분리를 반영하고 그 인터페이스를 §6 #23으로 추가. 전역 현재 로케일을 두지 않기로 해 §6 #10을 닫음. 개발·테스트용 `locale.bin` 부분 생성을 §5.2.8과 §6 #22에 추가 |
| 2026-12-24 | 제외 목록 용어를 삭제하고, TC-QA10, §5.2.8, §6 #7을 HLD FR16-1에 맞춤 |

> **이 문서에 대해**: ilibx의 상세 설계(LLD)다. 목표, 제약, 요구사항, 구성 요소와 그 경계는 [HLD](HLD_ilibx.md)에서 정하고, 이 문서는 그 범위 안에서 구성 요소 내부, 시퀀스, 인터페이스와 데이터 형식, 구현 규칙을 정한다. ilibx는 아직 구현 전이라 측정값, 테스트 링크, 일부 설계 항목은 **TBD**로 둔다.
>
> **로케일 데이터 원본은 `ilib-assemble`로 생성한 flutter_ilib 형태의 JSON이다(HLD BC04).** 관련 절(§5.2.5, §5.2.8, §5.5)은 아직 채우지 않았다(TBD).

<a id="document-descriptions"></a>
## 1. 문서 설명 (Document Descriptions)

### 1.1 문서의 목적

이 문서는 ilibx의 구현·검증·리뷰에서 공통으로 참조하는 상세 설계를 정리한다. ilibx의 목표와 이 구성을 택한 이유는 [HLD §1~§2](HLD_ilibx.md#project-overview)에 있다.

### 1.2 문서의 범위

대상: ilibx 초기 버전(v0.1.0 예정). 로케일 데이터 원본은 `ilib-assemble`로 생성한 flutter_ilib 형태의 JSON이다(HLD BC04). 기존 검토는 flutter_ilib `assets/locale/`(2.0.0 `de16084`)을 기준으로 했다.

**포함**

- 공개 인터페이스의 세부: C 함수 목록, 오류 코드, 버퍼 처리(`ilibx.h`)와 ilibx-rust API
- 코어 로직(ilibx-core)의 내부 구조: 포맷, 달력, 시간대, 복수형, 로케일 데이터 조회
- 데이터 파일 `locale.bin`의 형식과 생성 도구(datagen), 덤프 도구(ilibx-dump)
- 런타임 동작(mmap 로딩, 로케일 체인 조회)의 시퀀스
- 저장소·패키지 구조, 배포·패키징 세부, 테스트·CI 구조
- 기능 요구사항·품질 속성의 추적과 테스트, HLD 제약을 지키는 구현 규칙

**제외**

- 목표, 제약, 요구사항 정의, 시스템 경계, 주요 설계 결정 (HLD에서 다룸)
- HLD §1.2에서 프로젝트 밖으로 둔 항목

### 1.3 문서의 구성

| 장 | 제목 | 내용 |
|---|---|---|
| 1 | 문서 설명 | 목적, 범위, 구성, 용어 |
| 2 | HLD와의 관계 | HLD 항목별로 이 문서에서 세부를 다루는 곳 |
| 3 | 요구사항 추적 | FR·QA별 LLD 절, 테스트 시나리오, 벤치마크 |
| 4 | 구현 규칙 | HLD 제약을 코드와 CI에서 지키는 방법 |
| 5 | 상세 설계 | 정적(모듈), 동적(C&C: Component & Connector), 물리(배치) 관점, 인터페이스와 데이터 형식 |
| 6 | 미결 사항 | 세부 수준에서 정하지 않은 항목 |
| 7 | 참고 자료 | 참고 문서 |

§5의 관점 구성은 [LLD_flutter_ilib](https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md)의 아키텍처 설계 장을 따른다. 다만 ilibx는 C ABI가 앱과의 계약이고 데이터 파일 형식도 직접 정의하므로, §5.4(인터페이스 명세)와 §5.5(데이터 형식)를 더했다. flutter_ilib LLD의 FMEA 리뷰와 제품군 고려 사항 장은 두지 않는다.

### 1.4 용어와 정의

[HLD §1.4](HLD_ilibx.md#document-descriptions)의 용어를 그대로 쓰고, 이 문서에서 추가로 쓰는 용어는 다음과 같다.

| 용어 | 설명 |
|---|---|
| 문서 (document) | `locale.bin` 안에서 원본 JSON 파일 하나에 해당하는 값 트리 (`root`, `ko`, `und-KR` 등) |
| 로케일 체인 | 한 로케일의 데이터를 찾을 때 거치는 문서 목록 (root → lang → … → lang-script-region) |
| 값 참조 | `locale.bin`에서 값 하나를 가리키는 32비트 정수 (하위 3비트 종류 + 29비트 값·위치) |

<a id="hld-relation"></a>
## 2. HLD와의 관계

| HLD 항목 | 이 문서 |
|---|---|
| §3.1 제약 (BC, TC) | §4 구현 규칙 |
| §3.2 기능 요구사항 (FR) | §3.1 요구사항 추적 |
| §3.3 품질 속성 (QA) | §3.2 품질 속성 테스트 |
| §5.1 구성 요소 | §5.1 정적 관점 |
| §5.2 실행 흐름 | §5.2 동적 관점 |
| §5.3 배치 | §5.3 물리 관점 |
| §5.4 외부 인터페이스 원칙 | §5.4 인터페이스 명세, §5.5 데이터 형식 |
| §7 미결 사항 | §6 미결 사항 (번호를 함께 씀) |

이 문서의 내용이 HLD와 어긋나면 HLD를 먼저 고친 뒤 이 문서를 맞춘다.

<a id="requirements-traceability"></a>
## 3. 요구사항 추적 (Requirements Traceability)

### 3.1 기능 요구사항

기능 요구사항의 정의는 [HLD §3.2](HLD_ilibx.md#architectural-drivers)에 있다. Native API의 세부 범위가 확정되지 않아(HLD §7 #1) 테스트 시나리오는 TBD다.

**[표 3-1]** 기능 요구사항 추적

| 그룹 | ID | LLD 절 | 테스트 시나리오 |
|---|---|---|---|
| 데이터 로딩 | FR1-1 | §5.2.2, §5.2.7 | TBD |
| | FR1-2 | §5.2.3 | TBD |
| | FR1-3 | §5.2.1, §5.4 (§6 #23) | TBD |
| | FR1-4 | §5.2.5 | TBD |
| | FR1-5 | §5.2.7 | — |
| 로케일 | FR2-1 | §5.1.2 | TBD |
| | FR2-2 | §5.1.2, §5.5 | TBD |
| 로케일 정보 | FR3-1 | §5.1.2 | TBD |
| 날짜 포맷 | FR4-1 | §5.2.4 | TBD |
| | FR4-2 | §5.2.4 | TBD |
| | FR4-3 | §5.2.4 | TBD |
| | FR4-4 | §5.2.4 | TBD |
| 달력 | FR5-1 | §5.1.2 | TBD |
| | FR5-2 | §5.1.2 | TBD |
| | FR5-3 | §5.1.2, §5.4 | TBD |
| 시간대 | FR6-1 | §5.1.2 | TBD |
| | FR6-2 | §5.2.1 | TBD |
| | FR6-3 | §5.1.2 | TBD |
| 숫자 포맷 | FR7-1 | §5.2.6 | TBD |
| | FR7-2 | §5.2.6 | TBD |
| | FR7-3 | §5.2.6 | TBD |
| 통화 | FR8-1 | §5.1.2 | TBD |
| 기간 포맷 | FR9-1 | §5.2.6 | TBD |
| | FR9-2 | §5.2.6 | TBD |
| | FR9-3 | §5.2.6 | TBD |
| 국가 | FR10-1 | §5.1.2 | TBD |
| 스크립트 | FR11-1 | §5.1.2 | TBD |
| 대소문자 | FR12-1 | §5.1.2 (§6 #8) | TBD |
| 버전 | FR13-1 | §5.4, §5.5 | TBD |
| C ABI | FR14-1 | §5.4 | TBD |
| | FR14-2 | §5.4 | TBD |
| | FR14-3 | §5.4 | TBD |
| Rust 앱 | FR15-1 | §5.4 | TBD |
| 데이터 도구 | FR16-1 | §5.2.8 | TBD |
| | FR16-2 | §5.2.8, §5.5 | TBD |

### 3.2 품질 속성 테스트

품질 속성의 시나리오는 [HLD §3.3](HLD_ilibx.md#architectural-drivers)에 있다. 목표값과 측정 절차는 TBD다(HLD §7 #15).

**[표 3-2]** 품질 속성 테스트 케이스

| ID | 테스트 케이스 | 측정 방법 |
|---|---|---|
| QA01 | TC-QA01 | TBD |
| QA02 | TC-QA02 | TBD |
| QA03 | TC-QA03 | TBD |
| QA04 | TC-QA04 | TBD |
| QA05 | TC-QA05 | §4 |
| QA06 | TC-QA06 | §4. 측정 도구 TBD |
| QA07 | TC-QA07 | TBD (여러 스레드에서 동시 호출하는 테스트) |
| QA08 | TC-QA08 | TBD (같은 테스트 입력을 C 테스트와 ilibx-rust 테스트로 실행. 테스트 입력과 기대값을 가져오는 방식은 §6 #16) |
| QA09 | TC-QA09 | 코드 리뷰에서 OS별 코드가 플랫폼 패키지에만 있는지 확인한다. ilibx-core, ilibx-ffi, 언어 바인딩에는 OS별 코드를 두지 않는다. 구체적인 확인 방법은 §6 #23과 함께 정한다 |
| QA10 | TC-QA10 | 모듈 목록, 로케일 목록, 커스텀 데이터를 바꿔 만든 `locale.bin`에 바뀐 내용이 들어 있는지 확인한다. 확인 방법은 TBD |
| QA11 | TC-QA11 | §4 |

#### 3.2.1 벤치마크 테스트 케이스

TBD.

<a id="implementation-rules"></a>
## 4. 구현 규칙 (Implementation Rules)

HLD의 기술 제약을 코드와 CI에서 지키는 방법이다. 제약 자체는 [HLD §3.1](HLD_ilibx.md#architectural-drivers)에 있고, 이 표에는 HLD에 없는 추가 규칙과 확인 방법만 적는다. CI 설정은 `.github/workflows/ci.yml`에 있다.

**[표 4-1]** 구현 규칙

| 근거 | 추가 규칙 | 확인 방법 |
|---|---|---|
| TC01 | — | CI에서 `cargo deny check`(`deny.toml`의 금지 목록)와 `scripts/check-no-icu.sh`(이름 접두어 검사), `readelf -d`로 `libilibx.so`가 `libicu*`를 참조하지 않는지 확인 |
| TC03 | `libilibx.so`는 soname `libilibx.so.1`을 가진다 | CI에서 `readelf -d`로 SONAME 확인 |
| TC04 | ilibx-rust의 의존 그래프에 ilibx-core, ilibx-ffi, 플랫폼 패키지가 없어야 한다. `Cargo.toml`의 직접 의존뿐 아니라 다른 crate를 거친 간접 의존도 포함한다 | 코드 리뷰로 확인. 자동 검사 방법은 TBD (예: `cargo tree -p ilibx-rust`로 전체 그래프 확인) |
| TC05 | — | CI에서 OS 없는 대상(`thumbv7em-none-eabi`)으로 ilibx-core를 빌드 |
| TC05 | 나중에 alloc을 걷어낼 때 고칠 범위가 코어 내부로 좁혀지도록 세 가지를 지킨다: 결과는 호출자 버퍼에 쓴다, 데이터는 `locale.bin`에서 복사하지 않고 빌려 쓴다, alloc은 중간 계산에만 쓴다 (HLD AD04) | 코드 리뷰 |
| TC06 | edition 2024의 unsafe 규칙(`#[unsafe(no_mangle)]`, `unsafe extern "C"`, `unsafe fn` 안의 `unsafe {}`)을 따른다. 참고로 1.85는 edition 2024와 MSRV를 고려하는 resolver(v3)를 쓸 수 있는 최소 버전이며, `c"..."` 리터럴, `offset_of!`, `&raw` 포인터, `unsafe extern` 같은 FFI 관련 기능을 포함한다 | `rust-toolchain.toml`로 1.85.0을 고정하고 CI의 모든 작업을 1.85.0으로 실행 |
| TC08 | — | CI에서 `--locked`로 빌드·테스트 |
| TC09 | — | 코드 리뷰 |
| QA05 | `unsafe`는 C ABI 경계(ilibx-ffi, ilibx-rust)와 플랫폼 패키지의 mmap·OS 호출에만 둔다 | 코드 리뷰로 확인. 자동 검사 방법은 TBD |
| QA06 | — | CI에서 커버리지 측정. 도구와 기준값 TBD (HLD §7 #15) |
| QA07 | 전역 가변 상태는 한 번만 수행하는 데이터 매핑 초기화와, 두기로 한다면 체인 전역 캐시(§6 #13)만 두고, 둘 다 동기화한다. 시스템 시간대는 재진입 가능한 함수(`localtime_r` 등)로 읽는다 | 코드 리뷰 |
| QA11 | 같은 soname 안에서 기존 C 함수를 바꾸거나 지우지 않는다. 지원 중단(deprecated)한 함수도 다음 메이저 버전(0.x에서는 soname을 올리는 다음 마이너 버전) 전까지 남겨 둔다(HLD §5.4) | TC03의 SONAME 확인. 공개 심볼 목록을 이전 릴리스와 비교하는 자동 검사 방법은 TBD |

<a id="detailed-design"></a>
## 5. 상세 설계 (Detailed Design)

### 5.1 정적 관점 (Static Perspectives)

#### 5.1.1 1차 분해 다이어그램

1차 분해(패키지 네 개와 도구 두 개), 요소별 책임, 의존 규칙은 [HLD §5.1](HLD_ilibx.md#architecture-design)에 있다. 패키지별 세부(crate-type, 도구·테스트 구성)는 TBD다.

#### 5.1.2 2차 분해 다이어그램 (ilibx-core 내부)

TBD. 구현하면서 채운다.

검토 중인 안: 달력 간 변환은 flutter_ilib처럼 Rata Die / Julian Day를 거친다(FR5-2).

#### 5.1.3 저장소 구조

TBD. 패키지 네 개를 한 저장소에 두는 것 외에는 정하지 않았다.

### 5.2 동적 관점 (Dynamic Perspectives)

#### 5.2.1 런타임 구성 요소

호출 흐름과 연결 책임은 [HLD §5.2](HLD_ilibx.md#architecture-design)에 있다. 데이터 로딩, 값 변환, 오류 처리, 스레드 안전성 등 세부 동작은 TBD.

검토 중인 안: 시스템 시간대(`local`)는 ilibx-linux가 libc `localtime_r`로 얻거나 `/etc/localtime`(TZif)을 직접 읽는다(FR6-2).

호출자가 로케일을 주지 않았을 때 쓰는 시스템 로케일(FR1-3)을 얻는 방법은 §6 #23에서 정한다.

검토 중인 안: 플랫폼 패키지는 따로 지정하지 않으면 빌드 대상 OS로 고르며, Linux(webOS, Ubuntu)에서는 ilibx-linux를 쓴다. 맞는 패키지가 없으면 빌드가 실패하게 한다(§6 #23).

#### 5.2.2 초기화 시퀀스

TBD. 구현하면서 채운다.

검토 중인 안: API를 처음 호출할 때 `locale.bin`을 매핑하고 헤더(매직 넘버, 형식 버전)를 검사한다(FR1-1). 앱이 초기화 함수를 호출하게 할지는 §6 #22, CRC 검사 여부는 §6 #5.

#### 5.2.3 로케일 변경 시퀀스

TBD. 구현하면서 채운다. 전역 현재 로케일은 두지 않으며, 로케일이 바뀌면 앱이 객체를 새로 만든다(FR1-2).

#### 5.2.4 날짜 포맷 시퀀스

TBD. 구현하면서 시퀀스 그림과 단계 표를 채운다.

#### 5.2.5 로케일 데이터 조회

TBD. 조회 방식을 정한 뒤 채운다.

검토 중인 안: 로케일 체인을 따라 구체적인 데이터부터 찾는다(FR1-4).

#### 5.2.6 숫자·기간 포맷

TBD. 구현하면서 시퀀스 그림과 단계 표를 채운다.

#### 5.2.7 매핑 상태

TBD. 구현하면서 채운다.

검토 중인 안: 매핑은 프로세스가 끝날 때까지 유지하고 해제하지 않는다(FR1-5).

#### 5.2.8 데이터 생성 파이프라인 (빌드 시점)

TBD. 구현하면서 채운다.

검토 중인 안: JSON을 읽어 중복된 데이터를 제거한 뒤 `locale.bin` 형식으로 변환해 저장한다(FR16-1).

검토 중인 안(개발·테스트용): 테스트에 필요한 로케일과 그 상위 로케일만 담은 작은 `locale.bin`을 처음부터 생성한다. 전체 생성과 같은 코드를 쓰므로 캐시나 부분 갱신을 따로 관리하지 않는다. CI에서는 전체 `locale.bin`도 생성해 검사한다(§6 #22).

### 5.3 물리 관점 (Physical Perspectives)

TBD. 배치 방향은 [HLD §5.3](HLD_ilibx.md#architecture-design)에 있고, 배포·패키징 세부는 정하지 않았다.

`locale.bin`의 위치: Linux에서는 `/usr/share/ilibx/locale.bin`이다(HLD TC03).

공유 확인 방법: 앱의 동적 의존(NEEDED)에 `libilibx.so.1`이 있는지, 앱에 코어 심볼이 없는지, 여러 앱이 같은 `.so`와 `locale.bin`을 매핑하는지 본다. `locale.bin`을 뺀 나머지는 `scripts/poc-check-sharing.sh`로 확인한다.

### 5.4 인터페이스 명세 (C ABI)

TBD. C 함수 설계 원칙(생성·사용·해제, UTF-8, 호출자 버퍼, 숫자 오류 코드, 콜백 없음)과 호환성 규칙은 [HLD §5.4](HLD_ilibx.md#architecture-design)에 있다.

### 5.5 데이터 형식 (`locale.bin`)

TBD. 구현하면서 채운다.

검토 중인 안: 헤더에 원본 정보(데이터 원본 버전, CLDR 버전, 생성기 버전)를 둔다(FR13-1).

<a id="open-issues"></a>
## 6. 미결 사항 (Open Issues)

미결 사항 번호는 이 문서와 [HLD §7](HLD_ilibx.md#open-issues)이 함께 쓴다. 이 표에는 세부 수준 항목만 두고, #1, #15, #18, #20, #21은 HLD에 있다.

| # | 내용 | 관련 절 |
|---|---|---|
| 2 | 생성기 구현 언어 (Rust / Python) | §5.2.8 |
| 3 | 생성 시점 (빌드할 때 / 릴리스할 때) | §5.2.8 |
| 4 | 키 번호 폭 (u16 / u32) | §5.5 |
| 5 | 매핑할 때의 CRC32 검사 여부 | §5.2.2 |
| 6 | `locale.bin`이 없거나 깨졌을 때 처리 | §5.2.2, §5.2.7 |
| 7 | `locale.bin`에 포함할 데이터의 범위. 현재 기준은 필요한 모듈만 선별한 flutter_ilib의 모듈 목록(`data/assemble/ilib-inc.js`)이다. Native API 범위와 MCU 지원 여부에 따라 추가로 제외할 데이터를 정한다 | FR16-1, HLD §7 #1, #18 |
| 8 | 대소문자 변환 방식 | FR12-1 |
| 9 | libm 삼각함수 결과와 iLib JS 결과의 일치 여부 | FR4-2 |
| 11 | 핸들의 스레드 안전성 보장 범위 (`Send`/`Sync`) | §5.2.1 |
| 12 | C 함수 목록, 오류 코드, 버퍼 부족 처리 | §5.4 |
| 13 | 체인 전역 캐시 도입 여부 | §5.2.4 (TBD) |
| 16 | 데이터 원본·기대값을 저장소에 가져오는 방식. iLib JS 테스트(기준)와 flutter_ilib 테스트(보조, webOS 예외)에서 입력과 기대값을 뽑아 ilibx 결과와 대조하는 방법도 함께 정한다 | §5.1.3, HLD BC02 |
| 22 | 초기화 함수 유무: 앱이 API를 쓰기 전에 초기화 함수를 호출해야 하는지, "준비 완료" 상태를 두는지. 개발·테스트 중 기본 위치가 아닌 `locale.bin`을 쓰는 방법(초기화 함수의 경로 인자, 환경 변수 등)도 함께 정한다. 개발·테스트 중 로케일 데이터나 조회 로직을 조금 바꿀 때마다 `locale.bin` 전체를 다시 생성하지 않아도 되어야 하며, 이를 위한 방법도 정한다 | FR1-1, §5.2.2, §5.2.8, §5.3 |
| 23 | 플랫폼 계층(`ilibx-<platform>`)의 인터페이스: 시스템 시간대와 오프셋, `locale.bin`의 위치와 매핑, 시스템 로케일 등을 ilibx-ffi에 제공하는 형태(trait, 함수 등)와 범위. webOS와 Ubuntu의 차이를 다루는 방법과, 빌드 대상에 맞는 플랫폼 패키지를 고르는 방법도 함께 정한다. 시스템 로케일은 webOS에서 사용자의 로케일을 얻는 방법과, 시스템 로케일을 읽지 못했을 때 쓸 로케일(iLib JS는 `en-US`), 시스템 로케일을 읽는 시점(객체를 생성할 때마다 또는 처음 한 번. iLib JS는 처음 읽은 값을 계속 쓴다)도 정한다 | FR1-3, §5.2.1, HLD §5.1, QA09 |

<a id="references"></a>
## 7. 참고 자료 (References)

| 자료 | 링크 |
|---|---|
| HLD ilibx | [HLD_ilibx.md](HLD_ilibx.md) |
| flutter_ilib | https://github.com/iLib-js/flutter_ilib |
| LLD flutter_ilib | https://github.com/iLib-js/flutter_ilib/blob/develop/doc/design/LLD_flutter_ilib.md |
| iLib | https://github.com/iLib-js/iLib |
| CLDR | https://cldr.unicode.org/ |
