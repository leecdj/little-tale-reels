# 스토리 릴스 구현 계획

> 🔴 **상태: 중단 (2026-08-07).** Task 0·2·3만 실행됐고(989e5a4·dc14e56·aa78c42)
> 나머지는 **폐기한다.** 형식이 6컷 Kling에서 **상황↔해설 교차 7프레임**으로 바뀌었다 —
> [ADR-0010](../../decisions/_archive/0010-reel-format-hybrid-storyboard.md)이 권위다.
> **Task 4~9를 실행하지 마라.** `reel-cover.html`·`reel-subtitle.html`·`make-story-reel.sh`는
> 만들지 않는다. 현행 파이프라인은 `.claude/skills/make-reel/SKILL.md`가 정본이다.
> 살아있는 것: Task 1(Kling 화풍 검증 게이트)은 **아직 유효한 미실행 과제**다.
>
> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 밀리가 던지는 질문 하나로 시작하는 34~36초 애니메이션 릴스를, 제품 에셋 매핑 + Higgsfield MCP로 반자동 제작한다.

**Architecture:** reel-writer가 질문·6컷·감정태그를 만들면 → `card-map.json`이 제품 에셋 823장에서 컷별 카드를 고르고 → Higgsfield MCP(Kling 3.0)가 각 카드를 5초 클립으로 만들고 → 컷별로 자막 PNG를 오버레이해 붙인다. 전환은 하드컷(과거 xfade offset 계산이 버그의 원인이었다).

**Tech Stack:** bash · python3(표준 라이브러리만) · ffmpeg/ffprobe · headless Chrome(HTML→PNG) · Higgsfield MCP

## Global Constraints

스펙 `docs/specs/2026-08-02-reel-redesign-design.md`에서 그대로 가져온다. 모든 태스크에 암묵적으로 적용된다.

- **어투는 해요체 하나. 합니다체 금지** (`CLAUDE.md` 절대 규칙 1)
- **제품 직접 광고 금지.** CTA에서만 (`CLAUDE.md` 절대 규칙 2)
- **CTA 1순위 = 팔로우** (`CLAUDE.md` 절대 규칙 3)
- **아이 개인정보·얼굴·음성 수집 없음** (`CLAUDE.md` 절대 규칙 6)
- 길이 **34~36초** = 6클립 × 5초 + CTA 4~6초
- **첫 3초에 브랜드마크 없음**
- 한 컷 = 한 문장
- 캐릭터는 **밀리 고정**. 엄마는 **얼굴 없음**(손·뒷모습·자막만)
- 해상도 **1080×1920**, 30fps, yuv420p
- 비용 상한 **월 $X**. 초과 시 그 주는 스킵
- macOS bash 3.2 — **`mapfile` 금지** (`while IFS= read -r` 사용)
- headless Chrome은 스크린샷 후 종료하지 않는다 → `perl -e 'alarm N; exec @ARGV'` + **`|| true`** (exit 142가 `set -e`를 죽인다). 성공 판정은 **파일 존재**로
- 이 저장소에는 테스트 프레임워크가 없다. 검증 = **실제 실행 + 파일 존재 + ffprobe 수치 + 육안 검수**

---

## 파일 구조

| 파일 | 책임 |
|---|---|
| `brand/assets/cards` (심볼릭 링크) | 제품 에셋 823장 접근 |
| `brand/card-map.json` | 감정 태그 → 에셋 슬롯 패턴 매핑 |
| `scripts/pick-card.py` | 감정 태그 + 최근 사용 이력 → 카드 파일명 1개 선정 |
| `brand/templates/reel-cover.html` | 그리드용 커버 (3:4 안전영역) |
| `brand/templates/reel-subtitle.html` | 컷별 자막 오버레이 (투명 PNG) |
| `scripts/render-reel-assets.sh` | 위 두 HTML → PNG (Chrome) |
| `scripts/compose-story-reel.sh` | 클립 6개 + 자막 + CTA → reel.mp4 |
| `scripts/make-story-reel.sh` | 오케스트레이터 (위를 순서대로 호출) |
| `docs/QUESTIONS.md` | 기둥별 아이 질문 은행 |
| `docs/COST.md` | 크레딧 실소모 로그 |
| `scripts/_archive/` | 기존 릴스 파이프라인 보관 |

---

## Task 0: 저장소 준비 — 버전 관리 + 기존 파이프라인 보관

**Files:**
- Create: `scripts/_archive/` · `.gitignore`
- Move: `brand/templates/reel.html` · `scripts/_compose_reel.py` · `scripts/make-reel.sh` · `scripts/gen-narration.sh` → `scripts/_archive/`

**Interfaces:**
- Consumes: 없음
- Produces: 깨끗한 작업 기준점. 이후 모든 태스크가 여기서 출발한다

⚠️ **`little-tale-marketing`은 현재 git 저장소가 아니다.** Step 1은 사용자 승인이 필요하다. 승인하지 않으면 Step 1·2를 건너뛰고 Step 3부터 진행하되, 이후 모든 태스크의 "커밋" 스텝은 생략한다.

- [ ] **Step 1: git 저장소 초기화 (사용자 승인 필요)**

```bash
cd ~/dev/little-tale-marketing
git init
```

- [ ] **Step 2: .gitignore 작성**

`.gitignore`:
```
.env
_workspace/
logs/
output/drafts/*/veo/
output/drafts/*/vertical/
output/drafts/*/clips/
*.mp4
.DS_Store
```

`.mp4`를 제외하는 이유: 릴스 1편이 5~20MB라 저장소가 금방 부푼다. 최종본은 `output/approved/`에 남기되 git에는 안 넣는다.

- [ ] **Step 3: 기존 릴스 파이프라인 보관**

```bash
cd ~/dev/little-tale-marketing
mkdir -p scripts/_archive
mv brand/templates/reel.html scripts/_archive/reel.html
mv scripts/_compose_reel.py scripts/_archive/
mv scripts/make-reel.sh scripts/_archive/
mv scripts/gen-narration.sh scripts/_archive/
```

- [ ] **Step 4: 보관 이유를 README로 남긴다**

`scripts/_archive/README.md`:
```markdown
# 보관 — 동화책 페이지 넘김 릴스 (2026-08-02 중단)

정지 일러스트 + zoompan + slideleft 전환으로 만들던 릴스 파이프라인.

**중단 이유:** 카드뉴스에서 스와이프 통제권만 뺏은 물건이 됐다.
10페이지가 일러스트 4장을 돌려썼고 움직임의 정보량이 0이었다.

**지우지 않는 이유:** 형식 자체가 실패한 게 아니라 이 콘텐츠에 안 맞았을 뿐이다.
정적 슬라이드쇼 영상이 다시 필요해지면 여기서 시작한다.

대체 = `scripts/make-story-reel.sh` (스펙: `docs/specs/2026-08-02-reel-redesign-design.md`)
```

- [ ] **Step 5: 이동이 끝났는지 확인**

Run:
```bash
cd ~/dev/little-tale-marketing && ls scripts/_archive/ && ls brand/templates/
```
Expected: `_archive/`에 4개 파일 + README.md · `brand/templates/`에 `reel.html`이 **없음**

- [ ] **Step 6: 커밋** (Step 1을 건너뛰었으면 생략)

```bash
cd ~/dev/little-tale-marketing
git add -A
git commit -m "chore: 기존 릴스 파이프라인 보관, git 초기화

동화책 페이지 넘김 방식을 scripts/_archive/로 이동.
스토리 릴스 재설계 착수 (docs/specs/2026-08-02-reel-redesign-design.md).

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 1: ⛔ 화풍 검증 게이트 — Higgsfield MCP 연결 + Kling 클립 1개

**Files:**
- Create: `.mcp.json` · `docs/COST.md`
- Test: 수동 육안 검수

**Interfaces:**
- Consumes: 없음
- Produces: **이 태스크가 실패하면 Task 2~9를 만들지 않는다.** Kling이 밀리 화풍을 유지하는지가 설계 전체의 전제다

🔴 **이 태스크는 사용자 작업이 선행되어야 한다.** 계정 생성은 대신 할 수 없다.

- [ ] **Step 1: 사용자에게 Higgsfield 가입 요청**

사용자가 직접 해야 하는 일:
1. https://higgsfield.ai 에서 계정 생성 (**무료 플랜**으로 시작 — 아직 결제하지 않는다)
2. 무료 플랜의 **실제 크레딧 한도**를 확인해서 알려준다 (블로그에는 월 10크레딧으로 나오지만 미확인)

- [ ] **Step 2: MCP 서버 등록**

`.mcp.json`:
```json
{
  "mcpServers": {
    "higgsfield": {
      "type": "http",
      "url": "https://mcp.higgsfield.ai/mcp"
    }
  }
}
```

첫 사용 시 브라우저에서 OAuth 핸드셰이크가 일어난다. 비대화형 세션에서는 인증이 안 되므로 **대화형 세션에서 한 번 연결**해 둔다.

- [ ] **Step 3: 검증용 입력 카드 확인**

Run:
```bash
ls -la ~/dev/wonder-words-ai/public/assets/choice-cards/growth.celebrate.1.webp
```
Expected: 파일 존재 (점프하는 밀리 — 움직임이 명확해서 화풍 붕괴가 빨리 드러난다)

- [ ] **Step 4: Kling 클립 1개 생성**

Higgsfield MCP의 image-to-video 도구를 `growth.celebrate.1.webp`로 호출한다. 프롬프트:

```
A cheerful child with curly orange-red hair in a yellow raincoat and red rain boots
jumps up and down with joy on a grassy hill. Soft flat cartoon illustration with
bold brown outlines, pastel sky background. The character design must stay exactly
as in the reference image. Gentle looping motion, no camera movement, 5 seconds.
```

모델은 **Kling 3.0**, 길이 5초, 비율 9:16. 결과를 `/tmp/kling-test.mp4`로 저장한다.

- [ ] **Step 5: 육안 검수 — 통과/중단 판정**

Run:
```bash
mkdir -p /tmp/kt && ffmpeg -y -i /tmp/kling-test.mp4 -vf "fps=1" /tmp/kt/f-%02d.png >/dev/null 2>&1 && ls /tmp/kt/
ffprobe -v error -show_entries stream=width,height,duration -of csv=p=0 /tmp/kling-test.mp4
```

추출한 프레임을 **전부 열어보고** 아래를 판정한다:

| 항목 | 통과 기준 |
|---|---|
| 머리색·머리모양 | 프레임마다 빨간 뽀글머리가 유지되는가 |
| 의상 | 노란 우비 + 빨간 장화가 바뀌지 않는가 |
| 아웃라인 | 굵은 갈색 선이 뭉개지지 않는가 |
| 얼굴 | 눈·입이 기괴하게 변형되지 않는가 |
| 배경 | 하늘+언덕이 유지되는가 |

**5개 중 4개 이상 통과 → Task 2로 진행.**
**3개 이하 → 중단하고 사용자에게 보고한다.** 대안: ⓐ Seedance 2.0 등 다른 모델로 재시도 ⓑ 애니메이션을 포기하고 정적 캐러셀에 집중.

- [ ] **Step 6: 비용 로그 시작**

`docs/COST.md`:
```markdown
# COST — 영상 생성 비용 로그

> 상한 **월 $X** (Higgsfield Plus 연간). 초과하면 그 주는 정적 콘텐츠만.
> ⚠️ 플랜의 "무제한"은 higgsfield.ai 웹에서만 적용되고 **MCP/CLI로는 안 된다.** MCP는 크레딧만 쓴다.

## 모델별 실측 단가

| 모델 | 용도 | 공개 단가(미확인) | **실측** | 측정일 |
|---|---|---|---|---|
| Kling 3.0 | 컷 영상 5초 | ~7크레딧 | — | — |
| Nano Banana Pro | 컷 이미지 | ~2크레딧 | — | — |

## 편별 로그

| 날짜 | 슬러그 | 클립 | 이미지 | 크레딧 | 누계(월) |
|---|---|---|---|---|---|
| 2026-08-02 | (화풍 검증) | 1 | 0 | — | — |
```

Step 5에서 실제 소모된 크레딧을 확인해 **실측** 칸과 편별 로그를 채운다.

- [ ] **Step 7: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add .mcp.json docs/COST.md
git commit -m "feat: Higgsfield MCP 연결 + 화풍 검증 게이트 통과

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 2: 에셋 링크 + 감정→카드 매핑

**Files:**
- Create: `brand/assets/cards`(심볼릭 링크) · `brand/card-map.json` · `scripts/pick-card.py`
- Test: `scripts/pick-card.py` 직접 실행

**Interfaces:**
- Consumes: Task 1의 검증 통과
- Produces: `pick-card.py <emotion> [--exclude f1,f2,...]` → 카드 파일명 1개를 stdout에 출력. Task 6·8이 쓴다

- [ ] **Step 1: 심볼릭 링크 생성**

```bash
cd ~/dev/little-tale-marketing/brand/assets
ln -sfn ../../../wonder-words-ai/public/assets/choice-cards cards
ls cards/ | head -3
```

27MB를 복제하지 않고 제품 에셋 변경이 자동 반영된다. `CLAUDE.md`가 이미 `../wonder-words-ai`를 참조하는 관례를 따른다.

- [ ] **Step 2: 매핑 파일 작성**

`brand/card-map.json`:
```json
{
  "_comment": "감정 태그 → choice-cards 슬롯 패턴. 스펙 §6 매핑표.",
  "emotions": {
    "이별": ["farewell", "bye0", "bye1"],
    "좌절": ["obstacle"],
    "호기심": ["explore"],
    "기쁨": ["celebrate"],
    "쉼": ["rest"],
    "관계": ["helper"],
    "다짐": ["goal", "advance"],
    "놀이": ["play"],
    "전개": ["mid0", "mid1"]
  },
  "themes": {
    "밤": "adventure",
    "성장": "growth",
    "가족": "family",
    "자연": "nature",
    "마법": "magic",
    "우정": "friendship"
  }
}
```

- [ ] **Step 3: 실패하는 테스트를 먼저 작성**

`scripts/pick-card.test.sh`:
```bash
#!/usr/bin/env bash
# pick-card.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

echo "▶ pick-card.py"
t "호기심 → explore 카드"  "$(python3 scripts/pick-card.py 호기심)"            "\.explore\."
t "이별 → farewell/bye"    "$(python3 scripts/pick-card.py 이별)"              "(farewell|bye[01])"
t "테마 지정이 먹는다"      "$(python3 scripts/pick-card.py 기쁨 --theme 가족)" "^family\."
t "제외가 먹는다"          "$(for i in 1 2 3 4 5; do python3 scripts/pick-card.py 쉼 --exclude "$(ls brand/assets/cards | grep '\.rest\.' | head -1)"; done | sort -u)" "."
t "없는 감정은 에러"        "$(python3 scripts/pick-card.py 없는감정 2>&1)"      "알 수 없는 감정"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
```

```bash
chmod +x scripts/pick-card.test.sh
```

- [ ] **Step 4: 테스트가 실패하는지 확인**

Run: `./scripts/pick-card.test.sh`
Expected: FAIL — `pick-card.py`가 없어서 전부 ✗

- [ ] **Step 5: 최소 구현**

`scripts/pick-card.py`:
```python
#!/usr/bin/env python3
"""감정 태그 → 제품 에셋 카드 1장 선정.

왜 필요한가: 밀리 포즈를 매번 새로 생성하지 않고 제품 에셋 823장에서 골라 쓴다.
같은 카드가 연속으로 나오면 그리드가 도배돼 보이므로 --exclude로 최근 사용분을 뺀다.

사용법:
  pick-card.py 호기심
  pick-card.py 기쁨 --theme 가족 --exclude a.webp,b.webp
"""
import argparse, json, os, random, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CARDS = os.path.join(ROOT, "brand", "assets", "cards")
MAP = os.path.join(ROOT, "brand", "card-map.json")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("emotion")
    ap.add_argument("--theme", default=None)
    ap.add_argument("--exclude", default="")
    a = ap.parse_args()

    with open(MAP, encoding="utf-8") as f:
        m = json.load(f)

    slots = m["emotions"].get(a.emotion)
    if not slots:
        sys.exit(f"알 수 없는 감정: {a.emotion} (가능: {', '.join(m['emotions'])})")

    theme_prefix = m["themes"].get(a.theme) if a.theme else None
    excluded = {x.strip() for x in a.exclude.split(",") if x.strip()}

    pool = []
    for name in os.listdir(CARDS):
        if not name.endswith(".webp") or name in excluded:
            continue
        if theme_prefix and not name.startswith(theme_prefix + "."):
            continue
        # 슬롯은 파일명 안에 점으로 구분돼 들어 있다: growth.ep0.obstacle.a.webp
        parts = name[:-5].split(".")
        if any(s in parts for s in slots):
            pool.append(name)

    if not pool:
        sys.exit(f"조건에 맞는 카드 없음: emotion={a.emotion} theme={a.theme}")

    # 재현 가능성보다 다양성이 중요하다 — 매 호출 무작위
    print(random.choice(sorted(pool)))


if __name__ == "__main__":
    main()
```

- [ ] **Step 6: 테스트가 통과하는지 확인**

Run: `./scripts/pick-card.test.sh`
Expected: `✅ 전부 통과`

- [ ] **Step 7: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add brand/card-map.json brand/assets/cards scripts/pick-card.py scripts/pick-card.test.sh
git commit -m "feat: 감정→제품 에셋 카드 매핑

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 3: 아이 질문 은행

**Files:**
- Create: `docs/QUESTIONS.md`

**Interfaces:**
- Consumes: `docs/TOPICS.md`의 P1~P6 기둥
- Produces: reel-writer(Task 7)가 매번 백지에서 질문을 지어내지 않도록 하는 지도

- [ ] **Step 1: 질문 은행 작성**

`docs/QUESTIONS.md`:
```markdown
# QUESTIONS — 아이 질문 은행 (릴스 전용 · 안정 컨텍스트)

> 카드뉴스가 `TOPICS.md`에서 **부모의 고민**을 고른다면, 릴스는 여기서 **아이의 질문**을 고른다.
> 같은 6기둥을 쓰되 **진입하는 문이 반대**다. 스펙 = `docs/specs/2026-08-02-reel-redesign-design.md` §7-2.

## 규칙

1. **4~8세가 실제로 할 법한 말**이어야 한다. 어른이 지어낸 티가 나면 훅이 죽는다
2. **12자 안팎.** 첫 3초에 읽혀야 한다
3. **답이 아니라 질문.** 열린 고리를 만든다
4. 실제 아이 발화는 **쓰지 않는다** — `wonder-words-ai/docs/PRODUCT.md:72` (개인정보 최소성 근거)
5. 최근 3편과 **같은 기둥 연속 금지** · 같은 주 카드뉴스와 **같은 서브토픽 금지**

## P1. 상상력·창작 ⭐

| 질문 | 감정 태그 | ❌ 흔한 대답 | ✅ 이렇게 |
|---|---|---|---|
| "달은 왜 나를 따라와?" | 호기심 | "그냥 원래 그런 거야." | "글쎄… 왜 그럴까? 네 생각엔?" |
| "인형도 밤에 움직여?" | 호기심 | "아니야, 인형이잖아." | "움직인다면 뭘 하고 있을까?" |
| "구름 위에 올라가면 어때?" | 호기심 | "못 올라가." | "올라가 봤다고 치고, 뭐가 보여?" |
| "내 그림자는 왜 나만 따라와?" | 놀이 | "빛 때문이야." | "그림자한테 이름 붙여줄까?" |

## P2. 정서·공감 ⭐

| 질문 | 감정 태그 | ❌ 흔한 대답 | ✅ 이렇게 |
|---|---|---|---|
| "엄마는 내가 없을 때 뭐 해?" | 이별 | "엄마도 바빠. 금방 올게." | "엄마는 네 생각하면서 일해. 여기 손에 넣어줄게." |
| "엄마 나 미워?" | 관계 | "미워하긴 누가 미워해." | "화는 났었어. 근데 너는 계속 좋아." |
| "나 혼자 자면 안 돼?" | 쉼 | "이제 컸잖아." | "무서운 게 뭔지 먼저 말해줄래?" |
| "왜 나만 혼나?" | 좌절 | "네가 잘못했으니까." | "그렇게 느꼈구나. 억울했겠다." |

## P3. 읽기·문해력

| 질문 | 감정 태그 | ❌ 흔한 대답 | ✅ 이렇게 |
|---|---|---|---|
| "책은 왜 다 글자야?" | 좌절 | "책은 원래 글자야." | "그림만 보고 네가 얘기 만들어볼래?" |
| "그 얘기 또 해줘, 왜 안 돼?" | 쉼 | "또? 다른 것도 좀 보자." | "이번엔 네가 결말을 바꿔볼까?" |

## P4. 말·어휘

| 질문 | 감정 태그 | ❌ 흔한 대답 | ✅ 이렇게 |
|---|---|---|---|
| "왜? …근데 왜?" | 호기심 | "좀 그만 물어봐." | "그거 진짜 궁금하다. 엄마도 몰라, 같이 찾아볼까?" |
| "그게 무슨 뜻이야?" | 호기심 | "크면 알아." | "너는 무슨 뜻일 것 같아?" |

## P5. 학교 준비

| 질문 | 감정 태그 | ❌ 흔한 대답 | ✅ 이렇게 |
|---|---|---|---|
| "나 못하면 어떡해?" | 좌절 | "잘할 수 있어!" | "못해도 괜찮아. 엄마가 옆에 있을게." |
| "친구가 나 싫대." | 이별 | "그럼 다른 친구랑 놀아." | "그 말 들었을 때 어땠어?" |

## P6. 부모 자신

기둥이 아니라 **모든 편의 착지점**에 섞는다. 컷6 자막이 부모를 향하는 자리다.
예: "아이는 답이 아니라 같이 궁금해할 사람이 필요해요" · "'왜'는 떼쓰는 게 아니라 생각이 자라는 소리예요"

## 사용 로그

쓴 질문은 `docs/SWIPE-FILE.md` 제작 로그에 기록해 중복을 막는다.
```

- [ ] **Step 2: 규칙 준수 확인**

Run:
```bash
cd ~/dev/little-tale-marketing
grep -c "합니다\." docs/QUESTIONS.md
python3 -c "
import re,json
md=open('docs/QUESTIONS.md',encoding='utf-8').read()
m=json.load(open('brand/card-map.json',encoding='utf-8'))['emotions']
tags=set(re.findall(r'\| (호기심|이별|좌절|기쁨|쉼|관계|다짐|놀이|전개) \|',md))
bad=tags-set(m)
print('미정의 감정 태그:',bad or '없음')
"
```
Expected: `합니다.` 개수 **0** · 미정의 감정 태그 **없음**

- [ ] **Step 3: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add docs/QUESTIONS.md
git commit -m "docs: 아이 질문 은행 (릴스 전용)

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 4: 릴스 커버 템플릿

**Files:**
- Create: `brand/templates/reel-cover.html`
- Test: 실제 렌더 후 육안 + 크기 확인

**Interfaces:**
- Consumes: `brand/assets/cards`(Task 2) · `brand/tokens.css`
- Produces: `_cover.json` (`{question, card, theme, qPattern}`)을 읽어 1080×1440(3:4) PNG를 렌더한다. Task 6이 호출

- [ ] **Step 1: 템플릿 작성**

`brand/templates/reel-cover.html`:
```html
<!doctype html>
<html lang="ko"><head><meta charset="utf-8">
<title>Little Tale 릴스 커버</title>
<link rel="stylesheet" href="../tokens.css">
<style>
*{margin:0;padding:0;box-sizing:border-box}
body{font-family:var(--font-kr)}
/* 그리드 셀이 3:4다(2026-01 인스타 변경). 커버는 3:4로 만들고 릴스 업로드 시 이 이미지를 커버로 지정한다. */
.cover{width:1080px;height:1440px;position:relative;overflow:hidden;
  display:flex;flex-direction:column;align-items:center;justify-content:center;padding:70px 60px}
.cover.up{flex-direction:column-reverse}
.cover::after{content:"";position:absolute;inset:0;pointer-events:none;
  background:radial-gradient(120% 60% at 50% -10%, rgba(255,255,255,.55), transparent 60%)}

/* 카드는 배경이 baked-in(yuv420p)이라 누끼를 못 딴다 → 둥근 마스킹 + 흰 테두리로 스티커처럼 얹는다 */
.art{width:82%;aspect-ratio:1/1;border-radius:96px;overflow:hidden;position:relative;z-index:3;
  border:24px solid #fff;box-shadow:0 32px 80px rgba(110,86,64,.20)}
.art img{width:100%;height:100%;object-fit:cover;display:block}

.ask{font-family:var(--font-display);color:var(--ink-900);text-align:center;line-height:1.3;
  font-size:100px;letter-spacing:-2px;position:relative;z-index:3;
  text-shadow:0 2px 0 rgba(255,255,255,.8);word-break:keep-all}
.cover:not(.up) .ask{margin-top:56px}
.cover.up .ask{margin-bottom:56px}
.ask.long{font-size:84px}
.ask em{font-style:normal;padding:0 12px;
  background:linear-gradient(transparent 56%,#FFE68A 56% 97%,transparent 97%)}

.q{position:absolute;font-family:var(--font-display);color:var(--accent);line-height:1;z-index:2}
/* 물음표 배치 4종 — 반복돼 보이지 않게 매 편 다른 패턴을 쓴다 */
.p1 .q1{top:40px;left:56px;font-size:264px;opacity:.26}
.p2 .q1{bottom:56px;right:64px;font-size:176px;opacity:.34}
.p2 .q2{bottom:190px;right:208px;font-size:108px;opacity:.24}
.p2 .q3{bottom:312px;right:104px;font-size:72px;opacity:.18}
.p3 .q1{top:64px;right:72px;font-size:208px;opacity:.30;transform:rotate(14deg)}
.p4 .q1{bottom:64px;left:64px;font-size:232px;opacity:.24;transform:rotate(-10deg)}

/* 테마 색조 6종 — 전부 크림 베이스라 카드뉴스와 붙는다 */
.t-밤{background:linear-gradient(170deg,#E4E9F7,#F2F0F8)}
.t-성장{background:linear-gradient(170deg,#FBF6EC,#FDFAF4)}
.t-가족{background:linear-gradient(170deg,#FCEDE4,#FDF7F1)}
.t-자연{background:linear-gradient(170deg,#E9F3E6,#F6FAF2)}
.t-마법{background:linear-gradient(170deg,#F1E9F6,#FAF5FB)}
.t-모험{background:linear-gradient(170deg,#FDF0DC,#FEF9EE)}

/* ── CTA 카드 (릴스 마지막 5초, 9:16) ──
   커버와 같은 템플릿을 쓰되 크기만 1080×1920. 브랜드마크는 여기서 처음 나온다. */
.cover.cta{height:1920px}
.cover.cta .art{width:58%;border-radius:72px;border-width:20px}
.cover.cta .ask{margin-top:48px;font-size:88px}
.follow{position:relative;z-index:3;margin-top:44px;padding:30px 68px;border-radius:999px;
  background:var(--accent);color:#fff;font-family:var(--font-display);font-size:52px}
.brand{position:relative;z-index:3;margin-top:38px;
  font-family:var(--font-display);font-size:40px;color:var(--accent)}
</style></head>
<body>
<div id="stage"></div>
<script>
/* _cover.json:
     커버 → { question, card, theme, qPattern, up? }
     CTA  → { mode:"cta", question, card, theme, follow }
   question 안의 ==강조== 가 노란 형광, // 가 줄바꿈 */
const esc = s => String(s).replace(/&/g,"&amp;").replace(/</g,"&lt;");
const fmt = s => esc(s).replace(/\/\//g,"<br>").replace(/==(.+?)==/g,'<em>$1</em>');

fetch("./_cover.json").then(r=>r.json()).then(d=>{
  const plain = String(d.question||"").replace(/[=\/]/g,"");
  const long = plain.replace(/\s/g,"").length > 16 ? " long" : "";
  const isCta = d.mode === "cta";
  document.getElementById("stage").innerHTML =
    `<div class="cover t-${esc(d.theme||"성장")} ${isCta?"cta p1":esc(d.qPattern||"p1")}${(!isCta&&d.up)?" up":""}">
       <span class="q q1">?</span><span class="q q2">?</span><span class="q q3">?</span>
       <div class="art"><img src="../assets/cards/${esc(d.card)}"></div>
       <div class="ask${long}">“${fmt(d.question||"")}”</div>
       ${isCta ? `<div class="follow">${esc(d.follow||"팔로우")}</div>
                  <div class="brand">Little Tale</div>` : ""}
     </div>`;
}).catch(e=>{document.getElementById("stage").textContent="_cover.json 로드 실패: "+e});
</script>
</body></html>
```

- [ ] **Step 2: 렌더 테스트 입력 만들기**

```bash
cd ~/dev/little-tale-marketing
CARD=$(python3 scripts/pick-card.py 이별 --theme 가족)
cat > brand/_cover.json <<EOF
{"question":"엄마는 내가 없을 때//==뭐 해?==","card":"$CARD","theme":"가족","qPattern":"p3","up":true}
EOF
cp brand/templates/reel-cover.html brand/_coverview.html
cat brand/_cover.json
```

- [ ] **Step 3: 렌더해서 실패/성공 확인**

```bash
cd ~/dev/little-tale-marketing/brand
pgrep -f "http.server 4599" >/dev/null || (python3 -m http.server 4599 >/tmp/lt-srv.log 2>&1 &)
sleep 1
rm -rf /tmp/lt-cover
# Chrome은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e를 죽인다)
perl -e 'alarm 30; exec @ARGV' "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --no-sandbox --disable-gpu --no-first-run --hide-scrollbars \
  --force-device-scale-factor=1 --window-size=1080,1440 --user-data-dir=/tmp/lt-cover \
  --virtual-time-budget=8000 --screenshot=/tmp/cover-test.png \
  "http://localhost:4599/_coverview.html" >/dev/null 2>&1 || true
ffprobe -v error -show_entries stream=width,height -of csv=p=0 /tmp/cover-test.png
```
Expected: `1080,1440`

- [ ] **Step 4: 육안 검수**

`/tmp/cover-test.png`를 열어 확인한다:
- 질문 텍스트가 **잘리지 않는다** (좌우 60px 패딩 안에 들어옴)
- 밀리 카드가 흰 테두리 + 그림자로 스티커처럼 보인다
- 코랄 물음표가 회전된 채 우상단에 있다 (`p3`)
- 배경이 따뜻한 크림 그라데이션이다 (`가족`)
- 질문이 카드 **위**에 있다 (`up:true`)

하나라도 어긋나면 CSS를 고치고 Step 3을 다시 실행한다.

- [ ] **Step 5: 임시 파일 정리**

```bash
cd ~/dev/little-tale-marketing
rm -f brand/_cover.json brand/_coverview.html
```

- [ ] **Step 6: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add brand/templates/reel-cover.html
git commit -m "feat: 릴스 커버 템플릿 (3:4 그리드 + 테마 색조 6종)

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 5: 자막 오버레이 템플릿

**Files:**
- Create: `brand/templates/reel-subtitle.html`
- Test: 투명 배경 PNG 렌더 확인

**Interfaces:**
- Consumes: `brand/tokens.css`
- Produces: `_sub.json` (`{cuts:[{text, speaker, kind}]}`)을 읽어 컷 수만큼 1080×1920 **투명** PNG를 세로로 쌓아 렌더. Task 6이 잘라 쓴다

- [ ] **Step 1: 템플릿 작성**

`brand/templates/reel-subtitle.html`:
```html
<!doctype html>
<html lang="ko"><head><meta charset="utf-8">
<title>Little Tale 릴스 자막</title>
<link rel="stylesheet" href="../tokens.css">
<style>
*{margin:0;padding:0;box-sizing:border-box}
/* 투명 배경 — Chrome에 --default-background-color=00000000 을 준다 */
html,body{background:transparent}
#stage{display:flex;flex-direction:column}

.cut{width:1080px;height:1920px;position:relative;display:flex;
  align-items:flex-end;justify-content:center;padding:0 72px 210px}
/* 영상 위 가독성 — 하단 그라데이션. 자막 자체에 판을 깔면 카드뉴스처럼 보인다 */
.cut::before{content:"";position:absolute;left:0;right:0;bottom:0;height:640px;
  background:linear-gradient(to top, rgba(28,22,18,.66), rgba(28,22,18,.34) 45%, transparent)}
.line{position:relative;text-align:center;color:#fff;line-height:1.4;
  font-size:74px;letter-spacing:-1.4px;word-break:keep-all;
  text-shadow:0 4px 18px rgba(0,0,0,.55)}
.line.long{font-size:62px}
.line.xlong{font-size:54px}

/* 화자를 폰트로 구분한다 — 자막에 "엄마:" 같은 라벨을 붙이면 지저분해진다 */
.child .line{font-family:var(--font-display)}
.mom   .line{font-family:var(--font-kr);font-weight:700}
.narr  .line{font-family:var(--font-kr);font-size:58px;color:#F4EFE9}

/* ❌ 흔한 대답 = 채도 낮게, ✅ 이렇게 = 코랄 + 노란 형광 */
.bad  .line{color:#CFC7C1}
.bad  .line::before{content:"✕ ";color:#E0857A}
.good .line em{font-style:normal;color:#2E2622;padding:0 10px;
  background:linear-gradient(transparent 56%,#FFE68A 56% 97%,transparent 97%)}
.good .line::before{content:"✓ ";color:#7FC08A}
</style></head>
<body>
<div id="stage"></div>
<script>
/* _sub.json: { cuts: [ { text, speaker: "child"|"mom"|"narr", kind?: "bad"|"good" } ] }
   ==강조== → 노란 형광(good 컷에서만 의미) · // → 줄바꿈 */
const esc = s => String(s).replace(/&/g,"&amp;").replace(/</g,"&lt;");
const fmt = s => esc(s).replace(/\/\//g,"<br>").replace(/==(.+?)==/g,"<em>$1</em>");

fetch("./_sub.json").then(r=>r.json()).then(d=>{
  const stage = document.getElementById("stage");
  (d.cuts||[]).forEach(c=>{
    const plain = String(c.text||"").replace(/[=\/]/g,"").replace(/\s/g,"");
    const cls = plain.length > 34 ? "xlong" : (plain.length > 22 ? "long" : "");
    const el = document.createElement("div");
    el.className = `cut ${c.speaker||"narr"} ${c.kind||""}`;
    el.innerHTML = `<div class="line ${cls}">${fmt(c.text||"")}</div>`;
    stage.appendChild(el);
  });
}).catch(e=>{document.getElementById("stage").textContent="_sub.json 로드 실패: "+e});
</script>
</body></html>
```

- [ ] **Step 2: 테스트 입력 만들기**

```bash
cd ~/dev/little-tale-marketing
cat > brand/_sub.json <<'EOF'
{"cuts":[
 {"text":"엄마는 내가 없을 때//뭐 해?","speaker":"child"},
 {"text":"아이 머릿속에선","speaker":"narr"},
 {"text":"엄마가 없어지는 거예요","speaker":"narr"},
 {"text":"엄마도 바빠. 금방 올게.","speaker":"mom","kind":"bad"},
 {"text":"엄마는 ==네 생각하면서== 일해.","speaker":"mom","kind":"good"},
 {"text":"아이가 원하는 건 시간이 아니라//연결의 증거예요","speaker":"narr"}
]}
EOF
cp brand/templates/reel-subtitle.html brand/_subview.html
```

- [ ] **Step 3: 투명 PNG로 렌더**

```bash
cd ~/dev/little-tale-marketing/brand
pgrep -f "http.server 4599" >/dev/null || (python3 -m http.server 4599 >/tmp/lt-srv.log 2>&1 &)
sleep 1
rm -rf /tmp/lt-sub
perl -e 'alarm 40; exec @ARGV' "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --no-sandbox --disable-gpu --no-first-run --hide-scrollbars \
  --default-background-color=00000000 \
  --force-device-scale-factor=1 --window-size=1080,11520 --user-data-dir=/tmp/lt-sub \
  --virtual-time-budget=8000 --screenshot=/tmp/sub-test.png \
  "http://localhost:4599/_subview.html" >/dev/null 2>&1 || true
ffprobe -v error -show_entries stream=width,height,pix_fmt -of csv=p=0 /tmp/sub-test.png
```
Expected: `1080,11520,rgba` — **`rgba`가 핵심.** `rgb`면 투명이 안 된 것이니 `--default-background-color=00000000`을 확인한다

- [ ] **Step 4: 컷 1장을 잘라 육안 검수**

```bash
ffmpeg -y -i /tmp/sub-test.png -vf "crop=1080:1920:0:5760" /tmp/sub-cut4.png >/dev/null 2>&1
ffmpeg -y -i /tmp/sub-test.png -vf "crop=1080:1920:0:7680" /tmp/sub-cut5.png >/dev/null 2>&1
```

`/tmp/sub-cut4.png`(❌)와 `/tmp/sub-cut5.png`(✅)를 열어 확인한다:
- 배경이 **투명**이고 하단에만 어두운 그라데이션이 있다
- ❌ 컷: 회색 글자 + `✕` 접두
- ✅ 컷: `✓` 접두 + "네 생각하면서"에 노란 형광
- 한글이 단어 중간에서 안 끊긴다 (`word-break:keep-all`)

- [ ] **Step 5: 정리 후 커밋**

```bash
cd ~/dev/little-tale-marketing
rm -f brand/_sub.json brand/_subview.html
git add brand/templates/reel-subtitle.html
git commit -m "feat: 릴스 자막 오버레이 템플릿 (화자별 폰트 · ❌/✅ 대비)

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 6: 합성 파이프라인

**Files:**
- Create: `scripts/render-reel-assets.sh` · `scripts/compose-story-reel.sh`
- Test: 더미 클립으로 실행

**Interfaces:**
- Consumes: Task 4·5 템플릿 · `pick-card.py`(Task 2)
- Produces:
  - `render-reel-assets.sh <DIR>` → `<DIR>/cover.png` + `<DIR>/subs/sub-{0..N}.png`
  - `compose-story-reel.sh <DIR>` → `<DIR>/reel.mp4`
  - 입력 규약: `<DIR>/reel.json` = `{meta:{theme,qPattern,up}, cuts:[{text,speaker,kind,emotion,card,clip}], cta:{text,follow}}`

- [ ] **Step 1: 에셋 렌더 스크립트 작성**

`scripts/render-reel-assets.sh`:
```bash
#!/usr/bin/env bash
# 릴스 커버 + 컷별 자막 PNG 렌더.
#
# 왜 한 번에 세로로 쌓아 찍고 자르는가: Chrome 인스턴스를 컷마다 띄우면
# 프로필 충돌 + 좀비 프로세스가 생긴다(2026-08-02 실측: 36개 누적).
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/reel.json"
[ -f "$SRC" ] || { echo "❌ reel.json 없음: $SRC"; exit 1; }

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PORT=4599
mkdir -p "$DIR/subs"

N="$(python3 -c "import json;print(len(json.load(open('$SRC',encoding='utf-8'))['cuts']))")"
echo "▶ 에셋 렌더 · ${N}컷"

pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done
pkill -f "lt-rr-" 2>/dev/null || true

# ── 1) 커버 ──────────────────────────────────────────────
python3 - "$SRC" > brand/_cover.json <<'PY'
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8'))
m=d.get('meta',{}); c=d['cuts'][0]
json.dump({"question":c['text'],"card":c['card'],
           "theme":m.get('theme','성장'),"qPattern":m.get('qPattern','p1'),
           "up":bool(m.get('up',False))}, sys.stdout, ensure_ascii=False)
PY
cp brand/templates/reel-cover.html brand/_coverview.html
rm -rf /tmp/lt-rr-cov
perl -e 'alarm 40; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --force-device-scale-factor=1 --window-size=1080,1440 --user-data-dir=/tmp/lt-rr-cov \
  --virtual-time-budget=8000 --screenshot="$DIR/cover.png" \
  "http://localhost:$PORT/_coverview.html" >/dev/null 2>&1 || true
[ -f "$DIR/cover.png" ] || { echo "  ✗ 커버 렌더 실패"; exit 1; }
echo "  ✓ cover.png"

# ── 1-2) CTA 카드 (같은 템플릿, 9:16) ─────────────────────
# 커버를 패딩해서 재사용하면 CTA 문구가 아니라 질문이 나온다 → 별도로 렌더한다
python3 - "$SRC" > brand/_cover.json <<'PY'
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8'))
m=d.get('meta',{}); cta=d.get('cta',{}); last=d['cuts'][-1]
json.dump({"mode":"cta","question":cta.get('text',''),"card":last['card'],
           "theme":m.get('theme','성장'),"follow":cta.get('follow','팔로우')},
          sys.stdout, ensure_ascii=False)
PY
rm -rf /tmp/lt-rr-cta
perl -e 'alarm 40; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --force-device-scale-factor=1 --window-size=1080,1920 --user-data-dir=/tmp/lt-rr-cta \
  --virtual-time-budget=8000 --screenshot="$DIR/cta.png" \
  "http://localhost:$PORT/_coverview.html" >/dev/null 2>&1 || true
[ -f "$DIR/cta.png" ] || { echo "  ✗ CTA 렌더 실패"; exit 1; }
rm -rf /tmp/lt-rr-cta
echo "  ✓ cta.png"

# ── 2) 자막 (세로로 쌓아 한 번에) ──────────────────────────
python3 - "$SRC" > brand/_sub.json <<'PY'
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8'))
json.dump({"cuts":[{k:c.get(k) for k in ("text","speaker","kind") if c.get(k)}
                   for c in d['cuts']]}, sys.stdout, ensure_ascii=False)
PY
cp brand/templates/reel-subtitle.html brand/_subview.html
H=$((1920*N)); rm -rf /tmp/lt-rr-sub
perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --default-background-color=00000000 \
  --force-device-scale-factor=1 --window-size=1080,$H --user-data-dir=/tmp/lt-rr-sub \
  --virtual-time-budget=10000 --screenshot=/tmp/lt-subs.png \
  "http://localhost:$PORT/_subview.html" >/dev/null 2>&1 || true
[ -f /tmp/lt-subs.png ] || { echo "  ✗ 자막 렌더 실패"; exit 1; }

i=0
while [ $i -lt "$N" ]; do
  ffmpeg -y -i /tmp/lt-subs.png -vf "crop=1080:1920:0:$((1920*i))" \
    "$DIR/subs/sub-$i.png" >/dev/null 2>&1
  i=$((i+1))
done
echo "  ✓ subs/sub-0..$((N-1)).png"

rm -f brand/_cover.json brand/_coverview.html brand/_sub.json brand/_subview.html /tmp/lt-subs.png
rm -rf /tmp/lt-rr-cov /tmp/lt-rr-sub
echo "✅ 에셋 렌더 완료"
```

```bash
chmod +x scripts/render-reel-assets.sh
```

- [ ] **Step 2: 합성 스크립트 작성**

`scripts/compose-story-reel.sh`:
```bash
#!/usr/bin/env bash
# 컷 클립 + 자막 + CTA → reel.mp4
#
# 설계 결정:
#  · 전환은 **하드컷**. 과거 xfade offset 계산이 버그의 원인이었고(필터 미연결),
#    스토리 릴스에는 하드컷이 리텐션에도 낫다.
#  · 컷마다 개별 ffmpeg으로 자막을 굽고 concat 디먹서로 잇는다 →
#    필터 그래프가 짧아 디버깅이 쉽고 NUL 인자 전달 버그가 원천적으로 없다.
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/reel.json"
[ -f "$SRC" ] || { echo "❌ reel.json 없음: $SRC"; exit 1; }

CTA_SEC=5
WORK="$DIR/_seg"; rm -rf "$WORK"; mkdir -p "$WORK"

N="$(python3 -c "import json;print(len(json.load(open('$SRC',encoding='utf-8'))['cuts']))")"
echo "▶ 합성 · ${N}컷 + CTA"

# ── 1) 컷별: 클립 정규화 + 자막 굽기 ──────────────────────
i=0
while [ $i -lt "$N" ]; do
  CLIP="$(python3 -c "
import json;d=json.load(open('$SRC',encoding='utf-8'));print(d['cuts'][$i].get('clip',''))")"
  [ -n "$CLIP" ] && [ -f "$DIR/clips/$CLIP" ] || { echo "  ✗ 컷 $i 클립 없음: $CLIP"; exit 1; }
  SUB="$DIR/subs/sub-$i.png"
  [ -f "$SUB" ] || { echo "  ✗ 컷 $i 자막 없음"; exit 1; }

  ffmpeg -y -i "$DIR/clips/$CLIP" -i "$SUB" -filter_complex \
    "[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30,setsar=1[v];[v][1:v]overlay=0:0:format=auto[o]" \
    -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 21 \
    "$WORK/seg-$i.mp4" >/tmp/lt-ffmpeg.log 2>&1 \
    || { echo "  ✗ 컷 $i 합성 실패"; tail -8 /tmp/lt-ffmpeg.log; exit 1; }
  echo "  ✓ 컷 $((i+1))/$N"
  i=$((i+1))
done

# ── 2) CTA 정지 카드 ─────────────────────────────────────
[ -f "$DIR/cta.png" ] || { echo "  ✗ cta.png 없음"; exit 1; }
ffmpeg -y -loop 1 -framerate 30 -t $CTA_SEC -i "$DIR/cta.png" \
  -vf "scale=1080:1920,setsar=1" -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 21 \
  "$WORK/seg-cta.mp4" >/tmp/lt-ffmpeg.log 2>&1 \
  || { echo "  ✗ CTA 실패"; tail -8 /tmp/lt-ffmpeg.log; exit 1; }

# ── 3) 이어붙이기 ────────────────────────────────────────
: > "$WORK/list.txt"
i=0; while [ $i -lt "$N" ]; do echo "file 'seg-$i.mp4'" >> "$WORK/list.txt"; i=$((i+1)); done
echo "file 'seg-cta.mp4'" >> "$WORK/list.txt"

ffmpeg -y -f concat -safe 0 -i "$WORK/list.txt" -c copy -movflags +faststart \
  "$DIR/reel.mp4" >/tmp/lt-ffmpeg.log 2>&1 \
  || { echo "❌ concat 실패"; tail -8 /tmp/lt-ffmpeg.log; exit 1; }

rm -rf "$WORK"
LEN="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")"
echo "✅ $DIR/reel.mp4 (${LEN}초 · $(du -h "$DIR/reel.mp4" | cut -f1))"
echo "   ⚠️ BGM은 인스타 앱에서 얹으세요 (인앱 음원이 도달에 유리)"
```

```bash
chmod +x scripts/compose-story-reel.sh
```

- [ ] **Step 3: 더미 클립으로 테스트 준비**

Kling 없이 파이프라인만 검증한다. 카드 이미지를 5초 정지 영상으로 만들어 클립 대역으로 쓴다.

```bash
cd ~/dev/little-tale-marketing
D=output/drafts/_pipetest
rm -rf "$D"; mkdir -p "$D/clips"

python3 - > "$D/reel.json" <<'PY'
import json, subprocess
emo = ["이별","전개","좌절","좌절","관계","기쁨"]
spk = ["child","narr","narr","mom","mom","narr"]
kind= [None,None,None,"bad","good",None]
txt = ["엄마는 내가 없을 때//뭐 해?","아이 머릿속에선","엄마가 없어지는 거예요",
       "엄마도 바빠. 금방 올게.","엄마는 ==네 생각하면서== 일해.",
       "아이가 원하는 건 시간이 아니라//연결의 증거예요"]
cuts=[]
for i,e in enumerate(emo):
    card=subprocess.run(["python3","scripts/pick-card.py",e],
                        capture_output=True,text=True,check=True).stdout.strip()
    c={"text":txt[i],"speaker":spk[i],"emotion":e,"card":card,"clip":f"v-{i}.mp4"}
    if kind[i]: c["kind"]=kind[i]
    cuts.append(c)
json.dump({"meta":{"theme":"가족","qPattern":"p3","up":True},"cuts":cuts,
           "cta":{"text":"엄마는 네 생각하면서 일해.","follow":"매일 밤, 아이의 질문 하나"}},
          __import__("sys").stdout, ensure_ascii=False, indent=2)
PY

# 카드 → 5초 더미 클립
i=0
while IFS= read -r card; do
  ffmpeg -y -loop 1 -framerate 30 -t 5 -i "brand/assets/cards/$card" \
    -vf "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1" \
    -c:v libx264 -pix_fmt yuv420p -preset ultrafast "$D/clips/v-$i.mp4" >/dev/null 2>&1
  i=$((i+1))
done < <(python3 -c "
import json;d=json.load(open('$D/reel.json',encoding='utf-8'))
print('\n'.join(c['card'] for c in d['cuts']))")
ls "$D/clips/"
```
Expected: `v-0.mp4` ~ `v-5.mp4` 6개

- [ ] **Step 4: 에셋 렌더 실행**

Run:
```bash
cd ~/dev/little-tale-marketing && ./scripts/render-reel-assets.sh output/drafts/_pipetest
```
Expected: `✅ 에셋 렌더 완료` · `output/drafts/_pipetest/cover.png` + `subs/sub-0..5.png`

- [ ] **Step 5: 합성 실행**

`cta.png`는 Step 4에서 이미 렌더됐다.

```bash
cd ~/dev/little-tale-marketing
D=output/drafts/_pipetest
ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$D/cta.png"
./scripts/compose-story-reel.sh "$D"
```
Expected: `1080,1920` → `✅ output/drafts/_pipetest/reel.mp4 (35.0초 · …)`

`cta.png`를 열어 **CTA 문구("엄마는 네 생각하면서 일해.")와 팔로우 알약, Little Tale 브랜드마크**가 보이는지 확인한다. 질문("엄마는 내가 없을 때 뭐 해?")이 보이면 `_cover.json` 생성 부분이 잘못된 것이다.

- [ ] **Step 6: 결과 검증**

Run:
```bash
cd ~/dev/little-tale-marketing
ffprobe -v error -show_entries format=duration -show_entries stream=width,height,r_frame_rate,pix_fmt \
  -of default=nw=1 output/drafts/_pipetest/reel.mp4
mkdir -p /tmp/rt && ffmpeg -y -ss 17 -i output/drafts/_pipetest/reel.mp4 -frames:v 1 /tmp/rt/bad.png >/dev/null 2>&1
ffmpeg -y -ss 22 -i output/drafts/_pipetest/reel.mp4 -frames:v 1 /tmp/rt/good.png >/dev/null 2>&1
```
Expected: `width=1080` · `height=1920` · `r_frame_rate=30/1` · `pix_fmt=yuv420p` · `duration≈35`

`/tmp/rt/bad.png`(❌ 컷)와 `/tmp/rt/good.png`(✅ 컷)를 열어 자막이 영상 위에 제대로 얹혔는지 확인한다.

- [ ] **Step 7: 테스트 폴더 정리 후 커밋**

```bash
cd ~/dev/little-tale-marketing
rm -rf output/drafts/_pipetest
git add scripts/render-reel-assets.sh scripts/compose-story-reel.sh
git commit -m "feat: 릴스 에셋 렌더 + 합성 파이프라인 (하드컷 concat)

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 7: 오케스트레이터 + 에이전트·스킬 개정

**Files:**
- Create: `scripts/make-story-reel.sh`
- Modify: `.claude/agents/reel-writer.md` · `.claude/agents/reel-designer.md` · `.claude/skills/make-reel/SKILL.md`

**Interfaces:**
- Consumes: Task 2·4·5·6 전부
- Produces: `make-story-reel.sh <DIR>` — `reel.json`이 준비된 폴더를 받아 에셋 렌더 → 합성까지. Kling 클립 생성은 MCP 호출이라 스킬(에이전트)이 담당하고 셸은 안 한다

- [ ] **Step 1: 오케스트레이터 작성**

`scripts/make-story-reel.sh`:
```bash
#!/usr/bin/env bash
# 스토리 릴스 — 에셋 렌더 + 합성 (Kling 클립은 미리 clips/ 에 있어야 한다)
#
# 클립 생성을 셸에서 안 하는 이유: Higgsfield는 MCP 도구라 셸에서 호출할 수 없다.
# make-reel 스킬이 MCP로 클립을 만들어 clips/ 에 넣은 뒤 이 스크립트를 부른다.
#
# 사용법: ./scripts/make-story-reel.sh output/drafts/{슬러그}
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/reel.json"
[ -f "$SRC" ] || { echo "❌ reel.json 없음: $SRC"; exit 1; }

# 사전 조건 검사 — 여기서 걸러야 ffmpeg 에러 메시지를 해석하는 시간을 아낀다
python3 - "$SRC" "$DIR" <<'PY'
import json,os,sys
src,dir_=sys.argv[1],sys.argv[2]
d=json.load(open(src,encoding='utf-8'))
cuts=d.get('cuts',[])
errs=[]
if len(cuts)!=6: errs.append(f"컷이 6개가 아님: {len(cuts)}개")
for i,c in enumerate(cuts):
    for k in ("text","speaker","card","clip"):
        if not c.get(k): errs.append(f"컷{i}: '{k}' 누락")
    p=os.path.join(dir_,"clips",c.get("clip",""))
    if c.get("clip") and not os.path.exists(p): errs.append(f"컷{i}: 클립 없음 {p}")
kinds=[c.get('kind') for c in cuts]
if 'bad'  not in kinds: errs.append("❌(kind:bad) 컷이 없음 — 페이오프가 안 산다")
if 'good' not in kinds: errs.append("✅(kind:good) 컷이 없음 — 부모가 가져갈 게 없다")
cta=d.get('cta') or {}
if not cta.get('text'):   errs.append("cta.text 누락 — CTA 카드가 비어 나온다")
if not cta.get('follow'): errs.append("cta.follow 누락 — 팔로우 문구가 없다")
if not (d.get('meta') or {}).get('theme'): errs.append("meta.theme 누락 — 색조가 기본값으로 고정된다")
if errs:
    print("❌ reel.json 검사 실패:"); [print("   -",e) for e in errs]; sys.exit(1)
print("✓ reel.json 검사 통과")
PY

./scripts/render-reel-assets.sh "$DIR"   # cover.png · cta.png · subs/
./scripts/compose-story-reel.sh "$DIR"
```

```bash
chmod +x scripts/make-story-reel.sh
```

- [ ] **Step 2: reel-writer 에이전트 개정**

`.claude/agents/reel-writer.md`의 본문을 아래로 **전면 교체**한다(프론트매터 `name`은 유지, `description`은 갱신):

```markdown
---
name: reel-writer
description: Little Tale 스토리 릴스의 대본을 쓴다. 아이의 질문 1개 + 6컷 시나리오 + ❌/✅ 대사 쌍 + 컷별 감정 태그를 reel.json으로 출력한다. 릴스 카피/대본 요청이면 이 에이전트로.
---

# reel-writer — 스토리 릴스 대본

스펙 = `docs/specs/2026-08-02-reel-redesign-design.md`. 질문 은행 = `docs/QUESTIONS.md`.

## 절대 규칙
- **해요체 하나. 합니다체 금지** (`CLAUDE.md` 절대 규칙 1)
- 컷은 **정확히 6개**. 한 컷 = 한 문장
- `kind:"bad"`(❌ 흔한 대답)와 `kind:"good"`(✅ 이렇게) 컷이 **반드시 각 1개**
- 첫 컷은 **아이의 질문**, 12자 안팎. 답이 아니라 질문
- 엄마는 얼굴이 없다 — 자막과 손짓으로만 등장
- 제품 언급 금지. CTA에서만

## 절차
1. `docs/SWIPE-FILE.md` 제작 로그에서 **최근 3편의 기둥·질문**을 확인한다
2. `docs/QUESTIONS.md`에서 그와 **다른 기둥**의 질문을 고른다.
   같은 주 카드뉴스와 서브토픽이 겹치면 다른 것으로 바꾼다
3. 6컷을 채운다:

| 컷 | 역할 | speaker | kind |
|---|---|---|---|
| 0 | 훅 — 아이의 질문 | child | — |
| 1 | 상상 발동 | narr | — |
| 2 | 상상 확대 | narr | — |
| 3 | 절정 + ❌ 흔한 대답 | mom | bad |
| 4 | ✅ 이렇게 말해주세요 | mom | good |
| 5 | 아이 반응 + 부모를 향한 한 줄 | narr | — |

4. 컷마다 **감정 태그**를 붙인다 — `brand/card-map.json`의 키 중에서만
   (이별·좌절·호기심·기쁨·쉼·관계·다짐·놀이·전개)
5. `scripts/pick-card.py <감정> [--theme <테마>]`로 카드를 고른다.
   최근 3편이 쓴 카드는 `--exclude`로 뺀다
6. `{DIR}/reel.json`을 쓴다:

```json
{
  "meta": {"theme":"가족","qPattern":"p3","up":true,"pillar":"P2 정서·공감"},
  "cuts": [
    {"text":"엄마는 내가 없을 때//뭐 해?","speaker":"child","emotion":"이별",
     "card":"family.farewell.1.webp","clip":"v-0.mp4"}
  ],
  "cta": {"text":"엄마는 네 생각하면서 일해.","follow":"매일 밤, 아이의 질문 하나"}
}
```

- `//` = 줄바꿈 · `==강조==` = 노란 형광(good 컷에서만)
- `qPattern`은 `p1`~`p4` 중 **직전 편과 다른 것**
- `theme`도 **직전 편과 다른 것** (밤·성장·가족·자연·마법·모험)

## 자기 검사 (출력 전)
- [ ] 합니다체 0건
- [ ] 컷 6개 · bad 1개 · good 1개
- [ ] 첫 컷이 질문이고 12자 안팎인가
- [ ] ✅ 대사가 **오늘 밤 그대로 쓸 수 있는 문장**인가 (추상적 조언이면 다시)
- [ ] 최근 3편과 기둥·테마·qPattern이 겹치지 않는가
```

- [ ] **Step 3: reel-designer 에이전트 개정**

`.claude/agents/reel-designer.md` 본문을 교체한다:

```markdown
---
name: reel-designer
description: Little Tale 스토리 릴스의 영상을 만든다. Higgsfield MCP로 컷별 Kling 클립을 생성하고 make-story-reel.sh로 합성한다. 릴스 렌더/영상 제작 요청이면 이 에이전트로.
---

# reel-designer — 스토리 릴스 영상

입력 = `{DIR}/reel.json` (reel-writer 산출물). 스펙 = `docs/specs/2026-08-02-reel-redesign-design.md`.

## 절차

1. **컷별 클립 생성** — Higgsfield MCP image-to-video
   - 참조 이미지: `brand/assets/cards/{cuts[i].card}`
   - 모델 **Kling 3.0** · 5초 · 9:16
   - 프롬프트 템플릿:
     ```
     {장면 묘사}. Soft flat cartoon illustration with bold brown outlines,
     pastel background. A child with curly orange-red hair in a yellow raincoat
     and red rain boots. The character design must stay exactly as in the
     reference image. Gentle motion, no camera shake, 5 seconds.
     ```
   - 결과를 `{DIR}/clips/v-{i}.mp4`로 저장한다
   - **엄마가 나오는 컷(3·4)은 손만 그린다** — 얼굴 묘사를 프롬프트에 넣지 않는다

2. **합성**
   ```bash
   ./scripts/make-story-reel.sh {DIR}
   ```

3. **검수** — 아래를 확인하고 어긋나면 해당 컷만 재생성한다
   - [ ] 6클립에서 밀리가 동일 인물로 보이는가
   - [ ] 길이 34~36초 (`ffprobe`)
   - [ ] 1080×1920 · 30fps · yuv420p
   - [ ] 첫 3초에 브랜드마크가 없는가
   - [ ] 커버가 3:4 크롭에서 안 잘리는가

4. **비용 기록** — 실소모 크레딧을 `docs/COST.md` 편별 로그에 추가한다.
   월 누계가 상한($X)에 닿으면 **중단하고 사용자에게 보고**한다

5. `output/drafts/{슬러그}/`에 `reel.mp4` · `cover.png` · `reel.json`을 남기고 승인 대기
```

- [ ] **Step 4: make-reel 스킬 개정**

`.claude/skills/make-reel/SKILL.md` 본문을 교체한다:

```markdown
---
name: make-reel
description: Little Tale 인스타 릴스(스토리 릴스)를 트렌드 벤치마킹부터 완성 영상까지 반자동으로 만들 때 반드시 사용. "릴스 만들어줘", "영상 만들어줘", "릴스 다시/수정" 등 릴스 제작·재실행 요청이면 이 스킬로. trend-scout→reel-writer→reel-designer 파이프라인을 조율하고 사람 승인 게이트(output/drafts)로 끝낸다.
---

# make-reel — 스토리 릴스 오케스트레이터

**릴스 = 밀리가 던지는 질문 하나로 시작하는 34~36초 애니메이션.**
카드뉴스(부모의 고민 → 정보)와 축이 다르다. 스펙 = `docs/specs/2026-08-02-reel-redesign-design.md`.

## 데이터 흐름
작업 폴더 `_workspace/{슬러그}/`, 최종 `output/drafts/{슬러그}/`
```
01_trends.md          (trend-scout — 또는 data/trends 재사용)
reel.json             (reel-writer — 질문 + 6컷 + ❌/✅ + 감정 태그 + 카드)
clips/v-{0..5}.mp4    (reel-designer — Higgsfield MCP Kling 3.0)
cover.png · subs/ · reel.mp4   (make-story-reel.sh)
```

## Phase 1: 트렌드
`data/trends/`에 신선한 분석이 있으면 재사용한다. 없으면 `trend-scout` 호출.
**트렌드가 정하는 건 "이번 주 어떤 주제"뿐이다.** 구조·톤·캐릭터는 절대 따라가지 않는다.

## Phase 2: 대본 (reel-writer)
`docs/QUESTIONS.md`에서 질문을 고르고 `reel.json`을 만든다.
**`docs/SWIPE-FILE.md`를 먼저 읽어 최근 3편의 기둥·테마·qPattern을 확인하고 다른 것을 고른다.**
같은 주 카드뉴스와 서브토픽이 겹치면 안 된다.

## Phase 3: 영상 (reel-designer)
Higgsfield MCP로 컷 6개를 만들고 `make-story-reel.sh`로 합성한다.
**비용 상한 월 $X.** 누계는 `docs/COST.md`.

## Phase 4: 승인
`output/drafts/{슬러그}/`에 남기고 텔레그램으로 알린다.
게시는 사용자가 하되 **인스타 앱에서 음원을 얹어야 한다**(API로 불가, 10초).

## 재실행
- "대본만 다시" → Phase 2만
- "3번 컷만 다시" → 그 컷 클립만 재생성 후 `make-story-reel.sh` 재실행
- "전부 다시" → `_workspace/{슬러그}`를 `_prev`로 옮기고 Phase 1부터
```

- [ ] **Step 5: 사전 조건 검사가 도는지 확인**

일부러 잘못된 `reel.json`으로 검사를 태운다.

Run:
```bash
cd ~/dev/little-tale-marketing
D=output/drafts/_gatetest; rm -rf "$D"; mkdir -p "$D"
echo '{"cuts":[{"text":"a","speaker":"child","card":"x.webp","clip":"v-0.mp4"}]}' > "$D/reel.json"
./scripts/make-story-reel.sh "$D"; echo "exit=$?"
```
Expected: `❌ reel.json 검사 실패:` + `컷이 6개가 아님: 1개` · `컷0: 클립 없음 …` · `❌(kind:bad) 컷이 없음 …` · `✅(kind:good) 컷이 없음 …` · `exit=1`

```bash
rm -rf output/drafts/_gatetest
```

- [ ] **Step 6: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add scripts/make-story-reel.sh .claude/agents/reel-writer.md .claude/agents/reel-designer.md .claude/skills/make-reel/SKILL.md
git commit -m "feat: 스토리 릴스 오케스트레이터 + 에이전트/스킬 개정

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 8: 첫 편 제작 — "엄마는 내가 없을 때 뭐 해?"

**Files:**
- Create: `output/drafts/2026-08-02-엄마는없을때/` 일체
- Modify: `docs/COST.md` · `docs/SWIPE-FILE.md`

**Interfaces:**
- Consumes: Task 1~7 전부
- Produces: 승인 대기 릴스 1편. **이 태스크가 파이프라인 전체의 실제 검증이다**

- [ ] **Step 1: 대본 작성 (reel-writer)**

`output/drafts/2026-08-02-엄마는없을때/reel.json`:
```json
{
  "meta": {"theme":"가족","qPattern":"p3","up":true,"pillar":"P2 정서·공감"},
  "cuts": [
    {"text":"엄마는 내가 없을 때//뭐 해?","speaker":"child","emotion":"이별","clip":"v-0.mp4"},
    {"text":"아이 머릿속에선","speaker":"narr","emotion":"전개","clip":"v-1.mp4"},
    {"text":"엄마가 없어지는 거예요","speaker":"narr","emotion":"좌절","clip":"v-2.mp4"},
    {"text":"엄마도 바빠. 금방 올게.","speaker":"mom","kind":"bad","emotion":"좌절","clip":"v-3.mp4"},
    {"text":"엄마는 ==네 생각하면서== 일해.//여기 손에 넣어줄게.","speaker":"mom","kind":"good","emotion":"관계","clip":"v-4.mp4"},
    {"text":"아이가 원하는 건 시간이 아니라//연결의 증거예요","speaker":"narr","emotion":"기쁨","clip":"v-5.mp4"}
  ],
  "cta": {"text":"엄마는 네 생각하면서 일해.","follow":"매일 밤, 아이의 질문 하나"}
}
```

`card` 필드는 아직 비어 있다. 컷마다 채운다:

```bash
cd ~/dev/little-tale-marketing
D=output/drafts/2026-08-02-엄마는없을때
python3 - "$D/reel.json" <<'PY'
import json,subprocess,sys
p=sys.argv[1]; d=json.load(open(p,encoding='utf-8'))
used=[]
for c in d['cuts']:
    out=subprocess.run(["python3","scripts/pick-card.py",c['emotion'],
                        "--theme",d['meta']['theme'],"--exclude",",".join(used)],
                       capture_output=True,text=True)
    if out.returncode:  # 테마 안에 후보가 없으면 테마 제한을 푼다
        out=subprocess.run(["python3","scripts/pick-card.py",c['emotion'],
                            "--exclude",",".join(used)],
                           capture_output=True,text=True,check=True)
    c['card']=out.stdout.strip(); used.append(c['card'])
json.dump(d,open(p,'w',encoding='utf-8'),ensure_ascii=False,indent=2)
print("\n".join(f"{c['emotion']} → {c['card']}" for c in d['cuts']))
PY
```
Expected: 6줄 출력, **카드 6개가 서로 다름**

- [ ] **Step 2: 컷 6개 클립 생성 (reel-designer)**

Higgsfield MCP · Kling 3.0 · 5초 · 9:16. 컷별 장면:

| 컷 | 장면 프롬프트 (앞부분) |
|---|---|
| 0 | 어린이집 문 앞에서 가방끈을 쥔 아이가 뒤를 돌아본다 |
| 1 | 아이의 상상 — 방 안에서 엄마의 모습이 서서히 흐려진다 |
| 2 | 방이 점점 커지고 아이는 점점 작아진다 |
| 3 | 문이 천천히 닫히고 화면이 어두워진다 |
| 4 | 어른의 손이 아이 손바닥에 하트를 그려준다 **(손만, 얼굴 없음)** |
| 5 | 아이가 손을 꼭 쥐고 걸어 들어간다. 손바닥의 하트가 반짝인다 |

각 프롬프트 뒤에 Task 7 Step 3의 캐릭터 고정 문구를 붙인다.

- [ ] **Step 3: 합성**

Run:
```bash
cd ~/dev/little-tale-marketing
./scripts/make-story-reel.sh output/drafts/2026-08-02-엄마는없을때
```
Expected: `✓ reel.json 검사 통과` → `✅ 에셋 렌더 완료` → `✅ …reel.mp4 (35.x초 …)`

- [ ] **Step 4: DoD 검증**

Run:
```bash
cd ~/dev/little-tale-marketing
D=output/drafts/2026-08-02-엄마는없을때
ffprobe -v error -show_entries format=duration -show_entries stream=width,height,r_frame_rate,pix_fmt -of default=nw=1 "$D/reel.mp4"
ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$D/cover.png"
# 그리드 3:4 크롭에서 커버 텍스트가 잘리는지
ffmpeg -y -i "$D/cover.png" -vf "crop=1080:1440:0:0" /tmp/cover-grid.png >/dev/null 2>&1
mkdir -p /tmp/fc && ffmpeg -y -i "$D/reel.mp4" -vf "fps=1/3" /tmp/fc/f-%02d.png >/dev/null 2>&1
```

체크리스트:
- [ ] 길이 34~36초 · 1080×1920 · 30/1 · yuv420p
- [ ] 커버 1080×1440
- [ ] `/tmp/cover-grid.png`에서 질문 텍스트가 안 잘림
- [ ] `/tmp/fc/` 프레임에서 밀리가 **6컷 내내 동일 인물**로 보임
- [ ] 컷 4에 엄마 **얼굴이 없음** (손만)
- [ ] 첫 3초 프레임에 브랜드마크 없음
- [ ] 자막 합니다체 0건

- [ ] **Step 5: 비용·제작 로그 기록**

`docs/COST.md` 편별 로그에 한 줄 추가한다:
```markdown
| 2026-08-02 | 2026-08-02-엄마는없을때 | 6 | 0 | (실측값) | (누계) |
```

`docs/SWIPE-FILE.md` 제작 로그에 한 줄 추가한다 — 기둥(P2 정서·공감) · 질문 · 테마(가족) · qPattern(p3) · 사용 카드 6개.
**다음 편이 중복을 피하려면 이 기록이 있어야 한다.**

- [ ] **Step 6: 사용자에게 전달**

`reel.mp4`와 `cover.png`를 보여주고 승인을 받는다. 게시 시 **인스타 앱에서 음원을 얹어야 한다**고 안내한다.

- [ ] **Step 7: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add docs/COST.md docs/SWIPE-FILE.md "output/drafts/2026-08-02-엄마는없을때/reel.json"
git commit -m "feat: 첫 스토리 릴스 — 엄마는 내가 없을 때 뭐 해?

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 9: 문서 정합성 마무리

**Files:**
- Modify: `docs/REEL.md` · `docs/REEL-SCRIPT.md` · `docs/REEL-PSYCHOLOGY.md` · `docs/VIDEO.md` · `CLAUDE.md`

**Interfaces:**
- Consumes: Task 8의 실측 결과
- Produces: 문서와 코드가 어긋나지 않는 상태. 다음 세션이 옛 스펙을 읽고 잘못 만드는 것을 막는다

- [ ] **Step 1: REEL.md 확정 사항 표 교체**

`docs/REEL.md`의 「확정 사항」 표를 아래로 바꾸고, 「1-2. 동화책 구조」 절 전체를 삭제한다:

```markdown
| 항목 | 결정 | 이유 |
|---|---|---|
| 주제 | 카드뉴스와 **같은 6기둥, 반대 진입점** | 카드뉴스=부모의 고민 / 릴스=아이의 질문 (`QUESTIONS.md`) |
| 길이 | **34~36초** (6컷 × 5초 + CTA 5초) | 리서치 15~45초 · 완주율로 검증 예정 |
| **형식** | **아이의 질문 → 상상 애니메이션 → ❌/✅ 대사** (2026-08-02 확정) | 움직임이 필수인 유일한 형식. 정지 슬라이드쇼는 카드뉴스의 열화판이 된다 |
| 캐릭터 | **밀리 고정** — 제품 에셋 823장에서 상황별 매핑 | 계정 정체성 = 팔로우 이유 |
| 음성 | **자막만 + 인앱 음원** | TTS 어색함 회피 · 음원은 게시 시 10초 수작업 |
| 도구 | **Higgsfield MCP** Kling 3.0 | 상한 월 $X (`COST.md`) |
```

맨 위에 한 줄 추가한다:
```markdown
> ⚠️ **2026-08-02 전면 개정.** 동화책 페이지 넘김 방식은 폐기(`scripts/_archive/`).
> 진실은 `docs/specs/2026-08-02-reel-redesign-design.md`.
```

- [ ] **Step 2: REEL-SCRIPT.md를 6컷 형식으로 교체**

기존 초 단위 표를 Task 7 Step 2의 6컷 표로 바꾸고, 스펙 §4 스크립트 3편을 예시로 넣는다.

- [ ] **Step 3: REEL-PSYCHOLOGY.md 상단 경고 교체**

맨 위 인용 블록을 바꾼다:
```markdown
> ⚠️ **형식 재확정 2026-08-02**: 릴스는 **아이의 질문 → 상상 애니메이션 → ❌/✅ 대사**로 간다.
> 아래 심리 장치는 그대로 유효하다. 다만 **★패턴 인터럽트는 컷3(❌ 흔한 대답)이 담당**한다 —
> 부모의 흔한 대답을 먼저 보여줘 뜨끔하게 만든 뒤 컷4의 ✅가 대비로 살아난다.
```

- [ ] **Step 3-2: VIDEO.md 갱신**

`docs/VIDEO.md`는 옛 파이프라인의 구현 함정 문서다. 아래를 고친다:
- 14행 `brand/templates/reel.html` → `scripts/_archive/reel.html`(보관) 표기
- 21행 `./scripts/make-reel.sh …` → `./scripts/make-story-reel.sh {폴더}`
- 29·47행 나레이션·`GEMINI_VOICE` 관련 서술 삭제 (**나레이션 없음**)
- 맨 위에 추가:
  ```markdown
  > ⚠️ 2026-08-02: 나레이션·zoompan·xfade 기반 서술은 `scripts/_archive/`로 옮겨진 옛 파이프라인 것이다.
  > 현행 릴스는 하드컷 concat이다 — `docs/specs/2026-08-02-reel-redesign-design.md`.
  > **아래 Chrome/ffmpeg 함정 기록은 여전히 유효하다.**
  ```

- [ ] **Step 4: CLAUDE.md 변경 이력 추가**

`CLAUDE.md` 변경 이력 표 맨 아래에 추가한다:
```markdown
| 2026-08-02 | 릴스 전면 재설계 — 동화책 페이지 넘김 폐기, **아이의 질문 → 상상 애니메이션 → ❌/✅ 대사**로 전환. 밀리(제품 마스코트) 고정 + 제품 에셋 823장 매핑. Higgsfield MCP(Kling 3.0), 비용 상한 월 $X. 스펙 `docs/specs/2026-08-02-reel-redesign-design.md` |
```

`CLAUDE.md`의 하네스 트리거 규칙에서 `make-reel` 설명을 스토리 릴스로 갱신한다.

- [ ] **Step 5: 문서 간 모순 검사**

Run:
```bash
cd ~/dev/little-tale-marketing
echo "--- 옛 형식 잔재 (있으면 안 됨) ---"
grep -rn "동화책 페이지 넘김\|slideleft\|나레이션" docs/REEL.md docs/REEL-SCRIPT.md docs/REEL-PSYCHOLOGY.md CLAUDE.md | grep -v "폐기\|_archive\|없음\|회피"
echo "--- 길이 표기 일관성 ---"
grep -rn "34~42초\|34~36초\|41.5\|49.8" docs/REEL*.md CLAUDE.md
echo "--- 삭제된 스크립트 참조 ---"
grep -rn "make-reel\.sh\|_compose_reel\.py\|gen-narration\.sh" docs/ CLAUDE.md .claude/ | grep -v "_archive"
```
Expected: 첫 블록 **결과 없음** · 길이는 **34~36초로 통일** · 삭제된 스크립트 참조 **결과 없음**

어긋나는 게 있으면 고치고 다시 실행한다.

- [ ] **Step 6: 커밋**

```bash
cd ~/dev/little-tale-marketing
git add docs/REEL.md docs/REEL-SCRIPT.md docs/REEL-PSYCHOLOGY.md CLAUDE.md
git commit -m "docs: 릴스 문서를 스토리 릴스 스펙에 맞춰 개정

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## 스코프 밖 (이 계획에 없음)

스펙 §12·§13에 기록된 것들. **이 계획에서 건드리지 않는다.**

- 카드뉴스 3:4 그리드 좌우 잘림 결함 (안전여백 88px < 크롭 135px)
- 카드뉴스 커버 명도 불균일
- 인스타 게시 자동화 (앱 심사 대기 — `docs/USER-TASKS.md` U4)
- Veo 네이티브 오디오로 밀리 목소리 (v2 보류)
- 34~36초 길이 검증 (게시 후 완주율로 `SWIPE-FILE.md`에서 조정)
