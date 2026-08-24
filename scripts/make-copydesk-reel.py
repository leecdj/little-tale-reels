#!/usr/bin/env python3
"""릴스 storyboard.json → copydesk 스펙 어댑터.

  python3 scripts/make-copydesk-reel.py <편 폴더> <out-spec.json> [--proposal p.json]

- 칸 = 자막 줄(vo). 시스템 언어(beat·seg·CTA 고정 문구)는 뽑지 않는다 — 사람이 고칠 자리가 아니다.
- --proposal: {"컷n.vo[i]": "새 문장"} 을 값으로 싣고, 현행 문장은 note 에 «현행: …» 로 남긴다.
  (A/B 비교용 — 되돌리기 = 제안 유지, note = 본래)
- 🔴 폭 한계(13)는 글자 수가 아니라 **가중 폭**(한글1·공백0.35·라틴0.55)이라 max 로 못 싣는다.
  note 에 폭을 계산해 적는다. 돌아온 워딩은 어차피 계약이 다시 잰다 (copydesk 규약 ②).
"""
import argparse
import json
import os
import sys


def _contract_cap():
    """`check-storyboard.py` 의 `CAP_WIDTH_MAX` 를 그대로 쓴다 — 복제하지 않는다."""
    import importlib.util
    _p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "check-storyboard.py")
    _s = importlib.util.spec_from_file_location("_cs", _p)
    _m = importlib.util.module_from_spec(_s)
    _s.loader.exec_module(_m)
    return float(_m.CAP_WIDTH_MAX)


def width(t):
    s = 0.0
    for ch in t:
        if ch.isspace():
            s += 0.35
        elif "가" <= ch <= "힣" or "ㄱ" <= ch <= "ㆎ":
            s += 1.0
        else:
            s += 0.55
    return round(s, 1)


BEAT_KO = {"setup": "설정 — 평화·계획", "trigger": "발화 — 계획이 어긋남", "esc": "격화 — 같은 문제가 더 크게",
           "turn": "반전 — 패턴 부수기", "button": "버튼 — 마지막 펀치·교훈 금지"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("out")
    ap.add_argument("--proposal")
    a = ap.parse_args()
    d = json.load(open(os.path.join(a.folder, "storyboard.json"), encoding="utf-8"))
    prop = json.load(open(a.proposal, encoding="utf-8")) if a.proposal else {}
    m = d["meta"]
    # 🔴 폭 한계를 **계약에서 읽는다** (2026-08-24). 여기 13.0/19.0 을 박아두고 있었고
    #    계약이 15.0 으로 내려간 뒤(ADR-0051) 교정 책상만 옛 값을 보여줬다 —
    #    사람이 «13 이하로 고쳐야지» 하고 문장을 뭉갠다. copydesk 규약 ②가 못박은 자리다:
    #    「글자 수 한계는 린터에서 그대로 가져온다. 두 곳에 따로 적으면 반드시 어긋난다.」
    cap = _contract_cap()
    rows = []
    for c in d["cuts"]:
        n = c["n"]
        img = os.path.abspath(os.path.join(a.folder, "scenes", f"cut{n}.png"))
        fields = []
        vo = list(c.get("vo") or [])
        keys = [f"컷{n}.vo[{i}]" for i in range(len(vo))]
        # 제안이 줄을 늘리면 그 수만큼 칸을 만든다
        extra = [k for k in prop if k.startswith(f"컷{n}.vo[") and k not in keys]
        for k in keys + sorted(extra):
            i = int(k.split("[")[1].rstrip("]"))
            cur = vo[i] if i < len(vo) else ""
            val = prop.get(k, cur)
            note = f"폭 {width(val)}/{cap}"
            if val != cur:
                note += f" · 현행: {cur}" if cur else " · 🆕 늘린 줄"
            fields.append({"key": f"vo[{i}]", "value": val, "max": None, "note": note})
        rows.append({
            "n": n, "kind": c.get("beat") or c.get("seg", ""),
            "img": img if os.path.exists(img) else "",
            "role": BEAT_KO.get(c.get("beat", ""), c.get("beat", "")),
            "why": f"그림: {str(c.get('scene',''))[:90]}… / 움직임: {str(c.get('motion',''))[:70]}",
            "fields": fields,
        })
    spec = {"slug": os.path.basename(a.folder.rstrip("/")),
            "title": m.get("title", ""), "kicker": "릴스 자막 — 워딩 고치기",
            "hint": "칸을 직접 고치세요. 되돌리기를 누르면 제안(B안)으로 돌아갑니다 — 현행(A안)은 칸 아래 회색 글씨입니다.",
            "rows": rows}
    json.dump(spec, open(a.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"✅ {a.out} · 컷 {len(rows)}개 · 칸 {sum(len(r['fields']) for r in rows)}개")


if __name__ == "__main__":
    main()
