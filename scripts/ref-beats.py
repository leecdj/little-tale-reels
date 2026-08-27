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
import statistics as st
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from _ref_video import ref_video, missing_msg    # noqa: E402  (경로를 세운 뒤에 부른다)

STEP = 1.0          # 표본 간격(초) — 이보다 짧게 일어난 변화는 gap 이다
OPEN_SEC = 3.0      # «어떻게 여는가» 구간
CLOSE_SEC = 3.0     # «어떻게 닫는가» 구간

# 🔴 **«전환»은 하드 컷이 아니다** (2026-08-23 · EXTERNAL-FACTS 실측 적재).
#    업계 페이싱 기준은 «1.5~2초마다 **시각 변화**»이고, 거기서 변화는 컷만이 아니라
#    **카메라 이동·줌·텍스트 교체·색 전환**을 다 센다. 1.2초 미만은 소음, 2.5초 초과는 이탈.
#    우리 S4 는 «컷 5~8개»만 세서 **같은 것을 재고 있지 않았다** — @benchmark_i 이 하드컷 0인데
#    성과가 제일 좋았던 게 그 증거일 수 있다(줌·표정으로 채웠을 가능성).
FINE = 0.25         # 전환 탐지 표본 — 0.25초보다 짧은 전환은 못 본다
SOFT = 0.08         # «눈에 띄는 변화» 문턱 (하드 컷은 0.30)
BAND_LO, BAND_HI = 1.2, 2.5   # 업계 목표 대역(초)
HOOK_STEP = 0.2     # 훅 구간은 더 촘촘히 본다 — 훅은 0.5초가 전부다
# 🔴 0.30 → 0.45 (2026-08-24). **자막 자리를 잘못 잡고 있었다.**
#    아래 30% 만 보면 레퍼런스 자막을 놓친다 — 실측(2026-08-24)으로 잰 자막 아랫변은
#    화면 아래에서 **26~41%** 였다(@benchmark_k 26~41% · @benchmark_e 29·34% ·
#    @benchmark_d 41%). 30% 밴드는 그 절반이 밖이라 `cap_med` 가 10편 중 6편에서
#    **None** 으로 나왔고, 나는 그걸 「자막이 없다」로 읽을 뻔했다.
#    🔴 우리 자막(bottom 23%)을 기준으로 상수를 정한 게 원인이다 — **남을 재는 자에
#    내 규격을 넣으면, 남이 나와 다를 때 «측정 불가»가 «차이 없음»으로 보인다.**
CAP_BAND = 0.45     # 화면 **아래 45%** = 자막 자리. 여기 변화 = 자막 교체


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


def band_diffs(src, frac=CAP_BAND):
    """화면 **아래 frac** 만 잘라 변화를 잰다 = **자막이 언제 바뀌나**.

    🔴 OCR 없이 자막 리듬을 재는 법이다. 자막은 하단 밴드에 있고, 글자가 바뀌면
       그 영역만 크게 달라진다 — 인물이 움직여도 하단은 대개 바닥이라 조용하다.
       «첫 자막이 몇 초에 뜨나»·«자막을 몇 초마다 넘기나»가 여기서 나온다.
    """
    r = subprocess.run(["ffmpeg", "-i", str(src), "-filter:v",
                        f"crop=iw:ih*{frac}:0:ih*{1 - frac},select='gte(scene,0)',"
                        "metadata=print:file=-", "-f", "null", "-"],
                       capture_output=True, text=True).stdout
    out, t = [], None
    for line in r.split("\n"):
        if line.startswith("frame:") and "pts_time:" in line:
            try:
                t = float(line.split("pts_time:")[1].split()[0])
            except (IndexError, ValueError):
                t = None
        elif "lavfi.scene_score=" in line and t is not None:
            try:
                out.append((t, float(line.split("=")[1])))
            except ValueError:
                pass
    return out


def events(marks, step, thr):
    """표본 격자에서 «변화가 문턱을 넘은 시각» 목록 — 전환 순간들."""
    grid, t = [], 0.0
    if not marks:
        return []
    end = marks[-1][0]
    while t < end:
        seg = [v for ts, v in marks if t <= ts < t + step]
        if seg and max(seg) >= thr:
            grid.append(round(t, 2))
        t += step
    return grid


def intervals(ev):
    return [round(b - a, 2) for a, b in zip(ev, ev[1:])]


def main():
    ap = argparse.ArgumentParser(description="레퍼런스 → 비트 타임라인")
    ap.add_argument("ref")
    ap.add_argument("--step", type=float, default=STEP)
    a = ap.parse_args()

    d = pathlib.Path(a.ref)
    src = ref_video(d)          # 🔴 이름 규칙이 둘이다 — scripts/_ref_video.py 참고
    if src is None:
        sys.exit(missing_msg(d))

    total = float(probe(src) or 0)
    cuts = cut_times(src)
    marks = frame_diffs(src, a.step)
    band = band_diffs(src)

    # 🔴 «전환»을 컷이 아니라 **시각 변화**로 센다 (업계 기준 · EXTERNAL-FACTS 2026-08-23)
    ev = events(marks, FINE, SOFT)
    iv = intervals(ev)
    cap_ev = events(band, FINE, SOFT)          # 자막이 바뀐 시각
    cap_iv = intervals(cap_ev)
    hook_ev = [t for t in ev if t < OPEN_SEC]  # 훅 안에서 몇 번 바뀌나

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
        # ── 전환 리듬 (컷이 아니라 시각 변화) ──
        "shift_n": len(ev),
        "shift_rate": round(len(ev) / total, 3) if total else 0,
        "shift_med": round(st.median(iv), 2) if iv else None,
        "shift_in_band": round(sum(1 for x in iv if BAND_LO <= x <= BAND_HI) / len(iv) * 100, 1) if iv else None,
        "shift_too_fast": round(sum(1 for x in iv if x < BAND_LO) / len(iv) * 100, 1) if iv else None,
        "shift_too_slow": round(sum(1 for x in iv if x > BAND_HI) / len(iv) * 100, 1) if iv else None,
        # ── 훅 구성 (0~3초) ──
        "hook_shifts": len(hook_ev),
        "hook_first": hook_ev[0] if hook_ev else None,
        "hook_at": [round(t, 2) for t in hook_ev],
        # ── 자막 리듬 (하단 밴드 변화 = OCR 없이) ──
        "cap_n": len(cap_ev),
        "cap_first": cap_ev[0] if cap_ev else None,
        "cap_med": round(st.median(cap_iv), 2) if cap_iv else None,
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
          f"> `{src.name}` {total:.1f}초 · 표본 {a.step}초 간격 {len(beats)}개 · 하드 컷 {len(cuts)}개",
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
           % (struct["cut_density"], struct["silent_beats"], len(beats)), ""]

    md += ["## 전환 리듬 — 컷이 아니라 «시각 변화»", "",
           "🔴 업계 목표는 **%.1f~%.1f초마다 한 번**이다(컷·줌·카메라 이동·텍스트 교체를 다 셈)."
           % (BAND_LO, BAND_HI),
           "%.1f초 미만은 뇌가 소음으로 처리하고, %.1f초 초과는 자극 밀도가 낮아 이탈한다."
           % (BAND_LO, BAND_HI), "",
           "| 무엇 | 값 |", "|---|---|",
           "| 전환 횟수 | **%d회** (%.3f/초) |" % (struct["shift_n"], struct["shift_rate"]),
           "| 전환 간격 중앙값 | **%s초** |" % struct["shift_med"],
           "| 목표 대역 안 | **%s%%** |" % struct["shift_in_band"],
           "| 너무 빠름 (<%.1fs) | %s%% |" % (BAND_LO, struct["shift_too_fast"]),
           "| 너무 느림 (>%.1fs) | %s%% |" % (BAND_HI, struct["shift_too_slow"]),
           "| 하드 컷 | %d개 (전환의 %s%%) |"
           % (struct["cuts"], round(struct["cuts"] / struct["shift_n"] * 100, 1) if struct["shift_n"] else 0),
           "",
           "🔴 **하드 컷 비율이 낮은데 전환이 많으면** 줌·카메라·표정으로 채운 편이다 — "
           "우리 `S4`(장면 5~8개)는 그걸 못 센다.", "",
           "## 훅 구성 — 0~%.0f초" % OPEN_SEC, "",
           "| 무엇 | 값 |", "|---|---|",
           "| 훅 안 전환 | **%d회** |" % struct["hook_shifts"],
           "| 첫 전환 시각 | **%s초** |" % struct["hook_first"],
           "| 전환 시각들 | %s |" % (", ".join("%.1fs" % t for t in struct["hook_at"]) or "—"),
           "", "## 자막 리듬 — 화면 아래 %.0f%% 변화로 잰다 (OCR 없이)" % (CAP_BAND * 100), "",
           "| 무엇 | 값 |", "|---|---|",
           "| 자막 교체 | **%d회** |" % struct["cap_n"],
           "| 첫 자막 | **%s초** |" % struct["cap_first"],
           "| 교체 간격 중앙값 | **%s초** |" % struct["cap_med"],
           "",
           "🔴 이건 **밴드가 변한 횟수**지 자막 «줄 수»가 아니다. 인물이 하단에 들어오면 "
           "같이 잡힌다 — 자막 타일(`subs-*.png`)과 대조해서 쓴다.", "",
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
