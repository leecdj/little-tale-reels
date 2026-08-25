#!/usr/bin/env python3
"""레퍼런스 여러 편 → **분포표** (P0-a 산출물 · 2026-08-23).

    python3 scripts/ref-cohort.py data/inbox/ref/*        # 받은 편 전부
    python3 scripts/ref-cohort.py --out data/trends/2026-08-23-reel-cohort.md data/inbox/ref/*

🔴 왜 생겼나: 우리 계약은 **실패에서 역산**됐다. 성공에서 역산한 값이 하나도 없다.
   표본 3편만으로도 「컷 밀도 0.026 vs 0.489」처럼 **규칙과 정반대인 값**이 나왔다
   (우리 `S4` 는 장면 5~8개를 강제한다).
   이 스크립트는 «터진 편이 실제로 어떤 값을 갖는가»의 **분포**를 낸다.

🔴 이 스크립트도 해석하지 않는다. 중앙값·범위만 낸다 —
   「그러니 규칙을 바꿔야 한다」는 사람이 `SCORECARD` 에 적는다.

읽는 것 (전부 이미 있는 산출물):
    meta.json      좋아요·댓글·참여율·계정
    beats.json     길이·컷밀도·꺾이는 자리·변화량 중앙값·말 없는 비트   (ref-beats.py)
    transcript.json  받아쓴 줄 수                                    (ref-transcript.py)
"""
from __future__ import annotations
import argparse
import json
import pathlib
import statistics as st
import sys

AXES = [
    ("길이(초)",        lambda r: r["dur"]),
    ("컷 밀도(/초)",    lambda r: r["density"]),
    # 🔴 «전환»은 컷이 아니다 — 줌·카메라·텍스트 교체를 다 센다 (EXTERNAL-FACTS 2026-08-23)
    ("전환 간격(초)",   lambda r: r["shift_med"]),
    ("목표대역 안(%)",  lambda r: r["in_band"]),
    ("훅 전환(회)",     lambda r: r["hook_n"]),
    ("첫 전환(초)",     lambda r: r["hook_first"]),
    ("자막 간격(초)",   lambda r: r["cap_med"]),
    ("꺾이는 자리(%)",  lambda r: r["turn_pct"]),
    ("변화량 중앙값",   lambda r: r["change_med"]),
    ("말 없는 비트(%)", lambda r: r["silent_pct"]),
    ("좋아요",          lambda r: r["likes"]),
    ("댓글",            lambda r: r["comments"]),
    ("참여율",          lambda r: r["eng"]),
]


def load(d: pathlib.Path):
    m = d / "meta.json"
    b = d / "beats.json"
    if not m.exists() or not b.exists():
        return None
    mj = json.loads(m.read_text(encoding="utf-8"))
    bj = json.loads(b.read_text(encoding="utf-8"))["struct"]
    nb = max(1, len(json.loads((d / "beats.json").read_text(encoding="utf-8"))["beats"]))
    tp = d / "transcript.json"
    spoken = len(json.loads(tp.read_text(encoding="utf-8")).get("lines", [])) if tp.exists() else None
    return {
        "id": d.name, "acct": mj.get("account") or "?",
        "dur": bj["duration"], "density": bj["cut_density"],
        "turn_pct": bj["turn_pct"], "change_med": bj["change_median"],
        "silent_pct": round(bj["silent_beats"] / nb * 100, 1),
        "shift_med": bj.get("shift_med"), "in_band": bj.get("shift_in_band"),
        "hook_n": bj.get("hook_shifts"), "hook_first": bj.get("hook_first"),
        "cap_med": bj.get("cap_med"),
        "likes": mj.get("likes") or 0, "comments": mj.get("comments") or 0,
        "eng": mj.get("engagement") or 0, "spoken": spoken,
    }


def band(vals):
    vals = [v for v in vals if v is not None]
    if not vals:
        return "—", "—"
    return f"{st.median(vals):g}", f"{min(vals):g} ~ {max(vals):g}"


def main():
    ap = argparse.ArgumentParser(description="레퍼런스 코호트 분포")
    ap.add_argument("refs", nargs="+")
    ap.add_argument("--out", help="마크다운 저장 경로")
    a = ap.parse_args()

    rows = [r for r in (load(pathlib.Path(p)) for p in a.refs) if r]
    if not rows:
        sys.exit("❌ 읽을 편이 없다 — ref-beats.py 를 먼저 돌려라")
    rows.sort(key=lambda r: -r["likes"])

    md = ["# 레퍼런스 코호트 — 분포", "",
          f"> 표본 **{len(rows)}편** · 좋아요 순", ""]
    if len(rows) < 12:
        md += [f"> 🔴 **표본 {len(rows)}편은 분포라고 부를 수 없다.** `SCORECARD` 지속 규칙은",
               "> 층 2 판정에 **3편 이상**을 요구하고, 계약을 바꾸려면 그보다 많아야 한다.",
               "> 지금은 «이런 값이 나온다»까지고 «그러니 규칙을 바꾸자»는 아직 못 한다.", ""]

    md += ["| 편 | 계정 | 길이 | 컷밀도 | 꺾임 | 변화중앙 | 말없음 | 좋아요 | 댓글 | 참여율 |",
           "|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        md.append(f"| `{r['id']}` | @{r['acct']} | {r['dur']:.1f}s | {r['density']:g} | "
                  f"{r['turn_pct']}% | {r['change_med']:g} | {r['silent_pct']:g}% | "
                  f"{r['likes']:,} | {r['comments']:,} | {r['eng']} |")

    md += ["", "## 축별 분포", "", "| 축 | 중앙값 | 범위 |", "|---|---|---|"]
    for name, get in AXES:
        med, rng = band([get(r) for r in rows])
        md.append(f"| {name} | **{med}** | {rng} |")

    md += ["", "## 우리 계약과 대는 자리", "",
           "🔴 아래는 **대조만** 한다 — 규칙을 바꿀지는 사람이 `SCORECARD` 에 적는다.", "",
           "| 우리 규칙 | 강제하는 값 | 표본 중앙값 | 어긋나나 |", "|---|---|---|---|"]
    dens = [r["density"] for r in rows]
    dmed = st.median(dens) if dens else 0
    md.append(f"| `S4` 장면 5~8개 | 컷밀도가 길이에 따라 0.1~1.6/초 | **{dmed:g}/초** | "
              f"{'🔴 예 — 표본이 상한 밖이다' if dmed < 0.1 else '아니오'} |")
    durs = [r["dur"] for r in rows]
    md.append(f"| `TOTAL_MAX` F1 32초 | ≤32초 | **{st.median(durs):g}초** | "
              f"{'🔴 예' if st.median(durs) > 32 else '아니오'} |")
    hn = [r["hook_n"] for r in rows if r["hook_n"] is not None]
    if hn:
        md.append(f"| (규칙 없음) 훅 3초 안 전환 | 우리 계약에 **없다** | **{st.median(hn):g}회** | "
                  f"🔴 **재는 규칙 자체가 없다** — 3초 리텐션이 1순위 신호인데 |")
    md += ["", "## 못 본 것", "",
           "- **완주율·공유는 이 표에 없다.** 인스타가 남의 편 지표를 안 준다 — "
           "우리 1·2순위 지표이고, **게시해야만** 안다(로드맵 P5)",
           "- 좋아요·댓글은 **계정 크기에 묶인다.** 팔로워를 모르면 «잘 나갔다»를 정규화할 수 없다",
           "- 화풍·캐스팅(3D/2D · 동물/사람)은 이 스크립트가 못 잰다 — **사람이 표에 손으로 적는다**"]

    out = "\n".join(md) + "\n"
    if a.out:
        p = pathlib.Path(a.out); p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(out, encoding="utf-8")
        print(f"✅ {p}")
    else:
        print(out)
    print(f"▶ 표본 {len(rows)}편 · 컷밀도 중앙 {dmed:g}/초 · 길이 중앙 {st.median(durs):g}초")
    return 0


if __name__ == "__main__":
    sys.exit(main())
