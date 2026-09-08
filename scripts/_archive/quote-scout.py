#!/usr/bin/env python3
"""quote-scout.py — 긴 영상의 자막에서 «인용할 토막»을 찾는다 (ADR-0265 인용편).

🔴 왜 있나 (2026-09-04 실측):
   인용편 1호를 만들며 인용 고르기가 **네 번** 어긋났다. 원인은 취향이 아니라 배선이었다 —
   ① 자동자막은 같은 줄을 3~4번 반복해 적어서 그냥 읽으면 무슨 말인지 안 보인다
   ② 사람은 그 토막을 **듣지 못한 채** 초 단위 숫자로만 판단해야 했다
   ③ 후보를 «찾는» 자리가 없어서 AI 가 통째로 훑고 기억으로 골랐다
   셋 다 도구로 없앨 수 있는 마찰이다. 이 스크립트가 ①③ 을 없애고, `--links` 가
   ② 를 없앤다(그 초로 바로 뛰는 유튜브 주소를 같이 낸다).

쓰는 법:
    python3 scripts/quote-scout.py <자막.vtt> --grep "learn"          # 낱말로 찾기
    python3 scripts/quote-scout.py <자막.vtt> --range 2870-2930       # 구간 훑기
    python3 scripts/quote-scout.py <자막.vtt> --grep "learn" --links --url <youtube>
    python3 scripts/quote-scout.py <자막.vtt> --range 2870-2930 --json  # 기계용

자막 받기 (이 스크립트는 자막을 받지 않는다 — 받는 자리는 fetch-quote-clip.sh 다):
    yt-dlp --skip-download --write-auto-subs --sub-langs "en.*" --sub-format vtt -o SRC <url>
"""
import argparse, json, re, sys


def parse_vtt(path):
    """VTT → [{a,b,t}]. 🔴 자동자막의 «구르는 반복»을 편다.

    유튜브 자동자막은 한 줄이 완성될 때까지 같은 문장을 조금씩 늘려가며 반복한다:
        「really hard to build up」 → 「really hard to build up an intuition of」 → …
    그대로 읽으면 같은 말이 서너 번 나와 뜻이 안 보인다. 앞이 겹치면 **뒤엣것만** 남긴다.
    """
    def ts(x):
        h, m, s = x.split(":")
        return int(h) * 3600 + int(m) * 60 + float(s)

    raw = []
    for blk in open(path, encoding="utf-8", errors="ignore").read().split("\n\n"):
        m = re.search(r"(\d\d:\d\d:\d\d\.\d\d\d) --> (\d\d:\d\d:\d\d\.\d\d\d)", blk)
        if not m:
            continue
        txt = " ".join(l.strip() for l in blk.split("\n")[1:]
                       if l.strip() and "-->" not in l)
        txt = re.sub(r"<[^>]+>", "", txt)
        txt = re.sub(r"&gt;&gt;|&gt;|&amp;", " ", txt)
        txt = re.sub(r"\s+", " ", txt).strip()
        if txt:
            raw.append({"a": ts(m.group(1)), "b": ts(m.group(2)), "t": txt})

    out = []
    for c in raw:
        if out and c["t"] == out[-1]["t"]:
            out[-1]["b"] = c["b"]
            continue
        out.append(dict(c))
    return out


def flow(cues):
    """겹친 꼬리를 빼고 «새로 나온 말»만 이어 붙인다 — 읽을 수 있는 산문 한 줄기.

    🔴 **접두어 비교로는 안 잡힌다** (2026-09-04 시험이 잡았다). 유튜브 자동자막은
       «앞줄 꼬리 + 새 말»로 굴러간다:
           줄1 「A」 · 줄2 「A B」 · 줄3 「B」
       그래서 줄3 은 줄2 의 접두어가 아니라 **접미어**다. 접두어만 보면 줄3 이 통째로
       새 말로 들어가 같은 문장이 두 번 적힌다.
       👉 쌓아 둔 낱말의 **꼬리**와 새 줄의 **머리**가 겹치는 최대 길이를 찾아 그만큼만 뺀다.
    """
    acc, segs = [], []
    for c in cues:
        w = c["t"].split()
        k = 0
        for cand in range(min(len(acc), len(w)), 0, -1):
            if acc[-cand:] == w[:cand]:
                k = cand
                break
        add = w[k:]
        if add:
            segs.append({"a": c["a"], "b": c["b"], "t": " ".join(add)})
            acc.extend(add)
    return segs


def window(segs, i, span):
    """i 를 가운데 두고 앞뒤 span 초를 붙여 «문맥이 보이는» 후보를 만든다."""
    a = segs[i]["a"] - span
    b = segs[i]["b"] + span
    part = [s for s in segs if s["b"] > a and s["a"] < b]
    if not part:
        return None
    return {"a": part[0]["a"], "b": part[-1]["b"],
            "t": " ".join(s["t"] for s in part)}


def main():
    p = argparse.ArgumentParser(description="긴 영상 자막에서 인용할 토막을 찾는다")
    p.add_argument("vtt")
    p.add_argument("--grep", help="이 낱말이 든 자리를 찾는다 (대소문자 무시)")
    p.add_argument("--range", help="구간만 훑는다: 시작-끝 (초)")
    p.add_argument("--span", type=float, default=8.0, help="--grep 일 때 앞뒤로 붙일 초 (기본 8)")
    p.add_argument("--url", help="--links 에 쓸 유튜브 주소")
    p.add_argument("--links", action="store_true", help="그 초로 뛰는 주소를 같이 낸다")
    p.add_argument("--json", action="store_true")
    a = p.parse_args()

    segs = flow(parse_vtt(a.vtt))
    if not segs:
        sys.exit("❌ 자막에서 읽을 게 없다")

    hits = []
    if a.range:
        try:
            lo, hi = [float(x) for x in a.range.split("-")]
        except ValueError:
            sys.exit("❌ --range 는 «시작-끝» 꼴이다 (예: 2870-2930)")
        part = [s for s in segs if s["b"] > lo and s["a"] < hi]
        if part:
            hits = [{"a": part[0]["a"], "b": part[-1]["b"],
                     "t": " ".join(s["t"] for s in part)}]
    elif a.grep:
        kw = a.grep.lower()
        seen_a = set()
        for i, s in enumerate(segs):
            if kw not in s["t"].lower():
                continue
            w = window(segs, i, a.span)
            # 🔴 이웃한 적중은 창이 거의 같다 — 2초 안이면 같은 자리로 본다.
            #    안 접으면 한 문단에서 후보가 열 개 나와 고르는 일이 도로 어려워진다.
            if w and not any(abs(w["a"] - x) < 2.0 for x in seen_a):
                seen_a.add(w["a"])
                hits.append(w)
    else:
        sys.exit("❌ --grep 이나 --range 중 하나가 필요하다")

    if a.json:
        print(json.dumps(hits, ensure_ascii=False, indent=2))
        return

    if not hits:
        print("   찾은 게 없다")
        return

    vid = ""
    if a.url:
        m = re.search(r"(?:v=|youtu\.be/)([A-Za-z0-9_-]{11})", a.url)
        vid = m.group(1) if m else ""

    print(f"▶ 후보 {len(hits)}개\n")
    for n, h in enumerate(hits, 1):
        dur = h["b"] - h["a"]
        mm, ss = int(h["a"] // 60), int(h["a"] % 60)
        print(f"── {n}. {h['a']:.1f}s ({mm}분{ss}초) · {dur:.1f}초")
        print(f"   {h['t'][:400]}")
        if a.links and vid:
            print(f"   ▶ 들어보기: https://youtu.be/{vid}?t={int(h['a'])}")
        print(f"   ✂ ffmpeg -ss {h['a']:.1f} -i <원본> -t {dur:.1f} "
              f"-c:v libx264 -crf 18 -c:a aac -y q{n}.mp4")
        print()
    # 🔴 상한을 여기서도 알린다 — 고르는 자리에서 알아야 «자르고 나서 반려»가 안 난다.
    print("   ADR-0265 D1 ①: 한 토막 8초 · 한 편 합계 15초 (개정 전 값)")


if __name__ == "__main__":
    main()
