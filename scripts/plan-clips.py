#!/usr/bin/env python3
"""컷마다 **몇 초짜리 클립을 굽나**를 정한다 — `clips/.clip-plan.json`.

🔴 왜 생겼나 (2026-08-28 실측 · ADR-0132):
   음성판 10편 90컷에서 **구운 초의 53.4%를 버리고 있었다**(451.8초 중 241.4초).
   원인은 하나다 — `gen-clips.sh` 가 컷마다 `--duration 5` 를 하드코딩했다.
   Kling 은 5초 고정이 아니다: **3~15초 정수 · 초당 1.75크레딧(견적) 선형**이다.
   컷 중앙값이 2.26초인데 5.04초를 굽고 있었으니 절반이 버려질 수밖에 없었다.

🔴 **크레딧이 나가는 지점을 계획 뒤로 옮기는 것**이 이 파일의 존재 이유다.
   순서: 대본 → 음성 → fit-to-voice → **plan-clips** → 그림 → 관문 → gen-clips.
   필요초를 모르면 몇 초를 구울지 정할 수 없으므로 음성이 그림보다 앞이다.

두 모드:
  · 기본(실측)  — `cuts[].sec`(fit-to-voice 가 음성으로 다시 쓴 값)에서 정한다. **굽는 값이다.**
  · `--predict` — 음성 전, 자막 글자수에서 예측한다. **게이트 ① 승인표용이고 굽지 않는다.**

사용법:
  plan-clips.py <편 폴더>              # clips/.clip-plan.json 을 쓴다
  plan-clips.py <편 폴더> --predict     # 음성 전 예측표 (파일 안 씀)
  plan-clips.py <편 폴더> --check       # 계획이 신선한지만 본다
  plan-clips.py <편 폴더> --json        # 표 대신 계획 JSON 을 stdout 으로

종료 코드: 0 통과 · 1 계획 불가 · 2 입력 오류 · 3 계획이 낡음(--check)
"""
import argparse
import hashlib
import importlib.util
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))


def _load(name, mod):
    spec = importlib.util.spec_from_file_location(mod, os.path.join(ROOT, name))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# 🔴 상수를 **다시 적지 않는다.** GAP·MIN_SLOT 은 fit-to-voice 가 원본이고,
#    회귀표는 speech-rate 가 원본이다 (CLAUDE.md §5 · LESSONS 「딸린 상수」).
_ftv = _load("fit-to-voice.py", "_fit_to_voice")
_sr = _load("speech-rate.py", "_speech_rate")
# 🔴 연기맵(보이스·속도 배수)의 권위도 한 곳이다 — 언어 선택까지 여기가 안다 (T11).
_ad = _load("acting-direction.py", "_acting_direction")
# 🔴 **컷 상한도 다시 적지 않는다** (2026-08-29 · 리뷰 「smaller ones」). check-storyboard.py
#    S40 이 이미 `CUT_MAX_SEC_VOICED = 6.0` 을 갖고 있다 — 여기서 `STAGE_MAX = 6.0` 을
#    따로 적으면 같은 수가 두 곳에 있는 자리다(canon: dev-same-number-in-two-places-drifts).
#    ⚠️ S40 은 자막만 나가는 편(caption-only)엔 `CUT_MAX_SEC = 4.5` 를 쓰는데, 이 컷 상한은
#       그 구분을 안 한다(항상 6.0) — 음성판(이 파이프라인이 다루는 유일한 대상: 클립을
#       사는 건 늘 「음성이 있다」는 뜻이다) 기준으로는 값이 같으므로 지금 당장은 안전하지만,
#       구분을 일부러 안 지켰다는 걸 여기 남겨 둔다(다음에 손대는 사람이 또 놀라지 않게).
_cs = _load("check-storyboard.py", "_check_storyboard")

# 🔴 실측 (2026-08-28 · higgsfield generate cost kling3_0):
#    duration 1·2 거부 · 3~15 정수 · 20 거부 · 견적 1.75cr/초 선형.
#    실청구는 견적의 0.857배다 (COST.md: duration 5 견적 8.75 → 실청구 7.5).
CLIP_MIN, CLIP_MAX = 3, 15

# 🔴 **클립은 «적게, 대신 길게»다** (2026-09-15 사용자 지시 「영상 자체를 대사별로 잘게
#    쪼개지 말고 클립을 적게 대신 길게 해서 클립 수를 4개 초과하지 말자 · 상황에 알맞게
#    클립을 공유하는 거야 대사끼리」).
#    여태 계획은 **장면 컷 하나에 클립 하나**였다. 컷이 필요한 건 1.2~2.6초인데 Kling
#    하한이 3초라 컷마다 1.5초 안팎을 버렸고(실측 5편 평균 낭비 6.3초), 무엇보다
#    **움직임이 컷마다 끊겼다** — 같은 식탁에 앉아 있는 두 컷이 서로 다른 테이크였다.
#    👉 이제 여러 컷이 `cuts[].clip` 에 **같은 이름**을 적어 한 클립을 나눠 쓴다.
#    한 번 사서 컷 자리마다 잘라 쓴다 — 움직임이 컷을 넘어 이어지고 낭비가 준다.
# 🔴 **묶음을 선언한 편만 새 길을 탄다.** 안 적은 편은 «컷 하나 = 묶음 하나»라 계획이
#    전과 글자 그대로 같다(`groups` 키도 안 생긴다). 재고를 다시 굽게 만들지 않는다.
# 🔴 **4 → 5** (2026-09-17 사용자 「클립 개수를 줄여서 그런지 이상해. 클립 활용할 건
#    활용하고 **상황에 알맞게** 새롭게 구워야 할 것 같은데」 · 「블록 뺏기는 화면이 안 나와」).
#    원래 지시(2026-09-15)는 「4개 초과하지 말자 · **상황에 알맞게** 클립을 공유하는 거야
#    대사끼리」였다 — 상한은 «한 상황을 대사마다 쪼개지 마라»는 뜻이었지 «다른 상황 둘을
#    한 테이크에 넣어라»가 아니었다. 실측(몰라만해): 컷4 급식 미역국과 컷5 교실 바닥
#    블록 뺏기가 한 묶음(5초)에 들어가 **컷5 대부분이 미역국 화면**으로 나갔다 —
#    「친구가 블록을 뺏어서 속상했어」가 나가는 동안 뺏는 장면이 없었다.
#    5 여도 상한의 뜻은 그대로다: 같은 상황이면 묶고, 상황이 갈리면 나눈다.
MAX_CLIP_GROUPS = 5


def clip_chain(c):
    """그 묶음이 **앞 묶음에서 이어지나**. 묶음의 «첫 컷»에 적는다. 안 적었으면 None.

    🔴 왜 이 한 비트가 따로 필요한가 (2026-09-16 사용자 질문):
       「첫 영상은 end image 만 있더라도 2·3·4번째 클립은 그전 영상의 end 이미지를
        start 로 가져와야 이어진다. 근데 동일한 배경이 아니면 start image 가 필요 없고.
        이걸 어떻게 구조적으로 사전에 설계해서 잡아두지」
       묶음 «경계»가 생기는 이유가 둘이라 경계만으로는 못 가른다:
         ⓐ **세팅이 바뀌었다** (장소·시간·시선) → 이어 붙이면 안 된다. 앞 묶음 끝 프레임을
            start 로 주면 Kling 이 놀이터를 교실로 **녹인다** — 돈을 쓰고 못 쓰는 클립이 나온다
         ⓑ **같은 세팅인데 길어서 쪼갰다** → 이어 붙여야 한다. 안 이으면 같은 방인데
            컷이 튄다
       겉이 같아서 기계가 못 가른다. 그래서 **감독이 적고, 계획이 없으면 멈춘다** —
       크레딧을 걸기 전에 답하게 만드는 자리다.
    """
    v = c.get("clipChain")
    return None if v is None else bool(v)


def clip_group(c):
    """그 컷이 속한 클립 묶음 이름. 안 적었으면 None (= 혼자 쓴다)."""
    g = c.get("clip")
    g = str(g).strip() if g is not None else ""
    return g or None
CREDITS_PER_SEC_EST = 1.75
CREDITS_PER_SEC_ACTUAL = 1.5

# 🔴 **견적은 «클립»만이 아니다** (2026-09-02 · ADR-0203 · 사용자 지시
#    「항상 이미지견적과 클립견적을 같이줘야 하고」).
#    왜 생겼나: 이 표가 «편 하나에 얼마 드나»를 사람이 읽는 **유일한 자리**인데
#    크레딧만 찍고 있었다. 그림값이 빠진 견적을 게이트 ①에 올렸고, 사용자가
#    「이미지 견적이 왜 없냐」로 잡았다. 값이 두 군데 있으면 한 군데는 잊힌다.
# 단가 출처는 `docs/COST.md` §실측 단가 한 곳이다 — 여기서 지어내지 않는다.
IMG_USD = 0.067          # Gemini 3.1 Flash Image · 🔴 **미확인**(블로그) — 첫 청구서로 확정
CREDIT_USD = 0.0392      # $X/월 ÷ 1,200크레딧 (Higgsfield Plus 연간)
REROLL_X = 1.8           # 재생성 배수 — 재고 4편 실측 중앙값 (SKILL 삽질방지 ③)
# 🔴 **연출 상한** — 기술 상한(Kling 15초)과 다른 것이다 (사용자 확정 2026-08-28).
#    실측 p95 가 3.80초라 평소엔 안 걸리고, 착지·반전에 한 호흡을 준다.
#    넘기려면 `meta.overLength` 에 이유를 적는다 (S47·S66 과 같은 장치).
STAGE_MAX = _cs.CUT_MAX_SEC_VOICED
# 🔴 **이름이 `.plan.json` 이 아니다** — 겹친다 (2026-08-28 · 리뷰 F-소음).
#    `render-motion-card.sh:81` 이 이미 `motion/.plan.json` 을 쓴다. 디스크 경로는
#    갈려서(`clips/` vs `motion/`) 실제로 부딪히진 않지만, `check-harness.py` 의
#    CONTRACTS 검사는 스크립트 소스에서 **베이스네임만** grep 한다(그 파일의
#    `scenes/prompt.txt` 항목 주석이 이미 그렇게 적어 뒀다) — 그러면 두 무관한
#    산출물이 같은 이름으로 잡혀 계약이 어느 쪽을 말하는지 구분을 못 한다.
#    그래서 여기만 `.clip-plan.json` 으로 바꾼다. `render-motion-card.sh` 는 먼저
#    있던 쪽이라 그대로 둔다(CLAUDE.md §5 「먼저 심은 쪽을 살린다」). CONTRACTS
#    표 등록은 Task 8 몫 — 여기서 같이 손대지 않는다.
#    ⚠️ 「어차피 폴더가 다른데 왜 이름까지 바꾸나」 — 이 주석이 그 질문에 대한
#       답이다. 지우고 `.plan.json` 으로 되돌리면 이 문단이 막던 문제가 돌아온다.
PLAN = "clips/.clip-plan.json"


def ladder(need):
    """필요초 → 굽을 정수초. 바닥 3(Kling 제약) · 천장 15(Kling 제약).

    🔴 `round(need, 6)` 가 부동소수 오차를 이미 지운다 — 뒤의 `- 1e-9` 는 그 위에
       얹은 여분일 뿐, 추가로 막아 주는 경계 사례가 없다(2026-08-28 리뷰 확인 ·
       provable no-op). 그래도 최초 구현의 동작을 그대로 재현하려고 지우지 않았다 —
       지워도 이 함수의 반환값은 한 값도 안 바뀐다."""
    d = max(CLIP_MIN, math.ceil(round(float(need), 6) - 1e-9))
    if d > CLIP_MAX:
        raise ValueError(f"{need}초는 Kling 상한 {CLIP_MAX}초를 넘는다 — 컷을 쪼개라")
    return d


def offsets(slots):
    """줄 길이 목록 → 클립 안에서 각 줄이 시작하는 **누적** 오프셋.

    🔴 이게 «같은 장면 반복»을 없애는 자리다. 전에는 줄마다 `클립길이 − 그 줄 길이` 로
       **꼬리를 되감았다** — 3줄짜리 컷이면 같은 꼬리를 세 번 틀었다(실측 42/90 컷)."""
    out, acc = [], 0.0
    for s in slots:
        out.append(round(acc, 3))
        acc += float(s)
    return out


def scene_cuts(sb):
    """클립을 굽는 컷만. 연구 컷(rcard)은 카드가 화면을 덮으므로 클립이 없다
    (ADR-0043 · compose-reel-v2.sh:9). 착지·CTA 도 컷이 아니다.

    🔴 **`cuts[].still` 도 뺀다** (2026-09-02). 그 컷은 켄번즈(`stills-to-clips.sh`)로
    같은 `clips/cut{n}.mp4` 자리를 채우므로 **크레딧을 안 산다**. 그런데 여기가 안 걸러서
    두 가지가 조용히 틀리고 있었다:
      · **견적이 부풀었다** — 정지로 편성한 컷까지 세서 35크레딧이라고 찍었다(실제 21).
        사람이 «클립에 얼마 드나»를 읽는 유일한 자리가 이 표다.
      · **`gen-clips.sh` 가 이 계획을 그대로 돈다** — `--cut` 을 하나씩 안 주면
        정지로 정한 컷까지 굽는다. 편성이 파일에 적혀 있는데 기계가 안 본 것이다.
    `check-clip-motion.py` 는 2026-09-01 에 이미 `still` 을 존중하게 고쳤는데(K77)
    **계획 쪽은 안 고쳐져 있었다** — 한쪽만 아는 필드가 제일 위험하다(CLAUDE.md §9).
    """
    # 🔴 **인용 컷(`quote`)도 뺀다** (2026-09-04 · ADR-0265). 그 컷의 화면은 남의 실제
    #    영상이라 우리가 굽지 않는다 — `clips/cut{n}.mp4` 를 `fetch-quote-clip.sh` 가 채운다.
    #    안 빼면 인용 길이가 Kling 상한(15초)에 걸려 **편 전체가 계획 단계에서 멈춘다**
    #    (실측: 컷5 18.2초에서 「컷을 쪼개라」로 죽었다 — 쪼갤 수 없는 컷이다).
    return [c for c in (sb.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard")
            and not c.get("still") and not c.get("quote")]


def image_plan(sb):
    """굽는 **그림** 장수 — 클립과 따로 세야 한다.

    🔴 **컷당 1장이 기본이다** (2026-09-02 · ADR-0199). 전에는 컷마다 시작·끝 두 장을
    굽고 Kling 에 짝으로 줬는데, 재고 30컷 중 17컷에서 두 장이 사실상 같은 그림이었다.
    시작 그림은 `cuts[].startImg` 를 켠 컷에만 나온다 (`gen-scenes.sh` §16).

    🔴 **`still` 컷도 그림은 센다.** 켄번즈는 «그림을 미는 것»이라 그림이 없으면 못 민다 —
    클립 크레딧만 0 이지 그림값은 그대로다. `scene_cuts()` 가 still 을 빼는 것과
    **여기가 다른 이유**가 이것이다(그쪽은 크레딧, 여기는 장수).
    연구 컷(rcard)은 카드가 화면을 덮으므로 그림이 없다.
    """
    # 🔴 인용 컷은 그림도 없다 — 남의 영상이 화면을 덮는다 (ADR-0265).
    cuts = [c for c in (sb.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard") and not c.get("quote")]
    start = [c for c in cuts if c.get("startImg")]
    need = len(cuts) + len(start)
    # 🔴 **CTA 는 보통 0원이다 — 은행에서 꺼내 쓰니까**(`use-cta.sh` · ADR-0009).
    #    그런데 은행은 **변형 × 화풍**으로 갈려 있어서(R4-paint · R2-flat …) 조합이
    #    없으면 «이번 한 번만» 굽게 된다. 그 한 장이 견적에 안 보이면 새 화풍을 고를 때
    #    비용이 **숨는다** — 2026-09-02 에 편1 이 clay 로 뽑혔고 clay 는 은행에 한 장도
    #    없었다(미개시 화풍). 사람이 눈으로 알아채서 paint 로 돌렸을 뿐이다.
    cta = sb.get("cta") or {}
    variant, cast = str(cta.get("variant") or ""), str((sb.get("meta") or {}).get("cast") or "")
    cta_need = 0
    if variant:
        # 🔴 ROOT 는 `scripts/` 경로 문자열이다 (모듈 상단) — 레포 루트로 한 칸 올린다
        bank = os.path.join(os.path.dirname(ROOT), "brand", "assets", "cta")
        hit = os.path.isfile(os.path.join(bank, f"{variant}-{cast}.png"))
        if not hit and cast == "2d":          # 접미사 없는 옛 이름 (use-cta.sh 와 같은 규약)
            hit = os.path.isfile(os.path.join(bank, f"{variant}.png"))
        cta_need = 0 if hit else 1
    # 🔴 **화풍 정본(앵커)이 있나** — 재생성 배수를 흔드는 조용한 빈칸이다 (ADR-0120 2중 앵커).
    #    앵커 없이 태운 실패는 «모델 실패»가 아니라 **시스템 실패**다(SKILL 삽질방지 ②).
    #    `gen-scenes.sh` 는 굽는 자리에서 경고를 찍지만 그때는 이미 돈이 나가는 순간이고,
    #    견적 단계에서는 아무도 말해 주지 않았다 — CTA 은행 빈칸과 같은 자리다
    #    (2026-09-02 피어 세션 agitated-khorana 가 짚었다).
    anchor_missing = bool(cast) and not os.path.isfile(
        os.path.join(os.path.dirname(ROOT), "brand", "assets", "style-anchors", f"{cast}.png"))
    total = need + cta_need
    return {"cuts": len(cuts), "startImg": [c.get("n") for c in start], "need": total,
            "cast": cast, "anchorMissing": anchor_missing,
            "scenes": need, "cta": cta_need, "ctaKey": f"{variant}-{cast}" if variant else "",
            "reroll": math.ceil(total * REROLL_X),
            "usd": round(math.ceil(total * REROLL_X) * IMG_USD, 2),
            "usdBare": round(total * IMG_USD, 2)}


def lines_of(cut):
    vo = cut.get("vo")
    if isinstance(vo, list):
        return vo
    return [vo] if vo else []


def _speaker(cut, meta):
    return cut.get("speaker") or (meta or {}).get("speaker") or "child"


def _voice_and_speed(speaker, rate=1.0, meta=None):
    """**그 대본 언어의** 연기맵에서 보이스와 **실효속도**를 푼다.
    실효속도 = 기준 speed × 역할 배수 × `cuts[].rate` — `speech-rate.py` 가 회귀표의
    키로 쓰는 것과 같은 식이다(그 파일 48행 «키는 «실효속도»다» 참고).

    🔴 `rate` 를 빼먹으면 예측이 어긋난다 (2026-08-28 · 리뷰 소음 항목). 실제 편
       하나가 `cuts[].rate: 1.1` 을 쓴다 — 그 컷만 10% 빠르게 읽으라는 연출이고,
       speech-rate.py 의 표는 그 배수까지 곱한 값을 키로 삼는다.
    🔴 **맵을 언어로 고른다** (2026-08-31 · 계획 T11). 전에는 `acting-map.json` 을
       이름으로 박고 기준 속도 1.25 를 여기 또 적었다 — 영문 편이면 **없는 배우
       (Zephyr)와 한국어 배수**로 클립 예산을 세우게 된다. 기준 속도의 권위도
       맵(`base.speed`)으로 옮겼다: 안 잰 언어는 `acting-direction` 이 큰 소리로 죽는다."""
    vmap = _ad.load_map_for({"meta": meta or {}})
    voice = _ad.voice_label(vmap, speaker)      # Typecast 면 «tc:배우» (ADR-0380)
    # 🔴 pace 화자(ADR-0376)는 키가 1.0 이다 — 지시가 속도를 만들고 atempo 는 미세 보정뿐.
    #    옛 경로(base.speed × speeds)는 pace 가 없는 화자·언어만 탄다. 두 식은 한 곳
    #    (`acting-direction.nominal_speed`)에 있다 — 여기와 gen-voice 가 갈리면 예측이 어긋난다.
    if _ad.engine_of(vmap, speaker)[0] == "typecast" or _ad.pace_of(vmap, speaker):
        return voice, _ad.nominal_speed(vmap, speaker, rate)
    _env = os.environ.get("SPEED")
    base_speed = (float(_env) if _env else _ad.base_speed(vmap)) * float(rate or 1.0)
    speeds = _ad.role_speeds(vmap)
    mult = float(speeds.get(speaker, speeds.get("_default", 1.0)))
    return voice, round(base_speed * mult, 4)


class PlanError(Exception):
    """계획을 못 세워 build() 가 하드 실패해야 하는 자리들의 공통 타입 —
    돈이 나가기 전에 죽는다 (StaleVoiceError · MissingVoiceError 가 상속한다)."""


class StaleVoiceError(PlanError):
    """voSec 이 지금 음성과 안 맞는다 — 음성을 다시 굽고 fit-to-voice 를 건너뛴 자리다
    (2026-08-28 · 리뷰 F2). 돈이 나가는 자리라 build() 가 이걸 하드 실패로 바꾼다."""


class MissingVoiceError(PlanError):
    """voSec 은 있는데 음성이 통째로 없다 (2026-08-29 · Critical 1 · 리뷰 재검토).

    🔴 **`git worktree add` 는 `voice/*.mp3` 를 안 가져온다**(gitignore) — 그런데
       `storyboard.json` 의 `voSec` 은 커밋돼 있다. 그래서 **모든 새 워크트리의 모든
       기존 편**이 이 상태로 시작한다: voSec 있음 + 음성 0개. 예전엔 이 경우
       `slots_measured()` 의 교차검증이 `m is None` 이라 그냥 통과했고(비교 자체가
       스킵됐다), `--check` 가 «신선합니다»를 찍었고, `gen-clips.sh` 가 진짜 크레딧을
       썼다 — «측정」이 아니라 대본에 적힌 옛 숫자를 그대로 베낀 것이었는데도.
       그래서 **줄이 전부** 없으면 degrade 하지 않고 여기서 죽는다."""


def slots_measured(folder, cut, gaps):
    """음성 실측에서 줄 자리를 낸다 — `fit-to-voice.py` 가 이미 `voSec` 에 써 뒀다.

    🔴 **voSec 을 무조건 믿지 않는다** (2026-08-28 · 리뷰 F2). mp3 가 있는 줄은
       **항상 재실측**해서 voSec 과 대조한다. 안 그러면: 계획 → 음성 재녹음 →
       `--check` 가 낡음(3)을 정확히 잡아도 → 사람이 `fit-to-voice.py` 를 건너뛰고
       `plan-clips.py` 만 다시 돌리면 → 옛 voSec 이 그대로 살아남은 채 **새
       voiceHash 가 찍혀** --check 가 «신선하다»고 거짓말한다. 구운 길이는 영영
       옛 음성 것으로 남는다. 그래서 0.05초 넘게 갈리면 여기서 예외를 던져
       build() 가 하드 실패시킨다 — 이 값은 조용히 넘어가면 안 된다.

    🔴 **음성이 아예 없는 줄도 조용히 넘어가면 안 된다** (2026-08-29 · Critical 1).
       예전엔 `m is None` 인 줄은 교차검증 루프가 그냥 지나쳤다(`if m is not None and
       ...`) — mp3 가 하나도 없어도 대조가 통째로 스킵되고 `has_voSec` 이 그대로
       «measured·미degrade」로 반환됐다. 이제: **일부**만 없으면 degrade(다른 경로와
       같은 취급) · **전부** 없으면 `MissingVoiceError` 로 하드 실패한다(있던 걸
       degrade 로 두면 대본의 옛 voSec 을 «측정값」으로 속여 파는 셈이라 더 나쁘다).

    🔴 **스퀴즈된 voSec 도 «낡음」이 아니다** (2026-08-29 · Important 2 · 스퀴즈 교착).
       `fit-to-voice.py` 는 클립이 필요초보다 짧으면 줄 사이 숨을 균일하게 줄여
       (`k = avail_real / after`) `voSec` 에 그 축소값을 쓰고, 배율을 `cuts[].voSqueeze`
       에 같이 남긴다. 여기서 재는 `slot_seconds()` 는 그 축소를 모르는 **원본**
       값이라, 배율을 안 곱하고 비교하면 스퀴즈된 편은 매번 «음성을 다시 구웠다»는
       오진을 받고 — 클립이 그대로인 한 `fit-to-voice` 를 몇 번을 다시 돌려도 값이
       똑같아서 **영영 계획을 못 세운다**(클립을 지워야만 풀리는 문서 없는 탈출구뿐이었다).

    🔴 **배율을 비교값에 곱하면 tol 도 같이 늘어난다** (2026-08-29 · 재검토 · 2차 버그).
       처음 고친 방식은 «재측정값 × voSqueeze» 를 voSec 과 tol=0.05초로 비교했다 —
       그런데 이러면 raw 기준 민감도가 **0.05 ÷ voSqueeze** 로 벌어진다. 세게
       스퀴즈할수록(voSqueeze 가 작을수록) 사각이 커진다: 무음에 가까운 필러 줄
       3개(0.1초, MIN_SLOT=0.9 로 바닥)를 1초 클립에 스퀴즈하면 voSqueeze≈0.37 인데,
       그중 한 줄이 0.1초 무음 → 0.85초 실제 음성으로(fit-to-voice 를 건너뛰고)
       재녹음돼도 raw 차 0.07초가 배율을 곱한 뒤엔 0.03초로 졸아들어 tol 을
       통과했다 — «신선하다»고 속아 넘어간 것이다. 그래서 이제 `fit-to-voice.py` 가
       스퀴즈 **전** 원본 슬롯을 `cuts[].voRaw` 에 같이 남기고(그 파일의 정의부 주석
       참고), 여기서는 **raw(voRaw) 대 raw(재측정)를 고정 tol 로** 비교한다 —
       voSqueeze 는 그 비교를 통과한 뒤 «voSec 이 이래야 한다»를 복원하는 용도로만
       쓴다. 배율을 곱해 기대값을 다시 만드는 자리는 이제 `voRaw` 가 없는(옛 데이터·
       스퀴즈가 안 걸린) 경우의 대체 경로뿐이다.

    `gaps` 는 `fit-to-voice.gaps_of(folder)` 를 **build() 가 컷 루프 밖에서 한 번만
    읽어** 넘겨준다 — 안 그러면 컷마다·줄마다 `.gaps.json` 을 다시 읽는다."""
    ls = lines_of(cut)
    # 🔴 **자막이 «일부러» 없는 컷은 «음성이 빠진» 컷이 아니다** (2026-09-23 신설).
    #    아래 `n_lines = max(1, len(ls))` 가 0줄 컷을 **1줄로 세어** 없는 mp3 를 찾고,
    #    그래서 계획이 `degraded` 로 찍혀 `gen-clips` 가 굽기를 거부했다 — 무음은
    #    설계된 상태지 사고가 아니다(엄마 편 셋: 시간 점프 뒤 되돌아오는 컷 · 불 꺼지고
    #    달빛만 남는 마지막 컷). 이런 컷의 길이는 말이 아니라 **대본의 `sec`** 이 정한다.
    #    🔴 줄이 **있는데** mp3 가 없는 컷은 그대로 degraded 다 — 그건 진짜로 빠진 것이다.
    #       짝 시험이 양쪽을 다 못 박는다.
    if not ls:
        _sec = float(cut.get("sec") or 0)
        if _sec > 0:
            return [round(_sec, 2)], False
    n_lines = max(1, len(ls))
    vs = cut.get("voSec")
    has_voSec = isinstance(vs, list) and len(vs) == n_lines and all(
        isinstance(x, (int, float)) for x in vs)
    measured = [_ftv.slot_seconds(folder, cut["n"], i, gaps) for i in range(n_lines)]

    if has_voSec:
        missing = [i for i, m in enumerate(measured) if m is None]
        if missing and len(missing) == n_lines:
            raise MissingVoiceError(
                f"컷{cut['n']}: voSec 은 있는데 음성이 하나도 없습니다 — «측정」이 "
                f"아니라 대본에 적힌 옛 값을 그대로 베낀 것일 수 있습니다. 신선한 "
                f"워크트리라면 음성(voice/*.mp3)을 갖추고(`_link-worktree.sh` 등) "
                f"다시 시도하세요")
        sq = float(cut.get("voSqueeze") or 1.0)
        raw = cut.get("voRaw")
        has_raw = isinstance(raw, list) and len(raw) == n_lines and all(
            isinstance(x, (int, float)) for x in raw)
        for i, (v, m) in enumerate(zip(vs, measured)):
            if m is None:
                continue
            if has_raw:
                # 🔴 raw 대 raw — 고정 tol (2026-08-29 재검토). sq 로 스케일한 값끼리
                #    비교하면 tol 도 같이 늘어난다(raw 기준 0.05/sq) — fit-to-voice.py
                #    의 voRaw 정의부 주석·위 docstring 참고. 여기서는 배율을 아예
                #    쓰지 않는다.
                base, cur, label = float(raw[i]), m, f"원본 {float(raw[i]):.2f}초"
            else:
                base, cur, label = float(v), round(m * sq, 2), f"voSec={float(v):.2f}초"
            if abs(base - cur) > 0.05:
                raise StaleVoiceError(
                    f"컷{cut['n']}-{i}: 대본 {label}인데 지금 음성을 재면 {cur:.2f}초다"
                    + ("" if sq == 1.0 else f"(스퀴즈 {sq:.4f}×)")
                    + f" — 음성을 다시 구운 뒤 plan-clips 만 돌렸다. "
                    f"`fit-to-voice.py {folder}` 를 먼저 돌리고 다시 시도하세요")
        if missing:
            print(f"   🔺 컷{cut['n']}: 음성이 없는 줄이 있어({', '.join(str(i) for i in missing)}) "
                  f"대본 voSec 을 그대로 씁니다 — 음성을 구운 뒤 다시 돌리세요", file=sys.stderr)
        return [round(float(x), 2) for x in vs], bool(missing)

    if all(s is not None for s in measured):
        return measured, False

    # 🔴 음성이 없는 줄이 있다 — **형제 줄 평균**으로 채운다. `fit-to-voice.py` 와
    #    같은 식이다(전에는 여기가 «대본 sec ÷ 줄수»를 따로 써서 같은 상황에 두
    #    답이 나왔다 — 이 태스크가 없애려던 그 병이다). 형제도 하나도 없으면
    #    (컷 전체가 무음) 대본 sec 을 줄 수로 나눈다. 어느 쪽이든 «조용히»
    #    넘어가면 안 되므로 말한다 — gen-clips 는 --check 의 from/해시로 막힌다.
    known = [s for s in measured if s is not None]
    if known:
        fill = round(max(_ftv.MIN_SLOT, sum(known) / len(known)), 2)
        how = "형제 줄 평균"
    else:
        fill = round(max(_ftv.MIN_SLOT, float(cut.get("sec") or 0) / n_lines), 2)
        how = "대본 sec 균등분할"
    print(f"   🔺 컷{cut['n']}: 음성이 없는 줄이 있어 {how}({fill}초/줄)을 씁니다 "
          f"— 음성을 구운 뒤 다시 돌리세요", file=sys.stderr)
    return [s if s is not None else fill for s in measured], True


def slots_predicted(folder, cut, meta):
    """음성 전 — 자막 폭에서 예측한다. `--predict` 전용."""
    voice, speed = _voice_and_speed(_speaker(cut, meta), cut.get("rate"), meta)
    out = []
    for line in lines_of(cut):
        sec = _sr.predict(line, voice, speed) + _ftv.GAP
        out.append(round(max(_ftv.MIN_SLOT, sec), 2))
    return out


def voice_hash(folder):
    """계획이 어떤 음성 위에서 만들어졌나. 음성을 다시 구우면 값이 바뀐다.

    🔴 `.gaps.json` 도 재료다 (2026-08-28 · 리뷰 F1). voSec 이 없는 줄은
       `slot_seconds` 가 이 파일의 줄별 실측 쉼을 읽어 need 를 만든다 — mp3 는
       그대로인데 이 파일만 고치면 굽는 초가 바뀌는데, 예전엔 해시가 그 변화를
       못 봤다(mp3 만 훑고 지나갔다)."""
    h = hashlib.sha256()
    vdir = os.path.join(folder, "voice")
    if os.path.isdir(vdir):
        for name in sorted(os.listdir(vdir)):
            if not name.endswith(".mp3"):
                continue
            h.update(name.encode())
            with open(os.path.join(vdir, name), "rb") as f:
                h.update(f.read())
        gaps_path = os.path.join(vdir, ".gaps.json")
        if os.path.exists(gaps_path):
            h.update(b".gaps.json")
            with open(gaps_path, "rb") as f:
                h.update(f.read())
    return "sha256:" + h.hexdigest()[:32]


def script_hash(sb):
    """계획이 어떤 자리 위에서 만들어졌나 — 컷마다 (n, sec, voSec, vo).

    🔴 자막 줄(`vo`)도 재료다 (2026-08-28 · 리뷰 F1). 줄 하나를 둘로 쪼개면
       `lines[]` 개수가 바뀌는데, fit-to-voice 를 다시 안 돌리면 `sec`·`voSec` 은
       그대로라 예전엔 해시가 그 변화를 못 봤다 — 저장된 계획의 `lines[]` 가
       바뀐 대본과 어긋난 채로 «신선하다»고 통과했다."""
    payload = [[c.get("n"), c.get("sec"), c.get("voSec"), lines_of(c)]
               for c in scene_cuts(sb)]
    return "sha256:" + hashlib.sha256(
        json.dumps(payload, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:32]


def build(folder, sb, predict=False):
    """`sb` 는 main() 이 이미 파싱해 준 storyboard — 여기서 다시 읽지 않는다
    (같은 파일을 두 번 열면 그 사이 손이 타도 안 잡힌다는 잔실수가 하나 더 있었다)."""
    meta = sb.get("meta") or {}
    over = str(meta.get("overLength") or "").strip()
    # 🔴 `.gaps.json` 은 **편 하나에 한 번만** 읽는다 (2026-08-28 · 리뷰 소음 항목).
    #    이전엔 `slot_seconds` 를 줄마다 gaps=None 으로 불러 컷×줄 수만큼 파일을
    #    다시 열었다 — fit-to-voice.py 의 main() 은 이미 이렇게 하고 있었는데
    #    여기만 놓쳤다.
    gaps = None if predict else _ftv.gaps_of(folder)
    # 🔴 **숨(`meta.beat`)은 앞 컷의 클립이 물어야 한다** (2026-09-24 · EP.18 실측).
    #    `meta.beat: {cut: N, sec: S}` 는 합성기가 **컷 N 직전 조각을 S초 늘리는** 지시다
    #    (`compose-reel-v2.sh` 275~292줄). 그 조각은 앞 컷의 마지막 줄이므로, 앞 컷의
    #    클립은 `need + S` 만큼 있어야 한다. 그런데 이 파일엔 `beat` 가 **등장 0회**였다 —
    #    `clipFrom` 이 똑같은 병을 앓던 자리(아래 주석)와 같은 모양이다.
    #    실측: EP.18 은 `beat {cut:5, sec:0.45}` 라 컷4 조각이 2.80 → 3.25초가 되는데
    #    계획은 2.80 으로 재서 3초를 구웠다. 합성기는 「클립 3.04 < 필요 3.27」로 울고,
    #    그 밀림이 **프레임↔마스터 불일치**로 번져 게이트 셋이 한꺼번에 반려했다.
    #    🔴 그리고 그 반려는 **고칠 수가 없었다** — 다시 구워도 계획이 또 3초를 시켜서
    #    같은 3.04초가 나온다. «자가 둘»이면 한쪽을 고쳐도 다른 쪽이 되돌린다.
    #    🔴 **«직전»은 번호가 아니라 자리다** (2026-09-24 두 번째 실측 · EP.20).
    #       처음엔 `beat.cut` 을 컷 목록에서 «찾아서» 그 앞을 집었는데, 컷5 를 지운 편은
    #       `beat.cut: 5` 가 목록에 없어 **조용히 건너뛰었다** — 고친 기계가 고쳐야 할
    #       편에서만 안 도는, 제일 나쁜 모양이다. 합성기는 번호를 찾지 않고 «그 앞의
    #       마지막 조각»을 늘리므로(EP.20 실측: 컷5 가 없는데 조각 3 이 늘었다),
    #       여기도 같게 센다: **`beat.cut` 보다 작은 컷 중 마지막**.
    _beat = (meta or {}).get("beat") or {}
    _beat_prev, _beat_sec = None, float(_beat.get("sec") or 0)
    if _beat_sec > 0 and _beat.get("cut"):
        _before = [c["n"] for c in scene_cuts(sb) if c["n"] < int(_beat["cut"])]
        _beat_prev = _before[-1] if _before else None
    cuts, errs, degraded_cuts = [], [], []
    for c in scene_cuts(sb):
        try:
            if predict:
                slots, degraded = slots_predicted(folder, c, meta), False
            else:
                slots, degraded = slots_measured(folder, c, gaps)
        except PlanError as e:
            errs.append(str(e))
            continue
        need = round(sum(slots), 2)
        if c["n"] == _beat_prev:
            need = round(need + _beat_sec, 2)      # 숨은 이 컷의 클립이 문다 (위 주석)
        if need > STAGE_MAX + 0.001 and len(over) < 10:
            errs.append(f"컷{c['n']} 이 {need}초 — 연출 상한 {STAGE_MAX}초다. 컷을 쪼개거나 "
                        f"meta.overLength 에 이유를 적어라")
            continue
        # 🔴 **`clipFrom` 만큼 더 굽는다** (2026-09-02). 합성은 클립의 앞 `clipFrom` 초를
        #    **버리고** 그 뒤부터 컷 자리를 채운다(`compose-reel-v2.sh` · 계약 `S27`).
        #    그러니 굽어야 할 길이는 `need` 가 아니라 `clipFrom + need` 다.
        #    여태 여기가 `clipFrom` 을 **한 번도 안 봤다**(등장 0회). 그래서 되감기·역방향이
        #    나서 `clipFrom` 을 세운 컷은 **클립이 모자라고**, S27 이 그제야 반려한다 —
        #    그 시점엔 이미 구운 뒤라 다시 굽는 값(7.5크레딧)을 낸다.
        #    👉 계획 단계에서 미리 실어 둔다. 안 적은 컷은 0 이라 전과 똑같다.
        cf = float(c.get("clipFrom") or 0)
        try:
            dur = ladder(need + cf)
        except ValueError as e:
            errs.append(f"컷{c['n']}: {e}")
            continue
        cuts.append({
            "n": c["n"], "need": need, "dur": dur, "clipFrom": round(cf, 2),
            "estCr": round(dur * CREDITS_PER_SEC_EST, 2),
            "waste": round(dur - need - cf, 2),
            "lines": [{"i": i, "sec": s, "off": o}
                      for i, (s, o) in enumerate(zip(slots, offsets(slots)))],
        })
        if degraded:
            degraded_cuts.append(c["n"])
    if errs:
        for e in errs:
            print(f"   🔴 {e}", file=sys.stderr)
        return None
    # 🔴 **0건 통과 금지** (2026-08-28 · 리뷰 F3 · CLAUDE.md §9). `scene_cuts()` 가
    #    `kind == "scene"` 을 요구하는데, 그 키가 없거나 오타면 조용히 빈 목록이
    #    되고 여기까지 `errs` 도 안 쌓인다 — 그러면 `totals.dur = 0` 인 계획이
    #    exit 0 으로 써지고 `--check` 는 «0초 · 0.0크레딧»을 «신선하다»고 부른다.
    if not cuts:
        print("   🔴 장면 컷이 하나도 없습니다 — storyboard.json 의 컷에 "
              "kind:\"scene\" 이 있는지 확인하세요(오타·누락이면 계획이 0초로 "
              "«통과»해 버립니다)", file=sys.stderr)
        return None
    # ── 클립 묶기 ── (2026-09-15) ─────────────────────────────────────────────
    _order, _members = [], {}
    _declared = False
    for c in scene_cuts(sb):
        gid = clip_group(c)
        if gid:
            _declared = True
        gid = gid or f"c{c['n']}"
        if gid not in _members:
            _members[gid] = []
            _order.append(gid)
        _members[gid].append(c["n"])
    groups = None
    if _declared:
        _by_n = {c["n"]: c for c in cuts}
        # 🔴 `clipChain` 은 **대본 컷**에 적혀 있다 — 위 `cuts` 는 내가 만든 «계획 항목»이라
        #    그 칸이 없다. 여기서 갈라 읽지 않으면 `false` 가 «안 적음»으로 보여서
        #    **끊으라고 적은 묶음이 반려**된다(첫 시험에서 그대로 잡혔다).
        _sb_by_n = {c["n"]: c for c in scene_cuts(sb)}
        _seq = [c["n"] for c in cuts]
        gerr = []
        if len(_order) > MAX_CLIP_GROUPS:
            gerr.append(f"클립 묶음이 {len(_order)}개다 — 상한 {MAX_CLIP_GROUPS}개다 "
                        f"(2026-09-15 지시). `cuts[].clip` 에 같은 이름을 적어 더 묶어라")
        groups = []
        for gid in _order:
            ns = [n for n in _members[gid] if n in _by_n]
            if not ns:
                continue
            # 🔴 한 클립을 나눠 쓰려면 **컷이 붙어 있어야** 한다 — 한 번에 찍은 테이크를
            #    잘라 쓰는 것이라, 사이에 다른 묶음이 끼면 시간이 거꾸로 간다.
            _pos = [_seq.index(n) for n in ns]
            if _pos != list(range(min(_pos), min(_pos) + len(_pos))):
                gerr.append(f"묶음 «{gid}» 의 컷 {ns} 이 떨어져 있다 — 한 클립을 나눠 쓰려면 "
                            f"이어진 컷이어야 한다")
            # 🔴 **대사 컷은 묶음의 «가운데»에 놓지 않는다** (2026-09-17 실측 · 잘그렸네·몰라만해).
            #    묶음은 **첫 컷의 그림에서 시작해 마지막 컷의 그림에서 끝나는** 한 테이크다
            #    (gen-clips.sh). 그래서 가운데 컷은 자기 그림이 **한 번도 안 쓰인다** —
            #    그 순간의 화면은 테이크의 «지나가는 길»이 정한다.
            #    실측: 3컷 묶음의 둘째 컷이 대사였는데, 그 줄이 나가는 동안 화자가 화면
            #    저 안쪽에 손톱만 하게 서 있었다. 두 편 다 그랬고 둘 다 다시 구웠다.
            #    장면 글은 멀쩡했으므로 `P11`(화자 얼굴 크기)도 못 잡는다 — 자리가 문제다.
            #    👉 대사 컷은 묶음의 **머리나 꼬리**여야 한다. 꼬리가 기본이다 — 끝 프레임이
            #       그 컷의 그림이라, 줄이 나가는 순간 화자 얼굴이 제일 크게 선다.
            for _i, _n in enumerate(ns):
                if 0 < _i < len(ns) - 1:
                    _sbc = _sb_by_n.get(_n) or {}
                    _who = [w for w in (_sbc.get("voWho") or []) if str(w or "").strip()]
                    if _who:
                        gerr.append(
                            f"묶음 «{gid}» 의 컷{_n} 은 «{_who[0]}» 가 소리 내어 말하는 컷인데 "
                            f"**묶음 한가운데**에 있다 — 가운데 컷은 자기 그림이 한 번도 안 "
                            f"쓰여서(테이크는 첫 컷 그림에서 시작해 마지막 컷 그림에서 끝난다) "
                            f"대사가 나가는 순간 화자 얼굴이 어디에 얼마나 크게 서는지를 "
                            f"아무도 못 정한다. 컷{_n} 을 묶음의 **꼬리**로 옮겨라 "
                            f"(`cuts[].clip` 을 갈라 «{gid}» 가 컷{_n} 에서 끝나게)")
            gneed = round(sum(_by_n[n]["need"] + (_by_n[n].get("clipFrom") or 0) for n in ns), 2)
            try:
                gdur = ladder(gneed)
            except ValueError as e:
                gerr.append(f"묶음 «{gid}»: {e} — 컷을 덜 묶어라")
                continue
            off = 0.0
            for n in ns:
                _cut = _by_n[n]
                _len = round(_cut["need"] + (_cut.get("clipFrom") or 0), 2)
                _cut["group"] = gid
                _cut["sliceFrom"] = round(off, 2)
                _cut["sliceDur"] = _len
                off += _len
            # ── 앞 묶음에서 이어지나 ── (2026-09-16)
            _chain = clip_chain(_sb_by_n.get(ns[0]) or {})
            if not groups:
                # 첫 묶음은 이을 앞이 없다 — 적었어도 무시하고 False 로 둔다
                _chain = False
            elif _chain is None:
                gerr.append(
                    f"묶음 «{gid}»(컷{ns[0]})에 `clipChain` 이 없다 — 앞 묶음에서 "
                    f"**이어지나 끊기나**를 굽기 전에 정해야 한다. "
                    f"`true` 면 앞 묶음의 끝 그림을 이 묶음의 시작 그림으로 준다(그림값 0원). "
                    f"`false` 면 시작 그림 없이 자기 끝 그림 하나로 굽는다. "
                    f"🔴 «장소가 바뀐다 · 시간이 건너뛴다 · 시선이 뒤집힌다» 중 하나면 `false` 다 — "
                    f"이어 붙이면 Kling 이 두 화면을 녹인다")
                _chain = False
            _g = {"id": gid, "cuts": ns, "need": gneed, "dur": gdur,
                  "estCr": round(gdur * CREDITS_PER_SEC_EST, 2),
                  "waste": round(gdur - gneed, 2), "chain": bool(_chain)}
            if _chain:
                _g["startFromCut"] = groups[-1]["cuts"][-1]
            groups.append(_g)
        if gerr:
            for e in gerr:
                print(f"   🔴 {e}", file=sys.stderr)
            return None

    tot_need = round(sum(c["need"] for c in cuts), 2)
    # 🔴 묶었으면 **사는 것은 묶음**이다 — 컷별 dur 을 더하면 같은 클립을 여러 번 센다.
    tot_dur = sum(g["dur"] for g in groups) if groups else sum(c["dur"] for c in cuts)
    tot_cf = sum(c.get("clipFrom") or 0 for c in cuts)   # 일부러 버리는 앞머리 — 낭비가 아니다
    # 🔴 **degraded 인 계획은 "measured" 라고 부르지 않는다** (2026-08-28 · 리뷰 F4).
    #    stderr 경고는 스크롤에 묻힌다 — 산출물(clips/.clip-plan.json) 자체에 남겨야
    #    `stills-to-clips.sh`(Task 5) 와 `gen-clips.sh` 가 이 계획으로 굽는 걸 막을 수 있다.
    frm = "predicted" if predict else ("script-sec" if degraded_cuts else "measured")
    plan = {
        "v": 1,
        "from": frm,
        "voiceHash": None if predict else voice_hash(folder),
        "scriptHash": script_hash(sb),
        "clipMin": CLIP_MIN, "clipMax": CLIP_MAX, "stageMax": STAGE_MAX,
        "creditsPerSec": {"est": CREDITS_PER_SEC_EST, "actual": CREDITS_PER_SEC_ACTUAL},
        "cuts": cuts,
        **({"groups": groups} if groups else {}),
        "totals": {
            "need": tot_need, "dur": tot_dur,
            "waste": round(tot_dur - tot_need - tot_cf, 2), "clipFrom": round(tot_cf, 2),
            "wastePct": round(100 * (tot_dur - tot_need - tot_cf) / tot_dur, 1) if tot_dur else 0.0,
            "estCr": round(tot_dur * CREDITS_PER_SEC_EST, 2),
            "actualCr": round(tot_dur * CREDITS_PER_SEC_ACTUAL, 2),
        },
    }
    if degraded_cuts:
        plan["degraded"] = degraded_cuts
    return plan


def table(plan, sb):
    """사람이 보는 표 — 게이트 ① 승인 시트에 그대로 붙인다."""
    texts = {c["n"]: lines_of(c) for c in scene_cuts(sb)}
    # 🔴 정지로 «내릴 수 있는» 컷을 구조로 보여준다 (ADR-0203 · 사용자 지시
    #    「정지컷으로 내릴 거도 구조적으로 보여줘야 하고」). 어느 컷이 켄번즈로
    #    되는지는 기계가 판정할 수 없다 — 사건이 움직임인지는 사람이 본다.
    #    그래서 기계는 **얼마 아끼는지**만 컷마다 찍고 판정은 사람에게 넘긴다.
    #    이 칸이 없던 동안에는 «정지로 내리자»가 표에 안 보여서 논의가 안 됐다.
    print(f"  {'컷':>3s}  {'자막':<26s} {'필요초':>6s} {'클립초':>6s} {'낭비':>5s} "
          f"{'견적cr':>7s}  {'정지로 내리면'}")
    for c in plan["cuts"]:
        first = (texts.get(c["n"]) or [""])[0]
        if len(first) > 24:
            first = first[:23] + "…"
        print(f"  {c['n']:>3d}  {first:<26s} {c['need']:6.2f} {c['dur']:6d} "
              f"{c['waste']:5.2f} {c['estCr']:7.2f}  −{c['estCr']:.2f}cr (켄번즈 0원)")
    t = plan["totals"]
    print(f"  ──── 클립 {len(plan['cuts'])}개 · 굽는 초 {t['dur']} · "
          f"낭비 {t['waste']:.1f}초({t['wastePct']:.1f}%) · "
          f"견적 {t['estCr']:.1f}크레딧 (실청구 ≈{t['actualCr']:.1f} · "
          f"${t['actualCr'] * CREDIT_USD:.2f})")

    # ── 그림 견적 — 클립과 **같이** 낸다 (ADR-0203) ────────────────────────
    ip = image_plan(sb)
    _extra = (f" + 시작 그림 {len(ip['startImg'])}장(컷 {ip['startImg']})"
              if ip["startImg"] else "  ← 컷당 1장 (ADR-0199)")
    _cta_txt = f" + CTA 1장" if ip["cta"] else ""
    print(f"  ──── 그림 {ip['need']}장 필요 (장면 컷 {ip['cuts']}개{_extra}{_cta_txt}) · "
          f"재생성 {REROLL_X}배 = {ip['reroll']}장 · ${ip['usd']:.2f}")
    if ip["cta"]:
        print(f"       🔺 CTA 그림이 은행에 없다 ({ip['ctaKey']}) — **한 장을 새로 굽는다.** "
              f"위 장수에 포함돼 있다. 구운 뒤 `brand/assets/cta/{ip['ctaKey']}.png` 로 "
              f"등록하면 다음 편부터 0원이다 (use-cta.sh)")
    elif ip["ctaKey"]:
        print(f"       · CTA 는 은행에서 꺼낸다 ({ip['ctaKey']}) — 생성 0장 · $0")
    if ip["anchorMissing"]:
        print(f"       🔺 화풍 정본이 없다 (brand/assets/style-anchors/{ip['cast']}.png) — "
              f"**재생성 배수가 {REROLL_X}배보다 높게 나올 수 있다.** 이 편이 그 화풍의 첫 편이면 "
              f"첫 통과 컷을 앵커로 즉시 등재한다 (ADR-0120 · 앵커 없이 태운 실패는 "
              f"모델 실패가 아니라 시스템 실패다)")
    if ip["startImg"]:
        print(f"       🔺 `cuts[].startImg` 가 {len(ip['startImg'])}개 켜져 있다 — "
              f"그만큼 그림값이 는다. 켠 이유가 «동작 방향 통제»가 아니면 끄는 게 기본이다")
    total = ip["usd"] + t["actualCr"] * CREDIT_USD
    print(f"  ════ 합계 ≈${total:.2f}  (그림 ${ip['usd']:.2f} + 클립 "
          f"${t['actualCr'] * CREDIT_USD:.2f})")
    print(f"       · 전부 정지로 내리면: 클립 0크레딧 · 합계 ≈${ip['usd']:.2f} "
          f"— 대신 «사건»이 안 움직인다(켄번즈는 그림을 밀 뿐이다)")
    print(f"       · 🔺 그림 단가 ${IMG_USD}/장은 **미확인**이다 (docs/COST.md) — "
          f"첫 청구서로 확정할 것")
    if plan["from"] == "predicted":
        print("  · 예측이다 — 굽는 값은 음성 실측으로 다시 낸다 (오차 ±0.3초/줄)")
    elif plan["from"] == "script-sec":
        print(f"  · 🔴 음성 없는 줄이 있어 대본 sec 으로 대신 채웠다 — "
              f"degraded 컷: {plan.get('degraded')}. 이 계획으로는 못 굽는다 "
              f"(음성을 갖추고 다시 돌리세요)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--predict", action="store_true", help="음성 전 예측 (파일 안 씀)")
    ap.add_argument("--check", action="store_true", help="계획이 신선한지만 본다")
    ap.add_argument("--json", action="store_true", help="표 대신 JSON")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    src = os.path.join(folder, "storyboard.json")
    if not os.path.exists(src):
        print(f"❌ storyboard.json 이 없습니다: {src}", file=sys.stderr)
        return 2
    # 🔴 깨진 storyboard.json 은 "계획 불가"(1)가 아니라 "입력 오류"(2)다
    #    (2026-08-28 · 리뷰 소음 항목 — 문서화된 종료 코드와 실제가 갈려 있었다).
    try:
        sb = json.load(open(src, encoding="utf-8"))
    except (json.JSONDecodeError, OSError) as e:
        print(f"❌ storyboard.json 을 못 읽습니다: {src} ({e})", file=sys.stderr)
        return 2
    out = os.path.join(folder, PLAN)

    if a.check:
        if not os.path.exists(out):
            print(f"❌ 계획이 없습니다: {out} — `plan-clips.py {folder}` 를 먼저 돌리세요",
                  file=sys.stderr)
            return 3
        try:
            saved = json.load(open(out, encoding="utf-8"))
        except (json.JSONDecodeError, OSError) as e:
            print(f"❌ {out} 을 못 읽습니다({e}) — `plan-clips.py {folder}` 를 다시 돌리세요",
                  file=sys.stderr)
            return 2
        # 🔴 F4 — «measured» 가 아닌 계획은 신선해도 신선한 게 아니다 (2026-08-28 리뷰).
        #    predicted·script-sec 계획은 실측 음성을 안 담고 있다 — voiceHash 가
        #    predicted 에서는 None 이라 예전엔 이 검사를 그냥 통과했다.
        if saved.get("from") != "measured":
            print(f"❌ 계획이 «{saved.get('from')}» 다 — predicted·script-sec 계획은 "
                  f"굽기에 못 씁니다. 음성을 갖추고 `plan-clips.py {folder}` 를 "
                  f"(--predict 없이) 다시 돌리세요", file=sys.stderr)
            return 3
        if saved.get("scriptHash") != script_hash(sb):
            print("❌ 계획이 낡았습니다 — 대본의 컷 자리가 바뀌었습니다. "
                  "`plan-clips.py <폴더>` 를 다시 돌리세요", file=sys.stderr)
            return 3
        if saved.get("voiceHash") and saved["voiceHash"] != voice_hash(folder):
            print("❌ 계획이 낡았습니다 — 음성을 다시 구웠습니다. "
                  "`fit-to-voice.py` → `plan-clips.py` 순서로 다시 돌리세요", file=sys.stderr)
            return 3
        print(f"✅ 계획이 신선합니다 ({saved['totals']['dur']}초 · "
              f"{saved['totals']['estCr']}크레딧 견적)")
        return 0

    plan = build(folder, sb, predict=a.predict)
    if plan is None:
        return 1
    if a.json:
        print(json.dumps(plan, ensure_ascii=False, indent=1))
    else:
        table(plan, sb)
    if not a.predict:
        os.makedirs(os.path.join(folder, "clips"), exist_ok=True)
        json.dump(plan, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        if not a.json:
            print(f"✅ {out} — 🔴 다음: gen-clips.sh 가 이 초로 굽습니다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
