#!/usr/bin/env python3
"""브리프 편 → copydesk 스펙(JSON). 사람이 브라우저에서 «워딩만» 고치게 넘긴다.

왜 있나 (2026-09-05 · 사용자 「artifact 로 줘, 내가 수정할 거야」):
  `texts.edit.txt` 는 파일이라 «지금 이 칸이 화면 어디인지»를 못 보여준다. 사람은
  8장을 머릿속에서 맞춰 가며 고쳐야 했다. copydesk 는 장 그림 옆에 그 장의 칸을
  세워 두고, 고친 것만 한 덩어리로 돌려준다.

🔴 **필드 표를 여기서 다시 적지 않는다.** `edit-brief.py` 의 SCALARS·LISTS·NESTED 가
   「화면에 나가는 산문 필드」의 유일한 권위다. 여기서 베끼면 두 표가 갈리고, 그러면
   책상에는 뜨는데 `--apply` 가 못 받는 칸이 생긴다(그 병을 2026-09-05 에 겪었다).
   👉 그 모듈을 **불러 쓴다.**

🔴 **성역은 뽑지 않는다** — 사람이 고칠 자리가 아니다:
   `runhead`(지면 머리) · `byline`(편 서명) · `cta.follow`(팔로우 문안) ·
   그림/권리 칸(`evidence.img`·`rights`·`photo`)은 `edit-brief.py` 가 이미 뺀다.

쓰는 법:
  python3 scripts/make-copydesk.py <output/drafts/슬러그> <스펙.json>
"""
import importlib.util
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# `edit-brief.py` 는 하이픈이 들어가 그냥 import 가 안 된다 — 파일로 싣는다.
_spec = importlib.util.spec_from_file_location(
    "edit_brief", os.path.join(ROOT, "scripts/edit-brief.py"))
_eb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_eb)

# 🔴 한계는 `check-brief.py` 에서 그대로 가져온다. 두 곳에 적으면 어긋난다.
_spec2 = importlib.util.spec_from_file_location(
    "check_brief", os.path.join(ROOT, "scripts/check-brief.py"))
_cb = importlib.util.module_from_spec(_spec2)
_spec2.loader.exec_module(_cb)

# 사람이 고칠 자리가 아닌 것 — `edit-brief.py` 가 이미 뺀 것 말고 여기서 더 뺀다
SANCTUARY = {"byline", "runhead"}
SANCTUARY_SUFFIX = {"follow"}

# 칸마다 «무슨 자리인지» 한 줄. 사람이 규칙을 기억할 필요가 없게 한다.
NOTE = {
    "cover.title":   "표지 제목 — 격차 한 줄. ==형광== 은 한 덩이 12자까지",
    "cover.sub":     "표지 부제 — 뉴스를 진다. 여기서 «무슨 일이 있었나»가 나온다",
    "cover.hookline": "표지 훅 인용 — 없으면 손메모가 그 자리를 진다",
    "alarm.kicker":  "지금 흔들리는 전제라는 표지",
    "alarm.title":   "우리가 배운 것 — 독자가 «맞아 그랬지» 할 자리",
    "alarm.lead":    "그 전제를 장면으로. 한 줄 60자까지",
    "paper.kicker":  "이 근거 장이 무엇을 하는지 한 마디",
    "paper.title":   "밖에서 일어난 일 — 사실만. 해석은 의견 장에서",
    "paper.lead":    "근거 본문. 한 줄 60자 · 한 장 합계 150자",
    "paper.limit":   "🔴 한계 줄 — 이 근거가 «무엇이 아닌지». 출처를 닫는 문이다",
    "paper.quote.en":  "원문 그대로. 고치면 인용이 아니다",
    "paper.quote.ko":  "번역 — 이 장의 주인공. 원문보다 크게 나간다",
    "paper.quote.src": "🔴 실제 권리자. 사진이 있으면 «찍힌 사람»이 먼저다",
    "paper.evidence.cap": "🔴 사진 출처 — 화면에 보이는 유일한 권리 표기다",
    "editor.title":  "🔴 의견 장 제목 — «왜 중요한가»가 여기서 나온다",
    "editor.sign":   "🔴 화자. 「이름 · 직함」 꼴은 쓰지 않는다 — 출처 줄과 모양이 같아진다",
    "editor.lead":   "견해 본문. 수치·기관명은 못 쓴다(E23 이 근거를 막는다)",
    "bridge.kicker": "다리로 넘어간다는 표지",
    "bridge.title":  "🔴 그래서 우리 아이한테는 — 편에서 제일 큰 글자",
    "bridge.lead":   "어른 사례에서 «옮기는 것»과 «안 옮기는 것»을 가른다",
    "today.kicker":  "오늘 저녁이라는 표지",
    "today.title":   "부모가 할 일 한 줄",
    "today.line":    "🔴 그대로 읽을 말. 8~40자",
    "today.how":     "할 일 — 번호가 붙는다",
    "today.skip":    "🔴 안 해도 되는 것 — 할 일과 다른 알약이 붙는다",
    "cta.title":     "마지막 장 제목",
    "cta.sign":      "편 서명",
    "cta.save_note": "저장 안내",
}


def note_for(t, rest):
    return NOTE.get(f"{t}.{rest}") or NOTE.get(f"{t}.{rest.split('.')[0]}") or ""


def limit_for(t, rest):
    head = rest.split(".")[0]
    if head in _eb.LISTS.get(t, []) or head == "lead":
        return _cb.LEAD_ITEM_MAX
    if t == "today" and head == "line":
        return 40
    return None


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    folder, out = sys.argv[1].rstrip("/"), sys.argv[2]
    d = json.load(open(os.path.join(folder, "brief.json"), encoding="utf-8"))
    slides = d.get("slides") or []

    buckets = {}
    for key, val, _ in _eb.rows(d):
        if key in SANCTUARY or not key.startswith("s"):
            continue
        head, rest = key.split(".", 1)
        if rest.split(".")[-1] in SANCTUARY_SUFFIX:
            continue
        buckets.setdefault(int(head[1:]), []).append((rest, val))

    rows = []
    for i, sl in enumerate(slides, 1):
        if i not in buckets:
            continue
        t = sl["t"]
        png = os.path.join(os.path.abspath(folder), f"slide-{i-1}.png")
        rows.append({
            "n": i, "kind": t,
            **({"img": png} if os.path.exists(png) else {}),
            "fields": [
                {"key": rest, "value": v, "max": limit_for(t, rest), "min": None,
                 "note": note_for(t, rest)}
                for rest, v in buckets[i]
            ],
        })

    spec = {
        "slug": d["slug"],
        "title": (slides[0].get("title") or "").replace("\n", " "),
        "kicker": f"브리프 · {d['slug']} · 워딩 고치기",
        "hint": ("칸을 직접 고치세요. 줄바꿈은 그대로 두면 화면에서도 줄이 나뉩니다. "
                 "다 고치면 아래 «근거 + 수정본 복사»를 눌러 통째로 돌려주세요."),
        "rows": rows,
    }
    json.dump(spec, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"✅ {len(rows)}장 · 칸 {sum(len(r['fields']) for r in rows)}개 → {out}")


if __name__ == "__main__":
    main()
