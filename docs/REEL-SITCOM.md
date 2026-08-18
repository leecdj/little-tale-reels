# REEL-SITCOM — 밀리네 동네 시트콤 문법 (SC 형식의 권위)

> 신설 2026-08-19 (ADR-0037). F1~F3 은 `REEL-GRAMMAR.md`, **SC(시트콤) 편은 이 문서가 권위다.**
> 사용자 지시: *"드라마 작가들이 시나리오 하는 방식·구조를 리서치하고 스토리 엔지니어링
> 기법을 이식해서 항상 대본을 짜라. 구조적으로."* — 그래서 기법이 **계약(S52~S54)으로 강제**된다.

## 1. 비트 시트 — 7컷 = 6비트 (기계가 본다 · S52)

모든 SC 컷은 `beat` 필드를 갖는다. 순서도 계약이 본다.

| 비트 | 컷 수 | 무엇 | 작법 근거 |
|---|---|---|---|
| `setup` | 1 | **평화 + 계획.** 화자의 «오늘은 이럴 것이다»가 서는 컷. 웃음의 낙차는 여기서 벌어둔 높이만큼 나온다 | SREP 의 SET-UP |
| `trigger` | 1 | **사건 발화.** 계획이 처음 어긋나는 순간. 훅 컷과 겸할 수 있다 | SREP 의 REVEAL |
| `esc` | 1~2 | **격화.** 같은 문제가 **같은 방향으로 더 크게.** 두 번이면 룰 오브 쓰리의 «패턴 두 번 세우기»가 된다 | 격화는 새 문제가 아니라 같은 문제의 증폭이다 |
| `turn` | 1 | 🔴 **반전.** 세워둔 패턴이 **부서지는** 컷 — 예상 밖이되 돌아보면 논리적이어야 한다. 기승전결의 «전». **이 컷이 없으면 시트콤이 아니라 상황 나열이다** | 룰 오브 쓰리의 3번째 · kishōtenketsu 의 ten |
| `button` | 1 | **버튼.** 마지막 펀치이자 관계의 한 컷. 🔴 **교훈 문장 금지**(S53) — 시트콤은 처방하지 않는다 | 모든 장면은 버튼으로 닫는다 |

- 훅 규칙(0.5초 화면 변화·S41 훅 강도)은 그대로다 — 보통 `trigger` 의 그림을 훅으로 세운다.
- `turn` 은 **그림으로 보여야** 한다. 자막으로 설명하는 반전은 반전이 아니다 (삽질 방지 규칙 ⑦).
- 착지(`landing`)는 `button` 이 겸한다. 열린 착지 카드 규칙은 SC 에선 안 쓴다 — 시트콤은
  질문이 아니라 **다음 편**으로 연다 (CTA R5).

## 2. 개그 장치 — 대본마다 최소 1개 (작가가 고르고, 어느 것인지 `meta.gag` 에 적는다)

| 장치 | 규칙 | 예 |
|---|---|---|
| **룰 오브 쓰리** | 두 번 같은 패턴 → 세 번째에 부순다. `esc` 2컷 + `turn` 이 그 구조다 | 밀리 드러눕기 → 엄마 협상 → **토리도 드러눕기** |
| **콜백** | 앞 컷의 사물·대사가 끝에서 다른 의미로 돌아온다. **한 편에 1회** | setup 의 «계획 목록»이 button 에서 구겨져 있다 |
| **아이러니 낙차** | 말과 그림이 반대다 — 자막 «괜찮았다» + 그림은 아수라장 | parent 속마음 편의 기본기 |
| **고정 성격 개그** | 토리 = 반대→참여 · 오냐 할머니 = 부모의 «안 돼» 뒤 «오냐~». 캐릭터 성격을 편마다 새로 짓지 않는다 | `brand/assets/character/README.md` 가 정본 |

## 3. 화자와 대사 (ADR-0033 그대로 + SC 추가 규칙)

- `meta.speaker` = child | parent. 시트콤도 **한 편에 목소리 하나**다.
- parent 편 속마음은 **관찰이 아니라 반응**으로 쓴다 — «밀리가 드러누웠다»(중계) ❌,
  «계획이 여기서 끝났다»(반응) ✅. 중계는 그림이 이미 하고 있다.
- 아이 대사는 인용(«») 으로만 들어간다 — 화자가 부모여도 아이 말은 인용으로 산다.
- 유머의 금지선: 아이를 조롱하지 않는다. **웃음의 대상은 언제나 상황과 어른**이다 (구매자 = 부모).

## 4. 리텐션 공학 (실측·리서치 근거 → 기계 배선)

| 기법 | 우리 배선 |
|---|---|
| 훅 0~3초 + 화면 변화 0.5초 | 기존 S6·커버 1프레임 (ADR-0032) 그대로 |
| **패턴 인터럽트 2~3초** | 자막 줄 = 2.2초 상한(LINE_MAX_SEC) + 점프컷(S42) + 효과음(ADR-0034) — 이미 배선돼 있다 |
| **중간이 완주를 정한다** | 비트 시트가 그 답이다 — `esc`→`turn` 이 중간 이탈 구간(8초 부근)을 지난다 |
| 무음 시청 | 자막 1종 T11 그대로 |
| 심리스 루프 | `button` 그림을 `setup` 과 같은 구도로 잡으면 루프가 된다 — 권장, 강제 아님 |

## 5. 길이 (S47 · TOTAL_MAX["SC"] = 45.0)

실측 근거: 2026-08-19 수집분(`data/shorts/2026-08-19-육아-만화.json`)에서 공감 코미디 축
상위 3편이 **43·35·43초**다. 상한 45초는 그 실측의 바로 위다. 하한은 없다(K15).

## 6. 편성 (ADR-0037)

- SC 는 **별도 파일럿 트랙**이다 — F-로테이션(S12)·화자 로테이션(S46)에서 제외된다.
  파일럿 3편의 완주·공유 실측이 나오기 전에는 편성 비중을 정하지 않는다.
- CTA 는 **R5 연재형** 고정 — «다음 편: …» 예고. `REEL-CTA-VARIANTS.md` 참고.

## 근거 출처 (리서치 2026-08-19)

- SREP·격화: [BCG Pro — How to Structure Sitcom Scenes](https://www.comedy.co.uk/pro/inside_track/how-to-structure-sitcom-scenes/) · [Script Magazine — Every Script Deserves a Good Beating](https://scriptmag.com/features/comedy-writing-every-script-deserves-good-beating)
- 룰 오브 쓰리·콜백: [No Film School — Rule of Three](https://nofilmschool.com/rule-of-the-three) · [The Script Lab — The Rule of 3](https://thescriptlab.com/blogs/not-bloody-likely/443-the-rule-of-3/) · [Chris Head — Rule of Three, Callbacks](https://www.chrishead.com/post/2018/04/27/lesson-17-comic-analogies)
- 기승전결(ten=반전·대비 구동): [Helping Writers — Kishōtenketsu](https://www.helpingwritersbecomeauthors.com/kishotenketsu-story-structure/)
- 리텐션(훅 0-3초·패턴 인터럽트 2-3초·중간이 완주를 정한다): [faceless.so — Retention Guide](https://faceless.so/blog/short-form-video-script-the-retention-guide) · [ShortSync 2026 Guide](https://www.shortsync.app/guides/create-engaging-short-form-video)
