#!/usr/bin/env bash
# 영문 **연구(선생님) 자막** 캘리브레이션 — `.frame.rc .cap`. 🔴 여기서 «잰» 숫자만
# `scripts/_locale_en.py` 에 들어간다 (절대룰 7).
#
# 왜 따로 있나: `calibrate-en-width.sh` 가 재는 것은 **연기 자막**(`.frame.s:not(.rc) .cap`)이다.
#   연구 자막은 **다른 표면**이다 — 형광펜 상자가 없어 «잉크»를 재고(`.ci` 패딩은
#   `:not(.rc)` 에만 걸린다), 아랫변이 bottom 15% 라 더 아래다. 그래서 상수도 값도 따로다.
#
# 🔴 **계단 대본에는 연구 카드를 안 넣는다** (2026-09-02 실측으로 배운 것).
#   `meta.research` 를 넣으면 카드·선생님·라벨이 y528~1440 을 채우는데, 자막이 세 줄이 되면
#   **맨 위 줄이 그 덩어리에 붙어** 알파 띠가 하나로 병합된다. 그 상태로 세면 3줄이 2줄로,
#   4줄이 2줄로 잡힌다(실제로 첫 측정에서 가중폭 53.6 짜리가 «2줄»로 나왔다).
#   자막 «물리»(자면·상자·줄높이·아랫변)는 카드와 무관하므로 카드를 빼고 잰다.
#   카드가 낀 상태에서 게이트가 무엇을 보는지는 **아래 ④ 가드 증명**이 따로 본다.
#
# 무엇을 하나
#   ① 영문 연구 계단 대본(`meta.lang="en"` · `cuts[].rcard`)을 **실제 렌더 경로**로 굽는다.
#   ② `meta.lang="ko"` 대조판과 견준다. «다르다»에서 멈추지 않고 잰 폭을 woff2 의 hmtx
#      전진폭과 맞춰 «en=Quicksand / ko=Jua» 를 **양성 확인**한다 — «다르다»만 보면
#      폰트가 404 로 떨어져 시스템 폰트가 그려져도 통과한다.
#   ③ 잰다: 1줄 높이·아랫변(`CAP_H1_RC`·`CAP_BOTTOM_RC`) · 2줄 높이(`CAP_H_MAX_RC` 를 그
#      사이에 놓는다) · 가중폭이 몇 줄로 앉나(연구 폭 상한 `CAP_WIDTH_MAX×2` 검증).
#   ④ **가드 증명** — ③ 에서 «세 줄»로 **잰** 자막을 골라 연구 카드까지 얹어 다시 굽고,
#      `check-render.py` 가 실제로 **반려하는지** 본다. 안 걸리는 가드는 없는 가드보다 나쁘다.
#      🔴 자막을 손으로 고르지 않는다 — 「이 정도면 세 줄이겠지」가 2줄이면 증명이 헛돈다
#      (실측: 가중폭 31.2 짜리 평범한 문장이 **두 줄**이었다).
#
# 사용법: ./scripts/calibrate-en-rc.sh [--analyze-only] <작업폴더>
#   렌더 산출물이 쌓이므로 **레포 밖 임시 폴더**를 써라 (git status 를 더럽히지 않는다).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
. scripts/_resolve-py.sh          # $PY = PIL·numpy·fontTools 가진 파이썬

ONLY=0
if [ "${1:-}" = "--analyze-only" ]; then ONLY=1; shift; fi
WORK="${1:?사용법: calibrate-en-rc.sh [--analyze-only] <작업폴더>}"
mkdir -p "$WORK"; WORK="$(cd "$WORK" && pwd)"
case "$WORK" in "$ROOT"/*) echo "⚠️  작업폴더가 레포 안이다 ($WORK) — git status 가 더러워진다";; esac

if [ "$ONLY" = "0" ]; then
echo "▶ 1/5 연구 계단 대본을 만든다  ($WORK)"
"$PY" - "$WORK" "$ROOT" <<'PYGEN'
import json, os, re, sys
from fontTools.ttLib import TTFont
from PIL import Image

WORK, ROOT = sys.argv[1], sys.argv[2]
CQW = 1080 / 100.0
px = lambda c: c * CQW

def _css(path):
    s = open(os.path.join(ROOT, path), encoding="utf-8").read()
    return re.sub(r"/\*.*?\*/", "", s, flags=re.S)     # 주석 안 중괄호에 안 걸리게

# 🔴 **자면 크기를 CSS 에서 읽는다 — 베껴 적지 않는다.** 여기와 CSS 가 갈리면 «잰 폭»과
#    «예측 폭»이 통째로 어긋나 자면 대조(②)가 엉뚱하게 죽는다.
def _rc_cqw():
    m = re.search(r'html\[lang="en"\][^{}]*\.frame\.rc\s+\.cap\s*\{[^}]*font-size:\s*([0-9.]+)cqw',
                  _css("brand/reel-frame-en.css"))
    if not m:
        raise SystemExit("❌ brand/reel-frame-en.css 에 `.frame.rc .cap` 자면 규칙이 없다 — "
                         "이 스크립트는 그 규칙을 재려고 있다")
    return float(m.group(1))
def _base_cap_cqw():
    m = re.search(r"\.cap\s*\{[^}]*font-size:\s*([0-9.]+)cqw", _css("brand/reel-frame.css"))
    if not m:
        raise SystemExit("❌ brand/reel-frame.css 에서 `.cap` 자면 크기를 못 찾았다")
    return float(m.group(1))

RC_CQW, KO_CQW = _rc_cqw(), _base_cap_cqw()
RC_FS, KO_FS = px(RC_CQW), px(KO_CQW)
# 🔴 **연구 자막에는 `.ci` 패딩이 없다** — 형광펜(padding 0.4/2.2cqw)은
#    `.frame.s:not(.rc) .cap .ci` 에만 걸린다(brand/reel-frame.css 실측). 그래서 가용폭이
#    연기 자막(859.7px)보다 넓다. 이 전제는 아래 «꺾임 계단»이 픽셀로 검증한다.
CAP_BOX = 1080 * 0.84
RC_AVAIL = CAP_BOX

def advances(path):
    f = TTFont(os.path.join(ROOT, path)); upm = f["head"].unitsPerEm
    hm, cm = f["hmtx"].metrics, f.getBestCmap()
    def adv(ch):
        g = cm.get(ord(ch))
        if g is None:
            raise SystemExit(f"❌ {path} 에 글리프가 없다: {ch!r}")
        return hm[g][0] / upm
    return adv

QS, JUA = advances("brand/fonts/Quicksand-400.woff2"), advances("brand/fonts/Jua-400.woff2")
emq = lambda s: sum(QS(c) for c in s)
emj = lambda s: sum(JUA(c) for c in s)
kow = lambda s: sum(0.35 if c.isspace() else 0.55 for c in s)   # = check-storyboard.cap_width

# 템플릿 `brCap` 상한을 **읽어 온다** (베끼면 갈린다)
BRCAP = float(re.search(r"capW\(str\) <= ([0-9.]+)",
                        open(os.path.join(ROOT, "brand/templates/reel-frame.html"),
                             encoding="utf-8").read()).group(1))

RULER_CH = "ilnmo"
def ruler(base, target_px, fs, adv_em):
    s = base
    while True:
        cur = abs(adv_em(s) * fs - target_px)
        d, best = min((abs(adv_em(s + c) * fs - target_px), s + c) for c in RULER_CH)
        if d >= cur:
            return s
        s = best
def wide_base(target_px, fs):
    b = "mm"
    while emq(b + "m") * fs <= target_px:
        b += "m" if len(b.replace(" ", "")) % 5 else " m"
    return b + " "

# ── ① 한 줄 코퍼스 — 실제 연구 자막처럼 생긴 짧은 줄 (전부 brCap 아래) ────────────
#    🔴 내림글자(g·p·y)가 있는 줄과 없는 줄을 **일부러 섞는다** — 라틴은 그 둘의 잉크
#       아랫변·높이가 갈린다(한글 정폭에는 없던 산포). 상수는 그 두 극단의 가운데다.
CORPUS = [
    "They watched fifty kids.",     # y 내림
    "Nine out of ten times.",
    "One in four attempts.",
    "Five months of tape.",         # p 내림
    "No adult stepped in.",         # p 내림
    "The kids said yes.",           # y 내림
    "It was not a rule.",           # 내림 없음
    "Words came second.",           # 내림 없음
    "Playing beside them.",         # y·g 내림
    "The teacher said no.",         # 내림 없음
]
for s in CORPUS:
    assert kow(s) <= BRCAP - 0.1, (s, kow(s))

# ── ② 눈금자 — 자면 확인(한 글자 차이) + CSS 꺾임 계단 ─────────────────────────
RULER_BASE = wide_base(RC_AVAIL - 95, RC_FS)
assert kow(RULER_BASE) <= BRCAP - 0.1, ("눈금자 기준칸이 brCap 을 넘는다", kow(RULER_BASE))

steps = [{"kind": "corpus", "text": s} for s in CORPUS]
steps.append({"kind": "ruler", "text": RULER_BASE})
for c in RULER_CH:
    steps.append({"kind": "ruler", "text": RULER_BASE + c})
for d in (-40, -22, -10, -2, 6, 18, 40):
    steps.append({"kind": "ruler", "text": ruler(RULER_BASE, RC_AVAIL + d, RC_FS, emq)})

# ── ③ 여러 줄 계단 — 가중폭이 몇 줄로 앉나 ────────────────────────────────────
#    🔴 brCap 이 가중폭 13.5 초과를 **두 조각**으로 쪼갠다. 그 반쪽이 CSS 한 줄을 넘으면
#       비로소 세 줄이 된다. 그래서 «몇 줄이 되나»는 가중폭의 함수고, 그 전이 지점이
#       연구 폭 상한(`CAP_WIDTH_MAX × 2`)이 유효한지의 답이다.
#    🔴 «평균»이 아니라 **«가장 넓게 나오는 쪽»**으로 잡는다 — 라틴 낱자 폭이 0.21~0.93em
#       로 흩어져서 가중폭이 같아도 픽셀이 흔들린다. 그래서 넓은 낱말 판을 같이 돌린다.
NORMAL_POOL = ["they", "watched", "the", "children", "for", "five", "months", "and",
               "counted", "every", "time", "a", "kid", "asked", "to", "join", "in"]
WIDE_POOL = ["Wow", "Mom", "moved", "warm", "room", "woke", "whom", "mommy", "wood"]
def build(target, pool):
    s, i = "", 0
    while True:
        t = (s + " " + pool[i % len(pool)]).strip()
        if kow(t + ".") > target:
            break
        s, i = t, i + 1
    return (s[:1].upper() + s[1:] + ".") if s else "."
MULTI_TARGETS = (24.0, 26.0, 26.8, 28.0, 30.0, 32.0)
for t in MULTI_TARGETS:
    steps.append({"kind": "multi-normal", "text": build(t, NORMAL_POOL)})
    steps.append({"kind": "multi-wide", "text": build(t, WIDE_POOL)})
# 🔴 파일럿 실물 — 7.4cqw 에서 세 줄로 앉아 연구 카드를 덮은 그 줄이다
steps.append({"kind": "multi-real", "text": "But when a child sits beside them and joins in,"})

# ── ④ 탐침 — «영문 경로로 구워졌나» ──────────────────────────────────────────────
longword = "Supercalifragilistic"
while emq(longword) * RC_FS < CAP_BOX * 1.35:
    longword += "expialidocious"[len(longword) % 14]
steps.append({"kind": "probe-longword", "text": longword})
steps.append({"kind": "probe-ref", "text": "The kids said yes."})

for st in steps:
    st["ko_model"] = round(kow(st["text"]), 3)
    st["px_quicksand"] = round(emq(st["text"]) * RC_FS, 2)        # en 프레임 자면
    st["px_jua"] = round(emj(st["text"]) * RC_FS, 2)              # en 프레임 자면 (대조군)
    st["px_jua_ko"] = round(emj(st["text"]) * KO_FS, 2)           # ko 프레임 자면
    st["px_quicksand_ko"] = round(emq(st["text"]) * KO_FS, 2)     # ko 프레임 자면 (대조군)
    st["brcap_fires"] = kow(st["text"]) > BRCAP

# ── 가드 증명용 연구 카드 — 대본은 **측정 뒤에** 짠다 (3/5 가 고른 자막으로) ─────
RESEARCH = {
    "journal": "Working Papers in Sociolinguistics 43, 1978",
    "q": "How does a kid\nget into a game?",
    "tiles": [{"v": "~50", "l": "children, two classes"},
              {"v": "5 months", "l": "of video recording"},
              {"v": "field", "l": "observation, no intervention"}],
    "bars": [{"name": "Walking up, standing near", "note": "nonverbal entry",
              "val": "25.7%", "pct": 26, "tone": "mute"},
             {"name": "Doing what they do", "note": "producing a variant", "val": "90%", "pct": 90}],
    "src": "Corsaro, W. A. · ERIC ED155923\nSuccess rate = the share of entry attempts the peers accepted.",
}
def scenes(folder, n):
    d = os.path.join(folder, "scenes"); os.makedirs(d, exist_ok=True)
    img = Image.new("RGB", (1080, 1920), (108, 120, 168))     # 🔴 자리표시 — 재는 건 글자다
    for i in range(n):
        img.save(os.path.join(d, f"cut{i}.png"))

def write(folder, sb):
    os.makedirs(folder, exist_ok=True)
    json.dump(sb, open(os.path.join(folder, "storyboard.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

def cut(n, text):
    return {"n": n, "kind": "scene", "sec": 2.0, "img": f"cut{n}.png",
            "rcard": True, "vo": [text]}

def meta(lang, card=False):
    m = {"title": "Research ladder", "format": "F1", "voiced": False, "lang": lang}
    if card:
        m["research"] = RESEARCH
    return m

cuts = [cut(i, st["text"]) for i, st in enumerate(steps)]
write(os.path.join(WORK, "rc-en"), {"meta": meta("en"), "cuts": cuts})
scenes(os.path.join(WORK, "rc-en"), len(cuts))

# 🔴 대조판 — **같은 `n`** 을 써야 f-{n}-0.png 끼리 곧장 견줄 수 있다.
KO_NS = list(range(4)) + [len(steps) - 2, len(steps) - 1]
write(os.path.join(WORK, "rc-ko"), {"meta": meta("ko"), "cuts": [cut(n, steps[n]["text"]) for n in KO_NS]})
scenes(os.path.join(WORK, "rc-ko"), len(steps))

json.dump({"geom": {"rc_cqw": RC_CQW, "rc_fs": RC_FS, "ko_cqw": KO_CQW, "ko_fs": KO_FS,
                    "cap_box": CAP_BOX, "rc_avail": RC_AVAIL},
           "brcap": BRCAP, "ruler_base": RULER_BASE,
           "adv": {c: QS(c) for c in RULER_CH + " "},
           "corpus": [{"text": s, "ko_model": round(kow(s), 4), "em_quicksand": round(emq(s), 5)}
                      for s in CORPUS],
           "steps": steps, "ko_ns": KO_NS, "research": RESEARCH},
          open(os.path.join(WORK, "plan.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"   연구 계단 {len(cuts)}컷(카드 없음) · 대조 {len(KO_NS)}컷 · "
      f"자면 {RC_CQW}cqw({RC_FS:.2f}px) · 가용 {RC_AVAIL:.1f}px")
PYGEN

echo "▶ 2/5 렌더 (실제 경로 · render-reel-frames.sh)"
render() {
  local d="$WORK/$1" before after new
  before="$(ls /tmp/lt-srv-*.log 2>/dev/null | sort || true)"
  FRAME_ALL=1 ./scripts/render-reel-frames.sh "$d" >"$WORK/render-$1.log" 2>&1 || {
    echo "❌ 렌더 실패: $1"; tail -30 "$WORK/render-$1.log"; exit 1; }
  after="$(ls /tmp/lt-srv-*.log 2>/dev/null | sort || true)"
  # 🔴 서버 로그는 trap 이 안 지운다 — **어떤 폰트를 실제로 받아갔는지**가 여기 남는다.
  new="$(comm -13 <(printf '%s\n' "$before") <(printf '%s\n' "$after") | grep -v '^$' || true)"
  if [ -n "$new" ]; then cat $new > "$WORK/srv-$1.log"; rm -f $new; else : > "$WORK/srv-$1.log"; fi
  echo "   ✓ $1  ($(ls "$d/frames"/f-*.png 2>/dev/null | wc -l | tr -d ' ') 장)"
}
for f in rc-en rc-ko; do render "$f"; done
else
  echo "▶ --analyze-only — 이미 구운 프레임으로 측정만 다시 한다"
fi

echo "▶ 3/5 픽셀 측정"
"$PY" - "$WORK" "$ROOT" <<'PYAN'
import json, os, sys, hashlib
import numpy as np
from PIL import Image

WORK, ROOT = sys.argv[1], sys.argv[2]
P = json.load(open(os.path.join(WORK, "plan.json"), encoding="utf-8"))
G, steps = P["geom"], P["steps"]
ALPHA_ON = 200                          # = check-render.py ALPHA_ON
CAP_TOP_MIN_RC = 1104                   # = check-render.py
RC_STEP, KO_STEP = G["rc_fs"] * 1.34, G["ko_fs"] * 1.34    # .cap line-height
FAIL = []
frame = lambda folder, n: os.path.join(WORK, folder, "frames", f"f-{n}-0.png")

def groups_of(path):
    a = np.array(Image.open(path).convert("RGBA"))
    on = a[:, :, 3] >= ALPHA_ON
    rows = np.flatnonzero(on.any(axis=1))
    g, s, prev = [], int(rows[0]), int(rows[0])
    for r in rows[1:]:
        if r != prev + 1:
            g.append((s, prev)); s = int(r)
        prev = int(r)
    g.append((s, prev))
    return on, g

def cap(folder, i):
    """자막 잉크. 🔴 계단 대본은 **카드가 없어서** 자막 자리의 띠가 곧 «줄»이다 —
    줄 수를 높이 산수로 유추하지 않고 **띠 개수로 센다**(그게 이 대본을 카드 없이 굽는 이유다)."""
    on, g = groups_of(frame(folder, i))
    lines = [b for b in g if b[0] >= CAP_TOP_MIN_RC]
    if not lines:
        return None
    y0, y1 = lines[0][0], lines[-1][1]
    cols = np.flatnonzero(on[y0:y1 + 1].any(axis=0))
    wid = [int(np.flatnonzero(on[a:b + 1].any(axis=0))[-1] - np.flatnonzero(on[a:b + 1].any(axis=0))[0] + 1)
           for a, b in lines]
    return {"y0": y0, "y1": y1, "h": y1 - y0 + 1, "n": len(lines), "line_w": wid,
            "x0": int(cols[0]), "x1": int(cols[-1]), "w": int(cols[-1] - cols[0] + 1)}

by_kind = lambda k: [i for i, s in enumerate(steps) if s["kind"] == k]
idx_corpus, idx_ruler = by_kind("corpus"), by_kind("ruler")
ix = {s["kind"]: i for i, s in enumerate(steps) if s["kind"].startswith("probe")}
i_long, i_ref = ix["probe-longword"], ix["probe-ref"]

# ══ ① 영문 경로 증명 ══════════════════════════════════════════════════════════════
print("\n▶ 영문 경로 증명 — 이게 통과해야 아래 숫자가 의미가 없다면 쓰지 않는다")
srv = lambda n: open(os.path.join(WORK, f"srv-{n}.log"), encoding="utf-8", errors="replace").read()
srv_en, srv_ko = srv("rc-en"), srv("rc-ko")
q_en, q_ko = "Quicksand" in srv_en, "Quicksand" in srv_ko
j_ko = ("Jua" in srv_ko) or ("GowunDodum" in srv_ko)
print(f"   ① 서버가 실제로 내준 폰트 — en: Quicksand={q_en} / ko: Quicksand={q_ko}, Jua·Gowun={j_ko}")
if not q_en:
    FAIL.append("영문 렌더가 Quicksand woff2 를 한 번도 안 받아갔다 — 영문 CSS 가 안 걸렸다")
if q_ko:
    FAIL.append("한국어 렌더가 Quicksand 를 받아갔다 — 대조가 성립하지 않는다")

bl_en, bl_ko = cap("rc-en", i_long), cap("rc-ko", i_long)
print(f"   ② 긴 낱말 {len(steps[i_long]['text'])}자 (Quicksand 예측 {steps[i_long]['px_quicksand']:.0f}px · "
      f"상자 {G['cap_box']:.0f}px) — en {bl_en['n']}줄 / ko {bl_ko['n']}줄  "
      f"[en 폭 {bl_en['w']} · ko 폭 {bl_ko['w']}]")
if bl_en["n"] < 2:
    FAIL.append("`overflow-wrap:break-word` 가 안 걸렸다 — 그 선언은 reel-frame-en.css 에만 있다")
if bl_ko["n"] != 1:
    FAIL.append("한국어 대조판에서 긴 낱말이 꺾였다 — 한국어 경로가 달라졌다(회귀)")

h_en = hashlib.sha1(open(frame("rc-en", i_ref), "rb").read()).hexdigest()[:12]
h_ko = hashlib.sha1(open(frame("rc-ko", i_ref), "rb").read()).hexdigest()[:12]
print(f"   ③ 같은 자막, 다른 픽셀 — en {h_en} / ko {h_ko}")
if h_en == h_ko:
    FAIL.append("같은 자막의 en·ko 프레임이 바이트까지 같다 — 영문 경로를 안 탔다")

# 🔴 **양성 확인** — 잰 잉크 폭을 hmtx 전진폭과 맞춘다.
# 🔴 문턱을 **px 이 아니라 em 으로** 둔다. 남는 오차(글리프 좌우 여백 · 외곽선 · 커닝)는
#    전부 자면에 비례하는데, ko 프레임은 자면이 7.4cqw 라 같은 품질이어도 px 로는 더 크게
#    나온다 — px 문턱을 쓰면 «한국어가 Jua 와 안 맞는다»는 거짓 실패가 난다(2026-09-02 실측:
#    ko↔Jua 13.3px 이 12px 문턱에 걸렸는데 같은 값이 0.166em 이고 Quicksand 는 0.46em 였다).
def face_err_em(folder, idxs, key, fs):
    d = []
    for i in idxs:
        b = cap(folder, i)
        if b["n"] == 1:
            d.append(abs(b["w"] - steps[i][key]) / fs)
    return (sum(d) / len(d)) if d else 9e9
eq = face_err_em("rc-en", idx_corpus, "px_quicksand", G["rc_fs"])
ej = face_err_em("rc-en", idx_corpus, "px_jua", G["rc_fs"])
kj = face_err_em("rc-ko", P["ko_ns"][:4], "px_jua_ko", G["ko_fs"])
kq = face_err_em("rc-ko", P["ko_ns"][:4], "px_quicksand_ko", G["ko_fs"])
print(f"   ④ 자면 대조(|잉크−전진폭| 평균, em) — en: Quicksand {eq:.4f} / Jua {ej:.4f}"
      f"   ·   ko: Jua {kj:.4f} / Quicksand {kq:.4f}")
if not (eq < 0.25 and eq * 2 < ej):
    FAIL.append(f"영문 프레임이 Quicksand 전진폭과 안 맞는다 ({eq:.4f}em) — 폰트가 폴백일 수 있다")
if not (kj < 0.25 and kj * 2 < kq):
    FAIL.append(f"한국어 프레임이 Jua 전진폭과 안 맞는다 ({kj:.4f}em)")

if FAIL:
    print("\n❌ 영문 경로 증명 실패 — 측정값을 쓰지 마라")
    for f in FAIL:
        print("   -", f)
    sys.exit(1)
print("   ✅ 영문 연구 프레임은 Quicksand-400 · lang=en · overflow-wrap 해제 상태에서 나왔다")

# ══ ② 낱자 전진폭 — «한 글자 차이» ════════════════════════════════════════════════
print("\n▶ 낱자 전진폭 — 눈금자 계단의 «한 글자 차이»를 잰다 (외곽선 offset 이 상쇄된다)")
base_w = cap("rc-en", next(i for i in idx_ruler if steps[i]["text"] == P["ruler_base"]))["w"]
per_char = []
for i in idx_ruler:
    t = steps[i]["text"]
    b = cap("rc-en", i)
    if len(t) != len(P["ruler_base"]) + 1 or b["n"] != 1:
        continue
    ch = t[-1]
    got, want = b["w"] - base_w, (P["adv"][" "] + P["adv"][ch]) * G["rc_fs"]
    per_char.append((ch, got, want))
    print(f"   '{ch}'  잰 Δ {got:7.1f}px   hmtx 예측 {want:7.1f}px   차 {got-want:+.1f}px")
if len(per_char) < 3:
    print("❌ 한 글자 차이 단계가 셋 미만이다"); sys.exit(1)
d_max = max(abs(g - w) for _, g, w in per_char)
print(f"   → 낱자 단위까지 hmtx 와 일치한다 (최대 차 {d_max:.1f}px)")
if d_max > 6:
    print("❌ 낱자 전진폭이 hmtx 와 안 맞는다 — 자면이 예상과 다르다"); sys.exit(1)

# ══ ③ 한 줄 규격 — CAP_H1_RC · CAP_BOTTOM_RC ══════════════════════════════════════
print("\n▶ 한 줄 연구 자막 (%.1fcqw = %.2fpx · 줄높이 %.1fpx)" % (G["rc_cqw"], G["rc_fs"], RC_STEP))
ones = []
for i in idx_corpus:
    b = cap("rc-en", i)
    ones.append({"i": i, "text": steps[i]["text"], "n": b["n"], "h": b["h"], "y1": b["y1"], "w": b["w"]})
    print("   %d줄  h %3dpx  아랫변 y%-5d 폭 %4dpx  %s" % (b["n"], b["h"], b["y1"], b["w"], steps[i]["text"]))
if any(o["n"] != 1 for o in ones):
    print("❌ 코퍼스에 한 줄이 아닌 게 있다 — 계단이 틀렸다"); sys.exit(1)
# 눈금자 한 줄도 같이 본다 — 내림글자·대문자가 없는 극단이라 아랫변의 «아래쪽 끝»을 준다
r_ones = [cap("rc-en", i) for i in idx_ruler]
r_ones = [b for b in r_ones if b["n"] == 1]
H_LO, H_HI = min(o["h"] for o in ones), max(o["h"] for o in ones)
Y_LO = min([o["y1"] for o in ones] + [b["y1"] for b in r_ones])
Y_HI = max([o["y1"] for o in ones] + [b["y1"] for b in r_ones])
print(f"   → 1줄 높이 {H_LO}~{H_HI}px (문장 코퍼스)  ·  잉크 아랫변 y{Y_LO}~{Y_HI} (눈금자 포함)")
print(f"      제안: CAP_H1_RC = {round((H_LO + H_HI) / 2)}  ·  CAP_BOTTOM_RC = {round((Y_LO + Y_HI) / 2)}"
      f"   (양 끝이 CAP_TOL=12 안이어야 한다 — 지금 ±{max(abs(H_HI-round((H_LO+H_HI)/2)), abs(H_LO-round((H_LO+H_HI)/2)))}"
      f" · ±{max(abs(Y_HI-round((Y_LO+Y_HI)/2)), abs(Y_LO-round((Y_LO+Y_HI)/2)))})")

# ══ ④ 여러 줄 — CAP_H_MAX_RC 를 놓을 자리 + 연구 폭 상한 ══════════════════════════
print("\n▶ 여러 줄 계단 (brCap 상한 %.1f · 넘으면 템플릿이 <br> 를 박는다)" % P["brcap"])
multi = []
for i, st in enumerate(steps):
    if not st["kind"].startswith("multi"):
        continue
    b = cap("rc-en", i)
    multi.append({"i": i, "kind": st["kind"], "kow": st["ko_model"], "n": b["n"], "h": b["h"],
                  "y0": b["y0"], "y1": b["y1"], "line_w": b["line_w"], "text": st["text"]})
    print("   %-13s 가중폭 %5.2f → **%d줄**  h %3dpx (y%d~%d) 줄폭 %s  %s"
          % (st["kind"], st["ko_model"], b["n"], b["h"], b["y0"], b["y1"], b["line_w"], st["text"][:46]))
# 🔴 **2줄 최소는 눈금자까지 넣어 잡는다.** 눈금자는 대문자·내림글자가 없는 극단이라
#    두 줄이 문장보다 15px 낮게 나온다 — 가드는 그 극단 아래에 있어야 «두 줄»을 다 잡는다.
h2 = [m["h"] for m in multi if m["n"] == 2] + [b["h"] for b in (cap("rc-en", i) for i in idx_ruler)
                                               if b["n"] == 2]
h3 = [m["h"] for m in multi if m["n"] >= 3]
if not h2:
    print("❌ 두 줄 단계가 없다"); sys.exit(1)
print(f"   → 2줄 높이 {min(h2)}~{max(h2)}px (눈금자 포함)"
      + (f"  ·  3줄 이상 {min(h3)}~{max(h3)}px" if h3 else ""))
print(f"      제안: CAP_H_MAX_RC = {round((H_HI + min(h2)) / 2)}  "
      f"(1줄 최대 {H_HI} 와 2줄 최소 {min(h2)} 사이 — ko 의 140 이 75/185 사이인 것과 같은 자리)")

for pool in ("multi-normal", "multi-wide"):
    row = sorted([m for m in multi if m["kind"] == pool], key=lambda m: m["kow"])
    two = [m["kow"] for m in row if m["n"] <= 2]
    thr = [m["kow"] for m in row if m["n"] >= 3]
    print(f"   {pool}: 2줄 이하 최대 가중폭 {max(two) if two else '—'} · "
          f"3줄 최소 가중폭 {min(thr) if thr else '— (계단이 안 넘었다)'}")

# CSS 한 줄 가용폭 — 눈금자 꺾임 계단에서 직접 잰다
rl = sorted([{"pred": steps[i]["px_quicksand"], "n": cap("rc-en", i)["n"]} for i in idx_ruler],
            key=lambda r: r["pred"])
one_r = [r for r in rl if r["n"] == 1]
two_r = [r for r in rl if r["n"] >= 2]
if not two_r:
    print("❌ 눈금자가 CSS 꺾임을 못 넘었다"); sys.exit(1)
A_LO, A_HI = one_r[-1]["pred"], two_r[0]["pred"]
print(f"\n▶ CSS 한 줄 가용폭 A ∈ ({A_LO:.1f}, {A_HI:.1f}] px   (CSS 기하 {G['rc_avail']:.1f} — "
      f"`.ci` 패딩이 없다는 전제가 여기서 확인된다)")
ratios = [c["em_quicksand"] / c["ko_model"] for c in P["corpus"]]
R_MAX = max(ratios)
css_safe = float(np.floor(A_LO / (R_MAX * G["rc_fs"]) * 10) / 10)
print(f"   코퍼스 {len(ratios)}줄 em/가중폭 최대 {R_MAX:.4f} → CSS 한 줄 안전 가중폭 {css_safe:.1f} "
      f"· 두 줄이면 {css_safe*2:.1f}")

# ══ ⑤ 가드 대본 — «세 줄로 **잰**» 자막을 골라 연구 카드와 함께 다시 굽는다 ═══════
# 🔴 손으로 고르지 않는다. 「이 정도면 세 줄」이라는 짐작이 두 줄이면 가드 증명이 헛돈다.
one_txt = min(ones, key=lambda o: o["h"])["text"]
two_txt = next((m["text"] for m in multi if m["n"] == 2), None)
three = [m for m in multi if m["n"] >= 3]
if not three:
    print("❌ 계단에 세 줄이 된 자막이 없다 — 가드를 증명할 재료가 없다"); sys.exit(1)
three_txt = min(three, key=lambda m: m["n"])          # 딱 세 줄인 쪽을 고른다
guard = [{"lines": 1, "text": one_txt}, {"lines": 2, "text": two_txt},
         {"lines": three_txt["n"], "text": three_txt["text"]}]
json.dump({"research": P["research"], "guard": guard},
          open(os.path.join(WORK, "guard-plan.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=1)

json.dump({"h1": [H_LO, H_HI], "bottom": [Y_LO, Y_HI], "h2": [min(h2), max(h2)],
           "h3": ([min(h3), max(h3)] if h3 else None),
           "css_one_line_px": [A_LO, A_HI], "css_safe_weighted": css_safe, "r_max": R_MAX,
           "rc_cqw": G["rc_cqw"], "multi": multi, "ones": ones,
           "per_char_max_diff_px": d_max, "guard": guard,
           "face_err_em": {"en_quicksand": eq, "en_jua": ej, "ko_jua": kj, "ko_quicksand": kq}},
          open(os.path.join(WORK, "result-rc.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("\n✅ 측정 끝 — %s/result-rc.json" % WORK)
PYAN

echo ""
echo "▶ 4/5 가드 대본 — 측정이 «세 줄»로 잰 자막을 연구 카드와 함께 굽는다"
"$PY" - "$WORK" <<'PYGG'
import json, os, sys
from PIL import Image
WORK = sys.argv[1]
GP = json.load(open(os.path.join(WORK, "guard-plan.json"), encoding="utf-8"))
d = os.path.join(WORK, "guard-en"); os.makedirs(os.path.join(d, "scenes"), exist_ok=True)
img = Image.new("RGB", (1080, 1920), (108, 120, 168))
cuts = []
for i, g in enumerate(GP["guard"]):
    img.save(os.path.join(d, "scenes", f"cut{i}.png"))
    cuts.append({"n": i, "kind": "scene", "sec": 2.0, "img": f"cut{i}.png",
                 "rcard": True, "vo": [g["text"]]})
json.dump({"meta": {"title": "Research guard", "format": "F1", "voiced": False,
                    "lang": "en", "research": GP["research"]}, "cuts": cuts},
          open(os.path.join(d, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
for g in GP["guard"]:
    print(f"   {g['lines']}줄 (계단에서 잰 값): {g['text'][:66]!r}")
PYGG
FRAME_ALL=1 ./scripts/render-reel-frames.sh "$WORK/guard-en" >"$WORK/render-guard-en.log" 2>&1 || {
  echo "❌ 가드 렌더 실패"; tail -30 "$WORK/render-guard-en.log"; exit 1; }
echo "   ✓ guard-en ($(ls "$WORK/guard-en/frames"/f-*.png 2>/dev/null | wc -l | tr -d ' ') 장)"

echo ""
echo "▶ 5/5 가드가 실제로 걸리는가 — check-render.py --reel"
"$PY" - "$WORK" <<'PYG'
import json, os, sys
import numpy as np
from PIL import Image
WORK = sys.argv[1]
GP = json.load(open(os.path.join(WORK, "guard-plan.json"), encoding="utf-8"))
for i, g in enumerate(GP["guard"]):
    a = np.array(Image.open(os.path.join(WORK, "guard-en", "frames", f"f-{i}-0.png")).convert("RGBA"))
    on = a[:, :, 3] >= 200
    rows = np.flatnonzero(on.any(axis=1))
    b, s0, prev = [], int(rows[0]), int(rows[0])
    for r in rows[1:]:
        if r != prev + 1:
            b.append((s0, prev)); s0 = int(r)
        prev = int(r)
    b.append((s0, prev))
    # 🔴 게이트와 **같은 접기**로 잰다 (check-render: 앞 두 덩어리는 제목·카드, 나머지가 자막)
    capb = [x for x in b[2:] if x[0] >= 1104]
    h = (capb[-1][1] - capb[0][0] + 1) if capb else 0
    print(f"   f-{i}-0.png  실제 {g['lines']}줄 · 게이트가 재는 자막 높이 **{h}px** · 알파 덩어리 {b}")
PYG
python3 scripts/check-render.py --reel "$WORK/guard-en" 2>&1 | grep -E "R11-3|R11-5|❌|✅" || true
echo "   🔴 위에서 **세 줄 컷(f-2-0.png)이 R11-3 으로 반려**돼야 한다 — 안 걸리면 가드가 헛도는 것이다"
