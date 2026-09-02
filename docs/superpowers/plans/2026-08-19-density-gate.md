# 정보 밀도 관문 이식 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 외부 원칙집 「70. 콘텐츠 원칙 라이브러리 v0.1」 체크리스트 13·12항과 §5 배수 보고를 **우리 제품 형태로 번역해** 이식한다 — 본문이 「검색하면 나오는 말」로만 채워지면 렌더로 못 가게 하고, 심판이 마지막에 「이걸 왜 봐?」를 묻게 한다.

**Architecture:** 세 층으로 나눈다. ①**기계**(`check-slides.py`·`check-storyboard.py`)는 «밀도 라벨이 실재하고 본문·원장과 이어져 있는가»만 본다 — 기계는 「검색하면 나오는 말인지」를 판정할 수 없다. ②**심판**(`manuscript-referee`·`copy-referee`)이 그 판정을 맡고, 동시에 시간 가치 두 질문을 묻는다. ③**원장**(`SWIPE-FILE` `T17` + `SCORECARD` `T17`)이 이 규칙을 6개월 만료 시계에 올린다. 기계가 못 보는 것을 문서에 적어 두지 않고 **심판에게 넘기는 것**이 이 설계의 핵심이다.

**Tech Stack:** Python 3 (표준 라이브러리만) · bash 실행 기반 테스트(`*.test.sh`) · Markdown 원장

**Spec:** 원문 `~/Downloads/70_콘텐츠-원칙-라이브러리_v0.1.md` 체크리스트 13·12 + §5 「보고는 배수로」 + §6 벤치마크. 판정 근거는 이 세션의 이식 판정 아티팩트.

## Global Constraints

- **해요체 하나로. 합니다체 금지.** 사용자에게 보이는 모든 문자열(게이트 실패 메시지 포함)에 적용. 단 `check-*.py` 의 기존 실패 메시지는 **다/이다체**를 쓰는 곳이 있다(`check-storyboard.py`) — **그 파일의 기존 문체를 따른다.** 새 문체를 들여오지 않는다.
- **자기가 만진 파일만 `git add`.** `git add -A` · `git add .` · `git commit -a` 금지 (settings.json deny). 이 레포는 여러 세션이 동시에 돈다.
- **SCORECARD 1단계 상한 12줄.** 현재 채택 줄 11개(T1~T7·T10~T13). `T17` 를 올리면 **정확히 12줄 = 상한**이다. 13번째는 못 올린다.
- **`score-rules.py` 를 통과해야 한다.** 새 원장 줄은 ①`SWIPE-FILE` 이식 판정 원장에 같은 ID가 있어야 하고(고아 ID 검사) ②배선란이 가리키는 **파일이 실재**해야 하고(유령 배선 검사) ③상태 어휘가 `✅배선됨` 등 정해진 값이어야 한다.
- **새 이식 규칙은 `SWIPE-FILE` 한 줄 + `SCORECARD` 한 줄이 같은 커밋**에 있어야 채택이다 (SCORECARD 지속 규칙 5).
- **절대룰 7 — 팩트 추측 금지.** 이 계획의 어떤 단계도 「밀도 높은 정보」를 지어내지 않는다. 출처가 레포 안 파일이어야 한다.
- 테스트 프레임워크가 없다. 검증은 `scripts/*.test.sh` 실행 기반이고, **픽스처는 `$TMP` 에 만든다** — `output/` 의 실제 편을 쓰면 승인·보류로 옮겨질 때마다 깨진다.

---

## 우리 제품에 맞춘 번역 — 원문과 무엇이 다른가

| 원문 (미국 · 규제 직군 대행) | 우리 (한국 · 4~8세 부모 · 자사 브랜드) | 왜 바꿨나 |
|---|---|---|
| 「실무자만 아는 정보」 출처 = **클라이언트 프로필 §D** | 출처 = **레포 안 원장** (`data/trends/` 질문 원문 · `docs/EXTERNAL-FACTS.md`) | 🔴 **우리에겐 저자가 없다.** 브랜드 계정이라 「전문가 개인의 실제 관점」이 구조적으로 존재하지 않는다. 원문을 그대로 옮기면 배선할 곳이 없어 규칙이 죽는다 |
| ③ = 실무자만 아는 **법률 절차** | ③ = 세 갈래 중 하나 — `quote`(부모·아이가 실제로 한 말) · `threshold`(4~8세 안에서 갈리는 조건) · `caveat`(언제는 안 통하는지) | 육아엔 「영치금 압류」 같은 비밀 절차가 없다. 우리 쪽 등가물은 **원문 인용 · 연령 경계 · 단서 조항** 셋이다. 셋째가 원문 §6이 짚은 「집행권원이 먼저」에 해당한다 |
| 「이 사람이 클라이언트를 더 **신뢰**하게 되나」 | 「이 계정을 **다시 볼 이유**가 하나라도 늘었나」 | 도달 N인 지금 「신뢰」는 심판이 판정할 수 없는 추상어다. 「다시 볼 이유」는 절대룰 3(CTA 1순위=팔로우)과 직결되고 인용으로 판정된다 |
| 조회수→팔로워 전환율 0.5~1% | **가져오지 않는다** | 우리 1급 지표는 **공유/좋아요 비**(FUNNEL). 자를 두 개 두면 둘 다 못 믿는다 |
| 13항 전부를 대본 관문으로 | **2항만.** 나머지 11항은 이미 배선돼 있다 | 역접어·문장 길이·직접 판매·클리셰는 `check-slides.py`·humanizer·copy-referee 가, 오픈 루프·화면 텍스트는 REEL-GRAMMAR 가 이미 본다 |

---

## File Structure

| 파일 | 책임 | 태스크 |
|---|---|---|
| `docs/audits/2026-08-19-density-labeling.md` | **생성.** 재고 편 사후 라벨링 결과 — 적용 범위를 정하는 근거 | 1 |
| `scripts/check-slides.py` | **수정.** 규칙 `40` 정보 밀도 (카드뉴스) | 2 |
| `scripts/check-slides.test.sh` | **수정.** 규칙 40 테스트 | 2 |
| `scripts/check-storyboard.py` | **수정.** 규칙 `S54` 정보 밀도 (릴스 F3 전용) | 3 |
| `scripts/check-storyboard.test.sh` | **수정.** S54 테스트 | 3 |
| `docs/SWIPE-FILE.md` | **수정.** 이식 판정 원장 `T17` 한 줄 | 4 |
| `docs/SCORECARD.md` | **수정.** 규칙 원장 `T17` 한 줄 + 게이트 사전 `R40`·`S54` | 4 |
| `.claude/agents/manuscript-referee.md` | **수정.** 밀도 판정 + 시간 가치 두 질문 | 5 |
| `.claude/agents/copy-referee.md` | **수정.** 시간 가치 두 질문 | 5 |
| `.claude/skills/make-cardnews/SKILL.md` | **수정.** Phase 3-6 호출부가 `density` 두 값을 넘긴다 | 5 |
| `docs/FUNNEL.md` | **수정.** 「보고는 배수로」 한 절 | 6 |
| `data/insights/README.md` | **생성.** 편별 지표 스키마 (배수 필드 포함) | 6 |

---

### Task 1: 반증 실험 — 재고에 ③이 있었나

**목표:** 관문의 **적용 범위**를 인상이 아니라 데이터로 정한다. 「밀도가 없다」가 아니라 「우리 포맷엔 ③을 놓을 칸이 없다」일 수 있다 — 그러면 전 편에 거는 건 규칙이 아니라 족쇄다.

**Files:**
- Create: `docs/audits/2026-08-19-density-labeling.md`
- Read only: `output/_archive/*/manuscript.txt` · `output/approved/*/manuscript.txt` · `output/drafts/*/manuscript.*` · `output/drafts/2026-08-17-거짓말/storyboard.json`

**Interfaces:**
- Produces: 판정 한 줄 — `SCOPE = all | F3-only`. Task 2·3이 이 값을 읽어 적용 범위를 정한다.

- [ ] **Step 1: 원고 목록을 뽑는다**

```bash
cd ~/dev/little-tale-marketing
find output -name "manuscript.txt" -o -name "manuscript.md" | sort
```

기대: 카드뉴스 원고 12편 내외 + 릴스 원고 2편.

- [ ] **Step 2: 편마다 세 갈래를 찾아 라벨링한다**

원고를 하나씩 Read 하고, 아래 셋 중 **하나라도** 해당하는 문장이 있으면 그대로 인용한다. 없으면 `없음`.

| 갈래 | 무엇인가 | 이 편에서 찾는 법 |
|---|---|---|
| `quote` | 부모·아이가 **실제로 한 말**. 우리가 지어낸 대사가 아니라 원장에 있는 문장 | `data/trends/` 질문 원문에 같은 문장이 있나 |
| `threshold` | **4~8세 안에서 갈리는 조건** — "다섯 살까진 …, 여섯 살부턴 …" | 나이·횟수·기간이 조건으로 쓰였나 |
| `caveat` | **언제는 안 통하는지** — 처방의 단서 조항 | "단, …인 경우엔" 이 있나 |

🔴 **판정 기준은 하나다: 「이 문장을 네이버에 치면 첫 페이지에 나오나?」** 나오면 ①②고, 안 나오면 ③이다. 확신이 안 서면 `모호`로 적고 세지 않는다.

- [ ] **Step 3: 판정문을 쓴다**

`docs/audits/2026-08-19-density-labeling.md` 에 표 하나 + 판정 한 줄:

```markdown
# 정보 밀도 사후 라벨링 (2026-08-19)

> 왜: 「정보 밀도 관문(T17)」을 전 편에 걸지, 정보형에만 걸지를 정하려고.
> 방법: 재고 원고를 읽고 ③(검색하면 안 나오는 것)에 해당하는 문장을 인용한다.

| 편 | 포맷 | ③ 갈래 | 인용 |
|---|---|---|---|
| … | … | quote/threshold/caveat/없음 | "…" |

## 판정

- 카드뉴스 N/M 편에 ③이 있었다
- 릴스 N/M 편에 ③이 있었다
- **SCOPE = <all|F3-only>** — <한 줄 근거>
```

**판정 규칙 (미리 못박는다 — 결과를 보고 기준을 만들지 않는다):**
- 카드뉴스 ③ 보유 **≥ 1/3** → 카드뉴스는 `all` (칸이 있다는 증거다)
- 카드뉴스 ③ 보유 **< 1/3** → 카드뉴스도 정보형 레시피(R1~R6)에만 건다
- 릴스는 **F3(정보성 리스트)에만** 건다 — F1 거울형 30초는 장면 재현이라 ③을 놓을 칸이 구조적으로 없다. 이건 실측과 무관한 형식 판단이다

- [ ] **Step 4: 커밋**

```bash
git add docs/audits/2026-08-19-density-labeling.md
git commit -m "docs(audit): 재고 원고에 «검색하면 안 나오는 것»이 있었는지 전수로 셌다"
```

---

### Task 2: 카드뉴스 밀도 관문 — `check-slides.py` 규칙 40

**목표:** 밀도 라벨이 **본문과 원장 양쪽에 실제로 이어져 있는지**를 기계가 강제한다. 라벨만 적고 본문엔 없는 것 · 출처가 없는 파일을 가리키는 것 둘 다 막는다.

**Files:**
- Modify: `scripts/check-slides.py` (규칙 26 블록 바로 뒤, 약 930행)
- Test: `scripts/check-slides.test.sh`

**Interfaces:**
- Consumes: Task 1의 `SCOPE`
- Produces: `meta.json` 의 `density` 계약 —
  ```jsonc
  "density": {
    "kind":   "quote|threshold|caveat",   // 세 갈래 중 하나
    "claim":  "본문에 실제로 있는 문장 그대로",  // 8장 어딘가에 이 문자열이 있어야 한다
    "source": "data/trends/2026-08-18-question-demand.md"  // 레포에 실재하는 파일
  }
  ```
  Task 3(릴스)·Task 5(심판)가 같은 세 키를 쓴다.

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-slides.test.sh` 의 마지막 테스트 블록 뒤에 붙인다. 이 파일의 관용구를 따른다 — `mk` 로 통과 초안을 만들고 한 군데만 망가뜨린 뒤 `t <설명> <실제> <기대패턴>`.

```bash
# ── 40. 정보 밀도 (T17) ──────────────────────────────────────────
d="$(mk density-ok)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"“정말이야?”","source":"docs/SCORECARD.md"}}
JSON
out="$(python3 scripts/check-slides.py "$d" 2>&1)"
t "40 통과: 라벨·본문·출처가 다 이어져 있으면 안 잡는다" "$out" "✅ 검수 통과"

d="$(mk density-missing)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1"}
JSON
out="$(python3 scripts/check-slides.py "$d" 2>&1)"
t "40 누락: density 가 없으면 잡는다" "$out" "40 밀도.*density"

d="$(mk density-badkind)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"insight","claim":"“정말이야?”","source":"docs/SCORECARD.md"}}
JSON
out="$(python3 scripts/check-slides.py "$d" 2>&1)"
t "40 갈래: kind 가 세 값 밖이면 잡는다" "$out" "40 밀도.*kind"

d="$(mk density-ghost-claim)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"본문에 없는 문장이에요","source":"docs/SCORECARD.md"}}
JSON
out="$(python3 scripts/check-slides.py "$d" 2>&1)"
t "40 유령 인용: claim 이 본문에 없으면 잡는다" "$out" "40 밀도.*본문"

d="$(mk density-ghost-source)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"“정말이야?”","source":"data/trends/없는파일.md"}}
JSON
out="$(python3 scripts/check-slides.py "$d" 2>&1)"
t "40 유령 출처: source 파일이 없으면 잡는다" "$out" "40 밀도.*출처"

# 🔴 적용 범위 — R7(토론형)은 density 가 없어도 안 걸려야 한다.
#    이 줄이 없으면 범위 누수를 못 잡는다. R1~R6 전용이라는 게 이 규칙의 절반이다.
d="$(mk density-r7)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R7"}
JSON
out="$(python3 scripts/check-slides.py "$d" 2>&1)"
t "40 범위: R7 은 density 가 없어도 40 으로 안 잡는다" "$out" "✅ 검수 통과"
```

🔴 마지막 케이스는 **`mk` 픽스처가 R7 게이트(규칙 27~31·33)를 통과하지 못할 수 있다.** 기본 픽스처는 정보형 구조다. 그러면 `✅ 검수 통과` 대신 R7 관련 실패가 뜬다 — 그때는 기대 패턴을 `"✅ 검수 통과"` 에서 **`"40 밀도"` 가 출력에 없음**을 보는 형태로 바꾼다:

```bash
if echo "$out" | grep -q "40 밀도"; then
  echo "  ✗ 40 범위: R7 인데 40 이 걸렸다"; FAIL=1
else
  echo "  ✓ 40 범위: R7 은 40 으로 안 잡힌다"
fi
```

둘 중 **실제로 도는 쪽**을 남긴다. 「어느 쪽이든 초록」이 되게 두지 않는다.

🔴 통과 케이스는 부정 grep 을 쓰지 않는다. `check-slides.py` 는 전부 통과했을 때 `✅ 검수 통과 — <이름>` 을 찍는다(`scripts/check-slides.py:1214`) — 그 문자열을 그대로 기대한다. 이 픽스처가 40 말고 다른 규칙에서 걸리면 그것도 여기서 드러난다.

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

```bash
bash scripts/check-slides.test.sh 2>&1 | grep -A2 "36 "
```
기대: 다섯 줄 중 **네 줄이 `✗`** (누락·갈래·유령 인용·유령 출처). 통과 케이스만 `✓`.

- [ ] **Step 3: 최소 구현을 넣는다**

`scripts/check-slides.py` 규칙 26 블록 **바로 뒤**에 붙인다. 위쪽에서 이미 파싱한 `meta_obj` 를 재사용한다 — 파일을 다시 열지 않는다(규칙 5 주석이 그 이유를 적어 뒀다).

```python
    # 40. 정보 밀도 (T17) — 「검색하면 나오는 말」로만 본문을 채웠는가
    #   🔴 기계는 «검색하면 나오나»를 판정할 수 없다. 그건 manuscript-referee 가 본다.
    #   여기서 막는 건 두 가지뿐이다 — 라벨만 적고 본문엔 없는 것(유령 인용),
    #   출처가 레포에 없는 파일을 가리키는 것(유령 출처). score-rules.py 의
    #   「유령 배선」 검사와 같은 클래스다.
    DENSITY_KINDS = ("quote", "threshold", "caveat")
    dens = (meta_obj or {}).get("density")
    if not isinstance(dens, dict):
        fails.append("40 밀도: meta.json 에 density 가 없어요 — "
                     "본문에 «검색하면 안 나오는 것» 한 줄과 그 출처를 적어주세요 (SCORECARD T17)")
    else:
        dk = str(dens.get("kind", "")).strip()
        claim = str(dens.get("claim", "")).strip()
        src = str(dens.get("source", "")).strip()
        if dk not in DENSITY_KINDS:
            fails.append(f"40 밀도: density.kind 가 «{dk or '없음'}» 이에요 — "
                         f"{'|'.join(DENSITY_KINDS)} 중 하나여야 해요")
        if not claim:
            fails.append("40 밀도: density.claim 이 비었어요 — 본문의 그 문장을 그대로 적어주세요")
        else:
            body = "".join(v for _, _, v, _ in fields)
            if _norm_ws(claim) not in _norm_ws(body):
                fails.append(f"40 밀도: density.claim «{claim}» 이 본문에 없어요 — "
                             "라벨만 있고 화면엔 없으면 밀도가 아니에요")
        if not src:
            fails.append("40 밀도: density.source 가 비었어요 — 근거 파일 경로를 적어주세요")
        elif not os.path.exists(os.path.join(ROOT, src)):
            fails.append(f"40 밀도: density.source «{src}» 가 레포에 없어요 — "
                         "출처 없는 밀도는 절대룰 7 위반이에요")
```

보조 함수와 `ROOT` 를 파일 상단 유틸 구역에 더한다 (이미 있으면 재사용):

```python
def _norm_ws(s):
    """공백·줄바꿈 차이로 인용이 어긋나는 걸 막는다."""
    return re.sub(r"\s+", "", s)
```

`ROOT` 가 이 파일에 없으면 상단에 더한다:

```python
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
```

- [ ] **Step 4: 적용 범위를 건다 — `R1~R6` 만**

🔴 **Task 1이 이미 판정했다: `CARDNEWS_SCOPE = R1-R6-only`.** 재고 카드뉴스 **0/16 편**에 ③이 없었다 — 1/3 문턱 근처도 아니었다. 그래서 전 편에 걸지 않고 **정보형 레시피에만** 건다. 조건 분기가 아니라 확정 사항이다.

위 규칙 40 블록 전체를 이 조건으로 감싼다:

```python
    # 적용 범위 — 정보형 레시피(R1~R6)만. 토론형 R7 은 처방을 안 주는 게 설계라
    #   «검색하면 안 나오는 항목»을 놓을 자리가 구조적으로 없다(RECIPES.md 토론형 절).
    #   근거: docs/audits/2026-08-19-density-labeling.md — 재고 0/16
    recipe = str((meta_obj or {}).get("recipe", "")).strip().upper()
    if re.fullmatch(r"R[1-6]", recipe):
```

🔴 `startswith("R")` 를 쓰지 않는다 — `R7` 은 물론 `R10` 같은 미래 값도 걸러야 한다. 정규식으로 못박는다.
🔴 `recipe` 가 비어 있으면(라벨 자체가 없으면) **이 규칙은 안 돈다.** 레시피 라벨 강제는 다른 규칙의 일이다 — 여기서 겸사겸사 잡지 않는다.

- [ ] **Step 5: 테스트를 돌려 통과를 확인한다**

```bash
bash scripts/check-slides.test.sh
```
기대: 전체 통과 (`FAIL=0`, 마지막 줄이 실패 0). 기존 174개 테스트가 하나도 안 깨져야 한다.

- [ ] **Step 6: 재고 편에 걸어 본다**

```bash
for d in output/drafts/*/; do [ -f "$d/slides.json" ] && { echo "── $d"; python3 scripts/check-slides.py "$d" 2>&1 | grep "40 밀도" || echo "  (40 없음)"; }; done
```
기대: 기존 편 전부 「40 밀도」로 잡힌다 — 아직 라벨이 없으니 정상이다. **이 출력을 커밋 메시지에 남긴다.**

- [ ] **Step 7: 커밋**

```bash
git add scripts/check-slides.py scripts/check-slides.test.sh
git commit -m "feat(gate): 본문이 «검색하면 나오는 말»로만 채워졌는지 아무도 안 봤다"
```

---

### Task 3: 릴스 밀도 관문 — `check-storyboard.py` 규칙 S54

**목표:** 정보성 릴스(F3)에도 같은 계약을 건다. **F1 거울형에는 안 건다** — 장면 재현 포맷엔 ③을 놓을 칸이 없다.

**Files:**
- Modify: `scripts/check-storyboard.py`
- Test: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: Task 2가 정한 `density` 세 키 계약 (`kind`·`claim`·`source`) — **이름을 바꾸지 않는다**
- Produces: `storyboard.json` 의 `meta.density`

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-storyboard.test.sh` 의 관용구는 `mk <이름> [파이썬 변형문]` + `run` + `t` 다. 기본 픽스처는 `format: F1` 이라 **F3 로 바꾸는 변형문이 모든 케이스의 앞머리**가 된다. CTA 엔드카드(S15) 블록 뒤에 붙인다.

```bash
echo "▶ 정보 밀도 (S54 — 2026-08-19)"
# 🔴 기본 픽스처는 F1 이다. F3 로 바꿔야 이 규칙의 적용 범위 안에 들어온다.
#    claim 은 컷 0 의 자막을 그대로 쓴다 — 라벨과 화면이 이어져 있는 상태가 기준선이다.
F3='d["meta"]["format"]="F3"'
DENS="$F3; d[\"meta\"][\"density\"]={\"kind\":\"quote\",\"claim\":\"그림자가 왜 먼저 와 있어?\",\"source\":\"docs/SCORECARD.md\"}"

t "F3 인데 density 가 없으면 잡는다" \
  "$(run "$(mk v_none "$F3")")"                                            "S54 meta.density 누락"
t "kind 가 세 값 밖이면 잡는다" \
  "$(run "$(mk v_kind "$DENS; d[\"meta\"][\"density\"][\"kind\"]=\"insight\"")")"   "S54 meta.density.kind"
t "claim 이 어느 자막에도 없으면 잡는다" \
  "$(run "$(mk v_ghost "$DENS; d[\"meta\"][\"density\"][\"claim\"]=\"화면에 없는 문장\"")")" "S54 .*자막에도 없다"
t "source 파일이 레포에 없으면 잡는다" \
  "$(run "$(mk v_src "$DENS; d[\"meta\"][\"density\"][\"source\"]=\"data/trends/없는파일.md\"")")" "S54 .*레포에 없다"
t "source 가 절대경로면 잡는다" \
  "$(run "$(mk v_abs "$DENS; d[\"meta\"][\"density\"][\"source\"]=\"/etc/hosts\"")")"        "S54 .*레포 밖"
t "source 가 상위 이동으로 레포를 벗어나면 잡는다" \
  "$(run "$(mk v_esc "$DENS; d[\"meta\"][\"density\"][\"source\"]=\"../../../../etc/hosts\"")")" "S54 .*레포 밖"
t "F3 에 셋을 갖추면 통과한다" \
  "$(run "$(mk v_ok "$DENS")")"                                            "계약 통과"
# 🔴 적용 범위 — F1 은 density 가 없어도 안 걸려야 한다. 이 줄이 없으면 범위 누수를 못 잡는다.
t "F1 은 density 가 없어도 통과한다" \
  "$(run "$(mk v_f1)")"                                                    "계약 통과"
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

```bash
bash scripts/check-storyboard.test.sh 2>&1 | grep -B1 -A1 "S54"
```
기대: 통과 케이스 둘 빼고 `✗`.

- [ ] **Step 3: 최소 구현을 넣는다**

`check-storyboard.py` 의 `check()` 안, `S37`(첫 댓글) 블록 뒤에 붙인다. **이 파일의 문체는 다/이다체다 — 거기에 맞춘다.**

```python
    # ── S54. 정보 밀도 ── T17. F3(정보성 리스트) 전용이다.
    #   🔴 F1 거울형에는 안 건다. 30초 장면 재현엔 «검색하면 안 나오는 항목»을 놓을 칸이
    #      구조적으로 없다 — 적용 범위이지 유예가 아니다(check-slides.py 규칙 23·25와 같은 형태).
    DENSITY_KINDS = ("quote", "threshold", "caveat")
    if str(meta.get("format", "")).strip().upper() == "F3":
        dens = meta.get("density")
        if not isinstance(dens, dict):
            err.append("S54 meta.density 누락 — F3 는 «검색하면 안 나오는 것» 한 줄과 "
                       "그 출처를 든다 (SCORECARD T17)")
        else:
            dk = str(dens.get("kind", "")).strip()
            claim = str(dens.get("claim", "")).strip()
            src = str(dens.get("source", "")).strip()
            if dk not in DENSITY_KINDS:
                err.append(f"S54 meta.density.kind={dk!r} — {'|'.join(DENSITY_KINDS)} 중 하나다")
            if not claim:
                err.append("S54 meta.density.claim 이 비었다 — 자막의 그 줄을 그대로 든다")
            else:
                subs = "".join(
                    re.sub(r"\s+", "", line)
                    for cut in cuts
                    for line in (cut.get("vo") or [])
                )
                if re.sub(r"\s+", "", claim) not in subs:
                    err.append(f"S54 meta.density.claim {claim!r} 이 어느 컷 자막에도 없다 — "
                               "라벨만 있고 화면엔 없으면 밀도가 아니다")
            if not src:
                err.append("S54 meta.density.source 가 비었다 — 근거 파일 경로를 든다")
            else:
                # 🔴 `os.path.join(root, src)` 만 쓰면 안 된다 — src 가 절대경로면 파이썬이
                #   root 를 버리고 src 를 그대로 쓴다. 「/etc/hosts」 가 그대로 통과한다.
                #   「../」 상위 이동도 레포를 벗어난다. 규칙 40 이 2026-08-19 리뷰에서
                #   정확히 이걸로 걸렸다(scripts/check-slides.py 규칙 40 주석) — 같은 구멍을
                #   여기서 두 번 파지 않는다. realpath 로 풀어 담김 여부를 본다.
                real_root = os.path.realpath(root)
                real_src = os.path.realpath(os.path.join(root, src))
                inside = real_src == real_root or real_src.startswith(real_root + os.sep)
                if os.path.isabs(src) or not inside:
                    err.append(f"S54 meta.density.source {src!r} 가 레포 밖이다 — "
                               "절대경로·상위 이동(../)은 못 쓴다. 근거는 레포 안 파일이다 (절대룰 7)")
                elif not os.path.exists(real_src):
                    err.append(f"S54 meta.density.source {src!r} 가 레포에 없다 — "
                               "출처 없는 밀도는 절대룰 7 위반이다")
```

🔴 `root` 는 `check()` 안에 이미 있는 지역 변수다 (`scripts/check-storyboard.py:415`, `str`). 새로 만들지 않는다. 이 파일엔 모듈 수준 `ROOT` 가 없다.

🔴 **왜 규칙 40 과 같은 코드를 복제하나.** 두 스크립트는 공용 모듈을 안 쓴다 — `check-slides.py` 와 `check-storyboard.py` 는 서로를 import 하지 않고, 이 레포에 공유 라이브러리 모듈 자체가 없다. 지금 하나 만드는 건 이 태스크의 범위 밖이다. 대신 **양쪽 테스트가 각자 탈출 케이스를 들고 있게** 해서 한쪽만 고쳐지는 걸 막는다.

- [ ] **Step 4: 테스트를 돌려 통과를 확인한다**

```bash
bash scripts/check-storyboard.test.sh
```
기대: 전체 통과. 기존 테스트 무손상.

- [ ] **Step 5: F3 재고 편에 걸어 본다**

```bash
python3 scripts/check-storyboard.py output/drafts/2026-08-17-거짓말 2>&1 | grep S54 || echo "(S54 없음)"
python3 scripts/check-storyboard.py output/drafts/2026-08-16-미워 2>&1 | grep S54 || echo "(F1 — 안 걸림 ✓)"
```
기대: 거짓말(F3)은 잡히고, 미워(F1)는 안 잡힌다.

- [ ] **Step 6: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "feat(gate): 정보성 릴스도 «검색하면 나오는 다섯 개»면 볼 이유가 없다"
```

---

### Task 4: 원장 두 줄 — `T17`

**목표:** 이 규칙을 **6개월 만료 시계** 위에 올린다. 원장에 없는 규칙은 판정도 기각도 못 받고 영원히 카피를 옥죈다 (SCORECARD 「왜 이 문서가 생겼나」).

**Files:**
- Modify: `docs/SWIPE-FILE.md` (이식 판정 원장 표 — `T13` 줄 뒤)
- Modify: `docs/SCORECARD.md` (규칙 원장 표 `T13` 줄 뒤 + 게이트 사전 표)

**Interfaces:**
- Consumes: Task 2·3이 만든 규칙 번호 (`check-slides.py` **40** · `check-storyboard.py` **S54**) — 배선란이 이걸 정확히 가리켜야 `score-rules.py` 유령 배선 검사를 통과한다

- [ ] **Step 1: `SWIPE-FILE.md` 이식 판정 원장에 `T17` 를 더한다**

`T13` 줄 바로 뒤. 기존 줄의 6칸 형식(`ID | 이식 후보(구조) | 근거 | 판정 | 왜`)을 그대로 따른다.

```markdown
| **T17** | **정보 밀도 — 「①② 누구나 아는 것 + ③ 그렇지 않은 것」** | 외부 원칙집 「70. 콘텐츠 원칙 라이브러리 v0.1」 체크리스트 13 + §6 벤치마크 — 최상 성과 대본의 재현 요소 4개 중 하나가 「①②는 검색하면 나온다. ③이 있어서 ①②도 산다」였다 | ✅ **채택 (번역)** | 🔴 **원문 그대로는 못 옮긴다** — 원문의 출처는 「클라이언트 프로필」인데 우리는 저자가 없는 브랜드 계정이다. 출처를 **레포 원장**(`data/trends/` 질문 원문 · `EXTERNAL-FACTS`)으로 갈고, ③을 `quote`·`threshold`·`caveat` 세 갈래로 좁혔다. 근거는 미국 대행 표본이라 **성과 증거가 아니다** — 가설이다 |
```

- [ ] **Step 2: `SCORECARD.md` 규칙 원장에 `T17` 를 더한다**

`T13` 줄 바로 뒤. 9칸 형식(`ID | 가설 | 층1 배선 | 층2 지표 | 합격선 | 표본 | 등재 | 만료 | 상태`).

```markdown
| **T17** | ③(검색하면 안 나오는 것)이 든 편이 없는 편보다 저장·공유가 높다 | `scripts/check-slides.py` **40** + `scripts/check-storyboard.py` **S54** (라벨·본문 일치·출처 실재) · 심판 `.claude/agents/manuscript-referee.md` (③이 진짜인지) · 범위 [`docs/audits/2026-08-19-density-labeling.md`](../../audits/2026-08-19-density-labeling.md) | 공유/좋아요 비 | ③ 보유 평균 ≥ 미보유 평균 × 1.2 | 각 3편 | 2026-08-19 | 2027-02-19 | `✅배선됨` 🔴 **대조군 주의** — 게이트가 전 편에 ③을 강제하면 미보유 편이 안 생겨 `T4`·`T5` 와 같은 판정불가에 빠진다. 대조군은 **재고 편**(라벨링 시점에 ③ 없던 편)이 맡는다 |
```

🔴 마지막 칸의 대조군 경고는 **빼지 않는다.** `T4`·`T5` 가 이미 「금지어 편을 일부러 안 만들어 대조군이 없다」로 판정불가에 빠져 있다. 같은 실수를 세 번째로 하는 걸 원장이 미리 적어 둔다.

- [ ] **Step 3: 게이트 사전에 `R40`·`S54` 을 더한다**

`SCORECARD.md` 의 게이트 사전 표(`R21`~`R26` 이 있는 표, 약 128행)에:

```markdown
| **R40** | 밀도 무라벨 | `meta.json` 에 `density` 없음 · `kind` 오값 · `claim` 이 본문에 없음 · `source` 파일이 레포에 없음 | `T17` — **라벨 없으면 영영 판정 불가** |
| **S54** | 밀도 무라벨 (릴스 F3) | `storyboard.json` `meta.density` 위와 같음. **F1 은 적용 범위 밖** | `T17` |
```

- [ ] **Step 4: 기계 검증 — `score-rules.py` 가 통과해야 한다**

```bash
python3 scripts/score-rules.py
```
기대: 실패 0건, 종료코드 0. 출력 첫 줄이 `📋 규칙 원장 — 총 12/12줄` 이어야 한다.

🔴 **12/12 는 상한이다.** 이 줄이 뜨면 다음 이식 규칙은 못 들어간다 — 그건 정상이고, 다음 채택 때 가장 오래된 미판정 규칙을 내려야 한다는 신호다.

- [ ] **Step 5: 커밋**

```bash
git add docs/SWIPE-FILE.md docs/SCORECARD.md
git commit -m "feat(scorecard): 규칙은 늘고 판정은 0인 병에 «밀도»를 만료 시계 위로 올린다"
```

---

### Task 5: 심판 두 명 — ③ 판정 + 시간 가치

**목표:** 기계가 못 보는 두 가지를 사람 대신 심판이 본다. ①`claim` 이 **진짜 ③인가**(검색하면 나오는 말을 라벨만 붙인 게 아닌가) ②**이걸 왜 봐?**

**Files:**
- Modify: `.claude/agents/manuscript-referee.md`
- Modify: `.claude/agents/copy-referee.md`

**Interfaces:**
- Consumes: `meta.json` 의 `density.claim` · `density.source` (Task 2 계약)
- 🔴 `manuscript-referee` 는 **`slides.json` 을 못 연다** (그 파일의 존재 이유다). `meta.json` 의 `density` 세 값은 **호출자가 프롬프트에 문자열로 넣어 준다** — 레시피 한 낱말과 같은 예외 취급이고, 그 이유를 에이전트 문서에 적는다.

- [ ] **Step 1: `manuscript-referee.md` 에 판정 항목 ④를 더한다**

현재 이진 판정 셋(①소재 하나 ②두 갈래 ③제품 압력 왜곡) 뒤에 넷째를 넣는다. `description` frontmatter 도 같이 고친다.

```markdown
### ④ 밀도 — 이 편에 「검색하면 안 나오는 것」이 있나

호출자가 `density.claim` 한 줄과 `density.source` 경로를 문자열로 줘요.
**그 문장을 산문 안에서 찾고**, 딱 하나만 판정해요:

> **이 문장을 네이버에 치면 첫 페이지에 나오나요?**

- **나온다** → 실패. 「기다려주세요」·「공감해주세요」처럼 어느 육아 계정에나 있는 말이에요.
- **안 나온다** → 통과. 부모가 실제로 쓴 말이거나(quote), 4~8세 안에서 갈리는
  조건이거나(threshold), 언제는 안 통하는지의 단서(caveat)예요.

🔴 **`source` 파일을 열지 마세요.** 실재하는지는 기계(규칙 40)가 이미 봤어요.
당신이 보는 건 **문장 하나**예요.
🔴 **인용 없는 실패는 무효**는 여기도 같아요. 실패면 산문의 그 문장을 그대로 인용해요.
```

- [ ] **Step 2: `manuscript-referee.md` 최종 판정 직전에 시간 가치 두 질문을 넣는다**

판정문 양식의 **맨 끝**, 「최종 답」 바로 앞:

```markdown
## 마지막 두 질문 (원문 체크리스트 12의 우리 번역)

판정을 적기 전에 이 둘을 반드시 답해요. **둘 다 「예」가 아니면 통과가 아니에요.**

1. **오늘 밤 뭐가 달라지나요?** — 이 편을 다 읽은 부모가 오늘 밤 **다르게 할 수 있는 것**을
   한 문장으로 적어요. 못 적으면 「아니오」예요. 「마음이 편해져요」는 답이 아니에요.
2. **이 계정을 다시 볼 이유가 하나라도 늘었나요?** — 다음 편을 기다릴 이유를 한 문장으로
   적어요. 「유익해서」는 답이 아니에요.

> 🔴 원문은 둘째를 「더 신뢰하게 되나」로 물어요. 우리는 도달이 0이라 「신뢰」를 판정할
> 수 없어서 **「다시 볼 이유」**로 바꿨어요 — 절대룰 3(CTA 1순위 = 팔로우)이 재는 것과
> 같은 축이에요.
```

- [ ] **Step 3: `copy-referee.md` 에 같은 두 질문을 넣는다**

`copy-referee` 는 문장 단위 심판이라 ④(밀도)는 **넣지 않는다** — 산문을 안 읽어서 판정할 수 없다. 시간 가치 두 질문만, 그 파일의 출력 양식 맨 끝에 붙인다. 문체는 그 파일을 따른다.

- [ ] **Step 4: 호출부를 고친다 — 안 그러면 심판이 밀도를 영영 못 받는다**

`.claude/skills/make-cardnews/SKILL.md` Phase 3-6 (약 246~252행)이 지금 **경로 + 레시피 낱말 둘만** 넘긴다. `density` 두 값을 더한다.

```markdown
Agent(subagent_type="manuscript-referee")
  입력: output/drafts/{slug}/manuscript.txt 경로
      + 레시피 한 낱말(`정보형` | `토론형`)
      + meta.json 의 `density.claim` 한 줄 · `density.source` 경로 (문자열로)
```

그리고 「경로와 레시피 낱말 **둘만** 넘긴다」 문장을 고친다:

```markdown
🔴 **넘기는 건 넷뿐이다** — 경로 · 레시피 낱말 · `density.claim` · `density.source`.
`slides.json`·`caption.txt`·`meta.json` 파일 자체·렌더 PNG 는 여전히 안 넘긴다.

> 🔴 **density 두 값이 예외인 이유** (2026-08-19): 심판은 `meta.json` 을 못 여는데
> (장 경계를 보면 「장마다 말은 되네」에 속는다) 밀도 판정에는 그 한 줄이 필요하다.
> 레시피 낱말과 같은 취급이다 — **장 경계를 드러내지 않는 문자열**이라 이 게이트의
> 존재 이유를 안 깬다.
```

🔴 `copy-referee` 호출부는 안 고친다 — 그쪽엔 밀도 판정을 안 넣기 때문이다.

- [ ] **Step 5: 수동 검증 — 실제 원고로 돌려 본다**

```bash
ls output/approved/2026-08-18-사과안하겠다는아이/manuscript.txt
```

`manuscript-referee` 를 그 원고 + `레시피=정보형` + `density.claim`(Task 1 라벨링에서 이 편에 붙은 인용, 없으면 임의의 본문 한 줄) 로 호출하고, 판정문에 **④와 두 질문이 실제로 나오는지** 눈으로 확인한다.

🔴 이건 프롬프트 변경이라 기계 테스트가 없다. **실행 없이 「됐다」고 적지 않는다.**

- [ ] **Step 6: 커밋**

```bash
git add .claude/agents/manuscript-referee.md .claude/agents/copy-referee.md .claude/skills/make-cardnews/SKILL.md
git commit -m "feat(referee): 심판 둘 다 자기 축만 보느라 «근데 이걸 왜 봐»를 아무도 안 물었다"
```

---

### Task 6: 배수 보고

**목표:** 지표가 들어오기 **전에** 「배수로 본다」를 계약으로 못박는다. 도달이 열린 뒤에 심으면 과거 편을 다시 계산해야 한다.

🔴 **스크립트를 짓지 않는다.** `data/insights/` 는 아직 없고 게시도 0편이다. 집계기를 미리 만드는 건 오버엔지니어링이다 — 스키마와 규칙만 심고, 계산은 `G2`(도달>0) 이후에 만든다.

**Files:**
- Modify: `docs/FUNNEL.md` (1급 지표 절 뒤)
- Create: `data/insights/README.md`

- [ ] **Step 1: `data/insights/README.md` 를 쓴다**

```markdown
# insights — 편별 실측 지표

> 언제 채우나: 게시 후 24h·72h. 판정 기준은 [`docs/SCORECARD.md`](../../SCORECARD.md) 가 권위다.
> 🔴 여기 숫자를 손으로 해석하지 않는다 — **배수**로만 읽는다 (아래).

편마다 `<슬러그>.json` 하나:

```jsonc
{
  "slug": "2026-08-18-아기가된첫째",
  "kind": "cardnews",        // cardnews | reel
  "posted": "2026-08-20",
  "reach": 0,                 // 도달
  "likes": 0,
  "sends": 0,                 // 공유 — 1급 지표의 분자
  "saves": 0,
  "profile_visits": 0,
  "follows": 0,
  "density_kind": "quote"     // 없으면 null — T17 대조군을 가르는 축
}
```

## 읽는 법 — 원시 숫자가 아니라 배수

같은 계정 안에서만 비교한다. 편 하나의 값은 **직전 게시 5편의 중앙값 대비 배수**로 적는다.

- `공유/좋아요 비` — 절대값으로 읽는 유일한 축 (FUNNEL 1급 지표 표가 구간을 준다)
- 나머지 전부 — `1.5x` · `0.4x` 형태. 「도달 N」는 판단을 못 만들고 「평균 대비 1.5x」는 만든다
- 표본 5편 미만이면 배수를 쓰지 않는다. `n/a` 로 둔다 — 없는 기준선으로 만든 배수가 원시 숫자보다 나쁘다
```

- [ ] **Step 2: `FUNNEL.md` 1급 지표 절 뒤에 한 절을 더한다**

```markdown
### 보고는 배수로 (2026-08-19)

지표를 원시 숫자로 적지 않는다. **직전 5편 중앙값 대비 배수**로 적는다 — 「도달 N」는
판단을 못 만들고 「평균 대비 1.5x」는 만든다. 스키마는 [`data/insights/README.md`](../../../data/insights/README.md).

- 예외: **공유/좋아요 비**는 절대값으로 읽는다. 위 표가 구간을 주기 때문이다
- 🔴 **조회수→팔로워 전환율은 안 쓴다.** 외부 가이드가 0.5~1%를 「건강 범위」로 주지만
  ①본인 주장 기준이고 ②우리 1급 지표는 공유/좋아요 비다. **자를 두 개 두면 둘 다 못 믿는다**
- 표본 5편 미만이면 배수를 쓰지 않는다 (`n/a`)
```

- [ ] **Step 3: 커밋**

```bash
git add docs/FUNNEL.md data/insights/README.md
git commit -m "feat(funnel): «도달 N»는 판단을 못 만들고 «평균 대비 1.5x»는 만든다"
```

---

## 검수 (매 태스크 뒤)

각 태스크 커밋 직후 **superpowers:requesting-code-review** 로 검수를 건다. 검수자에게 주는 것:

- 그 태스크의 계획 본문 (위 해당 절)
- `git diff HEAD~1` 범위
- 이 계획의 **Global Constraints**

**검수가 반드시 보는 것:**

| 태스크 | 검수 초점 |
|---|---|
| 1 | 판정 규칙을 **결과를 보기 전에** 못박았나. 「모호」를 통과로 세지 않았나 |
| 2 | `_norm_ws` 가 인용 대사의 따옴표(`“ ”` vs `" "`)를 다르게 취급하지 않나. `meta_obj` 가 `None`·비-dict 일 때 안 죽나 (규칙 5와 같은 버그 클래스) |
| 3 | `ROOT` 타입을 확인하고 썼나. F1 편이 정말 안 걸리나 (적용 범위 누수) |
| 4 | `score-rules.py` 가 실제로 통과하나. 배선란 경로가 실재하나. 12/12 상한을 넘지 않나 |
| 5 | `manuscript-referee` 가 `slides.json` 을 열게 만드는 문구가 새로 들어가지 않았나 (그 게이트의 존재 이유가 깨진다) |
| 6 | 스크립트를 안 만든 것이 맞나 — 「하는 김에」 집계기를 짓지 않았나 |

**공통:** 해요체·합니다체 혼용 · `git add -A` 흔적 · 남의 세션 파일이 커밋에 섞였는지.

---

## 이 계획이 틀렸을 시나리오

**가장 유력한 것:** Task 1에서 재고 ③ 보유가 **0/12** 로 나오는 경우. 그러면 「밀도가 빠졌다」가 아니라 **「우리 포맷엔 애초에 칸이 없다」**가 참이고, 게이트는 F3에만 걸려야 한다 — Task 1의 판정 규칙이 이미 그 분기를 갖고 있다.

**두 번째:** `T17` 를 전 편에 강제하면 **대조군이 안 생겨** `T4`·`T5` 처럼 `🚫판정불가` 로 굳는다. Task 4의 원장 줄이 「대조군은 재고 편이 맡는다」를 미리 적어 이걸 막는다 — **재고 편의 라벨링 결과를 Task 1이 남기는 게 그 대조군의 유일한 근거다.** Task 1을 건너뛰면 T17는 태어나자마자 판정불가다.
