#!/usr/bin/env python3
"""지우라고 한 것이 **실물에서** 정말 없어졌나 — 마스터 mp4 를 전수로 본다.

🔴 왜 생겼나 (2026-08-27 · ADR-0100). 사용자가 완성본에서 「저 옛날 훅 섬네일이
   0.1초 컷 프레임으로 나온다 … 계속 이런 식으로 내가 삭제하라는 거를 제대로 삭제
   안 하는 경우가 있다」를 잡아냈다. 실측한 그 편(위험한물건)의 머리:

       프레임 0~11  새 커버 0.4초           ← 의도된 것
       프레임 12    **옛 covov 제목 한 장**  ← 지우라고 한 것이 살아 있었다
       프레임 13~   본문

   원인이 «못 고쳤다»가 아니다. **이미 고쳐져 있었다** — `compose-reel.sh` 는
   `COVER_FRAMES = 0` 이고(커밋 b30b69f · ADR-0097) 주석에 사용자 지시와 실측까지
   그대로 적혀 있었다. 소스를 고치고 **마스터를 다시 안 구운 채 내보낸 것**이다.

🔴 이 병에는 이름이 있다: **「소스는 고쳤는데 납품본은 옛것이다」.** 이 레포는 그걸
   이미 안다 — `ship-check.sh` 머리글이 「A 를 고쳤는데 A 에서 파생된 B 가 옛것이다」로
   적어 뒀고 ③ 이 mtime 으로 본다. 그런데 ③ 의 파생 사슬은 **대본 → 프레임 → mp4**
   뿐이라 «스크립트를 고쳤다»가 그 사슬에 없다. 스크립트가 바뀌어도 프레임도 mp4 도
   낡아지지 않으므로 ③ 은 초록불을 켠다.

🔴 **다른 게이트가 왜 다 놓쳤나** (하나씩 확인했다):
     · ③-3 «번쩍임» 은 **앞뒤보다 어두운** 프레임만 잡는다. 제목판은 밝다 — 원천 배제된다.
     · ③-2 는 길이·정지를 본다. 한 장은 33ms 라 어느 허용치에도 안 걸린다.
     · `check-render.py` 는 프레임 **PNG** 를 본다 — mp4 «안»을 안 본다.
   전부 통과했고 사람 눈에만 보였다. CLAUDE.md §9 의 그 자리다.

👉 그래서 여기서는 **파생이 아니라 결과**를 본다. 「지우라고 한 판이 마스터 어느
   프레임에도 없다」를 픽셀로 증명한다. 소스를 고쳤든 안 고쳤든, 다시 구웠든 손으로
   잘랐든 상관없다 — **나가는 파일에 없으면 통과, 있으면 실패**다.

──────────────────────────────────────────────────────────────────────
어떻게 보나 — 세 가지를 지켜야 이 검사가 성립한다

  ① **불투명한 자리만 본다.** α=255 인 자리의 픽셀은 합성돼도 그대로 프레임에
     들어간다. 반투명(스크림) 자리는 밑그림과 섞여서 값이 안 정해진다 — 거기를 보면
     «컷이 살아 있는데 없다»고 말한다(거짓 통과). 삭제 게이트에서 제일 나쁜 실패다.

  🔴 ② **원본 해상도로 본다.** 축소한 알파로 골랐더니 판 11개가 전부 «대조 불가»로
     물러났다 (2026-08-27 실측). 자막 글자는 획이 가늘어서 **줄이면 알파가 이웃과
     평균돼** α=255 가 안 남는다. 그래서 남는 불투명 자리가 상단 제목띠뿐인데,
     그건 모든 판이 공유한다. 축소는 이 검사의 근거 자체를 지운다.

  🔴 ③ **창은 실물에 대고 고른다.** 첫 판은 «불투명 × 굴곡»이 제일 큰 창을 썼는데
     그게 바로 **모든 판이 공유하는 제목띠**였다 — 도려낸 컷1 의 자막판이 1016프레임
     중 928프레임에 «있다»고 나왔다(거짓 실패). 그래서 후보를 여러 개 띄엄띄엄 뽑아
     **마스터에 다 대보고 가장 적게 맞는 창**을 쓴다. 못 가르는 창은 그 자리에서
     드러난다. 그러고도 절반 넘게 맞으면 그 판은 «대조 불가»로 물러난다 —
     **틀린 초록불보다 모른다고 말하는 쪽이 싸다.**

  값이 싼 이유: 마스터는 **한 번만** 디코드하고, 그 한 번에 모든 판·모든 후보를
  같이 대본다. 판마다 영상을 다시 여는 게 아니다.

사용법:  python3 scripts/check-deleted.py output/drafts/{슬러그} [--verbose]
종료 코드: 0 = 통과 · 1 = 지우라고 한 것이 남아 있음 · 2 = 못 돌림
"""
import json
import os
import subprocess
import sys

# ── 폐기된 오버레이 — 마스터 어디에도 있으면 안 된다 ─────────────────────
# 🔴 파일을 지우지 않고 여기 적는 이유: 프레임 렌더러는 아직 이 판을 굽는다
#    (`render-reel-frames.sh` 153행). 굽는 것 자체는 죄가 아니고 **마스터에
#    얹히는 것**이 죄다. 굽는 쪽을 지우면 옛 편을 다시 열 때 판이 없어진다.
RETIRED_OVERLAYS = {
    "f-covov.png": "ADR-0097 — 커버는 prepend-cover.sh 가 머리 0.4초로 굽는다. "
                   "이 판은 그 앞 시대(첫 프레임=썸네일)의 것이라 디자인이 다르다",
}

SW, SH = 270, 480    # 후보를 «고르기만» 하는 해상도 (대조는 원본으로 한다)
WIN = 96             # 대조 창 한 변 (원본 픽셀)
CAND = 4             # 실물에 대볼 후보 창 개수 — 띄엄띄엄 고른다
SAMPLE = 160         # 창 안에서 실제로 비교하는 픽셀 수
MIN_OPAQUE = 200     # 창 안 α=255 픽셀이 이만큼은 있어야 대조한다
MAD_TOL = 10.0       # 이 밑이면 «같은 판이 얹혀 있다»
GIVE_UP = 0.5        # 최선의 창도 이 비율 넘게 맞으면 «대조 불가»


def _ff(args):
    p = subprocess.run(args, capture_output=True)
    if p.returncode != 0:
        raise RuntimeError(p.stderr.decode("utf-8", "replace")[-400:])
    return p.stdout


def _probe(master):
    out = _ff(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
               "stream=width,height,r_frame_rate", "-of", "csv=p=0", master]).decode()
    w, h, fr = (out.strip().split(",") + ["0", "0", "30/1"])[:3]
    try:
        num, den = (fr.split("/") + ["1"])[:2]
        fps = float(num) / float(den or 1) or 30.0
    except Exception:
        fps = 30.0
    return int(w), int(h), fps


def _plane(png, vf):
    return _ff(["ffmpeg", "-v", "error", "-i", png, "-vf", vf,
                "-f", "rawvideo", "-pix_fmt", "gray", "-"])


def plate_windows(png, W, H):
    """이 판을 알아볼 후보 창들 → [[(프레임속_오프셋, 기준_밝기), …], …]

    작은 지도에서 자리만 띄엄띄엄 고르고(파이썬이 훑는 양을 1/64 로 줄인다),
    **불투명·기준값 판정은 원본 해상도**에서 한다 — 축소한 알파는 못 믿는다(위 ②).
    """
    sa = _plane(png, f"alphaextract,scale={SW}:{SH}")
    sg = _plane(png, f"scale={SW}:{SH},format=gray")
    if len(sa) < SW * SH or len(sg) < SW * SH:
        return []
    sw = max(2, WIN * SW // W)                        # 작은 지도에서의 창 크기

    scored = []
    for y0 in range(0, SH - sw + 1, max(1, sw // 2)):
        for x0 in range(0, SW - sw + 1, max(1, sw // 2)):
            a = s = s2 = 0
            for y in range(y0, y0 + sw):
                row = y * SW
                for x in range(x0, x0 + sw):
                    a += sa[row + x]
                    v = sg[row + x]
                    s += v; s2 += v * v
            m = sw * sw
            var = max(0.0, s2 / m - (s / m) ** 2)
            scored.append(((a / m) * (var ** 0.5), x0 * W // SW, y0 * H // SH))
    scored.sort(key=lambda t: -t[0])

    # 🔴 **띄엄띄엄** 고른다 — 안 그러면 후보 넷이 전부 제목띠 이웃이라 «실물에
    #    대본다»가 무의미해진다. 서로 한 창 이상 떨어진 것만 남긴다.
    spots = []
    for _, x, y in scored:
        x = max(0, min(x & ~1, W - WIN)); y = max(0, min(y & ~1, H - WIN))
        if all(abs(x - px) >= WIN or abs(y - py) >= WIN for px, py in spots):
            spots.append((x, y))
        if len(spots) >= CAND * 3:
            break

    ga = _plane(png, "alphaextract")
    gg = _plane(png, "format=gray")
    if len(ga) < W * H or len(gg) < W * H:
        return []
    wins = []
    for x, y in spots:
        pts = []
        for dy in range(WIN):
            row = (y + dy) * W + x
            for dx in range(WIN):
                if ga[row + dx] > 250:
                    pts.append(row + dx)
        if len(pts) < MIN_OPAQUE:
            continue
        step = max(1, len(pts) // SAMPLE)
        pts = pts[::step][:SAMPLE]
        wins.append([(o, gg[o]) for o in pts])
        if len(wins) >= CAND:
            break
    return wins


def scan(master, W, H, plates):
    """마스터를 **한 번만** 디코드하며 모든 판·모든 후보를 같이 대본다."""
    fs = W * H
    p = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-i", master, "-vf", "format=gray",
         "-f", "rawvideo", "-pix_fmt", "gray", "-vsync", "0", "-"],
        stdout=subprocess.PIPE)
    hits = [[[] for _ in pl["wins"]] for pl in plates]
    n = 0
    try:
        while True:
            buf = p.stdout.read(fs)
            if len(buf) < fs:
                break
            for pi, pl in enumerate(plates):
                for wi, win in enumerate(pl["wins"]):
                    tot = 0
                    for off, ref in win:
                        d = buf[off] - ref
                        tot += d if d >= 0 else -d
                    if tot / len(win) <= MAD_TOL:
                        hits[pi][wi].append(n)
            n += 1
    finally:
        p.stdout.close(); p.wait()
    return hits, n


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    verbose = "--verbose" in sys.argv
    if not args:
        print("사용법: python3 scripts/check-deleted.py output/drafts/{슬러그}", file=sys.stderr)
        return 2
    D = args[0].rstrip("/")
    master, sbp = f"{D}/reel.mp4", f"{D}/storyboard.json"
    for f in (master, sbp):
        if not os.path.exists(f):
            print(f"   ⚠️ {f} 없음 — 건너뜁니다")
            return 0
    sb = json.load(open(sbp, encoding="utf-8"))
    W, H, fps = _probe(master)
    if W < WIN or H < WIN:
        print("   ⚠️ 마스터를 못 읽었습니다 — 건너뜁니다")
        return 0

    # ── 볼 판 모으기 ────────────────────────────────────────────────
    want = []
    for name, why in RETIRED_OVERLAYS.items():
        want.append((f"{D}/frames/{name}", f"폐기 오버레이 {name}", True, why))
    scenes = [c for c in sb.get("cuts", []) if c.get("kind") == "scene"]
    for c in scenes:                      # ② 도려낸 컷 — 없어야 한다
        if not c.get("excise"):
            continue
        why = (c.get("excuseNote") or "대본에 excise: true 로 적혀 있습니다").split("(")[0][:150]
        for i in range(max(1, len(c.get("vo") or []))):
            want.append((f"{D}/frames/f-{c['n']}-{i}.png", f"도려낸 컷{c['n']} 자막{i}", True, why))
    # 🔴 **여는 구간의 컷은 자막이 «일부러» 없다** (2026-09-24 · ADR-0520).
    #    앞 `meta.openCuts` 개 컷은 큰 손글씨 인용 한 장(`f-open.png`)만 뜨고 그 컷들의
    #    자막 판은 마스터에 한 프레임도 안 나온다. 적어 두지 않으면 아래 ③ 이 그걸
    #    «과삭제»로 반려한다 — 실측으로 두 컷이 그렇게 걸렸다.
    #    🔴 **어느 컷인지는 합성기가 적는다**(`.open-at.json` `openCutNs`). 여기서 다시
    #       세면 자가 둘이 되고, 그 둘은 반드시 갈린다(CLAUDE.md §9).
    _open_cuts = set()
    _openj = f"{D}/.open-at.json"
    if os.path.exists(_openj):
        try:
            with open(_openj, encoding="utf-8") as _f:
                _open_cuts = {int(x) for x in (json.load(_f).get("openCutNs") or [])}
        except Exception:
            _open_cuts = set()
    for c in scenes:                      # ③ 살린 컷 — 있어야 한다 (과삭제를 잡는다)
        if c.get("excise") or c.get("n") in _open_cuts:
            continue
        want.append((f"{D}/frames/f-{c['n']}-0.png", f"살린 컷{c['n']}", False,
                     "이 컷은 지우라고 한 적이 없습니다"))
    # 🔴 대신 **여는 판 자체가 마스터에 있어야 한다** — 빼기만 하면 «안 보는» 자리가 된다.
    #    이 한 줄이 「여는 구간이 실물에 실제로 실렸나」를 픽셀로 증명한다.
    if _open_cuts:
        want.append((f"{D}/frames/f-open.png", "여는 판", False,
                     "meta.openCuts 편은 앞 몇 컷이 이 판이어야 합니다 (ADR-0520)"))

    plates, skipped = [], []
    for png, label, gone, why in want:
        if not os.path.exists(png):
            continue
        wins = plate_windows(png, W, H)
        if not wins:
            skipped.append(label)
            continue
        plates.append({"label": label, "gone": gone, "why": why, "wins": wins})
    if not plates:
        print(f"   🔺 대조할 판이 없습니다 ({len(skipped)}건 대조 불가)")
        return 0

    hit_lists, n = scan(master, W, H, plates)
    if n < 2:
        print("   ⚠️ 마스터를 못 읽었습니다 — 건너뜁니다")
        return 0

    fails, checked = [], 0
    live_seen = live_found = 0                       # 앵커 — 아래 🔴 참고
    verdicts = []
    for pl, per_win in zip(plates, hit_lists):
        best = min(per_win, key=len)                 # 가장 «적게 맞는» 창이 판을 가른다
        if len(best) > n * GIVE_UP:
            skipped.append(pl["label"])              # 못 가르는 판 — 모른다고 말한다
            continue
        if not pl["gone"]:
            live_seen += 1
            live_found += 1 if best else 0
        verdicts.append((pl, best))

    # 🔴 **앵커 — «없음»이 «지웠다»라는 보장은 판이 이 마스터의 것일 때만 성립한다**
    #    (2026-08-27 실측 · 친구가안놀아준대). 그 편은 살린 컷 9개가 **전부** 마스터에
    #    없다고 나왔다 — 최소 MAD 가 68~107 로 «닮은 구석이 없는» 수준이었다. 원인은
    #    삭제가 아니라 **frames/ 와 reel.mp4 가 서로 다른 판**이라는 것이다(마스터의
    #    제목이 판보다 크고 낮다 — 커버 제목 규격이 바뀐 뒤 한쪽만 다시 구웠다).
    #    그런데 그 상태에서 covov 도 «없음 ✓» 으로 나왔다. **거짓 통과다** — 이 검사가
    #    낼 수 있는 제일 나쁜 답이다. 삭제 게이트가 «안 지웠는데 지웠다»고 말하는 것.
    # 👉 살린 컷이 하나도 안 잡히면 이 폴더의 판은 이 마스터의 것이 아니다.
    #    그때는 «없음»을 통과로 읽지 않는다 — 판정 자체를 무효로 돌린다.
    #    표본이 **둘 이상**일 때만 이 판정을 낸다 — 살린 컷이 하나뿐인데 그게 없으면
    #    «과삭제»와 «판이 다르다»가 구분이 안 된다. 그때는 아래 과삭제 문구가
    #    두 가능성을 다 말하므로 그쪽이 정직하다.
    incoherent = live_seen >= 2 and live_found == 0
    for pl, best in verdicts:
        if incoherent and pl["gone"]:
            continue                                 # 무효 — 아래에서 통째로 보고한다
        checked += 1
        if pl["gone"] and best:
            at = ", ".join(f"{f}({f/fps:.2f}초)" for f in best[:6])
            more = f" 외 {len(best)-6}개" if len(best) > 6 else ""
            fails.append((pl["label"], f"마스터 프레임 {at}{more} 에 아직 얹혀 있습니다", pl["why"]))
        elif not pl["gone"] and not best:
            fails.append((pl["label"], "마스터 어느 프레임에도 없습니다 — 과삭제이거나 "
                                       "마스터가 프레임보다 낡았습니다", pl["why"]))
        elif verbose:
            print(f"   · {pl['label']}: {'없음' if pl['gone'] else f'{len(best)}프레임'} ✓")

    if skipped:
        print(f"   🔺 대조 불가 {len(skipped)}건 (판을 가를 창이 없음) — "
              f"{', '.join(skipped[:3])}{' 외' if len(skipped) > 3 else ''}")
    if incoherent:
        print(f"   ❌ **frames/ 와 reel.mp4 가 서로 다른 판입니다** — 살린 컷 {live_seen}개가 "
              f"마스터에 하나도 없습니다")
        print("      한쪽만 다시 구운 폴더입니다. 이 상태에서는 «지웠나»를 판정할 수 없어 "
              "삭제 판정을 **무효로 돌렸습니다**")
        print("      («없음»이 «지웠다»가 되려면 판이 이 마스터의 것이어야 합니다)")
        print(f"      → 어느 쪽이 최신인지 먼저 가르세요: ls -la {D}/frames | head · "
              f"ffprobe {D}/reel.mp4")
        return 1
    if fails:
        print(f"   ❌ 삭제가 실물에 반영되지 않았습니다 ({len(fails)}건)")
        for label, what, why in fails:
            print(f"      · {label}: {what}")
            print(f"        근거: {why}")
        print(f"      → 마스터를 다시 굽지 말고 **잘라내세요**: ./scripts/excise-cut.sh {D}")
        print("        (memory: edit-master-not-pipeline — 다시 구우면 편 전체가 달라집니다)")
        return 1
    print(f"   ✓ 지우라고 한 것이 마스터에 없음 ({checked}판 · {n}프레임 전수)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
