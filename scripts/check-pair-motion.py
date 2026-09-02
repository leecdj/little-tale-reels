#!/usr/bin/env python3
"""컷의 **시작·끝 그림이 대본이 시킨 움직임을 담고 있나** — 크레딧을 태우기 전에 잰다.

🔴 왜 생겼나 (2026-08-29 · 부부싸움 컷2 실측 · ADR-0148).
   컷2 자막은 「엄마가 내 방 문을 조용히 닫고 갔어」다. 6크레딧을 주고 받은 클립에서
   문틈은 0.1041 → 0.1069 → 0.1041 로 **±0.3% 흔들리기만 하고 끝내 안 닫혔다.**
   원인은 클립이 아니라 그 앞이었다 — 시작 그림(`cut2-a.png`)과 끝 그림(`cut2.png`)의
   **문이 같은 자리에 있었다.** Kling 은 두 그림 사이를 잇는 일을 하는데, 두 그림이
   문에 대해 같은 말을 하면 이을 것이 없다. 클립을 다시 구워도 안 고쳐진다.

🔴 왜 «프롬프트를 세게 쓰기»가 답이 아닌가. `clip-prompt.py` 의 POSE LOCK 은
   「첫 프레임이 5초 내내의 블로킹이다 · 아무도 아무것도 들어오거나 나가지 않는다」이고,
   허용하는 것은 **말하는 입 · 한 번의 눈 깜빡임 · 몇 픽셀의 어깨 이동**(사람 갈래)
   또는 **물건에 그려진 얼굴**(물건 갈래)뿐이다. 즉 그 밖의 사건은 **프롬프트가 금지한다.**
   대본이 시킨 나머지는 전부 **두 그림의 차이가 져야 한다.**

🔴 왜 «픽셀이 몇 % 다른가»로는 못 잡나 (같은 편 실측 · 채널 최대차 25 초과 픽셀 비율):
       컷1 0.7%  움직였다        ← 아이가 말하고 기운다. 프롬프트가 직접 몬다
       컷2 2.3%  **안 움직였다**  ← 위의 사고
       컷9 2.8%  움직였다
       컷0 3.2%  움직였다
       컷4 6.2%  (안 삼)
       컷3 7.8%  움직였다
       컷5 19.2% 움직였다
   **제일 적게 다른 컷이 성공했고 더 많이 다른 컷이 실패했다.** 문턱을 %로 두면
   컷1(멀쩡한 것)을 막고 컷2(사고)를 통과시킨다. 이 레포는 오탐으로 검사기를 이미 한 번
   버렸다(`check-scene.py` 첫 판이 멀쩡한 그림 12장 중 8장을 반려했다).

👉 그래서 «얼마나»가 아니라 **«무엇이»** 를 본다. 판정은 셋을 곱한다:
   ① 대본 `motion` 이 시킨 것이 **프롬프트가 못 만드는 종류인가** — 머리·어깨·눈·입
      봉투 밖(손·팔·몸·물건·이동)이면 그림이 져야 한다.
   ② 그것을 **자막이 시청자에게 약속했나** — 자막에 그 낱말이 있으면 화면이 갚아야 한다.
      컷2 는 자막이 「문을 … 닫고」라고 약속했고, 컷1 은 「무서워 · 기다려」라 약속이 없다.
   ③ 두 그림에 **덩어리 하나가 실제로 옮겨졌나** — 얇은 윤곽(재작화 잡음)은 침식으로
      지우고, 남은 **가장 큰 덩어리의 넓이**를 잰다.

   재고 10편 68쌍 전수 실측에서 ①②를 통과한 «약속 컷»은 15개였고, 눈으로 매긴 정답과
   ③이 **15/15 일치**했다 (실패 6건 최대 0.23% · 통과 9건 최소 0.75% · 사이가 3.3배).

사용법:
    python3 scripts/check-pair-motion.py output/drafts/{슬러그}
    python3 scripts/check-pair-motion.py output/drafts/{슬러그} --cut 2
종료 코드: 0 = 통과 · 1 = 약속을 못 지키는 컷이 있다 · 2 = 한 컷도 못 쟀다
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys

# ── 상수: 전부 실측에서 나왔다. 바꾸려면 재고 전수로 다시 재라 ────────────────
SIDE = 256      # 분석 해상도(가로). 원본 해상도가 편마다 달라 여기서 통일한다
PIX = 25        # 채널 최대차 — 이 레포가 프레임 차이를 재 온 자
ERODE = 0.012   # 침식 반지름 = 가로의 1.2%. 얇은 윤곽(전면 재작화)을 지운다
FLOOR = 0.0040  # 프레임의 0.40% — 실패 최대 0.23% 와 통과 최소 0.75% 의 사이

# 🔴 **프롬프트가 스스로 만들 수 있는 것** = `clip-prompt.PERSON` 이 허용하는 머리·어깨 봉투.
#    「입이 열리고 닫힌다 · 눈을 한 번 깜빡인다 · 어깨가 몇 픽셀 움직인다」. 말하는 사람의
#    머리·목·시선은 모델이 어차피 얹으므로(그걸 누르려고 POSE LOCK 을 쓴 것이다) 같이 넣는다.
PERMIT = {"입", "입술", "입꼬리", "말", "목", "목소리", "눈", "눈가", "눈꺼풀", "눈동자",
          "눈썹", "시선", "초점", "표정", "얼굴", "고개", "고갯짓", "머리", "턱", "볼",
          "뺨", "이마", "어깨", "미소", "숨"}
# 배우 이름 — 「밀리가 …」의 밀리는 «움직이는 물건»이 아니라 행위자다
NAMES = {"밀리", "엄마", "아빠", "토리", "오냐", "선생님", "아이", "아이들", "친구", "사람"}
# 조사 앞에 서지만 «움직이는 것»이 아닌 말들
STOP = {"그대로", "하나", "둘", "셋", "것", "때", "쪽", "곳", "번", "채", "사이", "자리",
        "위", "아래", "옆", "앞", "뒤", "안", "밖", "같", "등받", "크기", "자세", "힘",
        "리듬", "소리", "순간", "정도", "만큼", "눈높이"}
# 🔴 «그대로 있다»는 사건이 아니다 — 이 말이 든 절은 그림에 요구하지 않는다.
#    실측 둘: 말안듣는게아니에요 컷0 「엄마의 세운 검지가 **그대로 멈춰 있고**」 ·
#    미워 컷2 「등은 끝까지 **안 돌아온다**」(자막이 「엄마가 등만 보여주네」라 약속처럼
#    보이지만, 약속된 건 «등이 움직인다»가 아니라 «등이 그대로다»였다 — 첫 판이 여기서
#    한 번 헛울었다).
STILL = ("그대로", "멈춰 있", "가만히", "움직이지 않", "지 않")
# 「… 안/못 -다」로 끝나는 절도 «안 일어난다»는 말이다. 🔴 「안」만 찾으면 안 된다 —
#    부부싸움 컷5 의 「빛 **안** 바닥에 내려앉고」가 걸린다(«안»은 여기서 «속»이다).
_NEG = re.compile(r"(?:안|못)\s+[가-힣]{1,6}다\s*$")

# 조사로 «움직이는 것»을 찾는다 — 형태소 분석기 없이 이 레포가 쓸 수 있는 가장 굵은 자
_PART = re.compile(r"([가-힣]{1,6}?)(?:이|가|은|는|을|를)(?=\s|$|[,.·«»\"'])")


def _clauses(motion):
    """절로 자른다 — 「A 는 그대로다」가 「B 가 움직인다」를 덮지 않게."""
    return [c for c in re.split(r"[,.]|\s그리고\s", str(motion or "")) if c.strip()]


def movers(motion):
    """대본이 **움직이라고 시킨 것** 중 프롬프트가 못 만드는 것들."""
    out = []
    for cl in _clauses(motion):
        if any(k in cl for k in STILL) or _NEG.search(cl.strip()):
            continue                      # 「그대로 멈춰 있고」 — 요구가 아니다
        for m in _PART.finditer(cl):
            w = m.group(1)
            if w in STOP or w in PERMIT or w in NAMES:
                continue
            # 「엄마 손」·「밀리 고개」처럼 이름이 앞에 붙은 꼴을 벗긴다
            base = next((p for p in sorted(PERMIT | NAMES, key=len, reverse=True)
                         if w.endswith(p) and w[:-len(p)] in NAMES), None)
            if base:
                continue
            if w not in out:
                out.append(w)
    return out


def vo_text(c):
    vo = c.get("vo") or []
    if isinstance(vo, str):
        vo = [vo]
    return " ".join(v if isinstance(v, str) else (v or {}).get("text", "")
                    for v in vo if v)


def promised(motion, vo):
    """자막이 **시청자에게 약속한** 움직임의 주인공만 남긴다.

    🔴 왜 이 필터가 있나. 대본은 컷마다 뭔가를 움직이라고 쓰지만, 시청자가 «안 일어났다»고
      느끼는 자리는 **자막이 말한 것**이다. 부부싸움 컷4 도 문이 안 움직였지만 자막은
      「목소리가 확 높아졌다가 낮아지면」이라 아무도 문을 기다리지 않았다. 컷2 는 자막이
      「문을 조용히 닫고 갔어」라고 했다 — 그 자리에서만 돈이 샌다.
    """
    hit = []
    for w in movers(motion):
        # 낱말 경계로 찾는다 — 「잡」이 「잡고」에 걸리면 안 된다
        if re.search(re.escape(w) + r"(?=[을를이가은는에의와과로도만]|\s|$)", vo or ""):
            hit.append(w)
    return hit


# ── 픽셀 ────────────────────────────────────────────────────────────────────
def _reexec_if_needed():
    """numpy/PIL 을 가진 파이썬으로 갈아탄다 (`_resolve-py.sh` 의 파이썬판)."""
    try:
        import numpy  # noqa: F401
        from PIL import Image  # noqa: F401
        return
    except ImportError:
        pass
    if os.environ.get("_LT_REEXEC") == "1":
        sys.exit("❌ numpy/PIL 을 가진 파이썬을 못 찾았습니다: pip install pillow numpy")
    cands = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                           "/opt/*conda*/bin/python3")
             for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
            ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
    for py in cands:
        if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
            continue
        if subprocess.run([py, "-c", "import numpy, PIL"], capture_output=True).returncode:
            continue
        sys.exit(subprocess.run([py] + sys.argv,
                                env=dict(os.environ, _LT_REEXEC="1")).returncode)
    sys.exit("❌ numpy/PIL 을 가진 파이썬을 못 찾았습니다: pip install pillow numpy")


_reexec_if_needed()
import numpy as np                                       # noqa: E402
from PIL import Image                                    # noqa: E402


def _erode(mask, r):
    """정사각 침식 — 적분영상으로 «창이 전부 참인가»를 본다 (scipy 없이)."""
    k = 2 * r + 1
    H, W = mask.shape
    if H <= k or W <= k:
        return np.zeros_like(mask)
    ii = np.zeros((H + 1, W + 1), np.int64)
    ii[1:, 1:] = np.cumsum(np.cumsum(mask.astype(np.int64), 0), 1)
    s = ii[k:, k:] - ii[:-k, k:] - ii[k:, :-k] + ii[:-k, :-k]
    out = np.zeros_like(mask)
    out[r:H - r, r:W - r] = (s == k * k)
    return out


def _largest_blob(mask):
    """가장 큰 연결 덩어리의 넓이 비율 — 행 런렝스 + union-find (scipy 없이)."""
    H, W = mask.shape
    parent, size, prev_runs = [], [], []
    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            if size[ra] < size[rb]:
                ra, rb = rb, ra
            parent[rb] = ra
            size[ra] += size[rb]
    for y in range(H):
        row = mask[y]
        idx = np.flatnonzero(np.diff(np.concatenate(([0], row.view(np.int8), [0]))))
        runs = []
        for i in range(0, len(idx), 2):
            x0, x1 = int(idx[i]), int(idx[i + 1])      # [x0, x1)
            rid = len(parent)
            parent.append(rid); size.append(x1 - x0)
            for px0, px1, prid in prev_runs:           # 4-연결: 열이 겹치면 잇는다
                if px0 < x1 and x0 < px1:
                    union(rid, prid)
            runs.append((x0, x1, rid))
        prev_runs = runs
    if not parent:
        return 0.0
    return max(size[find(i)] for i in range(len(parent))) / float(H * W)


def measure(pa, pb):
    """두 그림에서 **한 덩어리로 옮겨진 넓이**(프레임 대비 비율)."""
    A = Image.open(pa).convert("RGB")
    h = max(1, round(A.height * SIDE / A.width))
    a = np.asarray(A.resize((SIDE, h), Image.BILINEAR)).astype(np.int16)
    b = np.asarray(Image.open(pb).convert("RGB").resize((SIDE, h), Image.BILINEAR)
                   ).astype(np.int16)
    mask = np.abs(a - b).max(axis=2) > PIX
    return _largest_blob(_erode(mask, max(1, round(SIDE * ERODE))))


# ── 관문 ────────────────────────────────────────────────────────────────────
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    sb = os.path.join(folder, "storyboard.json")
    if not os.path.exists(sb):
        sys.exit(f"❌ storyboard.json 없음: {folder}")
    d = json.load(open(sb, encoding="utf-8"))
    cuts = [c for c in (d.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard") and not c.get("excise")]
    if a.cut is not None:
        cuts = [c for c in cuts if c.get("n") == a.cut]
    # 🔴 **짝이 있는 컷만 본다** (2026-09-02 · ADR-0199). 컷 하나에 그림 하나가 기본이 되면서
    #    시작 그림은 `cuts[].startImg` 를 켠 컷에만 생긴다. 짝이 없는 컷은 «못 쟀다»가 아니라
    #    **잴 것이 없다** — 두 그림 사이를 잇는 일 자체가 없다.
    #    🔴 이 구분이 중요한 이유: 아래 «한 컷도 못 돌렸다»(exit 2)는 «그림을 아직 안 구웠다»를
    #    잡으려고 세운 가드다. 짝이 아예 없는 편에서 그게 뜨면 **설계대로 만든 것을 사고로
    #    보고 사람에게 그림을 다시 구우라고 시킨다** — `check-clip-motion.py` 가 2026-09-01 에
    #    `still` 컷으로 겪은 그 자리다(15크레딧을 태우라고 권했다).
    # 🔴 «짝이 있다»는 **파일이 있거나 대본이 켰거나**다. 둘 다 필요하다:
    #      · 파일 존재 — 재고 편은 `startImg` 필드가 없던 시절에 구워졌다. 플래그만 보면
    #        옛 편의 짝을 통째로 안 재게 되고, 이 시험의 회귀 앵커(부부싸움)가 죽는다.
    #      · 대본 플래그 — 켜 놓고 아직 안 구운 자리는 «잴 게 없다»가 아니라 «아직 안 구웠다»다.
    #        그건 아래 exit 2 가 잡아야 한다(그러라고 있는 가드다).
    def _paired_cut(c):
        return bool(c.get("startImg")) or os.path.exists(
            os.path.join(folder, "scenes", f"cut{c.get('n')}-a.png"))
    _paired = [c for c in cuts if _paired_cut(c)]
    _unpaired = len(cuts) - len(_paired)
    cuts = _paired

    fails, skipped, quiet, want = [], [], [], 0
    for c in cuts:
        n = c.get("n")
        pl = promised(c.get("motion"), vo_text(c))
        if not pl:
            # 자막이 약속하지 않은 움직임 — 기록만 하고 막지 않는다
            if movers(c.get("motion")):
                quiet.append(n)
            continue
        want += 1
        pa = os.path.join(folder, "scenes", f"cut{n}-a.png")
        pb = os.path.join(folder, "scenes", f"cut{n}.png")
        if not (os.path.exists(pa) and os.path.exists(pb)):
            skipped.append((n, pl))
            continue
        big = measure(pa, pb)
        mark = "✓" if big >= FLOOR else "❌"
        print(f"  {mark} 컷{n:<2} 자막이 약속한 것: {'·'.join(pl)} — "
              f"두 그림에서 옮겨진 덩어리 {big * 100:.2f}% "
              f"(합격선 {FLOOR * 100:.2f}% · 실측 실패 ≤0.23% · 통과 ≥0.75%)")
        if big < FLOOR:
            fails.append(
                f"컷{n} — 자막이 「{'·'.join(pl)}」의 움직임을 약속하는데 "
                f"**시작·끝 그림이 그걸 담고 있지 않다**(옮겨진 덩어리 {big * 100:.2f}%). "
                f"클립 프롬프트는 그 움직임을 못 만든다 — POSE LOCK 이 "
                f"「첫 프레임이 5초 내내의 블로킹」이라 입·눈·어깨 말고는 금지다. "
                f"👉 클립을 굽지 말고 **시작 그림을 다시 뽑아라**: "
                f"`python3 scripts/scene-prompt.py {folder} --cut {n}` → "
                f"`./scripts/gen-scenes.sh {folder} --cut {n}` (그림 $X · 클립 $X)")

    for n, pl in skipped:
        print(f"  ⏭ 컷{n:<2} 안 쟀다 — 그림이 아직 없다 (약속: {'·'.join(pl)})")
    if quiet:
        print(f"   🔺 자막이 약속하진 않았지만 대본이 시킨 움직임이 있는 컷: {quiet} — "
              f"여기는 **막지 않는다**(시청자가 기다리지 않는 자리다)")

    if fails:
        print("❌ 짝-움직임 관문 실패:")
        for f in fails:
            print("   - " + f)
        print("   🔴 여기서 막는 이유: 이 뒤가 **과금**이고, 이 결함은 클립을 다시 구워도 "
              "안 고쳐진다 — 그림 짝이 바뀌어야 한다 (ADR-0148)")
        sys.exit(1)
    if want and not (want - len(skipped)):
        print(f"❌ 짝-움직임 검사를 **한 컷도 못 돌렸다** — 잰 컷 0 / 약속 컷 {want}")
        print(f"   그림을 먼저 구우세요: ./scripts/gen-scenes.sh {folder}")
        print( "   👤 «검사할 게 없었다»는 «통과»가 아닙니다 (CLAUDE.md §9)")
        sys.exit(2)
    print(f"✅ 짝-움직임 관문 통과 — 자막이 약속한 컷 {want - len(skipped)}개가 "
          f"그림에 담겨 있다" + (f" · 안 잰 컷 {len(skipped)}개" if skipped else "")
          + (" (약속 컷이 없다)" if want == 0 else ""))
    if _unpaired:
        print(f"   ⏭  그림 짝이 없는 컷 {_unpaired}개는 이 검사의 대상이 아니다 — "
              f"컷 하나에 그림 하나가 기본이고(ADR-0199) 시작 그림은 `cuts[].startImg` "
              f"를 켠 컷에만 생긴다. 두 그림 사이를 잇는 일이 없으면 «짝이 다르다»가 "
              f"성립하지 않는다")


if __name__ == "__main__":
    main()
