#!/usr/bin/env python3
"""게시 실측 정렬 — 주제 선정(make-reel Phase 1-0)이 처음 읽는 표 (ADR-0114 D1).

`data/insights/*.json` 을 조회수(없으면 도달) 내림차순으로 찍는다. **정렬만 한다** —
가중치·점수화는 표본 20편까지 만들지 않는다(ADR-0114 «하지 않는 것»). 축 판정
(속마음 번역인가)은 사람이 한다: 제목·컨셉이 «아이 행동·말 → 진짜 이유»인가.
배수·1급 지표 읽는 법은 `data/insights/README.md` 가 권위다.

🔴 **기본은 «지금 공개된 편»만 센다** (2026-09-14 · Content OS). 이 계정은 한 편을 여러 번
   올리고 지웠다 — 실측 37편 중 공개는 17편이다. 지워진 판의 숫자는 «그 편의 성적»이
   아니라 «지워지기 전까지의 성적»이고, 대개 하루 이틀짜리 미성숙 표본이라 섞으면
   **모든 축이 아래로 끌려간다.** 전부 보려면 `--all`, 지워진 것만 보려면 `--gone`.
"""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def num(x):
    return x if isinstance(x, (int, float)) else None


def load():
    rows = []
    for p in sorted((ROOT / "data" / "insights").glob("*.json")):
        if p.name.startswith("_"):      # `_account.json` 은 편이 아니다 (계정 단위 실측)
            continue
        try:
            rows.append(json.loads(p.read_text(encoding="utf-8")))
        except (json.JSONDecodeError, OSError) as e:
            print(f"⚠️ {p.name}: 못 읽음 ({e})")
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true", help="지워진 판까지 전부 (생존 편향을 보고 싶을 때)")
    ap.add_argument("--gone", action="store_true", help="지워진 편만")
    a = ap.parse_args()

    rows = load()
    live = [d for d in rows if d.get("status") == "live"]
    gone = [d for d in rows if d.get("status") != "live"]
    shown = rows if a.all else (gone if a.gone else live)
    # 상태 칸이 아예 없는 옛 원장(수집기 이전)이면 전부 보여준다 — 조용히 0줄을 찍지 않는다
    if not shown and not a.gone:
        shown, note = rows, "🔺 `status` 칸이 없는 옛 원장입니다 — 전부 찍습니다 (collect-ig-metrics.py 를 한 번 돌리세요)"
    else:
        note = None

    shown.sort(key=lambda d: num(d.get("views")) or num(d.get("reach")) or -1, reverse=True)

    scope = "전부" if a.all else ("지워진 편" if a.gone else "공개 중인 편")
    print(f"게시 실측 — {scope} {len(shown)}편 · 조회수(없으면 도달) 내림차순 · 원장: data/insights/")
    if not a.all and not a.gone:
        print(f"   (원장 {len(rows)}편 중 공개 {len(live)} · 지워짐 {len(gone)} — 지워진 판은 --gone · 전부는 --all)")
    if note:
        print(f"   {note}")
    print(f"{'조회':>6} {'도달':>6} {'공유':>4} {'저장':>4} {'팔로우':>4}  "
          f"{'화자':<7}{'형식':<4}{'훅문형':<13}{'길이':>6}  슬러그")
    for d in shown:
        cell = lambda k, w: f"{d.get(k):>{w}}" if num(d.get(k)) is not None else f"{'—':>{w}}"
        mark = "" if d.get("status") == "live" else " ⚰"
        print(f"{cell('views', 6)} {cell('reach', 6)} {cell('sends', 4)} {cell('saves', 4)} "
              f"{cell('follows', 4)}  {str(d.get('speaker') or '—'):<7}{str(d.get('format') or '—'):<4}"
              f"{str(d.get('hook_formula') or '—'):<13}{cell('duration_sec', 6)}  {d.get('slug', '?')}{mark}")

    print("\n🔴 축 판정은 사람이 한다 — 상위 편의 공통 프레임(속마음 번역)은 ADR-0114 Context.")
    print("   표본 5편 미만 지표는 배수를 만들지 않는다 (insights README).")
    print("   🔴 팔로우는 Buffer 가 안 준다 — 손 실측(스크린샷)만 있다. 빈칸은 «0» 이 아니라 «모름»이다.")


if __name__ == "__main__":
    main()
