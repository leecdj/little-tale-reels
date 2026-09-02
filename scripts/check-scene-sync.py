#!/usr/bin/env python3
"""P7 — **그림을 구운 뒤로 자막만 바뀐 컷**을 잡는다 (그림 굽기 직전 · 0원 지점).

🔴 왜 생겼나 (2026-08-29 · 부부싸움 편 컷5 실측):
   자막이 「아빠가 물 따르는 소리가 났어」 → 「미안하다는 말만 들렸어」로 바뀌었는데
   `scene` 은 그대로 「…어른 발 하나가 …**부엌 쪽으로** 멀어지고」였다 — 물 따르러
   가는 그림이다. **계약(`check-storyboard.py`)은 통과했다.** 사람이 읽어서 잡았다.

   규칙은 이미 있었다 (`make-reel/SKILL.md` §대사가 바뀌면 그림도 같이 본다).
   **기계가 없었다.** — 지시로 적으면 안 지켜진다(CLAUDE.md §9 와 같은 처방).

🔴 왜 `check-prompts.py` 의 P5 로는 못 잡나. P5 는 **시각(mtime)** 을 본다 —
   대본을 고친 뒤 `scene-prompt.py` 를 다시 돌리면 프롬프트가 «최신»이 되어 통과한다.
   낡은 건 파일 시각이 아니라 **뜻**이었다. 그리고 워딩 수정 루프
   (`edit-texts.py` → `recompose-reel.sh`)는 설계상 `scene`·`motion` 을 **안 건드린다**
   (클립 0원 유지가 목적이라 그게 옳다). 그래서 이 자리는 사람만 알아챌 수 있었다.

무엇을 보나 — **뜻을 판정하지 않는다. 변경만 추적한다.**
   그림 `scenes/cut{n}.png` 를 구운 시각을 기준으로,
     · 그 뒤로 `vo` 가 바뀌었고
     · 그 뒤로 `scene`·`motion` 은 한 번도 안 바뀌었으면
   → 🔺 «이 그림은 옛 대사 기준으로 구워졌다» 로 **보고만** 한다.

🔴 왜 하드 실패가 아닌가 — 그리고 왜 «뜻»을 안 보나.
   ⓑ(자막↔그림 의미 대조)를 먼저 재봤다. **글자로는 안 이어진다**: 부부싸움 컷5 의
   자막 「아빠가 물 따르는 소리」와 그 그림 지시 「부엌 쪽으로 멀어지고」는 겹치는 낱말이
   하나도 없다. 자막은 대사말로, 지시는 눈에 보이는 것으로 쓰기 때문이다.
   낱말 겹침(자모 2-gram 자카드)으로 «많이 바뀐 자막»만 걸러 보는 것도 재봤다 —
   가장 많이 바뀐 것들(자카드 0.0~0.13)을 손으로 확인하니 **전부 그림이 여전히 맞았다.**
   `check-scene.py` 가 이미 적어 둔 그 교훈이다: 대리치 게이트는 양방향으로 틀린다.
   그래서 여기선 **판정하지 않고 사람 앞에 두 줄을 나란히 놓는 것**까지만 한다.

🔴 재고 예행 (2026-08-29 · 대본 있는 10편 중 **그림을 구운 8편**):
   **2편 2컷**이 이 상태였다(미워 컷1 · 울컥하는순간 컷2 — 둘 다 눈으로 보니 그림이
   여전히 맞는 다듬기였다). 편당 0.2건이라 신설일 면제(`RUNTIME_CUTOFF` 선례)는
   두지 않았다. 나머지 2편은 아직 안 구웠고 그렇게 말한다(✓ 로 찍지 않는다).

   🔴 비교용 — «굽기»를 기준으로 안 자르고 **이력 전체**에서 「vo 는 바뀌었는데
   scene 은 안 바뀐 컷」을 세면 **10편 중 10편 · 35컷**이 뜬다. 손으로 확인한 것은
   전부 오탐이었다. 굽는 시각이 이 검사를 쓸 만하게 만드는 축이다.

🔴 **굽기 «전»도 본다 — `P7-pre`** (2026-09-03 신설 · 사용자 지시 「대사를 수정하면
   그림 기획안을 다시 수정·재정렬하는 시스템이 없다면 필요함」 · ADR-0208).
   위 본문의 축은 «구운 시각»이라 **그림이 0장이면 «볼 것 없음»으로 지나갔다** — 그런데
   게이트 ①-A 에서 대본이 통째로 바뀌는 자리가 정확히 그 상태다(그림 0장 + 대사 전면 교체).
   그때는 축을 한 칸 내린다: «그 컷의 그림 지시가 마지막으로 바뀐 뒤 자막이 바뀌었나».

   🔴 **이 축은 더 무르다.** 재고 예행(2026-09-03 · 편 20개 · 장면 컷 161개):
   **컷 30개(18.6%)** 가 뜨고 그중 16개가 두 편에 몰려 있다(미워 6/6 · 말안듣는 10/11 —
   둘 다 대사를 늦게 여러 번 갈아엎은 편이다). 그래서 **판정이 아니라 «일감 목록»** 이고,
   부르는 자리도 하나다 — 그림을 굽기 직전(`check-prompts.py` 가 이미 부른다).
   맞는 컷은 그냥 지나가면 된다. 하드 실패로 올리면 오탐이 굽기를 막는다.

굽기 전 상태는 **git 이력**에서 읽는다 — 새 원장 파일을 만들지 않는다.
   `storyboard.json` 은 추적되고, 그림은 추적되지 않는다(`output/**/*.png`).
   그래서 «그림 파일 시각» × «대본 커밋 시각» 두 축이면 원장 없이 답이 나온다.

사용법:
    python3 scripts/check-scene-sync.py output/drafts/{슬러그}
    python3 scripts/check-scene-sync.py output/drafts/{슬러그} --cut 5
종료 코드는 **항상 0** 이다 (경고 전용). 부르는 쪽이 막지 않는다.
"""
import argparse
import json
import os
import re
import subprocess
import sys

# ══ 유예 30분 — 실측으로 잡은 값이다 (2026-08-29 · 재고 10편) ═════════════
# 이 레포의 리듬은 «굽고 나서 세션을 닫으며 커밋»이다. 미워 편 실측: 그림을 02:08~02:16 에
# 굽고 커밋은 02:34 였다(18~26분 뒤). 그 커밋에 든 워딩 수정은 **구울 때 이미 손에 있던
# 글**이라 어긋남이 아니다. 유예를 안 두면(0초) 그 편 하나에서만 4건이 뜨고 **네 건 다
# 오탐**이었다(「소리 나게 걸었어」→「쿵쿵 걸었어」 같은 다듬기 · 그림은 그대로 맞다).
#
#   유예    어긋난 편 / 컷      기준점 없는 편
#   0초        1 / 4  ← 오탐 4        4
#   30분       2 / 2                 3      ← 채택
#   2시간      1 / 1                 2      (같은 세션 밖 수정까지 먹는다)
#
# 🔴 유예가 먹는 것(알려진 사각): 굽고 **30분 안에 커밋된** 자막 수정은 못 본다.
#    안 먹는 것: **안 커밋된 워킹 트리 수정은 유예와 무관하게 항상 보인다** — 커밋이
#    아니라서 기준점이 안 움직인다. 부부싸움 컷5 가 그 자리였고 회귀 시험이 그걸 못박는다.
GRACE_SEC = 30 * 60

# 사건이 아니라 «표기»만 바뀐 것은 세지 않는다 — 띄어쓰기·따옴표·문장부호.
#
# 🔴 따옴표를 **전부** 적는다. 첫 판은 곧은 따옴표만 지웠는데, 이 레포엔
#    「«» 벗기기」 커밋(2026-08-18)처럼 **편 전체의 따옴표 표기를 한 번에 바꾼** 이력이
#    있다. 그런 커밋 하나가 모든 컷을 «자막이 바뀌었다»로 만들면 이 검사는 그날로 버려진다.
TYPO = re.compile(
    "[\\s"
    "\"'\u201c\u201d\u2018\u2019"              # " ' “ ” ‘ ’
    "\u00ab\u00bb\u300c\u300d\u300e\u300f"    # « » 「 」 『 』
    ".,!?~\u2026\u00b7\u3001\u3002"             # . , ! ? ~ … · 、 。
    "\\-\u2014\u2013"                           # - — –
    "]+")


def _norm(s):
    return TYPO.sub("", s or "")


def cap_text(cut):
    vo = cut.get("vo")
    lst = vo if isinstance(vo, list) else ([vo] if vo else [])
    return " ".join(v if isinstance(v, str) else (v or {}).get("text", "") for v in lst)


def draw_text(cut):
    return f"{cut.get('scene') or ''}␟{cut.get('motion') or ''}"


def _git(folder, *args):
    r = subprocess.run(["git", "-C", folder, *args],
                       capture_output=True, text=True)
    return None if r.returncode else r.stdout


def revisions(folder):
    """(커밋시각, 대본) 목록 — 새것부터. 저장소 밖이면 None · 이력이 없으면 [].

    🔴 둘을 갈라야 한다. 커밋이 **한 개도 없는** 저장소에서는 `git log` 자체가 실패해서
       (「does not have any commits yet」) 저장소 밖과 구분이 안 됐다 — 첫 시험이
       「저장소 밖이다」라는 **틀린 이유**를 대고도 통과했다(§9 ③ 그 병).
    """
    if _git(folder, "rev-parse", "--git-dir") is None:
        return None                       # 진짜로 저장소 밖이다
    out = _git(folder, "log", "--follow", "--format=%H %ct", "--", "storyboard.json")
    if out is None:
        return []                         # 저장소 안인데 커밋이 없다
    revs = []
    for line in out.split("\n"):
        if not line.strip():
            continue
        sha, ct = line.split()
        blob = _git(folder, "show", f"{sha}:./storyboard.json")
        if blob is None:
            continue
        try:
            revs.append((int(ct), json.loads(blob)))
        except (ValueError, json.JSONDecodeError):
            continue
    return revs


def scene_cuts(doc):
    return {c.get("n"): c for c in (doc.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard") and c.get("scene")}



def _prebake(folder, cur):
    """굽기 전 — «그림 지시가 마지막으로 바뀐 뒤 자막이 바뀐 컷»을 일감으로 낸다.

    🔴 판정하지 않는다. 두 줄을 나란히 놓는 것까지가 이 함수의 일이다 —
       뜻 대조는 양방향으로 틀린다는 걸 이 파일 머리가 이미 실측으로 적어 뒀다.
    """
    revs = revisions(folder)
    if revs is None:
        return ["P7-pre 판정 불가 — git 이력을 못 읽었다 (이 폴더가 저장소 밖이다)"]
    if not revs:
        return ["P7-pre 판정 불가 — storyboard.json 이 아직 한 번도 커밋되지 않았다"]

    todo = []
    for n, c in sorted(cur.items()):
        now_draw, now_cap = _norm(draw_text(c)), _norm(cap_text(c))
        # 이 컷의 «그림 지시»가 지금 값과 달라지는 첫 지점을 뒤로 훑는다 = 마지막으로 손댄 커밋
        anchor = None
        for ct, doc in revs:                      # revs 는 새것 → 옛것 순이다
            was = scene_cuts(doc).get(n)
            if was is None or _norm(draw_text(was)) != now_draw:
                break
            anchor = was                          # 아직 같다 — 더 옛것으로 간다
        if anchor is None:
            continue                              # 방금 그림 지시를 손댔다 = 같이 본 것이다
        if _norm(cap_text(anchor)) == now_cap:
            continue                              # 자막도 그대로
        todo.append(
            f"P7-pre 컷{n} 자막이 바뀐 뒤로 **그림 지시를 안 건드렸다** — 굽기 전에 본다.\n"
            f"        그때 자막: {cap_text(anchor)}\n"
            f"        지금 자막: {cap_text(c)}\n"
            f"        그대로인 지시: {str(c.get('scene'))[:90]}\n"
            f"        → 새 자막의 **대상이 그림에 있나.** 없으면 `scene`·`motion` 을 고친다 "
            f"(지금은 0원 · 구운 뒤엔 컷당 크레딧이다). 맞으면 그냥 지나간다.")
    if not todo:
        return []
    todo.append(f"P7-pre 일감 {len(todo)}건 — 🔺 **판정이 아니라 목록이다.** "
                f"이 축은 무르다(오탐이 섞인다). 맞는 컷은 그냥 지나가면 된다")
    return todo


def audit(folder, only=None):
    """(경고 목록, 요약 한 줄) 을 낸다. 하드 실패는 내지 않는다."""
    folder = folder.rstrip("/")
    sb = os.path.join(folder, "storyboard.json")
    if not os.path.exists(sb):
        return [], f"P7 건너뜀 — storyboard.json 없음: {folder}"

    cur = scene_cuts(json.load(open(sb, encoding="utf-8")))
    if only is not None:
        cur = {n: c for n, c in cur.items() if n == only}

    baked = {}
    for n in cur:
        p = os.path.join(folder, "scenes", f"cut{n}.png")
        if os.path.exists(p):
            baked[n] = os.path.getmtime(p)
    if not baked:
        # 🔴 **굽기 «전»에도 볼 것이 있다** (2026-09-03 신설 · 사용자 지시 「대사를 수정하면
        #    그림 기획안을 다시 수정·재정렬하는 시스템이 없다면 필요함」).
        #    위 본문은 «구운 시각»을 축으로 삼는데, 게이트 ①-A 에서 대본이 바뀌는 자리는
        #    그림이 **아직 없다.** 그래서 그때는 축을 하나 내린다:
        #      «그 컷의 그림 지시가 마지막으로 바뀐 커밋» 이후에 자막이 바뀌었나.
        #    🔴 이건 더 무른 축이다 — 이 파일 머리가 적어 둔 실측이 그 이유다
        #    (이력 전체로 세면 10편 중 10편·35컷이 뜨고 손으로 보니 전부 오탐이었다).
        #    그래서 **판정이 아니라 «일감 목록»** 으로 낸다. 종료 코드는 그대로 0 이고,
        #    부르는 자리도 하나다 — 그림을 굽기 직전(게이트 ①-A 통과 뒤).
        # 🔴 **요약은 반드시 문자열이다** (2026-09-03 · 크래시 수정). 이 갈래만 `None` 을
        #    돌려줬고 `check-prompts.py:298` 이 그걸 `"   " + note` 로 붙여 **TypeError** 로
        #    죽었다. 다른 세 갈래는 전부 문자열이라 **구운 편에서는 안 터진다** — 즉
        #    `not baked`(=아직 그림이 없다)인 **모든 새 편**이 첫 장부터 못 굽는 상태였다.
        #    `gen-scenes.sh` → `check-prompts.py` 사슬이라 그림 파이프라인 전체가 막혔다.
        #    🔴 부르는 쪽에서 `if note:` 로 막지 않는다 — 그러면 계약이 «문자열 또는 None»
        #    으로 흐려지고 다음 갈래가 또 None 을 낸다. 계약을 지키는 쪽이 옳다.
        _pre = _prebake(folder, cur)
        return _pre, (f"P7-pre 굽기 전 검사 · 볼 컷 {len(_pre)}건" if _pre
                      else f"P7-pre 굽기 전 검사 · 어긋남 없음 (장면 컷 {len(cur)}개)")

    revs = revisions(folder)
    if revs is None:
        return [], "P7 판정 불가 — git 이력을 못 읽었다 (이 폴더가 저장소 밖이다)"
    if not revs:
        return [], "P7 판정 불가 — storyboard.json 이 아직 한 번도 커밋되지 않았다"

    warn, unknown = [], []
    for n, c in sorted(cur.items()):
        bake = baked.get(n)
        if bake is None:
            continue
        # 구울 때의 대본 = 굽기 시각(+유예) 이전의 가장 새 커밋
        older = [(ct, d) for ct, d in revs if ct <= bake + GRACE_SEC]
        if not older:
            unknown.append(n)          # 이력이 전부 굽기보다 새것 — 기준점이 없다
            continue
        was = scene_cuts(older[0][1]).get(n)
        if was is None:
            unknown.append(n)
            continue
        if _norm(draw_text(was)) != _norm(draw_text(c)):
            continue                   # 그림 지시도 손댔다 — 사람이 같이 봤다는 뜻
        if _norm(cap_text(was)) == _norm(cap_text(c)):
            continue                   # 자막도 그대로
        warn.append(
            f"P7 컷{n} 그림을 구운 뒤로 **자막만 바뀌었다** — 이 그림은 옛 대사 기준이다.\n"
            f"        구울 때 자막: {cap_text(was)}\n"
            f"        지금   자막: {cap_text(c)}\n"
            f"        그대로인 지시: {str(c.get('scene'))[:90]}\n"
            f"        → 새 자막의 **대상이 그림에 보이는지** 눈으로 본다. 안 보이면 "
            f"`scene`·`motion` 을 고치고 이 컷만 다시 굽는다 "
            f"(`scripts/gen-scenes.sh {folder} --cut {n}`). 맞으면 그냥 지나간다.")

    tail = f" · 기준점 없는 컷 {unknown}" if unknown else ""
    return warn, (f"P7 구운 컷 {len(baked)}개 검사"
                  + (f" · 자막만 바뀐 컷 {len(warn)}건" if warn else " · 어긋남 없음")
                  + tail)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    warn, summary = audit(a.folder, a.cut)
    for w in warn:
        print("   🔺 " + w)
    if summary is None:                # 굽기 전 모드 — 일감이 없으면 그렇게 말한다
        summary = ("P7-pre 굽기 전 검사 · 어긋남 없음" if not warn
                   else f"P7-pre 굽기 전 검사 · 볼 컷 {len(warn) - 1}건")
    print("   " + summary)
    sys.exit(0)


if __name__ == "__main__":
    main()
