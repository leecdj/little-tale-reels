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
  F2 (산출물) 자막 프레임들의 잉크 밀도가 한 서체로 보이나 — 증상 쪽
      🔴 둘 다 필요하다. F1 만 있으면 «다른 경로로 대체 서체가 나오는» 경우를 놓치고,
      F2 만 있으면 원인을 못 짚는다.

사용법:
    python3 scripts/check-fonts.py                                  # F1 만 (레포 검사)
    python3 scripts/check-fonts.py output/drafts/{슬러그}            # F1 + F2
"""
import glob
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
REMOTE = re.compile(r"fonts\.(googleapis|gstatic)\.com")
# 밀도 편차 상한. 실측 근거: 사고 편에서 정상 15장이 0.062~0.099(중앙값 0.0646),
# 대체 서체 6장이 0.041~0.049 였다 — 중앙값 대비 −24%~−37%.
# 정상 15장 안의 폭은 중앙값 대비 −4%~+53% 로 «글자 수»가 밀도를 크게 흔든다(짧은 줄이 촘촘).
# 그래서 위쪽은 안 보고 **아래쪽만** 본다 — 대체 서체는 늘 «더 얇다»(획이 가늘다).
DENS_FLOOR = 0.82   # 중앙값의 이 비율 아래면 반려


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
    for f in ("Jua-400", "GowunDodum-400", "Quicksand-400", "Quicksand-500",
              "Quicksand-600", "Quicksand-700"):
        p = os.path.join(ROOT, "brand", "fonts", f + ".woff2")
        if not os.path.exists(p):
            fails.append(f"F1 brand/fonts/{f}.woff2 없음 — @font-face 가 가리키는 파일이 "
                         f"빠지면 조용히 대체 서체가 된다")
    return fails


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
    rows = []
    for p in ps:
        a = np.asarray(Image.open(p).convert("RGBA"))
        # 자막 «흰 글자» = 알파도 밝기도 높은 화소
        txt = (a[:, :, 3] >= 200) & (a[:, :, :3].max(axis=2) >= 200)
        if not txt.any():
            continue
        # 🔴 **자막만 잰다 — 화면 전체가 아니다** (2026-08-27 실측 오탐).
        #    옛 판은 흰 글자 전체의 bbox 를 썼는데, 그 상자는 **제목 띠 글자부터 자막까지**를
        #    한 덩어리로 감싼다(실측: 어느 프레임이든 상자 높이가 1091px 로 같았다).
        #    그러면 밀도가 «그 프레임에 글자가 얼마나 많나»가 되고, 리스트 판이 뜨는 컷은
        #    0.42, 짧은 자막만 있는 컷은 0.063 이 나온다 — **6.7배**다. 서체와 무관하다.
        #    실제로 이미읽고있어요 편에서 짧은 자막 4장이 「다른 서체」로 반려됐다.
        #    👉 흰 글자 행을 덩어리로 끊고 **맨 아래 덩어리(=자막)** 만 잰다.
        rs = np.where(txt.any(1))[0]
        segs, s0 = [], rs[0]
        for k in range(1, len(rs)):
            if rs[k] - rs[k - 1] > 12:
                segs.append((s0, rs[k - 1])); s0 = rs[k]
        segs.append((s0, rs[-1]))
        y0, y1 = segs[-1]
        band = txt[y0:y1 + 1]
        if not band.any():
            continue
        cs = np.where(band.any(0))[0]
        h = int(y1 - y0 + 1)
        w = int(cs.max() - cs.min() + 1)
        rows.append((os.path.basename(p), int(band.sum()) / (h * w)))
    if len(rows) < 3:
        return []
    vals = sorted(v for _, v in rows)
    med = vals[len(vals) // 2]
    thin = [(n, v) for n, v in rows if v < med * DENS_FLOOR]
    if thin:
        lst = " · ".join(f"{n} {v:.4f}" for n, v in thin)
        return [f"F2 자막 {len(thin)}장이 다른 서체로 보입니다 (잉크 밀도 중앙값 {med:.4f} 의 "
                f"{DENS_FLOOR:.0%} 아래): {lst} — 프레임을 다시 렌더하세요. 원인이 "
                f"원격 폰트면 F1 이 같이 잡습니다 (ADR-0089)"]
    print(f"   ✓ 자막 {len(rows)}장 서체 일관 (잉크 밀도 중앙값 {med:.4f} · "
          f"최저 {min(v for _, v in rows):.4f})")
    return []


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
