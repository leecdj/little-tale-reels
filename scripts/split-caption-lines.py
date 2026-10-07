#!/usr/bin/env python3
"""자막을 **한 줄씩** 바뀌게 가른다 — 영상·소리는 한 샘플도 안 건드린다 (2026-10-06 · 사장님 「캡션이 항상 한 줄만」).

    python3 scripts/split-caption-lines.py <편 폴더>            # 어떻게 갈릴지만 보여준다
    python3 scripts/split-caption-lines.py <편 폴더> --apply    # 대본·소리 조각·원장을 고친다

🔴 **왜.** 자막 한 묶음(`cuts[].vo[i]`)이 한 줄 폭(`brCap` · 대사 9.64 · 속마음 11.6)을 넘으면
   렌더러가 **두 줄로 접어** 그 묶음의 시간 내내 세워 뒀다(2026-08-25 「최대 2줄」). 사장님이
   그 선을 1줄로 내렸다 — 「영상은 그대로 두고 캡션은 나눠서 보이게」.
   구조상 자막 한 장 = 소리 조각 하나(`voice/v-N-i.mp3`) = 시간 칸 하나(`voSec[i]`)라, 자막을
   가르는 일은 **그 묶음의 소리를 같은 자리에서 가르는 일**이다. 조각은 0초부터 빈틈없이 이어
   붙으므로 합성본의 소리는 바뀌지 않는다 — 바뀌는 건 자막이 바뀌는 시각뿐이다.

🔴 **어디서 가르나 — 보이는 균형이 아니라 «쉼»이다.** `brCap` 은 양쪽 폭이 비슷한 어절에서
   꺾는데(「엄마, 내가 ‖ 카시트에서 버티는 건」) 소리는 거기서 안 쉰다(「엄마, | 내가 카시트에서 |
   버티는 건」). 글자가 소리보다 먼저·늦게 바뀌면 사장님이 바로 잡는다. 그래서:
     ① 조각 mp3 의 말 구간을 잰다(`lipsync-align.spans` — 자는 하나다)
     ② 어절을 말 구간에 **폭 비례**로 배정한다(낱말 시각이 없다 — Gemini TTS 도 minimax 도 안 준다)
     ③ 이웃 구간을 **한 줄 폭에 들어갈 때까지만** 왼쪽부터 합친다
     ④ 그래도 넘는 구간은 `brCap` 으로 꺾고 시간은 폭 비례 — 🔺 로 표시한다(여기만 추정이다)
   자막이 바뀌는 시각은 **다음 말이 시작하기 0.04초 전** — 쉼은 앞 줄 꼬리에 남는다.

🔴 **대사 컷(`clipVoice`)은 참조 TTS(`voice/_tts/`)도 같은 글자로 가른다** — 다시 구울 때
   `gen-say-clips` 가 거기서 참조 소리를 잇는다. 쉼 한가운데서 갈라 0 숨으로 이으면 원본과 같다.

끝나면 반드시: `fit-to-voice` → `render-reel-frames` → `compose` → `ship-check` →
**`check-voice-align.py <폴더> --show`** 로 조각마다 받아쓰기를 눈으로 본다 — 한 낱말 밀림은
문턱(0.8)이 못 잡는다(2026-10-06 동료 세션 실측).
"""
import argparse, importlib.util, json, os, pathlib, re, shutil, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("la", ROOT / "scripts" / "lipsync-align.py")
la = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(la)
_spec2 = importlib.util.spec_from_file_location("va", ROOT / "scripts" / "check-voice-align.py")
va = importlib.util.module_from_spec(_spec2); _spec2.loader.exec_module(va)     # 받아쓰기 · 유사도 — 자는 하나다
try:
    GEMINI_KEY = va.env_key()
except SystemExit:
    GEMINI_KEY = None

ONE_SAID, ONE_DEFAULT = 9.64, 11.6     # = brand/reel-frame.js CAP_ONE_LINE_SAID / _DEFAULT (같이 움직인다)
QUOTE_W = 1.1                           # 따옴표 쌍 "…" 의 폭 (.55 × 2) — 대사 조각마다 붙는다 (S76)
LEAD_MAX = 0.12                         # 다음 말 시작보다 최대 이만큼 먼저 자막이 바뀐다
LEAD_FRAC = 0.4                         # 쉼의 이 비율까지만 앞당긴다 (짧은 쉼에서 앞 말을 안 자르게)
SEARCH = 0.25                           # 쉼 없는 자리: 비례 추정 ±이만큼에서 가장 조용한 점을 찾는다
EDGE_FADE = 0.006                       # 조각 가장자리 페이드(초) — 이음매 «지직» 을 막는다
SNAP = 0.30                             # 참조 TTS 에서 쉼을 찾을 때 허용 오차
# brand/reel-frame.js 의 CAP_BOUND(앞말 없이 못 서는 뒷말) · CAP_DET(뒷말 없이 못 서는 앞말) — 같은 표
CAP_BOUND = re.compile(r"^(적|것|게|걸|건|거|수|때|줄|데|바|지|만큼|뿐|채|척|듯|리|법|터|나름|따름|권|개|명|살|번|장|마리|잔|병|칸|벌|켤레|가지|배|시간|분|초|년|달|주|일)(이|가|은|는|을|를|도|만|과|와|에|의|로|으로|에게|한테|께|까지|부터|보다|처럼|이나|나|라도|든|든지|씩)?[.,!?\"”]*$")
CAP_DET = re.compile(r"^(이|그|저|내|네|제|우리|저희|한|두|세|네|다섯|여섯|일곱|여덟|아홉|열|스무|몇|새|헌|첫|옛|온|온갖|모든|여러|각|별|딴|뭇|맨|갖은|오랜|무슨|어떤|웬|그런|이런|저런|아무|다른)$")


def capw(s):
    """= reel-frame.js capW. 강조 표시(==)는 빼고 잰다."""
    s = re.sub(r"==([^=]+)==", r"\1", str(s))
    return sum(.35 if ch.isspace() else 1.0 if "가" <= ch <= "힣" else .55 for ch in s)


def dur(p):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p)],
                       capture_output=True, text=True)
    return float(r.stdout.strip() or 0)


def chunks(p):
    return [(float(a), float(b)) for a, b in la.spans(la.envelope(pathlib.Path(p)), 0)]


def brcap(text, one):
    """렌더러의 꺾기 — 같은 함수를 node 로 부른다(사본을 두지 않는다)."""
    js = ('const fs=require("fs");eval(fs.readFileSync(process.argv[1],"utf8"));'
          'const h=process.argv[2].replace(/==([^=]+)==/g,"<em>$1</em>");'
          'const r=brCap(h,+process.argv[3]);'
          'console.log(JSON.stringify(r.split("<br>").map(s=>s.replace(/<\\/?em>/g,""))));')
    r = subprocess.run(["node", "-e", js, str(ROOT / "brand" / "reel-frame.js"), text, str(one)],
                       capture_output=True, text=True)
    out = json.loads(r.stdout.strip() or "[]")
    return out if len(out) > 1 else [text]


def assign_runs(words, ch):
    """어절을 말 구간에 폭 비례로 배정한다 → [[어절…], …] (구간 수만큼, 빈 구간은 합쳐진다)."""
    if len(ch) <= 1 or len(words) <= 1:
        return [words]
    W = [capw(w) for w in words]
    tot = sum(W) + .35 * (len(words) - 1)
    cumw, acc = [], 0.0
    for i, w in enumerate(W):
        acc += w + (.35 if i else 0)
        cumw.append(acc / tot)                       # 어절 i 까지의 폭 비율
    T = sum(b - a for a, b in ch)
    cut_at, acc_t = [], 0.0
    for a, b in ch[:-1]:
        acc_t += b - a
        cut_at.append(acc_t / T)                     # 구간 경계의 시간 비율
    bounds, last = [], 0
    for r in cut_at:
        best, bestv = None, 9e9
        for j in range(last + 1, len(words)):         # 어절 j 앞에서 끊는다
            pen = abs(cumw[j - 1] - r)
            if CAP_BOUND.match(words[j]) or CAP_DET.match(words[j - 1]):
                pen += 100
            if " ".join(words[:j]).count("==") % 2 == 1:   # ==강조== 쌍 한가운데
                pen += 100
            if pen < bestv:
                best, bestv = j, pen
        if best is None or bestv >= 100:
            continue                                  # 끊을 자리가 없으면 이 쉼은 구간을 안 가른다
        bounds.append(best); last = best
    runs, prev = [], 0
    for b in bounds:
        runs.append(words[prev:b]); prev = b
    runs.append(words[prev:])
    return [r for r in runs if r]


def plan_group(text, mp3, one):
    """한 묶음 → [(글자, 시작초)] · 첫 시작은 0. 가를 필요가 없으면 [(text, 0.0)].
    🔴 대사 줄(`"…"`)은 따옴표를 벗겨 재고, 조각마다 **온전한 따옴표**로 다시 입힌다 — `S76`
       (줄 단위 화자는 온전한 인용에만 붙는다). 그래서 한 줄 폭에서 따옴표 쌍 몫을 뺀다."""
    if capw(text) <= one:
        return [(text, 0.0)], []
    quoted = len(text) >= 2 and text[0] == '"' and text[-1] == '"'
    if quoted:
        inner, _ = plan_group_bare(text[1:-1].strip(), mp3, one - QUOTE_W)
        return [(f'"{t}"', s) for t, s in inner], _
    return plan_group_bare(text, mp3, one)


def plan_group_bare(text, mp3, one):
    notes = []
    env = la.envelope(pathlib.Path(mp3))
    ch = chunks(mp3)
    words = text.split(" ")
    runs = assign_runs(words, ch) if ch else [words]
    # 말 구간 ↔ 어절 묶음 수가 다르면(쉼 하나를 못 갈랐으면) 구간도 그만큼 합친다
    if len(runs) != len(ch):
        notes.append(f"쉼 {len(ch)}개 ↔ 어절묶음 {len(runs)}개 — 시간은 폭 비례로 잡는다")
        ch = None
    span = dur(mp3)
    pieces = []                                         # [글자, 시작초(None=추정)]
    for k, run in enumerate(runs):
        t = " ".join(run)
        if k == 0 or not ch:
            start = 0.0 if k == 0 else None
        else:
            pause = ch[k][0] - ch[k - 1][1]
            start = max(0.0, ch[k][0] - min(LEAD_MAX, LEAD_FRAC * pause))
        pieces.append([t, start])
    # ③ 한 묶음이 한 줄 폭을 넘으면 먼저 brCap 으로 꺾는다 — 시간은 그 묶음 안에서 폭 비례(🔺)
    cut = []
    for idx, (t, s) in enumerate(pieces):
        if capw(t) <= one:
            cut.append([t, s]); continue
        parts = brcap(t, one)
        notes.append(f"🔺 「{t}」는 쉼이 없어 brCap 으로 꺾고 시간을 폭 비례로 잡았다")
        nxt = pieces[idx + 1][1] if idx + 1 < len(pieces) else span
        s0 = s if s is not None else None
        if s0 is None or nxt is None:
            for p in parts: cut.append([p, None])
            continue
        acc, totw = 0.0, sum(capw(p) for p in parts)
        for pi, p in enumerate(parts):
            cut.append([p, round(s0 + (nxt - s0) * acc / totw, 3)]); acc += capw(p)
    # ④ 왼쪽부터 한 줄 폭에 들어갈 때까지만 합친다
    merged = [cut[0]]
    for t, s in cut[1:]:
        cand = merged[-1][0] + " " + t
        if capw(cand) <= one:
            merged[-1][0] = cand
        else:
            merged.append([t, s])
    out = [(t, s) for t, s in merged]
    # 시간이 None 인 자리(쉼을 못 가른 묶음)는 폭 비례로 메운다
    fixed, totw = [], sum(capw(t) for t, _ in out)
    acc = 0.0
    for t, s in out:
        fixed.append((t, round(s if s is not None else span * acc / totw, 3)))
        acc += capw(t)
    fixed[0] = (fixed[0][0], 0.0)
    # ⑤ 🔴 **모든 경계를 받아쓰기로 검증한다** (2026-10-06 실측). 쉼으로 잡은 경계도 어긋났다 —
    #    복제 목소리의 말 구간이 구 경계와 다르게 끊긴다(「갇힌」만 한 구간, 나머지가 한 덩어리).
    #    경계마다: 앞 조각 [이전 경계, t] ↔ 앞 글자 · 뒤 [t, 끝] ↔ 남은 글자 전부.
    # 🔴 **말 구간 수 == 어절 수면 그게 답이다 — 받아쓰기를 안 부른다** (2026-10-06 실측 · 혼나 컷2).
    #    「아빠 얼굴이 무서우면 아빠를 웃게 만들고 싶단 말이야」는 말 구간이 **여덟**이고 어절도 여덟이라
    #    1:1 로 떨어진다. 그때는 경계가 **쉼 한가운데**로 확정된다 — 추정도 검증도 필요 없다.
    #    받아쓰기는 0.6초짜리 조각을 못 듣는다(「웃게」→「하루께」 0.00) — 그 자리에서 쓰면 더 나빠진다.
    words_all = " ".join(t for t, _ in fixed).split(" ")
    if len(ch or []) == len(words_all) >= len(fixed):
        mid = [(ch[i][1] + ch[i + 1][0]) / 2 for i in range(len(ch) - 1)]
        used, acc = [], 0
        for t, _ in fixed[:-1]:
            acc += len(t.split(" ")); used.append(round(mid[acc - 1], 3))
        notes.append(f"✓ 말 구간 {len(ch)}개 = 어절 {len(words_all)}개 — 쉼 한가운데로 확정(받아쓰기 생략)")
        return [(fixed[0][0], 0.0)] + [(fixed[i + 1][0], used[i]) for i in range(len(used))], notes
    lo = 0.0
    for pi in range(1, len(fixed)):
        t_est = fixed[pi][1]
        t = verified_boundary(mp3, " ".join(x for x, _ in fixed[:pi]), " ".join(x for x, _ in fixed[pi:]), t_est, 0.0, span, env, notes, floor=lo)   # 앞쪽은 묶음 처음부터 누적 — 짧은 조각 하나만 들려주면 STT 가 못 듣는다 (2026-10-06 혼나 컷2 실측)
        fixed[pi] = (fixed[pi][0], round(t, 3)); lo = t
    return fixed, notes


def verified_boundary(mp3, text_a, text_b, est, lo, hi, env, notes, floor=None):
    """쉼이 없는 자리의 경계 — **받아쓰기로 검증한 후보**를 고른다 (2026-10-06 실측: 「가장 조용한 점」은
    마찰음(ㅅ) 안에 떨어져 「무섭단」이 「무서|ㅂ단」으로 갈렸다). 후보는 추정 ±SEARCH 안의 조용한 점들,
    가까운 순. 양쪽 조각의 받아쓰기가 제 글자와 0.85 이상 닮으면 채택한다. 키가 없으면 가장 조용한 점."""
    if not GEMINI_KEY:
        notes.append("🔺 GEMINI_API_KEY 가 없어 검증 없이 가장 조용한 점을 썼다")
        return quietest(env, est, lo, hi)
    # 후보는 추정 ±SEARCH 를 0.04초 격자로 — 가까운 순. 조용한 점은 마찰음 안에 떨어진다(실측).
    # 1차: 추정 ±SEARCH 를 0.04초 격자 · 2차(1차가 다 떨어지면): ±SEARCH×2 를 0.06초 격자 — 추정이
    #    0.2초 넘게 빗나간 자리(실측 「아빠, 내가｜혼날 때」 최고 0.57)를 위한 넓은 그물.
    def _grid(span_, step):
        a, b = max((floor if floor is not None else lo) + 0.08, est - span_), min(hi - 0.08, est + span_)
        n = int(span_ / step) + 1
        return sorted({round(est + k * step, 3) for k in range(-n, n + 1) if a <= est + k * step <= b},
                      key=lambda t: abs(t - est))
    first = _grid(SEARCH, 0.04)
    cands = first + [t for t in _grid(SEARCH * 2, 0.06) if all(abs(t - f) > 0.015 for f in first)]
    tmp_a, tmp_b = pathlib.Path("/tmp") / f".split-a-{os.getpid()}.mp3", pathlib.Path("/tmp") / f".split-b-{os.getpid()}.mp3"
    best, bestv = None, -1.0
    for t in cands:
        for (x, y, out) in ((lo, t, tmp_a), (t, hi, tmp_b)):
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{x:.4f}", "-to", f"{y:.4f}", "-i", str(mp3),
                            "-ar", "44100", "-ac", "1", "-b:a", "192k", str(out)], capture_output=True)
        try:
            ha, hb = va.transcribe(GEMINI_KEY, tmp_a), va.transcribe(GEMINI_KEY, tmp_b)
        except Exception as e:
            notes.append(f"🔺 받아쓰기 실패({e}) — 가장 조용한 점을 썼다"); break
        sa, sb = va.similarity(ha, text_a), va.similarity(hb, text_b)
        # 🔴 **가장자리 음절까지 본다** (2026-10-06 실측). 「어디서부터 할지｜모르겠단」이 「…할｜지 모르겠단」으로
        #    갈렸는데 유사도는 0.86/0.93 으로 문턱을 넘었다 — 한 음절 새는 건 비율로는 안 잡힌다.
        #    앞 조각의 끝 음절·뒤 조각의 첫 음절이 제 글자와 같아야 합격이다.
        _na, _ta = va.norm(ha), va.norm(text_a)
        _nb, _tb = va.norm(hb), va.norm(text_b)
        edge_ok = bool(_na and _ta and _nb and _tb and _na[-1] == _ta[-1] and _nb[0] == _tb[0])
        score = min(sa, sb) if edge_ok else min(sa, sb) - 0.2
        if score > bestv:
            best, bestv = t, score
        if sa >= 0.85 and sb >= 0.85 and edge_ok:
            notes.append(f"✓ 「{text_a}｜{text_b}」 경계 {t:.2f}s — 받아쓰기 {sa:.2f}/{sb:.2f}")
            for f in (tmp_a, tmp_b): f.unlink(missing_ok=True)
            return t
    for f in (tmp_a, tmp_b): f.unlink(missing_ok=True)
    if best is not None:
        notes.append(f"🔺 「{text_a}｜{text_b}」 후보 {len(cands)}개 중 받아쓰기 최고 {bestv:.2f} 자리({best:.2f}s)를 썼다 — 눈으로 봐라")
        return best
    return quietest(env, est, lo, hi)


def quietest(env, est, lo, hi):
    """추정 자리 ±SEARCH 안에서 **가장 조용한 점** — 낱말 사이는 소리가 꺼진다. 창은 (lo, hi) 안이다."""
    a, b = max(lo + 0.05, est - SEARCH), min(hi - 0.05, est + SEARCH)
    cand = [(db, t) for t, db in env if a <= t <= b]
    return min(cand)[1] if cand else est


def split_mp3(src, bounds, outs):
    """src 를 bounds(시작초 목록 · 첫 0) 로 잘라 outs 에 쓴다. 조각은 빈틈없이 이어진다."""
    total = dur(src)
    for i, out in enumerate(outs):
        a = bounds[i]; b = bounds[i + 1] if i + 1 < len(bounds) else total
        # 🔴 페이드는 **묶음 가장자리에만**(첫 조각 머리 · 끝 조각 꼬리). 안쪽 경계는 맨 자르기다 — 합성기가 조각을
        #    한 덩어리로 이어 붙이므로(2026-10-06) 안쪽에 페이드를 걸면 말 한가운데 12ms 골이 생긴다.
        _fi = EDGE_FADE if i == 0 else 0.0
        _fo = EDGE_FADE if i == len(outs) - 1 else 0.0
        # 🔴 **가장자리 6ms 를 재운다** (2026-10-06 사장님 「다음 대사 넘어갈 때 지직 끊긴다」). 아무 표본에서나
        #    자르면 이음매에서 파형이 뛴다(실측: 컷1-2 경계 점프 0.151 = 편 전체 99.9백분위). 옛 `clip-voice` 가
        #    「말 구간 앞뒤 8ms 를 재운다 — 뚝 끊기면 «탁» 소리가 난다」로 막던 자리인데 그 파일을 지우면서 같이 갔다.
        #    6ms 는 음절보다 훨씬 짧아 들리지 않고, 조각이 빈틈없이 이어지므로 이음매는 12ms 의 얕은 골이 된다.
        r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{a:.4f}", "-to", f"{b:.4f}", "-i", str(src),
                            "-af", f"afade=t=in:st=0:d={_fi},afade=t=out:st={max(0.0, (b - a) - _fo):.4f}:d={_fo}",
                            "-ar", "44100", "-ac", "1", "-b:a", "192k", str(out)], capture_output=True, text=True)
        if r.returncode != 0:
            raise SystemExit(f"❌ 조각 쓰기 실패 {out}\n{r.stderr}")


def tts_bounds(tts_mp3, texts):
    """참조 TTS 안에서 같은 글자 조각의 경계 — 폭 비례 자리를 가장 가까운 쉼에 붙인다."""
    ch = chunks(tts_mp3)
    if not ch:
        return [0.0] + [dur(tts_mp3) * i / len(texts) for i in range(1, len(texts))]
    s0, s1 = ch[0][0], ch[-1][1]
    starts = [a for a, _ in ch[1:]]
    totw = sum(capw(t) for t in texts)
    out, acc = [0.0], 0.0
    for t in texts[:-1]:
        acc += capw(t)
        want = s0 + (s1 - s0) * acc / totw
        near = min(starts, key=lambda x: abs(x - want), default=None)
        out.append(round((near - LEAD_MAX) if near is not None and abs(near - want) <= SNAP else want, 3))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--undo", action="store_true", help="마지막 --apply 전으로 되돌린다 (voice/.pre-split)")
    ap.add_argument("--refade", action="store_true", help="(옛 손잡이) 조각마다 가장자리를 재운다 — 안쪽 골이 생기니 --recut 을 써라")
    ap.add_argument("--recut", action="store_true", help="clipVoice 컷의 조각을 클립 소리에서 지금 voSec 경계대로 다시 뜬다 (안쪽 페이드 없음 · 경계는 안 옮긴다)")
    a = ap.parse_args()
    d_ = pathlib.Path(a.folder.rstrip("/"))
    if a.recut:
        sb_ = json.loads((d_ / "storyboard.json").read_text(encoding="utf-8")); n_ = 0
        for c in sb_.get("cuts") or []:
            vs = [float(x) for x in (c.get("voSec") or [])]
            clip = d_ / "clips" / f"cut{c['n']}.mp4"
            if not c.get("clipVoice") or not vs or not clip.exists():
                continue
            wav = d_ / "clips" / f".recut-{c['n']}.wav"
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(clip), "-vn", "-ac", "1", "-ar", "44100", str(wav)], check=True)
            bounds, acc = [0.0], 0.0
            for x in vs[:-1]:
                acc += x; bounds.append(round(acc, 3))
            split_mp3(str(wav), bounds, [d_ / "voice" / f"v-{c['n']}-{i}.mp3" for i in range(len(vs))])
            wav.unlink(); n_ += len(vs)
        print(f"✓ clipVoice 조각 {n_}개를 클립 소리에서 다시 떴다 (안쪽 페이드 없음) — 다음: compose-reel-v2 → ship-check"); return
    if a.refade:
        n_ = 0
        for f in sorted((d_ / "voice").glob("v-*-*.mp3")):
            tmp = f.with_suffix(".fade.mp3"); L = dur(f)
            r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(f),
                                "-af", f"afade=t=in:st=0:d={EDGE_FADE},afade=t=out:st={max(0.0, L - EDGE_FADE):.4f}:d={EDGE_FADE}",
                                "-ar", "44100", "-ac", "1", "-b:a", "192k", str(tmp)], capture_output=True, text=True)
            if r.returncode == 0:
                tmp.replace(f); n_ += 1
        print(f"✓ 조각 {n_}개 가장자리를 재웠다 — 다음: compose-reel-v2 → ship-check"); return
    bak = d_ / "voice" / ".pre-split"
    if a.undo:
        if not bak.exists():
            raise SystemExit("❌ 되돌릴 백업이 없다 (voice/.pre-split)")
        for f in (d_ / "voice").glob("v-*.mp3"): f.unlink()
        for f in (d_ / "voice" / "_tts").glob("v-*.mp3"): f.unlink()
        for f in bak.iterdir():
            if f.name == "storyboard.json": shutil.copy2(f, d_ / "storyboard.json")
            elif f.name.startswith("tts-"): shutil.copy2(f, d_ / "voice" / "_tts" / f.name[4:])
            else: shutil.copy2(f, d_ / "voice" / f.name)
        print("↩ 되돌렸다 — 다음: fit-to-voice → render → compose"); return
    sb = json.loads((d_ / "storyboard.json").read_text(encoding="utf-8"))
    voice = d_ / "voice"
    tts = voice / "_tts"
    if a.apply:                                  # 손대기 전에 옛 상태를 통째로 뜬다 — --undo 가 여기서 되돌린다
        shutil.rmtree(bak, ignore_errors=True); bak.mkdir(parents=True)
        shutil.copy2(d_ / "storyboard.json", bak / "storyboard.json")
        for f in list(voice.glob("*.json")) + list(voice.glob("v-*.mp3")):
            shutil.copy2(f, bak / f.name)
        for f in tts.glob("v-*.mp3") if tts.exists() else []:
            shutil.copy2(f, bak / ("tts-" + f.name))

    def load(name):
        p = voice / name
        return json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
    gaps, contig, lines = load(".gaps.json"), load(".contig.json"), load(".lines.json")
    changed = 0
    for c in sb.get("cuts") or []:
        vo = c.get("vo")
        if not isinstance(vo, list) or not vo:
            continue
        n = c["n"]
        said = bool(c.get("voWho"))
        one = ONE_SAID if said else ONE_DEFAULT
        new_vo, new_who, new_sec = [], [], []
        new_files = []                                   # (임시 조각 경로들, _tts 조각 경로들)
        i = 0
        plans = []
        for i, text in enumerate(vo):
            mp3 = voice / f"v-{n}-{i}.mp3"
            if not mp3.exists():
                plans.append(([(text, 0.0)], ["mp3 없음 — 그대로"]))
                continue
            plans.append(plan_group(text, str(mp3), one))
        if all(len(p[0]) == 1 for p in plans):
            continue
        print(f"── 컷{n} ({'대사' if said else '속마음'} · 한 줄 폭 {one})")
        for i, (pieces, notes) in enumerate(plans):
            text = vo[i]
            if len(pieces) == 1:
                print(f"   [{i}] 그대로  {text}")
                continue
            mp3 = voice / f"v-{n}-{i}.mp3"
            total = dur(mp3)
            print(f"   [{i}] {text}  ({total:.2f}s)")
            for k, (t, s) in enumerate(pieces):
                e = pieces[k + 1][1] if k + 1 < len(pieces) else total
                print(f"        → {s:5.2f}~{e:5.2f}s  {t}")
            for note in notes:
                print(f"        {note}")
        if not a.apply:
            continue
        # ── 적용: 뒤에서부터 가르면 번호가 안 꼬인다
        old_vo, old_who, old_sec = list(vo), list(c.get("voWho") or []), list(c.get("voSec") or [])
        # 새 번호표: 옛 i → 새 조각 번호 목록
        new_index, cursor = [], 0
        for i, (pieces, _) in enumerate(plans):
            new_index.append(list(range(cursor, cursor + len(pieces)))); cursor += len(pieces)
        tmp = d_ / "clips" / ".split-tmp"; tmp.mkdir(parents=True, exist_ok=True)
        nv, nw, ns = [], [], []
        ngaps, ncontig, nlines = {}, {}, {}
        for i, (pieces, _) in enumerate(plans):
            src = voice / f"v-{n}-{i}.mp3"
            src_t = tts / f"v-{n}-{i}.mp3"
            texts = [t for t, _ in pieces]
            bounds = [s for _, s in pieces]
            outs = [tmp / f"v-{n}-{j}.mp3" for j in new_index[i]]
            if len(pieces) == 1:
                shutil.copy2(src, outs[0])
                if src_t.exists(): shutil.copy2(src_t, tmp / f"tts-v-{n}-{new_index[i][0]}.mp3")
            else:
                split_mp3(src, bounds, outs)
                if src_t.exists():
                    split_mp3(src_t, tts_bounds(str(src_t), texts), [tmp / f"tts-v-{n}-{j}.mp3" for j in new_index[i]])
            sec_old = float(old_sec[i]) if i < len(old_sec) else dur(src)
            for k, j in enumerate(new_index[i]):
                nv.append(texts[k]); nw.append(old_who[i] if i < len(old_who) else None)
                piece_d = dur(outs[k])
                last = (k == len(pieces) - 1)
                ns.append(round(sec_old - sum(dur(o) for o in outs[:-1]), 3) if last else round(piece_d, 3))
                key, okey = f"{n}-{j}", f"{n}-{i}"
                ngaps[key] = gaps.get(okey, 0.0) if last else 0.0
                if okey in contig: ncontig[key] = ns[-1]
                if okey in lines:
                    head = str(lines[okey]).rsplit("|", 1)[0]
                    nlines[key] = f"{head}|{texts[k]}"
        # 옛 조각 치우고 새 조각 앉힌다 — vo 밖에 남은 묵은 조각(다른 도구가 안 지운 것)까지
        for i in range(max(len(old_vo), 12)):
            for p in (voice / f"v-{n}-{i}.mp3", tts / f"v-{n}-{i}.mp3"):
                if p.exists(): p.unlink()
            for dct in (gaps, contig, lines): dct.pop(f"{n}-{i}", None)
        for f in sorted(tmp.glob(f"v-{n}-*.mp3")): shutil.move(str(f), voice / f.name)
        for f in sorted(tmp.glob(f"tts-v-{n}-*.mp3")): shutil.move(str(f), tts / f.name[4:])
        gaps.update(ngaps); contig.update(ncontig); lines.update(nlines)
        c["vo"] = nv
        if any(w is not None for w in nw): c["voWho"] = nw
        c["voSec"] = ns
        changed += 1
        print(f"   ✓ 컷{n}: {len(old_vo)}줄 → {len(nv)}줄")
    if a.apply and changed:
        (d_ / "storyboard.json").write_text(json.dumps(sb, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        for name, dct in ((".gaps.json", gaps), (".contig.json", contig), (".lines.json", lines)):
            (voice / name).write_text(json.dumps(dct, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        shutil.rmtree(d_ / "clips" / ".split-tmp", ignore_errors=True)
        print(f"\n✅ 컷 {changed}개 갈랐다 — 다음: fit-to-voice → render-reel-frames → compose → ship-check → check-voice-align --show")
    elif not a.apply:
        print("\n(보기만 했다 — 적용은 --apply)")


if __name__ == "__main__":
    main()
