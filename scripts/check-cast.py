#!/usr/bin/env python3
"""배우 얼굴 일관성 검사 — 편 안의 컷들이 «같은 아이»인가.

왜 생겼나 (2026-08-26 사용자 판정):
  「밀리 이미지 일관성 화풍이 안 이어져 — 유일하게 셋째만 밀리 얼굴이 일관성 있게 되네.
   옷은 바껴도 되는데 얼굴 외모는 항상 동일해야 해」

  실측하니 잠금이 **반쪽**이었다:
    ① 참조 시트 자동 부착 (`gen-scenes.sh`)        ✅ 있었다
    ② 머리 **색** HEX 잠금 (`scene-prompt.py`)      ✅ 있었다
    ③ **얼굴** 잠금 문구                            ❌ 0곳
    ④ 기계 게이트                                   ❌ 없음
  색만 잠그고 생김새를 안 잠갔으니 «머리색은 늘 주황인데 얼굴형·눈이 컷마다 갈리는»
  상태가 나왔다. ③은 `scene-prompt.py` FACE_LOCK 이 메우고, ④가 이 파일이다.

🔴 **픽셀 통계로는 못 가른다 — 실측으로 확인하고 버린 길이다.**
  머리 덩어리 종횡비 · 얼굴/머리 폭비 · 눈 가로폭을 재서 드리프트 판과 교정 판을
  갈라 보려 했는데, **교정 판의 분산이 오히려 더 컸다**(0.823~1.132 vs 0.832~1.082).
  그 값들이 재는 건 얼굴이 아니라 **구도와 포즈**다(클로즈업이냐 전신이냐, 고개를
  돌렸냐). `check-render.py` 머리글의 「배우 외형 드리프트 — 머리 길이는 색 분포로
  구분되지 않는다. 사람이 본다」가 옳았다.
  🔴 안 갈리는 지표로 게이트를 세우면 **없느니만 못하다** — 통과가 «확인했다»로 읽힌다
  (CLAUDE.md §9 「안 터지고 조용히 틀리는 자리」).

🔴 **모델에게 «같은 아이인가»를 묻는 것도 실패했다 — 회귀 시험으로 확인했다.**
  음성(`check-voice-align.py` STT)처럼 되면 좋겠는데, 얼굴은 안 됐다. 같은 검사를
  드리프트 판과 교정 판에 돌린 실측:
    · 예/아니오로 물으면 → **둘 다 «같은 아이»로 통과**했다(만화체가 비슷하면 후하다)
    · 캐릭터 시트 대비 0~100 점을 강제하면 → 드리프트 최저 73 · 교정 최저 78 로 **겹쳤다**
      (게다가 사용자가 «유일하게 일관성 있다»고 집은 컷을 모델은 78 로 제일 낮게 봤다)
  즉 **모델의 눈금이 사용자의 눈금과 다르다.** 문턱을 어디에 둬도 한쪽이 틀린다.

👉 그래서 이 파일은 **자동 판정을 하지 않는다.** 대신 이 저장소가 이미 쓰는 방식을 따른다 —
  `R11-9`/`R11-13` 의 «수용 파일»: 기계가 못 재는 판정은 **사람이 보게 만들고, 봤다는
  근거를 파일로 남긴다.** 이 검사가 하는 일 셋:
    ① 컷마다 얼굴을 오려 한 장짜리 대조 시트를 굽는다(`cast-sheet.png`)
    ② 모델에게 점수를 물어 **어느 칸부터 볼지** 순서를 매겨 준다(판정이 아니라 안내다)
    ③ `scenes/.cast.accept` 가 없으면 실패한다 — 사람이 시트를 보고 근거를 적어야 통과
  ②를 «통과 조건»으로 쓰지 않는 이유가 위 실측이다. 안 갈리는 지표를 문턱으로 쓰면
  통과가 «확인했다»로 읽힌다(CLAUDE.md §9).

사용법:
  python3 scripts/check-cast.py output/drafts/{슬러그}
  python3 scripts/check-cast.py output/drafts/{슬러그} --sheet   # 대조 시트만 굽고 끝
"""
import argparse
import base64
import importlib.util
import json
import os
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# 🔴 PIL 은 이 기계의 파이썬 중 하나(anaconda)에만 있다 — `check-render.py` 머리글의
#    실측 그대로다. 게이트가 «안 도는» 것과 «통과»는 로그에서 구분이 안 가므로,
#    사람에게 설치를 시키는 대신 가진 인터프리터를 찾아 자신을 다시 실행한다.
try:
    from PIL import Image  # noqa: F401
except ImportError:
    import glob
    import subprocess
    if os.environ.get("_LT_REEXEC") != "1":
        cands = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                               "/opt/*conda*/bin/python3")
                 for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
                ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
        for py in cands:
            if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
                continue
            if subprocess.run([py, "-c", "import PIL"], capture_output=True).returncode:
                continue
            print(f"· PIL 이 없어 {py} 로 다시 실행합니다")
            sys.exit(subprocess.run([py] + sys.argv,
                                    env=dict(os.environ, _LT_REEXEC="1")).returncode)
    sys.exit("❌ Pillow 를 가진 파이썬을 못 찾았습니다: pip install pillow")

# 얼굴이 사는 세로 구간 — 장면 규격이 정수리 22~27% · 턱 55% 선이라 그 범위를 넉넉히 판다
FACE_BAND = (0.15, 0.58)
# 🔴 모델에게 보내는 시트의 한 칸 너비. 너무 작으면 사람이 못 보는 걸 모델도 못 본다 —
#    -8f 세션이 270px 썸네일로 흐림/선명을 반대로 읽은 실측이 있다(2026-08-26).
TILE_W = 420


def load_va():
    spec = importlib.util.spec_from_file_location("va", ROOT / "scripts" / "check-voice-align.py")
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def face_sheet(folder, out_png):
    """컷마다 얼굴 띠를 오려 세로로 붙인다 — 이름표는 안 넣는다(모델이 글자를 읽지 않게)."""
    from PIL import Image
    scenes = sorted((folder / "scenes").glob("cut*.png"),
                    key=lambda p: int("".join(c for c in p.stem[3:] if c.isdigit()) or 0))
    scenes = [p for p in scenes if "-a" not in p.stem and not p.stem.startswith("_")]
    if len(scenes) < 2:
        return None, []
    tiles, names = [], []
    for p in scenes:
        im = Image.open(p).convert("RGB")
        w, h = im.size
        crop = im.crop((0, int(h * FACE_BAND[0]), w, int(h * FACE_BAND[1])))
        crop = crop.resize((TILE_W, int(TILE_W * crop.height / crop.width)), Image.LANCZOS)
        tiles.append(crop); names.append(p.stem)
    sheet = Image.new("RGB", (TILE_W, sum(t.height + 6 for t in tiles)), (250, 250, 250))
    y = 0
    for t in tiles:
        sheet.paste(t, (0, y)); y += t.height + 6
    sheet.save(out_png)
    return out_png, names


def rank(key, va, sheet_png, names, sheet_ref):
    """모델에게 «어느 칸이 시트와 덜 닮았나» 순서를 물어본다 — **판정이 아니라 안내다.**

    점수 자체는 문턱으로 못 쓴다(머리글 실측). 쓸 수 있는 건 **순서**다 —
    사람이 시트를 볼 때 어디부터 보면 되는지 알려 주는 용도다.
    """
    def _img(p):
        return {"inline_data": {"mime_type": "image/png",
                                "data": base64.b64encode(pathlib.Path(p).read_bytes()).decode()}}
    prompt = (
        "첫 번째 이미지는 이 아이의 공식 캐릭터 시트다. 두 번째 이미지는 한 편의 컷마다 "
        f"그 아이 얼굴만 오려 위에서 아래로 {len(names)}칸으로 붙인 것이다(맨 위가 1번).\n\n"
        "각 칸이 시트의 아이와 얼마나 같은 얼굴인지 0~100 으로 매겨라.\n"
        "· 볼 것 — 얼굴형·턱선, 눈 크기, 눈 사이 간격, 눈썹, 코, 볼터치 위치, "
        "머리 곱슬의 굵기·길이·부피.\n"
        "· 무시할 것 — 표정, 고개 방향, 옷, 배경, 조명, 크기.\n\n"
        'JSON 만: {"scores":[{"n":1,"score":0,"note":"무엇이 다른가 짧게"}, ...]}')
    out = va.gemini(key, [_img(sheet_ref), _img(sheet_png), {"text": prompt}], response_json=True)
    rows = json.loads(out).get("scores", [])
    return sorted(((names[r["n"] - 1], int(r["score"]), str(r.get("note", "")).strip())
                   for r in rows if 1 <= r.get("n", 0) <= len(names)), key=lambda x: x[1])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--sheet", action="store_true", help="대조 시트만 굽고 끝낸다")
    a = ap.parse_args()
    folder = pathlib.Path(a.folder)
    if not (folder / "scenes").is_dir():
        sys.exit(f"❌ scenes/ 가 없다: {folder}")

    out = folder / "cast-sheet.png"
    sheet, names = face_sheet(folder, out)
    if not sheet:
        print("   ⏭  장면이 2장 미만 — 견줄 게 없다"); return 0
    print(f"   🖼  {out} — 얼굴 {len(names)}칸 ({', '.join(names)})")
    if a.sheet:
        return 0

    ref = ROOT / "brand" / "assets" / "character" / "milli-cut.png"
    if ref.exists():
        try:
            va = load_va()
            for nm, sc, note in rank(va.env_key(), va, sheet, names, ref)[:3]:
                print(f"      · {nm} {sc}점 — {note[:52]}")
            print("      (점수는 «어디부터 볼지»만 알려 준다 — 통과 조건이 아니다. 머리글 실측 참조)")
        except Exception as e:                       # 모델이 죽어도 사람 판정은 계속돼야 한다
            print(f"      · 점수 안내를 못 받았다({type(e).__name__}) — 시트만 보고 판정하라")

    acc = folder / "scenes" / ".cast.accept"
    why = acc.read_text(encoding="utf-8").strip() if acc.exists() else ""
    if len(why) >= 10:
        print(f"   ✓ 사람이 시트를 보고 수용했다 — {why.splitlines()[0][:70]}")
        return 0
    print("   ❌ 배우 얼굴을 아직 사람이 안 봤다 — 위 시트를 **원본 크기로** 열어 보라")
    print("      (축소하면 한 프레임·수십 픽셀짜리 차이가 평균에 묻힌다 — 2026-08-26 실측)")
    print(f"      괜찮으면 {acc} 에 근거를 적어라(10자 이상).")
    print("      갈렸으면: 제일 나은 컷을 «기준 배우»로 정하고 나머지를 그 그림을 **두 번째")
    print("      참조**로 붙여 다시 뽑아라 —")
    print("      ./scripts/gen-scene.sh <폴더>/scenes/cutN.png \"$(cat <폴더>/scenes/cutN.prompt.txt)\" \\")
    print("        brand/assets/character/milli-cut.png,<폴더>/scenes/<기준>.png 9:16")
    return 1


if __name__ == "__main__":
    sys.exit(main())
