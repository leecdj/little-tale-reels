#!/usr/bin/env python3
"""레퍼런스 영상 → **비트 타임라인** (이식 P1 · 2026-08-23).

    python3 scripts/ref-beats.py data/inbox/ref/<shortcode>

🔴 왜 이 형식인가 (사용자가 남의 분석 프롬프트를 이식하기로 확정):

    "Treat frames as what was seen and transcript as what was said, and merge them into a
     single timeline **before drawing any conclusion**. Build that timeline as beats
     (timestamp, what's on screen, what's spoken, **what changed since the last beat**),
     then read across it for structure: how it opens, how it holds attention, where it
     turns, how it closes. Report only what the frames or transcript actually show,
     **marking anything inferred as inference and anything the sampling could have missed
     as a gap**. Finish with the three highest-signal observations and cite timestamps."

우리가 전에 하던 것과의 차이:
  · 화면과 말이 **따로** 놀았다 → 한 타임라인으로 병합한다
  · «직전 대비 변화»가 없었다 → **프레임 차이를 숫자로 잰다.** 낙차가 «변화가 큰 줄»로 뜬다
  · 추론과 관찰이 안 갈렸다 → 이 스크립트는 **잰 것만** 쓴다. 해석은 사람/AI 몫이고 라벨을 붙인다
  · 못 본 구간을 안 적었다 → 표본 간격과 전사 공백을 **gap 으로 남긴다**

🔴 이 스크립트는 **해석하지 않는다.** 「훅이 세다」 같은 판정은 한 줄도 안 쓴다 —
   잰 값(초·변화량·자막)만 낸다. 그게 «Report only what the frames actually show» 다.
"""
from __future__ import annotations
import argparse
import json
import pathlib
import subprocess
import sys

STEP = 1.0          # 표본 간격(초) — 이보다 짧게 일어난 변화는 gap 이다
OPEN_SEC = 3.0      # «어떻게 여는가» 구간
CLOSE_SEC = 3.0     # «어떻게 닫는가» 구간


def probe(p, key="format=duration"):
    o = subprocess.run(["ffprobe", "-v", "error", "-show_entries", key,
                        "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout
    return o.strip()


def cut_times(src, thr=0.30):
    """하드 컷 경계(초). analyze-reel.sh 와 **같은 임계**를 쓴다 — 두 값이 갈리면 안 된다."""
    r = subprocess.run(["ffmpeg", "-i", str(src), "-filter:v",
                        f"select='gt(scene,{thr})',showinfo", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    out = []
    for line in r.split("\n"):
        if "pts_time:" in line:
            try:
                out.append(round(float(line.split("pts_time:")[1].split()[0]), 2))
            except (IndexError, ValueError):
                pass
    return sorted(out)


def frame_diffs(src, step):
    """표본마다 «직전 표본 대비 얼마나 달라졌나» (0~100).

    🔴 이게 이 스크립트의 핵심이다. 남의 프롬프트가 말한 «what changed since the last beat»
       를 **눈이 아니라 숫자로** 잰다 — 그래야 낙차를 사람이 세지 않아도 후보가 뜬다.
       ffmpeg 의 scene 점수를 표본 격자에 얹어 쓴다(0=동일 · 1=완전히 다름).
    """
    r = subprocess.run(["ffmpeg", "-i", str(src), "-filter:v",
                        "select='gte(scene,0)',metadata=print:file=-", "-f", "null", "-"],
                       capture_output=True, text=True).stdout
    marks = []
    t = None
    for line in r.split("\n"):
        if line.startswith("frame:") and "pts_time:" in line:
            try:
                t = float(line.split("pts_time:")[1].split()[0])
            except (IndexError, ValueError):
                t = None
        elif "lavfi.scene_score=" in line and t is not None:
            try:
                marks.append((t, float(line.split("=")[1])))
            except ValueError:
                pass
    return marks


def main():
    ap = argparse.ArgumentParser(description="레퍼런스 → 비트 타임라인")
    ap.add_argument("ref")
    ap.add_argument("--step", type=float, default=STEP)
    a = ap.parse_args()

    d = pathlib.Path(a.ref)
    src = d / "source.mp4"
    if not src.exists():
        sys.exit(f"❌ {src} 가 없다 — 영상 레퍼런스에만 쓴다")

    total = float(probe(src) or 0)
    cuts = cut_times(src)
    marks = frame_diffs(src, a.step)

    # 전사(있으면) — 없으면 «말은 못 봤다»로 남긴다
    tpath = d / "transcript.json"
    tr = json.loads(tpath.read_text(encoding="utf-8")) if tpath.exists() else {"lines": [], "gaps": []}
    spoken, tgaps = tr.get("lines", []), tr.get("gaps", [])

    def said(t0, t1):
        return " / ".join(r["text"] for r in spoken
                          if r["start"] < t1 and r["end"] > t0) or ""

    beats, t = [], 0.0
    while t < total - 0.01:
        t1 = min(t + a.step, total)
        seg = [s for ts, s in marks if t <= ts < t1]
        change = round(max(seg) * 100, 1) if seg else 0.0
        beats.append({
            "t": round(t, 2),
            "cut": any(t <= c < t1 for c in cuts),      # 이 구간에 하드 컷이 있었나
            "change": change,                            # 직전 대비 변화량 0~100
            "said": said(t, t1),
        })
        t = t1

    # ── 구조 — «잰 것»만. 해석은 안 한다 ──────────────────────────────────────
    body = [b for b in beats if OPEN_SEC <= b["t"] < total - CLOSE_SEC] or beats
    turn = max(body, key=lambda b: b["change"]) if body else None
    struct = {
        "duration": round(total, 2),
        "cuts": len(cuts),
        "cut_density": round(len(cuts) / total, 3) if total else 0,
        "opens": [b for b in beats if b["t"] < OPEN_SEC],
        "closes": [b for b in beats if b["t"] >= total - CLOSE_SEC],
        "turn_at": turn["t"] if turn else None,
        "turn_pct": round(turn["t"] / total * 100, 1) if turn and total else None,
        "turn_change": turn["change"] if turn else None,
        "change_median": round(sorted(b["change"] for b in beats)[len(beats) // 2], 1) if beats else 0,
        "spoken_lines": len(spoken),
        "silent_beats": sum(1 for b in beats if not b["said"]),
    }

    gaps = [f"표본 간격 {a.step}초 — 그 사이에 일어난 변화는 이 표에 없다"]
    if not tpath.exists():
        gaps.append("🔴 전사가 없다 — «무슨 말을 했나» 열이 통째로 비었다. ref-transcript.py 를 먼저 돌려라")
    for g in tgaps:
        gaps.append(f"{g['start']:.1f}~{g['end']:.1f}s 말을 못 받아썼다 — {g['why']}")

    (d / "beats.json").write_text(json.dumps(
        {"struct": struct, "beats": beats, "gaps": gaps}, ensure_ascii=False, indent=1),
        encoding="utf-8")

    md = ["# 비트 타임라인", "",
          f"> `source.mp4` {total:.1f}초 · 표본 {a.step}초 간격 {len(beats)}개 · 하드 컷 {len(cuts)}개",
          "> 🔴 이 문서는 **잰 것만** 담는다. 「훅이 세다」 류 판정은 한 줄도 없다 —",
          "> 해석은 `analysis.md` 판정란에서 하고 거기엔 `[본 것]`/`[추론]` 라벨을 붙인다.", "",
          "| 초 | 컷 | 변화 | 들린 말 |", "|---|---|---|---|"]
    for b in beats:
        bar = "█" * int(b["change"] / 10)
        md.append(f"| {b['t']:.0f}s | {'✂️' if b['cut'] else ''} | {b['change']:.0f} {bar} | {b['said']} |")
    def _bars(bs):
        return ", ".join("%.0f" % b["change"] for b in bs) or "—"

    md += ["", "## 구조 — 잰 값", "",
           "- **어떻게 여는가** — 0~%.0f초 변화량 %s" % (OPEN_SEC, _bars(struct["opens"])),
           "- **어디서 꺾이는가** — **%ss (%s%%)** 에서 변화량 %s (중앙값 %s)"
           % (struct["turn_at"], struct["turn_pct"], struct["turn_change"], struct["change_median"]),
           "- **어떻게 닫는가** — 마지막 %.0f초 변화량 %s" % (CLOSE_SEC, _bars(struct["closes"])),
           "- **컷 밀도** %s/초 · **말 없는 비트** %d/%d"
           % (struct["cut_density"], struct["silent_beats"], len(beats)), "",
           "## 못 본 구간", ""]
    md += [f"- {g}" for g in gaps]
    (d / "beats.md").write_text("\n".join(md) + "\n", encoding="utf-8")

    print(f"▶ 비트 {len(beats)}개 · 하드 컷 {len(cuts)}개 · 컷밀도 {struct['cut_density']}/초")
    print(f"  꺾이는 자리 {struct['turn_at']}s ({struct['turn_pct']}%) · 변화량 {struct['turn_change']}")
    print(f"  말 없는 비트 {struct['silent_beats']}/{len(beats)}")
    print(f"\n✅ {d}/beats.json · beats.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
