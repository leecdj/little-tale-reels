#!/usr/bin/env bash
# 영문 자막 폭 캘리브레이션 — 계획 T6. 🔴 **여기서 «잰» 숫자만** `scripts/_locale_en.py` 에 들어간다.
#
# 왜 있나 (절대룰 7): `CAP_WIDTH_MAX=27.0` · `LABEL_WIDTH_MAX=15.0` · `BADGE_WIDTH_MAX=24` 는
#   전부 **Gowun Dodum/Jua 자면에서 픽셀로 잰 값**이다. 영문 프레임은 Quicksand 로 그려지므로
#   그대로 쓰면 무효다. 그럴듯한 값을 넣으면 자막이 조용히 두 줄로 꺾이고, 그건 «실패»가
#   아니라 **헛도는 검사**다 (CLAUDE.md §9 ③).
#
# 무엇을 하나
#   ① 영문 계단 대본(`meta.lang="en"` · `voiced:false`)을 만들고 **실제 렌더 경로**
#      (`render-reel-frames.sh`)로 굽는다 — 뷰 사본·`_apply_lang.py`·CSS 지문을 그대로 탄다.
#      장면 그림은 **단색 자리표시**다: 재는 건 글자지 그림이 아니다.
#   ② 나온 PNG 의 **알파 픽셀**에서 자막 상자의 «줄 수»와 «폭»을 잰다.
#   ③ 같은 컷을 `meta.lang="ko"` 로 한 번 더 굽고 **대조**한다. 같은 글자인데 픽셀이 같으면
#      영문 CSS 가 안 걸린 것이다(캐시가 낡았거나 `_apply_lang.py` 가 안 불렸거나) — 거기서 죽는다.
#      🔴 대조는 «다르다»에서 멈추지 않는다. 잰 폭을 **폰트 파일의 hmtx 전진폭**과 맞춰
#      «영문은 Quicksand-400, 한국어는 Jua-400» 을 **양성 확인**한다. «다르다»만 보면
#      Quicksand 가 404 로 떨어져 시스템 폰트로 그려져도 통과한다.
#   ④ 판 글귀(`.lst li .tx`)·연구 배지(`.evbadge`)도 각자 표면에서 같은 방식으로 잰다.
#
# 사용법: ./scripts/calibrate-en-width.sh <작업폴더>
#   렌더 산출물이 쌓이므로 **레포 밖 임시 폴더**를 써라 (git status 를 더럽히지 않는다).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
. scripts/_resolve-py.sh          # $PY = PIL·numpy·fontTools 가진 파이썬

ONLY=0
if [ "${1:-}" = "--analyze-only" ]; then ONLY=1; shift; fi
WORK="${1:?사용법: calibrate-en-width.sh [--analyze-only] <작업폴더>}"
mkdir -p "$WORK"; WORK="$(cd "$WORK" && pwd)"
case "$WORK" in "$ROOT"/*) echo "⚠️  작업폴더가 레포 안이다 ($WORK) — git status 가 더러워진다";; esac

if [ "$ONLY" = "0" ]; then
echo "▶ 1/3 계단 대본을 만든다  ($WORK)"
"$PY" - "$WORK" "$ROOT" <<'PYGEN'
import json, os, sys
from fontTools.ttLib import TTFont
from PIL import Image

WORK, ROOT = sys.argv[1], sys.argv[2]

# ── 화면 기하 (brand/reel-frame.css 에서 그대로 옮긴다 · 1cqw = 1080/100 px) ──────────
CQW = 1080 / 100.0
px = lambda c: c * CQW
# 🔴 **자면 크기를 CSS 에서 읽는다 — 베껴 적지 않는다** (2026-09-01 · ADR-0159).
#    영문 연기 자막은 `brand/reel-frame-en.css` 가 7.4 → 5.6cqw 로 덮는다. 여기 7.4 를
#    상수로 박아 두면 «잰 폭»과 «예측 폭»이 통째로 어긋나고, 아래 자면 대조(④)가
#    「폰트가 폴백일 수 있다」로 **엉뚱하게** 죽는다 (2026-09-01 에 실제로 그렇게 죽었다).
def _cap_cqw():
    import re as _re
    css = open(os.path.join(ROOT, "brand/reel-frame-en.css"), encoding="utf-8").read()
    css = _re.sub(r"/\*.*?\*/", "", css, flags=_re.S)          # 주석 안 중괄호에 안 걸리게
    m = _re.search(r'html\[lang="en"\][^{}]*\.cap\s*\{[^}]*font-size:\s*([0-9.]+)cqw', css)
    return float(m.group(1)) if m else 7.4                     # 덮는 규칙이 없으면 공유 N
def _ko_cap_cqw():
    import re as _re
    css = open(os.path.join(ROOT, "brand/reel-frame.css"), encoding="utf-8").read()
    css = _re.sub(r"/\*.*?\*/", "", css, flags=_re.S)
    m = _re.search(r"\.cap\s*\{[^}]*font-size:\s*([0-9.]+)cqw", css)
    if not m:
        raise SystemExit("❌ brand/reel-frame.css 에서 `.cap` 자면 크기를 못 찾았다")
    return float(m.group(1))
CAP_CQW, KO_CAP_CQW = _cap_cqw(), _ko_cap_cqw()
CAP_FS, CAP_BOX, CAP_CIPAD = px(CAP_CQW), 1080 * 0.84, 2 * px(2.2)   # .cap · max-width 84% · .ci 패딩(clone)
# 🔴 **대조판(ko)은 자면 크기가 다르다** — 영문 CSS 만 `.cap` 을 덮으므로 한국어 프레임은
#    공유 Ncqw 로 그려진다. 예측 폭을 en 자면으로 계산하면 «ko 가 Jua 와 안 맞는다» 라는
#    거짓 실패가 난다 (2026-09-01 실측). 자면마다 자기 크기로 잰다.
KO_CAP_FS = px(KO_CAP_CQW)
LST_FS, LST_W, LST_HPAD    = px(4.2), 1080 * 0.72, px(4.0)       # .lst li · 판 폭 72% · 좌우 패딩
LST_RMIN, LST_LIGAP        = px(3.2), px(2.2)                    # .r min-width · li gap
LST_LH, LST_VPAD, LST_VGAP = LST_FS * 1.3, px(3.2), px(1.8)      # 행 높이 · 판 상하 패딩 · 행 간격
BDG_FS, BDG_BOX, BDG_HPAD  = px(2.9), 1080 * 0.84, 2 * px(3.0)   # .evbadge · max-width 84% · 좌우 패딩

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
# 🔴 «한글 한 자» = 한국어 표의 단위다. `.cap` 은 --font-display(=Jua) 로 그려지므로
#    그 폰트의 한글 전진폭이 그 단위의 실체다 (검산은 분석기 주석에 있다).
HANGUL_EM = round(JUA("가"), 4)
emq = lambda s: sum(QS(c) for c in s)
emj = lambda s: sum(JUA(c) for c in s)
# `check-storyboard.cap_width` 의 저울 (= _locale_ko/_locale_en 의 CAP_W_*)
kow = lambda s: sum(0.35 if c.isspace() else 0.55 for c in s)

# 🔴 **템플릿이 먼저 끊는다.** brand/templates/reel-frame.html 의 `brCap` 은 가중 폭이
#    13.5 를 넘으면 <br> 를 직접 박는다(한국어 상수가 박혀 있다). 그 위쪽은 «CSS 자동
#    줄바꿈»이 아니라 «템플릿이 넣은 줄바꿈»이라 표면 측정이 안 된다 — 그래서 계단은
#    전부 13.5 아래에 둔다.
BRCAP_LIMIT = 13.5

# ── 실제 영문 자막처럼 생긴 코퍼스 (docs/EN-VOICE.md 어투 · 전부 brCap 아래) ─────────
CORPUS = [
    "He said no.", "She just found out.", "That is a new word.",
    "Nobody taught him that.", "Ask what happened next.", "The story is the point.",
    "He grabbed the marker.", "Why do they keep asking?", "It starts at age four.",
    "Give the ending back.", "Mom, look what I made.", "Do not correct it. Ask.",
    "It was not a lie.", "He is testing the rule.", "Wow, a whole moon room.",
    "Two minutes, then bed.", "You saw it too, right?", "The blue one moved.",
    "I still fit in it.", "Tell me the middle part.", "Her hands were shaking.",
    "That is imagination.", "He wanted to be first.", "So we made a new one.",
]
# 🔴 부동소수 여유 0.1 을 둔다 — brCap 의 capW 도 같은 덧셈이라 13.5 «정각»은 JS 에서
#    13.500000000000004 가 되어 상한을 **넘는다**(실제로 여기서 걸렸다).
for s in CORPUS:
    assert kow(s) <= BRCAP_LIMIT - 0.1, (s, kow(s))

# ── 눈금자 — «문장»이 아니라 자다. 픽셀 한 지점을 짚으려고 글자를 한 자씩 붙인다 ────
RULER_CH = "ilnmo"
def ruler(base, target_px, fs, adv_em):
    s = base
    while True:
        cur = abs(adv_em(s) * fs - target_px)
        d, best = min((abs(adv_em(s + c) * fs - target_px), s + c) for c in RULER_CH)
        if d >= cur:
            return s
        s = best

CAP_AVAIL = CAP_BOX - CAP_CIPAD          # 예측값 — 렌더가 확정한다
# 🔴 **눈금자를 «넓은 글자»로 짠다** (2026-09-01 · ADR-0159). 자면이 작아질수록 같은
#    픽셀을 채우는 데 드는 «가중 폭»이 커진다 — 5.6cqw 에서 좁은 글자로 상자(859.7px)를
#    채우려면 가중 폭 16 이 넘고, 그러면 `brCap` 이 13.5 에서 먼저 <br> 를 박는다.
#    그 순간 재고 있는 것이 «CSS 줄바꿈»이 아니라 «템플릿이 넣은 줄바꿈»으로 바뀌는데
#    **픽셀만 보면 구분이 안 된다** (CLAUDE.md §9 ③). m·w 는 전진폭이 가중치(0.55)보다
#    훨씬 넓어서 같은 픽셀을 훨씬 적은 가중 폭으로 채운다 — 그래서 눈금자가 성립한다.
# 🔴 **끝에 공백을 둔다.** HTML 이 끝 공백을 없애므로 기준 칸은 공백 없이 그려지고,
#    한 글자를 붙이면 «공백 + 그 글자»가 늘어난다 — 아래 낱자 검산이 그 전제로 잰다.
def wide_base(target_px):
    b = "mm"
    while emq(b + "m") * CAP_FS <= target_px:
        b += "m" if len(b.replace(" ", "")) % 5 else " m"
    return b + " "
RULER_BASE_CAP = wide_base(CAP_AVAIL - 95)
cap_steps = []
for i, s in enumerate(CORPUS[:12]):
    cap_steps.append({"kind": "corpus", "text": s})
# ① 낱자 눈금 — 기준 칸 + 한 글자씩 (자면 확인용). 예전엔 계단이 «우연히» 한 글자
#    차이가 되기를 기대했는데, 자면이 바뀌면 그 우연이 깨진다. 명시적으로 놓는다.
cap_steps.append({"kind": "ruler", "text": RULER_BASE_CAP,
                  "target_px": emq(RULER_BASE_CAP) * CAP_FS})
for c in RULER_CH:
    t = RULER_BASE_CAP + c
    cap_steps.append({"kind": "ruler", "text": t, "target_px": emq(t) * CAP_FS})
# ② 꺾임 계단 — 상자 가용폭 언저리
for d in (-40, -22, -10, -2, 6, 18, 40):
    t = ruler(RULER_BASE_CAP, CAP_AVAIL + d, CAP_FS, emq)
    cap_steps.append({"kind": "ruler", "text": t, "target_px": CAP_AVAIL + d})
# 🔴 탐침 둘 — 이게 «영문 경로로 구워졌나»를 판정한다
# 🔴 탐침 낱말은 **상자보다 확실히 길어야** 한다. 1차 실측에서 34자짜리
#    "Supercalifragilistic…" 은 Quicksand 로 868px 라 상자(907px)에 그냥 들어갔고,
#    그래서 «안 꺾였다»가 «overflow-wrap 이 안 걸렸다»와 구분되지 않았다.
longword = "Supercalifragilistic"
while emq(longword) * CAP_FS < CAP_BOX * 1.35:
    longword += "expialidocious"[len(longword) % 14]
cap_steps.append({"kind": "probe-longword", "text": longword})
cap_steps.append({"kind": "probe-ref", "text": "Nobody taught him that."})   # ko/en 픽셀 대조
assert len(cap_steps) == 27, len(cap_steps)
# 🔴 **계단 전부가 `brCap` 아래여야 한다** — 넘으면 템플릿이 <br> 를 박아 측정이 무효다.
#    긴 낱말 탐침은 공백이 없어 예외다: brCap 은 어절 경계에서만 끊으므로 낱말 하나는
#    손대지 못하고 그대로 돌려준다(템플릿 실측 — `words.length === 1` 이면 best 가 null).
for st in cap_steps:
    if " " in st["text"]:
        assert kow(st["text"]) <= BRCAP_LIMIT - 0.1, ("brCap 이 먼저 끊는다", st["text"], kow(st["text"]))

for st in cap_steps:
    st["ko_model"] = round(kow(st["text"]), 3)
    st["px_quicksand"] = round(emq(st["text"]) * CAP_FS, 2)        # en 프레임 자면
    st["px_jua"] = round(emj(st["text"]) * CAP_FS, 2)              # en 프레임 자면 (대조군)
    st["px_jua_ko"] = round(emj(st["text"]) * KO_CAP_FS, 2)        # ko 프레임 자면
    st["px_quicksand_ko"] = round(emq(st["text"]) * KO_CAP_FS, 2)  # ko 프레임 자면 (대조군)
    st["brcap_fires"] = kow(st["text"]) > BRCAP_LIMIT

# ── 판 글귀 계단 (.lst li .tx) ────────────────────────────────────────────────────
r_w = max(LST_RMIN, emj("1.") * LST_FS)          # 순번은 --font-display(=Jua) 그대로다
LST_AVAIL = LST_W - 2 * LST_HPAD - r_w - LST_LIGAP
lst_steps = []
for d in (-78, -40, -10, 22, 60):
    t = ruler("It fits in the ", LST_AVAIL + d, LST_FS, emq)
    lst_steps.append({"text": t, "target_px": LST_AVAIL + d,
                      "px_quicksand": round(emq(t) * LST_FS, 2), "ko_model": round(kow(t), 3)})

# ── 연구 배지 계단 (.evbadge · nowrap 이라 «꺾임»이 아니라 «상자 포화»로 잰다) ────────
BDG_AVAIL = BDG_BOX - BDG_HPAD
bdg_steps = []
for d in (-70, -8, 60):
    t = ruler("268 kids over ", BDG_AVAIL + d, BDG_FS, emq)
    bdg_steps.append({"text": t, "target_px": BDG_AVAIL + d,
                      "px_quicksand": round(emq(t) * BDG_FS, 2), "ko_model": round(kow(t), 3)})

# ── 대본 쓰기 ────────────────────────────────────────────────────────────────────
def scenes(folder, n):
    d = os.path.join(folder, "scenes"); os.makedirs(d, exist_ok=True)
    img = Image.new("RGB", (1080, 1920), (108, 120, 168))     # 🔴 자리표시 — 재는 건 글자다
    for i in range(n):
        img.save(os.path.join(d, f"cut{i}.png"))

def write(folder, sb):
    os.makedirs(folder, exist_ok=True)
    json.dump(sb, open(os.path.join(folder, "storyboard.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

def cut(n, text, **kw):
    c = {"n": n, "kind": "scene", "sec": 2.0, "img": f"cut{n}.png"}
    if text is not None:
        c["vo"] = [text]
    c.update(kw)
    return c

CAP_META = {"title": None, "format": "F1", "voiced": False}
def meta(lang, **kw):
    m = {k: v for k, v in CAP_META.items() if v is not None}
    m["lang"] = lang
    m.update(kw)
    return m

cap_cuts = [cut(i, st["text"]) for i, st in enumerate(cap_steps)]
write(os.path.join(WORK, "cap-en"), {"meta": meta("en"), "cuts": cap_cuts})
scenes(os.path.join(WORK, "cap-en"), len(cap_cuts))

# 🔴 대조판 — **같은 `n`** 을 써야 f-{n}-0.png 끼리 곧장 견줄 수 있다.
KO_NS = [0, 1, 2, 3, len(cap_steps) - 2, len(cap_steps) - 1]
write(os.path.join(WORK, "cap-ko"),
      {"meta": meta("ko"), "cuts": [cut(n, cap_steps[n]["text"]) for n in KO_NS]})
scenes(os.path.join(WORK, "cap-ko"), len(cap_steps))

# 판 — F3 + rank 컷 다섯. 마지막 컷은 **자막이 없다**(vo 없음): 판만 든 프레임이어야
#      판 높이로 «몇 행이 꺾였나»를 셀 수 있다.
lst_cuts = [cut(i, "Number %d." % (i + 1), rank=i + 1, label=st["text"])
            for i, st in enumerate(lst_steps)]
lst_cuts.append(cut(len(lst_steps), None))
write(os.path.join(WORK, "lst-en"),
      {"meta": meta("en", format="F3", listKind="list"), "cuts": lst_cuts})
scenes(os.path.join(WORK, "lst-en"), len(lst_cuts))

# 배지 — `meta.density.badge` 는 편당 하나라 계단이 대본 하나에 못 들어간다. 편을 나눈다.
CLAIM = "The blue one moved."
for i, st in enumerate(bdg_steps):
    f = os.path.join(WORK, f"bdg-{i}")
    write(f, {"meta": meta("en", density={"claim": CLAIM, "badge": st["text"]}),
              "cuts": [cut(0, CLAIM)]})
    scenes(f, 1)

json.dump({
    "geom": {"cap_cqw": CAP_CQW, "ko_cap_cqw": KO_CAP_CQW, "ko_cap_fs": KO_CAP_FS,
             "cap_fs": CAP_FS, "cap_box": CAP_BOX, "cap_cipad": CAP_CIPAD, "cap_avail": CAP_AVAIL,
             "lst_fs": LST_FS, "lst_avail": LST_AVAIL, "lst_r_w": r_w,
             "lst_hpad": LST_HPAD, "lst_ligap": LST_LIGAP,
             "lst_lh": LST_LH, "lst_vpad": LST_VPAD, "lst_vgap": LST_VGAP,
             "bdg_fs": BDG_FS, "bdg_box": BDG_BOX, "bdg_hpad": BDG_HPAD, "bdg_avail": BDG_AVAIL},
    "brcap_limit": BRCAP_LIMIT, "ruler_base": RULER_BASE_CAP, "hangul_em": HANGUL_EM,
    "adv": {c: QS(c) for c in RULER_CH + " "},
    "corpus_latin_em": round(sum(QS(c) for s_ in CORPUS for c in s_ if not c.isspace())
                             / sum(1 for s_ in CORPUS for c in s_ if not c.isspace()), 5),
    "cap": cap_steps, "ko_ns": KO_NS, "lst": lst_steps, "bdg": bdg_steps,
    "corpus": [{"text": s, "ko_model": round(kow(s), 4), "em_quicksand": round(emq(s), 5)}
               for s in CORPUS],
}, open(os.path.join(WORK, "plan.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"   자막 계단 {len(cap_cuts)}컷 · 대조 {len(KO_NS)}컷 · 판 {len(lst_cuts)}컷 · 배지 {len(bdg_steps)}편")
PYGEN

echo "▶ 2/3 렌더 (실제 경로 · render-reel-frames.sh)"
render() {                       # $1 = 대본 폴더 이름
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
for f in cap-en cap-ko lst-en bdg-0 bdg-1 bdg-2; do render "$f"; done
else
  echo "▶ --analyze-only — 이미 구운 프레임으로 측정만 다시 한다"
fi

echo "▶ 3/3 픽셀 측정"
"$PY" - "$WORK" "$ROOT" <<'PYAN'
import json, os, sys, hashlib
import numpy as np
from PIL import Image

WORK, ROOT = sys.argv[1], sys.argv[2]
P = json.load(open(os.path.join(WORK, "plan.json"), encoding="utf-8"))
G = P["geom"]
ALPHA_ON = 200                       # = check-render.py ALPHA_ON
CAP_STEP = G["cap_fs"] * 1.34        # .cap line-height (reel-frame.css)
KO_CAP_STEP = G["ko_cap_fs"] * 1.34  # 🔴 대조판은 자면이 다르다 — 줄 눈금도 다르다
LST_STEP = G["lst_lh"]               # .lst li line-height
FAIL = []

def bands(path, gapmin=6, alpha_min=ALPHA_ON):
    a = np.array(Image.open(path).convert("RGBA"))
    on = a[:, :, 3] >= alpha_min
    rows = np.flatnonzero(on.any(axis=1))
    if not len(rows):
        return []
    groups, start, prev = [], rows[0], rows[0]
    for r in rows[1:]:
        if r - prev > gapmin:
            groups.append((start, prev)); start = r
        prev = r
    groups.append((start, prev))
    out = []
    for ya, yb in groups:
        cols = np.flatnonzero(on[ya:yb + 1].any(axis=0))
        out.append({"y0": int(ya), "y1": int(yb), "h": int(yb - ya + 1),
                    "x0": int(cols[0]), "x1": int(cols[-1]), "w": int(cols[-1] - cols[0] + 1)})
    return out

frame = lambda folder, name: os.path.join(WORK, folder, "frames", f"f-{name}.png")

def cap_box(folder, i):
    """자막 «상자» 하나. 🔴 줄 수를 **띠 개수로 세지 않는다** — 형광펜(.ci) 은
    box-decoration-break:clone 이라 두 줄의 상자가 **맞붙어** 알파 띠가 하나로 붙는다
    (1차 실측에서 2줄 프레임이 전부 «1줄»로 세어졌다). 높이로 센다: 한 줄 높이 h1 에
    line-height 만큼씩 자란다."""
    bs = bands(frame(folder, f"{i}-0"))
    if not bs:
        return None
    b = max(bs, key=lambda x: x["h"])
    return b

def line_count(h, h1, step):
    n = round((h - h1) / step) + 1
    return n, abs((h - h1) - (n - 1) * step)

steps = P["cap"]
ix = {st["kind"]: i for i, st in enumerate(steps) if st["kind"].startswith("probe")}
i_long, i_ref = ix["probe-longword"], ix["probe-ref"]
idx_corpus = [i for i, st in enumerate(steps) if st["kind"] == "corpus"]
idx_ruler = [i for i, st in enumerate(steps) if st["kind"] == "ruler"]

# 한 줄 기준 높이 h1 = «제일 짧은 단계»의 상자 높이 (한 줄인 게 확실한 자리)
i_min_en = min(idx_corpus, key=lambda i: steps[i]["px_quicksand"])
H1_EN = cap_box("cap-en", i_min_en)["h"]
i_min_ko = min(P["ko_ns"][:4], key=lambda i: steps[i]["px_jua_ko"])
H1_KO = cap_box("cap-ko", i_min_ko)["h"]

# ══ ① 영문 경로 증명 ══════════════════════════════════════════════════════════════
print("\n▶ 영문 경로 증명 — 이게 통과해야 아래 숫자가 의미가 있다")
srv = lambda n: open(os.path.join(WORK, f"srv-{n}.log"), encoding="utf-8", errors="replace").read()
srv_en, srv_ko = srv("cap-en"), srv("cap-ko")
q_en, q_ko = "Quicksand" in srv_en, "Quicksand" in srv_ko
j_ko = ("Jua" in srv_ko) or ("GowunDodum" in srv_ko)
print(f"   ① 서버가 실제로 내준 폰트 — en: Quicksand={q_en} / ko: Quicksand={q_ko}, Jua·Gowun={j_ko}")
if not q_en:
    FAIL.append("영문 렌더가 Quicksand woff2 를 한 번도 안 받아갔다 — 영문 CSS 가 안 걸렸다")
if q_ko:
    FAIL.append("한국어 렌더가 Quicksand 를 받아갔다 — 대조가 성립하지 않는다")

bl_en, bl_ko = cap_box("cap-en", i_long), cap_box("cap-ko", i_long)
n_en, _ = line_count(bl_en["h"], H1_EN, CAP_STEP)
n_ko, _ = line_count(bl_ko["h"], H1_KO, KO_CAP_STEP)
print(f"   ② 긴 낱말 {len(steps[i_long]['text'])}자 (Quicksand 예측 {steps[i_long]['px_quicksand']:.0f}px · "
      f"상자 {G['cap_box']:.0f}px) — en {n_en}줄 / ko {n_ko}줄  "
      f"[en 폭 {bl_en['w']} · ko 폭 {bl_ko['w']}]")
if n_en < 2:
    FAIL.append("`overflow-wrap:break-word` 가 안 걸렸다 — 그 선언은 reel-frame-en.css 에만 있다")
if n_ko != 1:
    FAIL.append("한국어 대조판에서 긴 낱말이 꺾였다 — 한국어 경로가 달라졌다(회귀)")

h_en = hashlib.sha1(open(frame("cap-en", f"{i_ref}-0"), "rb").read()).hexdigest()[:12]
h_ko = hashlib.sha1(open(frame("cap-ko", f"{i_ref}-0"), "rb").read()).hexdigest()[:12]
print(f"   ③ 같은 자막, 다른 픽셀 — en {h_en} / ko {h_ko}")
if h_en == h_ko:
    FAIL.append("같은 자막의 en·ko 프레임이 바이트까지 같다 — 영문 경로를 안 탔다")

# 🔴 **양성 확인.** «다르다»만 보면 Quicksand 가 404 로 떨어져 시스템 폰트가 그려져도
#    통과한다. 잰 상자 폭을 woff2 의 hmtx 전진폭과 맞춘다 — 남는 오차는 커닝(GPOS)뿐이다.
def face_err(folder, idxs, h1, key, step=None):
    d = []
    for i in idxs:
        b = cap_box(folder, i)
        n, _ = line_count(b["h"], h1, step or CAP_STEP)
        if n == 1:
            d.append(b["w"] - (steps[i][key] + G["cap_cipad"]))
    return d
mad = lambda v: (sum(abs(x) for x in v) / len(v)) if v else 9e9
eq, ej = face_err("cap-en", idx_corpus, H1_EN, "px_quicksand"), face_err("cap-en", idx_corpus, H1_EN, "px_jua")
kq = face_err("cap-ko", P["ko_ns"][:4], H1_KO, "px_quicksand_ko", KO_CAP_STEP)
kj = face_err("cap-ko", P["ko_ns"][:4], H1_KO, "px_jua_ko", KO_CAP_STEP)
print(f"   ④ 자면 대조 — en: Quicksand {mad(eq):.2f}px / Jua {mad(ej):.2f}px"
      f"   ·   ko: Quicksand {mad(kq):.2f}px / Jua {mad(kj):.2f}px   (남는 오차 = 커닝)")
if not (mad(eq) < 12 and mad(eq) * 2 < mad(ej)):
    FAIL.append(f"영문 프레임이 Quicksand 전진폭과 안 맞는다 ({mad(eq):.2f}px) — 폰트가 폴백일 수 있다")
if not (mad(kj) < 12 and mad(kj) * 2 < mad(kq)):
    FAIL.append(f"한국어 프레임이 Jua 전진폭과 안 맞는다 ({mad(kj):.2f}px)")

print(f"   ⑤ 자막 상자 — en 한 줄 {H1_EN}px·아랫변 y{cap_box('cap-en', i_min_en)['y1']} / "
      f"ko 한 줄 {H1_KO}px·아랫변 y{cap_box('cap-ko', i_min_ko)['y1']}  "
      f"(check-render CAP_H1=91 · CAP_BOTTOM=1547 · CAP_TOL=12)")

if FAIL:
    print("\n❌ 영문 경로 증명 실패 — 측정값을 쓰지 마라")
    for f in FAIL:
        print("   -", f)
    sys.exit(1)
print("   ✅ 영문 프레임은 Quicksand-400 · lang=en · overflow-wrap 해제 상태에서 나왔다")

# ══ ② 자막 `.cap` — 한 줄 → 두 줄 전이 ════════════════════════════════════════════
print("\n▶ 자막 `.cap` 계단 (%.1fcqw = %.2fpx · 상자 84%% = %.1fpx · .ci 패딩 %.2fpx · 줄높이 %.1fpx)"
      % (G["cap_cqw"], G["cap_fs"], G["cap_box"], G["cap_cipad"], CAP_STEP))
rows = []
for i in idx_corpus + idx_ruler:
    st, b = steps[i], cap_box("cap-en", i)
    n, res = line_count(b["h"], H1_EN, CAP_STEP)
    if res > 10:
        print(f"❌ 컷{i} 상자 높이 {b['h']}px 가 줄 눈금에 안 맞는다 (잔차 {res:.1f}px)"); sys.exit(1)
    rows.append({"i": i, "text": st["text"], "kind": st["kind"], "lines": n, "box_h": b["h"],
                 "pill_px": b["w"], "text_px": (b["w"] - G["cap_cipad"]) if n == 1 else None,
                 "pred_px": st["px_quicksand"], "ko_model": st["ko_model"]})
rows.sort(key=lambda r: r["pred_px"])
print("   %8s %9s %5s %8s  %s" % ("예측px", "잰상자px", "줄", "가중폭", "자막"))
for r in rows:
    print("   %8.1f %9d %4d줄 %8.2f  %s" % (r["pred_px"], r["pill_px"], r["lines"], r["ko_model"], r["text"][:42]))

one = [r for r in rows if r["lines"] == 1]
two = [r for r in rows if r["lines"] >= 2]
if not two:
    print("❌ 두 줄이 된 단계가 없다 — 계단이 상한을 못 넘었다"); sys.exit(1)
# 커닝 보정 — 잰 값 / 예측 값 (한 줄짜리 전부). 두 줄짜리는 자연폭을 못 재므로 이걸로 환산한다.
KERN = sum(r["text_px"] / r["pred_px"] for r in one) / len(one)
first_two = min(two, key=lambda r: r["pred_px"])
last_one = max(one, key=lambda r: r["text_px"])
if any(r["pred_px"] > first_two["pred_px"] for r in one):
    print("❌ 한 줄/두 줄이 폭 순서로 안 갈린다 — 측정이 뒤섞였다"); sys.exit(1)
CAP_A_LO = last_one["text_px"]
CAP_A_HI = first_two["pred_px"] * KERN
print(f"\n   커닝 보정 {KERN:.4f} (잰 폭 / 전진폭 합)")
print(f"   한 줄 마지막 {CAP_A_LO:.1f}px  ·  두 줄 첫 {CAP_A_HI:.1f}px(보정)"
      f"   → 한 줄 가용폭 A ∈ ({CAP_A_LO:.1f}, {CAP_A_HI:.1f}]   (CSS 기하 {G['cap_avail']:.1f})")
print(f"   상자 높이: 1줄 {H1_EN}px · 2줄 {first_two['box_h']}px  → check-render CAP_H_MAX=145 가 2줄을 막는다")

# ══ ③ 가중치 — 낱자 폭을 «한 글자 차이»에서 곧장 잰다 ═════════════════════════
# 🔴 문장 뭉치로 최소제곱을 돌리면 **안 된다**(1차 시도에서 그렇게 했다가 공백 0.75em ·
#    라틴 0.38em 이라는 헛값이 나왔다). 영어 문장에서 «글자 수»와 «공백 수»는 거의 일차
#    종속이라 설계행렬이 병들고, 잔차가 29px 로 뜨는데도 «답»은 나온다 — CLAUDE.md §9 의
#    «안 터지고 조용히 틀리는» 자리 그대로다.
#    대신 눈금자 계단이 **한 글자씩** 자란다는 걸 쓴다: 이웃 두 단계의 잰 폭 차이가
#    곧 «공백+그 글자»의 전진폭이다. 그걸 woff2 의 hmtx 와 맞춰 자면을 확정한다.
print("\n▶ 낱자 전진폭 — 눈금자 계단의 «한 글자 차이»를 잰다")
base_row = next(r for r in rows if r["kind"] == "ruler" and r["text"] == P["ruler_base"])
per_char = []
for r in rows:
    if r["kind"] != "ruler" or r["lines"] != 1 or len(r["text"]) != len(P["ruler_base"]) + 1:
        continue
    ch = r["text"][-1]
    got = r["text_px"] - base_row["text_px"]          # 잰 값 = 공백 + 그 글자
    want = (P["adv"][" "] + P["adv"][ch]) * G["cap_fs"]
    per_char.append((ch, got, want))
    print(f"   '{ch}'  잰 Δ {got:7.1f}px   hmtx 예측 {want:7.1f}px   차 {got-want:+.1f}px")
if len(per_char) < 3:
    print("❌ 한 글자 차이 단계가 셋 미만이다 — 눈금자를 다시 놔야 한다"); sys.exit(1)
d_max = max(abs(g - w) for _, g, w in per_char)
print(f"   → 낱자 단위까지 hmtx 와 일치한다 (최대 차 {d_max:.1f}px) — 자면 확인 완료")
if d_max > 6:
    FAIL.append("낱자 전진폭이 hmtx 와 안 맞는다 — 자면이 예상과 다르다"); print("❌", FAIL[-1]); sys.exit(1)

# 🔴 `cap_width()` 의 단위는 «한글 한 자»다. Quicksand 에는 한글이 없으므로 **한국어 표와
#    같은 물리량**으로 고정한다: Jua 한글 전진폭 = 0.83em (woff2 실측). 그래야 27.0·13.5·15.0
#    과 같은 자로 읽힌다. 검산: ko 의 0.35 × 0.83 = 0.291em 인데 Jua 공백 실측이 0.30em,
#    0.55 × 0.83 = 0.457em 인데 Jua 소문자 평균이 0.480em — 한국어 표가 이 단위다.
HANGUL_EM = P["hangul_em"]
w_space_en = P["adv"][" "] / HANGUL_EM
w_latin_en = P["corpus_latin_em"] / HANGUL_EM
print(f"\n▶ 영문 가중치 (단위 = 한글 한 자 = Jua {HANGUL_EM}em · 한국어 표와 같은 자)")
print(f"   CAP_W_SPACE 실측 {w_space_en:.4f}  (지금 표 0.35)")
print(f"   CAP_W_LATIN 실측 {w_latin_en:.4f}  (지금 표 0.55 · 코퍼스 라틴 평균 {P['corpus_latin_em']:.4f}em)")

# 상한은 «가장 넓게 나오는 쪽»으로 잡는다 — 낱자 폭이 0.21~0.93em 로 흩어져서,
# 같은 가중폭이라도 실제 픽셀이 코퍼스 안에서 흔들린다.
ratios = [c["em_quicksand"] / c["ko_model"] for c in P["corpus"]]
R_MAX, R_MEAN, R_MIN = max(ratios), sum(ratios) / len(ratios), min(ratios)
print(f"   코퍼스 {len(ratios)}줄 · em/가중폭 — 평균 {R_MEAN:.4f} · 최대 {R_MAX:.4f} "
      f"(퍼짐 {(R_MIN/R_MEAN-1)*100:+.1f}%..{(R_MAX/R_MEAN-1)*100:+.1f}%)")

def cap_from(avail_px, fs, label):
    safe = np.floor(avail_px / (R_MAX * fs) * 10) / 10
    mean = avail_px / (R_MEAN * fs)
    print(f"   → {label}(안전) {safe:.1f}   [평균 기준 {mean:.2f} · 가용 {avail_px:.1f}px · 자면 {fs:.2f}px]")
    return {"safe": float(safe), "mean": round(float(mean), 2), "avail_px": round(float(avail_px), 1)}

CAPW = cap_from(CAP_A_LO, G["cap_fs"], "CAP_WIDTH_MAX(CSS 줄바꿈 기준)")
# 🔴 **자막에는 상한이 둘이고, 작은 쪽이 진짜다** (2026-09-01 · ADR-0159).
#    위 값은 «CSS 가 어디서 꺾나»다. 그런데 그보다 먼저 **템플릿 `brCap`** 이 가중 폭
#    13.5 에서 <br> 를 박는다(한국어 상수 · brand/templates/reel-frame.html:228 ·
#    언어 구분이 없다). 자면을 줄여 CSS 여유를 아무리 벌어도 이 선은 안 움직인다.
#    부동소수 여유 0.1 을 뺀다 — 같은 덧셈이 JS 에서 13.500000000000004 가 된다.
BRCAP_CEIL = round(P["brcap_limit"] - 0.1, 1)
CAPW["brcap_ceiling"] = BRCAP_CEIL
CAPW["css_safe"] = CAPW["safe"]
CAPW["safe"] = min(CAPW["safe"], BRCAP_CEIL)
print(f"   → 템플릿 brCap 천장 {BRCAP_CEIL}  ·  **CAP_WIDTH_MAX = {CAPW['safe']}** "
      f"(둘 중 작은 쪽 — {'템플릿' if BRCAP_CEIL <= CAPW['css_safe'] else 'CSS'} 이 먼저 끊는다)")
if CAPW["css_safe"] < BRCAP_CEIL:
    print(f"   🔺 자면이 아직 제약이다 — CSS 상한({CAPW['css_safe']})이 템플릿 천장({BRCAP_CEIL})보다 "
          f"낮다. `.cap` 을 더 줄이면 천장까지 쓸 수 있다 (ADR-0159 의 판단 기준)")

# ══ ④ 판 글귀 `.lst li .tx` ═══════════════════════════════════════════════════════
# 🔴 판 «전체 높이»의 산수로 꺾인 행을 세지 않는다 (1차 시도에서 잔차 12.3px 이 남았다 —
#    행 상자 높이가 CSS 산수와 딱 안 맞는다). 대신 픽셀에서 행을 직접 짚는다:
#    순번(`.r` 「1.」~「5.」)은 **절대 안 꺾이므로** 왼쪽 칸의 잉크 띠가 곧 행 다섯 개다.
#    그 행 구간 안에서 글귀 칸의 잉크 띠를 세면 그 행이 한 줄인지 두 줄인지가 나온다.
print("\n▶ 판 글귀 `.lst li .tx` (4.2cqw = %.2fpx · 판 72%% · 순번 칸 %.1fpx · 행높이 %.2fpx)"
      % (G["lst_fs"], G["lst_r_w"], LST_STEP))
lstf = frame("lst-en", "%d-0" % len(P["lst"]))
pb = [b for b in bands(lstf) if b["h"] > 200 and 600 < b["y0"] < 1300]
if len(pb) != 1:
    print("❌ 판을 한 덩어리로 못 찾았다:", pb); sys.exit(1)
panel = pb[0]
a = np.array(Image.open(lstf).convert("RGBA"))
# 판 배경은 흰색 알파 204. 그 위에 얹힌 글자는 불투명해서 알파가 올라간다 — 그게 잉크다.
ink = a[:, :, 3] >= 225
def ink_bands(x0, x1, y0, y1, gapmin=5):
    sub = ink[y0:y1 + 1, x0:x1 + 1]
    rr = np.flatnonzero(sub.any(axis=1))
    if not len(rr):
        return []
    g, s0, pv = [], rr[0], rr[0]
    for r in rr[1:]:
        if r - pv > gapmin:
            g.append((s0 + y0, pv + y0)); s0 = r
        pv = r
    g.append((s0 + y0, pv + y0))
    return g
rx0 = int(panel["x0"] + G["lst_hpad"]) - 6
rx1 = int(panel["x0"] + G["lst_hpad"] + G["lst_r_w"]) + 2
tx0 = rx1 + 6
rank_rows = ink_bands(rx0, rx1, panel["y0"], panel["y1"])
print(f"   판 x{panel['x0']}~{panel['x1']} y{panel['y0']}~{panel['y1']} (h {panel['h']}px) · "
      f"순번 칸 x{rx0}~{rx1} → 행 {len(rank_rows)}개")
if len(rank_rows) != 5:
    print("❌ 순번 잉크로 행 다섯 개를 못 짚었다:", rank_rows); sys.exit(1)
lst_lines = []
for k, (ya, _) in enumerate(rank_rows):
    yb = rank_rows[k + 1][0] - 8 if k + 1 < len(rank_rows) else panel["y1"]
    lb = ink_bands(tx0, panel["x1"], ya - 6, yb)
    lst_lines.append(len(lb))
for i, st in enumerate(P["lst"]):
    print("   %8.1fpx  %d줄  %s" % (st["px_quicksand"], lst_lines[i], st["text"][:42]))
if sorted(lst_lines) != lst_lines:
    print("❌ 판 계단이 폭 순서로 안 갈린다:", lst_lines); sys.exit(1)
one_l = [i for i, n in enumerate(lst_lines) if n == 1]
two_l = [i for i, n in enumerate(lst_lines) if n >= 2]
if not one_l or not two_l:
    print("❌ 판 계단이 한 줄→두 줄 경계를 못 넘었다"); sys.exit(1)
LST_A_LO = P["lst"][one_l[-1]]["px_quicksand"] * KERN
LST_A_HI = P["lst"][two_l[0]]["px_quicksand"] * KERN
print(f"   한 줄 가용폭 A ∈ ({LST_A_LO:.1f}, {LST_A_HI:.1f}]   (CSS 기하 {G['lst_avail']:.1f})")
LABW = cap_from(LST_A_LO, G["lst_fs"], "LABEL_WIDTH_MAX")

# ══ ⑤ 연구 배지 `.evbadge` — nowrap 이라 «꺾임»이 아니라 «상자 포화»로 잰다 ═══════
print("\n▶ 연구 배지 `.evbadge` (2.9cqw = %.2fpx · nowrap · max-width 84%%)" % G["bdg_fs"])
bw = []
for i, st in enumerate(P["bdg"]):
    bs = bands(frame("bdg-%d" % i, "0-0"))
    cand = [b for b in bs if 1250 < b["y1"] < 1400]
    if len(cand) != 1:
        print("❌ 배지 띠를 못 찾았다:", bs); sys.exit(1)
    b = cand[0]
    sat = b["w"] > G["bdg_box"] + 2
    bw.append({"text": st["text"], "pill_px": b["w"], "pred_px": st["px_quicksand"], "sat": bool(sat)})
    print("   글자 예측 %7.1fpx → 잰 pill %4dpx  %s  %s"
          % (st["px_quicksand"], b["w"], "포화(상자 한계)" if sat else "여유    ", st["text"][:32]))
uns, sat = [b for b in bw if not b["sat"]], [b for b in bw if b["sat"]]
if not uns or not sat:
    print("❌ 배지 계단이 포화 경계를 못 넘었다"); sys.exit(1)
# 🔴 «포화»는 상자가 커지길 멈추는 게 아니라 **글자가 상자 밖으로 나가는** 것이다
#    (nowrap + overflow visible). 그래서 잰 pill 이 상자(84%)보다 커진 단계가 넘친 단계다.
pad = [b["pill_px"] - b["pred_px"] * KERN for b in uns]
print(f"   pill = 글자 + 패딩, 실측 패딩 {min(pad):.1f}~{max(pad):.1f}px (CSS 기하 {G['bdg_hpad']:.1f}px)")
print(f"   여유 마지막 글자 {uns[-1]['pred_px']*KERN:.1f}px · 넘친 첫 글자 {sat[0]['pred_px']*KERN:.1f}px")
BDG_A = G["bdg_box"] - max(pad)          # 잰 패딩을 쓴다 — CSS 기하보다 3px 넓게 나온다
BDGW = cap_from(BDG_A, G["bdg_fs"], "BADGE_WIDTH_MAX")

json.dump({"cap": CAPW, "cap_bracket": [CAP_A_LO, CAP_A_HI], "cap_h": [H1_EN, first_two["box_h"]],
           "cap_bottom_en": cap_box("cap-en", i_min_en)["y1"], "cap_h_ko": H1_KO,
           "label": LABW, "label_bracket": [LST_A_LO, LST_A_HI], "panel_h": panel["h"],
           "label_lines": lst_lines, "badge": BDGW, "badge_rows": bw, "kern": KERN,
           "badge_bracket": [uns[-1]["pred_px"] * KERN, sat[0]["pred_px"] * KERN],
           "weights": {"space_measured": w_space_en, "latin_measured": w_latin_en,
                       "hangul_em": HANGUL_EM, "per_char_max_diff_px": d_max},
           "R": {"max": R_MAX, "mean": R_MEAN, "min": R_MIN},
           "face_err": {"en_quicksand": mad(eq), "en_jua": mad(ej), "ko_quicksand": mad(kq), "ko_jua": mad(kj)},
           "rows": rows},
          open(os.path.join(WORK, "result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("\n✅ 측정 끝 — %s/result.json" % WORK)

PYAN
