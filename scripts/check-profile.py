#!/usr/bin/env python3
"""간판 문안 검사 — `docs/POSITIONING.md` §5 의 기계 구현.

    python3 scripts/check-profile.py                 # brand/profile.json
    python3 scripts/check-profile.py <파일>          # 다른 파일
    python3 scripts/check-profile.py --warn-only     # 실패해도 0 으로 끝낸다

🔴 왜 있나 (2026-09-01 · ADR-0156):
   프로필 문안의 실물 값이 레포 어디에도 없었다. 아는 유일한 값은 ADR-0114 **Context
   산문에 인용된 바이오 한 줄**이었다 — 결정도 규격도 아니고, 기계가 볼 수 있는 자리도
   아니다. 간판은 편보다 훨씬 오래 서 있는데(모든 방문자가 본다) 게이트가 0개였다.

🔴 **못 재는 건 안 잰다.** 「1줄이 상태로 썼나」·「3줄 숫자가 설득력 있나」는 뜻이라
   어휘로 못 가른다. 여기서 재는 건 형태뿐이다 — 형태를 통과했다고 좋은 간판이 아니다.
   뜻은 사람이 3초 테스트로 본다(POSITIONING §9-7).

🔴 이 파일은 **실물의 사본이 아니다.** 사람이 앱에서 다르게 적으면 레포는 모른다
   (인스타 프로필을 읽는 경로가 없다). 그래서 `applied` 를 숨기지 않고 남긴다.
"""
from __future__ import annotations
import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# ── 인스타 칸 상한 (EXTERNAL-FACTS 2026-09-01 · 2차 출처라 신뢰 «중간») ──────────
NAME_MAX = 30       # 이름칸
BIO_MAX = 150       # 소개글 전체
BIO_LINE_MAX = 30   # 한 줄 — 좁은 화면에서 접히지 않는 선. 우리 규칙이지 인스타 제한이 아니다
BIO_LINES = 4       # POSITIONING §9-2

# ── 해요체 (절대룰 1) ─────────────────────────────────────────────────────────
# 🔴 종결 부호를 요구해 연결형(「합니다만」)은 안 잡는다. 자의 원본은 `check-comment.py`
#    의 HAPNIDA — 값이 갈리면 그쪽이 맞다.
HAPNIDA = re.compile(r"(습니다|합니다|입니다|됩니다|립니다|십니다|랍니다|십시오)\s*[.!?]?$")

MONEY = re.compile(r"\d[\d,]*\s*원|할인|세일|특가|프로모|무료체험")
# 🔴 AI 를 «간판에» 안 건다 (ADR-0156 D4). 제품 설명에서 숨기라는 뜻이 아니다.
AI_WORDS = re.compile(r"\bAI\b|인공지능|GPT|챗봇|챗지피티")


def _fields(d):
    """검사 대상 문자열 — 사람이 프로필에서 읽는 칸만. `why`·`note` 는 우리 메모라 뺀다."""
    out = [("이름칸", d.get("name") or "")]
    for i, line in enumerate(d.get("bio") or [], 1):
        out.append((f"소개글 {i}줄", line))
    for h in d.get("highlights") or []:
        out.append(("하이라이트 제목", h.get("title") or ""))
    lk = d.get("link") or {}
    if lk.get("label"):
        out.append(("링크 라벨", lk["label"]))
    return out


def check(path):
    fails, notes = [], []
    if not os.path.exists(path):
        return [f"N0 `{path}` 이 없다 — 간판 정본이 없으면 검사가 «0건 통과» 가 된다"], []
    try:
        d = json.loads(open(path, encoding="utf-8").read())
    except json.JSONDecodeError as e:
        return [f"N0 `{path}` 이 JSON 이 아니다 — {e}"], []

    name = (d.get("name") or "").strip()
    bio = d.get("bio") or []

    # N1 이름칸 — 검색되는 유일한 칸
    if not name:
        fails.append("N1 이름칸이 비었다 — 검색에 걸리는 유일한 칸이다 (POSITIONING §9-1)")
    elif len(name) > NAME_MAX:
        fails.append(f"N1 이름칸이 {len(name)}자 — 상한 {NAME_MAX}자")
    elif "·" not in name and " " not in name:
        notes.append(f"  🔺 이름칸에 «무엇을 하는 곳인지» 가 안 보인다: {name!r} — "
                     f"브랜드명만 두면 아무도 모르는 이름이라 검색에서 죽는다")
    else:
        notes.append(f"  ✓ 이름칸 {len(name)}/{NAME_MAX}자  {name}")

    # N2 소개글 — 네 줄, 한 줄에 한 가지 일
    if len(bio) != BIO_LINES:
        fails.append(f"N2 소개글이 {len(bio)}줄 — {BIO_LINES}줄이어야 한다 "
                     f"(누구 / 무엇을 얻나 / 왜 여기 / 행동 하나)")
    total = sum(len(x) for x in bio) + max(0, len(bio) - 1)
    if total > BIO_MAX:
        fails.append(f"N2 소개글 총 {total}자 — 상한 {BIO_MAX}자")
    for i, line in enumerate(bio, 1):
        if not line.strip():
            fails.append(f"N2 소개글 {i}줄이 비었다")
        elif len(line) > BIO_LINE_MAX:
            fails.append(f"N2 소개글 {i}줄이 {len(line)}자 — 한 줄 상한 {BIO_LINE_MAX}자. "
                         f"줄이 접히면 «한 줄 한 가지» 가 깨진다")
    roles = d.get("bio_roles") or []
    if len(roles) != len(bio):
        fails.append(f"N2 bio_roles 가 {len(roles)}개 — 소개글 {len(bio)}줄과 짝이 안 맞는다")

    # ── N11. 소개글 마지막 줄은 «행동»이다 ── (2026-10-12 신설 · 설계서 `docs/superpowers/specs/2026-10-12-reel-concept-values-through-story-design.md` §5-2)
    #
    # 🔴 네 줄의 역할은 누구·무엇을 얻나·왜 여기·**행동 하나**다(ADR-0157 D3).
    #    2026-10-12 실측에서 실물의 넷째 줄이 「👇 by Little Tale 리틀테일」이었다 —
    #    **서명이지 행동이 아니다.** 링크는 걸려 있는데 누르라는 말이 없는 간판이
    #    그렇게 섰다. 역할 이름(`bio_roles`)만 맞고 그 역할을 안 지키는 자리라
    #    `N2` 가 못 본다 — 이 레포의 대표 사고인 «헛돎»이 그 모양이다(CLAUDE.md §9).
    # 🔴 자는 **해요체 종결**이다. 절대룰 1 이 이미 해요체 하나로 못 박았으므로
    #    새 규격을 만드는 게 아니라 그 룰을 이 칸에 대는 것이다.
    #    꼬리의 이모지·공백은 떼고 본다 — 「…보세요 👇」가 정상 꼴이다.
    if len(bio) == BIO_LINES:
        _last = re.sub(r"[^\w.!?]+$", "", (bio[-1] or "").strip())
        if not re.search(r"(세요|해요|어요|아요|예요|에요|요)[.!?]?$", _last):
            fails.append(
                f"N11 소개글 마지막 줄이 «행동»이 아니다: {bio[-1]!r} — 이 칸의 역할은 "
                f"«행동 하나»다(ADR-0157 D3). 서명·해시태그·이모지만 두면 방문자가 "
                f"누를 이유를 못 받는다. 해요체로 «무엇을 하라»고 적어라")
    if len(bio) == BIO_LINES and total <= BIO_MAX:
        notes.append(f"  ✓ 소개글 {BIO_LINES}줄 {total}/{BIO_MAX}자")

    # N3~N5 — 문장 단위 금지
    for label, text in _fields(d):
        if HAPNIDA.search(text.strip()):
            fails.append(f"N3 {label}에 합니다체: {text!r} — 해요체 하나로 (절대룰 1)")
        if MONEY.search(text):
            fails.append(f"N4 {label}에 가격·프로모: {text!r} — 절대룰 5")
        if AI_WORDS.search(text):
            fails.append(f"N5 {label}에 AI 를 걸었다: {text!r} — 간판에 AI 를 세우면 "
                         f"경쟁 대안이 «다른 AI 서비스 전부» 로 넓어진다 (ADR-0156 D4)")

    # N6 링크 — 하나만, 상태와 값이 같이 움직인다
    lk = d.get("link") or {}
    state, url = lk.get("state"), lk.get("url")
    if isinstance(url, list):
        fails.append(f"N6 링크가 {len(url)}개 — 선택지가 늘면 아무것도 안 고른다. 하나만")
    elif state == "확정" and not url:
        fails.append("N6 링크 state 가 «확정» 인데 url 이 비었다")
    elif state == "미확정" and url:
        fails.append(f"N6 링크 state 가 «미확정» 인데 url 이 있다: {url!r} — "
                     f"두 자리가 같이 움직여야 한다 (ADR-0156 D6)")
    elif state not in ("확정", "미확정"):
        fails.append(f"N6 링크 state 가 {state!r} — «확정» 또는 «미확정»")
    else:
        notes.append(f"  ✓ 링크 {state}")

    # N7 하이라이트 셋
    hl = d.get("highlights") or []
    if len(hl) != 3:
        fails.append(f"N7 하이라이트가 {len(hl)}개 — 3개다. 10개 만들면 아무도 안 누른다")
    for h in hl:
        if not (h.get("title") or "").strip():
            fails.append("N7 하이라이트 제목이 비었다")

    # N8·N9 고정 게시물 셋 — 유령 핀을 막는다
    pinned = d.get("pinned") or []
    if len(pinned) != 3:
        fails.append(f"N8 고정 게시물이 {len(pinned)}칸 — 3칸이다 (프로필 핀이 3개다)")
    for i, p in enumerate(pinned, 1):
        if not (p.get("role") or "").strip():
            fails.append(f"N8 핀 {i}칸에 역할이 없다 — 낯선 사람 / 믿게 / 사게")
        slug = p.get("slug")
        if slug is None:
            notes.append(f"  ✓ 핀 {i}칸 비움 — {p.get('role')}")
            continue
        ledger = os.path.join(ROOT, "data", "insights", f"{slug}.json")
        if not os.path.exists(ledger):
            fails.append(f"N9 핀 {i}칸 슬러그가 원장에 없다: {slug} — "
                         f"data/insights/{slug}.json 이 없다. 유령 핀이다")
        else:
            notes.append(f"  ✓ 핀 {i}칸 {slug}")

    return fails, notes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("path", nargs="?", default=os.path.join(ROOT, "brand", "profile.json"))
    ap.add_argument("--warn-only", action="store_true")
    a = ap.parse_args()

    fails, notes = check(a.path)
    for n in notes:
        print(n)
    if fails:
        print(f"\n❌ 간판 검사 {len(fails)}건 — {a.path}")
        for f in fails:
            print(f"  · {f}")
        applied = ((json.loads(open(a.path, encoding='utf-8').read()).get('applied') or {})
                   if os.path.exists(a.path) else {})
        if applied.get("state") == "적용":
            print("  🔴 이 문안은 «적용» 으로 표시돼 있다 — 실물 프로필도 같이 틀렸을 수 있다")
        return 0 if a.warn_only else 1
    print(f"\n✅ 간판 검사 통과 — {a.path}")
    print("   🔴 형태만 봤다. 3초 테스트는 사람이 한다 (POSITIONING §9-7)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
