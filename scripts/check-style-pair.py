#!/usr/bin/env python3
"""클립을 태우기 전에 **시작·끝 프레임의 화풍과 의상**을 기계로 본다 (ADR-0129).

🔴 왜 생겼나 (2026-08-28 사용자 실측 「영상 화풍이 달라져 첫 2개 이미지봐봐」):
  안가면안돼(cast=flat)의 시작 프레임 3장(cut0-a·1-a·3-a)이 3D 로 생성됐는데
  끝 프레임은 플랫이었다. Kling 은 두 그림 사이를 보간하므로 **클립이 화풍 모핑**이
  됐고, 기존 게이트(계약·렌더·픽셀·층2)는 넷 다 이걸 못 본다 — 구도·자막 검사지
  화풍 검사가 아니라서. 2중 앵커(ADR-0120)는 «생성 입력»이고, 이건 «생성 결과» 검사다.

판정 방법: 편 앵커(scenes/.anchor.png)를 기준 C 로 놓고, 컷마다 (C, 시작 A, 끝 B)
셋을 Gemini 비전에 줘 «A·B 가 C 와 같은 렌더링 화풍인가»만 묻는다. 구도·표정·조명
차이는 판정에서 뺀다. 초상 384px 로 줄여 보낸다(비용 ≈0).

사용법:
  python3 scripts/check-style-pair.py output/drafts/{슬러그}            # 장면 컷 전부
  python3 scripts/check-style-pair.py output/drafts/{슬러그} --cut 0    # 한 컷만
종료 코드: 0 = 전 컷 일치 **또는 판정할 짝이 아예 없다** · 1 = 어긋난 컷이 있다 (어느 쪽이 틀렸는지 찍어 준다)
🔴 앵커(`scenes/.anchor.png`)는 **판정할 컷이 남았을 때만** 요구한다 — 짝이 0건인
  편에서 «기준이 없다»로 막으면 설계대로 만든 것을 사고로 보는 것이다 (2026-09-20).
"""
import argparse
import base64
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
# 🔴 gemini-2.5-flash 는 이 키에서 404 («no longer available to new users») — gen-copy.py 와 동일
MODEL = os.environ.get("GEMINI_VISION_MODEL", "gemini-3.6-flash")


def env_key():
    v = os.environ.get("GEMINI_API_KEY")
    if v:
        return v
    for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
        if line.startswith("GEMINI_API_KEY="):
            v = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not v:
        sys.exit("❌ GEMINI_API_KEY 없음 (.env)")
    return v


def small_jpg(p, tmpdir):
    """판정용 축소본 — 화풍은 384px 에서도 갈린다. 원본 png 를 그대로 보내면 토큰만 비싸다."""
    out = pathlib.Path(tmpdir) / (p.stem + ".jpg")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(p),
                    "-vf", "scale=384:-2", "-q:v", "5", str(out)], check=True)
    return out


def img_part(p):
    return {"inlineData": {"mimeType": "image/jpeg",
                           "data": base64.b64encode(p.read_bytes()).decode()}}


PROMPT = (
    "Image C is the style reference for an animated episode. Images A (start frame) and B "
    "(end frame) are the two ends of ONE 5-second shot — the same instant of story, before "
    "and after a small action.\n"
    "Judge TWO things separately.\n"
    "(1) STYLE: does each of A and B use the same rendering style as C — flat 2D vector art "
    "vs 3D CGI render vs painterly vs claymation? Differences in pose, expression, framing, "
    "background content or lighting direction do NOT count.\n"
    "(2) WARDROBE: do A and B show the SAME characters wearing the SAME outfit — same "
    "garment type and colour, same footwear (or bare feet), same hair? Within one shot only "
    "a few seconds pass, so clothing CANNOT change. Report a mismatch only when you can name "
    "the garment that differs. A person visible in one image and absent (out of frame) in the "
    "other is NOT a mismatch; neither are pose, expression, camera angle or lighting.\n"
    "Answer with STRICT JSON only, no markdown: "
    '{"a_matches_c": true|false, "b_matches_c": true|false, "why": "<one short sentence>", '
    '"wardrobe_same": true|false, "wardrobe_why": "<name the differing garment, or \"same\">"}'
)


def judge(key, ref, a, b):
    body = json.dumps({
        "contents": [{"parts": [
            {"text": PROMPT},
            {"text": "Image C (reference):"}, img_part(ref),
            {"text": "Image A (start frame):"}, img_part(a),
            {"text": "Image B (end frame):"}, img_part(b),
        ]}],
        "generationConfig": {"temperature": 0.0},
    }).encode()
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{MODEL}:generateContent?key={key}")
    req = urllib.request.Request(url, data=body, method="POST",
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        resp = json.load(r)
    txt = resp["candidates"][0]["content"]["parts"][0]["text"].strip()
    txt = txt.removeprefix("```json").removeprefix("```").removesuffix("```").strip()
    return json.loads(txt)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    folder = pathlib.Path(a.folder)
    d = json.loads((folder / "storyboard.json").read_text(encoding="utf-8"))
    # 🔴 **정지 컷은 안 본다** (`cuts[].still` · 2026-09-02 · K77 과 같은 판단).
    #    이 검사가 막는 사고는 「Kling 이 시작→끝 사이에서 옷을 갈아입힌다」다. 정지 컷은
    #    `stills-to-clips.sh` 가 **끝 그림 한 장**으로 켄번즈 클립을 굽는다 — 시작 그림은
    #    쓰이지 않고 두 그림 사이를 잇는 일도 없다. 그러니 «짝이 다르다»가 성립하지 않는다.
    #    🔴 `check-clip-motion.py` 가 이미 같은 이유로 `still` 을 뺐다(2026-09-01):
    #    「설계대로 만든 것을 «고장»으로 보고 15크레딧을 태우라고 권했다」. 그 자리를
    #    고칠 때 이 검사가 같이 안 고쳐졌다 — 필드가 하나인데 읽는 곳이 갈렸다.
    #    실측: 2026-09-02-말안듣는3가지이유 컷6 이 정지 컷인데 여기서만 반려됐고,
    #    시키는 대로 다시 구웠으면 **쓰이지도 않는 시작 그림** 때문에 $X 을 태웠다.
    _still = [c["n"] for c in d.get("cuts", [])
              if c.get("kind") == "scene" and not c.get("rcard") and c.get("still")]
    cuts = [c["n"] for c in d.get("cuts", [])
            if c.get("kind") == "scene" and not c.get("rcard") and not c.get("still")]
    if _still:
        print("  ⏭  정지 컷 %s — `cuts[].still` 이라 짝 검사에서 뺀다 "
              "(끝 그림 한 장만 쓴다 · 사이를 잇는 클립이 없다)"
              % ", ".join("컷%s" % n for n in _still))
    if a.cut is not None:
        cuts = [n for n in cuts if n == a.cut]
    # 🔴 **짝이 있는 컷만 본다** (2026-09-02 · ADR-0199). 컷 하나에 그림 하나가 기본이 되면서
    #    시작 그림은 `cuts[].startImg` 를 켠 컷에만 생긴다. 이 검사가 막는 사고
    #    (「Kling 이 시작→끝 사이에서 옷을 갈아입힌다」)는 **두 그림을 이을 때만** 성립한다.
    #    파일이 있으면 재고 편이라 그것도 본다 — 그 시절엔 이 필드가 없었다.
    _by_n = {c["n"]: c for c in d.get("cuts", []) if "n" in c}
    _nopair = [n for n in cuts
               if not (_by_n.get(n, {}).get("startImg")
                       or (folder / "scenes" / f"cut{n}-a.png").exists())]
    cuts = [n for n in cuts if n not in _nopair]
    if _nopair:
        print("  ⏭  그림 짝이 없는 컷 %s — 이 검사의 대상이 아니다 "
              "(컷 하나에 그림 하나 · `cuts[].startImg` 로 부른다 · ADR-0199)"
              % ", ".join("컷%s" % n for n in _nopair))
    # 🔴 **여기가 앵커를 요구하는 자리다 — 필터 «뒤»다** (2026-09-20 · 저리가 편 실측).
    #    2026-09-02 에 위 두 필터(`still`·짝 없음)가 생길 때 앵커 검사는 맨 위에 그대로
    #    남았다. 그래서 «판정할 것이 0건»인 편이 «기준이 없다»로 **막혔다** — 장면 컷 4개가
    #    전부 `startImg` 를 안 켠 저리가 편이 여기서 죽었고, 사람이 우회로 끝 그림을
    #    `.anchor.png` 로 복사했다. 그 앵커는 판정에 **한 번도 쓰이지 않는다**(잴 컷이
    #    없으니 `judge()` 가 안 돈다) — 존재만으로 통과시킨 것이라 가드가 무의미해졌다.
    #    🔴 `check-pair-motion.py` 는 같은 날 ADR-0199 로 이 자리를 옳게 고쳤다
    #    («짝이 없는 컷은 «못 쟀다»가 아니라 **잴 것이 없다**»). 짝인 검사기 둘 중
    #    하나만 고쳐진 것이고, 이 파일이 `still` 로 겪은 병(위 주석)의 재발이다.
    if not cuts:
        print("⏭  판정할 짝이 없다 — 이 편엔 시작·끝 두 그림을 잇는 컷이 없다 "
              "(컷 하나에 그림 하나가 기본 · `cuts[].startImg` 로 부른다 · ADR-0199)")
        return
    ref = folder / "scenes" / ".anchor.png"
    if not ref.exists():
        # 앵커가 없으면(첫 장 생성 전) 첫 끝 프레임이 기준이다 — gen-scenes 와 같은 규칙
        # 🔴 여기까지 왔다 = **실제로 판정할 컷이 남았다.** 그때만 하드로 막는다.
        sys.exit(f"❌ 편 앵커 없음: {ref} — gen-scenes.sh 를 먼저 돌려라")
    key = env_key()
    bad = 0
    with tempfile.TemporaryDirectory() as td:
        rj = small_jpg(ref, td)
        for n in cuts:
            pa, pb = folder / "scenes" / f"cut{n}-a.png", folder / "scenes" / f"cut{n}.png"
            if not pa.exists() or not pb.exists():
                print(f"  ⏭  컷{n}: 그림이 아직 없다"); continue
            try:
                v = judge(key, rj, small_jpg(pa, td), small_jpg(pb, td))
            except Exception as e:
                print(f"  ❌ 컷{n}: 판정 호출 실패 — {e}"); bad += 1; continue
            ok_a, ok_b = bool(v.get("a_matches_c")), bool(v.get("b_matches_c"))
            # 🔴 **의상 일치** (2026-08-28 신설 · ADR-0129). 왜 생겼나: 또읽어줘 컷9 의
            #    시작 그림이 «낮 우비+빨간 장화», 끝 그림이 «밤 잠옷»이었다. Kling 은 두
            #    그림을 잇는 게 일이라 **5초 안에 옷을 갈아입혔고**, 사용자가 완성본에서
            #    잡았다(「이미지 보면 옷이 바뀌잖아」). 그때 급한 대로 클립 꼬리만 써서
            #    가렸지만(`cuts[].clipTail`) 그건 증상 처리다 — 그림을 다시 뽑는 게 답이고,
            #    그러려면 **클립 태우기 전에** 알아야 한다.
            #    화풍 판정과 같은 호출에 얹는다(추가 비용 0).
            ok_w = v.get("wardrobe_same")
            ok_w = True if ok_w is None else bool(ok_w)   # 옛 응답 호환 — 없으면 안 막는다
            if ok_a and ok_b and ok_w:
                print(f"  ✓ 컷{n}: 화풍·의상 일치")
            else:
                if not (ok_a and ok_b):
                    which = " ".join(w for w, ok in (("시작(cut%d-a)" % n, ok_a),
                                                     ("끝(cut%d)" % n, ok_b)) if not ok)
                    print(f"  ❌ 컷{n}: {which} 이(가) 앵커와 화풍이 다르다 — {v.get('why','')}")
                if not ok_w:
                    print(f"  ❌ 컷{n}: 시작과 끝의 **의상이 다르다** — "
                          f"{v.get('wardrobe_why','')} · 한 컷은 몇 초라 옷이 바뀔 수 없다. "
                          f"클립을 태우면 Kling 이 그 사이에서 갈아입힌다")
                bad += 1
    if bad:
        print(f"❌ 어긋난 컷 {bad}개 — 그 그림을 다시 생성한 뒤에 클립을 태워라 "
              f"(의상이면 `scene-prompt.py` 의 장면 글·`meta.props` 부터 본다)")
        sys.exit(1)
    print("✅ 전 컷 화풍·의상 일치 (잰 컷 %d개)" % len(cuts))


if __name__ == "__main__":
    main()
