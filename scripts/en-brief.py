#!/usr/bin/env python3
"""영문 `storyboard.json` 뼈대(Task 3 · `derive-en.sh`) → 슬롯 예산(`brief.skeleton.json`).

🔴 왜 있나: Pass A(`en-brief` 에이전트)·Pass B(`en-writer` 에이전트)는 한국어 원본을
   보면 안 된다(직역이 나온다 — 설계 §4). 그래서 «몇 컷, 컷마다 줄이 몇 개, 줄마다
   초가 몇 초, 장면 그림이 어디, 클립이 몇 초까지 되나»는 사람이나 LLM 이 아니라
   **이 스크립트가 storyboard 뼈대에서 기계로 뽑는다.** 문장은 하나도 만들지 않는다 —
   한국어는 물론 영어 문장도 여기서 안 쓴다. 숫자·경로·구조뿐이다.

🔴 `width_max` 는 `_locale_en.CAP_WIDTH_MAX` 를 그대로 흘려보낸다. 그 값은 지금 `None`
   이다(T6 캘리브레이션 전) — 그럴듯한 기본값으로 메우지 않는다(절대룰 7). 소비자가
   필요하면 그 자리에서 큰 소리로 실패해야 한다.

Consumes: <en 폴더>/storyboard.json (Task 3 뼈대 · meta.lang 이 언어의 단일 진실)
Produces: <en 폴더>/brief.skeleton.json

사용법: en-brief.py <en 폴더>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale  # noqa: E402

# 🔴 `scripts/check-storyboard.py:TOTAL_MAX` 를 미러링한다 — 그 표가 권위고 값도
#    거기서 실측·확정됐다(F3 45→50 등, 그 파일 주석에 근거가 있다). 여기서는 작가에게
#    «이 편의 상한이 몇 초인지»를 미리 보여주는 참고값일 뿐, 실제 게이트는 여전히
#    다운스트림의 `check-storyboard.py --lang en` 이다(설계 §3-2). 어긋나면 그 표가 맞다.
TOTAL_SEC_MAX = {"F1": 38.0, "F2": 38.0, "F3": 50.0, "SC": 45.0}

# Kling 클립 상한 — 장면(kind == "scene") 컷에만 건다. 연구 카드(rcard)는 정지
# 그림이라 이 제약이 없다(설계 §2-3).
CLIP_SEC_MAX = 5.0


def build_line(i, cut, width_max):
    vo_sec = cut.get("voSec")
    if vo_sec and i < len(vo_sec):
        budget = vo_sec[i]
    else:
        n = len(cut.get("vo") or [])
        budget = (cut.get("sec") or 0.0) / n if n else 0.0
    return {"i": i, "sec_budget": budget, "width_max": width_max}


def build_cut(cut, width_max):
    n_lines = len(cut.get("vo") or [])
    out = {
        "n": cut.get("n"),
        "seg": cut.get("seg"),
        "kind": cut.get("kind"),
        "sec": cut.get("sec"),
        "lines": [build_line(i, cut, width_max) for i in range(n_lines)],
    }
    if cut.get("img"):
        out["scene_png"] = f"scenes/{cut['img']}"
    if cut.get("kind") == "scene":
        out["clip_sec_max"] = CLIP_SEC_MAX
    return out


def build_brief(en_dir):
    sb_path = os.path.join(en_dir, "storyboard.json")
    if not os.path.isfile(sb_path):
        print(f"❌ storyboard.json 없음: {sb_path}")
        sys.exit(1)
    sb = json.load(open(sb_path, encoding="utf-8"))
    meta = sb.get("meta") or {}
    lang, mod = _locale.for_storyboard(sb)
    fmt = meta.get("format")

    return {
        "lang": lang,
        "format": fmt,
        "speaker": meta.get("speaker"),
        "voiced": meta.get("voiced"),
        "total_sec_max": TOTAL_SEC_MAX.get(fmt),
        "cuts": [build_cut(c, mod.CAP_WIDTH_MAX) for c in sb.get("cuts", [])],
    }


def main():
    if len(sys.argv) != 2:
        print("사용법: en-brief.py <en 폴더>")
        sys.exit(2)
    en_dir = sys.argv[1]
    brief = build_brief(en_dir)
    out_path = os.path.join(en_dir, "brief.skeleton.json")
    json.dump(brief, open(out_path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ {out_path}")


if __name__ == "__main__":
    main()
