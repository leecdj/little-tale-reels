# 클립 길이를 대사에서 정한다 — 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 컷마다 필요한 초를 대사에서 먼저 정하고, Kling 을 그 초로만 굽고, 합성이 그 초를 그대로 쓴다.

**Architecture:** 계획 파일 `clips/.clip-plan.json` 하나가 «컷마다 몇 초를 굽나»의 단일 진실이다. `plan-clips.py` 가 음성 실측(또는 대본 예측)에서 그 계획을 만들고, `gen-clips.sh` 는 `--duration` 을 거기서 읽으며, 게이트(S38·ship-check)는 상수 5.04 대신 계획을 본다. 합성은 계획을 안 읽고 «자막 줄마다 클립 꼬리를 되감던» 계산식만 «클립을 앞에서 뒤로 한 번 지나가는» 식으로 바꾼다.

**Tech Stack:** Python 3 (표준 라이브러리만) · bash · ffmpeg/ffprobe · Higgsfield CLI(`/opt/homebrew/bin/higgsfield`) · 실행 기반 `*.test.sh` (테스트 프레임워크 없음)

**Spec:** [`docs/superpowers/specs/2026-08-28-clip-duration-from-dialogue-design.md`](../specs/2026-08-28-clip-duration-from-dialogue-design.md)

## Global Constraints

- **작업 위치는 워크트리다**: `~/dev/little-tale-marketing/.claude/worktrees/clip-duration-from-dialogue`. 🔴 모든 편집 경로에 이 루트를 붙인다 — 안 붙이면 본 레포에 쓴다.
- **`git add -A` · `git add .` · `git commit -a` 금지** (CLAUDE.md §1 · settings.json deny). 내가 만든 파일만 이름으로 `add` 한다.
- **전수 검사에 `git ls-files` 를 루프로 쓰지 않는다** — `scripts/_repo_files.py` 를 쓴다. 이 레포는 편 폴더가 전부 한글이다.
- **한글 경로에는 절대경로를 쓴다.** `cd <한글경로>` 금지.
- 공유 자원을 잡는 스크립트는 **`$$` 로 가르고 `trap` 으로 치운다** (CLAUDE.md §5).
- **새 중간 산출물은 `check-harness.py` 의 `CONTRACTS` 표에 적는다** (CLAUDE.md §9). 안 적으면 그 검사가 보고한다.
- 상수 값 (스펙 §4-2 · 전부 그대로 쓴다):
  - `CLIP_MIN = 3` · `CLIP_MAX = 15` (Kling 이 받는 정수초 범위 · 실측)
  - `STAGE_MAX = 6.0` (연출 상한 · 음성판. 자막만 나가는 편의 `4.5` 는 안 건드린다)
  - `PLAN_CUTOFF = date(2026, 8, 28)` (이 날짜 이후 편만 계획을 강제한다)
  - `CREDITS_PER_SEC_EST = 1.75` · `CREDITS_PER_SEC_ACTUAL = 1.5`
  - `GAP = 0.12` · `GAP_MIN = 0.04` · `GAP_MAX = 0.18` · `MIN_SLOT = 0.9` — 🔴 **`fit-to-voice.py` 에서 import 한다. 어디에도 다시 적지 않는다.**
- 하이픈 있는 스크립트를 import 할 때는 `importlib.util.spec_from_file_location` 을 쓴다 (`check-cast.py:87` 이 선례다).
- 커밋 메시지는 한국어 · 마지막 줄에 `Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>`.

## 🔴 스펙에서 바뀐 것 하나 (구현 중 발견 — 실행자는 이쪽을 따른다)

스펙 §6 G6 은 `compose-reel-v2.sh` 를 계획의 **읽는 쪽**으로 적었다. **아니다 —
합성은 계획을 안 읽는다.** 창(window)에 필요한 값은 전부 `storyboard.json` 과 클립 파일에서
나온다(`base = max(0, L실측 − need)` · `off_i = Σ_{j<i} slot_j`). 읽는 쪽을 줄이면 낡을 자리가
준다. 계획을 읽는 쪽은 **넷**이다: `gen-clips.sh` · `check-storyboard.py` · `ship-check.sh` ·
`stills-to-clips.sh`.

대신 합성에서 **다른 결함 하나를 같이 닫는다**(Task 6): 합성은 줄 길이를 `dur(mp3) + 0.12`
(상수)로 재는데 `fit-to-voice.py` 는 `.gaps.json` 의 **줄별 실측 쉼**(0.04~0.18)과
`MIN_SLOT` 을 쓴다. 두 계산이 갈리면 컷 길이가 최대 0.24초 어긋나고, 사다리가 딱 맞게
구운 클립에서 그만큼이 **잘린다**. 그래서 **한 함수(`slot_seconds`)로 모으고 둘 다 부른다.**

---

## File Structure

| 파일 | 책임 |
|---|---|
| `scripts/speech-rate.py` (신설) | «자막 폭 → 낭독 초» 회귀표의 **유일한** 원장. 조회(`rate`/`base`/`predict`) + 재측정(`--measure`) |
| `scripts/plan-clips.py` (신설) | `storyboard.json`(+음성) → `clips/.clip-plan.json`. 사다리·줄 오프셋·견적·낭비 회계·신선도 해시 |
| `scripts/fit-to-voice.py` | 줄 자리 계산의 **원본 함수**(`slot_seconds`)를 여기 둔다. 나머지는 그대로 |
| `scripts/gen-clips.sh` | 계획의 `dur` 로 굽는다. 계획 없으면 거부 |
| `scripts/compose-reel-v2.sh` | 창 계산식 교체 + `slot_seconds` 재사용 |
| `scripts/check-storyboard.py` | S38 가용길이 출처 · S40 연출 상한 · `SPEECH_CAL` → `speech-rate.py` |
| `scripts/ship-check.sh` | 구운 클립 ↔ 계획 대조 |
| `scripts/stills-to-clips.sh` | 편 단위 `CLIP_SEC` → 컷별 계획값 |
| `scripts/check-harness.py` | `CONTRACTS` 한 줄 |

---

## Task 1: 🔴 Kling 이 5 아닌 초를 실제로 주는지 확인한다 (스파이크 · 먼저)

**여기서 실패하면 설계가 바뀐다.** 견적 API 가 값을 부른다고 생성이 된다는 보장은 없다.

**Files:**
- Create: `docs/superpowers/plans/_probe-kling-duration.md` (결과 기록 · 커밋한다)

**Interfaces:**
- Produces: 이 스파이크의 결론(«정수초가 실물로 나온다» / «안 나온다»)을 Task 4 의 `CLIP_MIN`/`CLIP_MAX` 가 전제한다.

- [ ] **Step 1: 잔액을 적어 둔다 (실청구를 재기 위해)**

```bash
/opt/homebrew/bin/higgsfield account status
```

값을 메모한다. 이게 «견적 × 0.857» 가설을 검증하는 기준선이다.

- [ ] **Step 2: 기존 그림으로 3초 클립을 하나 굽는다 (새 그림 비용 0)**

🔴 그림은 gitignore 라 워크트리엔 없다 — **본 체크아웃의 절대경로**를 쓴다.

```bash
S=~/dev/little-tale-marketing/output/drafts/2026-08-18-깜깜한방/scenes
/opt/homebrew/bin/higgsfield generate create kling3_0 \
  --prompt "The camera is locked off: no pan, no zoom, no dolly. The very first frame is the blocking for the whole shot. The child's mouth opens and closes as if speaking, in small natural shapes. She may blink once; nothing else changes. Do not add text, captions, subtitles, logos or watermarks anywhere." \
  --start-image "$S/cut1-a.png" --end-image "$S/cut1.png" \
  --aspect-ratio 9:16 --duration 3 --mode pro --sound off \
  --wait --wait-timeout 20m --wait-interval 5s --json > /tmp/lt-probe-$$.json
```

- [ ] **Step 3: 내려받아 길이를 잰다**

```bash
URL=$(python3 scripts/_hf-result-url.py < /tmp/lt-probe-$$.json)
curl -fsSL -o /tmp/lt-probe-$$.mp4 "$URL"
ffprobe -v error -show_entries format=duration -of csv=p=0 /tmp/lt-probe-$$.mp4
ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x /tmp/lt-probe-$$.mp4
```

기대: 길이 **3.0~3.1초** · 치수 **1076x1924**.
🔴 5.04 가 나오면 **`--duration` 이 무시된 것**이다 → Step 5 의 «실패» 갈래로 간다.

- [ ] **Step 4: 실청구 크레딧을 잰다**

```bash
/opt/homebrew/bin/higgsfield account status
```

Step 1 값에서 뺀다. 기대: **4.5크레딧** (견적 5.25 × 0.857). 다르면 그 값이 진실이다.

- [ ] **Step 5: 결과를 기록한다**

`docs/superpowers/plans/_probe-kling-duration.md` 에 적는다. 표 형식:

```markdown
# 탐침 — Kling duration 이 실물로 나오는가 (2026-08-28)

| 무엇 | 기대 | 실측 |
|---|---|---|
| 요청 duration | 3 | 3 |
| 산출 길이 | 3.0~3.1초 | (여기) |
| 치수 | 1076x1924 | (여기) |
| 견적 | 5.25cr | 5.25cr |
| 실청구 | 4.5cr | (여기) |

**결론:** (통과 / 실패)
```

**실패했다면 여기서 멈추고 사람에게 보고한다.** 대안은 스펙 §9 에 있다
(사다리를 «5초 고정 + 긴 컷 10초» 2단으로 축소하고 나머지 설계는 그대로 산다).
계획의 나머지 태스크는 그 축소를 반영해 다시 써야 한다.

- [ ] **Step 6: 커밋**

```bash
git add docs/superpowers/plans/_probe-kling-duration.md
git commit -m "$(printf '탐침 — Kling duration 3초가 실물로 나오는지 확인\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 2: `scripts/speech-rate.py` — 발화 회귀표를 한 곳으로

**Files:**
- Create: `scripts/speech-rate.py`
- Create: `scripts/speech-rate.test.sh`

**Interfaces:**
- Produces:
  - `cap_width(text) -> float` — 한글 1.0 · 공백 0.35 · 그 외 0.55 · `==강조==` 표시는 뺀다
  - `base(speed: float) -> tuple[float, float]` — (기울기 A, 상수항 B). 표에 없으면 stderr 경고 + 가장 가까운 속도에서 기울기만 환산
  - `rate(voice: str|None, speed: float) -> tuple[float, float, str]` — (A, B, 출처). 출처는 `"exact"` · `"voice-approx"` · `"speed-pooled"` 중 하나
  - `predict(text: str, voice: str|None, speed: float) -> float` — `A * cap_width(text) + B`
- Consumes: 없음 (표준 라이브러리만)

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/speech-rate.test.sh`:

```bash
#!/usr/bin/env bash
# speech-rate.py 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 여기서 못 박는 것 다섯:
#   ① 폭 계산이 `==강조==` 표시를 뺀다 (안 빼면 상한이 조용히 깎인다)
#   ② 지금 쓰는 속도(1.25)에 **실측이 있다** — 경고 없이 답한다
#   ③ 안 잰 속도는 **경고를 찍고** 어림한다 (조용히 어림하지 않는다)
#   ④ 보이스별 조회가 같은 보이스 안에서 먼저 떨어진다
#   ⑤ `--measure` 가 «0건 통과» 를 못 한다
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

P="python3 scripts/speech-rate.py"

# ① 폭 — «==엄마==» 는 2.0 이지 6.0 이 아니다
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(round(m.cap_width('==엄마=='),2), round(m.cap_width('가 A'),2))")
t "폭: 강조 표시를 뺀다" "$O" '^2\.0 '
t "폭: 한글1 공백0.35 라틴0.55" "$O" ' 1\.9$'

# ② 1.25 는 실측이 있다 — stderr 가 비어야 한다
E=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.base(1.25))" 2>&1 >/dev/null)
t "1.25 는 경고 없이 답한다" "${E:-EMPTY}" '^EMPTY$'

# ③ 안 잰 속도는 경고를 찍는다
E=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.base(1.77)" 2>&1 >/dev/null)
t "안 잰 속도는 경고를 찍는다" "$E" '실측이 없다'

# ④ 보이스별 — Zephyr 1.40 은 Zephyr 안에서 어림한다 (다른 보이스로 안 샌다)
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.rate('Zephyr', 1.40)[2], m.rate('Kore', 1.25)[2])" 2>/dev/null)
t "보이스 안에서 어림한다" "$O" '^voice-approx exact$'

# ⑤ --measure 가 0건을 통과시키지 않는다
O=$($P --measure 2>&1 || true)
t "--measure 가 표를 낸다" "$O" 'BY_SPEED'
N=$(printf '%s\n' "$O" | grep -cE '^\s+[0-9.]+: \(')
t "--measure 가 5행 이상" "$N" '^([5-9]|[0-9]{2,})$'

[ "$FAIL" = 0 ] && echo "✅ speech-rate 통과" || { echo "❌ 실패"; exit 1; }
```

- [ ] **Step 2: 돌려서 실패를 확인한다**

```bash
./scripts/speech-rate.test.sh
```

기대: FAIL — `scripts/speech-rate.py` 가 없다.

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/speech-rate.py`:

```python
#!/usr/bin/env python3
"""발화 회귀표 — «자막 폭 → 낭독 초»의 **유일한** 원장.

🔴 왜 생겼나 (2026-08-28 실측). `check-storyboard.py` 의 `SPEECH_CAL` 은 {1.3, 1.6} 만
   갖고 있는데 `VOICE_SPEED = 1.25` 였다 — 같은 파일이 「**비율 환산은 틀렸다**」고
   실측으로 적어 놓고, 정작 그 방법으로 돌고 있었다(경고를 찍으면서).
   그리고 `plan-clips.py` 가 대본 단계 예측을 하려면 같은 표가 필요했다. 표를 둘로
   만들면 CLAUDE.md §5(중복 구현)라 여기 모은다.

🔴 **표는 재측정이 0원이다** — `voice/.lines.json` 원장(`ONETAKE|보이스|속도|…|본문`)과
   실제 mp3 가 이미 레포에 있다. `--measure` 가 그걸로 표를 다시 뽑는다.
   **자동으로 덮어쓰지 않는다** — 값은 결정이라 사람이 옮겨 적는다.

사용법:
    python3 scripts/speech-rate.py --measure     # 원장에서 표를 다시 뽑아 출력
    python3 scripts/speech-rate.py --table       # 지금 표를 출력
"""
import argparse
import collections
import glob
import json
import os
import re
import subprocess
import sys

# 🔴 `check-storyboard.py` 의 CAP_W_SPACE·CAP_W_LATIN·EMPH_RE 와 **같은 값이어야 한다.**
#    거기가 자막 폭 상한을 이 폭으로 재고, 여기가 그 폭을 초로 바꾼다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
EMPH_RE = re.compile(r"==([^=]+)==")


def cap_width(text):
    """자막의 «한글 한 자» 단위 폭. `==강조==` 표시는 빼고 잰다 (ADR-0034 ④)."""
    text = EMPH_RE.sub(r"\1", str(text or ""))
    w = 0.0
    for ch in text:
        if ch.isspace():
            w += CAP_W_SPACE
        elif "가" <= ch <= "힣" or "ㄱ" <= ch <= "ㆎ":
            w += 1.0
        else:
            w += CAP_W_LATIN
    return w


# ── 표 ────────────────────────────────────────────────────────────────────────
# 🔴 **키는 «실효속도»다** — `SPEED(기준) × 역할 배수(acting-map speeds) × cuts[].rate`.
#    `voice/.lines.json` 이 그 값을 그대로 적어 두므로 원장과 표의 키가 같다.
# 🔴 1.3 · 1.6 은 `check-storyboard.py` 의 옛 `SPEECH_CAL` 을 **그대로 옮긴 것**이고
#    덮어쓰지 않았다 (먼저 심은 쪽을 살린다 · CLAUDE.md §5).
#    ⚠️ 2026-08-28 재측정은 1.6 을 (0.1219, -0.1372) 로 준다 — 옛 값 (0.0799, 0.2550) 과
#    갈린다. 표본이 다르다(옛 44줄 = 여러 보이스 · 새 13줄 = Kore 만). **여기서 고르지
#    않는다** — 1.6 을 실제로 쓰게 되는 날 `--measure` 로 다시 재고 그때 결정한다.
BY_SPEED = {                    # 실효속도: (기울기 A, 상수항 B)
    1.2:   (0.0931,  0.5578),   # 2026-08-28 · n=37 · 평균오차 0.266초
    1.242: (0.1277,  0.1590),   # 2026-08-28 · n=10 · 평균오차 0.206초
    1.25:  (0.0882,  0.3120),   # 2026-08-28 · n=48 · 평균오차 0.137초 ← 지금 쓰는 기준속도
    1.288: (0.1815, -0.2494),   # 2026-08-28 · n=14 · 평균오차 0.132초
    1.3:   (0.1097,  0.2914),   # 2026-08-23 · n=46 · 옛 SPEECH_CAL 그대로
    1.35:  (0.1026,  0.2074),   # 2026-08-28 · n=22 · 평균오차 0.179초
    1.6:   (0.0799,  0.2550),   # 2026-08-25 · n=44 · 옛 SPEECH_CAL 그대로 (위 ⚠️ 참고)
    1.92:  (0.0981, -0.0467),   # 2026-08-28 · n=8  · 평균오차 0.171초
}

BY_VOICE_SPEED = {              # (보이스, 실효속도): (A, B)
    ("Algieba", 1.25):      (0.0755,  0.4435),   # n=19 · 평균오차 0.131초
    ("Kore", 1.2):          (0.1021,  0.2030),   # n=10 · 평균오차 0.058초
    ("Kore", 1.25):         (0.0892,  0.3025),   # n=29 · 평균오차 0.140초
    ("Kore", 1.6):          (0.1219, -0.1372),   # n=13 · 평균오차 0.155초
    ("Vindemiatrix", 1.242): (0.1277, 0.1590),   # n=10 · 평균오차 0.206초
    ("Vindemiatrix", 1.35): (0.1026,  0.2074),   # n=22 · 평균오차 0.179초
    ("Vindemiatrix", 1.92): (0.0981, -0.0467),   # n=8  · 평균오차 0.171초
    ("Zephyr", 1.2):        (0.0883,  0.7039),   # n=27 · 평균오차 0.266초
    ("Zephyr", 1.288):      (0.1815, -0.2494),   # n=14 · 평균오차 0.132초
}
MIN_SAMPLES = 8                 # 이보다 적으면 표에 안 올린다 (기울기가 못 믿을 값이 된다)


def _approx(a, b, measured_speed, want_speed):
    """🔴 «비율 환산은 틀렸다»(2026-08-23 실측). 그래도 예측을 아예 못 하는 것보다는
    낫기에 **기울기만** 환산하고 상수항은 그대로 둔다. 출처를 같이 돌려주므로
    부르는 쪽이 «어림»임을 표시할 수 있다."""
    return a * measured_speed / want_speed, b


def base(speed):
    """속도만으로 (A, B). 보이스를 모르는 자리(자막 폭 상한)가 쓴다."""
    speed = round(float(speed), 3)
    if speed in BY_SPEED:
        return BY_SPEED[speed]
    near = min(BY_SPEED, key=lambda k: abs(k - speed))
    a, b = BY_SPEED[near]
    sys.stderr.write(f"⚠️ 속도 {speed} 는 실측이 없다 — {near} 에서 어림한다. "
                     f"첫 편을 굽고 `speech-rate.py --measure` 로 재서 BY_SPEED 에 "
                     f"한 줄을 추가하라 (재측정 0원)\n")
    return _approx(a, b, near, speed)


def rate(voice, speed):
    """(A, B, 출처). 출처: exact · voice-approx · speed-pooled"""
    speed = round(float(speed), 3)
    if voice and (voice, speed) in BY_VOICE_SPEED:
        a, b = BY_VOICE_SPEED[(voice, speed)]
        return a, b, "exact"
    if voice:
        same = [k[1] for k in BY_VOICE_SPEED if k[0] == voice]
        if same:
            near = min(same, key=lambda s: abs(s - speed))
            a, b = BY_VOICE_SPEED[(voice, near)]
            a, b = _approx(a, b, near, speed)
            return a, b, "voice-approx"
    a, b = base(speed)
    return a, b, "speed-pooled"


def predict(text, voice, speed):
    a, b, _ = rate(voice, speed)
    return a * cap_width(text) + b


# ── 재측정 ────────────────────────────────────────────────────────────────────
def _dur(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", path], capture_output=True, text=True).stdout
    try:
        return float(out.strip())
    except ValueError:
        return 0.0


def _fit(points):
    n = len(points)
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    mx, my = sum(xs) / n, sum(ys) / n
    den = sum((x - mx) ** 2 for x in xs)
    if den == 0:
        return None
    slope = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / den
    inter = my - slope * mx
    res = [abs(y - (inter + slope * x)) for x, y in zip(xs, ys)]
    return round(slope, 4), round(inter, 4), n, round(sum(res) / n, 3), round(max(res), 2)


def measure(root):
    """`output/*/*/voice/.lines.json` 원장 + 실제 mp3 로 표를 다시 뽑는다."""
    by_v, by_s = collections.defaultdict(list), collections.defaultdict(list)
    for led in glob.glob(os.path.join(root, "output", "*", "*", "voice", ".lines.json")):
        vd = os.path.dirname(led)
        try:
            ledger = json.load(open(led, encoding="utf-8"))
        except Exception:
            continue
        for lid, val in ledger.items():
            parts = str(val).split("|")
            if len(parts) < 6 or parts[0] != "ONETAKE":
                continue
            voice, speed, text = parts[1], round(float(parts[2]), 3), "|".join(parts[5:])
            mp3 = os.path.join(vd, f"v-{lid}.mp3")
            if not os.path.exists(mp3):
                continue
            sec, w = _dur(mp3), cap_width(text)
            if sec > 0.2 and w > 0:
                by_v[(voice, speed)].append((w, sec))
                by_s[speed].append((w, sec))
    return by_v, by_s


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--measure", action="store_true", help="원장에서 표를 다시 뽑는다")
    ap.add_argument("--table", action="store_true", help="지금 표를 출력한다")
    a = ap.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

    if a.measure:
        by_v, by_s = measure(root)
        rows = 0
        print("BY_SPEED = {   # 실효속도: (기울기, 상수항)")
        for k in sorted(by_s):
            r = _fit(by_s[k])
            if not r or r[2] < MIN_SAMPLES:
                continue
            rows += 1
            print(f"    {k}: ({r[0]}, {r[1]}),   # n={r[2]} · 평균오차 {r[3]}초 · 최대 {r[4]}")
        print("}")
        print("BY_VOICE_SPEED = {   # (보이스, 실효속도): (기울기, 상수항)")
        for k in sorted(by_v):
            r = _fit(by_v[k])
            if not r or r[2] < MIN_SAMPLES:
                continue
            rows += 1
            print(f'    ("{k[0]}", {k[1]}): ({r[0]}, {r[1]}),   '
                  f"# n={r[2]} · 평균오차 {r[3]}초 · 최대 {r[4]}")
        print("}")
        # 🔴 «0건 통과» 금지 (CLAUDE.md §9 ②) — 아무것도 못 재고 성공하면 안 된다
        if rows == 0:
            sys.exit("❌ 잰 행이 0개다 — 원장(voice/.lines.json)이나 mp3 를 못 찾았다")
        print(f"\n· {rows}행. 값은 **손으로 옮겨 적는다** — 자동으로 안 덮어쓴다(값은 결정이다)")
        return 0

    if a.table:
        print("BY_SPEED =", json.dumps({str(k): v for k, v in BY_SPEED.items()}))
        print("BY_VOICE_SPEED =",
              json.dumps({f"{k[0]}@{k[1]}": v for k, v in BY_VOICE_SPEED.items()},
                         ensure_ascii=False))
        return 0

    ap.print_help()
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: 실행 권한을 주고 테스트를 통과시킨다**

```bash
chmod +x scripts/speech-rate.py scripts/speech-rate.test.sh
./scripts/speech-rate.test.sh
```

기대: `✅ speech-rate 통과` (8줄 전부 ✓)

- [ ] **Step 5: 커밋**

```bash
git add scripts/speech-rate.py scripts/speech-rate.test.sh
git commit -m "$(printf 'speech-rate.py — 발화 회귀표를 한 곳으로 (실측 재측정 포함)\n\nSPEECH_CAL 에 지금 쓰는 속도(1.25) 실측이 없어 «틀렸다»고 적어 둔 비율\n환산으로 돌고 있었다. voice/.lines.json 원장 + mp3 로 재측정(0원):\n1.25 는 n=48 평균오차 0.137초. 옛 1.3·1.6 행은 안 덮어쓴다.\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 3: `check-storyboard.py` 가 `speech-rate.py` 를 읽는다

**Files:**
- Modify: `scripts/check-storyboard.py:113-146` (`SPEECH_CAL` 블록 → import)

**Interfaces:**
- Consumes: Task 2 의 `base(speed)`
- Produces: `SPEECH_A` · `SPEECH_B` · `CAP_WIDTH_VOICED` (이름·의미 그대로 유지 — 이 파일 안에서 여러 곳이 쓴다)

🔴 **딸려 오는 값 변화 (스펙 §7)**: `CAP_WIDTH_VOICED` 가 **19.4 → 24.8** 로 느슨해진다.
스펙은 24.6 이라고 적었는데 그건 Kore 단독 회귀였다 — 여기는 보이스 통합
`BY_SPEED[1.25] = (0.0882, 0.312)` 을 쓰므로 `(2.5 − 0.312) / 0.0882 = 24.8` 이다.
하드 천장 `CAP_WIDTH_MAX = 27.0` 아래다.

- [ ] **Step 1: 지금 값을 기록한다 (되돌릴 근거)**

```bash
python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('cs','scripts/check-storyboard.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print('SPEECH_A/B =', m.SPEECH_A, m.SPEECH_B, '· CAP_WIDTH_VOICED =', m.CAP_WIDTH_VOICED)"
```

기대(변경 전): `SPEECH_A/B = 0.11408 0.2914 · CAP_WIDTH_VOICED = 19.4` + stderr 경고 한 줄.

- [ ] **Step 2: `SPEECH_CAL` 블록을 import 로 바꾼다**

`scripts/check-storyboard.py` 에서 `SPEECH_CAL = {` 로 시작해 `sys.stderr.write(... 실측을 추가하라\n")` 로 끝나는 블록(대략 128~146행)을 통째로 아래로 교체한다.
그 위의 주석 문단(113~127행 · «속도별로 따로 잰다»)은 **지운다** — 그 지식은
`speech-rate.py` 로 옮겨 갔고, 두 곳에 있으면 갈린다.

```python
# 🔴 **회귀표는 `scripts/speech-rate.py` 가 유일한 원장이다** (2026-08-28 · ADR-0132).
#    전에는 이 파일이 `SPEECH_CAL` 을 들고 있었는데, 같은 표가 `plan-clips.py` 에도
#    필요해지면서 둘로 갈릴 자리가 됐다(CLAUDE.md §5). 그리고 그 표엔 **지금 쓰는
#    속도(1.25)의 실측이 없어** 자기가 「틀렸다」고 적어 둔 비율 환산으로 돌고 있었다.
#    옮기면서 원장에서 재측정했다 — 1.25 는 n=48 · 평균오차 0.137초다.
_sr_spec = importlib.util.spec_from_file_location(
    "_speech_rate", os.path.join(os.path.dirname(os.path.abspath(__file__)), "speech-rate.py"))
_sr = importlib.util.module_from_spec(_sr_spec)
_sr_spec.loader.exec_module(_sr)
SPEECH_A, SPEECH_B = _sr.base(VOICE_SPEED)
```

파일 상단 import 목록에 `import importlib.util` 이 없으면 추가한다.

- [ ] **Step 3: 값이 바뀐 것을 확인한다**

```bash
python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('cs','scripts/check-storyboard.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print('SPEECH_A/B =', m.SPEECH_A, m.SPEECH_B, '· CAP_WIDTH_VOICED =', m.CAP_WIDTH_VOICED)"
```

기대: `SPEECH_A/B = 0.0882 0.312 · CAP_WIDTH_VOICED = 24.8` · **stderr 경고 없음**.

- [ ] **Step 4: 기존 계약 테스트가 그대로 도는지 본다**

```bash
./scripts/check-storyboard.test.sh
```

기대: PASS. 🔴 폭 상한이 느슨해졌으므로 «폭 초과»를 기대하던 케이스가 있으면 **여기서
터진다** — 터지면 그 테스트가 무엇을 지키려던 건지 읽고, 상한 숫자를 하드코딩한
케이스면 `CAP_WIDTH_VOICED` 를 참조하도록 고친다(숫자를 두 곳에 적지 않는다).

- [ ] **Step 5: 재고 편에 회귀가 없는지 전수로 본다**

```bash
python3 - <<'PY'
import subprocess, glob
bad = seen = 0
for p in sorted(glob.glob("output/*/*/storyboard.json")):
    d = p.rsplit("/", 1)[0]; seen += 1
    r = subprocess.run(["python3", "scripts/check-storyboard.py", d],
                       capture_output=True, text=True)
    if r.returncode != 0:
        bad += 1
        print(f"❌ {d}\n{r.stdout[-1200:]}")
print(f"— 편 {seen}개 · 실패 {bad}")
assert seen > 0, "0건 통과 금지 — 편을 하나도 못 찾았다"
PY
```

🔴 여기는 **파이썬 `glob`** 이다. 금지된 건 셸에서 `for f in $(git ls-files)` 로 도는
것이고(한글 경로가 조용히 빠진다), 파이썬 `glob` 은 그 병이 없다. 커밋되는 스크립트에
전수 검사를 심을 때만 `scripts/_repo_files.py` 의 `repo_files()` 를 쓴다.
**0건이 나오면 실패다** — 편이 하나도 안 잡혔다는 뜻이다.

기대: 변경 전과 실패 편 수가 **같거나 줄어야** 한다(상한이 느슨해졌으므로 늘 수 없다).

- [ ] **Step 6: 커밋**

```bash
git add scripts/check-storyboard.py
git commit -m "$(printf 'check-storyboard 가 speech-rate.py 를 읽는다 (표를 한 곳으로)\n\n딸린 변화: CAP_WIDTH_VOICED 19.4 → 24.8. 회귀에서 파생되는 값이고,\n하드 천장 27.0 아래다. 19.4 는 실측 없는 속도의 비율 환산값이었다.\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 4: `scripts/plan-clips.py` — 계획을 만든다

**Files:**
- Create: `scripts/plan-clips.py`
- Create: `scripts/plan-clips.test.sh`

**Interfaces:**
- Consumes: Task 2 의 `predict`/`cap_width` · `fit-to-voice.py` 의 `GAP`·`GAP_MIN`·`GAP_MAX`·`MIN_SLOT`
- Produces:
  - 파일 `{편}/clips/.clip-plan.json` (스펙 §4-1 스키마)
  - `ladder(need: float) -> int` — `max(CLIP_MIN, ceil(need))`, `CLIP_MAX` 초과면 `ValueError`
  - `offsets(slots: list[float]) -> list[float]` — 누적 오프셋
  - `voice_hash(folder: str) -> str` — 음성 조각들의 내용 해시
  - CLI: `plan-clips.py <폴더>` · `--predict` · `--check` · `--json`
  - 종료 코드: `0` 통과 · `1` 계획 불가(연출 상한 초과·CLIP_MAX 초과) · `2` 입력 오류 · `3` 계획이 낡음(`--check`)

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/plan-clips.test.sh`:

```bash
#!/usr/bin/env bash
# plan-clips.py 검증 (실행 기반)
#
# 여기서 못 박는 것 일곱:
#   ① 사다리 경계 — 2.9→3 · 3.0→3 · 3.01→4 · 15.0→15 · 15.01→거부
#   ② 바닥 3초 — Kling 이 2초를 안 받는다
#   ③ 줄 오프셋이 «누적»이다 (꼬리 되감기가 아니다)
#   ④ 연출 상한 6.0 초과는 meta.overLength 없으면 계획을 거부한다
#   ⑤ 연구 컷(rcard)·CTA 는 계획에 안 들어간다 (클립이 없다)
#   ⑥ 낭비 회계가 «구운 초 − 쓴 초» 다
#   ⑦ --check 가 음성이 바뀌면 낡음(3)으로 죽는다
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-planclips-$$-XXXXXX")"   # 🔴 고정 이름 금지
trap 'rm -rf "$TMP"' EXIT
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

M() { python3 -c "
import importlib.util,sys
s=importlib.util.spec_from_file_location('pc','scripts/plan-clips.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
$1"; }

# ① 사다리
O=$(M "print(m.ladder(2.9), m.ladder(3.0), m.ladder(3.01), m.ladder(15.0))")
t "사다리 경계" "$O" '^3 3 4 15$'
O=$(M "
try: m.ladder(15.01); print('NOERR')
except ValueError as e: print('ERR')")
t "15 초과는 거부" "$O" '^ERR$'

# ② 바닥
O=$(M "print(m.ladder(0.5), m.ladder(2.26))")
t "바닥 3초" "$O" '^3 3$'

# ③ 누적 오프셋
O=$(M "print(m.offsets([2.13, 1.97, 1.4]))")
t "줄 오프셋이 누적이다" "$O" '^\[0\.0, 2\.13, 4\.1\]$'

# 편 픽스처 — 음성 없이 --predict 로 돈다
D="$TMP/2026-08-28-시험편"
mkdir -p "$D/clips"
cat > "$D/storyboard.json" <<'JSON'
{ "meta": { "title": "시험편", "voiced": true, "speaker": "child" },
  "cuts": [
    { "n": 0, "kind": "scene", "sec": 2.37, "vo": ["불 껐는데 저기 뭐가 있어"] },
    { "n": 1, "kind": "scene", "sec": 4.10, "vo": ["무서워서 엄마를 불렀어", "엄마는 아무것도 없대"] },
    { "n": 2, "kind": "scene", "rcard": true, "sec": 7.0, "vo": ["연구 카드는 클립이 없어요"] }
  ] }
JSON

# ⑤ 연구 컷 제외
O=$(python3 scripts/plan-clips.py "$D" --predict --json 2>&1)
t "연구 컷은 계획에 없다" "$O" '"n": 0'
N=$(printf '%s' "$O" | python3 -c "import json,sys; print(len(json.load(sys.stdin)['cuts']))")
t "장면 컷만 2개" "$N" '^2$'

# ⑥ 낭비 회계
O=$(python3 scripts/plan-clips.py "$D" --predict 2>&1)
t "낭비를 초로 찍는다" "$O" '낭비'
t "견적을 크레딧으로 찍는다" "$O" '크레딧|cr'

# ④ 연출 상한
python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][0]["sec"]=6.5; d["cuts"][0]["vo"]=["아주 긴 대사가 여기에 들어갑니다 정말로 길어요"]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --json 2>&1; echo "rc=$?")
t "6.0초 초과는 계획을 거부한다" "$O" 'rc=1'
t "거부 사유가 연출 상한이다" "$O" '연출 상한|overLength'

python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["meta"]["overLength"]="착지에서 한 호흡을 길게 간다 — 사용자 확정"
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --json 2>&1; echo "rc=$?")
t "overLength 가 있으면 통과" "$O" 'rc=0'
t "긴 컷은 7초를 굽는다" "$O" '"dur": 7'

# ⑦ 신선도 — 계획을 쓰고 나서 storyboard 를 고치면 --check 가 죽는다
python3 scripts/plan-clips.py "$D" >/dev/null 2>&1
O=$(python3 scripts/plan-clips.py "$D" --check 2>&1; echo "rc=$?")
t "갓 만든 계획은 신선하다" "$O" 'rc=0'
python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][1]["sec"]=4.9; d["cuts"][1]["voSec"]=[2.9,2.0]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --check 2>&1; echo "rc=$?")
t "대본이 바뀌면 낡음(3)으로 죽는다" "$O" 'rc=3'

[ "$FAIL" = 0 ] && echo "✅ plan-clips 통과" || { echo "❌ 실패"; exit 1; }
```

- [ ] **Step 2: 돌려서 실패를 확인한다**

```bash
chmod +x scripts/plan-clips.test.sh && ./scripts/plan-clips.test.sh
```

기대: FAIL — `scripts/plan-clips.py` 가 없다.

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/plan-clips.py`:

```python
#!/usr/bin/env python3
"""컷마다 **몇 초짜리 클립을 굽나**를 정한다 — `clips/.clip-plan.json`.

🔴 왜 생겼나 (2026-08-28 실측 · ADR-0132):
   음성판 10편 90컷에서 **구운 초의 53.4%를 버리고 있었다**(451.8초 중 241.4초).
   원인은 하나다 — `gen-clips.sh` 가 컷마다 `--duration 5` 를 하드코딩했다.
   Kling 은 5초 고정이 아니다: **3~15초 정수 · 초당 1.75크레딧(견적) 선형**이다.
   컷 중앙값이 2.26초인데 5.04초를 굽고 있었으니 절반이 버려질 수밖에 없었다.

🔴 **크레딧이 나가는 지점을 계획 뒤로 옮기는 것**이 이 파일의 존재 이유다.
   순서: 대본 → 음성 → fit-to-voice → **plan-clips** → 그림 → 관문 → gen-clips.
   필요초를 모르면 몇 초를 구울지 정할 수 없으므로 음성이 그림보다 앞이다.

두 모드:
  · 기본(실측)  — `cuts[].sec`(fit-to-voice 가 음성으로 다시 쓴 값)에서 정한다. **굽는 값이다.**
  · `--predict` — 음성 전, 자막 글자수에서 예측한다. **게이트 ① 승인표용이고 굽지 않는다.**

사용법:
  plan-clips.py <편 폴더>              # clips/.clip-plan.json 을 쓴다
  plan-clips.py <편 폴더> --predict     # 음성 전 예측표 (파일 안 씀)
  plan-clips.py <편 폴더> --check       # 계획이 신선한지만 본다
  plan-clips.py <편 폴더> --json        # 표 대신 계획 JSON 을 stdout 으로

종료 코드: 0 통과 · 1 계획 불가 · 2 입력 오류 · 3 계획이 낡음(--check)
"""
import argparse
import hashlib
import importlib.util
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))


def _load(name, mod):
    spec = importlib.util.spec_from_file_location(mod, os.path.join(ROOT, name))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# 🔴 상수를 **다시 적지 않는다.** GAP·MIN_SLOT 은 fit-to-voice 가 원본이고,
#    회귀표는 speech-rate 가 원본이다 (CLAUDE.md §5 · LESSONS 「딸린 상수」).
_ftv = _load("fit-to-voice.py", "_fit_to_voice")
_sr = _load("speech-rate.py", "_speech_rate")

# 🔴 실측 (2026-08-28 · higgsfield generate cost kling3_0):
#    duration 1·2 거부 · 3~15 정수 · 20 거부 · 견적 1.75cr/초 선형.
#    실청구는 견적의 0.857배다 (COST.md: duration 5 견적 8.75 → 실청구 7.5).
CLIP_MIN, CLIP_MAX = 3, 15
CREDITS_PER_SEC_EST = 1.75
CREDITS_PER_SEC_ACTUAL = 1.5
# 🔴 **연출 상한** — 기술 상한(Kling 15초)과 다른 것이다 (사용자 확정 2026-08-28).
#    실측 p95 가 3.80초라 평소엔 안 걸리고, 착지·반전에 한 호흡을 준다.
#    넘기려면 `meta.overLength` 에 이유를 적는다 (S47·S66 과 같은 장치).
STAGE_MAX = 6.0
PLAN = "clips/.clip-plan.json"


def ladder(need):
    """필요초 → 굽을 정수초. 바닥 3(Kling 제약) · 천장 15(Kling 제약)."""
    d = max(CLIP_MIN, math.ceil(round(float(need), 6) - 1e-9))
    if d > CLIP_MAX:
        raise ValueError(f"{need}초는 Kling 상한 {CLIP_MAX}초를 넘는다 — 컷을 쪼개라")
    return d


def offsets(slots):
    """줄 길이 목록 → 클립 안에서 각 줄이 시작하는 **누적** 오프셋.

    🔴 이게 «같은 장면 반복»을 없애는 자리다. 전에는 줄마다 `클립길이 − 그 줄 길이` 로
       **꼬리를 되감았다** — 3줄짜리 컷이면 같은 꼬리를 세 번 틀었다(실측 42/90 컷)."""
    out, acc = [], 0.0
    for s in slots:
        out.append(round(acc, 3))
        acc += float(s)
    return out


def scene_cuts(sb):
    """클립을 굽는 컷만. 연구 컷(rcard)은 카드가 화면을 덮으므로 클립이 없다
    (ADR-0043 · compose-reel-v2.sh:9). 착지·CTA 도 컷이 아니다."""
    return [c for c in (sb.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard")]


def lines_of(cut):
    vo = cut.get("vo")
    if isinstance(vo, list):
        return vo
    return [vo] if vo else []


def _speaker(cut, meta):
    return cut.get("speaker") or (meta or {}).get("speaker") or "child"


def _voice_and_speed(speaker, folder):
    """`brand/acting-map.json` 에서 보이스와 **실효속도**를 푼다.
    실효속도 = 기준 SPEED × 역할 배수. `gen-voice-onetake.py` 의 `speed_of` 와 같은 식이다."""
    try:
        vmap = json.load(open(os.path.join(os.path.dirname(ROOT), "brand", "acting-map.json"),
                              encoding="utf-8"))
    except Exception:
        return None, float(os.environ.get("SPEED", "1.25"))
    voice = (vmap.get("voices") or {}).get(speaker)
    speeds = vmap.get("speeds") or {}
    mult = float(speeds.get(speaker, speeds.get("_default", 1.0)))
    base_speed = float(os.environ.get("SPEED", "1.25"))
    return voice, round(base_speed * mult, 4)


def slots_measured(folder, cut):
    """음성 실측에서 줄 자리를 낸다 — `fit-to-voice.py` 가 이미 `voSec` 에 써 뒀다.
    없으면 그 자리에서 같은 함수로 다시 잰다(순서를 어겼을 때도 답이 갈리지 않게)."""
    vs = cut.get("voSec")
    n_lines = max(1, len(lines_of(cut)))
    if isinstance(vs, list) and len(vs) == n_lines and all(
            isinstance(x, (int, float)) for x in vs):
        return [round(float(x), 2) for x in vs]
    slots = [_ftv.slot_seconds(folder, cut["n"], i) for i in range(n_lines)]
    if all(s is not None for s in slots):
        return slots
    # 🔴 음성도 voSec 도 없다 — 대본의 `sec` 을 줄 수로 나눠 쓴다. 이게 «조용히»
    #    되면 안 되므로 말한다. gen-clips 는 어차피 `--check` 의 voiceHash 로 막히고,
    #    음성을 구운 뒤 fit-to-voice → plan-clips 를 다시 돌리면 정확한 값이 들어온다.
    even = round(max(_ftv.MIN_SLOT, float(cut.get("sec") or 0) / n_lines), 2)
    print(f"   🔺 컷{cut['n']}: 음성이 없어 대본 sec 을 {n_lines}줄로 나눠 씁니다 "
          f"({even}초/줄) — 음성을 구운 뒤 다시 돌리세요", file=sys.stderr)
    return [s if s is not None else even for s in slots]


def slots_predicted(folder, cut, meta):
    """음성 전 — 자막 폭에서 예측한다. `--predict` 전용."""
    voice, speed = _voice_and_speed(_speaker(cut, meta), folder)
    out = []
    for line in lines_of(cut):
        sec = _sr.predict(line, voice, speed) + _ftv.GAP
        out.append(round(max(_ftv.MIN_SLOT, sec), 2))
    return out


def voice_hash(folder):
    """계획이 어떤 음성 위에서 만들어졌나. 음성을 다시 구우면 값이 바뀐다."""
    h = hashlib.sha256()
    vdir = os.path.join(folder, "voice")
    if os.path.isdir(vdir):
        for name in sorted(os.listdir(vdir)):
            if not name.endswith(".mp3"):
                continue
            h.update(name.encode())
            with open(os.path.join(vdir, name), "rb") as f:
                h.update(f.read())
    return "sha256:" + h.hexdigest()[:32]


def script_hash(sb):
    """계획이 어떤 자리 위에서 만들어졌나 — 컷마다 (n, sec, voSec)."""
    payload = [[c.get("n"), c.get("sec"), c.get("voSec")] for c in scene_cuts(sb)]
    return "sha256:" + hashlib.sha256(
        json.dumps(payload, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:32]


def build(folder, predict=False):
    sb = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    meta = sb.get("meta") or {}
    over = str(meta.get("overLength") or "").strip()
    cuts, errs = [], []
    for c in scene_cuts(sb):
        slots = slots_predicted(folder, c, meta) if predict else slots_measured(folder, c)
        need = round(sum(slots), 2)
        if need > STAGE_MAX + 0.001 and len(over) < 10:
            errs.append(f"컷{c['n']} 이 {need}초 — 연출 상한 {STAGE_MAX}초다. 컷을 쪼개거나 "
                        f"meta.overLength 에 이유를 적어라")
            continue
        try:
            dur = ladder(need)
        except ValueError as e:
            errs.append(f"컷{c['n']}: {e}")
            continue
        cuts.append({
            "n": c["n"], "need": need, "dur": dur,
            "estCr": round(dur * CREDITS_PER_SEC_EST, 2),
            "waste": round(dur - need, 2),
            "lines": [{"i": i, "sec": s, "off": o}
                      for i, (s, o) in enumerate(zip(slots, offsets(slots)))],
        })
    if errs:
        for e in errs:
            print(f"   🔴 {e}", file=sys.stderr)
        return None
    tot_need = round(sum(c["need"] for c in cuts), 2)
    tot_dur = sum(c["dur"] for c in cuts)
    return {
        "v": 1,
        "from": "predicted" if predict else "measured",
        "voiceHash": None if predict else voice_hash(folder),
        "scriptHash": script_hash(sb),
        "clipMin": CLIP_MIN, "clipMax": CLIP_MAX, "stageMax": STAGE_MAX,
        "creditsPerSec": {"est": CREDITS_PER_SEC_EST, "actual": CREDITS_PER_SEC_ACTUAL},
        "cuts": cuts,
        "totals": {
            "need": tot_need, "dur": tot_dur,
            "waste": round(tot_dur - tot_need, 2),
            "wastePct": round(100 * (tot_dur - tot_need) / tot_dur, 1) if tot_dur else 0.0,
            "estCr": round(tot_dur * CREDITS_PER_SEC_EST, 2),
            "actualCr": round(tot_dur * CREDITS_PER_SEC_ACTUAL, 2),
        },
    }


def table(plan, sb):
    """사람이 보는 표 — 게이트 ① 승인 시트에 그대로 붙인다."""
    texts = {c["n"]: lines_of(c) for c in scene_cuts(sb)}
    print(f"  {'컷':>3s}  {'자막':<26s} {'필요초':>6s} {'클립초':>6s} {'낭비':>5s} {'견적cr':>7s}")
    for c in plan["cuts"]:
        first = (texts.get(c["n"]) or [""])[0]
        if len(first) > 24:
            first = first[:23] + "…"
        print(f"  {c['n']:>3d}  {first:<26s} {c['need']:6.2f} {c['dur']:6d} "
              f"{c['waste']:5.2f} {c['estCr']:7.2f}")
    t = plan["totals"]
    print(f"  ──── 본문 {t['need']:.1f}초 · 굽는 초 {t['dur']} · "
          f"낭비 {t['waste']:.1f}초({t['wastePct']:.1f}%) · "
          f"견적 {t['estCr']:.1f}크레딧 (실청구 ≈{t['actualCr']:.1f})")
    if plan["from"] == "predicted":
        print("  · 예측이다 — 굽는 값은 음성 실측으로 다시 낸다 (오차 ±0.3초/줄)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--predict", action="store_true", help="음성 전 예측 (파일 안 씀)")
    ap.add_argument("--check", action="store_true", help="계획이 신선한지만 본다")
    ap.add_argument("--json", action="store_true", help="표 대신 JSON")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    src = os.path.join(folder, "storyboard.json")
    if not os.path.exists(src):
        print(f"❌ storyboard.json 이 없습니다: {src}", file=sys.stderr)
        return 2
    sb = json.load(open(src, encoding="utf-8"))
    out = os.path.join(folder, PLAN)

    if a.check:
        if not os.path.exists(out):
            print(f"❌ 계획이 없습니다: {out} — `plan-clips.py {folder}` 를 먼저 돌리세요",
                  file=sys.stderr)
            return 3
        saved = json.load(open(out, encoding="utf-8"))
        if saved.get("scriptHash") != script_hash(sb):
            print("❌ 계획이 낡았습니다 — 대본의 컷 자리가 바뀌었습니다. "
                  "`plan-clips.py <폴더>` 를 다시 돌리세요", file=sys.stderr)
            return 3
        if saved.get("voiceHash") and saved["voiceHash"] != voice_hash(folder):
            print("❌ 계획이 낡았습니다 — 음성을 다시 구웠습니다. "
                  "`fit-to-voice.py` → `plan-clips.py` 순서로 다시 돌리세요", file=sys.stderr)
            return 3
        print(f"✅ 계획이 신선합니다 ({saved['totals']['dur']}초 · "
              f"{saved['totals']['estCr']}크레딧 견적)")
        return 0

    plan = build(folder, predict=a.predict)
    if plan is None:
        return 1
    if a.json:
        print(json.dumps(plan, ensure_ascii=False, indent=1))
    else:
        table(plan, sb)
    if not a.predict:
        os.makedirs(os.path.join(folder, "clips"), exist_ok=True)
        json.dump(plan, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        if not a.json:
            print(f"✅ {out} — 🔴 다음: gen-clips.sh 가 이 초로 굽습니다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: `fit-to-voice.py` 에 `slot_seconds` 를 뽑아낸다**

`plan-clips.py` 와 `compose-reel-v2.sh`(Task 6)가 같은 함수를 부르려면 먼저 함수가 있어야 한다.
`scripts/fit-to-voice.py` 의 `main()` 안 슬롯 계산 루프(대략 105~118행)를 아래 함수로 뽑고,
`main()` 은 그 함수를 부르게 고친다. **계산은 한 글자도 바뀌지 않는다.**

```python
def gaps_of(folder):
    """줄별 실측 쉼 (ADR-0057). 없으면 빈 표 — 그러면 상수 GAP 으로 떨어진다."""
    try:
        return json.loads(open(os.path.join(folder, "voice", ".gaps.json"),
                               encoding="utf-8").read())
    except Exception:
        return {}


def slot_seconds(folder, n, i, gaps=None):
    """컷 `n` 의 `i` 번째 줄이 화면에 머무는 초.

    🔴 **이 함수가 «줄 자리»의 유일한 원본이다** (2026-08-28 · ADR-0132).
       전에는 여기와 `compose-reel-v2.sh` 가 각각 계산했는데 식이 갈려 있었다 —
       여기는 `.gaps.json` 의 줄별 실측 쉼(0.04~0.18)과 MIN_SLOT 을 쓰고, 합성은
       상수 0.12 만 썼다. 컷 하나가 최대 0.24초 어긋나고, 사다리로 딱 맞게 구운
       클립에서는 그만큼이 **잘린다**. 계산은 한 곳에 둔다.

    음성 파일이 없으면 `None` 을 돌려준다 — 부르는 쪽이 «옆 줄 평균»으로 채운다."""
    if gaps is None:
        gaps = gaps_of(folder)
    p = os.path.join(folder, "voice", f"v-{n}-{i}.mp3")
    if not os.path.exists(p):
        return None
    g = gaps.get(f"{n}-{i}")
    g = GAP if g is None else min(GAP_MAX, max(GAP_MIN, float(g)))
    return round(max(MIN_SLOT, dur(p) + g), 2)
```

`main()` 안의 해당 루프를 이렇게 바꾼다:

```python
    _gaps = gaps_of(a.folder)
    for c in d.get("cuts", []):
        ls = lines_of(c)
        slots = []
        for i, _ in enumerate(ls):
            s = slot_seconds(a.folder, c["n"], i, _gaps)
            if s is None:
                missing.append(f"{c['n']}-{i}")
            slots.append(s)
```

그 아래 `known`/`fill` 블록은 그대로 둔다 (`None` 을 옆 줄 평균으로 채우는 자리다).
파일 앞쪽의 `_gaps` 를 만들던 `try/except` 블록은 지운다 — `gaps_of` 로 옮겨 갔다.

- [ ] **Step 5: 테스트를 통과시킨다**

```bash
chmod +x scripts/plan-clips.py
./scripts/plan-clips.test.sh
```

기대: `✅ plan-clips 통과` (13줄 전부 ✓)

- [ ] **Step 6: `fit-to-voice` 가 안 깨졌는지 실물로 본다**

```bash
python3 scripts/fit-to-voice.py \
  ~/dev/little-tale-marketing/output/drafts/2026-08-26-위험한물건 --dry
```

기대: 컷별 표가 나오고 **`--dry 라서 고쳐 쓰지 않았습니다`** 로 끝난다.
🔴 이 편의 `sec` 값이 변경 전과 **같아야 한다** — 다르면 리팩터가 계산을 바꾼 것이다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/plan-clips.py scripts/plan-clips.test.sh scripts/fit-to-voice.py
git commit -m "$(printf 'plan-clips.py — 컷마다 몇 초를 구울지 대사에서 정한다\n\n사다리 max(3, ceil(need)) · 줄 오프셋 누적 · 연출 상한 6.0 · 낭비 회계\n· 신선도 해시. fit-to-voice 에서 slot_seconds 를 뽑아 «줄 자리» 계산을\n한 곳으로 모았다 (합성이 상수 0.12 로 따로 재던 것을 Task 6 에서 잇는다).\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 5: `gen-clips.sh` 가 계획대로 굽는다

**Files:**
- Modify: `scripts/gen-clips.sh` (컷 목록 산출 · `--duration` · 견적 출력)

**Interfaces:**
- Consumes: Task 4 의 `clips/.clip-plan.json` (`cuts[].dur`) · 종료 코드 3(낡음)
- Produces: `clips/cut{n}.raw.mp4` — 길이가 계획의 `dur`(±0.2) 인 무음 클립

- [ ] **Step 1: 계획을 요구하고 컷별 초를 읽는다**

`scripts/gen-clips.sh` 에서 컷 목록을 뽑는 블록(`NS=$("$PY" -c ...)`)을 아래로 교체한다.

```bash
# 🔴 **계획 없이 굽지 않는다** (2026-08-28 · ADR-0132). 컷마다 몇 초를 굽나는
#    `clips/.clip-plan.json` 이 정한다 — 전에는 여기서 `--duration 5` 를 하드코딩했고,
#    그래서 구운 초의 53.4%를 버렸다(실측 10편 90컷).
#    낡은 계획으로 굽는 것도 막는다 — 음성이 바뀌었는데 옛 초로 구우면 조용히 어긋난다.
"$PY" "$ROOT/scripts/plan-clips.py" "$DIR" --check || {
  echo "❌ 계획이 없거나 낡았습니다 — 크레딧을 태우지 않습니다." >&2
  echo "   순서: gen-voice-onetake.py → fit-to-voice.py → plan-clips.py → (여기)" >&2
  exit 1; }
PLANF="$DIR/clips/.clip-plan.json"
NS=$("$PY" -c "import json,sys
print(' '.join(str(c['n']) for c in json.load(open(sys.argv[1]))['cuts']))" "$PLANF")
[ -n "$NS" ] || { echo "❌ 계획에 장면 컷이 하나도 없습니다: $PLANF" >&2; exit 1; }
```

- [ ] **Step 2: 컷 루프에서 그 컷의 초를 읽어 넘긴다**

루프 안, `A=`/`B=` 그림 경로를 잡는 줄 **앞**에 넣는다:

```bash
  SEC=$("$PY" -c "import json,sys
p=json.load(open(sys.argv[1])); n=int(sys.argv[2])
print(next(c['dur'] for c in p['cuts'] if c['n'] == n))" "$PLANF" "$n")
```

그리고 `generate cost` · `generate create` 두 곳의 `--duration 5` 를 **`--duration "$SEC"`** 로 바꾼다.
굽기 안내 줄도 계획값을 쓴다:

```bash
  echo "▶ 컷$n 굽는 중 ($SEC초 · 견적 $("$PY" -c "print(round($SEC*1.75,2))")크레딧)"
```

- [ ] **Step 3: 구운 길이를 계획과 대조한다**

`ffprobe` 로 길이를 찍는 줄(`printf "  ✓ 컷%-2s ..."`) **뒤**에 넣는다:

```bash
  # 🔴 요청한 초와 실물이 갈리면 여기서 말한다 — 합성이 조용히 잘라 쓰는 것보다 낫다
  "$PY" -c "
import sys
want, got = float(sys.argv[1]), float(sys.argv[2])
if abs(got - want) > 0.2:
    sys.exit(f'❌ 컷 길이가 계획과 다릅니다 — 요청 {want}초, 실물 {got:.2f}초')" "$SEC" "$D" || exit 1
```

- [ ] **Step 4: 견적 모드가 계획대로 도는지 본다 (크레딧 0)**

시험 편을 하나 만들어 확인한다 — 실제 편은 그림이 있어야 해서 `--cost` 도 못 돈다.

```bash
T=$(mktemp -d "${TMPDIR:-/tmp}/lt-genclips-$$-XXXXXX")
mkdir -p "$T/ep/clips" "$T/ep/scenes"
cat > "$T/ep/storyboard.json" <<'JSON'
{ "meta": { "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.4, "voSec": [2.4], "vo": ["짧은 줄"] },
            { "n": 1, "kind": "scene", "sec": 5.6, "voSec": [3.0, 2.6], "vo": ["한 줄", "두 줄"] } ] }
JSON
python3 scripts/plan-clips.py "$T/ep" --json | python3 -c "
import json,sys; p=json.load(sys.stdin)
print('컷별 dur:', [(c['n'], c['dur']) for c in p['cuts']])"
```

기대: `컷별 dur: [(0, 3), (1, 6)]`

```bash
./scripts/gen-clips.sh "$T/ep" --cost 2>&1 | head -5
```

기대: 그림이 없다는 이유로 실패한다(`❌ 시작 그림 없음`). **계획 관련 오류가 아니어야 한다** —
계획 검사는 통과해서 그림 검사까지 갔다는 뜻이다. 그런 다음 계획을 낡게 만들어 본다:

```bash
python3 - "$T/ep" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][0]["sec"]=4.0; d["cuts"][0]["voSec"]=[4.0]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
./scripts/gen-clips.sh "$T/ep" --cost 2>&1 | head -3; rm -rf "$T"
```

기대: `❌ 계획이 없거나 낡았습니다 — 크레딧을 태우지 않습니다.`

- [ ] **Step 5: 커밋**

```bash
git add scripts/gen-clips.sh
git commit -m "$(printf 'gen-clips 가 계획의 초로 굽는다 (--duration 5 하드코딩 제거)\n\n계획이 없거나 낡았으면 크레딧을 안 태운다. 구운 길이가 요청과 0.2초\n넘게 갈리면 그 자리에서 실패한다.\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 6: 합성이 클립을 **앞에서 뒤로 한 번만** 지나간다

**Files:**
- Modify: `scripts/compose-reel-v2.sh:60-80` (rows 만드는 파이썬 블록) · `:120-130` (`SS` 계산)

**Interfaces:**
- Consumes: Task 4 Step 4 의 `fit-to-voice.slot_seconds`
- Produces: `rows[].off` (컷 안 누적 오프셋) · `rows[].need` (그 컷의 총 필요초)

🔴 이 태스크는 **크레딧 0원**이고 스펙 §2-3 의 42/90 컷을 고친다.

- [ ] **Step 1: 지금 동작을 회귀로 못 박는다 (고치기 전)**

`scripts/compose-window.test.sh` 를 만든다 — 창 계산만 순수하게 검증한다.

```bash
#!/usr/bin/env bash
# 컷 안 «줄별 창» 계산 검증 — 합성이 클립을 되감지 않는지.
#
# 🔴 여기가 이 브랜치의 핵심 회귀다. 전에는 줄마다 `클립길이 − 그 줄 길이` 라
#    3줄짜리 컷이 같은 꼬리를 세 번 틀었다 (실측 42/90 컷).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

# 클립 5.04초 · 컷 need 4.10 · 줄 [2.13, 1.97]
O=$(python3 -c "
slots=[2.13,1.97]; need=sum(slots); L=5.04
base=max(0.0, L-need)
off=[]; acc=0.0
for s in slots: off.append(round(base+acc,3)); acc+=s
print(off)")
t "두 줄이 이어서 지나간다" "$O" '^\[0\.94, 3\.07\]$'

# 한 줄짜리 컷은 꼬리를 쓴다 (기존 연출 유지)
O=$(python3 -c "
slots=[2.37]; need=sum(slots); L=3.04
print(round(max(0.0,L-need),3))")
t "한 줄 컷은 꼬리를 쓴다" "$O" '^0\.67$'

# 클립이 need 보다 짧으면 0 으로 붙인다 (음수 -ss 금지)
O=$(python3 -c "
print(round(max(0.0, 3.04-4.10),3))")
t "클립이 짧으면 0 에서 시작" "$O" '^0\.0$'

[ "$FAIL" = 0 ] && echo "✅ compose-window 통과" || { echo "❌ 실패"; exit 1; }
```

```bash
chmod +x scripts/compose-window.test.sh && ./scripts/compose-window.test.sh
```

기대: PASS (계산식만 검증하므로 지금 통과한다 — 이건 **합성이 따라야 할 답**을 못 박는 것이다)

- [ ] **Step 2: rows 에 `off` 와 `need` 를 싣는다**

`scripts/compose-reel-v2.sh` 의 파이썬 블록에서 `for c in sb["cuts"]:` 루프를 아래로 교체한다.

```python
# 🔴 **줄 자리는 fit-to-voice 가 원본이다** (2026-08-28 · ADR-0132). 전에는 여기서
#    `dur(mp3) + 0.12` 로 따로 쟀는데, fit-to-voice 는 `.gaps.json` 의 줄별 실측 쉼과
#    MIN_SLOT 을 쓴다 — 컷 하나가 최대 0.24초 어긋났다. 사다리로 딱 맞게 구운 클립에서
#    그만큼이 **잘린다**. 같은 함수를 부른다.
import importlib.util
_s = importlib.util.spec_from_file_location(
    "_ftv", "scripts/fit-to-voice.py")   # 🔴 힙독이라 __file__ 이 없다.
                                        #    compose-reel-v2.sh 는 앞에서 cd "$ROOT" 한다
_ftv = importlib.util.module_from_spec(_s); _s.loader.exec_module(_ftv)
_gaps = _ftv.gaps_of(str(d_))

for c in sb["cuts"]:
    n = c["n"]
    lines = c.get("vo") or []
    clip = d_ / "clips" / f"cut{n}.mp4"
    slots = []
    for i, _ in enumerate(lines):
        s = _ftv.slot_seconds(str(d_), n, i, _gaps)
        v = d_ / "voice" / f"v-{n}-{i}.mp3"
        f = d_ / "frames" / f"f-{n}-{i}.png"
        if not v.exists() or not f.exists():
            sys.exit(f"❌ 조각 없음: {v.name if not v.exists() else f.name}")
        slots.append(s if s is not None else _ftv.MIN_SLOT)
    need = round(sum(slots), 3)
    acc = 0.0
    for i, s in enumerate(slots):
        rows.append({"kind": "rcard" if c.get("rcard") else "scene",
                     "clip": str(clip) if clip.exists() else "",
                     "frame": str(d_ / "frames" / f"f-{n}-{i}.png"),
                     "voice": str(d_ / "voice" / f"v-{n}-{i}.mp3"),
                     "sec": round(s, 3),
                     # 🔴 컷 안 «누적» 오프셋 — 꼬리 되감기가 아니다
                     "off": round(acc, 3), "need": need,
                     "shiftY": int(c.get("shiftY") or 0),
                     "barsIn": bool(c.get("rcard") and n == _bars_cut and i == 0)})
        acc += s
```

🔴 **같이 지우는 것 셋** — 이 블록으로 대체되면서 죽는 코드다. 남겨 두면
«GAP 이 네 곳에 있다»는 낡은 주석이 사실인 척한다:

1. 파이썬 블록 안의 `def dur(p):` — 이제 아무도 안 부른다 (`slot_seconds` 가 잰다)
2. 파이썬 블록의 `gap = float(sys.argv[3])` 과 셸의 `python3 - "$DIR" "$W" "$GAP"` 의 `"$GAP"`
3. 셸의 `GAP=0.12` 줄 — 대신 이 주석을 남긴다:

```bash
# 🔴 줄 사이 숨(GAP)은 이제 `fit-to-voice.py` 가 유일한 원본이다 (2026-08-28 · ADR-0132).
#    여기서 상수로 다시 잡지 않는다 — 그러면 두 계산이 갈린다(실제로 갈려 있었다).
```

- [ ] **Step 3: 셸이 `off` 와 `need` 를 읽게 한다**

`read -r KIND CLIP FRAME SEC SHIFTY BARSIN <<<...` 줄을 아래로 바꾼다.

```bash
  read -r KIND CLIP FRAME SEC SHIFTY BARSIN OFF NEED <<<"$(python3 -c "
import json;r=json.load(open('$W/rows.json'))[$i]
print(r['kind'], r['clip'] or '-', r['frame'], r['sec'], r.get('shiftY') or 0,
      1 if r.get('barsIn') else 0, r.get('off') or 0, r.get('need') or r['sec'])")"
```

- [ ] **Step 4: 창 계산을 바꾼다**

`SS=$(python3 -c "print(max(0.0, $CLEN - $SEC))")` 를 아래로 바꾼다.

```bash
    # 🔴 **컷 하나를 클립 하나가 앞에서 뒤로 «한 번» 지나간다** (2026-08-28 · ADR-0132).
    #    전에는 줄마다 `CLEN − 그 줄 길이` 라 3줄이면 **같은 꼬리를 세 번** 틀었다
    #    (실측 42/90 컷). 이제 컷의 총 필요초로 시작점을 한 번 잡고 줄은 누적으로 민다.
    #    꼬리를 쓴다는 연출은 그대로다 — Kling 은 움직임을 뒤에 몰아 넣는다.
    SS=$(python3 -c "print(round(max(0.0, $CLEN - $NEED) + $OFF, 3))")
    if python3 -c "exit(0 if $SS + $SEC > $CLEN + 0.05 else 1)"; then
      echo "  ⚠️  조각 $i: 클립이 모자랍니다 (클립 ${CLEN}초 · 필요 ${NEED}초) — 끝이 잘립니다" >&2
    fi
```

- [ ] **Step 5: 실물로 되감기가 사라졌는지 본다**

다줄 컷이 있는 편을 다시 합성하고, 그 컷 구간의 프레임 해시를 세어 **반복이 없는지** 본다.

```bash
E=~/dev/little-tale-marketing/output/drafts/2026-08-26-위험한물건
cp "$E/reel.mp4" "/tmp/lt-before-$$.mp4"
./scripts/compose-reel-v2.sh "$E"
python3 - "$E/reel.mp4" "/tmp/lt-before-$$.mp4" <<'PY'
import hashlib, subprocess, sys, collections
def hashes(p):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", p, "-vf", "fps=6,scale=48:85",
         "-f", "rawvideo", "-pix_fmt", "gray", "-"],
        capture_output=True).stdout
    n = 48 * 85
    return [hashlib.md5(raw[i:i + n]).hexdigest() for i in range(0, len(raw) - n + 1, n)]
for label, p in (("after", sys.argv[1]), ("before", sys.argv[2])):
    h = hashes(p)
    dup = sum(v - 1 for v in collections.Counter(h).values() if v > 1)
    print(f"{label:7s} 프레임 {len(h)} · 중복 {dup} ({100*dup/max(1,len(h)):.1f}%)")
PY
```

기대: **after 의 중복 비율이 before 보다 낮다.** 정지 카드(연구·착지·CTA)는 원래 중복이라
0 이 되지는 않는다 — 줄어드는 방향만 본다.

- [ ] **Step 6: 길이가 안 깨졌는지 본다**

```bash
ffprobe -v error -show_entries format=duration -of csv=p=0 "$E/reel.mp4"
ffprobe -v error -show_entries format=duration -of csv=p=0 "/tmp/lt-before-$$.mp4"
```

기대: 두 값이 **0.3초 안**에서 같다. 🔴 크게 갈리면 `slot_seconds` 로 옮기면서 자리가
바뀐 것이다 — `fit-to-voice.py <편> --dry` 로 컷별 값을 대조한다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/compose-reel-v2.sh scripts/compose-window.test.sh
git commit -m "$(printf '합성이 클립을 앞에서 뒤로 한 번만 지나간다 (되감기 제거)\n\n줄마다 CLEN-SEC 으로 꼬리를 되감던 것을 컷 단위 시작점 + 줄 누적\n오프셋으로 바꿨다 — 실측 42/90 컷이 같은 꼬리를 두세 번 틀고 있었다.\n같이: 줄 자리를 fit-to-voice.slot_seconds 로 통일 (합성은 상수 0.12 로\n따로 재고 있었다 — 컷당 최대 0.24초 어긋남).\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 7: 게이트 — S38 가용길이 · S40 연출 상한

**Files:**
- Modify: `scripts/check-storyboard.py:292` (`CLIP_SEC`) · `:335` (`CUT_MAX_SEC_VOICED`) · `:1599-1655` (S38) · `:2051-2065` (`clipFrom`)

**Interfaces:**
- Consumes: `clips/.clip-plan.json` (`cuts[].dur`)
- Produces: 없음 (게이트다)

- [ ] **Step 1: 상수를 고친다**

`CUT_MAX_SEC, CUT_MAX_SEC_VOICED = 4.5, 5.04` 를 아래로 바꾼다.

```python
# 🔴 **기술 상한과 연출 상한을 갈랐다** (2026-08-28 · 사용자 확정 · ADR-0132).
#    5.04 는 «Kling 클립이 5초짜리 하나뿐»이라는 **기술** 전제였는데, 그 전제가 틀렸다 —
#    Kling 은 3~15초를 준다(실측). 그래도 «한 화면이 오래 멈춰 있다»는 리텐션 위험은
#    남으므로 그쪽만 규칙으로 남긴다. 실측 p95 가 3.80초라 6.0 은 평소에 안 걸린다.
#    넘기려면 `meta.overLength` 에 이유를 적는다 (S47·S66 과 같은 장치).
CUT_MAX_SEC, CUT_MAX_SEC_VOICED = 4.5, 6.0
```

`CLIP_SEC = 5.04` 는 **그대로 둔다** — 계획도 클립 파일도 없는 재고 편의 폴백이다.
주석 한 줄을 위에 붙인다:

```python
# 🔴 이제 **폴백일 뿐이다** (ADR-0132). 실제 가용 길이는 클립 파일 → 계획 → 이 값 순으로 찾는다.
```

- [ ] **Step 2: S38 의 가용길이 출처를 고친다**

`_cp = os.path.join(folder, "clips", f"v-{c.get('n')}.mp4")` 부터 `_clip = CLIP_SEC` 까지의
블록을 아래로 교체한다.

```python
        # 🔴 **이름이 틀려 이 검사가 한 번도 안 돌았다** (2026-08-28 실측).
        #    여기는 `v-{n}.mp4` 를 찾는데 굽는 쪽은 `cut{n}.raw.mp4` · 합성은
        #    `cut{n}.mp4` 다. 파일이 없으니 늘 상수로 조용히 떨어졌다 — ADR-0097 이
        #    「상수가 아니라 파일을 잰다」로 심은 장치가 죽어 있었다 (CLAUDE.md §9).
        #    순서: 합성이 쓰는 파일 → 원본 → 계획 → 상수.
        _clip = None
        for _name in (f"cut{c.get('n')}.mp4", f"cut{c.get('n')}.raw.mp4"):
            _cp = os.path.join(folder, "clips", _name)
            if os.path.exists(_cp):
                try:
                    _clip = float(subprocess.run(
                        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
                         "-of", "csv=p=0", _cp],
                        capture_output=True, text=True).stdout.strip())
                    break
                except Exception:
                    _clip = None
        if _clip is None:
            _clip = _plan_dur.get(c.get("n"))
            if _clip is not None:
                _clip += 0.04      # Kling 은 5 를 요청하면 5.04 를 준다 (실측)
        if _clip is None:
            # 계획도 클립도 없다 — 신설일 이후 편이면 반려한다
            if not _plan_exempt:
                err.append(f"S38 컷{c.get('n')}: 클립 계획이 없다 — "
                           f"`python3 scripts/plan-clips.py {folder}` 를 먼저 돌려라 "
                           f"(ADR-0132: 계획 없이 굽지 않는다)")
                continue
            _clip = CLIP_SEC
```

같은 함수 안, `for c in cuts:` (S38 루프) **앞**에 계획을 한 번만 읽는 코드를 넣는다.

```python
    # 🔴 계획은 편마다 하나다 — 컷 루프 안에서 매번 열지 않는다
    _plan_dur = {}
    try:
        _pl = json.load(open(os.path.join(folder, "clips", ".clip-plan.json"), encoding="utf-8"))
        _plan_dur = {c["n"]: float(c["dur"]) for c in _pl.get("cuts", [])}
    except Exception:
        _plan_dur = {}
    # 🔴 **소급 적용 안 함** — 재고 편은 계획이 없다. RUNTIME_CUTOFF 와 같은 장치다.
    _plan_exempt = (_episode_date(folder) or PLAN_CUTOFF) < PLAN_CUTOFF
    if _plan_exempt and not _plan_dur:
        print(f"   ⏭ S38 — 이 편은 계획 신설일({PLAN_CUTOFF}) 이전이라 상수 {CLIP_SEC}초로 봅니다")
```

`RUNTIME_CUTOFF = date(2026, 8, 19)` 옆에 상수를 추가한다:

```python
PLAN_CUTOFF = date(2026, 8, 28)   # 🔴 이 날짜 이후 편만 클립 계획을 강제한다 (ADR-0132)
```

- [ ] **Step 3: `clipFrom` 검사가 계획을 보게 한다**

`elif cf + float(c.get("sec", 0) or 0) > CLIP_SEC + 0.05:` 줄과 그 아래 메시지를 바꾼다.

```python
        elif cf + float(c.get("sec", 0) or 0) > (_plan_dur.get(c.get("n"), CLIP_SEC)) + 0.09:
            err.append(f"S39 컷{c.get('n')}: clipFrom {cf} + {c.get('sec')}초 = "
                       f"{cf + float(c.get('sec', 0) or 0)}초 > 클립 "
                       f"{_plan_dur.get(c.get('n'), CLIP_SEC)}초 — "
                       f"clipFrom 을 줄이거나 계획을 다시 내라")
```

🔴 이 블록은 S38 루프와 **다른 함수**일 수 있다 — 그러면 `_plan_dur` 를 그 함수에서도
같은 방식으로 한 번 읽는다. 두 곳에 같은 코드가 생기면 모듈 최상단 근처에
`def _plan_durs(folder) -> dict` 하나를 두고 둘 다 부른다.

- [ ] **Step 4: 기존 테스트와 재고 편 전수**

```bash
./scripts/check-storyboard.test.sh
```

기대: PASS. 🔴 `5.04` 를 하드코딩해 «컷이 너무 길다»를 기대하던 케이스가 있으면 터진다 —
그 케이스의 기대값을 `6.0` 으로 고친다(연출 상한이 바뀐 게 이 태스크의 요점이다).

```bash
python3 - <<'PY'
import subprocess, sys, glob
bad = 0; seen = 0
for p in sorted(glob.glob("output/*/*/storyboard.json")):
    d = p.rsplit("/", 1)[0]; seen += 1
    r = subprocess.run(["python3", "scripts/check-storyboard.py", d],
                       capture_output=True, text=True)
    if r.returncode != 0:
        bad += 1; print(f"❌ {d}"); print(r.stdout[-800:])
print(f"— 편 {seen}개 · 실패 {bad}")
assert seen > 0, "0건 통과 금지 — 편을 하나도 못 찾았다"
PY
```

기대: 실패 편 수가 Task 3 Step 5 때와 **같거나 줄어야** 한다. 늘었으면 원인을 찾는다.

- [ ] **Step 5: 커밋**

```bash
git add scripts/check-storyboard.py
git commit -m "$(printf 'S38 가용길이는 계획·파일에서 · S40 연출 상한 6.0 (기술 상한과 분리)\n\nS38 이 clips/v-{n}.mp4 를 찾고 있었다 — 실제 이름은 cut{n}[.raw].mp4 라\n«파일을 잰다»(ADR-0097)가 한 번도 안 돌고 상수로 조용히 떨어졌다.\nS40 은 5.04(Kling 전제) → 6.0(연출) + meta.overLength 예외.\n계획 신설일(2026-08-28) 이전 편은 ⏭ 로 면제한다.\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 8: 실물 대조 · 계약 표 · 정지 그림 편

**Files:**
- Modify: `scripts/fit-to-voice.py:129` (클립 이름) · `scripts/ship-check.sh` (새 항목) · `scripts/check-harness.py` (CONTRACTS) · `scripts/stills-to-clips.sh:71,147,149,153,169`

**Interfaces:**
- Consumes: `clips/.clip-plan.json`
- Produces: 없음

- [ ] **Step 1: `fit-to-voice.py` 의 낡은 클립 이름을 고친다**

`clip = os.path.join(a.folder, "clips", f"v-{c['n']}.mp4")` 를 바꾼다.

```python
        # 🔴 이름이 틀려 있었다 (2026-08-28) — 굽는 쪽은 `cut{n}.raw.mp4`, 합성은
        #    `cut{n}.mp4` 다. `v-{n}.mp4` 는 어디에도 없어서 아래 «클립이 짧으면 숨을
        #    줄인다»가 한 번도 안 돌았다.
        clip = next((p for p in (os.path.join(a.folder, "clips", f"cut{c['n']}.mp4"),
                                 os.path.join(a.folder, "clips", f"cut{c['n']}.raw.mp4"))
                     if os.path.exists(p)), os.path.join(a.folder, "clips", "__none__"))
```

- [ ] **Step 2: `ship-check.sh` 에 «구운 클립 ↔ 계획» 대조를 넣는다**

`step "③-2 실물 길이·정지 (ADR-0032)"` **앞**에 새 단계를 넣는다.

```bash
step "③-1 클립 길이 ↔ 계획 (ADR-0132)"
if [ -f "$DIR/clips/.clip-plan.json" ]; then
  python3 - "$DIR" <<'PY' || FAIL=1
import json, os, subprocess, sys
d = sys.argv[1]
plan = json.load(open(os.path.join(d, "clips", ".clip-plan.json"), encoding="utf-8"))
bad = []
for c in plan["cuts"]:
    p = next((q for q in (os.path.join(d, "clips", f"cut{c['n']}.mp4"),
                          os.path.join(d, "clips", f"cut{c['n']}.raw.mp4"))
              if os.path.exists(q)), None)
    if not p:
        bad.append(f"컷{c['n']}: 클립이 없다"); continue
    got = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries",
                                "format=duration", "-of", "csv=p=0", p],
                               capture_output=True, text=True).stdout.strip() or 0)
    if abs(got - c["dur"]) > 0.2:
        bad.append(f"컷{c['n']}: 계획 {c['dur']}초인데 실물 {got:.2f}초")
    if got + 0.05 < c["need"]:
        bad.append(f"컷{c['n']}: 클립 {got:.2f}초 < 필요 {c['need']}초 — 끝이 잘린다")
for b in bad:
    print(f"   🔴 {b}")
sys.exit(1 if bad else 0)
PY
else
  echo "   ⏭ 클립 계획이 없는 편입니다 (계획 신설일 이전)"
fi
```

🔴 `FAIL=1` 은 이 파일이 실패를 모으는 방식이다 — 앞뒤 단계가 쓰는 변수 이름을 먼저
확인하고 **그 이름을 그대로** 쓴다(`grep -n 'FAIL' scripts/ship-check.sh | head`).

- [ ] **Step 3: `check-harness.py` CONTRACTS 에 한 줄**

`CONTRACTS = [` 목록에 항목을 추가한다.

```python
    {
        "art": "clips/.clip-plan.json",
        "writers": ["plan-clips.py"],
        "readers": ["gen-clips.sh", "check-storyboard.py", "ship-check.sh",
                    "stills-to-clips.sh"],
        "why": "컷마다 «몇 초를 굽나»의 계약 (ADR-0132). 2026-08-28 신설 — 전에는 "
               "`--duration 5` 하드코딩이라 구운 초의 53.4%를 버렸다. 쓰는 쪽이 "
               "사라지면 `gen-clips.sh` 가 «계획 없음»으로 크레딧을 안 태우고 죽으므로 "
               "조용히 틀릴 자리는 없다. 🔴 합성(compose-reel-v2.sh)은 **읽는 쪽이 "
               "아니다** — 창은 storyboard 와 클립 파일에서 나온다(낡을 자리를 줄였다).",
    },
```

- [ ] **Step 4: `stills-to-clips.sh` 가 컷별 길이를 쓴다**

`CLIP_SEC="${CLIP_SEC:-5.04}"` 아래에 계획 읽기를 넣는다.

```bash
# 🔴 **컷마다 길이가 다르다** (2026-08-28 · ADR-0132). 전에는 `CLIP_SEC` 이 환경변수라
#    **편 전체에 하나**였다 — 컷마다 다른 길이를 줄 방법이 없었다. 계획이 있으면
#    컷별 값을 쓰고, 밖에서 준 `CLIP_SEC` 은 그대로 이긴다(손잡이를 안 막는다).
PLANF="$D/clips/.clip-plan.json"
```

🔴 루프에는 이미 `csec`(그 컷의 `sec`) 이라는 **소문자** 변수가 있다 — 새로 넣는 것은
대문자 `CSEC`(굽을 초)다. 셸은 대소문자를 가리므로 충돌하지 않지만, 헷갈리면 안 된다.

컷 루프 안에서 `-t "$CLIP_SEC"` 를 쓰는 네 곳(147·149·153·169행)을 `-t "$CSEC"` 로 바꾸고,
루프 머리(`while IFS=$'\t' read -r n z0 z1 dir csec cimg; do` 바로 다음)에 넣는다.

```bash
    CSEC="$CLIP_SEC"
    if [ -z "${CLIP_SEC_SET:-}" ] && [ -f "$PLANF" ]; then
      CSEC=$(python3 -c "import json,sys
p=json.load(open(sys.argv[1])); n=int(sys.argv[2])
print(next((c['dur'] for c in p['cuts'] if c['n']==n), sys.argv[3]))" \
        "$PLANF" "$n" "$CLIP_SEC")
    fi
```

그리고 `CLIP_SEC="${CLIP_SEC:-5.04}"` 위에 «밖에서 줬는지»를 기억하는 줄을 넣는다.

```bash
# 🔴 `[ -n ... ] && VAR=1` 로 쓰면 안 된다 — 이 스크립트는 `set -e` 라
#    조건이 거짓일 때 **스크립트가 그 줄에서 죽는다**.
if [ -n "${CLIP_SEC:-}" ]; then CLIP_SEC_SET=1; else CLIP_SEC_SET=""; fi
```

- [ ] **Step 5: 하네스 검사를 통과시킨다**

```bash
python3 scripts/check-harness.py
```

기대: PASS. 🔴 `C1 clips/.clip-plan.json: ... 이 파일을 더 이상 쓰지 않는다` 가 나오면
읽는 쪽 스크립트에 그 문자열이 실제로 없는 것이다 — 위 편집이 빠진 파일을 찾는다.

- [ ] **Step 6: 정지 그림 편이 안 깨졌는지 본다**

```bash
E=~/dev/little-tale-marketing/output/drafts/2026-08-26-이미읽고있어요4
ls "$E/clips" >/dev/null 2>&1 && CLIP_SEC=4 ./scripts/stills-to-clips.sh "$E" --cut 0 && \
  ffprobe -v error -show_entries format=duration -of csv=p=0 "$E/clips/cut0.mp4"
```

기대: **4.0** — 밖에서 준 `CLIP_SEC` 이 계획을 이긴다(손잡이 유지).

- [ ] **Step 7: 커밋**

```bash
git add scripts/fit-to-voice.py scripts/ship-check.sh scripts/check-harness.py scripts/stills-to-clips.sh
git commit -m "$(printf '실물 대조 게이트 + 계약 표 + 정지 그림 편 컷별 길이\n\nship-check 가 구운 클립 길이를 계획과 대조한다(±0.2). fit-to-voice 의\n낡은 클립 이름(v-{n}.mp4)을 고쳤다 — 그 경로도 한 번도 안 돌고 있었다.\nstills-to-clips 는 편 단위 CLIP_SEC 대신 컷별 계획값을 쓴다.\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 9: 문서 — ADR · 하네스 순서 · 비용표

**Files:**
- Create: `docs/decisions/0132-clip-duration-from-dialogue.md`
- Modify: `.claude/skills/make-reel/SKILL.md` (규칙 ⑪ 순서 · 게이트 ① 승인표 · Phase 4·5)
- Modify: `docs/COST.md` (Kling 길이별 단가)

**Interfaces:**
- Consumes: Task 1 의 탐침 결과(실청구 크레딧)
- Produces: 없음

- [ ] **Step 1: ADR 을 쓴다**

`docs/decisions/0132-clip-duration-from-dialogue.md`. 다른 ADR 의 머리 형식을 먼저 본다
(`head -20 docs/decisions/0117-no-bgm-one-transition-sound.md`) 그리고 같은 형식으로 쓴다.
반드시 담을 것 다섯:

1. **결정**: 클립 길이는 컷마다 다르다(`clamp(ceil(need), 3, 15)`). 기술 상한(15)과
   연출 상한(6.0)을 가른다. 계획 없이 굽지 않는다.
2. **뒤집는 것**: ADR-0032 ③ 과 ADR-0097 이 선 «Kling 클립은 5.04초 하나»라는 전제.
   그 두 ADR 의 **판단은 유효**하고 전제만 갈음한다.
3. **근거 수치**(Task 1 탐침 결과 포함): 3~15초 · 1.75cr/초 견적 · 실청구(탐침값) ·
   낭비 53.4% · 사다리 −36.7% · 다줄 컷 42/90 · 컷 p95 3.80초.
4. **딸려 온 값 변화**: `CAP_WIDTH_VOICED` 19.4 → 24.8 (§7 그대로 옮긴다).
5. **미결**: `BY_SPEED[1.6]` 옛값(0.0799, 0.2550)과 재측정(0.1219, −0.1372)이 갈린다.
   1.6 을 실제로 쓰게 되는 날 `speech-rate.py --measure` 로 다시 재고 결정한다.

- [ ] **Step 2: `make-reel` SKILL.md 의 고정 순서를 고친다**

규칙 ⑪ 의 순서 줄을 바꾼다.

```
대본 → gen-voice-onetake.py → fit-to-voice.py → **plan-clips.py** → 그림(gen-scenes.sh)
     → gate-clips.sh → **gen-clips.sh** → render-reel-frames.sh → compose-reel-v2.sh
```

그 아래에 문단을 넣는다.

```markdown
🔴 **음성이 그림보다 앞이다** (2026-08-28 · ADR-0132). 컷마다 몇 초짜리 클립을 굽나는
`clips/.clip-plan.json` 이 정하고, 그 값은 **음성 실측**에서 나온다. 필요초를 모르는 채
굽던 시절엔 컷마다 5초를 굽고 **절반 이상을 버렸다**(실측 53.4%). 음성은 그림에
의존하지 않으므로 순서를 바꿔도 잃는 게 없다.
```

규칙 ⑪ 의 «컷이 클립(5초)보다 길어진다 → 합성이 1.25배까지 느리게» 줄은 **지운다** —
그 보정은 ADR-0032 ③ 이 이미 없앴고, 이제 컷이 클립보다 길어질 일도 없다.

- [ ] **Step 3: 게이트 ①-A 승인 시트에 계획 표를 넣는다**

`## 게이트 ①-A: 대본 승인` 절에 항목을 추가한다.

```markdown
🔴 **클립 계획 표를 같이 낸다** (2026-08-28 · ADR-0132) — 승인자가 «이 대본이 얼마나
드는지»를 승인 전에 본다. 크레딧이 나가기 전 마지막 0원 지점이다.

    python3 scripts/plan-clips.py output/drafts/{slug} --predict

컷이 연출 상한 6.0초를 넘으면 여기서 반려된다 — **대사를 줄이거나 컷을 쪼개는 건
지금이 제일 싸다**(그림·클립을 굽기 전이다).
```

- [ ] **Step 4: Phase 4·5 의 5초 전제를 고친다**

- Phase 5 의 «컷마다 5초·9:16 클립을 만든다» → «컷마다 **계획한 초**(3~15)로 9:16 클립을 만든다»
- Phase 5 의 «🔴 컷 `sec` 이 5초보다 짧으면 클립의 «어느 구간»을 쓸지가 연출이다» 문단을
  아래로 교체한다.

```markdown
- 🔴 **클립 길이 = 컷 길이다** (ADR-0132). 어느 구간을 쓸지 고민하던 자리가 사라졌다 —
  `plan-clips.py` 가 컷마다 `ceil(필요초)` 를 굽고, 합성은 클립을 **앞에서 뒤로 한 번**
  지나간다. 훅처럼 «0.5초에 사건»이 필요한 컷은 여전히 **시작 그림을 이미 움직이는
  자세로** 그린다 (LESSONS §2).
```

- Phase 5 의 «⚠️ 합성 스크립트는 아직 없다 — 1편은 수동 합성» 줄은 지운다
  (`compose-reel-v2.sh` 가 있다 — 낡은 문장이다).

- [ ] **Step 5: `docs/COST.md` 에 길이별 단가를 적는다**

기존 Kling 행 아래에 넣는다. **Task 1 탐침의 실청구 값**을 채운다.

```markdown
| **Kling 3.0 길이별** (9:16·`mode=pro`) | 견적 **1.75크레딧/초** 선형 · duration **3~15 정수**(1·2·20 거부) | `generate cost` 실측 2026-08-28 |
| → duration 3 / 5 / 7 / 10 | 견적 5.25 / 8.75 / 12.25 / 17.5 크레딧 | 같은 실측 |
| → 실청구 (duration 3) | (탐침값)크레딧 | 실청구 2026-08-28 (탐침) |
```

- [ ] **Step 6: 커밋**

```bash
git add docs/decisions/0132-clip-duration-from-dialogue.md .claude/skills/make-reel/SKILL.md docs/COST.md
git commit -m "$(printf 'ADR-0132 + 하네스 순서(음성이 그림보다 앞) + 길이별 단가\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>')"
```

---

## Task 10: 전수 검사 · 동시 실행 · 브랜치 마감

**Files:**
- Modify: 없음 (검증만). 필요하면 앞 태스크의 파일을 고친다.

**Interfaces:**
- Consumes: Task 1~9 전부

- [ ] **Step 1: 테스트 전수**

```bash
./scripts/run-tests.sh
```

기대: 전부 통과. 🔴 «찾은 게 0개»는 실패다 — 그 러너가 그렇게 만들어져 있다.

- [ ] **Step 2: 하네스 계약**

```bash
python3 scripts/check-harness.py
```

기대: PASS.

- [ ] **Step 3: 동시 실행 (CLAUDE.md §5 — 순차 실행은 못 잡는다)**

두 편을 **동시에** 계획해서 각자 자기 결과가 나오는지 본다.

```bash
T=$(mktemp -d "${TMPDIR:-/tmp}/lt-conc-$$-XXXXXX")
for k in A B; do
  mkdir -p "$T/$k/clips"
  python3 - "$T/$k" "$k" <<'PY'
import json, sys
d, k = sys.argv[1], sys.argv[2]
sec = 2.4 if k == "A" else 5.6
json.dump({"meta": {"voiced": True, "speaker": "child"},
           "cuts": [{"n": 0, "kind": "scene", "sec": sec, "voSec": [sec],
                     "vo": [f"{k} 편 대사"]}]},
          open(d + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
done
( python3 scripts/plan-clips.py "$T/A" >/dev/null & \
  python3 scripts/plan-clips.py "$T/B" >/dev/null & wait )
python3 -c "
import json
for k in 'AB':
    p = json.load(open('$T/'+k+'/clips/.clip-plan.json'))
    print(k, p['cuts'][0]['dur'], p['totals']['need'])"
rm -rf "$T"
```

기대: `A 3 2.4` · `B 6 5.6` — 서로 섞이지 않는다.

- [ ] **Step 4: 재고 편 전수 계약 검사**

```bash
python3 - <<'PY'
import subprocess, glob
bad = seen = 0
for p in sorted(glob.glob("output/*/*/storyboard.json")):
    d = p.rsplit("/", 1)[0]; seen += 1
    r = subprocess.run(["python3", "scripts/check-storyboard.py", d],
                       capture_output=True, text=True)
    if r.returncode != 0:
        bad += 1; print(f"❌ {d}")
print(f"— 편 {seen}개 · 실패 {bad}")
assert seen > 0, "0건 통과 금지"
PY
```

기대: Task 3 Step 5 때와 **같거나 적은** 실패 수.

- [ ] **Step 5: 스펙과 대조한다**

스펙의 D1~D8 과 G1~G6 을 한 줄씩 읽고 «어디서 구현됐나»를 확인한다.
빠진 게 있으면 그 자리에서 고친다.

- [ ] **Step 6: 브랜치를 끝낸다**

🔴 로컬 커밋은 «끝»이 아니다 (CLAUDE.md 절대룰 8).

```bash
./scripts/branch-finish.sh
```

---

## Task 11: 시범편 「부부싸움 중 아이의 속마음」

**이 태스크는 코드가 아니라 «새 시스템이 실제로 도는가»의 실물 확인이다.**
제작 자체는 `make-reel` 스킬의 게이트(사람 승인 ①·②)를 그대로 탄다 — 여기서는
**이 브랜치가 무엇을 검증해야 하는지**만 못 박는다.

- [ ] **Step 1: `make-reel` 로 시작한다**

```
Skill: make-reel
주제: 부부싸움 중 아이의 속마음
형식: F2 · 아이 대사만 · 연구 포함 · 짧게
형식 원본: output/drafts/2026-08-18-깜깜한방 (「밤에 무섭다는 아이의 진짜 이유」)
```

🔴 주제 순위의 유일한 근거는 실측 수요다 (`python3 scripts/rank-questions.py`) —
North Star 로 순위를 만들지 않는다. 연구는 게이트 ④(연구 근거)를 그대로 진다.

- [ ] **Step 2: 게이트 ①-A 에서 계획 표를 낸다**

```bash
python3 scripts/plan-clips.py output/drafts/{slug} --predict
```

승인 요청에 이 표를 첨부한다. 🔴 화자가 `child`(Zephyr @ 실효 1.40)라 표에 **실측이 없다** —
`voice-approx` 로 어림하고 경고가 뜬다. 그게 정상이다(굽는 값은 음성 실측이다).

- [ ] **Step 3: 음성을 굽고 계획을 확정한다**

```bash
python3 scripts/gen-voice-onetake.py output/drafts/{slug}
python3 scripts/fit-to-voice.py output/drafts/{slug}
python3 scripts/plan-clips.py output/drafts/{slug}
```

**예측 표와 실측 표를 나란히 놓고 사다리가 몇 칸 어긋났는지 적는다** — 이 수치가
`speech-rate.py` 를 다음에 재는 근거다.

- [ ] **Step 4: 굽고 검증한다**

```bash
./scripts/gate-clips.sh output/drafts/{slug}
./scripts/gen-clips.sh output/drafts/{slug} --cost     # 먼저 견적
./scripts/gen-clips.sh output/drafts/{slug} --cut 0    # 🔴 한 컷 먼저 (삽질 방지 ④)
```

컷 0 을 눈으로 보고 나서 나머지를 굽는다.

- [ ] **Step 5: 이 브랜치가 검증해야 하는 넷을 확인한다**

| 무엇 | 어떻게 | 기대 |
|---|---|---|
| 정수초가 실물로 나온다 | `ffprobe` 로 `clips/cut*.raw.mp4` 전부 | 계획 `dur` ±0.2 |
| 되감기가 없다 | Task 6 Step 5 의 프레임 해시 스크립트 | 다줄 컷 구간에 중복 프레임 없음 |
| 자막 폭 24.8 이 렌더에서 한 줄이다 | `python3 scripts/check-render.py --reel <폴더>` + 눈 | 두 줄로 안 꺾임 |
| 실청구가 견적×0.857 이다 | 굽기 전후 `higgsfield account status` | 계획 `actualCr` ±5% |

- [ ] **Step 6: 낭비를 재서 ADR 에 적는다**

```bash
python3 -c "
import json,sys
p=json.load(open('output/drafts/{slug}/clips/.clip-plan.json'))
t=p['totals']
print(f\"굽는 초 {t['dur']} · 쓴 초 {t['need']} · 낭비 {t['waste']}초({t['wastePct']}%) · 실청구 ≈{t['actualCr']}cr\")
print(f\"옛 방식이면: 굽는 초 {len(p['cuts'])*5.04:.1f} · 낭비 {len(p['cuts'])*5.04-t['need']:.1f}초\")"
```

이 두 줄을 ADR-0132 의 «시범편 실측» 절에 붙인다. **가설이 실물로 확인된 자리**다.

---

## Self-Review

**스펙 커버리지** — D1 Task 4 · D2 Task 4·7 · D3 Task 6 · D4 Task 4·8 · D5 Task 5·9 ·
D6 Task 4 · D7 Task 2·3 · D8 Task 8. G1 Task 7 · G2 Task 7 · G3 Task 4 · G4 Task 5 ·
G5 Task 8 · G6 Task 8. §7(딸린 값 변화) Task 3. §8(검증) Task 1·10·11. §11(시범편) Task 11.

**스펙에서 의도적으로 벗어난 곳 하나** — §6 G6 이 `compose-reel-v2.sh` 를 계획의 읽는 쪽으로
적었으나 **읽지 않는다**(이 문서 머리의 «스펙에서 바뀐 것 하나» 참고). Task 8 Step 3 의
CONTRACTS 주석에 그 이유를 남긴다.

**타입 일관성** — `ladder(float) -> int` · `offsets(list[float]) -> list[float]` ·
`slot_seconds(str, int, int, dict|None) -> float|None` · `rate(str|None, float) -> (float, float, str)` ·
`base(float) -> (float, float)` · `predict(str, str|None, float) -> float`.
계획 필드 이름은 전 태스크에서 `need`·`dur`·`waste`·`estCr`·`lines[].off`·`lines[].sec`·
`totals.*`·`voiceHash`·`scriptHash` 로 같다.
