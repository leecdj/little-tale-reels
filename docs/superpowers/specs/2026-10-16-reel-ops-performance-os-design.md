# 릴스 운영 성과 OS — AX 컨설팅 설계서 v2 (2026-10-16)

> **성격:** 설계서다. v1(같은 날 오후)은 «관제탑 = 보기»였고, 저녁에 사장님이 요구를 바꿨다 —
> 「대본까지 이 대시보드에서 제안해 주고, 거기서 내가 승인하면 그림과 영상까지 다 진행하고, 진행 상황을 보고,
> 릴스 성과를 영상과 같이 한눈에」. 그래서 **v2 는 «관제탑 = 조종간»**이다. v1 의 「새 UI 는 안 짓는다」는 뒤집었다.
> **아직 아무것도 짓지 않았다.** §6 의 결정이 오면 짓는다.
> **방법:** 레포 실측 + Buffer·시트·제품 admin 직접 조회 + Meta 공식 문서 + Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 답변(`~/.aside/u/0/sessions/2026-10-16_Bxtvqir1cUuOhyRv/artifacts/aside_답변_레포세션_2026-10-16.md` · 2026-10-16 20시).
> 숫자는 전부 실측이다. 짐작은 «추정»·«확인 필요»로 표시한다.
> **안 하는 것 하나는 그대로:** 제작 공장(대본→그림→클립→합성)은 한 줄도 안 고친다([ADR-0481](../../decisions/0481-the-operations-room.md) D1).

**목업(클릭되는 화면 · 오늘 실측 데이터):** https://claude.ai/artifact/UarPsBvP2as3DbH6FugYY4

---

## 0. 한 장

| 칸 | 내용 |
|---|---|
| 사장님이 답답한 것 둘 (ADR-0481) | ① **뭐가 나갔고 뭐가 남았는지 안 잡힌다** ② **성과가 좋은지 나쁜지 못 읽겠다** |
| 저녁에 더해진 요구 | **대시보드에서 대본을 받아 승인 → 그림·영상이 알아서 → 진행이 보이고 → 편마다 영상 옆에 성과** |
| 실측으로 확인된 병 | ① 은 **원장이 둘**(우리 로그 ↔ Buffer)이고 증인이 없어서 · ② 는 **측정 시계가 멎어서**(아침 수집 미설치 · 원장 전수 10-05 값 · 그 뒤 나간 편이 표에 없음 — **계정 1위 N 조회가 원장 밖**) |
| 오늘 사고 | EP.34 「아빠죽어」가 14:14 · 14:45 두 번 발행 — **사장님이 Buffer 에서 직접 publish 를 누르신 것**(확인 · `sharedNow:true`). 옛 글은 지워졌고 새 글만 살아 있다. 뿌리는 **재업로드 때 옛 글을 안 지운 것**(§2-3) |
| 제안 한 줄 | **편 하나에 상태 한 칸** · **Buffer 가 발행의 유일한 증인** · 하루 세 번 기계가 대조 · 그리고 **조종간 한 장**(제안함 · 진행판 · 성과판)에서 승인하면 맥의 러너가 공정을 돌린다 |
| 역할 분담 (Aside 와 합의) | **레포 = 원장 · 실행 · 조종간**, **Aside = 보기 + 캡처 손**. 계약은 `data/episodes.json` 하나(§3-7) |
| 인스타 API | 연결 **진행 중** — Meta 앱 「LittleTale」에 인사이트 권한까지 넣고 테스터 초대까지 갔다. **사장님이 @littletale.kids 로 로그인해 수락**하면 토큰이 나온다(§2-6) |
| 사람 자리 | 승인 셋(대본 · 그림 · 완성본) + 적재(=승인) **그대로**. 사라지는 것 = 슬롯 세기 · 큐 대조 · 수집 · 브리핑 · 캡처 묶기 · 보관. 남는 손 = **릴스별 팔로우 캡처뿐**이고 그마저 API 확인 뒤 사라질 수 있다 |
| 성공 판정 | §7 — 아침 브리핑 7일 연속 · 중복 발송 0 · 「뭐가 나갔나」 한 탭 · 팔로우 빈칸 73%→20% · 가설 3개 판정 · 조종간에서 승인한 편이 사람 손 없이 완성본까지 |

---

## 1. 왜 지금인가

- **12-31 첫 결제**가 판정선이다(ADR-0481 · **D-76**). 릴스 1순위 행동은 **제품 유입**(2026-10-12 확정)인데 **그 칸이 63편 전부 비어 있다**(`profile_visits` null 63/63).
- 제작 공장은 무겁게 돈다 — 스크립트 291 · `check-storyboard.py` 6,416줄 · `ship-check.sh` 1,430줄 · 살아 있는 ADR 95 · 보관 202. **손이 드는 곳은 공장 밖(발행·측정·판정·시작)이다.**
- 최근 3일(10-14~16) 커밋 42건 중 「사장님 지적·지시·확정」 7건 — 두 편에 사장님 하루가 들어갔다. **운영 손은 0 이어야 그 시간이 제작 판단으로 돌아온다.**

---

## 2. As-Is — 지금 실제로 어떻게 일하나 (실측)

### 2-1. 한 편의 생애 (`docs/REEL-MASTER.md` §4)

```
원장 읽기 ─ 주제 ─ 대본 ─ 계약(❌61) ─ 👤게이트① ─ 그림 ─ 👤게이트①-B ─ approve-scenes
  ─ 클립(Kling·minimax) ─ 음성 ─ 프레임 ─ 합성 ─ 🤖ship-check ─ 캡션 v7 ─ 🤖A29~33
  ─ 👤게이트② ─ 👤버퍼 적재(=승인) ─ 보관함 ─ push ─ PR ─ 머지
  ─ ⏰ Buffer 19:00 KST 발행 ─ … ─ 🤖collect-ig-metrics (아침) ─ 원장 ─ rank/diagnose
```

| 자리 | 누가 | 지금 |
|---|---|---|
| 게이트 ① 대본 · ①-B 그림 · ② 완성본 | 👤 | 산다. 브랜드 판단 — 없애지 않는다 |
| 버퍼 적재 = 승인 (ADR-0186) | 👤 | 산다. 뒤의 보관→push→PR→머지는 기계 |
| **공정 시작**(「이 대본으로 가자」 뒤 명령 치기) | 👤 세션 | **채팅으로 세션에 시킨다** — 폰에선 못 한다 |
| 슬롯 계산 | 🤖 `next-slot.py` | 산다 |
| **발행** | ⏰ Buffer | 산다 |
| **발행됐나 확인** | — | **없다.** `posted.log` 비어 있음 · `data/log.jsonl` 8/27 에 멎음 |
| 성과 수집 | 🤖 `collect-ig-metrics.py` | 있다. **안 돈다**(§2-4) |
| 팔로우 · 프로필 방문 | 👤 캡처 → `log-insight.py` | Buffer 가 안 준다. Aside 위임 문서는 **처리된 적 없다**(Aside 답 15) |
| 판정 | 🤖 `rank-performance` · `reel-diagnose` · `score-rules` · `room.py perf` | 산다. 입력이 낡았다 |

### 2-2. 사람 시간 회계

| 손 | 편당 | 왜 사람인가 | 기계가 할 수 있나 |
|---|---|---|---|
| 대본 읽고 고치기 (①) | 5~10분 + 왕복 | 「재미있는가」 | ❌ 남긴다 — **화면에서 한 번 탭으로** |
| 그림 승인 (①-B) | 2~5분 + 재굽기 | 덮어쓰기라 되돌릴 수 없다(9-20 지시) | ❌ 남긴다 — 화면에서 |
| 완성본 승인 (②) | 2분 + 지적 왕복 | 대외 노출물(P8) | ❌ 남긴다 — 화면에서 |
| 버퍼 적재 | 1분 | 승인 신호(ADR-0186) | ❌ 남긴다 — 화면의 한 버튼 |
| **공정 시작 명령** | 매 단계 | — | ✅ **승인이 곧 시작이어야 한다** (러너 §3-8) |
| **슬롯 세기 · 겹침** | 2~5분 | — | ✅ 있다. 사람이 다시 세다 겹친 전례 |
| **「나갔나」 확인** | 가끔 | 원장이 없다 | ✅ Buffer `status·sentAt·sharedNow` |
| **성과 보기** | 「못 읽겠다」 | 수집이 안 돈다 | ✅ `room.py morning` — 설치만 빠짐 |
| **캡처** | 편당 1분 × 빈 편 | 인스타 앱만 준다 | 🔺 **API 가 주면 0** (§2-6) |
| EP 번호 · 보관함 · 매핑표 | 수시 | — | ✅ 기계 자리인데 어긋나 있다 |

### 2-3. 🔴 원장이 둘이고 증인이 없다 — 그리고 오늘 그 자리에서 사고가 났다

`output/queued.log`(우리 적재 로그) ↔ Buffer 실물, 2026-10-16 18:50 KST:

| 편 | 우리 로그 | Buffer 실물 |
|---|---|---|
| EP.34 아빠죽어 · 글 ① (`6ad0feaf…` · 10-16 01:26 생성) | 10-17 19:00 예약 | **`sent` 14:14** · `sharedNow:true` |
| EP.34 아빠죽어 · 글 ② (`6ad1b856…` · 14:38 생성 · 붉은 간판 재업로드) | 10-17 19:00 예약 | **`sent` 14:45** · `sharedNow:true` |
| EP.35 엄마싫어 (`6ad0ff1a…`) | 10-18 19:00 예약 | `scheduled` 10-18 19:00 ✅ |

**경위(확정 · 2026-10-16 20:30 사장님):** 둘 다 **사장님이 Buffer 에서 직접 publish 를 누르신 것**이다. Aside 도 스크립트도 아니다(우리 스크립트엔 «지금 공유» 경로가 없고, Aside 작업 기록에도 없다).
**뿌리 원인 둘:**
1. **재업로드가 옛 글을 안 지웠다.** 세션이 붉은 간판 판을 **새 글로** 올렸는데(14:38) 옛 글(01:26)이 큐에 남았다. 같은 편이 둘 있으면 사람은 둘 다 누른다. `REEL-MASTER.md` §7 「새로 잡고 → Buffer 에 물어 확인 → **옛것 삭제**」는 규칙만 있고 **기계가 없다**.
2. **우리 로그는 Buffer 를 안 본다.** `next-slot.py` 는 10-17 19:00 을 「빈 자리」라 했고(Buffer 기준 맞다) 우리 로그는 「찬 자리」라 했다. 두 원장이 다른 답을 하는 게 「뭐가 나갔고 뭐가 남았는지 안 잡힌다」의 실체다.

**지금 상태:** 글 ①의 인스타 판은 공개 조회에서 안 열린다(지워진 것으로 본다 · `verify_public` ❌) · 글 ②만 살아 있다(✅) → **인스타 중복은 없다.** 다음 아침 수집이 ①을 `gone` 으로 적고 `attempts[]` 에 둘 다 남긴다. **10-17(금) 19:00 자리는 비었다.**

Buffer 큐 위생: `scheduled` **1** · `draft` 10(Aside 가 자기 것 6개를 밤에 지웠다 · 남은 9개는 9/26~9/30 카드뉴스 8 + 릴스 1 — **Aside 것 아님, 승인된 적 없음** · 10/17 자녀장려금 1 은 Aside 레인 · 사장님 결정 대기).

### 2-4. 측정 시계가 멎었다

| 장치 | 설계 | 실물 (2026-10-16) |
|---|---|---|
| 운영실 아침 작업 (`ops/room.py morning` · launchd 07:00) | ADR-0481 D5 | **❌ 안 걸려 있다.** 마지막 브리핑 ≈10-07. 다리(시트 5탭 · 제품 admin)는 `ping` ✅ — **엔진은 멀쩡, 시계만 빠짐** |
| 성과 원장 `data/insights/` | 매일 자란다 | **63편 전수 `measured_at` = 10-05.** 그 뒤 나간 **5편이 원장에 없다** — 그중 「아빠한테웃기」 **조회 N · 도달 N · 공유 N**(계정 1위 · 2위의 4배). 11일 낡은 표로 주제를 고르고 있었다 |
| cron 4개 | 월07 weekly · 09 create · 월~금20 remind · 21 publish | **릴스에 기여 0.** weekly·create 즉시 `exit 0` · publish 는 매일 21:00 「자격증명 없음 → 보류」 · remind 는 20:00 인데 릴스는 19:00 |
| 팔로우 · 프로필 방문 | 앱 캡처 | 공개 46편 중 팔로우 빈칸 **33** · 프로필 방문 **N/46** · 체류 빈칸 다수 |
| 편별 변수 라벨 (Content OS Phase 1) | `meta.test_variable` → 원장 | 대본엔 있다(EP.34 `hook` · EP.23 `topic` · EP.18 `payoff_wording`). **원장엔 0/63** — 수집기가 안 나른다. 「어느 변수가 움직였나」를 **원리적으로 못 묻는다** |
| EP 번호 = 원장의 키 | 유일 | **겹침 15건** |
| Buffer 글 ↔ 편 매핑 | `MANUAL_MAP` | **실패 10건** |
| 결정함 `office/decisions` | CEO 가 채운다 | 9월 미결 **4건** |
| 콘텐츠 규칙 원장 | 가설 10 상한 | **HYPOTHESIS 10/10 꽉 참** · CONFIRMED 2 · REJECTED 6 · 이식 규칙 판정완료 0 |
| 제품 다리 | `?src=igbio` → `admin_source_stats` | 링크 ✅. **유입 858건 전부 other·direct** — 꼬리표가 안 잡힌다(제품 쪽 확인 필요) · 실결제 0 |

### 2-5. 병의 이름

| # | 병 | 증상 | 사장님 말로 |
|---|---|---|---|
| **A** | 원장이 둘, 증인이 없다 | 로그 10-17 ↔ Buffer 10-16 `sent` ×2 · 재업로드가 옛 글을 안 지움 | 「뭐가 나갔고 뭐가 남았는지 안 잡힌다」 |
| **B** | 시계가 멎었다 | launchd 미설치 · 크론 좀비 · 원장 11일 낡음 · 1위가 원장 밖 | 「성과가 좋은지 나쁜지 못 읽겠다」 |
| **C** | 관문 ③④ 가 사람 손 | 빈칸 33/46 · 46/46 | — |
| **D** | 키가 깨졌다 | EP 겹침 15 · 매핑 실패 10 · `test_variable` 0 | — |
| **E** | **시작이 사람 손** | 승인 뒤 매 단계를 채팅으로 시킨다 · 폰에선 못 한다 | 「대시보드에서 승인하면 다 진행되게」 |
| **F** | 사람 시간이 제작 재작업에 다 간다 | 2편에 지적 7회 | — (공장 몫 · 이 문서 밖) |

### 2-6. Aside 답변으로 확정된 것 (2026-10-16 20시)

| 주제 | 사실 |
|---|---|
| **인스타 API** | **토큰 없음 · 연결 전.** Meta 앱 「LittleTale」(ID 1835168604101336 · 개발 모드 · 사장님 관리자)에 Aside 가 **Instagram 로그인 방식 권한 넷**(basic · comments · messages · **manage_insights**)을 넣고 **@littletale.kids 에 테스터 초대**를 보냈다. 막힌 곳: **초대 수락·동의는 @littletale.kids 로 로그인한 브라우저**여야 하는데 지금 개인 계정이다. 수락되면 토큰(장기 60일)이 나오고 Aside 가 `.env` 에 `IG_ACCESS_TOKEN` · `IG_USER_ID` 두 줄로 적는다 |
| **API 가 주는 것** (Meta 문서 · [Media Insights](https://developers.facebook.com/documentation/instagram-platform/reference/instagram-media/insights) · [Platform insights](https://developers.facebook.com/documentation/instagram-platform/insights)) | 릴스 편별: `reach` · `views` · `saved` · `shares` · `likes` · `comments` · **`ig_reels_avg_watch_time`**(체류 관문 ② 가 전부 찬다) · `reels_skip_rate`(개발 중). 계정 일별: **`follower_count`(순증)** · **`profile_views`** · `reach`. 지연 ≤48h · 편 지표 2년 · 계정 일별 90일 보관 |
| **API 가 안 줄 가능성이 큰 것** | 편별 **`follows` · `profile_visits`** — 문서표에서 **FEED·STORY 전용**, 릴스 줄에 없다(Aside 도 같은 판독). 🔴 **연결 즉시 한 번 호출해 확인한다**(확인 스크립트 준비됨). 안 주면 **그날 순증 팔로워**를 그 편의 대리지표로 쓴다(하루 한 편 19:00 발행이라 겹침이 적다). Buffer 「Sent」 화면에 릴스 Follows 칸이 보이지만 수집기 실측은 전 편 0 — 신뢰 미확인 |
| **검수** | 자기 계정 하나만 읽는 건 **Standard Access + 개발 모드**로 **앱 검수 없이** 된다([Overview](https://developers.facebook.com/docs/instagram-platform/overview/) · [App Roles](https://developers.facebook.com/documentation/development/build-and-test/app-roles)). 🔴 `docs/AUTOMATION.md` 의 「검수 2~4주가 막는다」는 **남의 계정(Advanced Access)** 얘기였다 — 문서가 없는 제약을 만든 자리. 제한 하나: 팔로워 N 미만 계정은 연령·지역 분포가 안 나온다(지금 47) |
| **Aside 의 화면** | 정적 HTML 하나. 데이터는 Aside 스킬 폴더의 JSON 둘(`state/dashboard.json` · `state/tests.json`)을 Aside 정기 작업이 **브라우저로 Buffer·인스타 웹·/admin 을 읽어** 하루 세 번 손으로 채운다. R2 고정 주소에 올려 **제품 `/admin` «마케팅» 탭**이 띄운다. 시트도 레포 파일도 DB 도 안 읽는다 |
| **역할 분담 (Aside 추천 = 이 문서 추천)** | **레포 화면이 「승인 → 실행 → 진행」을 맡는다**(제작을 돌리는 곳이 레포라 실행 버튼도 거기가 안전). Aside 는 편별 상태를 **읽어 보여 주기만** 한다. 계약은 **`data/episodes.json`** (§3-7 · Aside 가 꼴을 적어 줬다) |
| **Buffer** | Aside 는 API 키를 안 쓰고 **브라우저로** 다룬다 — 같은 큐라 바꿀 땐 서로 알린다. 옛 영어 채널은 10/6 끊김. 🔴 **스레드 채널 ID 가 문서·스크립트에 옛 값**(`BUFFER_CHANNEL_THREADS_OLD…`)으로 남아 있다 — 현행은 `BUFFER_CHANNEL_THREADS…`(`docs/ACCOUNTS.md` · `docs/THREADS.md` · `threads-refill.py` 기본값). 스레드 발행 스크립트는 가드로 멈춰 있어 당장 사고는 없다 |
| **스레드 조회수** | 레포 원장엔 없다. Aside 장부(`littletale-threads/state/ledger.json`)에 10/4 기준선 한 번 + 매주 금요일 보고서뿐. 10/9~N 조회 N(직전 N) · 팔로워 N |

---

## 3. To-Be — 운영 성과 OS 설계

### 3-0. 원칙 여섯

1. **공장은 안 고친다.** 조종간은 공장을 **부르고** 결과를 **읽는다**(ADR-0481 D1). 공장 안의 규칙·게이트·심판은 그대로 돈다.
2. **진실은 셋이고 주인이 있다** — 제작 상태 = 편 폴더(git) · **발행 = Buffer** · 성과 = `data/insights`(+ 인스타 API). 조종간은 넷째 원장이 아니라 **대조하는 화면**이다.
3. **화면은 둘이고 역할이 다르다** — **레포 조종간**(제안함 · 진행판 · 성과판 · 승인 = 실행) · **Aside 보기 화면**(/admin 마케팅 탭 · `episodes.json` 을 읽는다). 시트·캘린더는 보조로 남긴다(ADR-0481 D2 의 「시트가 원장」은 **원장 역할을 `episodes.json` 에 넘긴다**).
4. **자율성은 되돌리기 비용으로 가른다**(D6) — 읽기·대조·시트/JSON 갱신·알림은 🟢 · 그림·클립 굽기는 **승인 뒤 자동** 🟡(돈이 나가지만 승인이 그 신호다 · 상한은 `COST.md` 월 $X) · **Buffer 를 바꾸는 것**(삭제 · 재예약 · 지금 공유)은 🔴 사람. 기계는 Buffer 에 **적재**만 한다(`publish-buffer.sh` · 승인 신호).
5. **빈칸은 0 이 아니다**(절대룰 7). 표본 5편 미만은 «모름». **중앙값 배수**(🟢 1.5× · 🔴 0.7×).
6. **사람 자리 넷은 그대로 두되 전부 한 화면 안에 둔다** — 대본 · 그림 · 완성본 · 적재. 그 밖의 손은 0.

### 3-1. 편 하나에 상태 한 칸 — «어디까지 갔나»

```
planned → scripted → script-approved(①) → pictured → pictures-approved(①-B)
  → baked → ship-checked → final-approved(②) → queued → sent → measured → judged
```

| 전이 | 증인 (이미 있는 것) | 새로 |
|---|---|---|
| → scripted | `storyboard.json` + `check-storyboard` 통과 | ❌ |
| → script-approved | 🆕 조종간 클릭 → 승인 기록(대본 해시) | ✅ `approve-script.sh`(approve-scenes 와 같은 꼴) |
| → pictured | `scenes/*.png` | ❌ |
| → pictures-approved | `approve-scenes.sh` 기록(해시) — 🆕 조종간 클릭이 이걸 쓴다 | ❌ (호출만) |
| → baked / ship-checked | `reel.mp4` · `ship-check.sh` 통과 | ❌ |
| → final-approved | 🆕 조종간 클릭 → 승인 기록 | ✅ |
| → queued | `publish-buffer.sh` → Buffer `post_id` | ❌ |
| → **sent** | 🔴 **Buffer `status=sent` + `sentAt` (+ `sharedNow`)** — 우리 로그가 아니다 | ✅ **대조기** |
| → measured | 수집기 `attempts[].metrics_at` · 게시 +3일 | ❌ |
| → judged | 세 관문 배수 | ❌ |

상태는 **계산된 값**이다 — 증인들을 읽어 매번 다시 센다. 그래서 로그가 거짓말을 못 한다. 오늘 EP.34 는 14:15 에 `sent`(예정 없던 발행 · `sharedNow`)로 찍혔을 것이고 알림이 갔을 것이다.

### 3-2. 조인 키

**슬러그 ← Buffer `post_id` ← 인스타 `shortcode`** 하나로 간다. EP 번호는 **화면 배지로만** 쓰고 조인에서 뺀다(겹침 15 · ADR-0639 「되사는 값」판정 유지). `MANUAL_MAP` 10건은 편 폴더가 있으면 매핑, 없으면 `OFF_PIPELINE`.

### 3-3. 시계 — 하루 세 번, 주 한 번 (launchd · 맥이 자면 깨어날 때)

| 시각 (KST) | 이름 | 하는 일 | 알림 |
|---|---|---|---|
| **07:00** | 아침 (있음 · 재설치) | `collect-ig-metrics --verify --duration` → 🆕 `collect-ig-insights.py`(토큰 뒤 · 계정 일별 + 편별) → `room.py perf` → `brief` → **🆕 제안함 채우기**(§3-6 ①) → `episodes.json` 내보내기 | 시트 «오늘» 한 줄 + 폰 한 줄 「대본 N편 올라왔어요」 |
| **18:30** | 🆕 발행 전 점검 | 오늘 19:00 `scheduled` 가 **정확히 1편**인가 · 에셋 1 · 캡션 🙋 · **같은 편의 다른 글이 큐에 있나** · 이번 주 빈 슬롯 | 어긋나면 폰 한 줄 |
| **19:30** | 🆕 발행 후 확인 | 19:00 글이 `sent` 인가 · `shortcode` · `posted_at` 적재 · 보관함 · **예정 없던 `sent`·`sharedNow`** | 어긋나면 폰 한 줄 |
| **5분마다** | 🆕 **러너**(§3-8) | 승인함을 읽어 다음 공정을 돌린다 | 단계가 끝날 때 진행판 갱신 |
| **월 08:00** | 주간 | 세 관문 표 · 표본이 찬 가설 · 변수 하나 · 편성 빈칸 · 결정 대기 N | 폰 한 줄 |

🔴 알림은 전부 **읽기 전용 발견**이다. 기계는 Buffer 를 안 고친다.

### 3-4. 자동화 경계 — As-Is → To-Be

| 손 | As-Is | To-Be |
|---|---|---|
| 대본 · 그림 · 완성본 승인 | 👤 채팅 | 👤 **조종간 탭 한 번** |
| 승인 뒤 공정 시작 | 👤 채팅으로 시킴 | 🤖 **러너**가 승인을 읽고 돈다 |
| 버퍼 적재 | 👤 한 명령 | 👤 조종간 버튼 → 🤖 `publish-buffer.sh --replace` |
| 슬롯 · 겹침 | 🤖 + 사람이 다시 셈 | 🤖 + 18:30 점검 |
| 나갔나 확인 | 👤 Buffer 화면 | 🤖 19:30 + 상태 열 |
| 성과 수집 · 읽기 | 🤖 꺼짐 · 👤 「못 읽겠다」 | 🤖 07:00 + 성과판 신호등 |
| 캡처 묶음 | 👤 세션이 문서로 | 🤖 자동 (필요한 칸만) |
| **캡처 찍어 적기** | 👤 | 🔺 **API 확인 뒤** — 주면 0, 안 주면 릴스별 팔로우만 주 1회 |
| EP 번호 · 보관 · 매핑 | 🤖 어긋남 | 🤖 (키를 슬러그로) |

### 3-5. 지표 — 무엇을 «좋다»고 부르나

| 관문 | 칸 | 출처 | 지금 채움 (공개 46편) |
|---|---|---|---|
| ① 도달 | `reach` · `sends` | Buffer → **인스타 API**(더 신선 · 48h 지연) | 46/46 |
| ② 체류 | `ig_reels_avg_watch_time ÷ duration` | 🆕 **인스타 API**(지금은 Buffer 가 일부만) | 12/46 → **API 뒤 46/46** |
| ③ 팔로우 | `follows ÷ reach` · 대리 = **그날 순증 팔로워**(`follower_count` day) | 👤 캡처 → 🔺 API 확인 | 13/46 |
| ④ 유입 | `profile_visits ÷ reach` · 대리 = **그날 `profile_views`** · 그리고 **`admin_source_stats(igbio)`** | 👤 캡처 → 🔺 API 일별 · 제품 admin | **0/46** · 제품 858건 전부 other |

- 보고는 **직전 5편 중앙값 대비 배수**. 원시 숫자는 판단을 못 만든다.
- 🔴 ④ 가 **가장 비어 있고 가장 중요하다** — 12-31 판정선이 여기 걸려 있다.
- `test_variable` 을 원장으로 나르면 **변수별 중앙값 비교표**(Content OS G5)가 처음 선다. 목업의 「변수별 도달 중앙값」이 그 자리다 — 지금은 `payoff_wording` n=8 만 표본이 찬다.

### 3-6. 🆕 조종간 — 한 장, 세 판 (목업 그대로)

| 판 | 보이는 것 | 사람이 하는 것 | 기계가 하는 것 |
|---|---|---|---|
| **① 제안함** | 아침에 올라온 **대본 3편**(컷별 화자 색 · 변수 · 가설 · 사건 비율 · 엄마에게 돌아오는 한 줄) + 「원장이 말하는 것」 한 줄 | **대본 승인 / 고치기(교정 책상) / 넘기기** | 07:00 에 `performance-planner` → `reel-writer` 로 3편을 쓰고 `check-storyboard`·`check-flow` 를 돌려 올린다. 승인 = `approve-script` + 러너 시작 |
| **② 진행판** | 편마다 **11단계 레일** · 지금 자리 · 다음에 사람이 할 일 · 그림이 도착하면 **컷 그림 4~6장** · 완성본이 도착하면 **영상** | **그림 승인 / 한 컷 다시 굽기** · **완성본 승인 → 적재** | 러너가 단계를 밀고 갱신 · 적재 시 `publish-buffer.sh --replace`(옛 글 삭제까지) · 발행은 Buffer · 19:30 확인 |
| **③ 성과판** | 편마다 **표지(또는 영상) 옆에 ①②③④ 관문** · 배수 신호등 · 변수 · 가설 · 인스타 링크 · 「캡처 필요」 칸 · 위에 **변수별 중앙값** | (필요하면) 캡처 숫자 넣기 | 07:00 수집 · 배수 계산 · 캡처 필요 칸 집계 |
| 머리 **「오늘」 띠** | 🔴 예정 없던 발행 · 🟡 빈 슬롯 · 🟡 시계 멎음 · 🔵 캡처 빈 편 N | — | 세 시계가 쓴다 |

🔴 **그림 승인(①-B)은 남긴다**(기본값 · 사장님 9-20 지시). 그림은 덮어쓰기라 되돌릴 수 없고 틀린 그림이 Kling 크레딧을 태운다. 대본 승인 한 번으로 영상까지 쭉 가게 하려면 **그 지시를 거두는 결정**이 먼저다(§6 Q1).

**어디에 짓나 — 두 길** (§6 Q3 · 둘 다 목업이 설계도다):

| | **A. Claude 아티팩트 + `db` 저장소** | **B. 제품 `/admin` «마케팅» 탭 + Supabase** |
|---|---|---|
| 지금 있는 것 | 목업 1장 · `db`·`assets` 능력이 이 계정에 열려 있다 · COMPANY.md §4 가 이 꼴을 설계해 뒀다 | `/admin` 이 산다 · Aside 화면이 이미 거기 뜬다 · `WWAI_SUPABASE_*` 키가 `.env` 에 있다 · 제품 KPI(RPC 4개)가 같은 화면에 있다 |
| 승인 → 러너 | 🔴 **두 다리**가 필요하다 — 페이지는 `db` 에만 쓰고, 맥의 launchd 는 `db` 를 못 읽는다 → 클라우드 루틴(10분)이 `db` ↔ 레포/시트를 **거울**질 → launchd 러너가 읽는다. 지연 ≤15분 · 실패 지점 둘 | **한 저장소** — 페이지가 Supabase 에 쓰고 맥 러너가 REST 로 읽는다(키 있음). Claude 가 사이에 안 선다. 지연 ≤5분 |
| 영상 | `assets` 능력으로 **아티팩트 안에 올려야** 보인다(외부 R2 URL 은 CSP 가 막는다) | R2 공개 URL 을 그대로 `<video>` |
| 콘텐츠+제품+매출 한 화면 | ❌ (제품 숫자는 다리를 또 놓아야) | ✅ **「운영 성과 OS 까지 같이」가 이 길이다** |
| 짓는 자리 | 이 레포 (하루~이틀) | **`wonder-words-ai` 레포** — 남의 레인. 표 둘(`marketing_approvals` · `marketing_episodes`) + 페이지 1장 + RLS. ADR 로 넘기고 그쪽 세션이 짓는다(이틀~사흘) |
| 추천 | **과도기** — 이번 주에 세워 승인·러너를 바로 굴린다 | **종착지** — 12-31 판정선을 보려면 결제·유입과 한 화면이어야 한다 |

### 3-7. 🆕 `data/episodes.json` — Aside 와의 계약 (Aside 가 적어 준 꼴 그대로)

```json
{
  "generated_at": "2026-10-16T20:00:00+09:00",
  "episodes": [
    {
      "slug": "2026-10-30-아빠죽어",
      "ep": 34,
      "band": "띠 문구 그대로",
      "status": "계획|제작 중|예약|발행|삭제",
      "planned_at": "2026-10-17T19:00:00+09:00",
      "buffer": {"post_id": "...", "status": "draft|scheduled|sent", "channel_id": "BUFFER_CHANNEL_IG_KR"},
      "posted_at": null,
      "permalink": null,
      "cover": "레포 기준 상대경로",
      "metrics": {"views": null, "reach": null, "saves": null, "shares": null, "follows": null, "profile_visits": null, "skip_rate": null, "measured_at": null}
    }
  ]
}
```

- **모르는 값은 `null`**(0 아님). `status` 는 **레포가 계산한 값**이고 Aside 는 다시 계산하지 않는다(§3-1 의 11단계를 Aside 의 다섯 낱말로 접는다 — 접는 표는 내보내기 스크립트가 든다).
- **파생물이다.** 원장이 아니다 — 매 시계가 다시 쓴다. `main` 에 커밋한다(Aside 가 로컬 `~/dev/little-tale-marketing/data/episodes.json` 을 읽는다).
- 조종간(A/B 어느 쪽이든)도 **같은 파일**을 읽는다 — 화면이 둘이어도 숫자는 한 벌이다.

### 3-8. 🆕 러너 — 승인이 곧 시작이다

```
승인함(저장소) ──5분──▶ ops/runner.sh ──▶ 편의 다음 공정 하나 ──▶ 상태 갱신 ──▶ episodes.json
```

| 승인 | 러너가 돌리는 것 | 멈추는 조건 |
|---|---|---|
| 대본 승인 | `approve-script` → `gen-scenes.sh` → 그림 도착 → **진행판에 올리고 멈춤**(①-B 대기) | Gemini 키 없음 · 안전 필터 차단(뻗은 손) |
| 그림 승인 | `approve-scenes.sh`(해시) → `gen-clips.sh` + `gen-say-clips.py` → 음성 → 프레임 → 합성 → `ship-check.sh` → **완성본을 진행판에 올리고 멈춤**(② 대기) | 크레딧 소진 · ship-check 하드 실패 · 월 상한($X) |
| 완성본 승인 | `make-caption` → `check-comment` → `next-slot.py` → `publish-buffer.sh --replace` → 보관 → push → PR → 머지 | 캡션 A29~33 반려 · 슬롯 없음 |

- **한 번에 한 공정**이다. 공장의 게이트(❌61 · ship-check 하드 · A29~33)는 러너 안에서 그대로 돈다 — 러너는 치지 않고 **부른다**.
- 🔴 **맥이 켜져 있어야 한다.** launchd 는 잠에서 깨면 밀린 걸 돌리지만 밤새는 못 돈다. 첫 2주 실측하고 빠지면 원격(폰) 경로로 넘긴다 — 그때 `USER-TASKS.md` P3(higgsfield 토큰)이 전제다.
- 되돌리기: 러너는 폴더에만 쓴다. 승인을 취소하면 다음 공정을 안 돈다. 이미 구운 그림·클립은 `_archive/` 로 치운다.

---

### 3-9. 🆕 P3 결정 보드 — 더 깊게, 더 넓게가 아니라 (2026-10-19 · 사장님 다시 쓴 프롬프트 그대로)

**목적:** 매주 한 번 「다음 편에서 바꿀 변수 하나」를 고르는 보드. 채널은 인스타(+스레드)만. 틱톡·유튜브·페북·매니챗·Firebase·Whisper 는 하지 않는다.

**원재료(요약·가공본이 아니라 원본):** ① Instagram Graph API 편별 인사이트(reach·plays·saves·shares·total_interactions·평균 시청·총 시청 시간)와
계정 일별(follower_count·profile_views·reach · `_account.json["ig_api_daily"]`) ② Meta Business Suite 인사이트 CSV(90일 · Aside 손) ③ 릴스별 **시청 유지 그래프**
캡처의 2초·5초·15초 값(API 가 안 주는 유일한 곡선 · Aside 손 → `log-insight.py --ret2/--ret5/--ret15`) ④ Buffer GraphQL 글 원본 ⑤ wonder-words-ai 가입·결제 원본
(지금은 Supabase 집계 RPC · 일별 수가 오면 `_product_daily.json`) ⑥ 편의 storyboard.json·reel.mp4.

- **D1. 시계 셋은 `cockpit-main` 에서** (Task 1 · 끝남). 원장은 거기 살고 주간 전용 작업이 main 으로 보낸다(D7).
- **D2. 판정 원장** `data/judgments/<slug>.json` — 게시 7일 뒤 편마다 자동 판정. 관문별 자: **비율(팔로우/도달 · 공유/도달 · 저장/도달)은 Wilson 95% 구간**,
  하한이 «직전 5편 중앙값»을 넘으면 이김, 상한이 못 미치면 짐, 걸치면 **모름**. **수(도달)는 중앙값 배수**(1.5배 이김 · 0.7배 짐 · §3-5). 직전 편이 5 미만이거나
  분모가 없으면 모름 — C12 의 교훈(「한쪽 표본이 몇이어야 하는가」)을 코드로. 가설의 **사전 등록 증거** = 가설이 적힌 커밋 시각(또는 `meta.proposal.at` · `.approved-script`) < Buffer `sentAt`.
- **D3. 48시간 귀속** `inflow` — 게시 뒤 48시간 창의 프로필 방문(계정 일별)·가입(제품 일별)을 직전 7일 일평균×2 기준선과 비교해 편에 귀속. 일별 원본이 없으면 **null**(절대룰 7).
- **D4. 삼각 대조** `triangulation` — 같은 릴스의 views·reach·saves·shares 를 Buffer(최상위) · 앱 캡처(`hand`) · API(`ig_api`)로 대조, 둘 이상 있을 때 ±2% 밖이면 **빨간 줄**(띠 + 원장 블록).
- **D5. 거울** — `episodes.json` 에 `account`·`judgments` 를 덧붙이고(Aside 는 모르는 칸을 무시) `--db-batch` 가 `account/snapshots`·`judgments/{id16}` 문서도 쓴다. versions 지도 키는 `collection/doc_id`.
- **D6. 화면** — 전체 편 **표**(세 관문 + 유입 + 구간 + 판정) · 차트 넷(편별 도달·팔로우율 추이 + 중앙값선 · 관문 산점 · 계정 일별 팔로워·프로필 방문 · 변수별 유지 곡선) ·
  **판정 뷰**(가설 · 판정 · 자 · 사전 등록 여부) · 캡처 칸에 유지 3값. Chart.js 4.4.1(cdnjs). null 은 그리지 않는다.
- **D7. 빠진 날 알림 + 주간 원장 커밋** — 러너가 원장 최신 `measured_at` 이 36시간 넘게 낡으면 띠 🟡 + 텔레그램 하루 한 번. `cockpit-ledger-commit`(월 08:00)이 `cockpit-main` 의 원장을 새 워크트리에 복사해 `branch-finish`.
- **독립 검증(보드 밖에서 맞다고 확인되는 것 · `docs/SCORECARD.md` 에 적는다):** API 수치 = 앱 캡처 ±2% · 제품 서버의 48시간 창 가입 수 = 보드 유입 수 · 인스타 일별 순증 팔로워 합 ≥ 편별 팔로우 합(음수면 수집 오류) · 가설 커밋 시각 < sentAt.
- **토큰 없이 되는 것부터:** D2(Buffer 지표 + 캡처 팔로우) · D4(Buffer vs 캡처) · D6 · D7 은 지금 돈다. D3 과 계정 일별 차트는 토큰(P5)이 오면 자동으로 찬다.

### 3-10. 🆕 저장소 이사 — 아티팩트 db → 제품 Supabase (2026-10-28 · 사장님 「가자」 · [ADR-0746](../../decisions/0746-the-mirror-and-the-approvals-move-to-supabase.md))

왜: 아티팩트 db 는 Claude 도구로만 쓸 수 있어 시계가 못 쓰고, 예약 세션에 그 도구가 없던 날 거울이 멈췄다(10-24~26 실측). Firebase 는 백엔드가 둘이 되는 길이라 안 간다.
- **1단계(이 레포 · P4):** 제품 Supabase 에 `mkt_*` 표 여덟(제안 SQL `ops/supabase/marketing-ops.sql`) · `supabase-mirror.py` 가 거울·판정·계정·띠·사건을 직접 upsert · `supabase-approvals.py` 가 승인·캡처를 선점 PATCH 로 집는다 · 러너는 Supabase 먼저, 아티팩트 뒤에.
- **2단계(wonder-words-ai 세션):** `/admin` 「마케팅」 탭에 조종간 페이지 이식(순수 함수·렌더 그대로 · db 어댑터만 교체).
- **3단계(끝 · 2026-10-28 · [ADR-0753](../../decisions/0753-the-cockpit-is-admin-and-the-artifact-retires.md)):** 러너·제안자·주간 커밋이 아티팩트를 더 안 읽고 안 쓴다. 그림·완성본은 R2 공개 URL 로 폴더 파일(`scenes/.r2-urls.json` · `.r2-video.json`)에 적고 거울이 싣는다.

### 3-11. 🆕 첫마디 먼저 — 고르기·지시가 `/admin` 에 들어온다 (2026-10-29 · 사장님 결정 · [ADR-0755](../../decisions/0755-the-owner-picks-the-first-line-and-the-request-box.md))

설계 본문은 [`2026-10-29-hooks-first-script-flow-design.md`](2026-10-29-hooks-first-script-flow-design.md). 한 줄: 월요일 첫마디 6개 → 사장님이 3~4개 고름 → 러너가 15분 안에 5컷 대본(`littletale-script` 스킬) → 제안함.
지시함(`mkt_requests`)이 「cut2 를 ○○로」를 받고 러너가 그 컷만 고쳐 답을 남긴다. 매일 대본 3편(§3-10 · ADR-0746 D4)은 끝난다.

## 4. 갭 → 과업 (값이 싼 것부터)

### P0 — 오늘·내일 · 0원

| # | 무엇 | 누가 | 왜 |
|---|---|---|---|
| 0-1 | ~~EP.34 중복 확인~~ **끝** — 사장님 직접 발행 · 옛 판 지워짐 · 새 판만 공개 | — | §2-3 |
| 0-2 | **10-17(금) 19:00 빈 슬롯** — 완성본 있는 10편 중 하나를 올릴지, 하루 비울지 | 👤 | 비우면 「매일 19:00」(ADR-0604) 리듬이 하루 끊긴다 |
| 0-3 | **@littletale.kids 로 로그인해 Meta 테스터 초대 수락 → 토큰** → Aside 가 `.env` 두 줄 → 확인 스크립트 1회(릴스별 팔로우 오나) | 👤 → Aside → 🤖 | §2-6 · 캡처 손이 사라지는지 가르는 한 번 |
| 0-4 | 아침 작업 재설치 `./ops/install-schedule.sh` + 왜 빠졌는지 한 줄 | 🤖 | 원장 11일 낡음의 직접 원인 |
| 0-5 | 좀비 크론 4개 제거 `./scripts/setup-cron.sh remove` | 🤖 | 거짓 신호 제거 |
| 0-6 | Buffer 지난 날짜 draft 9개(9/26~30) 삭제 | 👤 OK → 🤖 | 큐 위생 · 승인된 적 없음 |
| 0-7 | `queued.log` 머리줄 「우리 로그는 증인이 아니다 — Buffer 가 증인」 | 🤖 | 다음 세션이 또 믿지 않게 |
| 0-8 | `docs/LESSONS.md` 한 줄 — 「재업로드가 옛 글을 안 지우면 사람이 둘 다 누른다」(2026-10-16) | 🤖 | 재론 차단 |

### P1 — 이번 주 · 0원 · 기계

| # | 무엇 | 자리 | 크기 |
|---|---|---|---|
| 1-1 | **`reconcile-buffer.py`**(신설 · 읽기 전용) — `queued.log` ↔ Buffer `posts`(`status·dueAt·sentAt·sharedNow`) 대조 → 편별 상태(§3-1) · 중복 · 누락 · 예정 없던 `sent` → 표 + 종료코드 · `--write` 로 `posted.log` 복원 | `scripts/` | 2.5h |
| 1-2 | **`publish-buffer.sh --replace <old_post_id>`** — 새 글 `scheduled` 확인 뒤 옛 글 삭제(REEL-MASTER §7 을 기계로). 🔴 Buffer 를 바꾸는 유일한 자리이고 **적재 명령 안**에서만 | `publish-buffer.sh` | 1h |
| 1-3 | **18:30 · 19:30 루틴** — 1-1 을 부르고 어긋나면 `send-telegram.sh` | `ops/install-schedule.sh` 확장 | 1h |
| 1-4 | **`collect-ig-insights.py`**(신설) — 계정 일별(`follower_count` · `profile_views` · `reach` · 90일 보관이라 매일 적재) + 편별(`ig_reels_avg_watch_time` · `views` · `reach` · `saved` · `shares` · `reels_skip_rate` · **`follows`·`profile_visits` 시도**) → `data/insights` 의 `ig_api` 블록 · 토큰 만료 전 갱신 | `scripts/` (토큰 뒤) | 3h |
| 1-5 | 수집기가 `test_variable` · `role` · `hypothesis` · `ending` · `place` 를 원장으로 나른다 | `collect-ig-metrics.py` | 20m |
| 1-6 | `MANUAL_MAP` 10건 닫기 · 원장 밖 3건 표기 | `collect-ig-metrics.py` | 20m |
| 1-7 | **`export-episodes.py`** — §3-7 꼴로 `data/episodes.json` 내보내기(상태 11단계 → 5낱말 접기 포함) · 세 시계가 부른다 · `main` 커밋 | `scripts/` | 2h |
| 1-8 | 조인 키에서 EP 번호를 뺀다(`rank-performance` · `room.py` 확인) | 확인 | 30m |
| 1-9 | 스레드 채널 ID 현행값으로(`ACCOUNTS.md` · `THREADS.md` · `threads-refill.py` 기본값) · AUTOMATION.md 「검수 2~4주」정정 | 문서 | 30m |

### P2 — 2주 · 조종간 v1

| # | 무엇 |
|---|---|
| 2-1 | **승인함 저장소** — Q3 가 A 면 아티팩트 `db` + 거울 루틴 · B 면 Supabase 표 둘(ADR 로 제품 레포에 넘긴다) |
| 2-2 | **`ops/runner.sh`**(launchd 5분) — §3-8. 한 번에 한 공정 · 공장 게이트는 그대로 · 폴더에만 쓴다 |
| 2-3 | **제안함 채우기**(07:00) — `performance-planner`(원장이 말하는 다음 주제 3안) → `reel-writer`(REEL-MASTER §2 골격 · `check-flow --winners` 입력) → `check-storyboard` · `check-flow` → 저장소. 🔴 심판은 사장님 한 사람이다(ADR-0614) — 기계는 올리기만 |
| 2-4 | **조종간 페이지 v1** — 목업을 저장소에 붙인다(제안함 · 진행판 · 성과판 · 오늘 띠). A 면 영상은 `assets` 로 올린다 |
| 2-5 | `approve-script.sh` — 게이트 ① 기록(해시) |
| 2-6 | 월요일 한 장 — `score-rules` 가 **표본이 찬 가설**을 골라 「판정 가능 N건」 · 결정함 미결 N |
| 2-7 | 캡처 묶음 자동(+72h) — **API 가 못 주는 칸만** |

### P3 — 앱 런칭 뒤

🆕 2026-10-19 — **P3 보드**(§3-9)가 먼저다: 시계 이사(D1) → 표·차트(D2·D3·D4) → 빠진 날 알림·주간 원장 커밋(D5). 계획은 `docs/superpowers/plans/2026-10-19-reel-ops-os-p3.md`.

- `admin_source_stats` 로 **콘텐츠 → 결제** 한 줄(ADR-0481 D8). 지금 유입 858 이 전부 other 라 **제품 쪽 꼬리표 수신을 먼저 확인**한다(`funnelClient.ts` 가 `?src=` 를 읽는다고 적혀 있는데 집계에 안 잡힌다 — 원인 미규명).
- Q3 가 A 로 시작했으면 **B 로 옮긴다**(제품·결제와 한 화면).
- 광고 조건 셋(POSITIONING §10) 그대로.

---

## 5. 하지 않는 것 (재론 차단)

- **제작 기계 재설계** — D1. 러너는 공장을 **부른다**. 규칙·심판·게이트는 공장 것이다.
- **넷째 원장** — 조종간은 대조 화면이고 `episodes.json` 은 파생물이다. 시트도 보조로 내린다.
- **새 에이전트** — 제안함은 기존 `performance-planner` · `reel-writer` 를 부른다. 신설 스크립트는 넷(`reconcile-buffer` · `collect-ig-insights` · `export-episodes` · `runner`)이고 ADR 은 둘(「Buffer 가 발행의 유일한 증인」 · 「조종간의 자리와 러너」).
- **점수 · 가중치** — 표본 20편까지 안 만든다(ADR-0114).
- **인스타 로그인 · 스크래핑 · 가짜 계정** — 절대룰 4. 공식 API(사장님 동의 토큰)와 공개·로그아웃 조회(ADR-0045)만.
- **기계가 Buffer 를 고치는 것** — 삭제 · 재예약 · 지금 공유는 사람. 예외 하나는 **적재 명령 안의 `--replace`**(새 글 확인 뒤 옛 글 삭제).
- **그림 승인 게이트 없애기** — 사장님이 거두기 전까지는 기본값으로 둔다.
- **스레드 Buffer 자동 발행 부활** — 2026-09-29 폐지 · 가드가 막는다.

---

## 6. 사장님이 정할 것 (답하면 짓는다)

| # | 질문 | 제 추천 (틀리면 고쳐 주세요) | 상태 |
|---|---|---|---|
| **Q1** | **그림 승인(①-B)을 남길까요** — 대본 승인 한 번으로 영상까지 쭉? | **남긴다** · 조종간에서 탭 한 번. 틀린 그림은 되돌릴 수 없고 크레딧을 태운다 | 대기 |
| **Q2** | **승인 뒤 누가 굽나요** — 맥 launchd 러너(맥이 켜져 있어야) vs 원격 컨테이너(폰만 · higgsfield 토큰 필요) | **맥 러너로 시작** · 2주 실측 뒤 빠지는 밤이 많으면 원격 | 대기 |
| **Q3** | **조종간을 어디에** — A 아티팩트(이번 주) / B 제품 `/admin` + Supabase(제품·결제와 한 화면 · 다른 레포) | **A 로 시작해 B 로 옮긴다.** Aside 는 어느 쪽이든 `episodes.json` 만 읽는다(Aside 합의) | 대기 |
| **Q4** | **④유입을 1급 지표로** 세우나 — 지금 0/46 이라 몇 주는 빈 열 | **세운다.** 빈 열이 보여야 채워진다 | 대기 |
| **Q5** | ~~캡처 주기~~ → **릴스별 팔로우를 API 가 주는지 확인 뒤** 결정 | 안 주면 **그날 순증 팔로워** 대리 + 릴스별 캡처는 월 1회 표본만 | 토큰 대기 |
| **Q6** | Buffer 지난 날짜 draft **9개 삭제** OK? | 지운다 | 대기 |
| **Q7** | **10-17(금) 19:00 빈 슬롯** — 완성본 10편 중 하나(안아줘다시 · 카시트 · 혼나면서웃는아이v2 · 엄마어릴때 …)를 올릴지, 비울지 | 하나 올린다 — 사장님이 고르시면 적재까지 제가 | 대기 |
| **Q8** | **스레드 조회수**를 레포 원장에도 쌓을지(Aside 가 「자리를 정해 주면 거기 쓴다」) | `data/insights/_threads.json` 에 주간 한 줄 | 대기 |
| ~~Q9~~ | ~~EP.34 중복 — 의도였나~~ | **사장님 실수로 확정** · 가드 불필요 · 뿌리는 `--replace` 로 막는다 | **끝** |

---

## 7. 성공 판정 — 4주 뒤 (2026-11-13)

| ID | 판정 | 어떻게 재나 |
|---|---|---|
| **G1** | 아침 브리핑이 **7일 연속** 사람 손 없이 떴다 | `measured_at` 이 전날 |
| **G2** | 발행 전 점검이 매일 「오늘 1편 · 중복 0」 · **중복 발송 0** | 18:30 로그 · `reconcile-buffer.py` |
| **G3** | 「뭐가 나갔고 뭐가 남았나」를 **진행판 한 탭**에서 답한다 — 사장님이 Buffer 화면을 안 연다 | 사장님 판정 |
| **G4** | ②체류 빈칸 **0** (API) · ③④ 빈칸 73%→**20% 아래**(API 또는 대리지표) | `rank-performance` |
| **G5** | HYPOTHESIS 10개 중 **≥3개 판정** — 기각도 성공 | `score-rules.py` |
| **G6** | `test_variable` 별 중앙값 비교표가 **처음** 나온다 | `rank-performance --by test_variable`(신설) |
| **G7** | 🆕 **조종간에서 승인한 편 1개가 사람 명령 없이 완성본까지 갔다**(세 번의 탭만) | 러너 로그 · 진행판 |

**반증:** G1·G2 가 섰는데 G7 이 2주 안에 한 번도 안 서면 병은 화면이 아니라 **러너의 자리**(맥이 꺼져 있거나 공정이 중간에 사람을 부른다)다. 그때는 러너를 원격으로 옮기거나, 「승인 = 시작」을 접고 「승인 = 알림」으로 줄인다 — 그것도 결론이다.

---

## 8. 근거 — 오늘 돌린 것 · 읽은 것

`rank-performance.py` · `score-rules.py` · `collect-ig-metrics.py --dry-run`(모듈로도 호출) · `next-slot.py --kind reel` · `ep-claim.sh --conflicts` · `log-insight.py --show` · `check-flow.py --winners` · `ops/room.py ping` · `ops/link.py --check` · `ops/install-schedule.sh --status` · `setup-cron.sh status` · Buffer GraphQL 읽기(큐 · 글 메타 `sharedNow·createdAt·updatedAt` · `Post` 스키마) · 인스타 공개 조회(`verify_public`) · `data/insights` 전수 · `git log origin/main --since=2026-10-14` · Meta 개발자 문서(§2-6 링크) · Aside 답변 파일(2026-10-16 20시).
읽은 문서: `COMPANY.md` · `AUTOMATION.md` · `WORKFLOW.md` · `USER-TASKS*.md` · `REEL-MASTER.md` · `SCORECARD.md` · `FUNNEL.md` · `COST.md` · `DIRECTION.md` · `specs/2026-09-15-content-os-plan.md` · `specs/2026-10-12-…design.md` · ADR-0481 · 0439 · 0614 · 0611 · 0186 · 0604 · 0639.
