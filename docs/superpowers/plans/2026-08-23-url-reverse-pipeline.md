# URL 역설계 파이프라인 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 인스타 URL 한 줄을 넣으면 그 게시물을 파일로 받고, 구조·훅·수치를 뽑아 Little Tale 대본 초안까지 자동으로 가는 앞단을 만든다.

**Architecture:** 새로 짓는 건 세 조각뿐이다 — 취득(`fetch-ref.sh`), 메타 정규화(`ref-meta.py`), 역설계·교차변환(`reverse-ref.py`). 분해(`analyze-reel.sh`)와 제작(`make-reel`·`make-cardnews`)은 **손대지 않고 재사용**한다. 취득기와 분해기를 분리해서 분해기는 URL 을 계속 모른다.

**Tech Stack:** bash(`set -euo pipefail`) · python3(표준 라이브러리만) · yt-dlp · ffmpeg. 테스트 프레임워크 없음 — 실행 기반 `*.test.sh`.

**Spec:** [docs/superpowers/specs/2026-08-23-url-reverse-pipeline-design.md](../specs/2026-08-23-url-reverse-pipeline-design.md)

## Global Constraints

모든 태스크에 암묵적으로 적용된다.

- **ADR-0012 §2 유지** — 받아온 문장·이미지·클립을 산출물에 그대로 쓰지 않는다. 이식하는 건 구조뿐이다.
- **로그아웃 취득만** — yt-dlp 에 `--cookies` · `--cookies-from-browser` · `--username` 을 **절대 붙이지 않는다.** 로그인 스크래핑은 이 설계 밖이다.
- **댓글 본문 금지** — `meta.json` 에도 `analysis.md` 에도 댓글 텍스트를 담지 않는다. 수치만 쓴다.
- **고정 이름 금지** — 임시 파일·디렉터리는 `$$` 로 가르고 `trap` 으로 치운다. 이 레포는 여러 세션이 동시에 돈다 (CLAUDE.md §5).
- **커밋 위생** — `git add`는 **그 태스크가 만든 파일 경로만** 명시한다. `git add -A`·`.`·`git commit -a` 금지(deny 로 막혀 있고 hook 이 잡는다).
- **개조 금지** — `scripts/analyze-reel.sh`(헤더 주석 두 줄 제외) · `.claude/skills/make-reel/` 의 Phase 로직 · `make-cardnews` 의 Phase 로직은 이 계획에서 건드리지 않는다.
- **못 재는 건 안 잰다** — 스크립트는 «측정 가능한 것»만 낸다. 훅 유형 태깅·North Star 판정처럼 뜻을 읽어야 하는 건 빈 칸과 근거 요구만 찍고 사람/AI 가 채운다 (`check-comment.py` 와 같은 철학).
- **파이썬은 표준 라이브러리만** — 이 레포는 requirements.txt 가 없다. `pip install` 을 도입하지 않는다.

## File Structure

| 파일 | 책임 | 상태 |
|------|------|------|
| `docs/decisions/0045-public-logged-out-fetch-allowed.md` | 취득 금지를 뒤집는 결정 | 신규 |
| `scripts/ref-meta.py` | yt-dlp JSON → 우리 `meta.json` 정규화. **순수 함수, 네트워크 없음** | 신규 |
| `scripts/ref-meta.test.sh` | 위 검증 (픽스처를 그 자리에서 만든다) | 신규 |
| `scripts/fetch-ref.sh` | URL → `data/inbox/ref/<shortcode>/` 에 미디어 + `meta.json`. yt-dlp 오케스트레이션만 | 신규 |
| `scripts/fetch-ref.test.sh` | 위 검증 (네트워크 없는 부분 + 스모크) | 신규 |
| `scripts/reverse-ref.py` | `meta.json` + `report.txt` → `analysis.md`. 교차 변환(펴기·접기) + 말투 지표 | 신규 |
| `scripts/reverse-ref.test.sh` | 위 검증 | 신규 |
| `scripts/ref-subtitles.sh` | mp4 → `subs-NN.png`. **화면에 박힌 대사를 읽으려고** 일정 간격 타일 | 신규 |
| `scripts/ref-subtitles.test.sh` | 위 검증 (ffmpeg 로 픽스처를 그 자리에서 만든다) | 신규 |
| `docs/QUEUE.md` | 접수대 — 릴스 칸 / 카드뉴스 칸 두 표 | 전면 개편 |
| `CLAUDE.md` | 절대룰 4 개정 · 자동화 경계 개정 · 트리거 한 줄 | 부분 수정 |
| `docs/LESSONS.md` | K10 개정 (전면 금지 → 로그인 금지) | 부분 수정 |
| `scripts/analyze-reel.sh` | 헤더 ToS 주석 두 줄만 갱신 | 주석만 |
| `.claude/skills/make-reel/SKILL.md` | 접수대에서 들어오는 경로 한 절 추가 | 부분 수정 |
| `.claude/skills/make-cardnews/SKILL.md` | 같음 | 부분 수정 |

`ref-meta.py` 를 `fetch-ref.sh` 에서 떼어낸 이유: 네트워크가 없어야 테스트가 된다. 정규화 로직이 셸 안 히어독에 있으면 검증이 0건이 되고, 이 레포는 그렇게 해서 기각된 규칙이 게이트에 살아남은 적이 있다(`check-storyboard.test.sh` 헤더).

---

### Task 1: ADR-0045 — 취득 금지를 뒤집는다

이 태스크가 먼저다. 이걸 안 하면 뒤의 모든 코드가 **문서로 선언된 금지를 어기는 코드**가 된다.

**Files:**
- Create: `docs/decisions/0045-public-logged-out-fetch-allowed.md`
- Modify: `CLAUDE.md` (절대룰 4 · 자동화 경계)
- Modify: `docs/LESSONS.md` (K10 행)
- Modify: `scripts/analyze-reel.sh` (헤더 주석 2줄)

**Interfaces:**
- Consumes: 없음 (첫 태스크)
- Produces: `ADR-0045` 라는 인용 가능한 근거. 뒤 태스크의 스크립트 헤더가 전부 이걸 가리킨다.

- [ ] **Step 1: ADR 파일을 쓴다**

`docs/decisions/0045-public-logged-out-fetch-allowed.md`:

```markdown
---
adr: 0045
status: accepted
date: 2026-08-23
topic: pipeline
supersedes:
superseded-by:
---

# ADR-0045: 공개·로그아웃 취득을 열고, 로그인 스크래핑은 계속 막는다

## Context

[ADR-0012](../../decisions/0012-benchmark-boundary.md) §4 와 [LESSONS K10](../../LESSONS.md) 은 «인스타·틱톡
자동 크롤링·링크 열람»을 통째로 금지했다. 그 결과 벤치마크 URL 은 `QUEUE.md` 에 쌓이기만
하고, 사람이 화면녹화·캡처를 넣어야 분석이 시작됐다. 실제로 2026-08-23 기준
`QUEUE.md` 에 3건이 «캡처 대기» 상태로 남아 있었고 아무도 캡처를 넣지 않았다.

2026-08-23 탐침으로 네 층을 실제로 확인했다 (표본: `instagram.com/p/RefPost0006`,
@benchmark_l 캐러셀 10장):

| 층 | 로그아웃 취득 |
|----|--------------|
| 캡션 전문 · 계정 · 좋아요(246) · 댓글수(5) · 게시일 | 된다 |
| 캐러셀 이미지 원본 (1080×1350 전 슬라이드) | 된다 |
| 릴스 mp4 (36MB, 영상+음성) | 된다 |
| **댓글 본문** | **안 된다** — 로그인 벽. 공개 embed 616KB 에 댓글 구조 0건 |

법적 상황은 갈린다. 미국에서 Meta v. Bright Data (N.D. Cal. 2024) 와 hiQ v. LinkedIn 은
**로그아웃 공개 데이터** 스크래핑을 CFAA 상 방어 가능하다고 봤다. 그 판단은 ToS 위반이
아니라는 뜻이 아니고, 로그인 스크래핑·가짜 계정·비공개 데이터에는 적용되지 않으며,
GDPR·국내법은 별개다. 이 결정은 법률 자문이 아니라 **사업 리스크 선택**이다.

## Decision

1. **공개·로그아웃 자동 취득을 허용한다.** yt-dlp 로 인스타 공개 게시물의 미디어와
   메타데이터를 받는다. 사람의 화면녹화·캡처 투입을 더 이상 요구하지 않는다.
2. **로그인 스크래핑은 계속 금지한다.** 쿠키 주입(`--cookies`,
   `--cookies-from-browser`), 계정 로그인(`--username`), 가짜 계정, 비공개 게시물 접근은
   전부 이 결정 밖이다. 위 판례가 덮지 않는 영역이고 노출이 한 단계 뛴다.
3. **댓글 «본문»은 취득하지 않는다.** 로그아웃으로 못 받기도 하지만, 받을 수 있게 되어도
   담지 않는다. 반응은 좋아요·댓글 «수»와 참여율로만 판정한다.
4. **[ADR-0012](../../decisions/0012-benchmark-boundary.md) §2(문장·이미지·클립 원문 복제 금지)는 그대로
   산다.** 이 결정은 §4(취득)만 갈음한다. 받아온 파일은 **분석 입력이지 재배포 자산이
   아니다** — 산출물에 원문 프레임·문장을 싣지 않는다.
5. `CLAUDE.md` 절대룰 4 의 마지막 문장과 `LESSONS.md` K10 을 위에 맞춰 개정한다.

## Consequences

- 좋음: 벤치마크 한 편의 리드타임이 «사람이 캡처할 때까지»에서 **URL 붙여넣고 즉시**로 바뀐다.
- 좋음: 분석 품질이 캡처 화질·범위에 의존하지 않는다. 컷 경계·무음 구간은 원본 mp4 가
  있어야 나오는데, 캡처로는 애초에 안 나왔다.
- 나쁨(수용한 비용): **ToS 위반 리스크를 상업 계정이 진다.** 계정 제재 가능성은 0이 아니다.
  게시 계정과 취득 행위가 같은 IP·같은 사람에게 묶여 있다.
- 나쁨: yt-dlp 가 깨지면 파이프라인 앞단이 통째로 선다. 인스타가 바꿀 때마다 따라가야 한다.
- 나쁨: 「받을 수 있으니 받자」로 번지기 쉽다. §3(댓글 본문 금지)과 §2(복제 금지)가 그
  경사면의 브레이크다 — 이 둘을 풀자는 제안은 새 ADR 없이 받지 않는다.

## Alternatives

- **현행 유지(사람이 캡처 투입)**: 리스크 0이지만 실측으로 **작동하지 않았다** — 3건이
  캡처 대기로 방치됐고, 캡처로는 컷 경계·무음이 애초에 안 나온다. 기각.
- **유료 스크래퍼 API(Apify·BrightData·Phyllo)**: 댓글 본문까지 구조화 취득되고 ToS
  책임이 벤더로 일부 넘어간다. 다만 계정·키·월 비용이 1일차에 생기고, 우리가 버리기로 한
  댓글 본문이 유일한 추가 이득이다. 기각 — 나중에 필요해지면 `fetch-ref.sh` 안에서만
  갈린다(파이프라인 모양이 안 바뀐다).
- **인스타를 입력에서 빼고 YouTube Shorts 로 대체**: 공식 API 로 전부 합법 취득 가능.
  다만 우리가 벤치마킹하려는 «인스타 카드뉴스 UI·캐러셀 리듬»이 유튜브엔 없다. 기각.
- **로그인 스크래핑까지 허용**: 댓글 본문이 열린다. 판례가 덮지 않는 영역이고 계정 제재
  경로가 직접적이다. 기각 — 재론 금지.
```

- [ ] **Step 2: `CLAUDE.md` 절대룰 4 를 고친다**

찾을 것 (절대룰 4의 마지막 문장):

```
   인스타/틱톡 자동 크롤링은 계속 안 한다(ToS·반자동 큐레이션). ([ADR-0012](../../decisions/0012-benchmark-boundary.md))
```

바꿀 것:

```
   **공개·로그아웃 자동 취득은 한다. 로그인 스크래핑·가짜 계정은 안 한다**
   ([ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md) 가 [ADR-0012](../../decisions/0012-benchmark-boundary.md) §4 를 갈음).
```

- [ ] **Step 3: `CLAUDE.md` 자동화 경계를 고친다**

찾을 것:

```
- ❌ 사람 필요: **인스타·틱톡 캡처 투입** · 최종 승인 · 게시
  → 차단은 **인스타·틱톡에만** 걸린다(ToS. LESSONS K10). 다른 사이트 열람까지 금지가 아니다.
```

바꿀 것:

```
- ❌ 사람 필요: 최종 승인 · 게시 · **URL 한 줄 붙여넣기**(`docs/QUEUE.md`)
  → 인스타 **공개·로그아웃** 취득은 이제 자동이다([ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md)).
    로그인·쿠키·가짜 계정은 여전히 금지고, 댓글 «본문»도 안 받는다(수치만).
```

- [ ] **Step 4: `docs/LESSONS.md` K10 을 고친다**

찾을 것 (`docs/LESSONS.md:27`):

```
| K10 | **인스타·틱톡 자동 크롤링·링크 열람** | 2026-08-01 | ToS·정책상 차단. 캡처 붙여넣기만 사람이 하고 **분석은 AI가 전부 한다** | `CLAUDE.md` 절대룰 #4 |
```

바꿀 것:

```
| K10 | **인스타 로그인 스크래핑·쿠키 주입·가짜 계정** | 2026-08-01 · 2026-08-23 개정 | 공개·로그아웃 취득은 열렸다([ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md)). 로그인 영역은 판례가 안 덮고 계정 제재 경로가 직접적이라 계속 금지 | [ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md) §2 |
```

- [ ] **Step 5: `scripts/analyze-reel.sh` 헤더 주석을 고친다**

찾을 것 (10~11행):

```
# ToS: 이 스크립트는 **파일만** 받는다. 링크를 받아 내려받지 않는다
#      (LESSONS K10 — 인스타·틱톡 자동 수집 금지). 화면녹화·다운로드는 사람이 한다.
```

바꿀 것 — **계약(파일만 받는다)은 그대로 두고 이유만 갱신한다**:

```
# 경계: 이 스크립트는 **파일만** 받는다. 링크를 받아 내려받지 않는다.
#      취득은 scripts/fetch-ref.sh 가 한다 (ADR-0045). 분해기가 URL 을 모르는 편이
#      테스트도 쉽고, 취득 정책이 바뀌어도 여기는 안 바뀐다.
```

- [ ] **Step 6: 문서가 서로 안 어긋나는지 기계로 확인한다**

Run:

```bash
bash -c '
set -e
grep -q "ADR-0045" CLAUDE.md          && echo "✓ CLAUDE.md 가 0045 를 가리킨다"
grep -q "ADR-0045" docs/LESSONS.md    && echo "✓ LESSONS K10 이 0045 를 가리킨다"
grep -q "fetch-ref.sh" scripts/analyze-reel.sh && echo "✓ 분해기가 취득기를 가리킨다"
! grep -q "인스타/틱톡 자동 크롤링은 계속 안 한다" CLAUDE.md && echo "✓ 옛 문장이 남아있지 않다"
! grep -qE "^\| K10 \| \*\*인스타·틱톡 자동 크롤링" docs/LESSONS.md && echo "✓ 옛 K10 이 남아있지 않다"
grep -q "파일만" scripts/analyze-reel.sh && echo "✓ 분해기의 «파일만 받는다» 계약은 살아 있다"
'
```

Expected: ✓ 6줄. 하나라도 빠지면 그 문서를 안 고친 것이다.

- [ ] **Step 7: 커밋**

```bash
git add docs/decisions/0045-public-logged-out-fetch-allowed.md CLAUDE.md docs/LESSONS.md scripts/analyze-reel.sh
git commit -m "공개·로그아웃 취득을 열고 로그인 스크래핑은 계속 막는다 (ADR-0045)"
```

---

### Task 2: `ref-meta.py` — yt-dlp JSON 을 우리 규격으로 접는다

**Files:**
- Create: `scripts/ref-meta.py`
- Test: `scripts/ref-meta.test.sh`

**Interfaces:**
- Consumes: ADR-0045 (헤더에서 인용)
- Produces:
  - `normalize(y: dict) -> dict` — yt-dlp 의 `--dump-single-json` 결과를 받아 아래 스키마를 낸다
  - `meta.json` 스키마 (Task 3·4 가 이걸 읽는다):
    ```
    shortcode(str) url(str) platform(str="instagram") kind(str="video"|"carousel"|"image")
    account(str|null) account_name(str|null) posted(str|null "YYYY-MM-DD") caption(str)
    likes(int|null) comments(int|null) engagement(float|null) media_count(int)
    fetched(str "YYYY-MM-DD")
    kind=="video" 일 때만 추가: duration(float) width(int|null) height(int|null)
    ```
  - CLI: `yt-dlp --dump-single-json <url> | python3 scripts/ref-meta.py --fetched 2026-08-23 > meta.json`

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/ref-meta.test.sh`:

```bash
#!/usr/bin/env bash
# ref-meta.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 셸이 아니라 파이썬으로 뺐나: 정규화가 fetch-ref.sh 안 히어독에 있으면 네트워크
#    없이는 검증이 안 되고, 검증 0건인 계약은 이 레포에서 이미 한 번 썩었다
#    (check-storyboard.test.sh 헤더 참고).
#
# 픽스처는 그 자리에서 만든다. yt-dlp 실제 출력에서 우리가 읽는 필드만 남긴 것이다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── 픽스처 1: 캐러셀 (실측 @benchmark_l RefPost0006) ───────────────────────────
cat > "$TMP/carousel.json" <<'JSON'
{
  "_type": "playlist",
  "id": "RefPost0006",
  "title": "Post by benchmark_l",
  "description": "아직 관계에 서툰 우리 아이들은\n거절과 부정적인 감정을 표현하는 것이",
  "channel": "benchmark_l",
  "uploader_id": "57139580970",
  "uploader": "벤치마크 계정 표시명 | 육아 정보 계정",
  "like_count": 246,
  "comment_count": 5,
  "upload_date": "20260716",
  "playlist_count": 10,
  "webpage_url": "https://www.instagram.com/p/RefPost0006/",
  "entries": [{"id": "Da2kZ4aBt3Z"}, {"id": "Da2kZ5aBvSF"}]
}
JSON

# ── 픽스처 2: 단일 릴스 ─────────────────────────────────────────────────────
cat > "$TMP/reel.json" <<'JSON'
{
  "id": "RefPost0022",
  "title": "Video by benchmark_l",
  "description": "훅 한 줄",
  "channel": "benchmark_l",
  "uploader": "요즘엄마",
  "like_count": 1200,
  "comment_count": 84,
  "upload_date": "20260801",
  "duration": 149.733333,
  "width": 1080,
  "height": 1920,
  "webpage_url": "https://www.instagram.com/reel/RefPost0022/"
}
JSON

# ── 픽스처 3: 좋아요 N (0으로 나누기 방지) ──────────────────────────────────
cat > "$TMP/zero.json" <<'JSON'
{"id": "AAA", "webpage_url": "https://www.instagram.com/p/AAA/",
 "like_count": 0, "comment_count": 0, "description": "", "upload_date": "20260801"}
JSON

# ── 픽스처 4: 🔴 duration 이 없는 진짜 릴스 (2026-08-23 실측 형태) ──────────
# 실제 instagram.com/reel/RefPost0022 의 --dump-single-json 이 이 모양으로 온다.
# duration 만 보고 판정하면 이게 image 로 떨어져 릴스 레인이 통째로 안 선다.
cat > "$TMP/reel-noduration.json" <<'JSON'
{
  "_type": "video",
  "id": "RefPost0022",
  "description": "훅 한 줄",
  "channel": "benchmark_l",
  "uploader": "요즘엄마",
  "like_count": 1200,
  "comment_count": 84,
  "upload_date": "20260801",
  "duration": null,
  "width": 1080,
  "height": 1920,
  "vcodec": "vp09.00.40.08.00.01.01.01.00",
  "acodec": "mp4a.40.5",
  "ext": "mp4",
  "webpage_url": "https://www.instagram.com/reel/RefPost0022/"
}
JSON

# ── 픽스처 5·6: 🔴 세 신호를 «따로» 건다 ────────────────────────────────────
# 픽스처 4 는 _type 과 vcodec 을 «둘 다» 갖고 있어서, vcodec 절을 지워도 _type 절이
# 대신 걸려 테스트가 통과한다 (2026-08-23 돌연변이 검사에서 실측). 세 신호 중 하나가
# 조용히 죽어도 안 잡힌다는 뜻이다. 신호마다 단독으로 서는 픽스처를 따로 둔다.
cat > "$TMP/vcodec-only.json" <<'JSON'
{"id": "BBB", "webpage_url": "https://www.instagram.com/reel/BBB/",
 "description": "", "like_count": 10, "comment_count": 1, "upload_date": "20260801",
 "vcodec": "avc1.640028", "acodec": "mp4a.40.2", "ext": "mp4",
 "width": 1080, "height": 1920}
JSON
cat > "$TMP/vcodec-none.json" <<'JSON'
{"id": "CCC", "webpage_url": "https://www.instagram.com/p/CCC/",
 "description": "", "like_count": 10, "comment_count": 1, "upload_date": "20260801",
 "vcodec": "none", "acodec": "mp4a.40.2"}
JSON

run() { python3 scripts/ref-meta.py --fetched 2026-08-23 < "$1"; }

echo "── 캐러셀"
OUT="$(run "$TMP/carousel.json")"
t "kind=carousel"        "$OUT" '"kind": "carousel"'
t "shortcode"            "$OUT" '"shortcode": "RefPost0006"'
t "account"              "$OUT" '"account": "benchmark_l"'
t "posted 하이픈 형식"    "$OUT" '"posted": "2026-07-16"'
t "likes"                "$OUT" '"likes": 246'
t "comments"             "$OUT" '"comments": 5'
t "engagement 4자리"      "$OUT" '"engagement": 0.0203'
t "media_count=10"       "$OUT" '"media_count": 10'
t "fetched"              "$OUT" '"fetched": "2026-08-23"'
t "캡션 전문"             "$OUT" '아직 관계에 서툰'
tn "캐러셀엔 duration 없다" "$OUT" '"duration"'

echo "── 릴스"
OUT="$(run "$TMP/reel.json")"
t "kind=video"           "$OUT" '"kind": "video"'
t "duration"             "$OUT" '"duration": 149.73'
t "width"                "$OUT" '"width": 1080'
t "media_count=1"        "$OUT" '"media_count": 1'
t "engagement 4자리"      "$OUT" '"engagement": 0.07'

echo "── 좋아요 N"
OUT="$(run "$TMP/zero.json")"
t "engagement null"      "$OUT" '"engagement": null'
t "kind=image"           "$OUT" '"kind": "image"'

echo "── 🔴 duration 없는 진짜 릴스 — image 로 떨어지면 릴스 레인이 안 선다"
OUT="$(run "$TMP/reel-noduration.json")"
t "kind=video (duration 없어도)" "$OUT" '"kind": "video"'
t "duration 은 null 로 둔다"     "$OUT" '"duration": null'
t "해상도는 살린다"              "$OUT" '"height": 1920'

echo "── 🔴 vcodec «단독»으로도 영상이 서야 한다 (_type·duration 둘 다 없음)"
OUT="$(run "$TMP/vcodec-only.json")"
t "vcodec 만으로 kind=video"     "$OUT" '"kind": "video"'

echo "── 🔴 vcodec=none 은 영상이 아니다 (반대 방향)"
OUT="$(run "$TMP/vcodec-none.json")"
t "vcodec none 이면 kind=image"  "$OUT" '"kind": "image"'

echo "── 🔴 댓글 본문은 절대 안 담는다 (ADR-0045 §3)"
OUT="$(run "$TMP/carousel.json")"
tn "comment 텍스트 필드 없음" "$OUT" '(comment_text|comments_text|"top_comments")'

echo
[ $FAIL -eq 0 ] && echo "✅ ref-meta.py 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
```

- [ ] **Step 2: 실패를 확인한다**

Run: `bash scripts/ref-meta.test.sh`
Expected: FAIL — `python3: can't open file '.../scripts/ref-meta.py'` 로 전 항목 ✗

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/ref-meta.py`:

```python
#!/usr/bin/env python3
"""yt-dlp JSON → 우리 meta.json 정규화 (네트워크 없음 · 순수 변환).

    yt-dlp --dump-single-json <url> | python3 scripts/ref-meta.py > meta.json
    python3 scripts/ref-meta.py --fetched 2026-08-23 < ytdlp.json

🔴 댓글 «본문»은 담지 않는다 ([ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md) §3).
   로그아웃으로 못 받기도 하지만, 받을 수 있게 되어도 안 담기로 정했다 — 수치만 쓴다.

🔴 취득에서 떼어낸 이유: 네트워크가 붙은 코드는 검증이 안 된다. 여기는 dict 하나를
   dict 하나로 바꾸는 것만 하고, yt-dlp 호출은 fetch-ref.sh 가 한다.
"""
from __future__ import annotations
import argparse, datetime, json, sys


def normalize(y: dict, fetched: str) -> dict:
    """yt-dlp 의 --dump-single-json 결과 하나를 우리 스키마로 접는다."""
    entries = y.get("entries") or []

    # 🔴 `duration` 하나로 판정하면 안 된다 (2026-08-23 실측). 실제 릴스
    #    `instagram.com/reel/RefPost0022` 의 --dump-single-json 은 duration 이 **None** 이고
    #    `_type='video'` · `vcodec='vp09…'` · `ext='mp4'` · formats 11개로 온다.
    #    duration 만 보면 릴스가 image 로 떨어지고, fetch-ref.sh 가 mp4 대신 썸네일을 받아
    #    **릴스 레인이 통째로 안 선다.** 셋 중 하나라도 서면 영상으로 본다.
    vcodec = y.get("vcodec")
    if y.get("_type") == "playlist" or entries:
        kind = "carousel"
    elif y.get("_type") == "video" or y.get("duration") or (vcodec and vcodec != "none"):
        kind = "video"
    else:
        kind = "image"

    ud = y.get("upload_date") or ""
    posted = f"{ud[0:4]}-{ud[4:6]}-{ud[6:8]}" if len(ud) == 8 and ud.isdigit() else None

    likes = y.get("like_count")
    comments = y.get("comment_count")
    # 🔴 좋아요 N 이면 나누지 않는다. 신규 게시물에서 실제로 0 이 나온다.
    engagement = round(comments / likes, 4) if likes and comments is not None else None

    m = {
        "shortcode": y.get("id"),
        "url": y.get("webpage_url"),
        "platform": "instagram",
        "kind": kind,
        "account": y.get("channel") or y.get("uploader_id"),
        "account_name": y.get("uploader"),
        "posted": posted,
        "caption": y.get("description") or "",
        "likes": likes,
        "comments": comments,
        "engagement": engagement,
        "media_count": y.get("playlist_count") or len(entries) or 1,
        "fetched": fetched,
    }

    if kind == "video":
        # duration 은 없을 수 있다(위 주석). 없으면 null 로 두고 — 실제 길이는
        # analyze-reel.sh 가 받은 mp4 에서 ffprobe 로 다시 잰다.
        d = y.get("duration")
        m["duration"] = round(float(d), 2) if d else None
        m["width"] = y.get("width")
        m["height"] = y.get("height")

    return m


def main() -> int:
    ap = argparse.ArgumentParser(description="yt-dlp JSON → meta.json")
    ap.add_argument("--fetched", default=datetime.date.today().isoformat(),
                    help="취득일 YYYY-MM-DD (기본: 오늘)")
    a = ap.parse_args()

    try:
        y = json.load(sys.stdin)
    except json.JSONDecodeError as e:
        print(f"❌ yt-dlp JSON 을 못 읽었다: {e}", file=sys.stderr)
        return 1

    json.dump(normalize(y, a.fetched), sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: 통과를 확인한다**

Run: `bash scripts/ref-meta.test.sh`
Expected: `✅ ref-meta.py 전부 통과` · 종료코드 0

- [ ] **Step 5: 커밋**

```bash
chmod +x scripts/ref-meta.py scripts/ref-meta.test.sh
git add scripts/ref-meta.py scripts/ref-meta.test.sh
git commit -m "yt-dlp 출력을 우리 규격으로 접는 정규화기를 심는다 (댓글 본문 없이)"
```

---

### Task 3: `fetch-ref.sh` — URL 하나를 분석할 수 있는 파일로

**Files:**
- Create: `scripts/fetch-ref.sh`
- Test: `scripts/fetch-ref.test.sh`

**Interfaces:**
- Consumes: `scripts/ref-meta.py` 의 CLI (`--fetched`, stdin JSON → stdout meta.json)
- Produces:
  - CLI: `./scripts/fetch-ref.sh <url> [출력디렉터리]`
  - 기본 출력 디렉터리: `data/inbox/ref/<shortcode>/`
  - 산출 파일: `meta.json` · (영상이면) `source.mp4` · (캐러셀이면) `01.jpg 02.jpg …`
  - Task 4 의 `reverse-ref.py` 가 이 디렉터리를 그대로 받는다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/fetch-ref.test.sh`:

```bash
#!/usr/bin/env bash
# fetch-ref.sh 동작 검증
#
# 🔴 네트워크가 필요한 부분은 기본으로 안 돈다. LT_NET=1 을 줘야 실제 취득을 시도한다 —
#    CI 도 없고 인스타가 언제 바뀔지 모르는데 매번 네트워크를 때리면 «테스트가 빨간 게
#    정상»이 되어 아무도 안 본다. 계약 검증(인자·경로·금지 플래그)은 항상 돈다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다"; FAIL=1; else echo "  ✓ $1"; fi; }

SRC="$(cat scripts/fetch-ref.sh)"

echo "── 인자 계약"
OUT="$(./scripts/fetch-ref.sh 2>&1 || true)"
t "인자 없으면 사용법"        "$OUT" '사용법'

OUT="$(./scripts/fetch-ref.sh "https://example.com/nope" 2>&1 || true)"
t "인스타 URL 이 아니면 거절"  "$OUT" '인스타'

echo "── 🔴 상대 출력 경로가 «부른 사람 자리»를 벗어나면 안 된다"
# 2026-08-23 실측: `cd "$(dirname "$0")/.."` 가 있으면 상대 출력이 **레포 루트**에 떨어지고,
# 성공 줄은 상대 경로를 그대로 찍어 어디 갔는지도 알 수 없었다. 구조로 막는다.
t "소스가 cd 로 자리를 옮기지 않는다"  "$(grep -cE '^[[:space:]]*cd ' scripts/fetch-ref.sh)" '^0$'
t "옆 스크립트를 절대경로로 부른다"    "$SRC" 'HERE.*/ref-meta\.py|\$HERE/ref-meta\.py'

echo "── 🔴 로그인 취득 금지 (ADR-0045 §2) — 소스에 흔적조차 없어야 한다"
tn "쿠키 플래그 없음"          "$SRC" '\-\-cookies'
tn "브라우저 쿠키 플래그 없음"  "$SRC" '\-\-cookies-from-browser'
tn "계정 로그인 플래그 없음"    "$SRC" '\-\-username|\-\-password|\-\-netrc'

echo "── 🔴 고정 이름 금지 (CLAUDE.md §5) — 임시 경로가 세션마다 갈려야 한다"
t "임시 경로에 \$\$ 를 쓴다"    "$SRC" '\$\$'
t "trap 으로 치운다"           "$SRC" 'trap'

echo "── 셸 문법"
OUT="$(bash -n scripts/fetch-ref.sh 2>&1 && echo OK)"
t "bash -n 통과"              "$OUT" 'OK'

if [ "${LT_NET:-0}" = "1" ]; then
  echo "── 실제 취득 (LT_NET=1)"
  D="$TMP/ref"
  OUT="$(./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0006/" "$D" 2>&1 || true)"
  t "meta.json 생성"          "$(ls "$D" 2>/dev/null)"        'meta.json'
  t "캐러셀 이미지 생성"       "$(ls "$D" 2>/dev/null)"        '01\.jpg'
  t "kind=carousel"           "$(cat "$D/meta.json" 2>/dev/null)" '"kind": "carousel"'
  tn "댓글 본문 없음"          "$(cat "$D/meta.json" 2>/dev/null)" '(comment_text|top_comments)'

  echo "── 🔴 상대 경로로 불러도 부른 자리에 떨어지나 (실제 취득)"
  SCRIPT="$PWD/scripts/fetch-ref.sh"
  ( cd "$TMP" && "$SCRIPT" "https://www.instagram.com/p/RefPost0006/" "여기로" >/dev/null 2>&1 || true )
  t "부른 자리에 생겼다"       "$(ls "$TMP/여기로/meta.json" 2>/dev/null || echo NONE)" 'meta\.json'
  t "레포 루트엔 안 생겼다"    "$(ls -d "여기로" 2>/dev/null || echo NONE)" '^NONE$'
else
  echo "── 실제 취득: 건너뜀 (LT_NET=1 로 켜라)"
fi

echo
[ $FAIL -eq 0 ] && echo "✅ fetch-ref.sh 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
```

- [ ] **Step 2: 실패를 확인한다**

Run: `bash scripts/fetch-ref.test.sh`
Expected: FAIL — `./scripts/fetch-ref.sh: No such file or directory`

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/fetch-ref.sh`:

```bash
#!/usr/bin/env bash
# fetch-ref.sh — 벤치마크 URL 하나를 «분석할 수 있는 파일»로 바꾼다
#
# 왜: 분해기(analyze-reel.sh)는 파일만 받는다. 그 계약을 깨지 않으려고 취득을 여기
#     한 칸으로 뺐다. 분해기는 URL 을 계속 몰라도 되고, 취득 정책이 바뀌어도 안 바뀐다.
#
# 경계 (ADR-0045):
#   · 공개·로그아웃만 받는다. 쿠키·로그인·가짜 계정은 이 스크립트에 없다.
#   · 댓글 «본문»은 안 받는다 — 좋아요·댓글수·참여율만 (ref-meta.py 가 강제).
#   · 받은 파일은 분석 입력이지 재배포 자산이 아니다 (ADR-0012 §2 유지).
#
# 사용법:
#   ./scripts/fetch-ref.sh <url> [출력디렉터리]
#   ./scripts/fetch-ref.sh https://www.instagram.com/reel/XXXX/
#
# 산출:
#   meta.json    캡션·계정·좋아요·댓글수·참여율·게시일
#   source.mp4   영상일 때
#   01.jpg …     캐러셀일 때 (파일 이름 순서 = 장 순서)
set -euo pipefail

# 🔴 cd 하지 않는다. `cd` 한 뒤에 상대 출력 경로를 받으면 **부른 사람 자리가 아니라
#    레포 루트에 파일이 떨어지고**, 성공 줄은 상대 경로를 그대로 찍어 어디 갔는지도 알 수 없다
#    (2026-08-23 리뷰에서 실측). analyze-reel.sh 도 cd 하지 않는다 — 같은 규약을 지킨다.
#    필요한 건 옆 스크립트 한 개뿐이라 절대 경로로 부른다.
HERE="$(cd "$(dirname "$0")" && pwd)"

die() { echo "❌ $*" >&2; exit 1; }

[ $# -ge 1 ] || die "사용법: $0 <url> [출력디렉터리]"
URL="$1"

case "$URL" in
  https://www.instagram.com/*|https://instagram.com/*) ;;
  *) die "인스타 공개 게시물 URL 만 받는다 (받은 것: $URL)" ;;
esac

command -v yt-dlp >/dev/null 2>&1 || die "yt-dlp 가 없다 (brew install yt-dlp)"

# 🔴 고정 이름을 쓰지 않는다 — 두 세션이 동시에 돌면 서로의 임시 파일을 덮는다 (CLAUDE.md §5).
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-fetch-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "▶ 메타데이터 조회"
yt-dlp --no-warnings --skip-download --ignore-no-formats-error \
       --dump-single-json "$URL" > "$WORK/ytdlp.json" \
  || die "메타데이터를 못 받았다 — 비공개이거나 삭제된 게시물일 수 있다: $URL"

python3 "$HERE/ref-meta.py" < "$WORK/ytdlp.json" > "$WORK/meta.json" \
  || die "메타 정규화 실패"

SHORTCODE="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["shortcode"] or "unknown")' "$WORK/meta.json")"
KIND="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["kind"])' "$WORK/meta.json")"

OUT="${2:-data/inbox/ref/$SHORTCODE}"
mkdir -p "$OUT"

if [ "$KIND" = "video" ]; then
  echo "▶ 영상 받는 중"
  yt-dlp --no-warnings -o "$WORK/source.%(ext)s" "$URL" >/dev/null \
    || die "영상을 못 받았다. yt-dlp 권한이 열려 있나? (.claude/settings.json 의 Bash(yt-dlp:*))"
  # 확장자가 mp4 가 아닐 수 있다 — 병합 결과를 찾아 옮긴다
  SRC="$(ls "$WORK"/source.* 2>/dev/null | head -1)"
  [ -n "$SRC" ] || die "받은 영상 파일을 못 찾았다"
  mv "$SRC" "$OUT/source.mp4"
else
  echo "▶ 이미지 받는 중 (장 순서 = 파일 이름 순서)"
  # 🔴 캐러셀 이미지는 «포맷»이 아니라 썸네일로 열린다. --write-thumbnail 이 원본 해상도를 준다.
  ( cd "$WORK" && yt-dlp --no-warnings --skip-download --ignore-no-formats-error \
      --write-thumbnail -o "%(playlist_index)02d" "$URL" >/dev/null ) \
    || die "이미지를 못 받았다: $URL"
  find "$WORK" -maxdepth 1 -name '*.jpg' -exec mv {} "$OUT/" \;
fi

mv "$WORK/meta.json" "$OUT/meta.json"

echo "✅ $OUT/"
python3 - "$OUT/meta.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
print(f"   {m['kind']} · @{m['account']} · {m['posted']}")
print(f"   좋아요 {m['likes']} · 댓글 {m['comments']} · 참여율 {m['engagement']}")
# 🔴 duration 은 영상이어도 null 일 수 있다 (실측 2026-08-23 — 인스타 릴스가 그렇다).
#    kind 만 보고 이어붙이면 화면에 «Nones» 가 찍힌다. 값이 있을 때만 붙인다.
dur = f" · {m['duration']}s" if m.get("duration") else ""
print(f"   미디어 {m['media_count']}개{dur}")
PY
```

- [ ] **Step 4: 통과를 확인한다**

Run: `bash scripts/fetch-ref.test.sh`
Expected: `✅ fetch-ref.sh 전부 통과`

그다음 실제 네트워크로 한 번 더:

Run: `LT_NET=1 bash scripts/fetch-ref.test.sh`
Expected: `✅ fetch-ref.sh 전부 통과` — 실제 취득 4항목 포함

- [ ] **Step 5: 릴스 취득이 분해기로 이어지는지 손으로 확인한다**

Run:

```bash
./scripts/fetch-ref.sh "https://www.instagram.com/reel/RefPost0022/" /tmp/lt-smoke-$$ && ./scripts/analyze-reel.sh /tmp/lt-smoke-$$/source.mp4 /tmp/lt-smoke-$$
```

Expected: `hook.png` · `cuts.png` · `report.txt` 가 생기고 `report.txt` 에 `컷 수` 줄이 있다.
확인 후 `rm -rf /tmp/lt-smoke-$$`.

- [ ] **Step 6: 커밋**

```bash
chmod +x scripts/fetch-ref.sh scripts/fetch-ref.test.sh
git add scripts/fetch-ref.sh scripts/fetch-ref.test.sh
git commit -m "URL 한 줄을 분석할 수 있는 파일로 바꾸는 취득기를 심는다"
```

---

### Task 4: `reverse-ref.py` — 역설계 리포트와 교차 변환

**Files:**
- Create: `scripts/reverse-ref.py`
- Test: `scripts/reverse-ref.test.sh`

**Interfaces:**
- Consumes: Task 2 의 `meta.json` 스키마 · `analyze-reel.sh` 의 `report.txt` 형식
  (`길이 : <float>s` · `컷 수 : <int> (…)` · `컷 밀도 : <float> 컷/초`)
- Produces:
  - CLI: `python3 scripts/reverse-ref.py <ref디렉터리> --target reel|cardnews`
  - 출력 파일: `<ref디렉터리>/analysis.md`
  - 함수: `unfold(slides: int) -> dict` · `fold(cuts: int) -> dict` — 키는
    `source`(int) · `target`(int) · `action`(str "병합"|"분할"|"그대로") · `count`(int)

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/reverse-ref.test.sh`:

```bash
#!/usr/bin/env bash
# reverse-ref.py 동작 검증
#
# 🔴 여기서 재는 건 «셀 수 있는 것»뿐이다 — 컷/장 개수, 참여율, 교차 변환 산수.
#    훅 유형·North Star 판정은 뜻을 읽어야 하므로 스크립트가 «빈 칸»만 찍는지 본다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── 픽스처 A: 캐러셀 10장 ───────────────────────────────────────────────────
mkdir -p "$TMP/carousel"
cat > "$TMP/carousel/meta.json" <<'JSON'
{"shortcode":"RefPost0006","url":"https://www.instagram.com/p/RefPost0006/",
 "platform":"instagram","kind":"carousel","account":"benchmark_l","account_name":"벤치마크 계정 표시명",
 "posted":"2026-07-16",
 "caption":"아직 관계에 서툰 우리 아이들은 거절을 나쁜 행동이라고 오해하기도 합니다. 하지만 싫을 때 분명하게 거절해야 자신을 지킬 수 있습니다. 우리 아이는 어떤가요? 🙂",
 "likes":246,"comments":5,
 "engagement":0.0203,"media_count":10,"fetched":"2026-08-23"}
JSON

# ── 픽스처 B: 릴스 4컷 ──────────────────────────────────────────────────────
mkdir -p "$TMP/reel"
cat > "$TMP/reel/meta.json" <<'JSON'
{"shortcode":"RefPost0022","url":"https://www.instagram.com/reel/RefPost0022/",
 "platform":"instagram","kind":"video","account":"benchmark_l","account_name":"벤치마크 계정 표시명",
 "posted":"2026-08-01","caption":"훅 한 줄","likes":1200,"comments":84,
 "engagement":0.07,"media_count":1,"fetched":"2026-08-23","duration":149.73,
 "width":1080,"height":1920}
JSON
cat > "$TMP/reel/report.txt" <<'TXT'
# 릴스 분석 — reel

길이      : 149.733333s
해상도    : 1080x1920
컷 수     : 4 (장면 전환 임계 0.30)
컷 밀도    : 0.027 컷/초  (초당 시각 변화량)
TXT

r() { python3 scripts/reverse-ref.py "$1" --target "$2" >/dev/null && cat "$1/analysis.md"; }

echo "── 캐러셀 10장 → 카드뉴스 (직결)"
OUT="$(r "$TMP/carousel" cardnews)"
t "원본 수치"              "$OUT" '246'
t "참여율 표기"            "$OUT" '0\.0203'
t "장 10 인식"             "$OUT" '10'
t "직결이라 변환 없음"      "$OUT" '(직결|그대로)'

echo "── 캐러셀 10장 → 릴스 (펴기: 본문 8 → 목표 8컷, 병합 1)"
OUT="$(r "$TMP/carousel" reel)"
t "펴기라고 적는다"         "$OUT" '펴기'
t "목표 8컷"               "$OUT" '8컷'
t "병합 1건"               "$OUT" '병합.*1'

echo "── 릴스 4컷 → 릴스 (직결)"
OUT="$(r "$TMP/reel" reel)"
t "컷 수 4"                "$OUT" '4'
t "컷 밀도"                "$OUT" '0\.027'
t "우리 기준선 대조"        "$OUT" '0\.309'

echo "── 릴스 4컷 → 카드뉴스 (접기: 본문 3 → 목표 5, 분할 2)"
OUT="$(r "$TMP/reel" cardnews)"
t "접기라고 적는다"         "$OUT" '접기'
t "분할 2건"               "$OUT" '분할.*2'
t "1장·8장 고정 명시"       "$OUT" '1장'

echo "── 🔴 못 재는 건 판정하지 않는다"
OUT="$(r "$TMP/carousel" cardnews)"
t "훅 유형은 빈 칸"         "$OUT" '훅 유형.*(미판정|_+|채울)'
t "North Star 빈 칸"       "$OUT" 'North Star.*(미판정|_+|채울)'
t "참여율 판정 보류 명시"    "$OUT" '적기만 하고 판정하지 않는다'
t "터진 것만 넣는다는 전제"   "$OUT" '터진 것'

echo "── 말투 — 형태 지표 (사용자 확정: 글 톤까지 이식한다)"
OUT="$(r "$TMP/carousel" cardnews)"
t "문장 수를 센다"          "$OUT" '문장 \*\*4개\*\*'
t "종결어미 분포"           "$OUT" '합니다체 2'
t "질문 문장 1개"           "$OUT" '질문 문장 1개'
t "이모지 1개"              "$OUT" '이모지 1개'
t "호칭 잡아냄"             "$OUT" '우리 아이'
t "🔴 합니다체 우세로 잡는다" "$OUT" '합니다체.*우세다'
t "🔴 어미 이식 금지라고 말한다" "$OUT" '어미는 이식하지 않는다'
t "절대룰 1 이 이긴다"       "$OUT" '절대룰 1'
t "대사는 그림에서 읽으라고 한다" "$OUT" 'subs-.*png'

echo "── 🔴 표 칸에 든 «|» 가 표를 쪼개지 않는다 (계정 표시명에 실제로 있었다)"
mkdir -p "$TMP/pipe"
python3 - "$TMP/pipe/meta.json" <<'PY'
import json, sys
json.dump({"shortcode":"PIPE","url":"https://www.instagram.com/p/PIPE/","platform":"instagram",
 "kind":"carousel","account":"benchmark_l","account_name":"벤치마크 계정 표시명 | 육아 정보 계정",
 "posted":"2026-07-16","caption":"짧아요.","likes":10,"comments":1,"engagement":0.1,
 "media_count":8,"fetched":"2026-08-23"}, open(sys.argv[1],"w"), ensure_ascii=False)
PY
OUT="$(r "$TMP/pipe" cardnews)"
t "표시명의 | 가 이스케이프됐다" "$OUT" '요즘엄마 \\\| 우리아이'
# 표 구분자로 «살아있는» | 만 센다 — 마크다운 렌더러가 칸을 가르는 것과 같은 기준이다.
# 계정 줄은 `| 계정 | @acc (…) |` 이므로 살아있는 | 가 정확히 3개여야 한다.
t "계정 줄의 살아있는 | 는 3개" \
  "$(python3 -c "
import re,sys
row=[l for l in sys.stdin.read().splitlines() if l.startswith('| 계정 ')][0]
print(len(re.findall(r'(?<!\\\\)\|', row)))
" <<< "$OUT")" '^3$'

echo "── 🔴 해요체가 아니면 어미를 이식하지 않는다 (명사형 우세도 포함)"
mkdir -p "$TMP/nouny"
python3 - "$TMP/nouny/meta.json" <<'PY'
import json, sys
json.dump({"shortcode":"NOUN","url":"https://www.instagram.com/p/NOUN/","platform":"instagram",
 "kind":"carousel","account":"acc","account_name":"acc","posted":"2026-07-16",
 "caption":"육아 정보. 발달 단계. 놀이 방법. 우리 아이 관찰.",
 "likes":10,"comments":1,"engagement":0.1,"media_count":8,"fetched":"2026-08-23"}, open(sys.argv[1],"w"), ensure_ascii=False)
PY
OUT="$(r "$TMP/nouny" cardnews)"
t "명사형 우세로 잡는다"        "$OUT" '명사형'
t "어미 이식 금지라고 말한다"    "$OUT" '어미는 이식하지 않는다'
tn "«규격과 맞는다»고 말하지 않는다" "$OUT" '어미가 우리 규격\(해요체\)과 맞는다'

echo "── 판정란에 대사·기획이 있다"
t "훅 문형 뼈대 칸"         "$OUT" '훅 문형 뼈대'
t "기획 각도 칸"            "$OUT" '기획 각도'
t "대사 리듬 칸"            "$OUT" '대사 리듬'

echo "── 🔴 댓글 본문이 리포트에 새지 않는다"
tn "댓글 본문 없음"         "$OUT" '(comment_text|top_comments|댓글 본문:)'

echo "── 인자 계약"
OUT="$(python3 scripts/reverse-ref.py "$TMP/없는폴더" --target reel 2>&1 || true)"
t "없는 폴더면 실패"        "$OUT" 'meta.json'

echo
[ $FAIL -eq 0 ] && echo "✅ reverse-ref.py 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
```

- [ ] **Step 2: 실패를 확인한다**

Run: `bash scripts/reverse-ref.test.sh`
Expected: FAIL — `can't open file '.../scripts/reverse-ref.py'`

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/reverse-ref.py`:

```python
#!/usr/bin/env python3
"""벤치마크 한 편을 «이식할 구조»로 접는다 — meta.json (+report.txt) → analysis.md.

    python3 scripts/reverse-ref.py data/inbox/ref/RefPost0006 --target reel
    python3 scripts/reverse-ref.py data/inbox/ref/RefPost0006 --target cardnews

🔴 «칸»은 입력이 뭐냐가 아니라 뭘 만들래다. --target 이 출력 포맷이고, meta.json 의
   kind 가 입력 형태다. 둘이 어긋나면 교차 변환(펴기·접기)이 붙는다.

🔴 못 재는 건 안 잰다 (check-comment.py 와 같은 철학). 여기서 재는 건 개수·비율·산수뿐이고,
   훅 유형과 North Star 판정은 **빈 칸으로 남긴다** — 그림을 봐야 하는 판단이라
   기계가 채우면 그럴듯한 거짓말이 된다. 사람 또는 hook.png 를 본 AI 가 채운다.

🔴 참여율은 «적기만 하고 판정하지 않는다». 계정 평균이 없으면 0.02 가 높은지 낮은지
   말할 수 없다. 표본이 쌓이면 기준선을 정하고 그때 판정을 연다.
"""
from __future__ import annotations
import argparse, json, os, re, sys

# ── 우리 규격 (문서가 진실, 여기는 그 사본이다) ──────────────────────────────
REEL_CUT_MIN, REEL_CUT_MAX = 5, 8      # .claude/skills/make-reel — 5~8컷
CARD_BODY_MIN, CARD_BODY_MAX = 5, 7    # DESIGN-STANDARD.md:40 — 1장·8장 고정, 2~7장 변형
CARD_BODY_TARGET = 6                   # 8장 기본에서 본문 여섯 칸
OUR_CUT_DENSITY = 0.309                # 실측 기준선 — analyze-reel.sh 헤더의 아카이브 대조값

RE_DUR     = re.compile(r"^\s*길이\s*:\s*([\d.]+)s", re.M)
RE_CUTS    = re.compile(r"^\s*컷 수\s*:\s*(\d+)", re.M)
RE_DENSITY = re.compile(r"^\s*컷 밀도\s*:\s*([\d.]+)", re.M)


def clamp(n: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, n))


def unfold(slides: int) -> dict:
    """캐러셀 N장 → 릴스 컷. 첫 장은 훅 컷, 마지막 장(대개 CTA·브랜드)은 버린다."""
    body = max(slides - 2, 1)          # 훅·CTA 제외한 본문 장수
    want = body + 1                    # 훅 컷 하나를 더한다
    target = clamp(want, REEL_CUT_MIN, REEL_CUT_MAX)
    if want > target:
        return {"source": slides, "target": target, "action": "병합", "count": want - target}
    if want < target:
        return {"source": slides, "target": target, "action": "분할", "count": target - want}
    return {"source": slides, "target": target, "action": "그대로", "count": 0}


def fold(cuts: int) -> dict:
    """릴스 M컷 → 카드뉴스 본문 장. 훅 컷은 1장으로 빠지고, 8장은 우리 CTA다."""
    body = max(cuts - 1, 1)
    target = clamp(body, CARD_BODY_MIN, CARD_BODY_MAX)
    if body > target:
        return {"source": cuts, "target": target, "action": "병합", "count": body - target}
    if body < target:
        return {"source": cuts, "target": target, "action": "분할", "count": target - body}
    return {"source": cuts, "target": target, "action": "그대로", "count": 0}


def read_report(path: str) -> dict:
    if not os.path.exists(path):
        return {}
    txt = open(path, encoding="utf-8").read()
    out = {}
    for key, rx, cast in (("duration", RE_DUR, float), ("cuts", RE_CUTS, int),
                          ("density", RE_DENSITY, float)):
        m = rx.search(txt)
        if m:
            out[key] = cast(m.group(1))
    return out


# ── 말투 — 셀 수 있는 것만 센다 ──────────────────────────────────────────────
# 🔴 «글 톤을 이식한다»는 사용자 확정 요구다(2026-08-23). 다만 톤의 «느낌»은 못 잰다.
#    여기서 재는 건 형태뿐이다 — 종결어미·문장 길이·질문 비율·호칭. 느낌은 사람이 읽는다.
RE_SENT = re.compile(r"[^.!?…\n]+[.!?…]?")
ENDINGS = {
    "해요체": re.compile(r"(요|죠|네요|까요|세요)\s*[.!?…]?\s*$"),
    "합니다체": re.compile(r"(습니다|합니다|입니다|됩니다|십시오)\s*[.!?…]?\s*$"),
    "반말": re.compile(r"(다|야|어|지|네|자|까|래)\s*[.!?…]?\s*$"),
    "명사형": re.compile(r"[가-힣]{2,}\s*[.!?…]?\s*$"),
}
RE_EMOJI = re.compile("[\U0001F300-\U0001FAFF☀-➿]")
ADDRESS = ("엄마", "아빠", "부모", "여러분", "우리 아이", "아이가", "너", "당신")


def tone(caption: str) -> dict:
    """캡션의 형태적 말투 지표. 뜻이 아니라 형태만 본다."""
    sents = [s.strip() for s in RE_SENT.findall(caption) if s.strip()]
    if not sents:
        return {"sentences": 0}

    counts = {k: 0 for k in ENDINGS}
    for s in sents:
        for name, rx in ENDINGS.items():          # 순서가 곧 우선순위 — 해요체가 반말보다 먼저다
            if rx.search(s):
                counts[name] += 1
                break

    lens = [len(s) for s in sents]
    return {
        "sentences": len(sents),
        "avg_len": round(sum(lens) / len(lens), 1),
        "max_len": max(lens),
        "endings": counts,
        "questions": sum(1 for s in sents if s.rstrip().endswith("?")),
        "emoji": len(RE_EMOJI.findall(caption)),
        "address": [w for w in ADDRESS if w in caption],
    }


def cell(v) -> str:
    """마크다운 표 칸 — 값에 든 `|` 가 칸을 쪼개지 못하게 막는다.

    🔴 실측(2026-08-23): 계정 표시명이 «벤치마크 계정 표시명 | 육아 정보 계정» 였고,
       그대로 넣으니 표 한 줄이 칸 세 개로 갈려 렌더가 무너졌다. 남의 캡션·계정명은
       우리가 고른 문자가 아니다 — 항상 막는다.
    """
    return str(v).replace("|", "\\|")


def render(m: dict, rep: dict, target: str) -> str:
    kind = m["kind"]
    L = []
    a = L.append

    a(f"# 역설계 — {m['shortcode']} → {'릴스' if target == 'reel' else '카드뉴스'}")
    a("")
    a(f"> 원본 {m['url']}")
    a(f"> 받은 날 {m['fetched']} · 이 문서는 **구조 분석**이다. 원문 문장·이미지는 이식하지 않는다 (ADR-0012 §2).")
    a("")

    # ── 원본 ────────────────────────────────────────────────────────────────
    a("## 원본")
    a("")
    a("| | |")
    a("|---|---|")
    a(f"| 계정 | @{cell(m['account'])} ({cell(m['account_name'])}) |")
    a(f"| 게시 | {m['posted']} |")
    a(f"| 형태 | {kind} · 미디어 {m['media_count']}개 |")
    if kind == "video" and m.get("duration"):
        a(f"| 길이 | {m['duration']}s ({m.get('width')}×{m.get('height')}) |")
    a(f"| 좋아요 | {m['likes']} |")
    a(f"| 댓글 | {m['comments']} |")
    a(f"| 참여율 | {m['engagement']} (댓글÷좋아요) |")
    a("")
    a("🔴 참여율은 **적기만 하고 판정하지 않는다.** 이 계정의 평소 값을 모르면 높은지 낮은지"
      " 말할 수 없다. 그리고 애초에 판정할 일이 아니다 — **사용자가 «터진 것»만 골라 넣는다**"
      " (2026-08-23 확정). 수요 판정은 URL 을 고른 순간 이미 끝났다.")
    a("")

    # ── 말투 ────────────────────────────────────────────────────────────────
    tn = tone(m["caption"])
    a("## 말투 — 형태 지표")
    a("")
    if not tn["sentences"]:
        a("- 캡션이 비어 있다. 말투는 `subs-*.png` 의 자막에서 읽어야 한다")
    else:
        end = tn["endings"]
        top = max(end, key=end.get) if any(end.values()) else "판별 불가"
        a(f"- 문장 **{tn['sentences']}개** · 평균 **{tn['avg_len']}자** · 최장 {tn['max_len']}자")
        a(f"- 종결어미: " + " · ".join(f"{k} {v}" for k, v in end.items() if v) + f" → **{top}** 우세")
        a(f"- 질문 문장 {tn['questions']}개 · 이모지 {tn['emoji']}개")
        a(f"- 호칭: {', '.join(tn['address']) if tn['address'] else '없음'}")
        a("")
        # 🔴 «해요체가 아니면 전부 이식 금지»로 가른다. 예전엔 합니다체·반말만 막고 나머지를
        #    «맞는다»로 흘렸는데, 실측에서 **명사형 우세**인 캡션에 「어미가 우리 규격과 맞는다」가
        #    찍혔다(2026-08-23). 해시태그·명사 나열이 많으면 명사형이 이긴다 — 그건 우리 어미가 아니다.
        if top == "해요체":
            a("- 어미가 우리 규격(해요체)과 맞는다. 문장 길이·리듬·호칭까지 이식 가능하다")
        else:
            a(f"🔴 **원본은 «{top}» 우세다. 어미는 이식하지 않는다.** 절대룰 1(해요체 하나로)이"
              " 벤치마크를 이긴다. 가져올 건 문장 «길이·리듬·호칭·문형»이지 어미가 아니다.")
    a("")
    a(f"🔴 **대사 원문은 `subs-*.png` 에서 읽는다** (릴스) 또는 받은 슬라이드 이미지에서 읽는다"
      f" (캐러셀). 읽어서 **문형 뼈대**를 가져오고, 문장은 새로 쓴다 (ADR-0012 §2).")
    a("")

    # ── 구조 ────────────────────────────────────────────────────────────────
    a("## 구조")
    a("")
    if rep.get("cuts"):
        d = rep.get("density")
        a(f"- 컷 **{rep['cuts']}개** · 길이 {rep.get('duration')}s")
        if d is not None:
            ratio = round(OUR_CUT_DENSITY / d, 1) if d else None
            a(f"- 컷 밀도 **{d} 컷/초** — 우리 아카이브 기준선 {OUR_CUT_DENSITY} 대비 "
              + (f"**{ratio}배 느리다**" if ratio and ratio >= 1 else f"**{round(1/ratio,1)}배 빠르다**" if ratio else "비교 불가"))
        a("- 훅 첫 3초는 `hook.png` 1~3번 칸에서 읽는다 (0.2초 간격 타일)")
    else:
        a(f"- 장 **{m['media_count']}개** — 파일 이름 순서가 장 순서다")
        a("- 카드뉴스는 장 순서 자체가 흐름 레시피다. `docs/RECIPES.md` 의 어느 흐름에 가까운지 대조한다")
    a("")

    # ── 교차 변환 ───────────────────────────────────────────────────────────
    a("## 이 칸으로 옮기기")
    a("")
    if target == "reel" and kind != "video":
        c = unfold(m["media_count"])
        a(f"**펴기** — 캐러셀 {c['source']}장 → 릴스 **{c['target']}컷**")
        a("")
        a("- 첫 장 → 훅 컷. 마지막 장(원본 CTA·브랜드)은 **버린다** — 우리 CTA 는 엔드카드가 따로다")
        a(f"- 본문 {max(c['source']-2,1)}장을 컷으로 편다 → **{c['action']} {c['count']}건**"
          if c["action"] != "그대로" else "- 본문 장수가 그대로 컷 수에 맞는다")
        a("- 장 하나에 문장이 둘이면 컷 둘로 쪼갠다. 컷 길이는 기존 읽기속도 규칙이 정한다")
    elif target == "cardnews" and kind == "video":
        c = fold(rep.get("cuts") or 1)
        a(f"**접기** — 릴스 {c['source']}컷 → 카드뉴스 본문 **{c['target']}장** (총 {c['target']+2}장)")
        a("")
        a("- **1장은 훅, 마지막 장은 우리 CTA 로 못 박혀 있다** (DESIGN-STANDARD.md). 원본과 무관하다")
        a(f"- 훅 컷 → 1장. 나머지 {max(c['source']-1,1)}컷을 본문에 접는다 → **{c['action']} {c['count']}건**"
          if c["action"] != "그대로" else "- 훅 컷 → 1장. 나머지 컷이 본문 칸에 그대로 맞는다")
        a("- 컷을 다 살리지 않는다. **훅 · 전환점 · 착지**만 남기고 중간은 병합한다")
    else:
        a("**직결** — 입력 형태와 출력 칸이 같다. 구조를 **그대로** 옮긴다.")
        a("")
        a("- 순서와 낙차 위치만 이식하고, 문장·그림은 새로 쓴다")
    a("")

    # ── 판정란 (기계가 못 채운다) ────────────────────────────────────────────
    a("## 판정 — 여기는 사람/AI 가 채운다")
    a("")
    a("기계는 개수와 비율만 안다. 아래는 그림과 문장을 **봐야** 채워진다. 근거 인용 없이 채우지 않는다.")
    a("")
    a("| 항목 | 판정 | 근거 |")
    a("|------|------|------|")
    a("| **훅 유형** (`docs/HOOKS.md` 3극) | ⬜ 미판정 | `hook.png` 1~3번 칸에서 인용 |")
    a("| **훅 문형 뼈대** | ⬜ 미판정 | 훅 한 줄을 «○○이 △△할 때» 꼴로 골라내 적는다 |")
    a("| **기획 각도** — 무엇을 약속하고 무엇으로 갚나 | ⬜ 미판정 | 첫 줄의 약속 ↔ 착지의 회수 |")
    a("| **대사 리듬** — 한 컷/장에 몇 문장, 몇 자 | ⬜ 미판정 | `subs-*.png` 또는 슬라이드 이미지 |")
    a("| **어디서 꺾이나** (낙차 지점) | ⬜ 미판정 | `cuts.png` 몇 번째 컷 |")
    a("| **North Star** — 소비↔창작 | ⬜ 미판정 | 버릴 이유가 있나. 있으면 **여기서 죽인다** |")
    a("| **이식할 것** (구조·톤) | ⬜ 미판정 | 훅 유형·컷 순서·감정 곡선·문형 뼈대·문장 리듬 |")
    a("| **버릴 것** | ⬜ 미판정 | 문장·이미지·클립 원문은 **무조건** 버린다. 어미가 우리 규격과 다르면 어미도 |")
    a("")
    a("🔴 North Star 는 «만들 이유»가 아니라 «버릴 이유»다. 여기가 **비용 0원 지점**이다 —"
      " 버릴 편은 대본을 쓰기 전에 버린다.")
    a("")

    a("## 원본 캡션 (참고 · 이식 금지)")
    a("")
    a("```")
    a(m["caption"].strip() or "(없음)")
    a("```")
    a("")
    return "\n".join(L)


def main() -> int:
    ap = argparse.ArgumentParser(description="벤치마크 한 편 → 이식할 구조")
    ap.add_argument("refdir", help="fetch-ref.sh 가 만든 디렉터리")
    ap.add_argument("--target", required=True, choices=["reel", "cardnews"],
                    help="어느 칸에 넣었나 — 만들 포맷")
    a = ap.parse_args()

    meta_path = os.path.join(a.refdir, "meta.json")
    if not os.path.exists(meta_path):
        print(f"❌ meta.json 이 없다: {meta_path} — fetch-ref.sh 를 먼저 돌려라", file=sys.stderr)
        return 1

    m = json.load(open(meta_path, encoding="utf-8"))
    rep = read_report(os.path.join(a.refdir, "report.txt"))

    out = os.path.join(a.refdir, "analysis.md")
    with open(out, "w", encoding="utf-8") as f:
        f.write(render(m, rep, a.target))

    print(f"✅ {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: 통과를 확인한다**

Run: `bash scripts/reverse-ref.test.sh`
Expected: `✅ reverse-ref.py 전부 통과` · 종료코드 0

- [ ] **Step 5: 커밋**

```bash
chmod +x scripts/reverse-ref.py scripts/reverse-ref.test.sh
git add scripts/reverse-ref.py scripts/reverse-ref.test.sh
git commit -m "남의 편을 «이식할 구조»로 접고, 칸이 다르면 펴거나 접는다"
```

---

### Task 5: `ref-subtitles.sh` — 대사를 읽을 수 있게 편다

사용자 확정 2026-08-23: **구조만이 아니라 대사·글 톤·기획 각도까지 이식한다.** 릴스의 대사는
화면에 박힌 자막에 있는데, 이 환경엔 음성인식(whisper 계열)이 **하나도 설치돼 있지 않다**(실측).
그래서 자막을 프레임에서 읽는다. 그런데 `cuts.png` 는 컷당 한 장이라 149초 릴스에서 4줄만 나온다 —
대본을 뽑기엔 턱없다. 일정 간격 타일이 따로 필요하다.

**Files:**
- Create: `scripts/ref-subtitles.sh`
- Test: `scripts/ref-subtitles.test.sh`

**Interfaces:**
- Consumes: Task 3 이 만든 `<ref>/source.mp4`
- Produces:
  - CLI: `./scripts/ref-subtitles.sh <입력.mp4> [출력디렉터리]`
  - 산출: `subs-01.png … subs-NN.png` — 1.2초 간격 프레임을 6열×4행(24칸)씩 타일
  - stdout 마지막 줄: `covered <초>s of <총초>s in <N> page(s)` — Task 6 문서가 이 형식을 인용한다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/ref-subtitles.test.sh`:

```bash
#!/usr/bin/env bash
# ref-subtitles.sh 동작 검증
#
# 🔴 픽스처는 ffmpeg 로 그 자리에서 만든다 — 외부 영상 파일에 의존하면 테스트가 썩는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

command -v ffmpeg >/dev/null 2>&1 || { echo "⏭  ffmpeg 없음 — 건너뜀"; exit 0; }

echo "── 픽스처 생성 (12초 세로 영상)"
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=270x480:rate=10:duration=12" \
       -pix_fmt yuv420p "$TMP/short.mp4" -y
# 40초 — 두 페이지(24칸 초과)를 강제한다
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=270x480:rate=10:duration=40" \
       -pix_fmt yuv420p "$TMP/long.mp4" -y

echo "── 인자 계약"
OUT="$(./scripts/ref-subtitles.sh 2>&1 || true)"
t "인자 없으면 사용법"     "$OUT" '사용법'
OUT="$(./scripts/ref-subtitles.sh "$TMP/없다.mp4" 2>&1 || true)"
t "없는 파일이면 거절"     "$OUT" '없다'

echo "── 12초 → 10칸(12칸 한 장에 들어감), 한 페이지"
OUT="$(./scripts/ref-subtitles.sh "$TMP/short.mp4" "$TMP/o1" 2>&1)"
t "subs-01.png 생성"       "$(ls "$TMP/o1" 2>/dev/null)" 'subs-01\.png'
t "두 번째 페이지 없음"     "$(ls "$TMP/o1" 2>/dev/null | grep -c 'subs-02' || true)" '^0$'
t "커버리지 한 줄"          "$OUT" 'covered .* of .* in 1 page'

echo "── 40초 → 33칸 안팎, 여러 페이지"
OUT="$(./scripts/ref-subtitles.sh "$TMP/long.mp4" "$TMP/o2" 2>&1)"
t "subs-02.png 생성"       "$(ls "$TMP/o2" 2>/dev/null)" 'subs-02\.png'
t "커버리지 2장 이상"       "$OUT" 'in [2-9][0-9]* page'

echo "── 🔴 타일이 실제로 480px 폭인가 (대사 가독성의 근거)"
t "TILE_W 기본값 480"      "$(grep -E '^TILE_W=' scripts/ref-subtitles.sh)" '480'
if command -v sips >/dev/null 2>&1; then
  W="$(sips -g pixelWidth "$TMP/o1/subs-01.png" 2>/dev/null | tail -1 | tr -dc '0-9')"
  t "subs-01.png 폭 = 480×4열 = 1920" "$W" '^1920$'
fi

echo "── 🔴 고정 이름 금지 (CLAUDE.md §5)"
SRC="$(cat scripts/ref-subtitles.sh)"
t "임시 경로에 \$\$ 를 쓴다" "$SRC" '\$\$'
t "trap 으로 치운다"        "$SRC" 'trap'

echo "── 셸 문법"
t "bash -n 통과"           "$(bash -n scripts/ref-subtitles.sh 2>&1 && echo OK)" 'OK'

echo
[ $FAIL -eq 0 ] && echo "✅ ref-subtitles.sh 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
```

- [ ] **Step 2: 실패를 확인한다**

Run: `bash scripts/ref-subtitles.test.sh`
Expected: FAIL — `./scripts/ref-subtitles.sh: No such file or directory`

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/ref-subtitles.sh`:

```bash
#!/usr/bin/env bash
# ref-subtitles.sh — 화면에 박힌 자막을 «읽을 수 있는 그림»으로 편다
#
# 왜: 대사·글 톤을 이식하려면 상대가 뭐라고 썼는지 읽어야 한다. 이 환경엔 음성인식이
#     설치돼 있지 않고(2026-08-23 실측), 인스타는 자막 트랙을 안 준다. 남는 길은
#     화면에 박힌 자막뿐이다. analyze-reel.sh 의 cuts.png 는 컷당 한 장이라
#     149초 릴스에서 4줄만 나온다 — 대본을 뽑기엔 모자라서 이 스크립트가 따로 있다.
#
# 경계: 읽으려고 펴는 것이지 옮기려고 펴는 게 아니다. 원본 문장을 산출물에 그대로
#      쓰지 않는다 (ADR-0012 §2). 이식하는 건 문형 뼈대·톤·기획 각도다.
#
# 사용법:
#   ./scripts/ref-subtitles.sh <입력.mp4> [출력디렉터리]
#
# 산출:
#   subs-01.png …  1.2초 간격 프레임을 6열×4행(24칸)씩 타일. 좌상 → 우하 순서.
set -euo pipefail

INTERVAL="${INTERVAL:-1.2}"     # 초 — 자막 한 줄이 보통 1.5~3초 머문다
COLS="${COLS:-4}"
ROWS="${ROWS:-3}"
# 🔴 480 은 실측으로 정한 값이다 (2026-08-23). 270 으로 6×4 를 만들어 실제 릴스를 열어 보니
#    큰 제목만 읽히고 **대사가 안 읽혔다** — 1080 폭을 4배 줄이면 자막이 10px 남짓이 된다.
#    480(2.25배 축소)에서 «여보 나도 / 밥하고 설거지하고 / 맨날 누워있는 줄 알겠지?» 가 전부 읽혔다.
#    타일을 키운 만큼 한 장에 든 칸은 24 → 12 로 줄었다. 읽히지 않는 타일은 0장과 같다.
TILE_W="${TILE_W:-480}"
MAX_PAGES="${MAX_PAGES:-12}"    # 12칸 × 12장 = 144칸 ≈ 173초

die() { echo "❌ $*" >&2; exit 1; }

[ $# -ge 1 ] || die "사용법: $0 <입력.mp4> [출력디렉터리]"
IN="$1"
[ -f "$IN" ] || die "입력 파일이 없다: $IN"

command -v ffmpeg  >/dev/null 2>&1 || die "ffmpeg 가 없다 (brew install ffmpeg)"
command -v ffprobe >/dev/null 2>&1 || die "ffprobe 가 없다 (brew install ffmpeg)"

BASE="$(basename "${IN%.*}")"
OUT="${2:-data/inbox/ref/$BASE}"
mkdir -p "$OUT"

DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$IN")"

# 🔴 고정 이름을 쓰지 않는다 — 두 세션이 동시에 돌면 서로의 프레임을 덮는다 (CLAUDE.md §5).
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-subs-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

PER_PAGE=$(( COLS * ROWS ))

ffmpeg -hide_banner -loglevel error -i "$IN" \
       -vf "fps=1/$INTERVAL,scale=$TILE_W:-1" "$WORK/f%04d.png" -y

TOTAL="$(ls "$WORK"/f*.png 2>/dev/null | wc -l | tr -d ' ')"
[ "$TOTAL" -gt 0 ] || die "프레임을 하나도 못 뽑았다 — mp4 가 맞나: $IN"

PAGES=$(( (TOTAL + PER_PAGE - 1) / PER_PAGE ))
TRUNCATED=0
if [ "$PAGES" -gt "$MAX_PAGES" ]; then
  PAGES="$MAX_PAGES"
  TRUNCATED=1
fi

i=1
while [ "$i" -le "$PAGES" ]; do
  START=$(( (i - 1) * PER_PAGE + 1 ))
  ffmpeg -hide_banner -loglevel error \
         -start_number "$START" -i "$WORK/f%04d.png" \
         -frames:v 1 -vf "tile=${COLS}x${ROWS}" \
         "$OUT/subs-$(printf '%02d' "$i").png" -y
  i=$(( i + 1 ))
done

COVERED="$(python3 -c "print(round(min($TOTAL, $PAGES * $PER_PAGE) * $INTERVAL, 1))")"

echo "✅ $OUT/  ($PAGES page 씩 ${COLS}×${ROWS}, ${INTERVAL}초 간격, 좌상 → 우하)"
# 🔴 잘렸으면 조용히 넘어가지 않는다 — 조용한 절단은 «다 봤다»로 읽힌다.
[ "$TRUNCATED" = 1 ] && echo "⚠️  ${MAX_PAGES}페이지 상한에 걸려 뒷부분이 잘렸다. MAX_PAGES 를 올려라."
echo "covered ${COVERED}s of ${DUR%.*}s in $PAGES page(s)"
```

- [ ] **Step 4: 통과를 확인한다**

Run: `bash scripts/ref-subtitles.test.sh`
Expected: `✅ ref-subtitles.sh 전부 통과` · 종료코드 0

- [ ] **Step 5: 실제 릴스로 눈으로 확인한다**

Run:

```bash
./scripts/fetch-ref.sh "https://www.instagram.com/reel/RefPost0022/" /tmp/lt-subs-check-$$ && ./scripts/ref-subtitles.sh /tmp/lt-subs-check-$$/source.mp4 /tmp/lt-subs-check-$$ && ls -la /tmp/lt-subs-check-$$/subs-*.png
```

Expected: `subs-01.png` 이상이 생기고, **Read 로 열어 보면 대사가 읽힌다.**

🔴 이 확인을 건너뛰지 마라. 계획을 쓰던 중 실제로 이 단계에서 기본값이 틀렸다는 게 드러났다 —
`TILE_W=270`·6×4 로는 큰 제목만 읽히고 대사가 안 읽혔다. `480`·4×3 으로 바꾸고 나서야
「여보 나도 / 밥하고 설거지하고 / 맨날 누워있는 줄 알겠지?」가 전부 읽혔다.
**읽히지 않는 타일은 0장과 같다.** 안 읽히면 `TILE_W=640 COLS=3 ROWS=2` 로 더 키운다.

확인 후 `rm -rf /tmp/lt-subs-check-$$`.

- [ ] **Step 6: 커밋**

```bash
chmod +x scripts/ref-subtitles.sh scripts/ref-subtitles.test.sh
git add scripts/ref-subtitles.sh scripts/ref-subtitles.test.sh
git commit -m "대사를 읽으려고 자막 프레임을 일정 간격으로 편다"
```

---

### Task 6: 접수대 두 칸 — `QUEUE.md` 개편과 스킬 배선

**Files:**
- Modify: `docs/QUEUE.md` (전면 개편)
- Modify: `CLAUDE.md` (트리거 한 줄)
- Modify: `.claude/skills/make-reel/SKILL.md` (접수 경로 한 절)
- Modify: `.claude/skills/make-cardnews/SKILL.md` (접수 경로 한 절)

**Interfaces:**
- Consumes: Task 3 의 `fetch-ref.sh` CLI · Task 4 의 `reverse-ref.py` CLI
- Produces: 사람이 URL 을 넣는 **유일한 자리**. 다른 접수대를 만들지 않는다.

- [ ] **Step 1: `docs/QUEUE.md` 를 두 칸으로 갈아끼운다**

기존 내용(캡처 대기 3건 + B4 캡처 묶음)은 **ADR-0045 로 용도가 사라졌다.** 전체를 아래로 교체한다 — 다만 기존 URL 3건은 릴스/카드뉴스 칸으로 옮겨 살린다(사용자가 좋아한 UI 스타일이라 버릴 이유가 없다).

```markdown
# QUEUE — 벤치마크 접수대

> URL 한 줄을 칸에 넣으면 파이프라인이 받는다. **칸은 «입력이 뭐냐»가 아니라 «뭘 만들래»다** —
> 캐러셀 URL 을 릴스 칸에 넣으면 장 순서를 컷으로 편다.
> 취득은 공개·로그아웃 자동이다 ([ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md)).
> 사람이 하는 건 **URL 붙여넣기**와 **대본 승인** 둘뿐이다.

## 릴스 칸 — 여기 넣으면 릴스가 나온다

| URL | 넣은 날 | 왜 | 상태 |
|-----|---------|-----|------|
| https://www.instagram.com/p/RefPost0011/ | 2026-08-16 | 사용자가 좋아한 UI 스타일 | 대기 |

## 카드뉴스 칸 — 여기 넣으면 카드뉴스가 나온다

| URL | 넣은 날 | 왜 | 상태 |
|-----|---------|-----|------|
| https://www.instagram.com/p/RefPost0012/ | 2026-08-16 | 좋아한 UI 스타일 | 대기 |
| https://www.instagram.com/p/RefPost0006/ | 2026-08-16 | 좋아한 UI 스타일 (캐러셀 10장) | 대기 |

## 상태 값

`대기` → `취득됨` → `분석됨` → `대본` → `승인` → `제작` · 또는 `버림(North Star)`

상태는 파이프라인이 갱신한다. 사람은 URL 만 넣는다.

## 파이프라인이 하는 일

    ./scripts/fetch-ref.sh <url>                              # → data/inbox/ref/<shortcode>/
    ./scripts/analyze-reel.sh <ref>/source.mp4 <ref>          # 영상일 때만
    python3 scripts/reverse-ref.py <ref> --target reel        # 또는 --target cardnews
    → analysis.md 의 판정란을 채운다 (훅 유형 · North Star)
    → 죽지 않았으면 make-reel / make-cardnews 로 대본을 쓴다
    → 🚧 승인 (기존 게이트 ①에 합류 — 새 게이트를 만들지 않는다)

## 하지 않는 것

- 로그인·쿠키·가짜 계정으로 받지 않는다 ([ADR-0045](../../decisions/0045-public-logged-out-fetch-allowed.md) §2)
- 댓글 «본문»을 받지 않는다 — 좋아요·댓글수·참여율만 쓴다
- 받아온 문장·이미지·클립을 산출물에 쓰지 않는다 ([ADR-0012](../../decisions/0012-benchmark-boundary.md) §2)
```

- [ ] **Step 2: `CLAUDE.md` 트리거에 한 줄 넣는다**

찾을 것 (하네스 절의 **트리거:** 단락 첫 줄):

```
**트리거:** 카드뉴스 제작 요청 시 `make-cardnews`, **릴스/영상 제작 요청 시 `make-reel`**.
```

바로 뒤에 붙일 것:

```
**벤치마크 URL 이 오면** `docs/QUEUE.md` 의 칸에 먼저 적고 `scripts/fetch-ref.sh` 로 받는다 —
칸이 곧 만들 포맷이다(캐러셀 URL 을 릴스 칸에 넣으면 릴스를 만든다).
```

- [ ] **Step 3: 두 스킬에 접수 경로를 한 절씩 넣는다**

🔴 **절 이름은 `Phase 0-5` 다.** 두 스킬 모두 `Phase 0: 컨텍스트 확인` 을 이미 갖고 있다
(`make-reel/SKILL.md:460` · `make-cardnews/SKILL.md:34`). 이 레포는 끼워 넣는 단계에
`Phase N-M` 표기를 쓴다(`1-5`·`2-5`·`3-6`·`4-9`). 기존 `Phase 0` 바로 **뒤**, `Phase 1` 앞에 넣는다.

`.claude/skills/make-reel/SKILL.md` 의 `## Phase 1: 주제 선정` 바로 앞에 삽입:

```markdown
## Phase 0-5: 벤치마크 URL 접수 (선택 · ADR-0045)

`docs/QUEUE.md` 의 **릴스 칸**에서 왔다면 **Phase 1(주제 선정)과 Phase 1-5(구성 3안,
게이트 ⓪)를 건너뛴다** — 사용자가 URL 로 주제와 구조를 동시에 지정한 것이라
«구성 선택»이 성립하지 않는다. 대신 아래를 먼저 돌린다.

    ./scripts/fetch-ref.sh <url>
    ./scripts/analyze-reel.sh   data/inbox/ref/<shortcode>/source.mp4 data/inbox/ref/<shortcode>   # 입력이 영상일 때만
    ./scripts/ref-subtitles.sh  data/inbox/ref/<shortcode>/source.mp4 data/inbox/ref/<shortcode>   # 입력이 영상일 때만
    python3 scripts/reverse-ref.py data/inbox/ref/<shortcode> --target reel

**그림을 직접 읽어라.** `hook.png`(첫 3초) · `cuts.png`(컷 대표) · `subs-*.png`(자막 전체) 를
Read 로 열어 **원본 대사를 받아 적는다.** 이게 «대사·글 톤·기획까지 이식한다»(2026-08-23 확정)의
실물이다 — 스크립트는 형태 지표만 세고, 문장이 무슨 말을 하는지는 네가 읽어야 한다.

그다음 `analysis.md` 의 판정란(훅 문형 뼈대 · 기획 각도 · 대사 리듬 · 낙차 · North Star)을
**인용과 함께** 채운다. North Star 로 죽으면 여기서 끝낸다 — 비용 0원 지점이다.
살아남으면 `analysis.md` 의 «이식할 것»을 제약으로 **Phase 2(대본)** 으로 간다.

🔴 **어미는 이식하지 않는다.** `analysis.md` 말투 절이 원본을 합니다체·반말로 판정하면
그건 버린다 — 절대룰 1(해요체 하나로)이 벤치마크를 이긴다. 가져오는 건 문장 길이·리듬·호칭·문형이다.

🔴 입력이 캐러셀이었다면 `analysis.md` 에 «펴기» 결과가 들어 있다 — 장 순서를 컷으로
편 목표 컷 수다. 그 수를 그대로 받는다.

🔴 안전망은 그대로 남는다 — Phase 2-5(reel-referee, 게이트 ① 직전, 비용 0원)가
벤치마크 구조가 우리 릴스 문법과 맞는지 여전히 본다.

🔴 이식하는 건 구조뿐이다. 원본 문장·프레임을 storyboard 에 넣지 않는다 (ADR-0012 §2).
```

`.claude/skills/make-cardnews/SKILL.md` 의 `## Phase 1: 수집·분석` 바로 앞에 삽입:

```markdown
## Phase 0-5: 벤치마크 URL 접수 (선택 · ADR-0045)

`docs/QUEUE.md` 의 **카드뉴스 칸**에서 왔다면 **Phase 1(수집·분석)과 Phase 2(앵글 기획)를
건너뛴다** — 사용자가 URL 로 주제를 이미 지정한 것이다. 대신 아래를 먼저 돌린다.

    ./scripts/fetch-ref.sh <url>
    ./scripts/analyze-reel.sh   data/inbox/ref/<shortcode>/source.mp4 data/inbox/ref/<shortcode>   # 입력이 영상일 때만
    ./scripts/ref-subtitles.sh  data/inbox/ref/<shortcode>/source.mp4 data/inbox/ref/<shortcode>   # 입력이 영상일 때만
    python3 scripts/reverse-ref.py data/inbox/ref/<shortcode> --target cardnews

**그림을 직접 읽어라.** 캐러셀이면 받은 `01.jpg … NN.jpg` 를, 릴스였으면 `subs-*.png` 를
Read 로 열어 **원본 문장을 장별로 받아 적는다.** 이게 «대사·글 톤·기획까지 이식한다»
(2026-08-23 확정)의 실물이다 — 스크립트는 형태 지표만 세고, 뜻은 네가 읽어야 한다.

그다음 `analysis.md` 의 판정란(훅 문형 뼈대 · 기획 각도 · 대사 리듬 · 낙차 · North Star)을
**인용과 함께** 채운다. North Star 로 죽으면 여기서 끝낸다 — 비용 0원 지점이다.

🔴 **어미는 이식하지 않는다.** `analysis.md` 말투 절이 원본을 합니다체·반말로 판정하면
그건 버린다 — 절대룰 1(해요체 하나로)이 벤치마크를 이긴다. 가져오는 건 문장 길이·리듬·호칭·문형이다.

🔴 **Phase 2-5(레시피 선택)는 건너뛰지 않는다.** CLAUDE.md 가 «구조 다양성 필수 —
최근 3건과 다른 흐름»을 절대 요구로 걸어 뒀다. `analysis.md` 의 구조를 `docs/RECIPES.md`
레시피 하나에 매핑하고, 최근 3건과 겹치면 **벤치마크 구조를 그 제약 안에서 굽힌다.**
벤치마크가 우리 편성 규칙을 이기지 않는다.

살아남으면 `analysis.md` 의 «이식할 것»을 제약으로 **Phase 3(카피 작성)** 으로 간다.

🔴 입력이 릴스였다면 `analysis.md` 에 «접기» 결과가 들어 있다 — 컷을 다 살리지 않고
훅·전환점·착지만 남긴 장 구성이다. 그 장수를 그대로 받는다.

🔴 이식하는 건 구조뿐이다. 원본 문장·이미지를 slides.json 에 넣지 않는다 (ADR-0012 §2).
```

- [ ] **Step 4: 배선이 다 붙었는지 기계로 확인한다**

Run:

```bash
bash -c '
set -e
grep -q "릴스 칸" docs/QUEUE.md                     && echo "✓ 릴스 칸 있다"
grep -q "카드뉴스 칸" docs/QUEUE.md                 && echo "✓ 카드뉴스 칸 있다"
! grep -q "캡처 대기" docs/QUEUE.md                 && echo "✓ 옛 캡처 대기 표기가 없다"
grep -q "fetch-ref.sh" docs/QUEUE.md                && echo "✓ QUEUE 가 취득기를 가리킨다"
grep -q "fetch-ref.sh" CLAUDE.md                    && echo "✓ CLAUDE.md 트리거가 붙었다"
grep -q "target reel" .claude/skills/make-reel/SKILL.md         && echo "✓ make-reel Phase 0-5"
grep -q "target cardnews" .claude/skills/make-cardnews/SKILL.md && echo "✓ make-cardnews Phase 0-5"
[ "$(grep -cE "^## Phase 0:" .claude/skills/make-reel/SKILL.md)" = 1 ]     && echo "✓ make-reel 에 Phase 0 중복 없음"
[ "$(grep -cE "^## Phase 0:" .claude/skills/make-cardnews/SKILL.md)" = 1 ] && echo "✓ make-cardnews 에 Phase 0 중복 없음"
grep -q "Phase 2-5" .claude/skills/make-cardnews/SKILL.md      && echo "✓ 레시피 선택은 살아 있다"
'
```

Expected: ✓ 10줄. 「Phase 0 중복 없음」 두 줄이 특히 중요하다 — 새 절은 `Phase 0-5` 이지 `Phase 0` 이 아니다.

- [ ] **Step 5: 끝에서 끝까지 손으로 한 번 돌린다**

QUEUE 의 카드뉴스 칸 URL 하나로 **양방향**을 다 확인한다 (교차 변환이 이 계획의 유일한 새 로직이다).

Run:

```bash
./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0006/" /tmp/lt-e2e-$$ && python3 scripts/reverse-ref.py /tmp/lt-e2e-$$ --target cardnews && python3 scripts/reverse-ref.py /tmp/lt-e2e-$$ --target reel && grep -E "펴기|직결" /tmp/lt-e2e-$$/analysis.md
```

Expected: `--target cardnews` 는 «직결», `--target reel` 은 «펴기 … 8컷»이 나온다.
확인 후 `rm -rf /tmp/lt-e2e-$$`.

- [ ] **Step 6: 동시 실행에서 서로 안 밟는지 확인한다**

CLAUDE.md §5 — 고정 이름 충돌은 **순차 실행으로 못 잡는다.** 두 개를 동시에 돌린다.

Run:

```bash
( ./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0006/" /tmp/lt-a-$$ & ./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0012/" /tmp/lt-b-$$ & wait ) && python3 -c "import json;a=json.load(open('/tmp/lt-a-$$/meta.json'));b=json.load(open('/tmp/lt-b-$$/meta.json'));print('OK' if a['shortcode']!=b['shortcode'] else 'CROSSED')"
```

Expected: `OK`. `CROSSED` 가 나오면 임시 경로가 겹친 것이다 — `$$` 배선을 다시 본다.
확인 후 `rm -rf /tmp/lt-a-$$ /tmp/lt-b-$$`.

- [ ] **Step 7: 커밋**

```bash
git add docs/QUEUE.md CLAUDE.md .claude/skills/make-reel/SKILL.md .claude/skills/make-cardnews/SKILL.md
git commit -m "접수대를 릴스 칸·카드뉴스 칸 두 개로 갈아끼우고 두 스킬에 배선한다"
```

---

## 전체 검증 (모든 태스크 완료 후)

```bash
bash scripts/ref-meta.test.sh && bash scripts/fetch-ref.test.sh && bash scripts/reverse-ref.test.sh && bash scripts/ref-subtitles.test.sh
```

Expected: ✅ 4줄, 종료코드 0.

네트워크까지 포함한 전수:

```bash
LT_NET=1 bash scripts/fetch-ref.test.sh
```

## 코드로 못 잡는 검증 — 운영으로 확인한다 (스펙 §8)

| 무엇 | 어떻게 | 언제 |
|------|--------|------|
| **North Star 킬이 실제로 작동하나** | 첫 **3편**을 파이프라인에 태운다. 한 편도 ④에서 안 죽으면 판정란이 장식이라는 뜻이다 | 3편 소진 시 |
| 틀렸을 때 되돌리는 법 | 승인선을 **A(④ 뒤)** 로 옮긴다 — `analysis.md` 를 먼저 보여주고 앵글을 고르게 한다. 스펙 D4 를 갈음하는 ADR 을 쓴다 | 위가 실패하면 |

**이미 끝난 선행조건 (다시 하지 말 것):** `.claude/settings.json` 의 `Bash(yt-dlp:*)` 허용
규칙은 2026-08-23 에 넣고 실제 릴스 36MB 다운로드로 검증까지 마쳤다 (스펙 §9.1 해소).

## 이 계획이 하지 않는 것 (스펙 §7 재확인)

- 댓글 본문 취득 · 유료 스크래퍼 API · 인스타 로그인 · 자동 게시
- **새 승인 게이트 신설** — 기존 게이트 ①에 합류만 한다
- `analyze-reel.sh` 개조 (헤더 주석 2줄 제외)
- 틱톡·유튜브 입력 — 확장은 `fetch-ref.sh` 의 URL 판별 `case` 문 안에서만 갈린다
- 참여율 «판정» — 표본이 쌓일 때까지 적기만 한다 (스펙 §9.3)
