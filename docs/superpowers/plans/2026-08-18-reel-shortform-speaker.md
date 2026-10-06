# 릴스 숏폼 재구조화 + 화자 축 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 릴스가 형식별 길이 상한(드라마 20초 / 정보 30초) 안에 들어오고, 정지 화면이 꼬리 5초 밖으로 새지 않게 하고, 편마다 화자를 아이 또는 부모로 고를 수 있게 한다.

**Architecture:** 층 셋이다. ① **계약**(`check-storyboard.py`)이 클립을 태우기 전에 대본에서 막고, ② **합성**(`compose-reel.sh`)이 슬로모·정지로 때우는 길을 잃고, ③ **실물 게이트**(`ship-check.sh`)가 다 만든 mp4 를 `ffprobe`·`freezedetect` 로 다시 잰다. 계약이 «예상»을 보고 실물 게이트가 «실제»를 보므로, 넉 달 동안 열려 있던 +10초 구멍이 양쪽에서 닫힌다.

**Tech Stack:** `python3` 표준 라이브러리만 · `ffmpeg`/`ffprobe` · 셸 실행 기반 테스트(`scripts/*.test.sh`, 테스트 프레임워크 없음) · 렌더는 headless Chrome + `brand/templates/reel-frame.html`

**Spec:** [`docs/superpowers/specs/2026-08-18-reel-shortform-speaker-design.md`](../specs/2026-08-18-reel-shortform-speaker-design.md)

**ADR:** [0032](../../decisions/_archive/0032-reel-runtime-budget-measured-on-mp4.md) 길이·정지 예산 · [0033](../../decisions/_archive/0033-reel-speaker-axis-one-voice-per-episode.md) 화자 축 · [0034](../../decisions/_archive/0034-reel-stimulus-four-devices.md) 자극 4종

---

## Global Constraints

- 🔴 **세션이 여럿이다. `git add -A` · `git add .` · `git commit -a` 금지** (`settings.json` deny). 고친 파일만 이름으로 add 한다
- 🔴 **다음 파일은 다른 세션 소관이다 — 절대 건드리지 마라** (ADR-0018 담당 분담 · [ADR-0029](../../decisions/_archive/0029-confirm-in-chat-telegram-executes.md)):
  `scripts/fit-to-voice.py`(untracked) · `.claude/skills/make-reel/SKILL.md`(M) · `scripts/gen-voice.sh` · `scripts/acting-direction.py` · `brand/acting-map.json` · `scripts/send-telegram.sh` · `scripts/confirm.sh` · `scripts/next-slot.py` · `scripts/publish-buffer.sh` · `scripts/daily-run.sh` · `scripts/setup-cron.sh` · `brand/templates/storyboard.html`
  → 이미 `SendMessage` 로 인계 통보했다(2026-08-18). 막히면 **고치지 말고 알린다**
- **계약 번호의 권위는 `check-storyboard.py` 파일이다.** 문서와 어긋나면 파일이 맞다 (기존 주석 규약)
- **새 규칙마다 테스트 2건**(통과 1 · 반려 1)을 `check-storyboard.test.sh` 에 넣는다. `K15` 가 게이트에 남아 있던 사고의 원인이 *"테스트가 0건"* 이었다
- **픽스처는 규격을 지키는 대본을 «한 군데만» 망가뜨린다.** 여러 군데를 망가뜨리면 어느 규칙이 잡았는지 모른다
- 해요체 하나로. 합니다체 금지 — 새로 쓰는 에러 메시지·문서 전부 (절대룰 1)
- `python3` 표준 라이브러리만. 새 의존성 금지
- **주석에 «왜»를 적는다.** 이 레포는 규칙보다 근거가 오래 산다 — 실측 수치와 ADR 번호를 같이 적는다
- 🔴 **지표만 고치는 수단 금지.** 정지 카드에 느린 줌을 걸어 `freezedetect` 를 속이는 것 따위 (ADR-0032 Alternatives · `K13`)

---

## 구간과 리뷰어

| 구간 | 태스크 | 검수하는 것 | 리뷰어 |
|---|---|---|---|
| **1. 계약** | T1–T4 | 새 규칙이 진짜로 반려하는가 · 기존 픽스처가 안 깨지는가 | `check-storyboard.test.sh` + `/code-review high` |
| **2. 합성** | T5–T6 | 슬로모·정지가 실제로 사라지는가 · 소리가 말을 안 덮는가 | 실측 재합성 + `freezedetect` |
| **3. 렌더·픽셀** | T7 | 강조가 밴드 안에 있는가 | `check-render.py --reel` + 👤 눈 |
| **4. 실물 게이트** | T8 | 끝에서 안 끝난 정지를 세는가 | 재고 4편으로 회귀 |
| **5. 문서** | T9 | 문서와 코드가 같은 말을 하는가 | 👤 주은님 |

---

## File Structure

| 파일 | 책임 | 신규/수정 | 레인 |
|---|---|---|---|
| `scripts/check-storyboard.py` | 대본 계약 `S38`~`S49` | 수정 | ✅ 내 것 |
| `scripts/check-storyboard.test.sh` | 위 규칙 검증 | 수정 | ✅ |
| `scripts/compose-reel.sh` | 슬로모·tpad 폐지 · 커버 오버레이 · 효과음 믹스 | 수정 | ✅ |
| `scripts/gen-sfx.py` | 효과음 3종을 ffmpeg 로 합성 | **신규** | ✅ |
| `scripts/gen-sfx.test.sh` | 효과음 생성 검증 | **신규** | ✅ |
| `brand/templates/reel-frame.html` | 자막 강조 낱말 렌더 | 수정 | ✅ |
| `brand/reel-frame.css` | `.cap em` 코랄 | 수정 | ✅ |
| `scripts/check-render.py` | 픽셀 `R11-11` | 수정 | ✅ |
| `scripts/ship-check.sh` | 실물 길이·정지 게이트 | 수정 | ✅ |
| `docs/REEL-GRAMMAR.md` · `REEL-SCRIPT.md` · `SCORECARD.md` · `LESSONS.md` | 규격 반영 | 수정 | ✅ |
| ~~`scripts/fit-to-voice.py`~~ | `STRETCH_MAX` 1.25 → 1.0 | — | ❌ **음성 레인** |
| ~~`brand/acting-map.json`~~ | `when.speaker` · `voices.parent` | — | ❌ **음성 레인** |
| ~~`scripts/gen-voice.sh`~~ · ~~`acting-direction.py`~~ | 화자별 보이스 | — | ❌ **음성 레인** |
| ~~`.claude/skills/make-reel/SKILL.md`~~ | Phase 갱신 | — | ❌ **다른 세션 미커밋** |

---

# 구간 1 — 계약

## Task 1: 길이·정지 예산 (`S38` · `S40` · `S47` · `S29` 개정)

**Files:**
- Modify: `scripts/check-storyboard.py` (상수 블록 ~99행 부근 · `check()` 안 규칙 추가 · `S29` 블록 712~730행)
- Modify: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: `storyboard.json` 의 `meta.format` · `meta.landing` · `meta.landSec` · `cuts[].sec` · `cuts[].clipFrom` · `cta.sec`
- Produces: 상수 `TOTAL_MAX` · `CUT_MAX_SEC` · `TAIL_STILL_MAX` · `CTA_SEC` · `LAND_STILL` · `COVER_STILL` · `JUMPCUT_GAP`.
  T3 이 `JUMPCUT_GAP` 을, T5 가 `CTA_SEC`·`LAND_STILL`·`COVER_STILL` 과 **같은 값**을 쓴다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-storyboard.test.sh` 에서 `echo "▶ 종료 코드"` 줄 **바로 위**에 넣는다:

```bash
echo "▶ 길이·정지 예산 (ADR-0032)"
t "컷이 3초를 넘으면 잡는다" \
  "$(run "$(mk b_cut  'cuts[0]["sec"]=3.4')")"                                    "S40 컷0"
t "컷이 클립 가용을 넘으면 잡는다" \
  "$(run "$(mk b_clip 'cuts[0]["sec"]=2.9; cuts[0]["clipFrom"]=3.0')")"           "S38 컷0"
t "CTA 초가 2.5 가 아니면 잡는다" \
  "$(run "$(mk b_cta  'cta["sec"]=5')")"                                          "S47 cta.sec"
t "예상 총 길이가 형식 상한을 넘으면 잡는다" \
  "$(run "$(mk b_tot  'cuts.extend([dict(cuts[-1], n=9+i, sec=2.9) for i in range(6)])')")" "S47 예상 총 길이"
t "열린 착지의 landSec 이 2.5 가 아니면 잡는다" \
  "$(run "$(mk b_land 'meta["landing"]="open"; meta["landQ"]="그럴 땐 뭐라 할까요?"; meta["landChoices"]=["기다린다","말해준다"]; meta.pop("takeaway",None); meta["landSec"]=3.5')")" \
  "S29 meta.landSec"
t "닫힌 착지에 landSec 이 있으면 잡는다" \
  "$(run "$(mk b_lr   'meta["landSec"]=2.5')")"                                   "S29 landing=resolved"
t "예산 안쪽 대본은 통과한다" "$(run "$(mk b_ok)")"                                "계약 통과"
```

⚠️ 픽스처의 기본 대본(`mk` 안 `d`)이 지금 `cta.sec` 을 안 갖고 `landSec: 2.8` 을 갖는다.
`mk` 의 `d` 를 **딱 두 군데** 고친다 — `"landSec": 2.8` → 삭제, `d["cta"]` 에 `"sec": 2.5` 추가.
그리고 기본 컷들의 `sec` 이 2·3·… 인데 **전부 2.5 이하**여야 새 규칙을 통과한다:
`for c in d["cuts"]: c["sec"] = 2.4` 를 `d` 정의 바로 뒤에 넣는다.

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `./scripts/check-storyboard.test.sh`
Expected: 새로 넣은 7건이 전부 `✗` (규칙이 아직 없어 「계약 통과」만 나온다)

- [ ] **Step 3: 상수를 넣는다**

`scripts/check-storyboard.py` 의 `CLIP_SEC = 5` 줄 **바로 아래**에 붙인다:

```python
# ── 🔴 길이·정지 예산 (ADR-0032) ─────────────────────────────────────────
# 실측 (freezedetect n=0.003 d=0.4 · 재고 4편): 정지가 48.8~67.4% 였다.
# 꼬리가 아니라 **컷 한가운데**서 얼어 있었고, 원인은 compose-reel.sh 가
# 「컷 > 클립」을 setpts(1.25배) + tpad(마지막 프레임 정지)로 때우는 것이었다.
# 음성판이 되면서 컷 길이를 자막 낭독 시간이 정하게 된 게 방아쇠다.
#
# 🔴 **K15(34~42초) 재론이 아니다.** 그건 「알고리즘은 길이가 아니라 리텐션을 본다」로
#    기각된 **도달 레버**고, 이건 사용자 시청 판정에서 나온 **상한**이다. 20/30초가 도달에
#    유리하다는 주장은 하지 않는다 — 그래서 EXTERNAL-FACTS 에도 안 들어갔다.
TOTAL_MAX = {"F1": 20.0, "F2": 20.0, "F3": 30.0}
# 컷 하나가 화면에 머무는 상한. 2초 고정은 ADR-0018 이 실측으로 기각했다
# (자막 폭 상한이 19 → 약 7 로 내려간다) — **재론 금지**.
CUT_MAX_SEC = 3.0
# 🔴 정지는 «비율»이 아니라 «초»로 잰다 (ADR-0032 ②). 비율 상한은 짧은 편에 불리하다 —
#    꼬리가 고정이라 총 길이가 줄면 비율이 올라간다. 깜깜한방은 정지를 14.5 → 5.0초로
#    줄여도 비율은 29.1% 라 20% 상한에 걸린다. 한 편만 통과시키는 자는 틀린 자다.
TAIL_STILL_MAX = 5.0
CTA_SEC = 2.5      # ADR-0032 ④ — ADR-0009 네 덩어리는 그대로. 초만 준다
LAND_STILL = 2.5   # 열린 착지 카드만. 닫힌 착지는 마지막 컷 자막으로 흡수한다(정지 0)
COVER_STILL = 0.0  # 커버는 정지가 아니라 **첫 클립 위 오버레이**다 (compose-reel.sh)
```

- [ ] **Step 4: 규칙을 넣는다**

`check()` 안, `# ── S32.` 블록 **바로 위**에 붙인다:

```python
    # ── S40. 컷 하나가 3초를 넘지 않는다 ── ADR-0032 ①
    for c in cuts:
        if float(c.get("sec") or 0) > CUT_MAX_SEC + 0.001:
            err.append(f"S40 컷{c.get('n')} 이 {c.get('sec')}초 — 상한 {CUT_MAX_SEC}초다. "
                       f"자막을 줄이거나(음성판 폭 {CAP_WIDTH_VOICED}) 컷을 쪼개라 (ADR-0032)")

    # ── S38. 컷이 «클립 가용 길이»를 넘지 않는다 ──
    # 🔴 전에는 넘으면 슬로모(1.25배) + 마지막 프레임 정지로 때웠다. ADR-0032 가 그 길을
    #    없앴으므로 이제 여기서 죽어야 한다. 고칠 곳은 자막(짧게)이나 클립(새로 굽기)이다.
    for c in cuts:
        cf = float(c.get("clipFrom") or 0)
        avail = round(CLIP_SEC - cf, 2)
        if float(c.get("sec") or 0) > avail + 0.001:
            err.append(f"S38 컷{c.get('n')}: {c.get('sec')}초인데 클립 가용은 {avail}초 "
                       f"(클립 {CLIP_SEC}초 − clipFrom {cf}). 슬로모·정지 보정은 폐지됐다 "
                       f"(ADR-0032 ③) — 자막을 줄이거나 클립을 새로 구워라")

    # ── S47. 예상 총 길이 ── 🔴 계약이 «실물»을 보게 되는 자리다.
    # 넉 달 동안 계약은 Σcuts[].sec 만 봤고 커버·착지·CTA 는 그 밖의 필드라
    # 계약 19.0초가 실물 29.0초였다. 실물은 ship-check.sh 가 ffprobe 로 다시 잰다.
    if float(cta.get("sec") or 0) != CTA_SEC:
        err.append(f"S47 cta.sec={cta.get('sec')} — {CTA_SEC}초 고정이다 (ADR-0032 ④). "
                   f"네 덩어리는 그대로 두고 초만 줄인 것이다")
    tail = (LAND_STILL if landing == "open" else 0.0) + float(cta.get("sec") or 0)
    if tail > TAIL_STILL_MAX + 0.001:
        err.append(f"S47 꼬리 정지가 {tail}초 — 상한 {TAIL_STILL_MAX}초다 (ADR-0032 ②)")
    total = round(COVER_STILL + sum(float(c.get("sec") or 0) for c in cuts) + tail, 2)
    cap = TOTAL_MAX.get(fmt)
    if cap and total > cap + 0.001:
        err.append(f"S47 예상 총 길이 {total}초 > {fmt} 상한 {cap}초 "
                   f"(컷 {round(total - tail, 2)} + 꼬리 {tail}). 자막을 줄이거나 컷을 빼라")
```

- [ ] **Step 5: `S29` 를 개정한다**

`S29` 블록(712~730행)을 통째로 아래로 갈아끼운다. 글자수 계산이 사라진다 —
착지 카드는 이제 **길이가 고정**이다:

```python
    # ── S29. 착지 카드 길이 ── 🔴 ADR-0032 가 «글자수 기반»을 «고정»으로 바꿨다.
    # 옛 규칙은 글자수 ÷ 12자/초 로 2.5~4.0초를 냈다. 그런데 정지 예산(꼬리 5초)이
    # 생기면서 착지에 쓸 수 있는 초가 CTA(2.5) 를 빼면 2.5초로 **하나뿐**이다.
    # 계산할 게 없어졌으므로 계산을 지운다.
    if landing == "open":
        got = meta.get("landSec")
        if got is None:
            err.append(f"S29 meta.landSec 누락 — 열린 착지는 {LAND_STILL}초 고정이다 (ADR-0032 ④)")
        elif abs(float(got) - LAND_STILL) > 0.05:
            err.append(f"S29 meta.landSec={got} — {LAND_STILL}초 고정이다. "
                       f"정지 예산이 꼬리 {TAIL_STILL_MAX}초뿐이고 CTA 가 {CTA_SEC}초를 쓴다")
    elif meta.get("landSec"):
        err.append(f"S29 landing=resolved 인데 meta.landSec={meta.get('landSec')} — "
                   f"닫힌 착지는 정지 카드가 없다. 착지 문구는 **마지막 컷 자막**으로 "
                   f"들어간다 (ADR-0032 ④ · 스펙 §3-3)")
```

- [ ] **Step 6: 테스트가 통과하는지 본다**

Run: `./scripts/check-storyboard.test.sh`
Expected: `✅ 전부 통과` — 새 7건 포함, **기존 건도 하나도 안 깨진다**

- [ ] **Step 7: 재고 4편에 돌려 무엇이 잡히는지 본다**

```bash
for d in output/drafts/2026-08-1*/; do [ -f "$d/storyboard.json" ] && { echo "== $d"; python3 scripts/check-storyboard.py "$d" 2>&1 | head -6; }; done
```

Expected: 4편 **전부 실패한다.** 이게 정상이다 — 옛 규격이라 새 예산을 못 지킨다.
스펙 §10대로 재고는 안 고친다. 출력에 `S38`·`S40`·`S47` 이 뜨는지만 확인한다.

- [ ] **Step 8: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "feat(reel): 계약이 실물 길이를 본다 — S38·S40·S47 + S29 고정 (ADR-0032)" -- scripts/check-storyboard.py scripts/check-storyboard.test.sh
```

---

## Task 2: F3 항목 2줄 융합 (`S39` · `S49` · `ITEM_LINES` · `rank` 중복)

**Files:**
- Modify: `scripts/check-storyboard.py` (`ITEM_LINES_MIN/MAX` 상수 · `S22` rank 검사 · `S24` 줄 수 검사)
- Modify: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: T1 의 `CUT_MAX_SEC`
- Produces: 상수 `CAUSAL_MARKERS`. 한 항목이 **2컷**이 되므로 `cuts[].rank` 가 **같은 값으로 두 번** 나온다 — T7 의 리스트 판 렌더가 이 전제를 쓴다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`check-storyboard.test.sh` 의 F3 절(`▶ F3` 로 시작하는 블록)이 있으면 그 끝에, 없으면
`▶ 종료 코드` 위에 넣는다. F3 픽스처를 따로 만든다:

```bash
echo "▶ F3 항목 2줄 융합 (ADR-0032 · 스펙 §4)"
# f3() — 항목 2개짜리 최소 F3 대본. 항목 하나가 2컷(상황+이유 / 아이의 말)이다.
f3() {
  local d="$TMP/$1/drafts/2026-08-16-$1"; mkdir -p "$d/scenes"; : > "$d/scenes/cta.png"
  MUT="${2:-}" python3 - "$d" <<'PY'
import json, os, sys
def cut(n, seg, vo, **kw):
    c = {"n": n, "kind": "scene", "seg": seg, "sec": 2.4, "motion": "고개를 돌린다.",
         "scene": "거실", "emotion": "좌절", "vo": [vo]}
    c.update(kw); return c
d = {"meta": {"title": "말 안 듣는 아이의 속마음", "format": "F3", "listKind": "list",
              "pillar": "P1 발달·이해", "theme": "가족", "casting": "밀리", "voiced": True,
              "speaker": "child", "landing": "open", "landSec": 2.5,
              "concept": "안 듣는 게 아니라 아직 안 되는 것",
              "insight": "알아도 몸이 안 따라와요", "landQ": "몇 번까지 참을까요?",
              "landChoices": ["기다린다", "단호해진다"],
              "ask": "안 듣는 걸까요, 못 알아듣는 걸까요?"},
     "cuts": [cut(0, "H", "말 안 듣는 게 아니에요", mirror=True),
              cut(1, "H", "이유가 두 가지 있어요"),
              cut(2, "P", "마지막이 제일 놀라워요", reveal=True),
              cut(3, "B", "둘 다 시키면 하나만 남아서", rank=1, label="앞엣것만 들렸어요"),
              cut(4, "B", "«양말만 신었는데»", rank=1, label="앞엣것만 들렸어요"),
              cut(5, "B", "어제랑 달라진 걸 몰라서", rank=2, label="어제랑 같은 줄 알았어요"),
              cut(6, "B", "«어제는 이랬잖아»", rank=2, label="어제랑 같은 줄 알았어요")],
     "cta": {"sec": 2.5, "variant": "R1", "img": "cta.png",
             "title": "이런 순간은 매일 와요",
             "promise": "어떻게 말할지 [[매일 밤 한 장]]씩 올려요.",
             "follow": "팔로우하고 받기",
             "soft": "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."}}
meta, cuts, cta = d["meta"], d["cuts"], d["cta"]
if os.environ.get("MUT"): exec(os.environ["MUT"])
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=2)
print(sys.argv[1])
PY
}

t "2줄 융합 F3 는 통과한다" "$(run "$(f3 f_ok)")"                                  "계약 통과"
t "①줄에 인과 표지가 없으면 잡는다" \
  "$(run "$(f3 f_why 'cuts[3]["vo"]=["둘 다 시키면 하나만 남아요"]')")"             "S39 컷3"
t "②줄에 인용이 없으면 잡는다" \
  "$(run "$(f3 f_q   'cuts[4]["vo"]=["양말만 신어요"]')")"                          "S24 컷4"
t "한 컷에 자막이 두 줄이면 잡는다" \
  "$(run "$(f3 f_two 'cuts[3]["vo"]=["둘 다 시켜서","«양말만 신었는데»"]')")"        "S24 컷3"
t "같은 rank 가 2컷이 아니면 잡는다" \
  "$(run "$(f3 f_pair 'cuts[4]["rank"]=2; cuts[4]["label"]="어제랑 같은 줄 알았어요"')")" "S22 항목"
t "열린 착지 F3 는 되짚는 컷을 요구하지 않는다" "$(run "$(f3 f_re)")"              "계약 통과"
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `./scripts/check-storyboard.test.sh 2>&1 | grep -A20 'F3 항목 2줄'`
Expected: `S39`·`S24 컷3`·`S22 항목` 건이 `✗`

- [ ] **Step 3: 상수를 고친다**

`ITEM_LINES_MIN, ITEM_LINES_MAX = 2, 3` 을 찾아 갈아끼운다:

```python
# 🔴 항목 컷의 자막 줄 수 = **1** (ADR-0032 · 스펙 §4-2). 한 항목이 2컷이고 줄마다 컷 하나다.
# 왜 1이 되나: 컷 상한 3.0초(S40)에 음성판 자막 폭 13(발화 ≈ 0.152×13+0.49+0.15 = 2.62초)이면
# 두 줄은 5.2초라 물리적으로 안 들어간다. 즉 이건 새 제약이 아니라 **S40 의 산술적 결과**다.
ITEM_LINES_MIN, ITEM_LINES_MAX = 1, 1
# 🔴 융합 줄이 «이유»를 흘리지 않게 기계가 본다 (S39). 3줄을 2줄로 줄인 이유가
# *"2줄로 했을 때 너무 이해가 안 돼서"* 였으므로, 이유가 사라지면 그 병이 그대로 돌아온다.
CAUSAL_MARKERS = ("아서", "어서", "라서", "니까", "때문에", "려고", "거든")
```

- [ ] **Step 4: `S39` 를 넣는다**

`S24` 블록 바로 뒤에 붙인다:

```python
    # ── S39. F3 항목 ①줄에 «인과 표지» ── 스펙 §4-1
    # 항목 하나가 [①상황+이유 융합] [②아이의 말] 두 컷이다. 같은 rank 를 가진 두 컷 중
    # **앞엣것**이 ①이다. 인과 표지가 없으면 그건 상황만 있고 이유가 빠진 것이다.
    if fmt == "F3":
        seen_rank = set()
        for c in cuts:
            r = c.get("rank")
            if not r or r in seen_rank:
                continue
            seen_rank.add(r)          # 같은 rank 의 첫 컷 = ① 줄
            line = cap_text((cap_lines(c) or [""])[0])
            if not any(m in line for m in CAUSAL_MARKERS):
                err.append(f"S39 컷{c.get('n')} 항목 {r} 의 첫 줄에 인과 표지가 없다: {line!r} — "
                           f"{'·'.join(CAUSAL_MARKERS)} 중 하나가 있어야 «이유»가 산다. "
                           f"상황만 남으면 3줄을 2줄로 줄인 뜻이 사라진다 (스펙 §4-1)")
```

- [ ] **Step 5: `S22` 의 rank 검사를 «항목당 2컷»으로 고친다**

`S22` 안에서 `ranks` 를 만들고 `1..N` 을 확인하는 대목을 찾아, **중복을 허용하되 짝이
맞는지**를 보게 바꾼다. 기존 「역순인가 / 1→N 인가」 검사는 **중복 제거한 순서**로 판정한다:

```python
        # 🔴 한 항목 = 2컷 (ADR-0032 · 스펙 §4-2). rank 가 같은 값으로 정확히 두 번 나온다.
        from collections import Counter
        cnt = Counter(c["rank"] for c in ranked)
        odd = sorted(r for r, k in cnt.items() if k != 2)
        if odd:
            err.append(f"S22 항목 {odd} 이 2컷이 아니다 — 한 항목은 [상황+이유] [아이의 말] "
                       f"두 컷이다 (스펙 §4-2). 컷 수: {dict(cnt)}")
        # 순서 판정은 «중복을 없앤 등장 순서»로 본다
        seq, seen = [], set()
        for c in ranked:
            if c["rank"] not in seen:
                seen.add(c["rank"]); seq.append(c["rank"])
        ranks = seq
```

⚠️ 그 아래 기존 `ranks` 를 쓰는 검사(항목 수 `LIST_MIN~LIST_MAX` · 역순/정순)는 **그대로 둔다** —
이제 `ranks` 가 중복 없는 순서라 옛 검사가 그대로 맞는다.

- [ ] **Step 6: `S49` 를 넣는다 (되짚는 컷 면제)**

`S39` 바로 뒤에 붙인다:

```python
    # ── S49. 되짚는 질문 컷 ── REEL-GRAMMAR §6 은 F3 에 «항목 뒤 되짚는 질문 컷»을 요구한다.
    # 🔴 열린 착지에서는 `meta.landQ` 가 그 일을 이미 한다 — 「몇 번까지 참아야 할까요?」가
    #    되짚는 질문이다. 30초 안에 둘 다 넣을 수 없고 둘은 사실상 중복이다 (스펙 §8-3).
    if fmt == "F3" and landing == "resolved":
        last_ranked = max((i for i, c in enumerate(cuts) if c.get("rank")), default=-1)
        if last_ranked >= 0 and not any(
                cap_text((cap_lines(c) or [""])[0]).rstrip().endswith("?")
                for c in cuts[last_ranked + 1:]):
            err.append("S49 되짚는 질문 컷이 없다 — 항목 뒤에 «?» 로 끝나는 컷이 하나 있어야 한다 "
                       "(REEL-GRAMMAR §6). 열린 착지였다면 landQ 가 겸하지만 "
                       "이 편은 landing=resolved 다 (스펙 §8-3)")
```

- [ ] **Step 7: 테스트가 통과하는지 본다**

Run: `./scripts/check-storyboard.test.sh`
Expected: `✅ 전부 통과`

- [ ] **Step 8: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "feat(reel): F3 항목을 2줄로 융합 — S39 인과 표지 · 항목당 2컷 · S49" -- scripts/check-storyboard.py scripts/check-storyboard.test.sh
```

---

## Task 3: 자극 계약 (`S41` 훅 강도 · `S42` 점프컷 · `S43` 강조 상한)

**Files:**
- Modify: `scripts/check-storyboard.py`
- Modify: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: T1 의 `JUMPCUT_GAP` — **T1 Step 3 에서 안 넣었으므로 여기서 넣는다**
- Produces: 상수 `EMPH_RE`(`==강조==` 정규식) · `EMPH_PER_CUT` · `EMPH_PER_EP`. T7 의 렌더가 같은 정규식을 쓴다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

```bash
echo "▶ 자극 4종 (ADR-0034)"
t "훅에 ?·숫자·부정어가 하나도 없으면 잡는다" \
  "$(run "$(mk s_hook 'cuts[0]["vo"]=["그림자가 먼저 도착해 있어"]')")"             "S41 훅"
t "훅이 물음표로 끝나면 통과한다" \
  "$(run "$(mk s_q    'cuts[0]["vo"]=["그림자가 왜 먼저 와 있어?"]')")"             "계약 통과"
t "같은 클립 인접 컷이 이어지면 잡는다" \
  "$(run "$(mk s_jump 'cuts[1]["clip"]=0; cuts[0]["clip"]=0; cuts[0]["clipFrom"]=0; cuts[1]["clipFrom"]=2.4')")" \
  "S42 컷1"
t "같은 클립 인접 컷이 0.5초 이상 건너뛰면 통과한다" \
  "$(run "$(mk s_ok   'cuts[1]["clip"]=0; cuts[0]["clip"]=0; cuts[0]["clipFrom"]=0; cuts[1]["clipFrom"]=2.0')")" \
  "계약 통과"
t "한 컷에 강조가 둘이면 잡는다" \
  "$(run "$(mk s_e2   'cuts[2]["vo"]=["==엄마==는 ==없다==고 했어"]')")"            "S43 컷2"
t "편에 강조가 넷이면 잡는다" \
  "$(run "$(mk s_e4   '[c.__setitem__(\"vo\", [\"==진짜==로 그랬어\"]) for c in cuts[:4]]')")" "S43 편에"
```

⚠️ `mk` 픽스처의 컷에는 `clip` 필드가 없다. **새 필드다** — 같은 클립을 여러 컷이 나눠 쓸 때
어느 클립인지 가리킨다. 없으면 `n`(컷 번호)이 클립 번호다(지금 동작 그대로).

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `./scripts/check-storyboard.test.sh 2>&1 | grep -A12 '자극 4종'`
Expected: `S41`·`S42`·`S43` 건이 `✗`

- [ ] **Step 3: 상수를 넣는다**

T1 에서 넣은 예산 블록 **바로 아래**에 붙인다:

```python
# ── 자극 4종 (ADR-0034) ────────────────────────────────────────────────
# 🔴 같은 클립에서 나온 인접 두 컷은 구간이 «이어지면» 안 된다. 0~2.5 / 2.5~5.0 을
#    연달아 붙이면 화면상 컷이 아니라 **그냥 연속 재생**이다 — 「클립을 쪼갠다」가
#    아무 일도 안 하게 된다. 건너뛰어야(점프컷) 눈에 컷으로 보인다.
JUMPCUT_GAP = 0.5
# 자막 강조 — T11(자막 1종) **부분 개방**. 바뀌는 것은 «색 하나»뿐이고
# 크기·굵기·폰트·위치·박스는 전부 고정이다. 상한 없는 개방은 개방이 아니라 폐기다.
EMPH_RE = re.compile(r"==([^=]+)==")
EMPH_PER_CUT, EMPH_PER_EP = 1, 3
# 훅 강도 — 평서 라벨만 막는 약한 게이트다. 「강한 문장인가」는 기계가 못 본다.
HOOK_NEG = ("안", "못", "아니")
```

- [ ] **Step 4: 규칙을 넣는다**

`S38` 블록 바로 뒤에 붙인다:

```python
    # ── S41. 훅 강도 ── ADR-0034 ②
    hooks = [c for c in cuts if c.get("seg") == "H"]
    if hooks:
        joined = " ".join(cap_text(x) for c in hooks for x in cap_lines(c))
        if not (joined.rstrip().endswith("?") or "?" in joined
                or any(ch.isdigit() for ch in joined)
                or any(w in joined for w in HOOK_NEG)
                or any(w in joined for w in ("하나", "둘", "셋", "넷", "다섯"))):
            err.append(f"S41 훅에 ?·숫자·부정어가 하나도 없다: {joined!r} — "
                       f"셋 중 하나는 있어야 한다 (ADR-0034 ②). 평서 라벨은 훅이 아니다")

    # ── S42. 같은 클립 인접 컷은 점프컷 ── ADR-0034 ①
    for a, b in zip(cuts, cuts[1:]):
        ca, cb = a.get("clip", a.get("n")), b.get("clip", b.get("n"))
        if ca != cb:
            continue
        end_a = float(a.get("clipFrom") or 0) + float(a.get("sec") or 0)
        start_b = float(b.get("clipFrom") or 0)
        if start_b - end_a < JUMPCUT_GAP - 0.001:
            err.append(f"S42 컷{b.get('n')} 이 컷{a.get('n')} 과 같은 클립인데 구간이 이어진다 "
                       f"({end_a:.2f}초 → {start_b:.2f}초). {JUMPCUT_GAP}초 이상 건너뛰어야 "
                       f"화면에 컷으로 보인다 — 이어 붙이면 그냥 연속 재생이다 (ADR-0034 ①)")

    # ── S43. 자막 강조 상한 ── ADR-0034 ④
    total_emph = 0
    for c in cuts:
        k = sum(len(EMPH_RE.findall(str(x))) for x in cap_lines(c))
        total_emph += k
        if k > EMPH_PER_CUT:
            err.append(f"S43 컷{c.get('n')} 에 강조가 {k}개 — 컷당 {EMPH_PER_CUT}개다 "
                       f"(ADR-0034 ④ · T11 부분 개방)")
    if total_emph > EMPH_PER_EP:
        err.append(f"S43 편에 강조가 {total_emph}개 — 편당 {EMPH_PER_EP}개다. "
                   f"상한 없는 개방은 개방이 아니라 T11 폐기다")
```

- [ ] **Step 5: 자막 폭 계산에서 마크업을 뺀다**

`cap_text(line)` 이 이미 마크업을 벗기는지 확인한다:

```bash
sed -n '/^def cap_text/,/^def /p' scripts/check-storyboard.py
```

`==` 를 안 벗기면 `cap_text` 안에서 `EMPH_RE.sub(r"\1", s)` 로 벗긴다. 🔴 **안 벗기면
폭 상한 13이 조용히 깎인다** — `==엄마==` 는 4자인데 8자로 세어진다.

- [ ] **Step 6: `S9`(마크업 금지)에서 `==` 만 예외로 연다**

`CAP_MARKUP = ("//", "==", "[[")` 를 찾아 `("//", "[[")` 로 줄인다. 주석을 붙인다:

```python
# 🔴 `==강조==` 는 2026-08-18 에 열렸다 (ADR-0034 ④ · T11 부분 개방).
#    `//`(줄바꿈)와 `[[개념]]`(코랄 덩어리)은 여전히 자막에서 금지다 — 그 둘은 CTA 것이다.
CAP_MARKUP = ("//", "[[")
```

- [ ] **Step 7: 테스트가 통과하는지 본다**

Run: `./scripts/check-storyboard.test.sh`
Expected: `✅ 전부 통과`

- [ ] **Step 8: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "feat(reel): 자극 계약 — S41 훅 강도 · S42 점프컷 · S43 강조 상한 (ADR-0034)" -- scripts/check-storyboard.py scripts/check-storyboard.test.sh
```

---

## Task 4: 화자 축 계약 (`S44` · `S45` · `S46` · `S48`)

**Files:**
- Modify: `scripts/check-storyboard.py`
- Modify: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: 없음
- Produces: `meta.speaker` 필드 규격. 음성 레인이 `acting-map.json` `when.speaker` 로 이 값을 읽는다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

```bash
echo "▶ 화자 축 (ADR-0033)"
t "speaker 가 없으면 잡는다" "$(run "$(mk k_no  'meta.pop(\"speaker\",None)')")"    "S44 meta.speaker"
t "speaker 가 both 면 잡는다" "$(run "$(mk k_bo 'meta[\"speaker\"]=\"both\"')")"    "S44 meta.speaker"
t "부모 편에서 아이가 자막으로 말하면 잡는다" \
  "$(run "$(mk k_sym 'meta[\"speaker\"]=\"parent\"; cuts[2][\"vo\"]=[\"«나 안 했어» 하고 울어\"]')")" \
  "S45"
t "child 편은 통과한다" "$(run "$(mk k_ok)")"                                       "계약 통과"
```

⚠️ `mk` 픽스처의 `d["meta"]` 에 `"speaker": "child"` 를 추가한다 (T1 Step 1 에서 이미
`cta.sec`·`landSec` 을 손댔으므로 같은 자리다).

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `./scripts/check-storyboard.test.sh 2>&1 | grep -A8 '화자 축'`
Expected: 첫 3건이 `✗`

- [ ] **Step 3: 상수를 넣는다**

```python
# ── 화자 축 (ADR-0033) ─────────────────────────────────────────────────
# 🔴 **한 편 안에서는 화자가 하나다.** 목소리는 «편과 편 사이»에서 갈린다.
#    2026-08-18 에 나레이터 분리를 3시간 만에 뒤집은 이유가 «한 편 안에서 갈리는 것»이었다
#    (사용자: «화자가 왔다갔다 하니까 주제가 이해가 안 돼»). 그래서 「둘 다」는 없다.
SPEAKERS = ("child", "parent")
SPEAKER_WINDOW = 3     # 편성 아이 2 : 부모 1 — 창이 3보다 좁으면 판정이 안 선다
```

- [ ] **Step 4: 규칙을 넣는다**

`S41` 블록 바로 뒤에 붙인다:

```python
    # ── S44. 화자 ── ADR-0033
    speaker = str(meta.get("speaker") or "").strip()
    if speaker not in SPEAKERS:
        err.append(f"S44 meta.speaker={speaker!r} — {SPEAKERS} 중 하나다 (ADR-0033). "
                   f"«둘 다»는 없다: 한 편 안에서 화자가 갈리면 «누구 얘기인지»를 "
                   f"매번 다시 잡아야 하고, 자막 1종(T11)으로는 화면에서 못 가른다")

    # ── S45. 대칭 화자 규칙 ── REEL-GRAMMAR §5 를 speaker 로 갈라 적용한다.
    # child 편은 어른이 자막으로 말하지 않고, parent 편은 **아이가** 자막으로 말하지 않는다.
    # 기계가 보는 것은 «인용부호 안에 상대의 말이 들어 있나» 하나뿐이다 — 약한 게이트다.
    if speaker == "parent":
        for c in cuts:
            for x in cap_lines(c):
                s = cap_text(x)
                if "«" in s and "»" in s:
                    err.append(f"S45 컷{c.get('n')} 자막에 인용이 있다: {s!r} — "
                               f"parent 편에서 인용은 «아이의 말»이 되고, 그러면 한 편에 "
                               f"화자가 둘이 된다 (ADR-0033 ④). 부모가 본 것으로 다시 써라")
                    break

    # ── S46. 화자 로테이션 ── 아이 2 : 부모 1 (ADR-0033 ⑦)
    # 🔴 이력은 data/log.jsonl 이 아니라 **재고 폴더**에서 읽는다 — 게시 0편이라 로그가 비었다.
    #    형식 로테이션(S12)이 같은 사정으로 같은 방식을 쓴다.
    hist = []
    parent_dir = os.path.dirname(os.path.abspath(folder))
    for name in sorted(os.listdir(parent_dir), reverse=True):
        p = os.path.join(parent_dir, name, "storyboard.json")
        if os.path.abspath(os.path.join(parent_dir, name)) == os.path.abspath(folder):
            continue
        if os.path.exists(p):
            try:
                sp = (json.load(open(p, encoding="utf-8")).get("meta") or {}).get("speaker")
            except (ValueError, OSError):
                continue
            if sp:
                hist.append(sp)
        if len(hist) >= SPEAKER_WINDOW - 1:
            break
    window = ([speaker] + hist)[:SPEAKER_WINDOW]
    if len(window) == SPEAKER_WINDOW and window.count("parent") != 1:
        err.append(f"S46 최근 {SPEAKER_WINDOW}편의 화자가 {window} — parent 가 정확히 1편이어야 "
                   f"한다 (아이 2 : 부모 1 · ADR-0033 ⑦). 로테이션이 없으면 한쪽으로 쏠려 "
                   f"대조군이 안 생긴다 — 카드뉴스에서 실제로 그랬다")

    # ── S48. 닫힌 착지를 «잘라 붙이지» 마라 ── 스펙 §3-3
    if landing == "resolved" and take and cuts:
        last = cap_text((cap_lines(cuts[-1]) or [""])[-1])
        if last and last == str(take).strip():
            err.append(f"S48 마지막 컷 자막이 meta.takeaway 와 글자가 같다: {last!r} — "
                       f"takeaway 는 40자까지 받고 자막은 폭 {CAP_WIDTH_VOICED} 다. "
                       f"착지 한 줄은 **다시 써야** 한다 (스펙 §3-3)")
```

⚠️ `folder` 는 `check(folder)` 의 인자다. `json` 은 이미 import 돼 있다.

- [ ] **Step 5: 통과 요약에 화자를 넣는다**

`check()` 의 `return err, {...}` 에서 `"format": fmt` 뒤에 `"speaker": speaker,` 를 넣고,
`main()` 의 통과 출력에 `· 화자 {info['speaker']}` 를 붙인다.

- [ ] **Step 6: 테스트가 통과하는지 본다**

Run: `./scripts/check-storyboard.test.sh`
Expected: `✅ 전부 통과`

⚠️ `S46` 이 픽스처마다 자기 `drafts/` 를 파는 관례(`mk` 주석) 덕에 이력이 비어 통과한다.
만약 여러 픽스처가 한 디렉터리에 있으면 여기서 터진다 — 그때는 `mk`·`f3` 의 폴더 분리를 확인한다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "feat(reel): 화자 축 계약 — S44~S46 · S48 (ADR-0033)" -- scripts/check-storyboard.py scripts/check-storyboard.test.sh
```

---

# 구간 2 — 합성

## Task 5: 슬로모·tpad 폐지 + 커버 오버레이 + CTA 2.5초

**Files:**
- Modify: `scripts/compose-reel.sh` (상수 `SLOW_MAX` · 컷 필터 그래프 · `COVER` 블록 · `_land()`)
- Modify: `scripts/render-reel-frames.sh` (커버 프레임을 오버레이로 굽는다)

**Interfaces:**
- Consumes: T1 의 `CTA_SEC`·`LAND_STILL`·`COVER_STILL` 과 **같은 값**
- Produces: `frames/f-cover.png` 가 **투명 배경 오버레이**가 된다(불투명 카드가 아니다). T8 의 정지 게이트가 이 변경의 결과를 잰다

- [ ] **Step 1: 지금 상태를 실측해 기준선을 남긴다**

```bash
f=output/drafts/2026-08-18-깜깜한방/reel.mp4
TOT=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f")
ffmpeg -hide_banner -nostdin -i "$f" -vf "freezedetect=n=0.003:d=0.4" -map 0:v -f null - 2>&1 \
 | grep -oE "freeze_(start|duration): [0-9.]+" \
 | awk -v tot="$TOT" '/start/{st=$2;o=1} /duration/{s+=$2;o=0} END{if(o)s+=tot-st; printf "기준선: 총 %.2f · 정지 %.2f (%.1f%%)\n",tot,s,s/tot*100}'
```

Expected: `기준선: 총 29.00 · 정지 14.50 (50.0%)`

- [ ] **Step 2: 슬로모·tpad 를 없앤다**

`compose-reel.sh` 의 `SLOW_MAX = 1.25` 줄과 그 아래 필터 블록을 갈아끼운다:

```python
# 🔴 슬로모·tpad 폐지 (ADR-0032 ③). 전에는 컷이 클립보다 길면 1.25배까지 늘리고
# 나머지를 마지막 프레임 정지로 때웠다. 그 결과가 정지 48.8~67.4% 였다(실측).
# 이제 **늘리지 않는다** — 넘치면 계약(S38)이 대본에서 먼저 죽인다.
# 여기까지 온 대본이 넘친다면 그건 계약을 우회한 것이므로 **합성이 죽는 게 맞다.**
CLIP_SEC = 5.04
```

컷 블록의 필터 조립부:

```python
    avail = round((cd_ or CLIP_SEC) - cf, 2)
    if sec > avail + 0.05:
        errs.append(f"컷{n}: {sec}초인데 클립 가용은 {avail}초 — 슬로모·정지 보정은 "
                    f"폐지됐다(ADR-0032). 자막을 줄이거나 클립을 새로 구워라")
    vf = [f"scale={W}:{H}:force_original_aspect_ratio=increase", f"crop={W}:{H}", "setsar=1"]
    fg = [f"[0:v]" + ",".join(vf) + "[v0]"]
```

🔴 `setpts` 와 `tpad` 를 **둘 다** 지운다. 지운 뒤 `grep -n "tpad\|setpts" scripts/compose-reel.sh`
가 **아무것도 안 나와야** 한다.

- [ ] **Step 3: 커버를 «앞에 붙이는 정지»에서 «첫 컷 위 오버레이»로 바꾼다**

`COVER = float(meta.get("coverSec") or 0)` 블록과 `names` 조립부를 갈아끼운다:

```python
# 🔴 커버는 더 이상 «영상 앞의 정지»가 아니다 (ADR-0032 ④).
# 제목은 이미 `.ttl` 띠로 전 컷 100% 구간에 있어서 정지 커버는 제목을 두 번 말했고,
# 그 정지가 하필 **훅 맨 앞**이라 「0.5초에 화면이 바뀐다」가 원천적으로 불가능했다.
# 이제 첫 컷 클립 **위에** COVER_HOLD 초 동안 얹는다 — 화면은 움직이고 제목은 크게 뜬다.
COVER_HOLD = 1.0
```

첫 컷(`n == cuts[0]["n"]`)의 오버레이 목록 맨 앞에 `f-cover.png` 를 넣는다.
자막 오버레이를 넣는 루프 **직전**에 붙인다:

```python
    if n == cuts[0]["n"] and os.path.exists(f"{D}/frames/f-cover.png"):
        ins += ["-i", f"{D}/frames/f-cover.png"]
        fg.append(f"[{label}][{idx}:v]overlay=0:0:enable='between(t,0,{COVER_HOLD})'[v{idx}]")
        label = f"v{idx}"; idx += 1
```

그리고 `names` 에서 `seg-cover.mp4` 를 뺀다. 음성 시작 오프셋 `t0 = COVER` 를 `t0 = 0.0` 으로
바꾼다 — 🔴 **이걸 안 바꾸면 모든 대사가 1.5초씩 늦게 나온다.**

- [ ] **Step 4: 착지·CTA 초를 계약과 맞춘다**

`_land()` 를 갈아끼운다:

```python
def _land():
    # 🔴 열린 착지만 정지 카드를 남긴다 (ADR-0032 ④). 닫힌 착지는 마지막 컷 자막으로
    # 흡수되므로 카드가 없다. 길이는 계산하지 않고 **고정**이다 — 꼬리 예산이 5초뿐이고
    # CTA 가 2.5초를 쓰므로 착지에 남는 건 2.5초 하나다. 계약 S29 와 같은 값이어야 한다.
    if str(meta.get("landing") or "resolved") != "open":
        return 0.0
    return float(meta.get("landSec") or 2.5)
```

- [ ] **Step 5: 재고 한 편으로 재합성해 정지를 다시 잰다**

```bash
cp -r output/drafts/2026-08-18-깜깜한방 /tmp/lt-recompose-$$ && \
python3 - /tmp/lt-recompose-$$/storyboard.json <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p,encoding='utf-8'))
d["meta"].pop("coverSec",None); d["meta"]["landSec"]=2.5; d["cta"]["sec"]=2.5
for c in d["cuts"]: c["sec"]=min(c["sec"],2.9); c["voSec"]=[c["sec"]]
json.dump(d,open(p,"w",encoding='utf-8'),ensure_ascii=False,indent=2)
PY
./scripts/render-reel-frames.sh /tmp/lt-recompose-$$ && ./scripts/compose-reel.sh /tmp/lt-recompose-$$
```

- [ ] **Step 6: 정지가 실제로 줄었는지 본다**

Step 1 의 명령을 `/tmp/lt-recompose-$$/reel.mp4` 로 다시 돌린다.
Expected: 총 **약 22초 이하** · 정지 **5.0초 근처**(착지 2.5 + CTA 2.5) · **컷 안 정지 0**

🔴 정지가 5초보다 크면 어딘가 아직 tpad 가 살아 있거나 컷이 클립보다 길다.
`freeze_start` 값을 보고 어느 구간인지 짚는다 — 5초 미만 지점에 정지가 있으면 컷 안이다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/compose-reel.sh scripts/render-reel-frames.sh
git commit -m "feat(reel): 슬로모·tpad 폐지 · 커버를 첫 컷 오버레이로 · 꼬리 5초 (ADR-0032)" -- scripts/compose-reel.sh scripts/render-reel-frames.sh
```

---

## Task 6: 효과음 (`gen-sfx.py` 신설 + 합성 배선)

**Files:**
- Create: `scripts/gen-sfx.py`
- Create: `scripts/gen-sfx.test.sh`
- Modify: `scripts/compose-reel.sh` (오디오 믹스에 효과음 트랙 추가)

**Interfaces:**
- Consumes: 컷 경계 시각 목록(합성이 이미 계산한다)
- Produces: `brand/sfx/tick.wav` · `soft.wav` · `pop.wav` — 16-bit 48kHz 모노, 0.12~0.25초.
  `compose-reel.sh` 가 컷 전환 시각에 `adelay` 로 깐다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/gen-sfx.test.sh`:

```bash
#!/usr/bin/env bash
# gen-sfx.py 검증 — 효과음이 «실제로 소리가 나는 파일»인지 본다.
# 🔴 파일이 생겼는지만 보면 무음 wav 도 통과한다 (렌더 게이트에서 겪은 실패 형태와 같다).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

python3 scripts/gen-sfx.py --out "$TMP" >/dev/null 2>&1
for n in tick soft pop; do
  t "$n.wav 이 생긴다" "$([ -f "$TMP/$n.wav" ] && echo yes)" "yes"
  D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TMP/$n.wav" 2>/dev/null)
  t "$n 길이가 0.05~0.40초" "$(python3 -c "print('ok' if 0.05<=float('${D:-0}')<=0.40 else '$D')")" "ok"
  # 🔴 무음이 아닌지 — 평균 볼륨이 -60dB 보다 커야 한다
  V=$(ffmpeg -hide_banner -nostdin -i "$TMP/$n.wav" -af volumedetect -f null - 2>&1 \
      | grep -oE 'mean_volume: -?[0-9.]+' | grep -oE '\-?[0-9.]+$')
  t "$n 이 무음이 아니다" "$(python3 -c "print('ok' if float('${V:--99}') > -60 else '${V}')")" "ok"
done
[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `chmod +x scripts/gen-sfx.test.sh && ./scripts/gen-sfx.test.sh`
Expected: `gen-sfx.py` 가 없어 전부 `✗`

- [ ] **Step 3: `gen-sfx.py` 를 만든다**

```python
#!/usr/bin/env python3
"""효과음 3종을 ffmpeg 로 **합성한다** — 받아오지 않는다 (ADR-0034 ③).

🔴 왜 합성인가: 외부 음원이 전부 막혀 있다 (EXTERNAL-FACTS 2026-08-18) —
   Pixabay API 에 음악 엔드포인트가 없고(`/api/audio/` 403), CDN 직접 받기도 403,
   YouTube 오디오 보관함은 로그인이 필요하다. CC BY 곡은 **캡션에 크레딧**이 들어가
   절대룰 3(CTA 최대 2개)과 캡션 첫 두 줄을 깎는다.
   합성하면 이 문제를 우회하는 게 아니라 **아예 안 만난다**: 저작권 0 · 표기 0 · 수급 0.

무엇을 만드나 — 컷 전환에 얹을 짧은 타격음 3종:
  tick  마른 클릭.  일반 컷 전환
  soft  둥근 저역.  훅·약속 등 «열리는» 자리
  pop   위로 튀는.  폭로(reveal)·순위 컷

사용법:
  gen-sfx.py                 # brand/sfx/ 에 굽는다 (있으면 건너뛴다)
  gen-sfx.py --out <폴더>    # 다른 곳에
  gen-sfx.py --force         # 있어도 다시 굽는다
"""
import argparse
import os
import subprocess
import sys

SR = 48000

# (이름, ffmpeg lavfi 소스, 길이, 뒤에 붙일 필터)
# 🔴 전부 **감쇠 포락선**(afade out)을 건다. 안 걸면 끝이 «뚝» 끊겨 클릭 노이즈가 된다.
SFX = {
    "tick": (f"sine=frequency=1800:duration=0.06:sample_rate={SR}", 0.10,
             "afade=t=out:st=0.01:d=0.05,volume=0.5"),
    "soft": (f"sine=frequency=320:duration=0.22:sample_rate={SR}", 0.25,
             "afade=t=out:st=0.02:d=0.20,volume=0.45"),
    "pop":  (f"sine=frequency=900:duration=0.10:sample_rate={SR}", 0.14,
             "asetrate=%d,aresample=%d,afade=t=out:st=0.02:d=0.08,volume=0.55" % (SR * 2, SR)),
}


def bake(name, out_dir, force=False):
    src, dur, filt = SFX[name]
    path = os.path.join(out_dir, f"{name}.wav")
    if os.path.exists(path) and not force:
        return path, False
    cmd = ["ffmpeg", "-nostdin", "-y", "-f", "lavfi", "-i", src,
           "-af", filt, "-t", str(dur), "-ac", "1", "-ar", str(SR),
           "-c:a", "pcm_s16le", path]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(path):
        sys.exit(f"❌ {name} 합성 실패:\n{r.stderr[-600:]}")
    return path, True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=None)
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = a.out or os.path.join(root, "brand", "sfx")
    os.makedirs(out_dir, exist_ok=True)
    for name in SFX:
        path, made = bake(name, out_dir, a.force)
        print(f"  {'✓ 구웠어요' if made else '· 있어요'} {path}")
    print(f"✅ 효과음 {len(SFX)}종 — {out_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: 테스트가 통과하는지 본다**

Run: `chmod +x scripts/gen-sfx.py && ./scripts/gen-sfx.test.sh`
Expected: `✅ 전부 통과`

🔴 `pop` 의 `asetrate` 는 피치를 올리면서 **길이를 반으로 줄인다.** 길이 테스트가 실패하면
`duration` 을 0.20 으로 올려 보정한다.

- [ ] **Step 5: 합성에 배선한다**

`compose-reel.sh` 의 오디오 믹스에서 대사(`voices`)를 쌓는 부분 근처에 효과음 트랙을 더한다.
🔴 **BGM 더킹(`sidechaincompress`)의 사이드체인에 효과음도 같이 넣는다** — 안 넣으면 음악은
눌리는데 효과음이 말을 덮는다 (ADR-0020 이 음원을 우리가 굽기로 한 이유가 *"대사가 잘 안
들려서"* 였다. 같은 병을 효과음으로 만들면 안 된다).

컷 시작 시각마다 `tick` 을, `seg` 가 `H`·`P` 인 컷에는 `soft`, `reveal`·`rank` 가 있는 컷에는
`pop` 을 고른다:

```python
def sfx_for(c):
    if c.get("reveal") or c.get("rank"):
        return "pop"
    if c.get("seg") in ("H", "P"):
        return "soft"
    return "tick"
```

- [ ] **Step 6: 소리가 말을 안 덮는지 실측한다**

Task 5 Step 5 의 재합성을 다시 돌린 뒤:

```bash
ffmpeg -hide_banner -nostdin -i /tmp/lt-recompose-$$/reel.mp4 -af volumedetect -f null - 2>&1 | grep -E "mean_volume|max_volume"
```

Expected: `max_volume` 이 **0dB 미만**(클리핑 없음). 그리고 👤 **귀로 한 번 듣는다** —
효과음이 대사 위로 튀면 `volume` 값을 0.05씩 내린다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/gen-sfx.py scripts/gen-sfx.test.sh scripts/compose-reel.sh brand/sfx
git commit -m "feat(reel): 효과음 3종을 ffmpeg 로 합성해 컷 전환에 깐다 (ADR-0034 ③)" -- scripts/gen-sfx.py scripts/gen-sfx.test.sh scripts/compose-reel.sh brand/sfx
```

---

# 구간 3 — 렌더·픽셀

## Task 7: 자막 강조 낱말 (`R11-11`)

**Files:**
- Modify: `brand/templates/reel-frame.html` (자막 `esc()` → 강조 변환)
- Modify: `brand/reel-frame.css` (`.cap em`)
- Modify: `scripts/check-render.py` (`R11-11`)

**Interfaces:**
- Consumes: T3 의 `EMPH_RE` 와 **같은 문법**(`==낱말==`)
- Produces: 자막 밴드 안에 코랄 픽셀. `R11-11` 이 그 픽셀이 밴드 밖으로 안 나갔는지 본다

- [ ] **Step 1: 템플릿에 강조 변환을 넣는다**

`reel-frame.html` 의 자막 조립부(86행 부근 `<div class="cap">${esc(t)}</div>`)를 바꾼다:

```js
      /* 🔴 자막에서 `==강조==` **하나만** 연다 (ADR-0034 ④ · T11 부분 개방).
         `//`(줄바꿈)·`[[개념]]` 은 여전히 금지 — 그 둘은 CTA 문법이다.
         바뀌는 것은 **색 하나**뿐이고 크기·굵기·폰트·위치·박스는 그대로다.
         esc() 를 **먼저** 걸고 그 결과에서 `==` 를 찾는다 — 순서를 바꾸면 주입이 열린다. */
      const cap = esc(t).replace(/==([^=]+)==/g, '<em>$1</em>');
      frames.push(`<div class="frame s">${ttl}${listPanel(c.rank || 0, isLast)}` +
           `${t?`<div class="cap">${cap}</div>`:""}</div>`);
```

- [ ] **Step 2: CSS 를 넣는다**

`reel-frame.css` 의 `.cap{...}` 블록 **바로 아래**에 붙인다:

```css
/* 🔴 강조는 «색 하나»다 (ADR-0034 ④). 크기·굵기·기울기를 바꾸면 자막 높이가 흔들려
   픽셀 게이트(밴드 위치·높이)가 지키는 값이 깨진다 — 그게 T11 이 지키는 바로 그 값이다.
   font-style 을 normal 로 되돌리는 이유: <em> 의 기본 이탤릭이 Jua 에서 가짜 기울임이 된다. */
.cap em{color:var(--accent);font-style:normal;font-weight:inherit;font-size:inherit}
```

⚠️ `--accent` 가 `reel-frame.css` 스코프에 있는지 확인한다. 없으면 `brand/tokens.css` 의
값을 그대로 적는다: `color:hsl(12 80% 62%)`.

- [ ] **Step 3: 렌더해서 눈으로 본다**

```bash
cp -r output/drafts/2026-08-18-깜깜한방 /tmp/lt-emph-$$ && \
python3 - /tmp/lt-emph-$$/storyboard.json <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p,encoding='utf-8'))
d["cuts"][2]["vo"]=["엄마는 ==없다==고 했어"]
json.dump(d,open(p,"w",encoding='utf-8'),ensure_ascii=False,indent=2)
PY
./scripts/render-reel-frames.sh /tmp/lt-emph-$$
open /tmp/lt-emph-$$/frames/f-2-0.png
```

Expected: 「없다」만 코랄이고 나머지는 흰색. 상자 높이·위치가 다른 프레임과 **같다.**

- [ ] **Step 4: `R11-11` 을 넣는다**

`check-render.py` 의 `--reel` 절에서 자막 밴드를 보는 기존 규칙(`R11-*`) 옆에 붙인다.
밴드 y 범위는 기존 상수를 재사용한다 (직접 새 숫자를 만들지 마라 — 두 곳이 갈리면 썩는다):

```python
    # ── R11-11. 강조 낱말이 자막 밴드 «안»에 있나 ── ADR-0034 ④
    # 🔴 기존 픽셀 게이트는 「알파가 밴드 밖으로 나가나」만 봐서 **색 변화는 안 걸린다.**
    #    강조가 밴드 밖에 찍히면(줄바꿈으로 밀려서) 자막이 두 줄이 됐다는 뜻이다.
    CORAL = (236, 112, 81)          # --accent hsl(12 80% 62%)
    TOL = 40
    coral_ys = [y for y in range(H)
                for x in range(0, W, 4)
                if all(abs(px[x, y][i] - CORAL[i]) < TOL for i in range(3))]
    if coral_ys:
        lo, hi = min(coral_ys), max(coral_ys)
        if lo < CAP_BAND_TOP or hi > CAP_BAND_BOTTOM:
            fail(f"R11-11 강조 픽셀이 자막 밴드 밖이다 (y {lo}~{hi} · 밴드 "
                 f"{CAP_BAND_TOP}~{CAP_BAND_BOTTOM}) — 자막이 두 줄이 됐거나 넘쳤다")
```

⚠️ `CAP_BAND_TOP`/`CAP_BAND_BOTTOM`/`H`/`W`/`px`/`fail` 의 **실제 이름**을 파일에서 확인해
맞춘다. 없으면 기존 `R11-*` 이 쓰는 이름을 그대로 쓴다.

- [ ] **Step 5: 픽셀 게이트를 돌린다**

Run: `python3 scripts/check-render.py --reel /tmp/lt-emph-$$`
Expected: 통과. 그리고 일부러 깨뜨려 본다 — 자막을 폭 13 넘게 늘려 두 줄로 만든 뒤
`R11-11` 이 뜨는지 본다.

- [ ] **Step 6: 커밋**

```bash
git add brand/templates/reel-frame.html brand/reel-frame.css scripts/check-render.py
git commit -m "feat(reel): 자막 강조 낱말 1개 + 픽셀 R11-11 (ADR-0034 ④ · T11 부분 개방)" -- brand/templates/reel-frame.html brand/reel-frame.css scripts/check-render.py
```

---

# 구간 4 — 실물 게이트

## Task 8: `ship-check.sh` 길이·정지 게이트

**Files:**
- Modify: `scripts/ship-check.sh` (새 단계를 ④ 픽셀 **앞**에 넣는다)

**Interfaces:**
- Consumes: `reel.mp4` · `storyboard.json` 의 `meta.format`
- Produces: 종료 코드에 반영. 이 단계가 이 계획 전체의 **마지막 방어선**이다

- [ ] **Step 1: 게이트를 넣는다**

`step "④ 픽셀"` **바로 위**에 붙인다:

```bash
step "③-2 실물 길이·정지 (ADR-0032)"
# 🔴 대본 합계로 재면 안 된다 — 계약이 보는 Σcuts[].sec 가 실물보다 10초 짧았다.
#    여기서는 **다 만든 mp4** 를 ffprobe·freezedetect 로 다시 잰다.
python3 - "$DIR" <<'PY' || FAIL=1
import json, re, subprocess, sys
D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
fmt = (d.get("meta") or {}).get("format") or "F1"
TOTAL_MAX = {"F1": 20.0, "F2": 20.0, "F3": 30.0}
TAIL_STILL_MAX = 5.0
mp4 = f"{D}/reel.mp4"

tot = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
      "-of", "csv=p=0", mp4], capture_output=True, text=True).stdout.strip() or 0)

out = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-i", mp4,
      "-vf", "freezedetect=n=0.003:d=0.4", "-map", "0:v", "-f", "null", "-"],
      capture_output=True, text=True).stderr

# 🔴 **끝에서 안 끝난 정지 구간을 반드시 더한다.** freezedetect 는 스트림 끝에서 종료되지
#    않은 구간의 freeze_duration 을 안 찍는데, 그게 하필 **CTA 전체**다. 이 처리를 빼면
#    게이트가 CTA 를 통째로 못 본다 — 실제로 첫 계산이 4편 모두 5초씩 과소 집계였다.
spans, open_start = [], None
for m in re.finditer(r"freeze_(start|duration|end): ([0-9.]+)", out):
    kind, val = m.group(1), float(m.group(2))
    if kind == "start":
        open_start = val
    elif kind == "duration":
        spans.append((open_start, val)); open_start = None
if open_start is not None:
    spans.append((open_start, max(0.0, tot - open_start)))

still = round(sum(s for _, s in spans), 2)
tail_cut = tot - TAIL_STILL_MAX
in_cut = round(sum(s for st, s in spans if st is not None and st < tail_cut - 0.05), 2)
tail = round(still - in_cut, 2)

bad = []
cap = TOTAL_MAX.get(fmt)
if cap and tot > cap + 0.05:
    bad.append(f"총 길이 {tot:.2f}초 > {fmt} 상한 {cap}초")
if tail > TAIL_STILL_MAX + 0.05:
    bad.append(f"꼬리 정지 {tail:.2f}초 > {TAIL_STILL_MAX}초")
if in_cut > 0.05:
    where = ", ".join(f"{st:.1f}s({s:.1f}초)" for st, s in spans if st < tail_cut - 0.05)
    bad.append(f"컷 안 정지 {in_cut:.2f}초 (0이어야 한다) — {where}")

if bad:
    print("   ❌ 길이·정지 예산 초과:")
    for b in bad:
        print("      -", b)
    print("      → 자막을 줄이거나(폭 13) 컷을 쪼개세요. 슬로모·정지 보정은 폐지됐습니다")
    raise SystemExit(1)
print(f"   ✓ 총 {tot:.2f}초 / {cap}초 · 정지 {still:.2f}초 (꼬리 {tail:.2f} · 컷 안 {in_cut:.2f})")
PY
```

- [ ] **Step 2: 재고 4편으로 회귀를 본다**

```bash
for d in output/drafts/2026-08-1*/; do [ -f "$d/reel.mp4" ] && { echo "== $d"; ./scripts/ship-check.sh "$d" 2>&1 | grep -A6 "③-2"; }; done
```

Expected: 4편 **전부 실패**하고, 실패 문구가 §1 실측표(50.0% · 60.9% · 67.4% · 48.8%)와
같은 방향을 가리킨다. 특히 **컷 안 정지가 0이 아니라고** 나와야 한다 — 그게 이 계획의 진단이다.

- [ ] **Step 3: Task 5 재합성본으로 통과를 확인한다**

Run: `./scripts/ship-check.sh /tmp/lt-recompose-$$ 2>&1 | grep -A4 "③-2"`
Expected: `✓ 총 …초 · 정지 5.0초 근처 (꼬리 5.0 · 컷 안 0.00)`

🔴 컷 안 정지가 0이 아니면 Task 5 가 덜 된 것이다. `tpad` 가 남았는지 다시 본다.

- [ ] **Step 4: 커밋**

```bash
git add scripts/ship-check.sh
git commit -m "feat(reel): 실물 mp4 로 길이·정지를 판정한다 — 끝 미종료 정지 구간 보정 포함" -- scripts/ship-check.sh
```

---

# 구간 5 — 문서

## Task 9: 문서에 규격을 반영한다

**Files:**
- Modify: `docs/REEL-GRAMMAR.md` (§2 훅 · §5 자막 · §6 형식 · 새 절 §8 길이·정지)
- Modify: `docs/REEL-SCRIPT.md` (필드 사전: `speaker` · `clip` · `==강조==` · 폐기표)
- Modify: `docs/SCORECARD.md` (`T14`·`T15`·`T16`)
- Modify: `docs/LESSONS.md` (§2 제작 함정에 freezedetect 함정)

**Interfaces:**
- Consumes: T1~T8 이 실제로 넣은 규칙 번호와 상수값
- Produces: 없음 (문서가 종점이다)

- [ ] **Step 1: `REEL-SCRIPT.md` 필드 사전을 갱신한다**

`§1 스키마` 의 `meta` 에 두 줄, `cuts[]` 에 한 줄을 넣는다:

```jsonc
    "speaker": "child",   // 🆕 child | parent — 한 편 안에서는 하나 (ADR-0033)
    "landSec": 2.5,       // 열린 착지만. 2.5초 고정 (ADR-0032)
```
```jsonc
      "clip": 0,          // 🆕 어느 클립을 쓰나. 없으면 n 이 클립 번호다.
                          //    같은 clip 을 쓰는 인접 컷은 clipFrom 이 0.5초 이상 벌어져야 한다(S42)
```

`§2 폐기된 필드` 표에 한 줄 더한다:

| 필드 | 언제 죽었나 | 무엇이 갈음했나 |
|---|---|---|
| `coverSec` | 2026-08-18 | 커버는 정지가 아니라 **첫 컷 위 오버레이 1.0초**다 (ADR-0032 ④) |

- [ ] **Step 2: `REEL-GRAMMAR.md` 에 §8 을 신설한다**

문서 맨 끝(§7 첫 댓글 뒤)에 붙인다. 🔴 **기존 절을 지우지 않는다** — `P7`(왜 그렇게
판단했는지가 기록이다). 대신 §2 H 규칙과 §5 자막 규격에 **한 줄씩 포인터**를 단다:

```markdown
## §8 길이와 정지 (2026-08-18 · ADR-0032)

| | 드라마 F1·F2 | 정보 F3 |
|---|---|---|
| 총 길이 | 20.0초 | 30.0초 |
| 컷 하나 | 3.0초 | 3.0초 |
| 꼬리 정지 | ≤ 5.0초 | ≤ 5.0초 |
| 컷 안 정지 | **0** | **0** |

실측이 이 절을 만들었다 — `freezedetect` 로 재니 재고 4편이 **48.8~67.4% 가 정지**였다.
꼬리가 아니라 컷 한가운데서 얼어 있었고, 원인은 합성이 「컷 > 클립」을 슬로모 + tpad 로
때우는 것이었다. **그 보정을 폐지했다.**

🔴 정지는 «비율»이 아니라 «초»로 잰다. 비율은 짧은 편에 불리하다 —
깜깜한방은 정지를 14.5 → 5.0초로 줄여도 비율은 29.1% 다.

🔴 **`K15` 재론이 아니다.** 그건 도달 레버였고 이건 시청 상한이다 —
20/30초가 도달에 유리하다는 주장은 하지 않는다.

**배선:** 계약 `S38`·`S40`·`S47` · 실물 `ship-check.sh` ③-2 · 판정 `SCORECARD` `T14`·`T15`
```

- [ ] **Step 3: `SCORECARD.md` 에 셋을 등재한다**

층 2 표에 붙인다:

| ID | 목표 | 성공 기준 | 지금 |
|---|---|---|---|
| `T14` | 길이 상한(20/30초)이 완주율을 지키나 | 완주율이 옛 규격 4편보다 높다 · 형식당 3편 | 도달 N — 대기 |
| `T15` | 정지 5초 예산이 체감을 고치나 | 👤 판정 「빠르다」 · 각 형식 1편 | **다음 편 즉시** |
| `T16` | `parent` 편이 `child` 만큼 공유되나 | 공유/도달이 `child` 평균의 0.8배 이상 · `parent` 3편 | 도달 N — 대기 |

🔴 **`EXTERNAL-FACTS.md` 에는 아무것도 넣지 않는다.** 20/30초·정지 5초·컷 3초는 전부
우리가 정한 값이고 외부 근거가 없다.

- [ ] **Step 4: `LESSONS.md` §2 에 함정을 남긴다**

`### 영상 합성 (ffmpeg)` 절에 두 줄 더한다:

```markdown
| 🔴 **`freezedetect` 가 «끝에서 안 끝난» 정지를 안 센다** | 스트림 끝에서 종료되지 않은
구간의 `freeze_duration` 을 안 찍는데, 그게 하필 **CTA 전체**였다. 순진하게 더하면 4편 모두
**5초씩 과소 집계**된다(2026-08-18 실제로 한 번 틀렸다) | 마지막 `freeze_start` 가 열려 있으면
`총 길이 − freeze_start` 를 더한다. `ship-check.sh` ③-2 가 그렇게 한다 |
| 🔴 **모자란 시간을 정지로 때우면 아무도 모른다** | 컷이 클립보다 길면 `setpts`+`tpad` 로
조용히 채웠다. 렌더도 계약도 통과했고 **넉 달 동안 못 봤다** — 정지가 48.8~67.4% 였다 |
보정을 없애고 **하드 실패**로 바꿨다(ADR-0032). 「나중에 확인한다」는 주석은 안 본다 |
```

- [ ] **Step 5: 문서와 코드가 같은 말을 하는지 기계로 본다**

```bash
for k in "S38" "S39" "S40" "S41" "S42" "S43" "S44" "S45" "S46" "S47" "S48" "S49"; do
  c=$(grep -c "$k" scripts/check-storyboard.py); d=$(grep -rc "$k" docs/ 2>/dev/null | awk -F: '{s+=$2} END{print s}')
  printf "  %-4s 코드 %s · 문서 %s\n" "$k" "$c" "${d:-0}"
done
```

Expected: 모든 규칙이 코드 ≥1 · 문서 ≥1. 🔴 **문서 0 이면 그 규칙은 6개월 뒤에 이유 없이
서 있게 된다.**

- [ ] **Step 6: 커밋**

```bash
git add docs/REEL-GRAMMAR.md docs/REEL-SCRIPT.md docs/SCORECARD.md docs/LESSONS.md
git commit -m "docs(reel): 길이·정지 예산 · 화자 축 · 자극 4종을 규격 문서에 반영" -- docs/REEL-GRAMMAR.md docs/REEL-SCRIPT.md docs/SCORECARD.md docs/LESSONS.md
```

---

## 마지막 확인 (전 태스크 뒤)

- [ ] `./scripts/check-storyboard.test.sh` · `./scripts/gen-sfx.test.sh` 가 둘 다 `✅`
- [ ] `grep -n "tpad\|setpts" scripts/compose-reel.sh` 가 **빈 출력**
- [ ] `git status --short` 에 내가 안 만진 파일만 남아 있다 (다른 세션 것)
- [ ] 🔴 **음성 레인 인계 4건이 아직 안 됐다는 것을 사용자에게 알린다** —
      `fit-to-voice.py` `STRETCH_MAX` · `acting-map.json` `when.speaker`·`voices.parent` ·
      `gen-voice.sh` 화자별 보이스 · `acting-direction.py` 매칭.
      이게 안 되면 **`parent` 편을 실제로 만들 수 없다**(계약은 통과하지만 목소리가 아이다)
