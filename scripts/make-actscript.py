#!/usr/bin/env python3
"""연기 스크립트 — 대본을 «드라마 대본»으로 펼쳐 사람이 장면 지시를 할 수 있게 한다.

🔴 왜 생겼나 (2026-08-20 사용자 지시):
   「앞으로 우리가 업무할 때 자막이랑 너가 연기하는 script를 보내줘. 어떤 표정 등으로
    할건지 드라마 스크립트처럼. 내가 그러면 더 장면 지시를 잘 할 수 있게.」

   그때까지 승인 게이트에 나간 것은 **자막과 스토리보드 PNG** 뿐이었다. 그런데 표정은
   `brand/acting-map.json` 이 `beat`·`emotion` 에서 **기계로 파생**하므로, 대본 파일을
   읽어도 «이 컷에서 엄마가 무슨 얼굴인지»가 안 보인다. 실제로 마트편은 `esc` 3컷이
   같은 규칙에 걸려 **세 컷이 같은 표정**으로 나갔고, 사용자가 영상을 보고서야 잡았다.

   👉 파생된 표정을 **승인 전에** 펼쳐 보여야 한다. 그래야 사람이 그림을 굽기 전에
      「이 컷은 이런 얼굴이어야지」를 말할 수 있다 — 게이트 ① 안쪽이라 **비용 0원**이다.

🔴 이건 «있으면 좋은 뷰»가 아니라 **게이트 산출물**이다. make-reel Phase 3 가 이 파일을
   자막과 함께 보내도록 박혀 있다. 지시로만 적으면 안 지켜진다 — 이 레포가 규칙 ⑨(표정은
   정지 그림으로 판정 못 한다)·⑯(쌓인 판은 굽어서 봐야 한다)에서 이미 두 번 겪었다.

사용법:
  python3 scripts/make-actscript.py output/drafts/{슬러그}            # 표준출력 + actscript.md
  python3 scripts/make-actscript.py output/drafts/{슬러그} --stdout   # 파일로 안 씀
"""
import argparse
import importlib.util
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, "scripts", f"{name}.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def build(folder):
    ad = _load("acting-direction")
    vmap = json.load(open(os.path.join(ROOT, "brand", "acting-map.json"), encoding="utf-8"))
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    m = d.get("meta") or {}
    cuts = [c for c in (d.get("cuts") or []) if c.get("kind") == "scene"]

    L = []
    slug = os.path.basename(folder.rstrip("/"))
    L.append(f"# 연기 스크립트 — {slug}")
    L.append("")
    L.append(f"**{m.get('coverTitle') or m.get('title','')}**  ·  형식 {m.get('format')} · "
             f"화자 {m.get('speaker','child')} · 개그 {m.get('gag','—')}")
    L.append("")
    L.append(f"> {m.get('concept','')}")
    L.append("")
    L.append("🔴 **표정은 «감정 이름»이 아니라 «부위 상태»로 읽는다** — 눈썹·입·눈이 무엇을 하나. "
             "고칠 곳을 짚으실 때도 그렇게 주시면 그대로 그림 프롬프트에 들어갑니다.")
    L.append("")

    for c in cuts:
        n = c.get("n")
        beat = f" · {c['beat']}" if c.get("beat") else ""
        L.append("---")
        L.append("")
        L.append(f"## 컷 {n}{beat}  ·  {c.get('sec','?')}초  ·  감정 «{c.get('emotion','—')}»")
        L.append("")

        # ── 화면 (무엇이 일어나나) ─────────────────────────────────────────
        L.append(f"**[화면]** {str(c.get('motion') or '—').strip()}")
        L.append("")

        # ── 배우별 표정 (파생 + 덮어쓰기) ─────────────────────────────────
        #    🔴 파생을 그대로 보여준다 — 사람이 «지금 뭐가 나가는지»를 봐야 고칠 수 있다.
        try:
            tone, start, turn, end, shift = ad.face(vmap, d, c)[:5]
        except Exception:
            tone = start = turn = end = shift = None
        faces = {}
        try:
            faces = ad.faces(vmap, d, c) or {}
        except Exception:
            pass

        # `faces()` 는 {배우: [시작, 중간, 끝, 전환]} 을 준다 (표정 3단 + 전환 문장)
        #
        # 🔴 **`face` 가 딕셔너리면 그게 이 컷의 출연진이다** (2026-08-26 · ADR-0082).
        #    전에는 파생(`ad.faces`)이 준 배우만 찍었다. 그래서 두 가지가 조용히 틀렸다:
        #    ① 말하는 물건(`meta.props` — 곰인형·실내화…)은 파생이 모르므로 **얼굴 지시가
        #       통째로 사라졌다.** 등원가방 편 컷5 의 「곰인형」이 그랬다.
        #    ② 반대로 파생은 `casting` 을 항상 넣으므로, 화면에 사람이 없는 컷(scene 에
        #       「사람은 화면에 없다」)에도 **「밀리」를 지시했다.** 없는 배우에게 표정을 주는
        #       스크립트는 게이트에서 사람을 속인다 — 이 뷰의 존재 이유가 그 반대다(삽질방지 ②).
        #    작가가 딕셔너리로 배우를 적었으면 그게 화면이다. 문자열·없음이면 파생을 그대로 쓴다.
        #    🔴 순서는 **파생 순서를 그대로 둔다** — 딕셔너리 키 순으로 바꾸면 기존 편의
        #       출력이 배우 순서만 뒤집힌다(잘크는신호에서 실측). 파생이 아는 배우를 먼저
        #       그 순서로 찍고, 파생이 모르는 배우(물건)만 뒤에 붙인다.
        ov = c.get("face")
        if isinstance(ov, dict) and ov:
            _order = [(w, st) for w, st in (faces or {}).items() if w in ov]
            _order += [(w, None) for w in ov if w not in (faces or {})]
        else:
            _order = list((faces or {}).items())

        seen = {}
        for who, st in _order:
            if isinstance(st, (list, tuple)):
                a, mid, b, shift = (list(st) + [None] * 4)[:4]
            elif st:
                a, mid, b, shift = None, None, st, None
            else:
                # 파생이 모르는 배우(물건) — 작가가 적은 줄이 곧 «끝» 상태다
                a, mid, b, shift = None, None, None, None
            over = ""
            if isinstance(ov, dict) and who in ov:
                over = "  ✍️직접 지정"
                b = str(ov[who] or "").strip() or b
            elif isinstance(ov, str) and ov.strip() and who == (m.get("casting") or "밀리"):
                over = "  ✍️직접 지정"
            # 🔴 파생이 두 배우에게 **같은 얼굴**을 주는 일이 있다 (상대역 규칙 하나를
            #    화면의 모든 «남»에게 물린다). 그걸 눈에 보이게 표시한다 — 마트편 컷5 에서
            #    누워 있는 밀리가 «팔짱 끼고 내려다보는» 토리 얼굴을 받았다.
            dup = "  ⚠️ {} 와 같은 얼굴".format(seen[b]) if b and b in seen else ""
            if b:
                seen.setdefault(b, who)
            L.append(f"**[{who}]**{over}{dup}")
            if a:
                L.append(f"  · 시작 — {a}")
            if mid:
                L.append(f"  · 중간 — {mid}")
            if b:
                L.append(f"  · 끝 — {b}")
            L.append("")

        # ── 대사(자막) ───────────────────────────────────────────────────
        # 🔴 줄 화자(`voWho` · ADR-0169)를 **여기에 편다.** 승인자가 「이 줄을 누가 말하나」를
        #    보는 화면은 여기뿐이다 — 대본 파일엔 배열 하나로만 있고 PNG 는 글자만 보여준다.
        #    적힌 줄만 이름을 단다(안 적힌 줄은 편의 화자라 매 줄 반복하면 눈이 미끄러진다).
        vo = c.get("vo") or []
        secs = c.get("voSec") or []
        who = c.get("voWho") or []
        WHO_KO = {"child": "밀리", "parent": "엄마", "dad": "아빠", "teacher": "이야기 선생님"}
        if vo:
            L.append("**[자막]**")
            for i, t in enumerate(vo):
                s = f"  ({secs[i]:.1f}초)" if i < len(secs) else ""
                w = str(who[i] or "").strip() if i < len(who) else ""
                w = f"  ← **{WHO_KO.get(w, w)}가 말한다**" if w else ""
                L.append(f"  {i+1}. 「{t}」{s}{w}")
            L.append("")

    # ── 착지·CTA ─────────────────────────────────────────────────────────
    L.append("---")
    L.append("")
    if (m.get("landing") or "resolved") == "open":
        L.append("## 착지 — 열린 착지 (투표)")
        L.append("")
        L.append(f"**[통찰]** {m.get('insight','—')}")
        L.append(f"**[질문]** {m.get('landQ','—')}")
        for i, ch in enumerate(m.get("landChoices") or []):
            L.append(f"  {i+1}️⃣ {ch}")
    else:
        L.append("## 착지 — 닫힌 착지")
        L.append("")
        L.append(f"**[통찰]** {m.get('insight','—')}")
        L.append(f"**[가져갈 것]** {m.get('takeaway','—')}")
    L.append("")
    cta = d.get("cta") or {}
    L.append(f"## CTA — {cta.get('variant','—')}")
    L.append("")
    L.append(f"**[제목]** {cta.get('title','—')}")
    L.append(f"**[약속]** {cta.get('promise','—')}")
    L.append("")
    L.append("---")
    L.append("")
    L.append("### 고치실 때")
    L.append("")
    L.append("- **자막** — 「컷3 자막1: …」 처럼 주시면 그대로 넣습니다")
    L.append("- **표정** — 「컷5 엄마: 입이 반쯤 열린 채 다물지 못한다」 처럼 **부위**로 주세요")
    L.append("- **화면** — 「컷2: 신발이 화면 안쪽에 보이게」 처럼 주시면 그림 프롬프트가 바뀝니다")
    L.append("")
    L.append("🔴 여기까지 **비용 0원**입니다. 그림·클립은 승인 뒤에 굽습니다.")
    return "\n".join(L) + "\n"


def main():
    ap = argparse.ArgumentParser(description="대본을 드라마 대본처럼 펼친다 (승인 게이트용)")
    ap.add_argument("folder")
    ap.add_argument("--stdout", action="store_true", help="파일로 쓰지 않고 출력만")
    a = ap.parse_args()
    if not os.path.isfile(os.path.join(a.folder, "storyboard.json")):
        sys.exit(f"❌ storyboard.json 없음: {a.folder}")
    out = build(a.folder)
    if a.stdout:
        print(out)
        return 0
    p = os.path.join(a.folder, "actscript.md")
    open(p, "w", encoding="utf-8").write(out)
    print(out)
    print(f"✅ {p}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
