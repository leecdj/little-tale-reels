#!/usr/bin/env python3
"""자막 자리와 컷 길이를 **음성 길이에 맞춘다** — `storyboard.json` 을 고쳐 쓴다.

🔴 왜 생겼나 (2026-08-18 · 사용자 지시):
  *"음성 읽을 때는 그 장면이 무조건 나와야 해. 계속 음성과 자막이 어긋나는 건 절대 안 돼.
    더 길어지더라도, 아니면 음성 속도를 더 빠르게 하든지."*

이건 **[ADR-0018](../docs/decisions/0018-reel-acting-derived-from-emotion.md) ③ 을 뒤집는
결정**이다. 거기서는 「음성 길이에 컷 길이를 맞추기」를 *제작이 직렬로 붙는다*는 이유로
기각했다(ADR-0006 ③ 유지). 사용자가 그 대가를 알고 반대로 정했다:

  **자막·장면이 음성과 어긋나는 것보다, 편이 길어지는 편이 낫다.**

기각 사유였던 「직렬로 붙는다」는 여전히 사실이다 — 음성을 다시 구우면 이 스크립트를
다시 돌리고 프레임도 다시 렌더해야 한다. 그래서 **순서가 고정된다**:

    대본 → 음성(gen-voice) → **fit-to-voice** → 프레임 렌더 → 합성

무엇을 쓰나:
  · `cuts[].voSec`  자막 **줄마다** 화면에 머무는 초 (새 필드). 없으면 균등 분할이 기본이다
  · `cuts[].sec`    그 합. 즉 컷 길이가 음성이 끝나는 시점이다

🔴 **클립보다 길어지는 컷이 생긴다.** Kling 클립은 5.04초인데 음성이 8초면 그 컷은 8초다.
   합성이 클립을 늘려야 하고(`compose-reel.sh` 의 setpts), 늘림비가 크면 슬로모션으로 보인다.
   그래서 여기서 **늘림비를 계산해 경고**한다 — 어디를 손볼지 사람이 알아야 한다.
   늘림비가 크면 고칠 곳은 이 스크립트가 아니라 **음성(더 빠르게)이나 자막(더 짧게)** 이다.

사용법:
  fit-to-voice.py output/drafts/{슬러그}
  fit-to-voice.py <폴더> --dry     # 고쳐 쓰지 않고 표만 본다

종료 코드: 0 = 통과 · 1 = 음성이 모자람 · 2 = 입력 오류
"""
import argparse
import json
import os
import subprocess
import sys

# 🔴 클립 파일 이름을 고르는 자리 — `_clip_path.py`(ADR-0135) 하나로 접는다
#    (2026-08-29 · 리뷰 「fold-in, now possible」). 그 파일이 병합되기 전엔 여기가
#    독립적으로 `cut{n}.mp4`/`cut{n}.raw.mp4` 두 이름만 인라인으로 찾았다.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _clip_path import clip_path  # noqa: E402

# 줄 사이 숨 — 이게 없으면 다음 자막이 말 끝에 붙어 급하게 들린다.
# 🔴 0.15 → 0.12 (2026-08-25 사용자 확정 · ADR-0054). 26줄짜리 편에서 0.78초가 나온다.
#    고른 이유가 «길이가 모자라서»가 아니다 — 아래 「숨은 먼저 내준다」가 **이미 이 파일에
#    쓰여 있던 우선순위**고, 벤치마크 8편이 우리보다 빨랐다는 실측과 방향이 같다.
# 🔴 이 값을 고치면 **세 곳이 같이** 움직인다: 여기 · gen-voice-onetake.py · ship-check.sh.
#    한쪽만 고치면 검사가 거짓말한다.
# 🔴 `compose-reel-v2.sh` 는 2026-08-28 부터 이 값을 **사본으로 안 든다** — 줄 자리를
#    `slot_seconds()` 로 물어보거나 `cuts[].voSec` 을 그대로 쓴다(ADR-0132). 사본이
#    다시 생기면 `check-constants.test.sh` 가 잡는다.
GAP = 0.12
# 🔴 **쉼은 상수가 아니라 «화자가 실제로 쉰 만큼»이다** (2026-08-24 · ADR-0057).
#    `gen-voice-onetake.py` 가 `voice/.gaps.json` 에 줄별 실측 간격을 남긴다.
#    없으면 GAP 으로 떨어진다(옛 동작). 문장 한가운데서 끊긴 줄은 실측이 0 에 가까워
#    두 조각이 이어 들리고, 어절 끝에서 끊긴 줄은 화자가 쉰 만큼 그대로 쉰다.
# 🔴 상한 0.40 → 0.18 (2026-08-26 · 사용자 「자막과 실제 음성이 동시에 넘어가지 않아」).
#    실측: 울컥편 26개 간격 중 **9개가 상한 0.40 에 붙어** 있었고, 자막 칸 합이 실제 음성보다
#    6.35초 길었다. ADR-0057 의 취지(«화자가 실제로 쉰 만큼»)는 살아 있다 — 다만 그 «실측»이
#    화자의 자연스러운 호흡이 아니라 **우리가 프롬프트로 시킨 인위적 쉼**이었다는 게 문제였다
#    (무음 경계로 줄을 잘라야 해서 「줄이 바뀔 때마다 반드시 쉬어라」를 넣는다).
#    이제 그 꼬리 무음은 gen-voice-onetake 가 조각에서 깎아내므로, 여기 상한도 «자막이
#    안 깜빡일 만큼»으로 낮춘다. 0.18 은 30fps 에서 5~6프레임 — 눈에 보이는 최소 간격이다.
GAP_MIN, GAP_MAX = 0.04, 0.18   # 너무 붙으면 자막이 깜빡이고, 너무 길면 «음성이 끊긴» 느낌이 난다
MIN_SLOT = 0.9      # 아주 짧은 말도 이만큼은 화면에 남는다 (읽을 시간)
CLIP_SEC = 5.04     # Kling 실측 (5.0 이 아니다)
# 🔴 **아래 둘은 폐지된 보정을 가리킨다** (2026-08-18 · ADR-0032 ③).
#    합성(`compose-reel.sh`)에서 setpts(느리게)와 tpad(마지막 프레임 정지)를 **없앴다** —
#    실측하니 그 보정 때문에 편의 절반 안팎이 정지 화면이었다.
#    그래서 이 상수들은 이제 «경고 문구를 만드는 용도»로만 남는다. 실제 보정은 안 일어나고,
#    컷이 클립을 넘으면 계약(`check-storyboard.py` S38)과 실물 게이트(`ship-check.sh` ③-2)가
#    **하드 실패**시킨다. 고칠 곳은 여전히 여기가 아니라 **자막(짧게)이나 클립(새로 굽기)** 이다.
#    ⚠️ 값을 1.0 으로 내리면 경고가 더 일찍 뜬다 — 그건 이 파일 주인이 정할 일이라 안 건드렸다.
STRETCH_MAX = 1.25   # (폐지) 여기까지 «느리게» 였다. 지금은 경고 계산에만 쓴다
STRETCH_WARN = 1.60  # (폐지) 이보다 길면 정지가 길다고 경고했다


def dur(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", path], capture_output=True, text=True).stdout
    return float(out.strip() or 0)


def lines_of(cut):
    vo = cut.get("vo")
    if isinstance(vo, list):
        return vo
    return [vo] if vo else []


def gaps_of(folder):
    """줄별 실측 쉼 (ADR-0057). 파일이 없으면(아직 안 구웠으면) 빈 표로 조용히
    상수 GAP 에 떨어진다 — 정상 동작이다.

    🔴 **파일이 있는데 못 읽으면 조용히 넘어가지 않는다** (2026-08-28).
       CLAUDE.md §9 가 이름 붙인 사고(①)가 바로 이 자리였다 — 쓰는 쪽이 사라져
       읽는 쪽이 예외를 먹고 상수로 떨어졌는데 아무도 몰랐다. 깨진 원장은 삼키지
       않는다: 파일이 있는데 파싱이 안 되면 stderr 에 적는다. 안 그러면 컷 길이가
       **말없이** 바뀐다."""
    p = os.path.join(folder, "voice", ".gaps.json")
    if not os.path.exists(p):
        return {}
    try:
        return json.loads(open(p, encoding="utf-8").read())
    except Exception as e:
        print(f"   🔴 {p} 를 못 읽었습니다({e}) — 이 컷들의 쉼이 전부 상수 GAP={GAP}로 "
              f"떨어집니다. 원장이 깨졌다면 고치고 다시 돌리세요", file=sys.stderr)
        return {}


def contig_of(folder):
    """이어 붙은 조각 표 (`voice/.contig.json` · gen-voice CONTIG). {줄id: 자리 초}. 없으면 빈 표.
    🔴 같은 화자의 연속 줄은 원테이크를 격자에서 연속으로 자른 조각이라 **자리 = 파일 길이 그대로**다 —
       숨(GAP)도 최소자리(MIN_SLOT)도 얹지 않는다. 얹으면 조각 사이에 무음이 끼어 원테이크의 리듬이
       깨지고, 최소자리로 늘이면 짧은 조각 뒤에 정적이 생긴다. 파일이 있는데 못 읽으면 말한다."""
    p = os.path.join(folder, "voice", ".contig.json")
    if not os.path.exists(p):
        return {}
    try:
        return {k: float(v) for k, v in json.loads(open(p, encoding="utf-8").read()).items()}
    except Exception as e:
        print(f"   🔴 {p} 를 못 읽었습니다({e}) — 이어 붙은 조각이 숨·최소자리를 얹은 옛 식으로 "
              f"떨어집니다. 원장이 깨졌다면 고치고 다시 돌리세요", file=sys.stderr)
        return {}


def slot_seconds(folder, n, i, gaps=None, contig=None):
    """컷 `n` 의 `i` 번째 줄이 화면에 머무는 초.

    🔴 **이 함수가 «줄 자리»의 유일한 원본이다** (2026-08-28 · ADR-0132).
       전에는 여기와 `compose-reel-v2.sh` 가 각각 계산했는데 식이 갈려 있었다 —
       여기는 `.gaps.json` 의 줄별 실측 쉼(0.04~0.18)과 MIN_SLOT 을 쓰고 클립이
       짧으면 숨을 줄였는데(squeeze), 합성은 상수 0.12 만 더했다. 컷 하나가 그만큼
       어긋나고, 필요한 초에 딱 맞춰 구운 클립에서는 그 차이가 **잘려 나간다**.
       계산은 한 곳에 둔다.

    음성 파일이 없으면 `None` 을 돌려준다 — 부르는 쪽이 «옆 줄 평균»으로 채운다."""
    if gaps is None:
        gaps = gaps_of(folder)
    if contig is None:
        contig = contig_of(folder)
    p = os.path.join(folder, "voice", f"v-{n}-{i}.mp3")
    if not os.path.exists(p):
        return None
    if f"{n}-{i}" in contig:
        return round(contig[f"{n}-{i}"], 3)          # 🔴 이어 붙은 조각 — 자리 = 조각 길이 그대로
    g = gaps.get(f"{n}-{i}")
    # 🔴 **실측 0 은 «안 쉬었다»가 아니라 «못 쟀다»다** (2026-09-03 · ADR-0247).
    #    바로 위 GAP 주석이 이 실패를 **이미 적어 뒀다**: 「문장 한가운데서 끊긴 줄은
    #    실측이 0 에 가까워 두 조각이 이어 들리고」. 알면서 아무것도 안 했고, 그 값이
    #    GAP_MIN(0.04)으로만 눌려 그대로 쓰였다.
    #    실측(아무렇지않은척 컷0): `.gaps.json` 0-0 = **0.0** → 자리 1.34초에 음성 1.30초,
    #    숨이 0.04초. 사용자: 「"오늘 진짜 재밌었어"와 "아이도 친구 앞에서는" 이 2개
    #    대사가 너무 겹쳐서 들려」.
    #    🔴 무음이 0 인 것은 화자가 안 쉰 게 아니라 **자를 자리를 못 찾은 것**이다
    #    (같은 조건이 경계 클릭도 만든다 — ADR-0244). 못 잰 값을 «잰 값»으로 쓰면 안 된다.
    #    👉 그럴 때는 실측을 버리고 상수 GAP 으로 돌아간다 — `g is None` 과 같은 처지다.
    if g is not None and float(g) < GAP_MIN:
        g = None
    g = GAP if g is None else min(GAP_MAX, max(GAP_MIN, float(g)))
    return round(max(MIN_SLOT, dur(p) + g), 2)


# 🔴 무대사 컷의 기본 길이 (2026-09-05 · ADR-0331). 대본이 `cuts[].sec` 을 적어 두면
#    그 값이 이기고, 안 적혀 있을 때만 이 값을 쓴다. 1.0초인 이유: 릴스는 첫 1초에
#    이탈이 갈리고, 걷어낸 커버가 쓰던 자리가 그만큼이었다(ADR-0314 §A-4).
SILENT_SEC = 1.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--dry", action="store_true", help="고쳐 쓰지 않는다")
    a = ap.parse_args()

    src = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(src):
        sys.exit(f"❌ storyboard.json 이 없습니다: {src}")
    d = json.load(open(src, encoding="utf-8"))

    missing, rows, total_before, total_after = [], [], 0.0, 0.0
    squeezed, too_short = [], []   # 클립이 자리보다 짧을 때
    _gaps = gaps_of(a.folder)
    _contig = contig_of(a.folder)
    for c in d.get("cuts", []):
        ls = lines_of(c)
        # 🔴 **자막이 없는 장면 컷의 길이를 지우지 않는다** (2026-09-05 · ADR-0331).
        #    이 함수는 컷 길이를 «음성 길이의 합»으로 다시 쓴다. 그래서 무대사 오프닝
        #    (ADR-0314 §A-4)처럼 `vo` 가 빈 컷은 합이 0 이라 `sec` 이 **0 으로 지워졌고**,
        #    길이가 0 이니 합성기가 조각을 못 만들어 완성본에서 통째로 사라졌다.
        #    실측: 「속마음 극장」 두 편의 컷0(사용자가 「대사 없이 표정만으로」 설계한 컷)이
        #    마스터에 한 프레임도 안 들어갔는데 **픽셀 게이트도 ship-check 도 초록**이었다.
        #    👉 음성이 정할 수 없는 길이는 **대본이 정한다.** 여기서는 손대지 않는다.
        if not ls and c.get("kind") != "cta" and not c.get("rcard"):
            if not float(c.get("sec") or 0):
                c["sec"] = SILENT_SEC
            c["voSec"] = []
            total_before += float(c["sec"])
            total_after += float(c["sec"])
            continue
        slots = []
        for i, _ in enumerate(ls):
            s = slot_seconds(a.folder, c["n"], i, _gaps, _contig)
            if s is None:
                missing.append(f"{c['n']}-{i}")
            slots.append(s)
        # 음성이 없는 줄은 **남은 자리를 나눠 갖는다** — 0 으로 두면 자막이 안 보인다.
        known = [s for s in slots if s is not None]
        fill = round(max(MIN_SLOT, sum(known) / max(1, len(known))), 2) if known else 2.0
        slots = [fill if s is None else s for s in slots]

        before = float(c.get("sec") or 0)
        after = round(sum(slots), 2)

        # 🔴 클립을 **실제로 잰다** (2026-08-20 실측으로 생긴 것).
        #    `CLIP_SEC` 은 «Kling 이 5.04초를 준다»는 상수인데, 같은 날 만든 규칙
        #    「방향이 뒤집히면 다시 굽지 말고 **잘라낸다**」가 그 전제를 깼다 —
        #    잘린 컷5 는 3.62초인데 여기서 3.73초를 잡아 합성이 하드 실패했다.
        #    두 규칙 다 옳은데 서로를 몰랐다(규칙 ⑰: 전제가 바뀌면 규칙을 같이 본다).
        #    👉 줄 사이 숨(GAP)은 «있으면 좋은 것»이라 먼저 내준다. 말 자체는 못 줄인다.
        # 🔴 이름이 틀려 있었다 (2026-08-28) — 굽는 쪽은 `cut{n}.raw.mp4`, 합성은
        #    `cut{n}.mp4` 다. `v-{n}.mp4` 는 재고 전용이라 쓰는 쪽이 없었지만, 읽는
        #    쪽으로는 살아 있다(2026-08-27 이전 11편이 그 이름뿐이다).
        # 🔴 `scripts/_clip_path.py`(ADR-0135)가 병합됐다 — 이 판단(어느 이름이 진짜
        #    클립인가)을 **여기서 다시 내리지 않는다.** 이제 `clip_path()` 하나로 접는다
        #    (2026-08-29 · fold-in). 세 이름(`cut{n}.mp4` → `.raw.mp4` → `v-{n}.mp4`)
        #    전부를 그 모듈이 우선순위대로 찾는다.
        clip = clip_path(a.folder, c["n"])
        avail_real = dur(clip) - float(c.get("clipFrom") or 0) if clip else None
        # 이번 판단으로 새로 정한다 — 스퀴즈가 더는 안 걸리면 옛 배율·원본이 안 남는다.
        c.pop("voSqueeze", None)
        c.pop("voRaw", None)
        if avail_real and after > avail_real:
            bare = sum(dur(os.path.join(a.folder, "voice", f"v-{c['n']}-{i}.mp3"))
                       for i in range(len(ls))
                       if os.path.exists(os.path.join(a.folder, "voice", f"v-{c['n']}-{i}.mp3")))
            if bare and bare <= avail_real:
                k = avail_real / after
                # 🔴 배율(voSqueeze) **과 함께 스퀴즈 전 원본 슬롯(voRaw)도** 적어 둔다
                #    (2026-08-29 · Important 2 스퀴즈 교착 해소 + 재검토로 드러난 2차
                #    버그를 같이 막는다). 처음엔 voSqueeze 만 적었다 — `plan-clips.py`
                #    가 재측정값에 이 배율을 곱해 «voSec 이 됐어야 할 값」을 만들고
                #    그걸 voSec 과 tol=0.05초로 비교했다. 문제: **tol 도 배율만큼 같이
                #    늘어난다** — raw 기준으로는 0.05/voSqueeze 초까지 눈감아 준다.
                #    세게 스퀴즈할수록(voSqueeze 가 작을수록) 사각이 커진다. 실측:
                #    거의 무음인 필러 줄 3개(0.1초, MIN_SLOT=0.9 로 바닥)를 1초 클립에
                #    스퀴즈하면 voSqueeze≈0.37 인데, 그중 한 줄이 0.1초 무음 → 0.85초
                #    실제 음성으로(fit-to-voice 를 건너뛰고) 재녹음돼도 raw 차 0.07초가
                #    배율을 곱한 뒤엔 0.03초로 졸아들어 tol 을 통과했다 — «신선하다»고
                #    속아 넘어간 것이다. 그래서 이제 plan-clips 는 **raw(voRaw) 대
                #    raw(재측정)를 고정 tol 로** 비교하고(스퀴즈 배율과 무관하게 항상
                #    0.05초), voSqueeze 는 그 비교를 통과한 뒤 «voSec 이 이래야 한다»를
                #    복원하는 용도로만 쓴다.
                #    ⚠️ voRaw 를 voSqueeze 옆의 «중복 필드»로 보고 지우면 이 사각이
                #    돌아온다 — 하나는 낡음 판정(원본), 하나는 voSec 복원(배율)이라
                #    역할이 다르다.
                c["voRaw"] = [round(s, 2) for s in slots]
                # 🔴 **숨만 줄인다 — 말은 한 샘플도 안 자른다** (2026-09-13). 옛 판은 자리 전체에
                #    배율 k 를 곱했다. 자리 = 말 + 숨 이라, 숨이 짧고 말이 긴 줄은 자리가 말보다
                #    **짧아졌고**(예: 말 2.0 + 숨 0.04 → ×0.95 = 1.94) 합성이 `-t` 로 그 끝을
                #    하드컷했다 — 말끝이 잘리고 그 자리에 클릭이 났다. 사용자가 「지직 · 이상한
                #    음」으로 세 번 신고한 것의 한 갈래다. 이제 줄일 수 있는 건 «자리 − 말»뿐이고,
                #    그걸 다 줄여도 안 들어가면 위 `too_short` 로 간다(말이 클립보다 긴 것).
                #    `voSqueeze` 는 이제 **숨의 배율**이다(plan-clips 는 voRaw 대 재측정만 견주고
                #    이 값은 표시용으로만 쓴다 — 그 파일 docstring 참고).
                _fixed = []
                for i in range(len(ls)):
                    _p = os.path.join(a.folder, "voice", f"v-{c['n']}-{i}.mp3")
                    # 🔴 이어 붙은 조각은 통째가 «말»이다 — 줄일 숨이 안에 있어도 못 건드린다
                    if f"{c['n']}-{i}" in _contig:
                        _fixed.append(slots[i])
                    else:
                        _fixed.append(dur(_p) if os.path.exists(_p) else slots[i])
                _room = [max(0.0, s_ - f_) for s_, f_ in zip(slots, _fixed)]
                _need = after - avail_real
                k = (1.0 - _need / sum(_room)) if sum(_room) > 0 else 1.0
                k = max(0.0, min(1.0, k))
                slots = [round(f_ + r_ * k, 2) for f_, r_ in zip(_fixed, _room)]
                after = round(sum(slots), 2)
                squeezed.append((c["n"], avail_real))
                c["voSqueeze"] = round(k, 6)
            else:
                too_short.append((c["n"], avail_real, round(bare, 2)))

        # 🔴 **`clipVoice` 컷은 클립이 길이를 정한다** (2026-10-02 · ADR-0534 갈래).
        #    대사 컷은 합성에서 **클립 자신의 소리**를 쓴다(`lipsync-align` 이 「소리가 클립
        #    자신의 것이다」로 찍는다). 그런데 이 파일엔 `clipVoice` 가 **한 글자도 없어서**
        #    우리 TTS 길이로 컷을 재고 있었다 — 그 mp3 는 화면에 안 나가는 소리다.
        #    🔴 실측(2026-10-02 · EP.26): 대본을 고쳐 음성을 다시 굽자 같은 대사 줄의
        #       TTS 가 1.20초 → **1.40초**로 흔들렸고(모델이 매번 조금 다르게 읽는다),
        #       컷이 1.4초가 되어 **1.2초짜리 클립보다 길어졌다.** 합성이 「클립이 컷보다
        #       짧습니다」로 죽었다. 자막 글자는 한 자도 안 바뀌었는데 터진 자리다.
        #    👉 클립 길이를 그대로 쓴다. 늘리지도 줄이지도 않는다.
        if c.get("clipVoice"):
            _cp = os.path.join(a.folder, "clips", f"cut{c['n']}.mp4")
            if os.path.exists(_cp):
                _cd = round(dur(_cp), 2)
                # 🔴 **깎되, 말을 자르면서 깎지는 않는다** (2026-10-02 · 사장님 「대사 부분이
                #    뒤에 씹혀서 다음 장면 대사가 나온다」). 처음엔 그냥 클립 길이로 깎았는데
                #    그 줄의 TTS 가 1.40초라 **0.2초가 잘려 다음 컷으로 넘어갔다.**
                #    조용히 깎는 것이 바로 그 사고였다 — 이제 소리를 내고 멈춘다.
                _spoken = max((dur(os.path.join(a.folder, "voice", f"v-{c['n']}-{i}.mp3"))
                               for i in range(len(slots))
                               if os.path.exists(os.path.join(a.folder, "voice",
                                                              f"v-{c['n']}-{i}.mp3"))), default=0.0)
                # 🔴 **10% 안이면 당겨서 맞춘다 — 넘으면 멈춘다** (2026-10-02).
                #    TTS 는 같은 글을 매번 조금 다르게 읽는다(실측: 같은 대사 줄이 1.27 →
                #    1.50초). 대사 클립은 길이가 고정이라 그 흔들림이 **매번 터진다.**
                #    재굴림은 운에 맡기는 것이라 결정적이지 않다 — 그래서 **잰 만큼 당긴다.**
                #    🔺 10% 는 귀로 못 가르는 폭이다(실측 4.7% 로 맞췄다). 그보다 크면
                #       당겨서 될 일이 아니라 **대본이 그 칸에 안 맞는 것**이므로 멈춘다.
                #    🔴 묵음을 떼는 길은 없다 — 이 mp3 는 파이프라인이 이미 깎아서 통째로 말이다
                #       (실측: -55dB 문턱에서도 묵음 0구간).
                if _cd > 0 and _spoken > _cd + 0.02:
                    _k = _spoken / _cd
                    if _k > 1.10:
                        sys.exit(
                            f"❌ 컷{c['n']}: 대사 음성 {_spoken:.2f}초가 클립 {_cd:.2f}초보다 "
                            f"{(_k - 1) * 100:.0f}% 깁니다 — 당겨서 될 폭이 아닙니다.\n"
                            f"   자막을 줄이거나 대사 클립을 다시 구우세요(크레딧).")
                    for i in range(len(slots)):
                        _m = os.path.join(a.folder, "voice", f"v-{c['n']}-{i}.mp3")
                        if not os.path.exists(_m):
                            continue
                        _tmp = _m + ".fit.mp3"
                        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", _m,
                                        "-filter:a", f"atempo={_k:.4f}", _tmp], check=True)
                        os.replace(_tmp, _m)
                    print(f"   · 컷{c['n']}: 대사 음성을 {_k:.3f}배 당겨 클립에 맞췄습니다 "
                          f"({_spoken:.2f}초 → {_cd:.2f}초)")
                if _cd > 0 and abs(_cd - after) > 0.01:
                    print(f"   · 컷{c['n']}: 소리가 클립 것이라 길이를 클립에 맞춥니다 "
                          f"({after}초 → {_cd}초)")
                    after = _cd
                    # 🔴 **조각이 이미 클립을 꽉 채우면 그 자리를 그대로 쓴다** (2026-10-06 · ADR-0662).
                    #    `gen-say-clips` 가 돌아온 소리를 줄 수만큼 잘라 `voSec` 에 적어 둔다 —
                    #    자막 경계가 **실제 말 구간**이다. 여기서 등분으로 덮으면 둘째 줄 자막이
                    #    말 한가운데로 간다. 합이 클립과 같을 때만 믿는다(옛 편은 그대로 등분).
                    _vs = [float(x) for x in (c.get("voSec") or [])]
                    if len(_vs) == len(slots) and abs(sum(_vs) - _cd) <= 0.05:
                        slots = [round(x, 3) for x in _vs]
                    else:
                        slots = [round(_cd / max(1, len(slots)), 2)] * len(slots)

        # 🔴 **클립보다 긴 컷은 여기서 멈춘다 — 프레임 8분을 태우기 전에** (2026-10-02 · ADR-0612).
        #    사장님 「너무 뒤에 체크하는 게이트가 많다 … 시간만 오래 걸린다」. 실측: 오늘
        #    「클립이 컷보다 짧습니다」가 **합성에서** 두 번 터졌고, 그때마다 음성(2분) +
        #    프레임(8분) + 합성(3분)을 다 태운 뒤였다. 그 판정에 필요한 둘(컷 길이·클립 길이)은
        #    **바로 이 줄에서 이미 손에 있다.**
        #    🔺 글자 수로 미리 맞히는 길은 안 된다 — 글자당 초가 줄마다 0.165~0.277 로 갈린다
        #       (실측). 그래서 «굽고 나서, 그리는 건 전에» 가 제일 앞 자리다.
        _cp2 = clip_path(a.folder, c["n"])
        if _cp2 and os.path.exists(_cp2):
            _cd2 = dur(_cp2)
            if _cd2 > 0 and after > _cd2 + 0.05:
                _r2 = (after - _cd2)
                sys.exit(
                    f"❌ 컷{c['n']}: 자막·음성이 {after:.2f}초인데 클립이 {_cd2:.2f}초입니다 "
                    f"({_r2:+.2f}초).\n"
                    f"   자막을 {_r2 / max(0.12, after / max(1, sum(len(str(x)) for x in (c.get('vo') or [])))):.0f}자쯤 "
                    f"줄이세요. 지금 줄: " + " / ".join(str(x) for x in (c.get("vo") or [])))

        total_before += before
        total_after += after
        c["voSec"] = slots
        c["sec"] = after
        # 🔴 늘리기 전에 **클립을 통째로 쓴다.** `clipFrom` 은 컷이 클립보다 짧을 때
        # 「어느 구간을 쓸까」를 고르는 연출인데, 이제 컷이 클립보다 길다 — 앞을 버릴 이유가
        # 없어졌다. 컷0 이 ×1.76 에서 ×1.24 로 내려간다(실측).
        cf = float(c.get("clipFrom") or 0)
        if cf and after > CLIP_SEC - cf:
            c["clipFrom"] = 0
            cf = 0
        avail = CLIP_SEC - cf
        stretch = after / avail if avail > 0 else 99
        # 1.25배까지만 느리게, 나머지는 마지막 프레임 정지
        hold = round(max(0.0, after - avail * min(stretch, STRETCH_MAX)), 2)
        rows.append((c["n"], before, after, len(ls), stretch, hold))

    for n, before, after, nl, st, hold in rows:
        mark = "🔴" if after > CLIP_SEC * STRETCH_WARN else ("🔺" if st > 1.02 else "✓")
        how = (f"느리게 ×{min(st, STRETCH_MAX):.2f}" + (f" + 정지 {hold:.1f}초" if hold > 0.05 else "")
               if st > 1.02 else "그대로")
        print(f"  컷{n}  {before:4.1f}초 → {after:5.2f}초 ({nl}줄)  {how} {mark}")
    print(f"  ──────  본문 {total_before:.1f}초 → {total_after:.1f}초 "
          f"({total_after - total_before:+.1f}초)")

    worst = max((h for *_, h in rows), default=0)
    if worst > CLIP_SEC * (STRETCH_WARN - 1):
        print(f"   🔴 정지 구간이 최대 {worst:.1f}초입니다 — 그동안 화면이 멈춰 있습니다.")
        print(f"      고칠 곳은 여기가 아니라 **음성(더 빠르게)이나 자막(더 짧게)** 입니다.")
    for n, av in squeezed:
        print(f"   🔺 컷{n}: 클립이 {av:.2f}초뿐이라 줄 사이 숨을 줄여 자리를 맞췄습니다 "
              f"(말은 그대로 다 나갑니다)")
    for n, av, bare in too_short:
        print(f"   🔴 컷{n}: 클립 {av:.2f}초 < 말 {bare:.2f}초 — 숨을 다 빼도 안 들어갑니다.")
        print(f"      자막을 줄이거나 클립을 새로 구우세요 (잘라내기로는 못 풉니다)")
    if missing:
        print(f"   🔺 음성이 없는 줄 {len(missing)}개: {', '.join(missing)} "
              f"— 그 줄은 옆 줄 평균만큼 자리를 줍니다(자막은 그대로 나갑니다)")

    if a.dry:
        print("   · --dry 라서 고쳐 쓰지 않았습니다")
        return 0
    json.dump(d, open(src, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ {src} 갱신 — 🔴 프레임을 **다시 렌더**하고 합성하세요")
    return 0


if __name__ == "__main__":
    sys.exit(main())
