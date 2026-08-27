#!/usr/bin/env python3
"""레퍼런스 영상 → **타임스탬프 전사** (P0 · 2026-08-23).

    python3 scripts/ref-transcript.py data/inbox/ref/<shortcode>

🔴 왜 생겼나 (사용자가 남의 분석 프롬프트를 보여주며 지적):
  그쪽은 영상을 «타임스탬프 프레임 **+ 타임스탬프 전사**» 두 스트림으로 받아
  **결론 내기 전에 하나의 타임라인으로 병합**한다. 우리는 프레임 타일만 있었고,
  «몇 초에 무슨 말»은 **사람이 자막 이미지를 눈으로 읽어 옮겨 적고** 있었다.

🔴 제일 아픈 것: **도구가 이미 있었다.**
  `ref-subtitles.sh` 헤더는 「이 환경엔 음성인식이 설치돼 있지 않다」를 전제로 자막을
  이미지로 굽는다. 그런데 `check-voice-align.py` 에 `transcribe`·`line_starts` 가 있고
  **우리 편 음성 정렬에 매 편 쓰고 있다.** 같은 도구를 레퍼런스에만 안 걸었을 뿐이다.
  그래서 이 스크립트는 새 기술이 아니라 **배선 하나**다.

산출: `<ref>/transcript.json` — [{start, end, text}, …]
      `<ref>/transcript.md`   — 사람이 읽는 표 + **못 본 구간(gap)** 명시

🔴 «못 본 구간»을 반드시 적는다 (P3). 무음으로 갈라 조각을 전사하므로, 말이 겹치거나
   배경음이 큰 구간은 통째로 빠질 수 있다. 빠진 걸 안 적으면 «다 봤다»로 읽힌다 —
   이 레포가 캐러셀 반쪽 취득에서 이미 한 번 당한 병이다.
"""
from __future__ import annotations
import argparse
import importlib.util
import json
import os
import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from _ref_video import ref_video, missing_msg    # noqa: E402  (경로를 세운 뒤에 부른다)

ROOT = pathlib.Path(__file__).resolve().parent.parent
SEG_MAX = 12.0          # 한 조각 상한(초) — 길면 STT 가 앞부분만 받아쓴다
SIL_DB = "-32dB"        # 무음 판정 — 배경음악이 깔린 릴스라 -50 은 안 잡힌다
SIL_MIN = 0.35          # 이보다 짧은 쉼은 문장 사이로 안 본다


def mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def duration(p):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout
    return float(out.strip() or 0)


def silences(p):
    """[(시작, 끝)] 무음 구간."""
    r = subprocess.run(["ffmpeg", "-i", str(p), "-af",
                        f"silencedetect=noise={SIL_DB}:d={SIL_MIN}", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    out, start = [], None
    for line in r.split("\n"):
        if "silence_start:" in line:
            start = float(line.split("silence_start:")[1].split()[0])
        elif "silence_end:" in line and start is not None:
            out.append((start, float(line.split("silence_end:")[1].split()[0])))
            start = None
    return out


def segments(total, sil):
    """말이 있는 구간 — 무음 사이. SEG_MAX 를 넘으면 쪼갠다."""
    spans, cur = [], 0.0
    for s, e in sil:
        if s - cur > 0.25:
            spans.append((cur, s))
        cur = e
    if total - cur > 0.25:
        spans.append((cur, total))
    out = []
    for a, b in spans:
        while b - a > SEG_MAX:
            out.append((a, a + SEG_MAX))
            a += SEG_MAX
        out.append((a, b))
    return out


def main():
    ap = argparse.ArgumentParser(description="레퍼런스 영상 → 타임스탬프 전사")
    ap.add_argument("ref", help="data/inbox/ref/<shortcode>")
    a = ap.parse_args()

    d = pathlib.Path(a.ref)
    src = ref_video(d)          # 🔴 이름 규칙이 둘이다 — scripts/_ref_video.py 참고
    if src is None:
        sys.exit(missing_msg(d))

    va = mod("va", str(ROOT / "scripts/check-voice-align.py"))
    key = os.environ.get("GEMINI_API_KEY") or ""
    if not key and (ROOT / ".env").exists():
        for line in (ROOT / ".env").read_text().split("\n"):
            if line.startswith("GEMINI_API_KEY="):
                key = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not key:
        sys.exit("❌ GEMINI_API_KEY 가 없다")

    total = duration(src)
    sil = silences(src)
    spans = segments(total, sil)
    print(f"▶ 전사 · {total:.1f}초 · 말 구간 {len(spans)}개 (무음 {len(sil)}곳)")
    # 🔴 **무음이 안 잡히면 전사를 믿으면 안 된다** (2026-08-23 첫 실행에서 바로 터졌다).
    #    @benchmark_j/RefPost0002 은 배경음이 끝까지 깔려 무음 0곳 → 12초를 통째로 넘겼고,
    #    STT 가 「엄마가 맛있는 거 해 줄게」를 들었다. 화면 자막은 「가기 싫어…」였다.
    #    받아쓰기가 «비었다»가 아니라 «틀렸다»는 건 이 스크립트가 스스로 못 본다 —
    #    그래서 **의심할 근거**를 리포트에 남긴다. 판정은 사람이 자막 타일과 대조해서 한다.
    low_conf = not sil
    if low_conf:
        print("  ⚠️ 무음이 한 곳도 없다 — 배경음이 끝까지 깔린 편이다. "
              "문장이 안 갈리고 STT 가 헛것을 들을 수 있다. subs-*.png 와 반드시 대조하라")

    work = d / "_seg.mp3"
    rows, gaps = [], []
    for i, (s, e) in enumerate(spans):
        subprocess.run(["ffmpeg", "-y", "-ss", f"{s:.3f}", "-t", f"{e - s:.3f}",
                        "-i", str(src), "-vn", "-c:a", "libmp3lame", "-q:a", "5", str(work)],
                       check=True, capture_output=True)
        # 🔴 **두 번 받아쓰고 대조한다** (2026-08-23 · 첫 실행에서 바로 필요해졌다).
        #    말이 없고 배경음만 있는 구간에서 STT 는 «빈 문자열»을 주지 않고 **지어낸다.**
        #    같은 12초를 두 번 넘겼더니 「엄마가 맛있는 거 해 줄게」 · 「진짜 신기한 식당을
        #    발견했어요」가 나왔다 — 둘 다 화면 자막(「가기 싫어…」)과 무관하다.
        #    한 번만 부르면 이 헛것이 **진실로 기록된다.** 두 번 불러 안 맞으면 «말 없음»이다.
        #    (사용자 원칙: «통과만 하는 가드는 가드가 아니다» — 음성 대조로 확인한다)
        try:
            text = va.transcribe(key, work)
            text2 = va.transcribe(key, work)
        except Exception as exc:
            text = text2 = ""
            print(f"  ✗ {s:.1f}~{e:.1f}s 전사 실패: {exc}", file=sys.stderr)
        if text.strip() and text2.strip() and va.similarity(text, text2) < 0.6:
            gaps.append({"start": round(s, 2), "end": round(e, 2),
                         "why": f"두 번 받아쓴 결과가 다르다 — 말이 없고 배경음만일 가능성이 높다 "
                                f"(①{text.strip()[:20]} / ②{text2.strip()[:20]})"})
            print(f"  {s:6.1f}~{e:5.1f}s  ⚠️ 헛것 — ①{text.strip()[:18]} ≠ ②{text2.strip()[:18]}")
            continue
        if text.strip():
            rows.append({"start": round(s, 2), "end": round(e, 2), "text": text.strip()})
            print(f"  {s:6.1f}~{e:5.1f}s  {text.strip()[:44]}")
        else:
            # 🔴 말이 있는 구간인데 받아쓰기가 비었다 — «없었다»가 아니라 «못 봤다»다
            gaps.append({"start": round(s, 2), "end": round(e, 2), "why": "전사 비었음"})
            print(f"  {s:6.1f}~{e:5.1f}s  ⚠️ 못 봄")
    work.unlink(missing_ok=True)

    (d / "transcript.json").write_text(
        json.dumps({"duration": round(total, 2), "lines": rows, "gaps": gaps},
                   ensure_ascii=False, indent=2), encoding="utf-8")

    md = ["# 타임스탬프 전사", "",
          f"> `{src.name}` {total:.1f}초 · 말 구간 {len(spans)}개 · 받아쓴 줄 {len(rows)}개",
          "> 🔴 이건 **들린 것**이다 — 화면에 뜬 자막(`subs-*.png`)과 **다른 내용일 수 있다.**",
          "> 남의 릴스는 내레이션 없이 배경음만 깔고 자막으로만 말하는 경우가 흔하다.", ""]
    if low_conf:
        md += ["> 🔴 **이 전사는 믿을 수 없다 — 무음이 한 곳도 안 잡혔다.**",
               "> 배경음이 끝까지 깔려 문장이 안 갈렸고, 통째로 넘긴 조각에서 STT 가",
               "> 엉뚱한 말을 들었을 가능성이 높다. **`subs-*.png` 를 눈으로 읽은 것이 진실이고**",
               "> 이 표는 참고다.", ""]
    md += [
          "| 시작 | 끝 | 들린 말 |", "|---|---|---|"]
    for r in rows:
        md.append(f"| {r['start']:.1f}s | {r['end']:.1f}s | {r['text']} |")
    md += ["", "## 못 본 구간", ""]
    if gaps:
        md.append("🔴 아래 구간은 말이 있는데 받아쓰지 못했다 — **없었던 게 아니라 못 본 것이다.**")
        md.append("")
        for g in gaps:
            md.append(f"- {g['start']:.1f}~{g['end']:.1f}s — {g['why']}")
    else:
        md.append("없음 — 말 구간을 전부 받아썼다.")
    md += ["", f"🔴 무음 판정은 `{SIL_DB}` · `{SIL_MIN}s` 기준이다. 배경음이 크면 문장 사이가",
           "안 잡혀 두 문장이 한 줄로 붙는다 — 줄 수가 화면 자막 수와 다르면 그걸 의심한다."]
    (d / "transcript.md").write_text("\n".join(md) + "\n", encoding="utf-8")

    print(f"\n✅ {d}/transcript.json · transcript.md — 줄 {len(rows)}개"
          + (f" · 🔴 못 본 구간 {len(gaps)}개" if gaps else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
