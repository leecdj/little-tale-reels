#!/usr/bin/env python3
"""서체가 «한 편 안에서» 갈리지 않았나 — 두 축을 본다.

🔴 왜 있나 (2026-08-27 실측 · 사용자 「폰트가 중간에 바꼇다가 다시 원래대로 돌아가
   무슨짓을한거야」). `brand/tokens.css` 가 서체를 `fonts.googleapis.com` 에서
   `display=swap` 으로 받고 있었다. 렌더는 **컷마다 헤드리스 크롬을 새로 띄우고**
   `document.fonts.ready` 를 기다리지 않는다. `swap` 은 «늦으면 대체 서체로 먼저 그린다»
   이므로 스크린샷이 그 자리에 걸린 프레임은 시스템 고딕으로 구워진다. 프레임마다
   따로 경쟁하니 **한 편 안에서 서체가 오간다.**

   위험한물건 편 실측: 자막 21장 중 **6장이 잉크 밀도 0.041~0.049**, 나머지 15장은
   0.062~0.099. 렌더는 «성공»이고 치수·자막 규격·픽셀 게이트가 **전부 통과했다** —
   규격이 아니라 서체가 틀린 것이라 어느 자도 안 재고 있었다.

두 축:
  F1 (정적) 원격 폰트 참조가 남았나 · 로컬 파일이 실재하나 — 원인 쪽
  F2 (산출물) 자막 프레임들의 **획 두께**가 한 서체로 보이나 — 증상 쪽
      🔴 둘 다 필요하다. F1 만 있으면 «다른 경로로 대체 서체가 나오는» 경우를 놓치고,
      F2 만 있으면 원인을 못 짚는다.
      🔴 F2 는 처음에 «잉크 밀도»(흰 화소 / 흰 글자 전체의 bounding box)였고
         **틀린 자를 재고 있었다** — 자세한 것은 아래 SW_FLOOR 주석. 2026-08-27 에
         획 두께로 바꿨고, `scripts/check-fonts.test.sh` 가 양성·음성 대조를 같이 돌린다.

사용법:
    python3 scripts/check-fonts.py                                  # F1 만 (레포 검사)
    python3 scripts/check-fonts.py output/drafts/{슬러그}            # F1 + F2
"""
import glob
import json
import os
import re
import subprocess
import sys

try:
    import numpy as np
    from PIL import Image
    _PIX = True
except ImportError:
    # 🔴 check-render.py 와 같은 장치 — 이 기계엔 파이썬이 여럿이고 PIL 은 하나에만 있다.
    #    «게이트가 안 돌면 통과가 아니라 안 본 것»이므로 가진 인터프리터를 찾아 다시 실행한다.
    _PIX = False
    if os.environ.get("_LT_REEXEC") != "1":
        _c = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                            "/opt/*conda*/bin/python3")
              for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
             ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
        for _py in _c:
            if not os.path.exists(_py) or os.path.realpath(_py) == os.path.realpath(sys.executable):
                continue
            if subprocess.run([_py, "-c", "import numpy, PIL"], capture_output=True).returncode:
                continue
            sys.exit(subprocess.run([_py] + sys.argv,
                                    env=dict(os.environ, _LT_REEXEC="1")).returncode)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
# 🔴 «이 컷이 `.rc` 로 그려지나»는 **한 곳**에서만 센다 — 검사기마다 세면 갈린다.
#    (2026-08-29 · 여기가 `rcard` 만 보는 바람에 `rpeek` 만 있는 컷이 표본에서 빠졌다)
from _reel_cuts import rc_cut_numbers          # noqa: E402
REMOTE = re.compile(r"fonts\.(googleapis|gstatic)\.com")
# 🔴 **밀도가 아니라 «획 두께»를 잰다** (2026-08-27 고침 · 사용자 실측 보고).
#    첫 판은 밀도 = 흰 화소 / **흰 글자 전체의 bounding box** 였다. 그 상자는 제목 띠부터
#    자막 아랫줄까지를 통째로 감싸는데, 그 사이에 **리스트 판·연구 카드**(통짜 흰 판)가
#    끼면 잉크가 한 번에 30만 화소씩 불어난다. 실측(잘크는신호 23장):
#        판이 있는 프레임 0.375~0.485  ·  판이 없는 «순수 자막» 프레임 0.069~0.097
#    6배 차이다 — 그래서 **판이 없는 멀쩡한 프레임 6장이 반려됐다.** 재고 8편 중 6편이
#    같은 이유로 걸렸고, 정작 사고가 났던 위험한물건 편은 통과했다. 재는 자가 서체가
#    아니라 «화면에 흰 판이 몇 개 있나»를 재고 있었다.
#
#    획 폭 w · 길이 L 인 획은 넓이 wL · 테두리 ≈ 2L 이므로
#        획 두께 ≈ 2 × 잉크 / 테두리 화소
#    글자 수·줄 수에 안 흔들리고 **서체가 바뀌면 바로 흔들린다.**
#
#    🔴 문턱은 **양성 대조**에서 나왔다 — 사고를 재현하지 않은 문턱은 추측이다.
#    같은 글 8줄을 자막과 같은 80px(7.4cqw×1080)로 구워 재면:
#        Jua (정상)          획 9.54   ← 글 8줄 사이 폭 0.944~1.012
#        Apple SD 고딕(대체)  획 5.11   → Jua 의 0.536
#        AppleGothic (대체)   획 4.90   → 0.513
#        Helvetica   (대체)   획 4.05   → 0.424
#    재고 11편(드래프트·승인·보관) 실측은 편 중앙값 대비 **0.892~1.070** 이었다.
#    두 무리 사이가 비어 있으므로 그 사이에 둔다.
#    🔴 **문턱을 넓혀 통과시킨 게 아니다 — 지표를 바꿔서 두 무리가 갈라졌다.**
#    ADR-0089 가 잡으려던 사고(한 편 안에서 서체가 오감)는 그대로 잡힌다.
SW_FLOOR = 0.72   # 정상 최저 0.892 에서 −27% · 대체 서체 최고 0.536 에서 +34%
SW_CEIL = 1.35    # 🔴 위쪽도 본다. 옛 밀도는 «짧은 줄이 촘촘»해서 +53% 까지 흔들려
                  #    아래쪽만 볼 수밖에 없었지만, 획 두께는 재고 11편에서 +7% 가 최대다.
                  #    더 «굵은» 대체 서체도 잡으라고 연다 (정상 최고 1.070 에서 +26%).


def _iter_repo_files():
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    try:
        from _repo_files import repo_files          # 한글 경로 안전 (CLAUDE.md §9)
        return list(repo_files())
    except Exception:
        out = []
        for base in ("brand", "docs", "scripts"):
            out += glob.glob(os.path.join(ROOT, base, "**", "*"), recursive=True)
        return out


def check_static():
    fails = []
    for p in _iter_repo_files():
        ap = p if os.path.isabs(p) else os.path.join(ROOT, p)
        if not os.path.isfile(ap):
            continue
        if os.path.splitext(ap)[1].lower() not in (".css", ".html"):
            continue
        # 🔴 **렌더가 읽는 파일만 본다.** 승인 페이지·교정 책상(`output/**/*.html`)은
        #    사람이 브라우저로 여는 것이고, 브라우저는 폰트를 기다린 뒤 다시 그린다 —
        #    거기 원격 폰트가 있는 건 사고가 아니다. 헤드리스 스크린샷만 «한 장»에
        #    갇히므로 대상은 `brand/`(템플릿·CSS) 다.
        rel0 = os.path.relpath(ap, ROOT)
        if "_versions" in ap or not rel0.startswith("brand" + os.sep):
            continue
        try:
            txt = open(ap, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError):
            continue
        for ln, line in enumerate(txt.splitlines(), 1):
            if not REMOTE.search(line):
                continue
            # 주석 줄은 이력이다 — 지우면 안 되는 것이라 세지 않는다 (ship-check ①-3 과 같은 처방)
            st = line.strip()
            if st.startswith(("*", "/*", "//", "<!--")) or " * " in st[:4]:
                continue
            rel = os.path.relpath(ap, ROOT)
            fails.append(f"F1 {rel}:{ln} 원격 폰트 참조 — 렌더가 컷마다 크롬을 새로 띄우고 "
                         f"fonts.ready 를 안 기다려서 «어떤 프레임만» 대체 서체로 구워진다. "
                         f"brand/fonts/ 의 파일을 @font-face 로 쓰세요 (ADR-0089)")
    # 🔴 Gaegu·GowunBatang 은 2026-09-11 «속마음극장 커버 규격»이 더한 얼굴이다
    #    (인용 = 아이 손글씨 · 워드마크 = 극장 명조). 빠지면 조용히 대체 서체가 된다.
    # 🔴 Pretendard 셋은 2026-10-02 «훅 박스 v2» 가 더한 얼굴이다 (ADR-0607) —
    #    ExtraBold 소리 낸 말 · Bold 훅 박스 · Medium 속마음. 셋이 각각 다른 일을 한다.
    for f in ("Jua-400", "GowunDodum-400", "Quicksand-400", "Quicksand-500",
              "Quicksand-600", "Quicksand-700", "Gaegu-400", "GowunBatang-700",
              "Pretendard-Medium", "Pretendard-Bold", "Pretendard-ExtraBold"):
        p = os.path.join(ROOT, "brand", "fonts", f + ".woff2")
        if not os.path.exists(p):
            fails.append(f"F1 brand/fonts/{f}.woff2 없음 — @font-face 가 가리키는 파일이 "
                         f"빠지면 조용히 대체 서체가 된다")
    return fails


def _bands(mask):
    """이어진 «행 구간»으로 자른다 — check-render.py R11-5 와 같은 방식.

    🔴 **가까운 구간을 병합하지 않는다.** 「가까우면 하나」는 위쪽 판을 제목에 흡수시키는
       사고를 낸다(그 파일 R11-5 주석이 경고하는 바로 그것). 여기선 구간을 그대로 두고
       **자리와 높이**로 고른다.
    """
    rs = np.where(mask.any(1))[0]
    out, s = [], int(rs[0])
    for i in range(1, len(rs)):
        if rs[i] != rs[i - 1] + 1:
            out.append((s, int(rs[i - 1])))
            s = int(rs[i])
    out.append((s, int(rs[-1])))
    return out


def _cap_bands(mask):
    """자막 구역의 «글자 줄» 후보 — 제목 띠와 통짜 판을 뺀다.

    · 자리: `.cap{bottom:28%}` 이라 자막 잉크는 화면 아래쪽에만 앉는다. 0.575·H 는
      1920 에서 **1104** — check-render.py `CAP_TOP_MIN` 과 같은 값이다(거기가 옮기면
      여기도 같이 옮긴다). 상수를 새로 만드는 대신 **비율로** 적어 치수에 안 매인다.
    · 높이: 자막 한 줄은 `font-size:7.4cqw`(≈W 의 11%)를 넘지 않는다. 0.25·W 는 그
      두 배가 넘는 여유고, 리스트 판·연구 카드(실측 높이 292~1008px)는 여기서 걸러진다.
      🔴 판을 안 걷으면 **판이 곧 «글자»로 세어져** 획 두께가 50 을 넘는다(실측 55~190).
    """
    h, w = mask.shape
    return [(y0, y1) for y0, y1 in _bands(mask)
            if y0 >= 0.575 * h and (y1 - y0 + 1) <= 0.25 * w]


def _stroke(mask):
    """획 두께 ≈ 2 × 잉크 / 테두리 화소. 글자 수·줄 수에 안 흔들리는 «서체» 지표다."""
    ink = int(mask.sum())
    p = np.zeros((mask.shape[0] + 2, mask.shape[1] + 2), bool)
    p[1:-1, 1:-1] = mask
    inner = (p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
    edge = ink - int(inner.sum())
    return (2.0 * ink / edge) if edge else 0.0


def _line_height(per):
    """편의 «자막 한 줄 높이» — 잉크로 가중한 중앙값.

    🔴 자막 구역엔 자막만 앉지 않는다. 출처 한 줄(`font-size:2.4cqw` · 실측 높이 24px ·
       잉크 572)이 같은 구역에 있고, 그냥 세면 표본 수가 비슷해 중앙값이 그리로 끌린다.
       실측: 그 24px 줄이 섞이면 획 두께가 10.43 → 8.44 로 내려가 **멀쩡한 프레임이
       「서체가 갈렸다」로 반려됐다**(거짓말·말안듣는게아니에요 편).
       잉크로 가중하면 자막이 30배 무거워 흔들리지 않는다.
    🔴 절대 픽셀 상수로 못 박지 않는다 — 편마다 자막 크기가 다르다(재고 실측 획 8.2 vs 10.2).
    """
    hs = sorted((y1 - y0 + 1, ink) for _, _, bs, *_ in per for y0, y1, ink in bs)
    half = sum(i for _, i in hs) / 2.0
    acc = 0
    for h, i in hs:
        acc += i
        if acc >= half:
            return h
    return hs[-1][0]


def check_frames(folder):
    if not _PIX:
        return ["F2 를 못 돌렸습니다 — numpy/PIL 을 가진 파이썬을 찾지 못했습니다. "
                "«안 본 것»을 «통과»로 세지 않습니다"]
    fr = os.path.join(folder, "frames")
    ps = sorted(glob.glob(os.path.join(fr, "f-[0-9]*.png")),
                key=lambda x: [int(v) for v in re.findall(r"\d+", os.path.basename(x))])
    if len(ps) < 3:
        print(f"   ✓ 자막 프레임 {len(ps)}장 — 비교할 표본이 아닙니다")
        return []
    # 🔴 **자막이 두 종류가 됐다** (2026-08-28 · ADR-0129). 연기 자막은 «흰 형광펜 상자
    #    + 네이비 글자», 선생님 자막은 예전 «흰 글자 + 외곽선» 그대로다. 둘을 한 통에
    #    넣고 중앙값을 내면 **상자가 획으로 세어져** 중앙값이 15.7 로 뛰고, 멀쩡한 선생님
    #    자막이 0.65배로 떨어져 «다른 서체»로 반려된다(실측 6장). 오탐이지 발견이 아니다.
    #    👉 ①종류마다 **재는 화소가 다르다**(형광펜은 어두운 글자, 나머지는 흰 글자)
    #       ②비교도 **종류 안에서만** 한다. 서체가 갈리는 사고는 종류 안에서 잡힌다.
    #    🔴 종류는 **템플릿과 같은 산식**으로 가른다 (2026-08-29 · `_reel_cuts.py`).
    #       예고 컷(`rpeek`)도 `.frame.s.rc` 로 그려져 **흰 글자** 자막이다 — 여기서
    #       `rcard` 만 보면 그 프레임을 «연기»로 보고 어두운 화소를 재고, 한 톨도 없으니
    #       `txt.any()` 가 거짓이 되어 **표본에서 조용히 빠진다**(반려가 아니라 헛돎).
    _rc = set()
    try:
        _sb = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        _rc = rc_cut_numbers(_sb.get("cuts"))
    except Exception:
        pass

    def _is_rc(path):
        m = re.match(r"f-(\d+)-\d+\.png$", os.path.basename(path))
        return bool(m) and int(m.group(1)) in _rc

    # 🔴 **연기 자막이 두 갈래가 됐다** (2026-09-20 · 사장님 「대사는 뒤에 하얀 배경 없이
    #    quote 로, 하얀색 폰트 + 검정 얇은 아웃라인」). 소리 내어 하는 말(`cuts[].voWho` 가
    #    찬 컷)은 **형광펜을 벗고 흰 글자 + 외곽선**으로 그린다 — 선생님 자막과 같은 모양이다.
    #    👉 **재는 자를 모양에 맞춰야 한다.** 형광펜은 «어두운 글자»를, 외곽선 자막은
    #    «밝은 글자»를 잰다. 안 가르면 외곽선(얇다)을 글자로 재서 획이 0.27배로 떨어지고
    #    멀쩡한 프레임이 F2 로 반려된다(실측 2.02 vs 중앙값 7.50).
    #    그리고 **표본도 따로 센다** — 렌더 방식이 다르면 획 두께의 중앙값이 다른 게 정상이다.
    _said = set()
    try:
        for _c in (_sb.get("cuts") or []):
            if not _c.get("rcard") and (_c.get("voWho") or []):
                _said.add(int(_c.get("n")))
    except Exception:
        pass

    def _is_said(path):
        m = re.match(r"f-(\d+)-\d+\.png$", os.path.basename(path))
        return bool(m) and int(m.group(1)) in _said

    per = []
    for p in ps:
        a = np.asarray(Image.open(p).convert("RGBA"))
        # 자막 «흰 글자» = 알파도 밝기도 높은 화소. 검은 외곽선(-webkit-text-stroke)은
        # 글자 **뒤에** 깔리므로(paint-order:stroke fill) 여기 안 들어온다 — 재는 것은
        # 서체가 그린 획 그 자체다.
        # 🔴 형광펜 자막은 반대다 — 흰 것은 «상자»고 글자는 어둡다. 그래서 어두운 화소를 잰다.
        if _is_rc(p) or _is_said(p):
            txt = (a[:, :, 3] >= 200) & (a[:, :, :3].max(axis=2) >= 200)
        else:
            txt = (a[:, :, 3] >= 200) & (a[:, :, :3].max(axis=2) < 110)
        if not txt.any():
            continue
        cb = _cap_bands(txt)
        if not cb:
            continue
        per.append((os.path.basename(p), txt,
                    [(y0, y1, int(txt[y0:y1 + 1].sum())) for y0, y1 in cb],
                    "선생님" if _is_rc(p) else ("대사" if _is_said(p) else "연기")))
    if len(per) < 3:
        print(f"   ✓ 자막 프레임 {len(per)}장 — 비교할 표본이 아닙니다")
        return []
    href = _line_height(per)
    rows = []
    for name, txt, bs, kind in per:
        keep = [(y0, y1) for y0, y1, _ in bs
                if 0.6 * href <= (y1 - y0 + 1) <= 1.6 * href]
        if not keep:
            continue
        m = np.zeros_like(txt)
        for y0, y1 in keep:
            m[y0:y1 + 1] = txt[y0:y1 + 1]
        if int(m.sum()) < 1000:      # 글자 한 톨 수준 — 재도 뜻이 없다
            continue
        rows.append((name, _stroke(m), kind))
    if len(rows) < 3:
        print(f"   ✓ 자막 프레임 {len(rows)}장 — 비교할 표본이 아닙니다")
        return []
    out = []
    for kind in ("연기", "대사", "선생님"):
        grp = [(n, v) for n, v, k in rows if k == kind]
        if len(grp) < 3:
            if grp:
                print(f"   ✓ {kind} 자막 {len(grp)}장 — 비교할 표본이 아닙니다")
            continue
        vals = sorted(v for _, v in grp)
        med = vals[len(vals) // 2]
        off = [(n, v) for n, v in grp if not (med * SW_FLOOR <= v <= med * SW_CEIL)]
        if off:
            lst = " · ".join(f"{n} 획 {v:.2f}({v / med:.2f}배)" for n, v in off)
            out.append(f"F2 {kind} 자막 {len(off)}장이 다른 서체로 보입니다 (획 두께 "
                       f"중앙값 {med:.2f} · 허용 {SW_FLOOR:.2f}~{SW_CEIL:.2f}배): {lst} — "
                       f"프레임을 다시 렌더하세요. 대체 서체는 중앙값의 **0.5배쯤**으로 "
                       f"떨어집니다(양성 대조: Apple SD 고딕 0.536 · AppleGothic 0.513). "
                       f"원인이 원격 폰트면 F1 이 같이 잡습니다 (ADR-0089)")
        else:
            print(f"   ✓ {kind} 자막 {len(grp)}장 서체 일관 (획 두께 중앙값 {med:.2f} · "
                  f"폭 {vals[0] / med:.2f}~{vals[-1] / med:.2f}배 · 한 줄 {href}px)")
    return out


def main():
    fails = check_static()
    if not fails:
        print("   ✓ 원격 폰트 참조 0건 · brand/fonts/ 6개 실재")
    if len(sys.argv) > 1:
        fails += check_frames(sys.argv[1].rstrip("/"))
    if fails:
        print("❌ 서체 검사 실패:")
        for f in fails:
            print("   - " + f)
        sys.exit(1)
    print("✅ 서체 검사 통과")


if __name__ == "__main__":
    main()
