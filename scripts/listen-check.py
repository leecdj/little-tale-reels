#!/usr/bin/env python3
"""완성본을 «감독처럼 듣는다» — 더듬음·잘린 음절·군더더기·톤 이상을 자리와 함께 보고한다 (2026-09-13).

왜 있나: 사용자 「너가 직접 다 들어봐, 기계 규칙이 실수를 못 잡는 걸 수도」. 맞았다 — 줄 단위 STT 유사도
(0.6)는 「그제야 나를 · 를 쳐다봤어」「소 소리 지른」을 하나도 못 잡았다. 줄 하나만 들으면 멀쩡해서다.
편 전체 음성을 통째로 들려주고 «들리는 그대로 + [문제: …]» 를 받으면 그 자리가 나온다.

    python3 scripts/listen-check.py <편 폴더> [--strict]

- 보고서는 `<폴더>/voice/.listen.md` 에 남는다 (게이트 ② 인계에 같이 붙인다).
- 기본은 **조언**이다: 문제 수를 찍고 exit 0. `--strict` 면 문제가 하나라도 있으면 exit 1.
  🔴 모델의 귀는 비결정적이라 머지 게이트(ship-check)에서는 조언으로만 쓴다 — 없는 문제를 지어내
  멀쩡한 편을 막는 날이 있고, 있는 문제를 놓치는 날도 있다. 사람이 마지막 귀다.
"""
import argparse
import importlib.util
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--strict", action="store_true", help="문제가 하나라도 있으면 exit 1")
    ap.add_argument("--head", type=float, default=None, help="커버·커튼 머리 초 (없으면 .reel.pre-cover 와의 차)")
    a = ap.parse_args()
    d = pathlib.Path(a.folder)
    mp4 = d / "reel.mp4"
    if not mp4.exists():
        sys.exit(f"❌ {mp4} 없음 — 합성 뒤에 돌린다")
    spec = importlib.util.spec_from_file_location("va", str(ROOT / "scripts/check-voice-align.py"))
    va = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(va)
    key = va.env_key()
    sb = json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
    lines = []
    for c in sb.get("cuts", []):
        vo = c.get("vo") or []
        if isinstance(vo, str):
            vo = [vo]
        for t in vo:
            lines.append(t if isinstance(t, str) else (t.get("text") or ""))
    head = a.head
    if head is None:
        pre = d / ".reel.pre-cover.mp4"
        dur = lambda p: float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                              "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout.strip() or 0)
        head = round(dur(mp4) - dur(pre), 3) if pre.exists() else 0.0
    tmp = d / "voice" / "_listen.mp3"
    tmp.parent.mkdir(exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", f"{max(head, 0):.3f}", "-i", str(mp4), "-vn", "-ac", "1",
                    "-ar", "24000", "-c:a", "libmp3lame", "-q:a", "4", str(tmp)], check=True)
    prompt = ("너는 꼼꼼한 성우 감독이다. 이 오디오는 아래 대본을 읽은 것이다. 들리는 대로 **한 글자도 정리하지 말고** "
              "적어라 — 더듬음(같은 음절 반복 · 예: 「나 나를」「먼먼저」), 잘린 음절, 앞뒤에 붙은 군더더기 소리(「어」), "
              "이상한 억양·톤 변화, 뭉개진 발음, 대본과 다른 낱말이 있으면 그 자리에 [문제: …] 로 표시해라. "
              "마지막 줄에 «문제 수: N» 을 적어라.\n\n대본:\n" + "\n".join(lines))
    out = va.gemini(key, [va.audio_part(tmp), {"text": prompt}])
    tmp.unlink(missing_ok=True)
    (d / "voice" / ".listen.md").write_text(out, encoding="utf-8")
    probs = [l.strip() for l in out.splitlines() if "[문제" in l]
    m = re.search(r"문제 수[:：]\s*(\d+)", out)
    n = int(m.group(1)) if m else len(probs)
    print(f"▶ 청음 · {d.name} · 문제 {n}건" + (" — voice/.listen.md" if probs else ""))
    for l in probs[:12]:
        print(f"   · {l[:160]}")
    if n and a.strict:
        sys.exit(1)
    if n:
        print("   🔺 조언이다 — 사람이 그 자리를 들어보고 판단한다 (모델의 귀는 비결정적)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
