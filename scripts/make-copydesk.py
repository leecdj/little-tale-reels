#!/usr/bin/env python3
"""브리프(AI 시대 교육 카드뉴스) → copydesk 스펙 어댑터.

copydesk 스킬(~/.claude/skills/copydesk/build.py)이 요구하는 프로젝트별 조각이다.
이 파일 하나가 «무엇이 사람이 고칠 칸인가」를 안다 — 그리고 그건 **이미 두 곳에
있는 계약을 베낀 게 아니라 그대로 가져온 것**이다:

  · 어느 칸이 워딩인가        → scripts/edit-brief.py 의 SCALARS·LISTS·NESTED
  · 그 칸의 글자 수 한계는 얼마인가 → scripts/check-brief.py 의 E9·E15 상수

🔴 두 곳에 따로 적으면 반드시 어긋난다(copydesk 스킬 문서의 그 경고 그대로) —
   그래서 import 해서 쓴다, 값을 다시 타이핑하지 않는다.

사용법:
  python3 scripts/make-copydesk.py output/drafts/{슬러그} /tmp/{슬러그}-spec.json
  python3 ~/.claude/skills/copydesk/build.py /tmp/{슬러그}-spec.json /tmp/{슬러그}-desk.html
  → Artifact 로 퍼블리시
"""
import importlib.util
import json
import re
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


EB = _load("edit_brief", os.path.join(ROOT, "scripts", "edit-brief.py"))
CB = _load("check_brief", os.path.join(ROOT, "scripts", "check-brief.py"))

KIND_LABEL = {
    "cover": "표지", "alarm": "불안", "paper": "근거", "swap": "대조",
    "bridge": "다리", "today": "오늘", "tool": "도구", "cta": "CTA", "beats": "증거",
}
# 🔴 E9(오늘 한 문장) · E15(문단 금지) 상수를 그대로 쓴다 — 화면에 안 보이면
#    사람이 한계를 모르고 고치고, 되돌아온 워딩이 게이트에 걸린다(copydesk 문서 경고).
TODAY_LINE = (8, 40)          # scripts/check-brief.py E9
LEAD_ITEM = CB.LEAD_ITEM_MAX  # 60자
FIELD_LABEL = {
    "title": "제목", "sub": "부제", "badge": "배지", "kicker": "라벨",
    "limit": "한계", "line": "한 문장", "name": "이름", "foot": "각주",
    "lead": "본문", "how": "할 일", "runhead": "지면 머리",
}


def field_max(t, key):
    if t == "today" and key == "line":
        return TODAY_LINE[1]
    if key in ("lead", "how") or key.startswith(("lead.", "how.")):
        return LEAD_ITEM
    return None


def field_min(t, key):
    if t == "today" and key == "line":
        return TODAY_LINE[0]
    return None


def note_for(t, key):
    if key.startswith("quote."):
        return "인용 — 원문의 그 문장이다. 바꾸면 근거와 안 맞을 수 있다"
    if key.startswith(("fig.", "evidence.")) and key.endswith("cap"):
        return "그림·실물 밑에 붙는 설명"
    if t == "today" and key == "line":
        return f"따옴표로 감싼, 부모가 그대로 읽을 한 문장 ({TODAY_LINE[0]}~{TODAY_LINE[1]}자)"
    if key in ("lead", "how"):
        return f"항목당 {LEAD_ITEM}자까지 — 문단이 아니라 구로 쓴다"
    if key == "badge":
        return "손으로 안 고친다 — 실제 근거 수를 기계가 센다(고치면 다음 컴파일에서 되돌아간다)"
    return ""


def role_for(sl, i, total):
    t = sl.get("t")
    if t == "cover":
        return f"{i+1}/{total} · 훅({sl.get('hook_type','?')}) — 세상이 옮겨간 자리 한 줄"
    if t == "alarm":
        return f"{i+1}/{total} · 지금 흔들리는 전제"
    if t == "paper":
        return f"{i+1}/{total} · 근거 — {sl.get('fact','?')}"
    if t == "swap":
        return f"{i+1}/{total} · 예전/지금 대조"
    if t == "bridge":
        return f"{i+1}/{total} · 다리 — 이 트랙의 존재 이유"
    if t == "today":
        return f"{i+1}/{total} · 오늘 저녁 한 문장 (착지)"
    if t == "tool":
        return f"{i+1}/{total} · 도구 소개"
    if t == "cta":
        return f"{i+1}/{total} · CTA (마지막)"
    return f"{i+1}/{total}"


def rows_for(brief_path, folder):
    d = json.load(open(brief_path, encoding="utf-8"))
    slides = d.get("slides") or []
    total = len(slides)
    out = []
    for i, k in enumerate(EB.rows(d)):
        pass  # EB.rows() 는 «시트용 평면 목록» — 아래서 장 단위로 다시 묶는다
    # 장 단위로 묶어야 copydesk 가 카드 하나에 그 장의 칸을 전부 보여준다.
    per_slide = {}
    for key, val, delible in EB.rows(d):
        if not key.startswith("s"):
            continue
        head, rest = key.split(".", 1)
        idx = int(head[1:]) - 1
        per_slide.setdefault(idx, []).append((rest, val))

    for i, sl in enumerate(slides):
        t = sl.get("t")
        fields = []
        for rest, val in per_slide.get(i, []):
            label = FIELD_LABEL.get(rest.split(".")[0], rest)
            fields.append({
                "key": rest, "value": val,
                "max": field_max(t, rest), "min": field_min(t, rest),
                "note": f"{label} — {note_for(t, rest)}".rstrip(" —"),
            })
        # 🔴 자유 메모 칸 — 사용자 요청(2026-09-03) 「각 페이지별로 추가로 뭘 넣고
        #    이런 거 넣을 수 있는 칸도 만들어」. 이건 brief.json 의 실제 슬롯이 아니다 —
        #    «이 장에 뭘 더 하고 싶은가»라는 요청이라, 되돌아오면 슬롯 값으로 그대로
        #    되박지 않고 **사람이 읽어서 판단한다**(근거 교체·새 장 등은 기계가 못 고른다).
        #    그래서 키를 `_` 로 시작해 edit-brief.py 의 known 키와 절대 안 겹치게 한다.
        fields.append({
            "key": "_note", "value": "", "max": None, "min": None,
            "note": "이 장에 추가로 넣고 싶은 것 — 새 근거·그림·문구·구조 무엇이든 "
                    "자유롭게 (brief.json 슬롯이 아니라 요청 메모예요)",
        })
        img = os.path.join(folder, f"slide-{i}.png")
        out.append({
            "n": i + 1, "kind": KIND_LABEL.get(t, t),
            "img": img if os.path.exists(img) else "",
            "role": role_for(sl, i, total),
            "fields": fields,
        })
    return out


def basis_for(d, facts_path):
    """화면의 사실 → 원장 행. «검색으로 안 나오는 사실» 자리를 채운다."""
    if not os.path.exists(facts_path):
        return [], []
    rows = (json.load(open(facts_path, encoding="utf-8")) or {}).get("rows") or {}
    used = sorted({s["fact"] for s in d.get("slides") or [] if s.get("fact")})
    basis, sources = [], []
    for fid in used:
        r = rows.get(fid) or {}
        claim = r.get("claim", "")[:90]
        basis.append({"label": fid, "value": claim, "src": r.get("src", "")})
        sources.append(r.get("src", ""))
    return basis, [s for s in sources if s]


def main():
    if len(sys.argv) != 3:
        print("사용법: make-copydesk.py output/drafts/{슬러그} <출력.json>")
        return 2
    folder, out = os.path.abspath(sys.argv[1].rstrip("/")), sys.argv[2]  # 🔴 img 경로는 절대경로여야 한다
    bp = os.path.join(folder, "brief.json")
    if not os.path.exists(bp):
        print(f"❌ brief.json 이 없다: {bp} — 이 어댑터는 브리프 트랙 전용이다")
        return 2
    d = json.load(open(bp, encoding="utf-8"))
    slides = d.get("slides") or []
    cover = next((s for s in slides if s.get("t") == "cover"), {})
    basis, sources = basis_for(d, CB.FACTS)

    spec = {
        "slug": d.get("slug", os.path.basename(folder)),
        # 🔴 표기를 **전부** 벗긴다 (2026-09-04). `==` 만 벗기고 있어서 아티팩트 제목이
        #    「AI 시대에 아이는 [[뭘]] 잘해야 할까요」로 나갔다 — 사람이 보는 이름에
        #    우리 내부 표기가 실리면 «깨진 것»으로 읽힌다. 템플릿이 아는 표기 셋
        #    (`==형광==`·`[[코랄]]`·`__물결__`)을 같이 지운다.
        "title": re.sub(r"==|\[\[|\]\]|__", "",
                        (cover.get("title") or "").replace("\n", " ")),
        "kicker": "브리프 · AI 시대 교육 — 워딩 고치기",
        # 🔴 «지우는 법»을 안내에 넣는다 (2026-09-04 사용자 요청 「내가 삭제하는
        #    문장은 안 들어가야 해」). 칸을 비우면 복사본에 «(없음)» 으로 나가고,
        #    받는 쪽이 그 줄을 실제로 지운다 — 안 적어 두면 비운 칸이 «실수»로 읽힌다.
        "hint": "값만 고치세요. 🔴 문장을 아예 빼려면 그 칸을 «비우면» 됩니다 "
                "(복사본에 «(없음)» 으로 나가고 실제로 지워집니다). "
                "강조는 [[코랄]] · ==형광== · __물결__ 셋 중 하나만 씁니다 "
                "(그 밖의 «»·<> 는 게이트가 반려해요). 되박기: edit-brief.py --apply",
        "design": [
            {"label": "장 구성", "value": f"{len(slides)}장 · "
             + " → ".join(KIND_LABEL.get(s.get('t'), s.get('t')) for s in slides),
             "why": "인스타 캐러셀 상한이 10칸이라 8~10장으로 못박혀 있다 (E2)"},
            {"label": "다리", "value": next((s.get("kicker", "") for s in slides
                                            if s.get("t") == "bridge"), ""),
             "why": "이 트랙의 존재 이유 — 세상 얘기를 오늘 저녁으로 데려온다"},
        ],
        "basis": basis,
        "sources": sources,
        "rows": rows_for(bp, folder),
    }
    json.dump(spec, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    n_fields = sum(len(r["fields"]) for r in spec["rows"])
    print(f"✅ {len(spec['rows'])}장 · {n_fields}칸 → {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
