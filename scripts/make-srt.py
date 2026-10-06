#!/usr/bin/env python3
"""storyboard.json → reel.srt — CapCut 편집용 자막 파일.

왜 필요한가 ([ADR-0016](../docs/decisions/_archive/0016-reel-handoff-three-outputs-capcut-audio.md)):
산출물이 3종이다 — 자막 박힌 `reel.mp4` · 자막 없는 `clips/` · 그리고 이 `reel.srt`.
CapCut에서 다시 편집할 때 **문구를 손으로 다시 치지 않게** 한다. 손으로 옮겨 적으면
오타가 나고, 오타가 난 자막은 우리 게이트를 통과한 적 없는 자막이다.

타이밍 규칙 — 대본이 이미 정한 것을 그대로 옮긴다:
  · 컷의 `sec` 을 그 컷의 자막 줄 수로 **균등 분할**한다.
    `compose-reel.sh` 와 같은 규칙이다 — 대사 한 줄에 프레임 하나이고, 한 컷 안에서
    자막이 여러 장이면 그 컷 시간을 나눠 갖는다.
  · CTA 엔드카드는 자막이 아니다(이야기 밖 프레임) — SRT 에 넣지 않는다.

🔴 이 파일이 **정답 타이밍은 아니다.** 컷 길이는 대본이 정한 계획값이고, Kling 클립은
실제로 5초 단위로 나온다. CapCut 에서 귀와 눈으로 맞추라고 주는 초안이다.

사용법:
  make-srt.py output/drafts/2026-08-16-슬러그          # → 그 폴더의 reel.srt
  make-srt.py <폴더> --stdout                          # 파일로 안 쓰고 출력만

종료 코드: 0 = 성공 · 2 = 입력 오류
"""
import argparse
import json
import os
import sys

# 🔴 언어의 단일 진실은 `storyboard.meta.lang` 이다(없으면 ko) — `--lang` 은 덮어쓰기용
#    (check-storyboard.py 와 같은 관용구). 이 스크립트 자체는 언어를 안 탄다 —
#    `cuts[].vo` 의 문구를 그대로 옮겨 적을 뿐이라 en 대본을 줘도 en 대사가 그대로
#    나온다. 그래도 플래그를 받는 이유: 모르는 언어 코드를 조용히 통과시키지 않는다
#    (절대룰 7) · 세 스크립트가 같은 CLI 모양을 갖는다.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale  # noqa: E402


def cap_lines(cut):
    vo = cut.get("vo")
    if isinstance(vo, list):
        return vo
    return [vo] if vo else []


def cap_text(line):
    """자막 한 줄의 텍스트. 해설형(문자열)이 정상이고 `{text:…}` 는 옛 스키마 호환."""
    if isinstance(line, str):
        return line
    if isinstance(line, dict):
        return line.get("text") or ""
    return ""


def stamp(sec):
    """SRT 타임코드 `HH:MM:SS,mmm`."""
    ms = int(round(sec * 1000))
    h, ms = divmod(ms, 3_600_000)
    m, ms = divmod(ms, 60_000)
    s, ms = divmod(ms, 1000)
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"


def build(storyboard):
    """(시작초, 끝초, 자막) 목록."""
    out, t = [], 0.0
    for cut in storyboard.get("cuts", []):
        sec = float(cut.get("sec", 0) or 0)
        lines = [cap_text(l) for l in cap_lines(cut)]
        lines = [l for l in lines if l]
        if not lines:
            t += sec
            continue
        # 🔴 자막 자리는 음성 길이(`voSec`)가 정한다 — 없으면 균등 분할 (compose-reel.sh 와 같은 규칙)
        vs = cut.get("voSec") or []
        share = sec / len(lines)
        for i, text in enumerate(lines):
            a = t + (sum(float(x) for x in vs[:i]) if i < len(vs) else i * share)
            b = a + (float(vs[i]) if i < len(vs) else share)
            out.append((a, b, text))
        t += sec
    return out


def to_srt(entries):
    blocks = []
    for i, (a, b, text) in enumerate(entries, 1):
        blocks.append(f"{i}\n{stamp(a)} --> {stamp(b)}\n{text}\n")
    return "\n".join(blocks)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--stdout", action="store_true", help="파일로 안 쓰고 출력만 한다")
    # 🔴 기본값 `None` — 기본은 언제나 storyboard.meta.lang(없으면 ko)이고 이 플래그는
    #    덮어쓰기다.
    ap.add_argument("--lang", choices=["ko", "en"], default=None,
                    help="기본값은 storyboard.meta.lang (없으면 ko)")
    a = ap.parse_args()

    src = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(src):
        sys.exit(f"❌ storyboard.json 없음: {src}")
    d = json.load(open(src, encoding="utf-8"))
    try:
        _locale.resolve(d.get("meta"), a.lang)
    except ValueError as e:
        sys.exit(f"❌ {e}")
    entries = build(d)
    if not entries:
        sys.exit("❌ 자막이 하나도 없다 — storyboard.json 의 cuts[].vo 를 확인하라")

    srt = to_srt(entries)
    if a.stdout:
        print(srt, end="")
        return 0

    out = os.path.join(a.folder, "reel.srt")
    # CapCut 은 BOM 없는 UTF-8 을 읽는다. 줄바꿈은 \n 으로 둔다.
    open(out, "w", encoding="utf-8").write(srt)
    print(f"✅ {out} · 자막 {len(entries)}장 · {entries[-1][1]:.0f}초")
    print("   👤 CapCut 에서 얹은 뒤 **타이밍은 눈으로 맞춘다** — 여기 초는 대본 계획값이다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
