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
    # 🔴 «왜 이 흐름인가» — copydesk 규약이 요구한다. 사람이 워딩을 고치려면
    #    그 자리가 무엇을 하는 자리인지 알아야 한다.
    design = [
        {"label": "형식", "value": str(m.get("format", "")),
         "why": str(m.get("concept", ""))},
        {"label": "화자", "value": "아이" if m.get("speaker") == "child" else "부모",
         "why": "한 편에 한 목소리 (ADR-0033) — 연구 구간도 같은 목소리로 읽는다"},
        {"label": "꼬리", "value": "훅 → 약속 → 본문 → 연구 구간 → CTA",
         "why": "착지 투표는 폐지됐다 (ADR-0055). 마지막 연구 컷 자막이 착지를 겸한다"},
        {"label": "아이 쪽 한 줄", "value": str(m.get("insight", "")),
         "why": "연구 주제가 여기서 나온다 (ADR-0046 §4) · 캡션·첫 댓글도 이 줄을 읽는다"},
    ]
    # 🔴 폭 한계를 **계약에서 읽는다** (2026-08-24). 여기 13.0/19.0 을 박아두고 있었고
    #    계약이 15.0 으로 내려간 뒤(ADR-0051) 교정 책상만 옛 값을 보여줬다 —
    #    사람이 «13 이하로 고쳐야지» 하고 문장을 뭉갠다. copydesk 규약 ②가 못박은 자리다:
    #    「글자 수 한계는 린터에서 그대로 가져온다. 두 곳에 따로 적으면 반드시 어긋난다.」
    cap = _contract_cap()
    rows = []
    for c in d["cuts"]:
        n = c["n"]
        # 🔴 그림은 «컷 번호»가 아니라 `cuts[].img` 로 집는다. 한 그림을 여러 컷이 나눠
        #    쓰는 골격(항목 3컷 · 연구 구간)에서 번호로 집으면 빈칸이 되거나 옛 번호의
        #    고아 파일이 붙는다 — 고치는 사람이 딴 그림을 보고 워딩을 고치게 된다.
        img = os.path.abspath(os.path.join(
            a.folder, "scenes", c.get("img") or f"cut{n}.png"))
        fields = []
        vo = list(c.get("vo") or [])
        keys = [f"컷{n}.vo[{i}]" for i in range(len(vo))]
        # 🎙 대사별 화자 (2026-08-28 사용자 «각 대사별 누가 말하는지도 나와야지» · ADR-0119 배선).
        #    음성은 원테이크 한 목소리(ADR-0033·0039)지만 «극 중 화자»는 갈린다:
        #    연구 컷 = 선생님 · 인용부호 줄 = 인용된 쪽 · 나머지 = 편의 기본 화자.
        #    귀속은 기계가 확정 못 하므로(S45 사유) 표시용이다 — 틀리면 사람이 책상에서 본다.
        _base_spk = {"child": "밀리", "parent": str(m.get("casting") or "엄마"),
                     "dad": "아빠"}.get(str(m.get("speaker") or ""), "밀리")
        _quote_spk = (str(m.get("casting") or "엄마") if m.get("speaker") == "child"
                      else "밀리") + " (인용)"
        # 🔴 **`cuts[].voWho` 가 있으면 그게 이긴다** (2026-09-21 신설 · 사용자가 잡았다).
        #    위 `_quote_spk` 는 ADR-0335(나레이터는 인용 줄을 안 든다)를 «화자가 아이면
        #    인용은 무조건 상대역»으로 읽는다. 그런데 사장님이 확정한 훅 골격
        #    (2026-09-18 · 「컷1 = 아이가 소리 내어 하는 말」)과 원장 1위 `물먹고싶어` 는
        #    **아이가 인용 줄을 직접 든다** — `voWho: ["child"]` 로 그 사실을 적고 있다.
        #    그 필드를 안 읽어서 책상이 밀리의 대사를 「엄마 (인용)」으로 찍었고,
        #    사장님이 「이거는 밀리가 말해야하네」로 잡았다. 추정보다 **적힌 값**이 먼저다.
        _WHO = {"child": "밀리", "parent": str(m.get("casting") or "엄마"),
                "mom": "엄마", "dad": "아빠", "teacher": "선생님"}
        _vowho = c.get("voWho") or []
        # 제안이 줄을 늘리면 그 수만큼 칸을 만든다
        extra = [k for k in prop if k.startswith(f"컷{n}.vo[") and k not in keys]
        for k in keys + sorted(extra):
            i = int(k.split("[")[1].rstrip("]"))
            cur = vo[i] if i < len(vo) else ""
            val = prop.get(k, cur)
            note = f"폭 {width(val)}/{cap}"
            if val != cur:
                note += f" · 현행: {cur}" if cur else " · 🆕 늘린 줄"
            _named = _WHO.get(str(_vowho[i])) if i < len(_vowho) else None
            _spk = ("선생님" if c.get("rcard")
                    else (_named + " (인용)") if _named
                    else _quote_spk if any(q in str(val) for q in '"“”«»')
                    else _base_spk)
            fields.append({"key": f"vo[{i}]", "value": val, "max": None,
                           "note": note, "speaker": _spk})
        # 🔴 연구 컷은 «그림/움직임»이 없다 — 클립을 안 굽고 화면은 연구 카드가 채운다
        #    (ADR-0043·0047). 빈 «그림: … / 움직임: »을 그대로 내보내면 고치는 사람이
        #    «왜 이 자리인지»를 못 읽는다 — copydesk 규약이 요구하는 바로 그 값이다.
        if c.get("rcard"):
            _rc_all = [x["n"] for x in d["cuts"] if x.get("rcard")]
            _pos, _tot = _rc_all.index(n) + 1, len(_rc_all)
            _role = f"연구 {_pos}/{_tot}" + (" — 착지" if n == _rc_all[-1] else "")
            _why = ("이야기 선생님이 보드로 설명하는 구간. 결론이 아니라 **절차**를 말한다"
                    "(«268명에게 / 실험했더니»). 화면은 연구 카드가 채우므로 그림 지시가 없다")
            if n == _rc_all[-1]:
                _why = ("🔴 **이 편의 마지막 자막**이다 — 착지 카드가 폐지돼(ADR-0055) "
                        "이 줄이 착지를 겸한다. 앞 줄들이 쌓아 온 근거의 결론이어야 한다")
        else:
            _role = BEAT_KO.get(c.get("beat", ""), c.get("beat", ""))
            _why = (f"그림: {str(c.get('scene',''))[:90]}… / "
                    f"움직임: {str(c.get('motion',''))[:70]}")
        rows.append({
            "n": n, "kind": "연구" if c.get("rcard") else (c.get("beat") or c.get("seg", "")),
            "img": img if os.path.exists(img) else "",
            "role": _role, "why": _why,
            "fields": fields,
        })
    spec = {"slug": os.path.basename(a.folder.rstrip("/")),
            "title": m.get("title", ""), "kicker": "릴스 자막 — 워딩 고치기",
            "hint": "칸을 직접 고치세요. 되돌리기를 누르면 제안(B안)으로 돌아갑니다 — 현행(A안)은 칸 아래 회색 글씨입니다.",
            "design": design, "rows": rows}
    json.dump(spec, open(a.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"✅ {a.out} · 컷 {len(rows)}개 · 칸 {sum(len(r['fields']) for r in rows)}개")


if __name__ == "__main__":
    main()
