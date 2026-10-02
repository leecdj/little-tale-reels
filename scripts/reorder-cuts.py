#!/usr/bin/env python3
"""컷 순서를 바꾼다 — 대본과 **그 컷에 딸린 파일 전부**를 같이 옮긴다.

사용법:
    python3 scripts/reorder-cuts.py <편 폴더> --order 3,1,2,4,5,6,7,8
    python3 scripts/reorder-cuts.py <편 폴더> --order 3,1,2,...  --apply

🔴 **왜 생겼나** (2026-10-01 · ADR-0603). 「속마음 먼저」 구성(사장님 2026-09-30
   「대사가 필요하면 속마음이 먼저 · 대사는 2~3번 자리」)으로 가려면 **이미 구운 클립을
   그대로 두고 순서만** 바꾼다 — 그게 크레딧 0 으로 구성을 바꾸는 유일한 길이다.

   파일럿 1(안아줘다시)이 그 순서 바꾸기를 **손으로** 했고 사고가 났다:

   > 컷을 재번호할 때 `clips/.say-N.mp3` 가 안 따라왔다. 그 파일만 `cutN` 접두어를
   > 안 써서 내 패턴(`^(\\.?)(cut|f-|v-)(\\d+)`)이 못 잡았고, 새 컷2(아이 클립)가
   > 옛 컷2의 **엄마 소리**를 먹었다. 사장님이 듣고 「목소리랑 영상이랑 다르다」로 잡았다.
   > 🔴 **컷 재번호를 손으로 하면 안 된다.** 스크립트로 굳히는 건 다음 커밋에서 한다.

   그 「다음 커밋」이 이 파일이다.

🔴 **이 스크립트의 핵심은 «옮기는 것»이 아니라 «못 옮긴 것을 찾는 것»이다.**
   위 사고의 모양은 「패턴이 좁아서 조용히 빠졌다」였다. 그래서 둘을 한다:
     ① 표(`MOVERS`)에 적힌 것을 옮긴다
     ② 옮긴 뒤 폴더를 **전수로 훑어** «컷 번호처럼 생긴 숫자»를 들고 남아 있는 파일이
        있으면 **거부한다**(`--force` 로만 넘어간다). 표가 좁으면 **거기서 멈춘다.**
   표를 넓히는 것보다 «표가 좁다는 걸 아는 것»이 중요하다.

🔺 **`scenes/.approved` 는 깨진다** — 그 해시는 `sha256sum` 출력이라 **파일 이름을
   먹는다**(approve-scenes.sh 주석). 그림은 한 장도 안 바뀌어도 이름이 바뀌면 값이 달라진다.
   그래서 끝나면 「다시 승인받아라」라고 말한다. 조용히 지우지 않는다.

🔺 **`frames/` 는 지운다** — 자막 프레임은 컷 번호로 이름이 붙고 어차피 다시 렌더한다.
   남겨 두면 옛 프레임이 새 순서 위에 얹힌다(CLAUDE.md §8 ⓒ 와 같은 병).
"""
import argparse
import json
import os
import re
import shutil
import sys

# 🔴 컷 번호를 **이름에 지고 있는** 파일들. (폴더, 정규식, 치환틀) —
#    번호 자리는 반드시 그룹 `n` 하나다.
MOVERS = [
    ("clips",  re.compile(r"^cut(?P<n>\d+)(?P<rest>\.(?:raw\.)?mp4)$"),      "cut{n}{rest}"),
    ("clips",  re.compile(r"^\.lipsync-(?P<n>\d+)\.json$"),                  ".lipsync-{n}.json"),
    # 🔴 파일럿을 깨뜨린 그 파일 — 여기 **없는 편에서도** 표에 남겨 둔다.
    ("clips",  re.compile(r"^\.say-(?P<n>\d+)\.mp3$"),                       ".say-{n}.mp3"),
    ("scenes", re.compile(r"^cut(?P<n>\d+)(?P<rest>\..+)$"),                 "cut{n}{rest}"),
    ("faces",  re.compile(r"^cut(?P<n>\d+)(?P<rest>\..+)$"),                 "cut{n}{rest}"),
    ("voice",  re.compile(r"^v-(?P<n>\d+)-(?P<i>\d+)\.mp3$"),                "v-{n}-{i}.mp3"),
]

# 🔴 **이름이 아니라 «안»에 컷 번호를 진 원장들.** 파일럿의 사고는 이름 자리였는데,
#    이 레포엔 한 겹 더 있다 — 음성 원장·클립 계획이 `"3-0"`·`{"n": 3}` 으로 컷을 가리킨다.
#    이름만 옮기면 **mp3 는 새 자리에 가 있는데 원장은 옛 자리를 가리킨다.** 둘 다 멀쩡해
#    보이고 아무것도 안 터진다(CLAUDE.md §9). 그래서 같이 옮긴다.
#      · "lid"   — `"N-M"` (줄 id) · `"say"` 같은 컷 밖 키는 그대로 둔다
#      · "n"     — `"N"` (컷 번호가 통째로 키)
#      · "cuts"  — 리스트 안 `{"n": N}` · 순서까지 새 순서로 다시 깐다
KEYED = [
    ("voice/.lines.json",      "lid"),
    ("voice/.gaps.json",       "lid"),
    ("voice/.contig.json",     "lid"),
    ("voice/.paced.json",      "lid"),
    ("clips/.band-shift.json", "n"),
    ("clips/.clip-plan.json",  "cuts"),
]

# 전수 훑기에서 «컷 번호처럼 생겼다»로 의심할 모양. 위 표가 다 가져간 뒤에도
# 남아 있으면 표가 좁은 것이다.
SUSPECT = re.compile(r"(?:^|[^0-9a-z])(?:cut|v-|f-|say-|lipsync-)(\d+)(?:[^0-9]|$)", re.I)
# 원장 안의 컷 키 모양 — 전수 훑기가 **파일 안까지** 본다
KEY_SHAPE = re.compile(r"^(\d+)(?:-(\d+))?$")
# 컷과 무관한 것으로 **이름을 적어 둔** 자리 (해시·고정 이름)
EXEMPT = re.compile(r"^(?:v-say\.mp3|reel\.mp4|\.reel\.pre-cover\.mp4|_onetake.*\.wav)$")


def die(msg):
    sys.exit(f"❌ {msg}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--order", required=True,
                    help="새 순서를 **옛 번호로** 적는다. 3,1,2,4 = 옛 컷3 이 새 컷1 이 된다")
    ap.add_argument("--apply", action="store_true", help="없으면 무엇이 바뀌는지만 보여준다")
    ap.add_argument("--force", action="store_true", help="전수 훑기에서 남은 파일이 있어도 진행")
    a = ap.parse_args()

    d = os.path.abspath(a.folder)
    sb_p = os.path.join(d, "storyboard.json")
    if not os.path.exists(sb_p):
        die(f"대본이 없다: {sb_p}")
    sb = json.load(open(sb_p, encoding="utf-8"))
    cuts = sb.get("cuts") or []
    have = [int(c["n"]) for c in cuts]

    try:
        order = [int(x) for x in a.order.replace(" ", "").split(",") if x != ""]
    except ValueError:
        die("--order 는 쉼표로 나눈 숫자다 (예: 3,1,2,4,5)")
    if sorted(order) != sorted(have):
        die(f"--order 가 컷 목록과 다르다\n   지금 컷: {sorted(have)}\n   --order : {sorted(order)}\n"
            f"   🔴 컷을 **빼거나 더하는** 자리가 아니다 — 순서만 바꾼다")

    # 옛 번호 → 새 번호
    old2new = {old: i + 1 for i, old in enumerate(order)}
    moved = {o: n for o, n in old2new.items() if o != n}
    if not moved:
        print("· 순서가 그대로다 — 할 일이 없다")
        return

    print(f"▶ {os.path.basename(d)}  ·  컷 {len(have)}개 중 {len(moved)}개가 자리를 옮긴다")
    for c in cuts:
        o = int(c["n"])
        mark = "  " if old2new[o] == o else "→ "
        vo = " / ".join(c.get("vo") or []) or "(소리 없음)"
        print(f"   {mark}옛 컷{o} → 새 컷{old2new[o]}   {vo[:46]}")

    # ── 옮길 파일을 모은다 ───────────────────────────────────────────────
    plan = []        # (절대 옛 경로, 절대 새 경로)
    for sub, rx, tmpl in MOVERS:
        p = os.path.join(d, sub)
        if not os.path.isdir(p):
            continue
        for f in sorted(os.listdir(p)):
            m = rx.match(f)
            if not m:
                continue
            o = int(m.group("n"))
            if o not in old2new:
                continue          # 컷 목록 밖의 번호 — 안 건드린다
            g = dict(m.groupdict())
            g["n"] = old2new[o]
            plan.append((os.path.join(p, f), os.path.join(p, tmpl.format(**g))))

    print(f"   파일 {len(plan)}개를 같이 옮긴다")
    if not a.apply:
        for s, t in plan[:8]:
            print(f"      {os.path.relpath(s, d)}  →  {os.path.relpath(t, d)}")
        if len(plan) > 8:
            print(f"      … 외 {len(plan) - 8}개")
        print("\n· 미리보기다. 진짜로 옮기려면 --apply")
        return

    # ── 두 걸음으로 옮긴다 — 한 걸음이면 서로 덮는다 ──────────────────────
    tmp = []
    for i, (s, t) in enumerate(plan):
        mid = s + f".__reorder{i}__"
        os.rename(s, mid)
        tmp.append((mid, t))
    for mid, t in tmp:
        os.rename(mid, t)

    # ── 대본 ────────────────────────────────────────────────────────────
    by_n = {int(c["n"]): c for c in cuts}
    new_cuts = []
    for i, old in enumerate(order):
        c = by_n[old]
        c["n"] = i + 1
        if isinstance(c.get("img"), str):
            c["img"] = re.sub(r"cut\d+", f"cut{i + 1}", c["img"])
        new_cuts.append(c)
    sb["cuts"] = new_cuts
    with open(sb_p, "w", encoding="utf-8") as fh:
        fh.write(json.dumps(sb, ensure_ascii=False, indent=2) + "\n")
    print("   ✓ storyboard.json — 순서·n·img 갱신")

    # ── 🔴 이름이 아니라 «안»에 번호를 진 원장들 (위 KEYED 주석) ────────
    for rel, kind in KEYED:
        p = os.path.join(d, rel)
        if not os.path.exists(p):
            continue
        try:
            data = json.load(open(p, encoding="utf-8"))
        except Exception as e:
            die(f"{rel} 을 못 읽었다: {e}  — 순서는 이미 바뀌었다. 손으로 맞춰야 한다")
        if kind in ("lid", "n") and isinstance(data, dict):
            out, kept = {}, []
            for k, v in data.items():
                m = KEY_SHAPE.match(str(k))
                if not m:
                    out[k] = v           # "say" 처럼 컷 밖의 키
                    kept.append(k)
                    continue
                o = int(m.group(1))
                nk = str(old2new.get(o, o)) + (f"-{m.group(2)}" if m.group(2) else "")
                out[nk] = v
            # 🔴 키 순서도 새 번호 순으로 — 사람이 열어 보는 파일이다
            data = {k: out[k] for k in sorted(out, key=lambda x: (
                [int(y) for y in x.split("-")] if KEY_SHAPE.match(x) else [10 ** 6]))}
        elif kind == "cuts" and isinstance(data, dict) and isinstance(data.get("cuts"), list):
            by = {int(c["n"]): c for c in data["cuts"] if "n" in c}
            fresh = []
            for i, o in enumerate(order):
                if o in by:
                    c = dict(by[o])
                    c["n"] = i + 1
                    fresh.append(c)
            data["cuts"] = fresh
        else:
            print(f"   🔺 {rel} 모양이 표와 달라 **안 건드렸다** — 손으로 보라")
            continue
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
        print(f"   ✓ {rel} — 컷 키 갱신")

    # ── 층 2 판정표도 같이 — 행이 컷 이름을 달고 있다 ────────────────────
    l2 = os.path.join(d, "layer2.md")
    if os.path.exists(l2):
        txt = open(l2, encoding="utf-8").read()
        txt = re.sub(r"\bcut(\d+)\b",
                     lambda m: f"cut\x00{old2new.get(int(m.group(1)), int(m.group(1)))}", txt)
        open(l2, "w", encoding="utf-8").write(txt.replace("\x00", ""))
        print("   ✓ layer2.md — 컷 이름 갱신 (🔺 판정 «내용»이 그 컷 것인지는 사람이 본다)")

    # ── 자막 프레임은 지운다 — 다시 렌더한다 ────────────────────────────
    fr = os.path.join(d, "frames")
    if os.path.isdir(fr):
        shutil.rmtree(fr)
        print("   ✓ frames/ 를 지웠다 — `render-reel-frames.sh` 가 새 순서로 다시 굽는다")

    # ── 🔴 전수 훑기 — 표가 좁았는지 «여기서» 안다 ──────────────────────
    left = []
    for root, _, files in os.walk(d):
        if os.sep + "frames" in root or os.sep + "_versions" in root:
            continue
        for f in files:
            if EXEMPT.match(f) or ".__reorder" in f:
                continue
            if SUSPECT.search(f) and not any(
                    rx.match(f) for sub, rx, _ in MOVERS
                    if os.path.basename(root) == sub):
                left.append(os.path.relpath(os.path.join(root, f), d))
    # 🔴 그리고 **파일 «안»**도 본다 — 위 KEYED 가 좁으면 여기서 걸린다
    done_keyed = {os.path.normpath(os.path.join(d, r)) for r, _ in KEYED}
    for root, _, files in os.walk(d):
        if os.sep + "frames" in root or os.sep + "_versions" in root:
            continue
        for f in files:
            if not f.endswith(".json"):
                continue
            p = os.path.join(root, f)
            if os.path.normpath(p) in done_keyed or f == "storyboard.json":
                continue
            try:
                obj = json.load(open(p, encoding="utf-8"))
            except Exception:
                continue
            if isinstance(obj, dict) and any(KEY_SHAPE.match(str(k)) for k in obj):
                left.append(os.path.relpath(p, d) + "  (파일 «안»에 컷 키가 있다)")

    if left:
        print("\n   🔴 **컷 번호를 진 채 남은 것이 있다** — 표(MOVERS·KEYED)가 좁다:")
        for f in left[:12]:
            print(f"      {f}")
        if len(left) > 12:
            print(f"      … 외 {len(left) - 12}개")
        print("      🔴 파일럿이 여기서 깨졌다 — 새 컷2가 옛 컷2의 소리를 먹었다.")
        print("      표에 그 모양을 적고 다시 돌려라. 정말 컷과 무관하면 EXEMPT 에 적어라.")
        if not a.force:
            sys.exit(2)

    # ── 승인은 깨진다 ───────────────────────────────────────────────────
    appr = os.path.join(d, "scenes", ".approved")
    if os.path.exists(appr):
        print("\n   🔺 `scenes/.approved` 가 **깨졌다** — 그 해시는 파일 «이름»을 먹는다.")
        print("      그림은 한 장도 안 바뀌었지만 다시 받아야 한다:")
        print(f"      ./scripts/approve-scenes.sh {os.path.relpath(d)}")

    print("\n✅ 순서를 바꿨다 — 다음: 자막·음성을 새 순서로 맞추고 다시 렌더·합성")
    print(f"   ./scripts/recompose-reel.sh {os.path.relpath(d)} --keep")


if __name__ == "__main__":
    main()
