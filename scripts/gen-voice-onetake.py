#!/usr/bin/env python3
"""릴스 음성을 **원테이크**로 굽는다 — 편 전체를 1회 호출로 연기하고, 무음 경계에서
줄 파일(voice/v-{컷}-{줄}.mp3)로 쪼개 기존 파이프라인(fit-to-voice → compose)에 그대로 준다.

🔴 왜 생겼나 (2026-08-20 사용자 판정 · ADR-0039):
  줄단위 독립 호출은 Gemini 가 호출마다 낭독을 리롤해서 «같은 아이가 컷마다 다른
  사람으로 들린다»(LESSONS: 한 편 6줄 음높이 208~390Hz, 거의 한 옥타브). 마트드러눕기
  1편을 «현행 vs 원테이크 vs Typecast» 3-way 로 구워 나란히 청취한 결과 원테이크 채택.
  업계(페이스리스 채널) 표준도 통짜 생성이다 — 일관성은 장치가 아니라 구조에서 나온다.

🔴 줄단위 스크립트(gen-voice.sh)와의 계약 차이:
  · 연기 지시는 줄마다가 아니라 **편에 하나** — 페르소나(acting-map personas[화자]) 기반.
    컷별 톤 지시 7종이 음역대 널뛰기의 공범이었다(원인 2/4).
  · 수정 루프가 «바뀐 줄만»에서 **«편 전체 재굽기»**로 바뀐다. TTS 비용 ≈0 이라 성립.
    원장 서명도 편 단위 해시 하나다(줄 엔트리는 ship-check ②-2 호환용으로 남긴다).
  · 속도는 편 전체 균일 atempo (톤별 가감 폐지 — 균일함이 목적이다).

분할 방법: ffmpeg silencedetect 로 문장 사이 무음을 찾아 (줄수−1)개 경계를 고른다.
경계가 모자라면 문턱을 낮춰 재시도, 그래도 모자라면 **죽는다** (조용히 넘기면
자막과 음성이 어긋난 채 합성된다).

🔴 클립 예산 검사가 **편 단위 재굴림**을 부른다 (첫 실행 실측): 원테이크가 도입부를
느긋하게 열면 컷0 이 8.4초가 되어 Kling 5.04초를 넘고 S38 이 하드 실패한다.
줄단위 시절엔 «짧은 테이크 재굴림»이 이걸 막았다 — 같은 역할을 여기서는
테이크 전체를 다시 굴려 **컷별 예산(CLIP_SEC − 숨)을 다 지키는 테이크**를 고르는
것으로 옮긴다. 당김(atempo 추가)으로 풀지 않는다 — 당김은 곧장 «빠르다»로 들리고,
줄마다 당기면 고치려던 병(속도 널뛰기)이 돌아온다.

사용법:
  python3 scripts/gen-voice-onetake.py output/drafts/{슬러그}
  python3 scripts/gen-voice-onetake.py <폴더> --import-audio <mp3>  # 이미 승인된 테이크를 분할만
  python3 scripts/gen-voice-onetake.py <폴더> --print-script          # 사람이 읽을 녹음 대본만 (API 안 부른다)
  python3 scripts/gen-voice-onetake.py <폴더> --takes <폴더>          # 사람 녹음을 화자별로 받아 분할 (ADR-0158)
"""
import argparse
import array
import base64
import hashlib
import importlib.util
import json
import math
import os
import pathlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import wave
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
_halt = os.path.join(os.path.dirname(os.path.abspath(__file__)), "halt.sh")
if os.path.exists(_halt) and subprocess.run([_halt, "check", "voice"]).returncode == 3:
    sys.exit(3)

ROOT = pathlib.Path(__file__).resolve().parent.parent
MODEL = os.environ.get("GEMINI_TTS_MODEL", "gemini-2.5-flash-preview-tts")   # 🔴 권위는 acting-map engine.gemini.model — 아래 gemini_model()


def gemini_model(vmap, speaker=None):
    """TTS 모델 — 환경변수(실험)가 있으면 그것, 없으면 acting-map `engine.gemini.models[화자]`(2026-09-13 · 아이만 flash),
    그것도 없으면 `engine.gemini.model`, 그것도 없으면 flash."""
    env = os.environ.get("GEMINI_TTS_MODEL")
    if env:
        return env
    g = ((vmap or {}).get("engine") or {}).get("gemini") or {}
    per = (g.get("models") or {}).get(speaker) if speaker else None
    return per or g.get("model") or "gemini-2.5-flash-preview-tts"
# 🔴 1.2 → 1.35 (2026-08-22 사용자 지시 「릴스니까 숏폼이니까 더 빠르게 말해야 해」).
#    `check-storyboard.py` 의 VOICE_SPEED 와 **계약 관계**다 — 한쪽만 고치면 계약이
#    예상한 길이와 실제 음성이 갈린다.
# 🔴 1.3 → 1.6 (2026-08-25 사용자 지시 「원테이크로 빠르게 읽어서 속도를 더 빠르게」).
#    아무 값이나 고른 게 아니다 — 실측 회귀가 있는 두 속도(1.3·1.6) 중 빠른 쪽이다
#    (그 표는 지금 `scripts/speech-rate.py` 의 `BY_SPEED` 다 — 2026-08-28 이전엔
#    `check-storyboard.py` 의 `SPEECH_CAL` 이 들고 있었다). 안 잰 속도로 가면 계약이
#    어림으로 길이를 예측하고, 그 어림이 틀리면 fit-to-voice 뒤에 S47 이 터진다.
#    🔴 이건 **기준 속도**다 — 화자별 배수(SPEED_BY_SPEAKER)는 아래에서 이걸 덮어쓴다.
# 🔴 1.6 → 1.15 (2026-08-26 사용자 청음 확정 «C안»). 실측이 근거다: 원테이크의 **46%가
#    무음**이었다(17.6초 중 8.1초 · 무음 11개 · 최대 1.36초). 그 무음을 그대로 둔 채
#    전체를 1.6배로 시간압축하니, 압축 비용은 말소리만 치르고 이득의 절반은 무음이 먹었다 —
#    사용자 판정 「원테이크 목소리가 clear 하지 않다」(「먼 먼저 찾아봐요」)의 기술적 원인이다.
#    「더 빠르게 말해라」로 풀어보려 했지만 **3% 밖에 안 먹었다**(17.6 → 17.1초) — 모델의
#    발화 속도는 지시로 잘 안 바뀐다. 그래서 손잡이를 바꾼다: **무음을 깎고 압축을 줄인다**.
#    청음 비교(같은 원본): A 현행 1.6배 11.0초 / B 압축없음 11.7초 / C 무음깎기+1.15배 10.2초.
#    🔴 1.15 → 1.25 (같은 날 예산으로 재조정). 사용자가 귀로 고른 값은 1.15 인데, 그 값으로
#    구우니 두 편이 52.7·53.3초로 **F3 상한 50 을 넘었다**. 무음은 이미 8%까지 깎여 있어
#    (줄 파일 45.7초 중 3.5초) 더 깎아 메울 여지가 없다. 1.25 는 상한에 맞는 **최소 압축**이다
#    (1.20 은 50.8초로 넘는다). 1.6 → 1.25 만으로도 압축이 절반 이하로 줄어든다.
#    🔴 `check-storyboard.py` VOICE_SPEED 와 계약 관계다 — 한쪽만 고치면 길이 예측이 어긋난다.
#    🔴 **값의 자리를 맵으로 옮겼다** (2026-08-31 · 계획 T11). 여기 박힌 `1.25` 는
#    `brand/acting-map.json` `base.speed` 의 **사본**이었다 — `speeds`·`pitches` 가
#    이미 맵으로 간 마당에 기준만 코드에 남으면 언젠가 한쪽이 옛것이 된다. 그리고
#    영문 맵에는 이 값이 **없다**(안 쟀다): 사본이 코드에 있으면 영문 편이 한국어 수치
#    1.25 를 **조용히** 물려받는다. 이제 맵이 권위고, 안 잰 언어는 큰 소리로 죽는다.
#    한국어 숫자는 한 글자도 안 바뀐다 — 맵의 `base.speed` 가 그대로 1.25 다.
def base_speed(vd, vmap):
    _env = os.environ.get("SPEED")
    if _env:
        return float(_env)   # 절대값 손잡이 — 실험용. 계약(VOICE_SPEED)과 어긋날 수 있다
    return vd.base_speed(vmap)
# 🔴 **화자마다 낭독 속도가 다르다** (2026-08-24 실측). 발화 회귀식(`SPEECH_A/B`)은
#    Kore(엄마)로 잰 값인데 Vindemiatrix(이야기 선생님)는 **1.7~1.8배 느리다** —
#    연구 자막 4줄 예측 5.4초 vs 실측 9.5~12.5초. 예산 검사가 매번 터졌고, 그때마다
#    총 길이 상한을 올리는 건 «증상 치료»다(오늘 32→35→36→38 로 밀렸다).
#    👉 화자별로 atempo 를 따로 준다.
#    🔴 이건 2026-08-23 「속도별로 따로 잰다 — 비율 환산은 틀렸다」의 **화자판**이다.
# 🔴 아이 1.3 → 1.45 (2026-08-25 사용자 지적 「아이 목소리가 더 빨라야 해」).
#    같은 지적의 나머지 반쪽 —「감정이 안 느껴져」— 은 속도가 아니라 **페르소나**에서
#    고쳤다(acting-map personas.child). 「혼잣말하듯」이 TTS 에게 «평탄하게»로 읽혔다.
#    엄마의 「속으로 혼잣말하듯」이 소곤거림으로 나갔던 것과 **같은 병**이다 — 톤 지시에
#    「혼잣말」을 쓰면 감정이 아니라 음량·평탄도로 해석된다.
# 🔴 페르소나는 짧게 유지한다: 301자에서 Gemini TTS 가 0/7 로 오디오를 못 냈다
#    (acting-map `_personas_why` 실측). 그리고 **장면을 넣지 않는다** — 「무서운 걸」
#    같은 말을 박으면 다음 편의 딴 감정 대사에 그대로 실린다.
# 🔴 **화자별 속도는 «절대값»이 아니라 «기준 × 배수»다** (2026-08-25 병합에서 고침).
#    옛 코드는 teacher 1.5 · child 1.45 를 **절대값**으로 박았다. 그 값들은 기준이 1.3
#    이던 때 «기준보다 빠르게»라는 뜻이었는데, 기준이 1.6 으로 오르자(사용자 확정)
#    선생님·아이가 부모보다 **느려졌다** — 「아이 목소리가 더 빨라야 해」가 정확히
#    반대로 갔다. **절대값은 기준이 움직이는 순간 조용히 뜻이 뒤집힌다.**
#    👉 배수로 둔다. 기준을 아무리 올려도 관계가 안 뒤집힌다.
#    🔴 배수의 권위는 `brand/acting-map.json` 의 `speeds` 다 (ADR-0056) — 코드와 데이터
#       두 곳에 적으면 반드시 어긋난다. 실제로 어긋났다: 병합 직후 `speeds` 를 읽는 코드가
#       **0곳**이 되어 죽은 데이터가 됐었다. 지금 값은 teacher 1.2(사용자 «20% 빠르게») ·
#       child 1.12(main 실측 1.45÷1.3 을 배수로 옮긴 것).
def speed_of(speaker, vd, vmap, base):
    _env = os.environ.get("SPEED_" + speaker.upper())
    if _env:
        return float(_env)   # 절대값 손잡이 — 실험용. 계약(VOICE_SPEED)과 어긋날 수 있다
    # 🔴 **pace 화자는 명목 1.0** (2026-09-13 · ADR-0376). 속도는 지시(`pace.say`)가 만들고,
    #    실효 atempo 는 테이크를 잰 뒤 목표 글자/초로 ±10% 안에서만 정한다(bake 의 pace_sp).
    #    옛 «기준 × 배수»(1.4·1.4875)는 pace 가 없는 화자·언어만 탄다 — 그 배수의 WSOLA·
    #    리샘플 자국이 사용자가 세 번 신고한 «이상한 아이 목소리»였다.
    if vd.pace_of(vmap, speaker):
        return 1.0
    # 🔴 `or {}` 로 눌러쓰지 않는다 — 그러면 «안 쟀다»(null)가 «배수 없음»(1.0)으로
    #    조용히 바뀐다. 안 잰 언어는 여기서 죽는다.
    _sp = vd.role_speeds(vmap)
    return round(base * float(_sp.get(speaker, _sp.get("_default", 1.0))), 4)


# 🔴 **화자별 피치** (2026-08-28 · ADR-0129). 사용자 「전체적으로 아이 목소리가 어른
#    목소리야」— 실측이 근거다: 옛 테이크 중앙 235Hz, 페르소나를 미워(혼난뒤) 판으로
#    되돌린 새 테이크도 216~276Hz 로 **음역이 그대로**였다. Zephyr 는 지시로 음역이 안
#    움직인다(「모델의 발화 속도는 지시로 잘 안 바뀐다」의 음높이판). 👉 결정적 레버는
#    신호처리다: asetrate 로 피치를 올리고 atempo 로 길이를 되돌린다(길이 불변이라
#    예산·계약 무영향). 권위는 speeds 와 같은 brand/acting-map.json `pitches` 다.
# 🔴 **음량 정규화** (2026-09-02 · ADR-0183 · K87). 사용자 판정: 「연구 선생님 목소리에서
#    발달의 단계 말할 때 지직거린다」. 실측으로 잡았다 — 그 테이크의 **트루 피크가
#    +0.5 dBFS**, 즉 풀스케일을 넘고 있었다. 재생·재인코딩(인스타 AAC)에서 잘리면서
#    치찰음이 센 자리(「발달의 맨 마지막」)가 «지직»으로 들린다.
#    그리고 같은 편 아이 테이크는 −1.7 dBFS · −19.4 LUFS 인데 선생님은 −13.5 LUFS —
#    **한 영상 안에서 두 사람이 5.9 LU 다른 크기로** 말하고 있었다.
#    🔴 파이프라인 어디에도 이걸 재는 자가 없었다. TTS 가 주는 대로 썼다(CLAUDE.md §9).
#    👉 테이크마다 **순수 게인 하나**를 건다 — 리미터·컴프레서를 안 쓴다. 파형 모양을
#    바꾸면 그 자체가 새 왜곡이 된다. 게인은 둘 중 **작은 쪽**이다:
#      · 음량 목표까지 올리/내리는 양   · 트루 피크 천장까지 내리는 양
#    그래서 **절대로 천장 위로 밀지 않는다**(올리다 넘치면 천장이 이긴다).
LUFS_TARGET = -18.0     # 아이(-19.4)와 선생님(-13.5) 사이 · 화자 간 차이를 5.9 → ~1 LU 로
TP_CEIL = -1.5          # dBFS. 0 이 아니라 -1.5 인 이유: 인스타가 AAC 로 다시 굽는다
# 🔴 **n2 → n3** (2026-09-23). `tts_clean` 이 `==강조==` 를 벗기게 고쳤는데(자막의 색 지시지
#    소리가 아니다) **이 값을 안 올려서 옛 테이크가 그대로 쓰였다** — 고친 코드가 한 편도
#    안 돌았다. 실측: EP.14~21 여덟 편 전부 «== 를 들고» 구워져 있었고(편당 2줄), 그 줄들이
#    다른 줄보다 10% 느리다. 사장님이 반창고·내가안했어에서 「음성이 이상하다」로 잡으셨다.
#    🔴 **`tts_clean` 을 고치면 이 값을 같이 올린다** — 안 올리면 고친 게 조용히 안 걸린다.
NORM_VER = "n3"         # 🔴 해시에 들어간다 — 이 값이 바뀌면 전 편이 한 번 다시 구워진다
#    n1 → n2 (2026-09-03 · ADR-0248): 사슬을 **무손실로** 바꿨다. 이건 대본이 아니라
#    «처리»가 바뀐 것이라 캐시가 스스로는 못 안다 — 실제로 편2 의 아이 목소리가
#    「대본 안 바뀜」으로 옛 파일을 지켰고, 그 파일이 바로 사용자가 지적한
#    「말이야야야」였다. 처리를 고치면 이 값을 같이 올린다.


def measure_loudness(path):
    """(LUFS, 트루피크 dBFS). 못 재면 (None, None) — 그때는 게인을 안 건다."""
    try:
        r = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(path),
                            "-af", "ebur128=peak=true", "-f", "null", "-"],
                           capture_output=True, text=True, timeout=120)
    except Exception:
        return None, None
    txt = r.stderr
    lufs = tp = None
    m = re.search(r"Integrated loudness:\s*\n\s*I:\s*(-?[\d.]+) LUFS", txt)
    if m:
        lufs = float(m.group(1))
    m = re.search(r"True peak:\s*\n\s*Peak:\s*(-?[\d.]+) dBFS", txt)
    if m:
        tp = float(m.group(1))
    return lufs, tp


def norm_gain(path):
    """이 테이크에 걸 게인(dB). 음량 목표와 트루 피크 천장 중 **작은 쪽**."""
    lufs, tp = measure_loudness(path)
    if lufs is None or tp is None or lufs < -60:
        print("  🔺 음량을 못 쟀습니다 — 게인을 안 겁니다 (ffmpeg ebur128 확인)")
        return 0.0, lufs, tp
    g = min(LUFS_TARGET - lufs, TP_CEIL - tp)
    return round(g, 2), lufs, tp


def pitch_of(speaker, vd, vmap):
    _env = os.environ.get("PITCH_" + speaker.upper())
    if _env:
        return float(_env)
    _p = vd.pitches(vmap)     # 🔴 null(안 쟀다)이면 큰 소리로 죽는다 — 위 speed_of 와 같은 이유
    return float(_p.get(speaker, 1.0))
TAKES = int(os.environ.get("TAKES", "4"))   # 🔴 3 → 4 (2026-09-13): pace 검사가 더해져 세 번으론 자주 모자랐다


def mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# 🔴 **희생 줄** — TTS 워밍업을 흡수하려고 앞에 붙여 읽히고 분할에서 버린다.
#    경계가 늦게 잘리면 이 꼬리가 첫 줄 머리에 남는다(2026-09-03 실측:
#    「갈게요 오늘 진짜 재밌었어」). 그래서 `check-voice-align.py` 가 이 상수를
#    **가져다** 누출을 잡는다 — 모듈 밖에서 읽히려면 함수 안이 아니라 여기 있어야 한다.
PRIME = "자, 시작할게요."


def ledger_sig(v):
    """원장 한 줄의 «굽기 지문» — 속도 칸(실효 atempo)을 뺀 나머지. 없거나 깨졌으면 None."""
    p = str(v or "").split("|")
    return "|".join(p[:2] + p[3:]) if len(p) >= 6 and p[0] == "ONETAKE" else None

# 🔴 줄 파일 **양 끝** 페이드(초) — 경계 클릭 방지. 위 체인 주석 참조.
#    🔴 **«자르는 법»을 통째로 다시 쟀다** (2026-09-13 · 사용자 「지지직 거리거나 이상한
#    필요없는 음이 들리는 경우가 많아 — 기술적으로 해결해 앞으로 이런 문제 없도록」).
#    네 편의 원테이크·줄 파일을 **샘플 단위**로 보니 병이 넷이었고, 넷 다 «안 터지고 조용히
#    틀리는» 자리였다(CLAUDE.md §9):
#      ① **TTS 원본에 임펄스 클릭이 들어 있다.** 2샘플짜리 0.3~0.5 FS 스파이크가 선생님
#         16초 테이크에 18개, 엄마 23초 테이크에 25개(파형: −2202 → +15582 → 8830).
#         자르기·페이드가 아니라 **원천**이 지직이었다. → `adeclick`(AR 보간)을 체인 맨 앞에
#         건다. 실측 18→3 · 25→4 이고 남는 셋은 파형이 매끈한 모음 시작이었다. 길이 불변.
#      ② **`drop_head_blob` 이 한 번도 안 돌았다.** `audioop` 이 Python 3.13 에서 사라져
#         `ImportError` 를 먹고 `return` 했다 — 「어?」 고침이 무효였는데 로그는 정상이었다.
#         → 표준 라이브러리 `wave`+`array` 로 다시 쓰고 **STT 로 검증**한다: 떼어낸 뒤 자막
#         유사도가 내려가면 그건 군더더기가 아니라 말의 시작이었다(「엄마... 나 잘하고
#         있지?」의 「엄마」가 정확히 그 모양 — 0.27초 소리 + 0.22초 무음).
#      ③ **`silenceremove … stop_periods=-1` 은 가운데 무음도 먹는다** (실측 15.9 → 13.0초).
#         주석은 「가운데 쉼은 남긴다」였고 코드는 반대였다 — 말줄임의 쉼이 0.18초로 줄고
#         이음새마다 −32dB 단차가 생겼다. → 머리·꼬리만 `areverse` 로 다듬는다.
#      ④ **머리를 −32dB 문턱에서 곧장 잘랐다** — 8ms 만에 말이 튀어나왔다(head20ms −18 dBFS).
#         → 첫소리 앞 20ms · 끝소리 뒤 60ms 무음을 남기고 **그 무음 위에** 페이드를 놓는다.
#    그리고 **잰다** — 줄 파일에 스파이크가 남으면 굽기가 멈춘다(`impulse_clicks` · 아래).
#    「지직」을 귀로 세 번 신고받고서야 샘플을 봤다. 소리는 파형으로 잰다.
BOUNDARY_FADE = 0.015     # 머리 — 앞에 KEEP_HEAD 무음이 있어 말은 안 깎인다
END_FADE = 0.05           # 꼬리 — 감쇠 한가운데서 끊기던 자리(옛 실측 끝소리 0.02~0.05초 뒤 단절)
KEEP_HEAD = 0.02          # 첫소리 앞에 남기는 무음
KEEP_TAIL = 0.06          # 끝소리 뒤에 남기는 무음
DECLICK = "adeclick"      # ffmpeg 기본값(t=2·w=55). 더 세게(t=1.2·w=30) 해도 안 줄고 모음 시작만 건드린다(실측)
# 🔴 **머리·꼬리에 붙은 «군더더기 한 조각»을 떼어낸다** (2026-09-12 · 사용자 「앞에 어? 소리가
#    붙어 있다」). 원테이크는 모델이 줄 사이에 «어…» 같은 추임새를 끼워 넣을 때가 있고,
#    무음 경계로 자르는 분할은 그 조각을 **뒤 줄의 머리**(또는 앞 줄의 꼬리)에 붙여 준다.
#    희생 줄(PRIME)은 **맨 앞 한 번**만 받아 내므로 중간에 생긴 것은 못 막는다.
#    자: 줄 파일 맨 앞(뒤)에 «짧은 소리 + 뚜렷한 무음»이 있으면 후보다 — 판정은 STT 가 한다.
HEAD_BLOB_MAX = 0.28      # 이보다 짧은 가장자리 덩어리만 군더더기 후보로 본다
HEAD_GAP_MIN = 0.06       # 그 뒤(앞) 무음이 이만큼이면 «떨어져 있다»
# 🔴 남은 클릭의 판정선 — 원테이크 실측에서 진짜 클릭은 |Δ|≥0.3·주변비 20 위였고,
#    모음 시작(정상)은 0.18/35 · 0.54/18.6 처럼 한쪽만 컸다. 둘 다 넘어야 클릭이다.
CLICK_DELTA = 0.25
CLICK_RATIO = 20.0
# 🔴 **같은 화자의 줄은 자르지 않는다 — 이어 붙은 조각으로 낸다** (2026-09-13 · 사용자 「그제야 나
#    나나를」「먼먼저」 — 4편 다). 원테이크를 줄 파일로 «잘라» 타임라인에 «다시 놓는» 구조가 뿌리였다:
#    모델이 줄 사이에서 안 쉬면(74줄 중 12줄) 자르는 자리가 음절 한가운데 떨어지고, 앞 줄 꼬리와
#    뒷 줄 머리에 같은 음절 조각이 남아 그 사이 숨(0.04~0.18초)과 함께 「나 · 나를」로 들린다. 줄 하나만
#    STT 로 들으면 멀쩡해서 게이트가 못 잡았다. 다른 제작자는 이 병이 없다 — 줄마다 굽거나, 오디오는
#    통째로 두고 자막을 오디오에 맞춘다. 👉 이제 한 화자 구간(run)을 **통째로** 처리하고(클릭·속도·
#    음량), 줄 경계는 프레임 격자(1/30초)에 맞춘 시각에서 **연속으로** 자른다 — 버리는 소리도, 겹치는
#    소리도 없다. 합성은 조각을 그대로 이어 붙이므로 원테이크가 그대로 재생된다. 줄 안의 쉼도 조각 안에
#    있어 fit-to-voice 는 이 줄들에 숨(GAP)·최소자리(MIN_SLOT)를 안 얹는다(`voice/.contig.json`).
CONTIG = True
TAIL_MAX = 0.28   # 🔴 문장 끝 음절이 «들리는» 길이 상한(초) — 2026-09-13 사용자 「다가가면 되나아아 — 끝음을 끈다」.
                  #    실측(Hayul · 엔진 char 타임스탬프 + 무음 검출): 음절 중앙값 0.12~0.13 · 깨끗한 끝 0.10~0.23 ·
                  #    sad ×1.8 의 끌림 0.29~0.36. 2.2배(0.28) 위면 테이크를 다시 굴린다 — 청음 심판은 이걸 못 잡았다(오디오에서 잰다).
FPS = 30
# 🔴 「이럴 땐, 이 한마디」 줄의 id (2026-09-22 · ADR-0474). 컷 줄은 `{컷}-{줄}` 인데
#    이 줄은 **컷이 아니라 카드**라 번호가 없다 — 그래서 이름을 쓴다. 파일은 voice/v-say.mp3.
#    숫자 lid 를 쓰면 «없는 컷»이 생겨 컷을 도는 검사들이 전부 그 컷을 찾는다.
SAY_LID = "say"
KEEP_TAIL_RUN = 0.25      # 구간 마지막 조각이 남기는 꼬리 무음 상한 — 전환음이 놓일 자리(SFX_MIN_GAP 0.15)
# 🔴 줄 사이 **무음**이 길면 무음 한가운데를 걷어 상한으로 줄인다 — 자르지 않는 원칙은 «말»에 걸린 것이지
#    «침묵»에 걸린 게 아니다. 모델은 줄 사이에서 0.5~1초를 쉬기도 하고(동생만좋아하잖아 컷5 +1.04초 실측),
#    이미 산 클립은 그 시간을 못 담는다. 첫 상한으로 안 들어가면 둘째 상한으로 한 번 더 본다(TTS 호출 없음).
PAUSE_CAPS = (0.25, 0.12, 0.12)   # 셋째 단계는 줄 안의 긴 쉼(INTRA_CAP 초과)까지 같이 깎는다
INTRA_CAP = 0.35


def run_intervals(sil, run_start, run_end, cap, mids=None, intra_cap=None):
    """구간 안에서 **남길** 구간 목록 [(a,b)…] — 길이 > cap 인 무음은 가운데를 걷어 cap 만 남긴다.
    🔴 깎는 건 **줄 경계에 놓인 무음**뿐이다(mids 를 주면). 줄 안의 쉼(쉼표·말줄임)은 연기라 그대로 둔다 —
    옛 설계가 «줄 사이» 무음만 버리던 자리와 같다. 머리·꼬리 무음은 run_start/run_end 가 이미 잘랐다."""
    removed = []
    for st, en in sil:
        a, b = max(st, run_start), min(en, run_end)
        on_boundary = mids is None or any(a <= m <= b for m in mids)
        c = cap if on_boundary else intra_cap          # 줄 안 쉼은 intra_cap 이 있을 때만(셋째 단계)
        if c is None:
            continue
        if b - a > c and a > run_start + 1e-6 and b < run_end - 1e-6:
            removed.append((a + c / 2, b - c / 2))
    keep, cur = [], run_start
    for a, b in removed:
        keep.append((cur, a)); cur = b
    keep.append((cur, run_end))
    return keep, removed


def mapped_time(t, removed):
    """원속도 시각 t → 무음을 걷어낸 뒤의 시각 (걷어낸 구간 안이면 그 자리로 붙는다)."""
    out = t
    for a, b in removed:
        if t > a:
            out -= min(t, b) - a
    return out
INNER_FADE = 0.003        # 조각 이음새의 미세 페이드 — 리샘플 가장자리 과도 흡수(3ms · 말은 안 깎인다)


def silences_of(audio, noise="-32dB", d=0.05):
    """(시작, 끝) 무음 목록 — 원속도 파일 기준."""
    out = subprocess.run(["ffmpeg", "-i", str(audio), "-af", f"silencedetect=noise={noise}:d={d}",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    total = probe(audio)
    starts = [float(m) for m in re.findall(r"silence_start: ([\d.]+)", out)]
    ends = [float(m) for m in re.findall(r"silence_end: ([\d.]+)", out)]
    sil = []
    for st in starts:
        en = next((x for x in ends if x > st), total)
        sil.append((st, en))
    return sil, total


def slice_edges(mids, run_start, run_end, sp, fps=FPS):
    """줄 경계(원속도 초 · 무음 한가운데) → **처리 후 타임라인**의 조각 가장자리 [0, t1, …, T].
    당김 sp 를 나눠 옮기고 1/fps 격자에 반올림한다 — 합성이 `grid()` 로 올려도 한 프레임도 안 잘리게.
    T(마지막)는 격자로 **올림**해 조각 합이 구간 길이를 덮는다. 단조 증가를 보장한다."""
    edges = [0.0]
    for m in mids:
        t = round(round((m - run_start) / sp * fps) / fps, 3)
        edges.append(max(t, edges[-1] + 1.0 / fps))
    T = (run_end - run_start) / sp
    T = round(math.ceil(T * fps - 1e-6) / fps, 3)
    edges.append(max(T, edges[-1] + 1.0 / fps))
    return edges


def read_wav(path):
    """(샘플 목록 −1~1, sr). 16비트 모노 WAV 만 — 아니면 (None, None)."""
    try:
        with wave.open(str(path), "rb") as f:
            sr, n, ch, sw = f.getframerate(), f.getnframes(), f.getnchannels(), f.getsampwidth()
            raw = f.readframes(n)
    except Exception:
        return None, None
    if sw != 2 or ch != 1 or not n:
        return None, None
    a = array.array("h")
    a.frombytes(raw)
    return [v / 32768.0 for v in a], sr


def loud_track(x, sr, gate=0.02, win=0.005):
    """5ms 창 RMS 가 gate 를 넘는가 — (불리언 목록, 창 샘플 수)."""
    step = max(1, int(sr * win))
    out = []
    for i in range(0, len(x) - step + 1, step):
        seg = x[i:i + step]
        out.append(math.sqrt(sum(v * v for v in seg) / step) > gate)
    return out, step


def edge_blobs(x, sr):
    """머리·꼬리의 «짧은 소리 + 뚜렷한 무음» 조각 → (머리를 여기까지 버려라 | None,
    꼬리를 여기부터 버려라 | None). 초 단위. 판정이 아니라 **후보**다 — STT 가 판정한다."""
    loud, step = loud_track(x, sr)

    def _blob(seq):
        # 🔴 가장자리의 «남겨 둔 무음»(KEEP_HEAD/KEEP_TAIL)은 건너뛰고 본다 — 옛 판은
        #    첫 창이 조용하면 곧장 포기해서, 무음을 남기기 시작한 순간 한 번도 안 걸렸을 것이다.
        i0 = 0
        while i0 < len(seq) and not seq[i0]:
            i0 += 1
        if i0 >= len(seq) or i0 * step / sr > 0.12:
            return None                           # 가장자리 무음이 길다 — 군더더기 자리가 아니다
        e = i0
        while e < len(seq) and seq[e]:
            e += 1
        g = e
        while g < len(seq) and not seq[g]:
            g += 1
        blob, hole = (e - i0) * step / sr, (g - e) * step / sr
        if blob > HEAD_BLOB_MAX or hole < HEAD_GAP_MIN or g >= len(seq):
            return None                           # 말의 시작(끝)이다
        return max(0.0, g * step / sr - 0.02)     # 무음이 끝나기 20ms 전 = 다음 소리 직전

    head = _blob(loud)
    tail = _blob(loud[::-1])
    total = len(x) / sr
    return head, (None if tail is None else round(total - tail, 3))


def impulse_clicks(x, sr, thr=CLICK_DELTA, ratio=CLICK_RATIO, win=0.008):
    """단일 샘플 불연속 — |Δ| 가 thr 이상이고 주변 ±win 의 평균 |Δ| 의 ratio 배 이상.
    → [(초, |Δ|, 비)]. 5ms 안의 중복은 하나로 센다."""
    w = int(sr * win)
    d = [abs(x[i] - x[i - 1]) for i in range(1, len(x))]
    cs = [0.0]
    for v in d:
        cs.append(cs[-1] + v)
    hits = []
    for i in range(w, len(d) - w):
        if d[i] < thr:
            continue
        loc = (cs[i + w] - cs[i - w] - d[i]) / (2 * w - 1)
        if d[i] > ratio * max(loc, 1e-4):
            if not hits or i / sr - hits[-1][0] > 0.005:
                hits.append((round(i / sr, 3), round(d[i], 3), round(d[i] / max(loc, 1e-4), 1)))
    return hits


def drop_edge_blobs(wav, text, va, key, tmpdir):
    """머리·꼬리 군더더기를 떼되 **STT 로 검증**한다 — 뗀 뒤 자막 유사도가 내려가면
    그건 말이었다(원본을 지킨다). → 실제로 뗀 [(어디, 초)] (안 뗐으면 빈 목록)."""
    x, sr = read_wav(wav)
    if x is None:
        return []
    head, tail = edge_blobs(x, sr)
    if head is None and tail is None:
        return []
    total = len(x) / sr
    a, b = head or 0.0, tail if tail is not None else total
    if b - a < 0.3:
        return []                                 # 남는 게 없다 — 군더더기가 아니라 줄 전체다
    cut = wav.with_name(wav.stem + ".blobcut.wav")
    subprocess.run(["ffmpeg", "-y", "-ss", f"{a:.3f}", "-to", f"{b:.3f}", "-i", str(wav),
                    "-c:a", "pcm_s16le", str(cut)], check=True, capture_output=True)

    def _sim(p):
        m = pathlib.Path(tmpdir) / "_blob-verify.mp3"
        subprocess.run(["ffmpeg", "-y", "-i", str(p), "-c:a", "libmp3lame", "-q:a", "6", str(m)],
                       check=True, capture_output=True)
        try:
            return va.similarity(text, va.transcribe(key, m))
        finally:
            m.unlink(missing_ok=True)

    s0, s1 = _sim(wav), _sim(cut)
    if s1 >= max(va.FAIL, s0 - 0.02):
        os.replace(cut, wav)
        done = []
        if head is not None:
            done.append(("머리", head))
        if tail is not None:
            done.append(("꼬리", round(total - tail, 3)))
        return done
    cut.unlink(missing_ok=True)
    return []


# 🔴 **자르는 법이 바뀌면 다시 잘라야 한다** (2026-09-03 · ADR-0244).
#    캐시 키(`.lines.json`)는 «굽기»(대본·지시·보이스·속도)만 덮고 **«자르기»는 안 덮었다.**
#    그래서 경계 페이드를 새로 심고 두 번 돌렸는데 줄 파일이 **한 번도 안 다시 써졌다** —
#    코드는 바뀌었고 산출물은 옛것인데 로그는 「원테이크 그대로」로 정상이었다.
#    ADR-0241 의 「헛도는 게이트」와 같은 족보다: 실패하지 않고 **조용히 안 한다.**
#    🔴 그래서 자르기에 영향을 주는 값을 지문으로 만들어 키에 넣는다. 여기 값을
#    바꾸면 다음 실행이 저절로 다시 자른다(사람이 지울 필요가 없다).
# 🔴 클릭 제거·다듬기·페이드·군더더기 제거 전부 «자르는 법»이다 — 지문에 넣어야 다시 잘린다
CUT_RECIPE = (f"cut2-{DECLICK}-{KEEP_HEAD}-{KEEP_TAIL}-{BOUNDARY_FADE}-{END_FADE}"
              f"-{HEAD_BLOB_MAX}-{HEAD_GAP_MIN}-pace2" + ("-contig4" if CONTIG else ""))   # contig2: 조각 오프셋 고침 · contig4: 옛 배속 경로의 ±10% 상한 제거(2026-09-13 23:27) — 원장 지문이 speed 를 무시해 재절단이 안 걸렸다


# 🔴 **TTS 가 되풀이해 헛읽는 낱말** (2026-09-03 신설 · ADR-0246).
#    사용자: 「"대상으로" 를 왜 "대장으로" 라고 하는거야. 이것도 내가 여러번 말햇을텐데
#    시스템적으로 고쳐야해」.
#    🔴 표기를 바꾸는 걸로는 못 막는다 — 실측으로 확인했다. 「대상 으로」·「대ㆍ상으로」를
#    각각 구워 STT 로 받아 봤는데 **넷 다 깨끗하게** 나왔다(원문 포함). 즉 오독은
#    발음 표기 문제가 아니라 **테이크마다 리롤되는 확률**이고, 같은 글자를 다시 구우면
#    또 날 수 있다.
#    👉 그래서 **위험한 낱말을 소리에서 치운다.** 자막은 그대로 두고 읽는 말만 바꾼다
#    (ADR-0187 의 `say` 와 같은 사상인데, 이건 편마다 적는 게 아니라 **전 편 공용**이다 —
#    「여러 번 말했다」는 건 사람이 매번 기억해야 하는 자리라는 뜻이다).
#    🔴 뜻이 바뀌지 않는 것만 넣는다. 그리고 **바꿨으면 반드시 찍는다** — 조용히
#    남의 말을 갈아 치우지 않는다.
TTS_RESPELL = [
    # (찾을 것, 읽을 것, 왜)
    (r"(을|를)\s*대상으로", r"에게", "「대상으로」가 「대장으로」로 읽힌다 (2026-09-03 사용자 · 재발)"),
]


def env_key():
    v = os.environ.get("GEMINI_API_KEY")
    if v:
        return v
    for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
        if line.startswith("GEMINI_API_KEY="):
            v = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not v:
        sys.exit("❌ GEMINI_API_KEY 없음 (.env)")
    return v


def respell(t, announce=True):
    """`TTS_RESPELL` 을 먹인다. 🔴 **여러 번 먹여도 같은 결과**여야 한다 —
    원장(`.lines.json`)·소리·STT 대조가 **같은 글**을 봐야 하므로 세 자리에서 부른다."""
    for _pat, _rep, _why in TTS_RESPELL:
        _new = re.sub(_pat, _rep, t)
        if _new != t:
            if announce:
                print(f"  \U0001F50A 낭독 교정: {t!r} → {_new!r}  ({_why})")
            t = _new
    return t



def doubled_read(want, heard, ratio=1.6, fail=0.6):
    """«같은 줄을 두 번 읽은 테이크»를 잡는다 (2026-09-13 · 그물).
    계기: 동생만좋아하잖아 엄마 「동생은 아기잖아」(한 줄 구간) 조각이 4.4초로 나와 클립 예산(3.0초)을 터뜨렸다.
    처음엔 «두 번 읽었다»로 봤는데 실측은 달랐다 — 4.5초 테이크의 앞 덩어리는 희생 줄(PRIME 「자, 시작할게요」)이었고
    정렬이 그 경계를 앞으로 밀어 조각에 PRIME 이 통째로 들어간 것이다(STT 는 PRIME 을 빼고 「동생은 애기잖아」 한 번으로
    받아써서 못 봤다). 그 병은 verify_take 의 «소리 덩어리» 검사(PRIME 덩어리·되풀이 덩어리)가 잡는다. 이 함수는 진짜
    되풀이(들린 글자가 자막의 ratio 배 이상 + 뒷절반만으로도 자막과 닮음)를 위한 그물로 남긴다 — 조각이 아니라 테이크를 버린다."""
    import difflib
    n = lambda t: re.sub(r"[^0-9A-Za-z가-힣]", "", str(t or ""))
    w, g = n(want), n(heard)
    if not w or len(g) < len(w) * ratio:
        return False
    tail = g[len(g) // 2:]
    return difflib.SequenceMatcher(None, w, tail).ratio() >= fail

def tts_clean(t):
    """TTS 입력 보정 — gen-voice.sh 와 같은 규칙: «» 벗기기 · 종결부호 없으면 마침표."""
    t = t.replace("«", "").replace("»", "")
    # 🔴 **따옴표 구절은 따옴표를 떼고 읽는다** (2026-09-13 실측: 선생님 25줄 중 약한 4줄이 전부
    #    「"우리 애만 늦나" 대신」류였다 — 0.62 「우리에만 넣는 대신」). 닫는 따옴표 뒤에 낱말이 따로
    #    오면 쉼표를 둬 구절과 낱말을 가른다(「…늦나, 대신」). 조사가 붙은 꼴(「…하지"면」)은 그냥 뗀다.
    #    자막은 그대로다 — 여기는 «읽는 소리»만이다(spoken_line 과 같은 자리).
    t = re.sub(r'"([^"]+)"(\s+)(?=\S)', lambda m: m.group(1) + "," + m.group(2), t)
    t = re.sub(r'"([^"]+)"', r"\1", t)
    # 🔴 `//` 는 자막 줄바꿈 지시다 — 소리에는 없다 (ADR-0246).
    t = re.sub(r"\s*//\s*", " ", t).strip()
    # 🔴 `==강조==` 는 **자막의 색 지시**다 — 소리에는 없다 (2026-09-22 · ADR-0034 ④ 의 짝).
    #    자막에서 `==` 를 연 것은 2026-08 인데 여기는 **넉 달 동안 안 벗겨지고 있었다.**
    #    실측(2026-09-22 반창고 파일럿): 강조를 한 낱말 넣자 테이크가 4회 연속 «정렬 실패»로
    #    버려졌다 — 모델이 등호를 읽거나 씹어서 STT 가 자막과 안 맞았다.
    #    🔴 안 터지고 조용히 틀리는 자리였다(CLAUDE.md §9): 강조를 안 쓴 편에서는 안 드러난다.
    t = t.replace("==", "")
    t = respell(t)
    if not re.search(r"[.!?…]$", t):
        t += "."
    return t


def probe(p):
    return float(subprocess.check_output(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "csv=p=0", str(p)]).strip())


def synth_onetake(key, note, script, voice, out_mp3, model=None):
    """편 전체를 1회 호출로 굽는다 → atempo 적용된 mp3. 실패는 TAKES 회 재시도."""
    model = model or MODEL
    body = json.dumps({
        "contents": [{"parts": [{"text": note + "\n\n" + script}]}],
        "generationConfig": {"responseModalities": ["AUDIO"],
            "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}}},
    }, ensure_ascii=False).encode()
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{model}:generateContent?key={key}")
    for attempt in range(1, TAKES + 1):
        try:
            req = urllib.request.Request(url, data=body, method="POST",
                headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=180) as r:
                resp = json.load(r)
        except urllib.error.HTTPError as e:
            print(f"  ✗ 시도 {attempt}: HTTP {e.code}", file=sys.stderr)
            time.sleep(3 * attempt)          # 🔴 500 이 몰릴 때 곧장 다시 치면 셋 다 500 이다 (2026-09-13 실측)
            continue
        parts = resp.get("candidates", [{}])[0].get("content", {}).get("parts", [])
        b64 = next((p["inlineData"]["data"] for p in parts if "inlineData" in p), None)
        if not b64:
            fin = resp.get("candidates", [{}])[0].get("finishReason", "?")
            print(f"  ✗ 시도 {attempt}: 오디오 없음 (finishReason={fin})", file=sys.stderr)
            time.sleep(3 * attempt)
            continue
        pcm = out_mp3.with_suffix(".pcm")
        pcm.write_bytes(base64.b64decode(b64))
        # 🔴 **원테이크는 원속도로 둔다** (2026-08-22 · 실측으로 뒤집었다).
        # 전에는 여기서 atempo 를 걸었는데, 그러면 뒤따르는 **경계 찾기와 받아쓰기가
        # 당겨진 오디오 위에서** 돌아간다. 1.6 배에서 둘 다 무너졌다 —
        # 문장 사이 쉼이 0.25→0.16초로 짧아져 경계를 못 찾고, ASR 은 옆 문장을 읽어
        # 「반항이 아니에요」가 「첫째」로 들렸다. 3테이크 × 2편이 통째로 버려졌다.
        # 👉 정렬은 **깨끗한 1.0배**에서 하고, 당김은 **줄로 자를 때** 건다.
        # 🔴 **원테이크는 무손실로 둔다** (2026-09-03 · ADR-0248). 전에는 여기서 MP3 로
        #    구웠고, 그 뒤 ①줄로 자르며 atempo → MP3 ②속도 보정 atempo → MP3 로
        #    **손실 인코딩을 3세대** 거쳤다. 그 사슬 위에서 WSOLA(atempo)가 두 번 돌면
        #    사용자가 들은 그 소리가 난다 — 「지지직」과 끝 모음 반복(「말이야야야」).
        #    24kHz 모노 s16le 라 WAV 여도 1분에 ~2.8MB 뿐이고, 굽고 나면 지운다.
        subprocess.run(["ffmpeg", "-y", "-f", "s16le", "-ar", "24000", "-ac", "1",
                        "-i", str(pcm), "-c:a", "pcm_s16le", str(out_mp3)],
                       check=True, capture_output=True)
        pcm.unlink()
        return
    sys.exit(f"❌ 원테이크 {TAKES}회 모두 실패")


def typecast_key():
    """🔴 마케팅 전용 키만 — 제품 키로 폴백하지 않는다(제품 크레딧이 마르면 결제 고객의 읽어주기가 멈춘다)."""
    v = os.environ.get("TYPECAST_API_KEY")
    if not v and (ROOT / ".env").exists():
        for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
            if line.startswith("TYPECAST_API_KEY="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not v:
        sys.exit("❌ TYPECAST_API_KEY 없음 (.env) — 엔진이 typecast 인데 키가 없다")
    return v


def synth_onetake_typecast(key, script, cfg, out_wav, seed=None):
    """Typecast 로 편 전체를 1회 호출로 굽는다 → 24kHz 모노 무손실 WAV (Gemini 경로와 같은 규격).
    줄은 줄바꿈으로 넘긴다 — 실측(2026-09-13)에서 줄바꿈마다 무음이 생겨 분할이 그대로 먹는다.
    속도는 audio_tempo(네이티브) · 감정은 smart(문맥) · seed 는 시도마다 바꿔 리롤한다."""
    body = {"voice_id": cfg["voice_id"], "text": script, "model": cfg["model"], "language": "kor",
            "output": {"audio_format": "mp3", "audio_tempo": cfg["tempo"], "audio_pitch": int(cfg.get("pitch") or 0), "volume": 100},
            "prompt": {"emotion_type": cfg["emotion"]} if cfg["emotion"] == "smart" else {"emotion_preset": cfg["emotion"]}}
    if seed is not None:
        body["seed"] = int(seed)
    for attempt in range(1, TAKES + 1):
        try:
            req = urllib.request.Request("https://api.typecast.ai/v1/text-to-speech", data=json.dumps(body).encode(),
                                         method="POST", headers={"X-API-KEY": key, "Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=180) as r:
                mp3 = r.read()
        except urllib.error.HTTPError as e:
            print(f"  ✗ 시도 {attempt}: typecast HTTP {e.code} {e.read()[:120].decode(errors='replace')}", file=sys.stderr)
            time.sleep(3 * attempt)
            continue
        tmp = out_wav.with_suffix(".tc.mp3")
        tmp.write_bytes(mp3)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(tmp), "-ar", "24000", "-ac", "1",
                        "-c:a", "pcm_s16le", str(out_wav)], check=True)
        tmp.unlink()
        return
    sys.exit(f"❌ typecast 원테이크 {TAKES}회 모두 실패")


def tc_sentences(lines):
    """자막 조각 → TTS 에 넘길 «문장» (2026-09-13 · 사용자 「엄마한테는↗ 했어↗ — 상황에 안 맞게 밝다」).

    뿌리: 자막 한 줄(「엄마한테는 그냥」)을 문장 하나로 넘기니 TTS 가 조각마다 문장 끝 억양을 얹어
    끝을 올렸고, smart 감정은 조각 안에서 문맥을 못 읽어 «밝음»으로 떨어졌다. TTS 는 문장 단위로
    학습돼 있고 억양 경계는 문장부호를 따른다(Pouw·Alishahi·Zuidema 2025 · Typecast/ElevenLabs 지침).
    그래서 같은 컷의 줄은 **한 문장**으로 잇고(줄 경계 = 쉼표) 컷 끝에서 마침표로 닫는다 — 자문형도 마침표
    (말줄임은 끝음을 끌게 한다 · 2026-09-13 사용자), 이미 문장부호로 끝난 줄은 그대로. 실측(그말이안나와 아이 9줄 · Hayul): 조각+smart 4/10 →
    문장+sad 1.8 10/10(청음 심판) · 사용자 승인.
    반환: (요청 텍스트, 줄마다 (첫 낱말 번호, 끝 낱말 번호+1)) — 낱말은 공백 분할이라 타임스탬프 words 와 1:1."""
    sents, spans, wi = [], [], 0
    cur, cur_cut = [], None
    def _close():
        if cur:
            sents.append(" ".join(cur)); cur.clear()
    for j, (lid, text) in enumerate(lines):
        raw = str(text).strip()
        cut = lid.rsplit("-", 1)[0]
        if cur and cut != cur_cut:
            _close()
        cur_cut = cut
        t = tts_clean(raw)
        if not re.search(r"[.!?…]$", raw):
            t = t.rstrip(".")
        last_in_cut = (j + 1 >= len(lines)) or lines[j + 1][0].rsplit("-", 1)[0] != cut
        if not re.search(r"[.!?…]$", t):
            if last_in_cut:
                # 🔴 자문형(«…나/…까»)도 **마침표**다 (2026-09-13 사용자 「다가가면 되나아아 — 끝음을 끈다, 항상 깔끔하게」).
                #    말줄임(...)은 TTS 에 «흐리며 끌어라»는 지시다 — 그 줄만 끝음이 늘어졌다. 문장은 닫는다.
                t += "."
            else:
                t = t.rstrip(",") + ","
        n = len(t.split())
        spans.append((wi, wi + n)); wi += n
        cur.append(t)
        if last_in_cut:
            _close()
    _close()
    return "\n".join(sents), spans


TAIL_MAX_SENT = 0.50   # 문장별 굽기(sentences)에선 문장 끝이 다음 문장에 안 잘려 자연 감쇠(−40dB까지)가 다 남는다 — 사용자 승인 표본(2026-09-13 21:14 · ①)의 최대 0.44초를 품는다


def _tc_cut_after(pcm, t_end, sr=24000, floor_db=-40.0, win=0.02):
    """낱말 끝 t_end 뒤로 20ms 창 RMS 가 floor 아래로 떨어지는 첫 시각(초) — 문장 오디오를 여기서 자른다(뒤 무음은 우리가 넣는다)."""
    N = int(win * sr); i = max(0, int(t_end * sr) - N)
    while i + N <= len(pcm):
        seg = pcm[i:i + N]
        rms = (sum(x * x for x in seg) / N) ** 0.5
        if 20 * math.log10(rms / 32768 + 1e-9) < floor_db:
            return i / sr
        i += N
    return len(pcm) / sr


def tc_assemble(parts, gap, sr=24000):
    """문장별 조각 [(pcm, words, chars, cut_sec)] → (pcm, words, chars) 한 테이크. 문장 사이엔 gap 초 무음.
    시각(words·chars 의 start/end)은 이어 붙인 자리로 옮긴다 — 순수 함수라 시험이 잰다."""
    out = array.array("h"); W, C = [], []
    off = 0.0
    for k, (pcm, words, chars, cut) in enumerate(parts):
        n = min(len(pcm), int(cut * sr) + int(0.03 * sr))
        out.extend(pcm[:n])
        for w in words:
            W.append({**w, "start": round(float(w["start"]) + off, 3), "end": round(min(float(w["end"]), n / sr) + off, 3)})
        for c in chars:
            C.append({**c, "start": round(float(c["start"]) + off, 3), "end": round(min(float(c["end"]), n / sr) + off, 3)})
        off += n / sr
        if k < len(parts) - 1 and gap > 0:
            out.extend(array.array("h", [0] * int(gap * sr))); off += int(gap * sr) / sr
    return out, W, C


def synth_typecast_ts(key, lines, cfg, out_wav, seed=None):
    """Typecast 로 화자 구간을 **문장 단위 텍스트 + 감정 프리셋**으로 굽고, 엔진의 낱말 타임스탬프로
    줄 자리를 받는다 → (segs, 문장 끝음 최대 길이) · 실패·낱말 수 불일치면 None (호출자가 STT 경로로 떨어진다).
    🔴 STT 로 되듣는 자리가 없다 — 「삽을 줬어→잡아줬어」류 오청이 여기선 원천적으로 없다(ADR-0380 의 그 실패)."""
    text, spans = tc_sentences(lines)
    pre = cfg.get("preset")
    prompt = ({"emotion_type": "preset", "emotion_preset": pre["preset"], "emotion_intensity": float(pre.get("intensity", 1.0))}
              if pre else {"emotion_type": "smart"})
    if not pre and cfg.get("context"):
        prompt["previous_text"] = str(cfg["context"])[:2000]   # 상황 문맥 → smart 가 감정을 여기서 읽는다 (acting-map engine.typecast.context)
    import base64
    def _request(txt):
        body = {"voice_id": cfg["voice_id"], "text": txt, "model": cfg["model"], "language": "kor",
                "output": {"audio_format": "wav", "audio_tempo": cfg["tempo"], "audio_pitch": int(cfg.get("pitch") or 0), "volume": 100}, "prompt": prompt}
        if seed is not None:
            body["seed"] = int(seed)
        for attempt in range(1, TAKES + 1):
            try:
                req = urllib.request.Request("https://api.typecast.ai/v1/text-to-speech/with-timestamps",   # granularity 생략 = words + characters
                                             data=json.dumps(body).encode(), method="POST",
                                             headers={"X-API-KEY": key, "Content-Type": "application/json"})
                with urllib.request.urlopen(req, timeout=180) as r:
                    return json.load(r)
            except urllib.error.HTTPError as e:
                print(f"  ✗ 시도 {attempt}: typecast(ts) HTTP {e.code} {e.read()[:120].decode(errors='replace')}", file=sys.stderr)
                time.sleep(3 * attempt)
        return None
    def _pcm(wav_bytes):
        tmp = out_wav.with_suffix(".tc.wav"); tmp.write_bytes(wav_bytes)
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(tmp), "-ac", "1", "-ar", "24000", "-f", "s16le", "-"], capture_output=True).stdout
        tmp.unlink(); a = array.array("h"); a.frombytes(raw); return a
    want = spans[-1][1] if spans else 0
    if cfg.get("mode") == "sentences":
        # 🔴 문장마다 따로 굽고 문장 사이 쉼은 우리가 넣는다 (2026-09-13 21:14 사용자 「1로 하자 · 쉼 0.3초」).
        #    한 덩어리로 넘기면 엔진이 쉼을 세 곳만(0.3초) 줘 «문장이 다 붙어» 들렸다(선생님은 일곱 곳 0.48초).
        #    Typecast 는 성우·seed 가 고정이라 문장별로 굽어도 같은 사람이다 — 원테이크의 이유(Gemini 리롤)가 여기엔 없다.
        gap = float(cfg.get("gap") or 0.3)
        parts = []
        for st_ in text.split("\n"):
            j = _request(st_)
            if j is None:
                return None
            w_ = j.get("words") or []
            if len(w_) != len(st_.split()):
                print(f"  ⚠️ 문장 「{st_}」 낱말 {len(w_)}개 ≠ {len(st_.split())}개 — STT 정렬로 떨어진다", file=sys.stderr)
                return None
            a_ = _pcm(base64.b64decode(j["audio"]))
            parts.append((a_, w_, j.get("characters") or [], _tc_cut_after(a_, float(w_[-1]["end"]))))
        pcm, words, chars = tc_assemble(parts, gap)
        with wave.open(str(out_wav), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000); w.writeframes(pcm.tobytes())
        total = len(pcm) / 24000
        print(f"  · 문장별 {len(parts)}개 요청 · 문장 사이 쉼 {gap:.2f}초")
    else:
        j = _request(text)
        if j is None:
            return None
        words = j.get("words") or []
        if len(words) != want:
            print(f"  ⚠️ 타임스탬프 낱말 {len(words)}개 ≠ 대본 낱말 {want}개 — STT 정렬로 떨어진다", file=sys.stderr)
            return None
        tmp = out_wav.with_suffix(".tc.wav")
        tmp.write_bytes(base64.b64decode(j["audio"]))
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(tmp), "-ar", "24000", "-ac", "1",
                        "-c:a", "pcm_s16le", str(out_wav)], check=True)
        tmp.unlink()
        chars = j.get("characters") or []
        total = float(j.get("audio_duration") or probe(out_wav))
    segs = []
    for (a, b) in spans:
        s0, e0 = float(words[a]["start"]), float(words[b - 1]["end"])
        segs.append((max(0.0, s0 - PAD), min(total, e0 + PAD)))
    # 조각은 겹치지 않게 — 앞 줄 끝과 다음 줄 시작이 PAD 안에서 맞물리면 가운데서 가른다
    for i in range(len(segs) - 1):
        if segs[i][1] > segs[i + 1][0]:
            m = (segs[i][1] + segs[i + 1][0]) / 2
            segs[i] = (segs[i][0], m); segs[i + 1] = (m, segs[i + 1][1])
    # 🔴 문장 끝 음절이 들리는 길이 = 소리 끝(무음 시작) − 마지막 한글 음절 시작(char 타임스탬프). TAIL_MAX 위면 호출자가 테이크를 버린다.
    sil, _ = silences_of(out_wav, noise="-40dB", d=0.05)
    tails, ends_ts, k = [], [], 0
    while k < len(chars):
        if str(chars[k].get("text")) in ".?!…":
            q = k - 1
            while q >= 0 and not ("가" <= str(chars[q].get("text")) <= "힣"):
                q -= 1
            if q >= 0:
                st = float(chars[q]["start"])
                nxt = [a for a, _b in sil if a > st + 0.03]
                _en = nxt[0] if nxt else total
                tails.append((str(chars[q]["text"]), round(_en - st, 2)))
                ends_ts.append((st, _en))
            while k + 1 < len(chars) and str(chars[k + 1].get("text")) in ".?!…":
                k += 1
        k += 1
    tail_max = max((d for _, d in tails), default=0.0)
    # 🔴 문장 끝 음절 디크레센도 (acting-map engine.typecast.endFade · 근거는 그 _why). 테이크 자체에 건다 — 조각·자막 무영향.
    ef = cfg.get("endFade")
    if ef and ends_ts:
        import wave as _wave
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(out_wav), "-ac", "1", "-ar", "24000", "-f", "s16le", "-"], capture_output=True).stdout
        pcm = array.array("h"); pcm.frombytes(raw); _sr = 24000
        _db, _from = float(ef.get("db", -10)), float(ef.get("from", 0.35))
        for st, en in ends_ts:
            s0 = int((st + _from * (en - st)) * _sr); s1 = min(int(en * _sr), len(pcm))
            for i in range(max(0, s0), s1):
                pcm[i] = int(pcm[i] * 10 ** ((_db * (i - s0) / max(1, s1 - s0)) / 20))
        with _wave.open(str(out_wav), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(_sr); w.writeframes(pcm.tobytes())
        print(f"  · 문장 끝 음절 {len(ends_ts)}곳에 디크레센도 {_db:+.0f}dB (음절 {int(_from * 100)}% 지점부터)")
    print(f"  · 문장 {text.count(chr(10)) + 1}개 · 감정 {prompt.get('emotion_preset', 'smart')}" + (f" · 피치 {cfg.get('pitch')}반음" if cfg.get("pitch") else "")
          + (f" ×{prompt['emotion_intensity']}" if pre else "") + f" · 낱말 타임스탬프 {len(words)}개 · 문장 끝음 최대 {tail_max:.2f}초"
          + (f" ({', '.join(f'{c}{d}' for c, d in tails)})" if tails else ""))
    return segs, tail_max


PAD = 0.06   # 세그먼트 가장자리에 남기는 숨 — 자르는 소리가 안 나는 최소치
SNAP = 0.9   # STT 가 찍은 경계에서 이 거리 안의 무음만 스냅 대상


# ══ 사람 녹음 (ADR-0158) ═══════════════════════════════════════════════════
# 🔴 TTS 는 레벨이 늘 같지만 **사람은 매번 다르다.** 이 레포는 그 병을 이미 한 번 앓았다 —
#    2026-08-27 스프레이 테이크가 RMS −32.4dB 로 나왔고 같은 편 나머지는 −15.6~−19.4dB 였다.
#    귀에는 「낮다」로 들렸지만 계기로는 **작다**였다. 사람 녹음은 그게 매 편 날 수 있다.
TAKE_EXT = (".mp3", ".wav", ".m4a")
HUMAN_RMS_MIN = -28.0    # dBFS 평균. 이보다 작으면 속삭인 것이다 — 다시 녹음한다
HUMAN_PEAK_MAX = -0.5    # dBFS 최대. 이보다 크면 클리핑 위험 (경고만 — 되돌릴 수 없진 않다)


def take_path(dirp, tag):
    """화자 구간의 녹음 파일 — 이름은 `take{tag}.{확장자}`. tag 는 bake 가 쓰는 것과 같다."""
    for e in TAKE_EXT:
        p = pathlib.Path(dirp) / f"take{tag}{e}"
        if p.exists():
            return p
    return None


def levels(p):
    """(평균 dBFS, 최대 dBFS). 못 재면 (None, None) — 못 재는 걸 «통과»로 읽지 않는다."""
    r = subprocess.run(["ffmpeg", "-i", str(p), "-af", "volumedetect", "-f", "null", "-"],
                       capture_output=True, text=True)
    m = re.search(r"mean_volume:\s*(-?[\d.]+) dB", r.stderr)
    x = re.search(r"max_volume:\s*(-?[\d.]+) dB", r.stderr)
    return (float(m.group(1)) if m else None, float(x.group(1)) if x else None)


def collect_silences(audio, need):
    """무음 구간 (시작, 끝) 목록. need 개 이상 나올 때까지 문턱을 낮춘다."""
    total = probe(audio)
    sil = []
    # 🔴 문턱은 **절대값 그대로**다 — 이제 원속도 오디오를 재기 때문이다(위 synth 주석).
    #    한때 SPEED 로 나눴는데, 그건 «당겨진 오디오를 잰다»는 잘못된 전제 위의 보정이었다.
    for noise, d in [("-35dB", 0.28), ("-35dB", 0.20), ("-30dB", 0.15),
                     ("-27dB", 0.12), ("-25dB", 0.10)]:
        out = subprocess.run(
            ["ffmpeg", "-i", str(audio), "-af", f"silencedetect=noise={noise}:d={d}",
             "-f", "null", "-"], capture_output=True, text=True).stderr
        starts = [float(m) for m in re.findall(r"silence_start: ([\d.]+)", out)]
        ends = [float(m) for m in re.findall(r"silence_end: ([\d.]+)", out)]
        sil = []
        for s in starts:
            e = next((x for x in ends if x > s), total)
            if s > 0.3 and e < total - 0.3:      # 머리·꼬리 무음은 경계가 아니다
                sil.append((s, e))
        if len(sil) >= need:
            break
    return sil, total


def speech_seconds(audio, segs, noise="-32dB", d=0.12):
    """세그먼트 안의 **말 시간** 합 — 무음(≥d초)을 뺀다. 속도(글자/초)는 이걸로 잰다.
    🔴 세그먼트 길이로 재면 안 된다 (2026-09-13 파일럿 실측): 한 줄짜리 테이크는 마지막
    세그먼트가 파일 끝까지라 꼬리 무음 15초가 «말»로 들어가 0.2 글자/초가 나왔다."""
    out = subprocess.run(["ffmpeg", "-i", str(audio), "-af", f"silencedetect=noise={noise}:d={d}",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    total = probe(audio)
    starts = [float(m) for m in re.findall(r"silence_start: ([\d.]+)", out)]
    ends = [float(m) for m in re.findall(r"silence_end: ([\d.]+)", out)]
    sil = []
    for st in starts:
        en = next((x for x in ends if x > st), total)
        sil.append((st, en))
    tot = 0.0
    for a, b in segs:
        cut = max(0.0, b - a)
        for st, en in sil:
            cut -= max(0.0, min(b, en) - max(a, st))
        tot += max(0.0, cut)
    return tot


def trimmed_seconds(audio, segs, noise="-32dB", d=0.05):
    """세그먼트마다 **다듬은 뒤 줄 파일이 갖게 될 길이** 추정 — 가장자리 무음을 빼고
    KEEP_HEAD/KEEP_TAIL 만큼 되돌린다(가운데 쉼은 남는다 · 자르기와 같은 규칙).
    🔴 예산 검사가 세그먼트 길이(PAD 0.06×2 + 경계 무음 포함)로 재면 줄마다 0.04~0.1초를
    «말»로 세어 +0.03~+0.17초 초과로 멀쩡한 테이크를 버린다(동생만좋아하잖아 4회 실측)."""
    out = subprocess.run(["ffmpeg", "-i", str(audio), "-af", f"silencedetect=noise={noise}:d={d}",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    total = probe(audio)
    starts = [float(m) for m in re.findall(r"silence_start: ([\d.]+)", out)]
    ends = [float(m) for m in re.findall(r"silence_end: ([\d.]+)", out)]
    sil = []
    for st in starts:
        en = next((x for x in ends if x > st), total)
        sil.append((st, en))
    res = []
    for a, b in segs:
        head = max((min(b, en) - a for st, en in sil if st <= a + 0.02 and en > a), default=0.0)
        tail = max((b - max(a, st) for st, en in sil if en >= b - 0.02 and st < b), default=0.0)
        res.append(max(0.0, (b - a) - head - tail) + KEEP_HEAD + KEEP_TAIL)
    return res


def quietest(audio, a, b, frame=0.010):
    """`a`~`b` 초 구간에서 **가장 조용한 지점**의 시각. 못 재면 None.

    🔴 왜 있나 (2026-09-02): `split_of` 의 대체 경로가 STT 시각에서 곧장 잘라
    낱말 한가운데를 지나갔다. 무음 검출(`collect_silences`)은 **절대 문턱**이라
    「조용하지만 문턱 위」인 자리를 못 찾는데, 경계는 거기 있을 때가 많다.
    여기서는 문턱이 아니라 **상대 최소**를 찾는다 — 구간이 주어지면 답이 항상 있다.
    """
    if b - a < 2 * frame:
        return None
    try:
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-ss", f"{a:.3f}", "-t", f"{b - a:.3f}",
             "-i", str(audio), "-f", "s16le", "-ac", "1", "-ar", "24000", "-"],
            capture_output=True, check=True).stdout
    except (subprocess.CalledProcessError, OSError):
        return None
    n = len(raw) // 2
    if n < 480:
        return None
    import array
    x = array.array("h")
    x.frombytes(raw[:n * 2])
    step = int(24000 * frame)
    best, best_e = None, None
    for i in range(0, n - step, step):
        e = sum(abs(v) for v in x[i:i + step])
        if best_e is None or e < best_e:
            best_e, best = e, i
    if best is None:
        return None
    return a + (best + step / 2) / 24000


def edges_from(bounds, total):
    """경계 구간 목록 → 세그먼트 (시작, 끝) 목록. 침묵은 버리고 숨 PAD 만 남긴다.

    🔴 무음 **가장자리**에서 자른다(중간점 아님) — 중간점이면 문장 사이 침묵 절반씩이
    양쪽에 들어가고, 합성이 줄 사이 숨(GAP)을 또 얹어 같은 침묵을 두 번 산다.
    """
    segs = []
    cur = 0.0
    for s, e in bounds:
        segs.append((cur, min(s + PAD, total)))
        cur = max(e - PAD, 0.0)
    segs.append((cur, total))
    return segs


def speaker_of(cut, meta):
    """이 컷을 누가 말하나 — 연구 카드는 **연구 선생님**, 나머지는 `meta.speaker`.

    🔴 ADR-0047. «연구 구간 = 선생님 구간»은 ADR-0043 §2 가 이미 정해 둔 사실이라
    `rcard` 하나로 갈린다.
    🔴 2026-08-25 — `cuts[].speaker` 를 받는다 (사용자 지시 「아이가 하는 대사도 아이가
    말하도록」). `speaker=parent` 편은 엄마가 아이 말을 **옮겨** 읽는데, 아이가 실제로 한
    말(인용)까지 엄마 목소리로 나가면 «누가 한 말인지»가 귀로 안 갈린다.
    🔴 그래도 필드를 «컷»에만 둔다 — 줄 단위로 화자를 섞으면 원테이크가 줄 수만큼
    쪼개지고, 그러면 ADR-0039 가 원테이크로 얻으려던 «한 사람으로 들리는 연속성»이
    깨진다. 아이 대사는 컷을 따로 두는 게 대본 쪽에서도 맞다.
    """
    if cut.get("rcard"):
        return "teacher"
    return cut.get("speaker") or (meta or {}).get("speaker") or "child"


# 🔴 **인용은 아이가 읽는다** (2026-08-28 사용자 지시 「""으로 나오는 아이 목소리는 아이
#    목소리로 읽어야 해」 · ADR-0129). 부모 화자 편에서 아이가 실제로 한 말(따옴표)까지
#    엄마 목소리로 나가면 «누가 한 말인지»가 귀로 안 갈린다.
#
#    🔴 옛 코드는 이걸 «컷 단위»로만 할 수 있었고, 주석에 그 이유가 적혀 있었다 —
#    「줄 단위로 화자를 섞으면 원테이크가 줄 수만큼 쪼개지고 ADR-0039 의 연속성이
#    깨진다」. 그 전제는 **구간이 «화자가 바뀌는 자리»에서 끊기던 때** 것이다.
#    같은 날 구간을 «화자별 통짜»로 바꿨으므로(위 segments_of) 줄마다 화자가 달라도
#    테이크는 여전히 **화자당 하나**다. 전제가 사라져 금지도 사라진다.
#
#    판정은 «줄 전체가 따옴표»일 때만이다 — 문장 중간의 인용부호는 낭독 대상이 갈리지
#    않는다. 아이 화자 편은 아무 일도 안 일어난다(이미 아이가 읽는다).
_QUOTED = re.compile(r'^\s*["“][^"”]*["”]\s*$')


def line_speaker(cut, meta, text, base, idx=None):
    # 🔴 **대본이 그 줄의 화자를 적어 뒀으면 그게 이긴다** (2026-09-02 · ADR-0169).
    #    아래 추론은 «부모 화자 편의 아이 인용» 한 방향만 안다(ADR-0129). 거울상 —
    #    아이 화자 편에서 «엄마가 실제로 한 말» — 은 `base in ("child","teacher")` 에서
    #    무조건 base 로 떨어졌고, 그래서 엄마의 지시가 아이 목소리로 나갔다.
    #    따옴표로는 못 가른다: 한 컷에 엄마 인용과 아이 인용이 나란히 오는 편이 있다
    #    (말안듣는3가지이유 컷3). **누가 말하는지는 작가가 아는 사실**이다.
    #    계약 `S73` 이 이 필드를 검사한다 — 길이·화자 이름·«인용 줄만» 셋.
    who = cut.get("voWho") or []
    if idx is not None and 0 <= idx < len(who):
        w = str(who[idx] or "").strip()
        if w:
            return w
    if base in ("child", "teacher"):
        return base
    return "child" if _QUOTED.match(str(text or "")) else base


def spoken_of(cut, i, text):
    """자막 글자 ≠ 읽는 소리 — `cuts[].say[i]` 가 있으면 그걸 읽는다 (2026-09-02 사용자 지시).

    🔴 왜 칸이 따로 필요한가: 자막은 「10시 23분」·「8%」로 **보여야** 짧고 또렷한데,
    소리로는 「열 시 이십삼 분」·「팔 퍼센트」로 **읽혀야** 한다. 한 칸에 둘을 담으면
    한쪽이 반드시 진다 — 자막을 한글로 풀어쓰면 폭이 넘치고, 숫자를 그대로 두면
    사람이든 TTS 든 「십 시 이십삼 분」·「팔 프로」로 흔들린다.
    빈 문자열·없는 자리는 자막을 그대로 읽는다.
    """
    say = (cut or {}).get("say")
    if isinstance(say, list) and i < len(say):
        alt = str(say[i] or "").strip()
        if alt:
            return alt
    return text


def spoken_line(cut, i, text):
    """자막 한 줄 → **실제로 굽는 글.**

    🔴 **굽는 쪽과 검사 쪽이 이 함수 하나를 같이 쓴다** (2026-09-03 · ADR-0247).
       자막에서 소리로 가는 길에 변환이 셋 붙었다 — `say`(ADR-0187) · `//` 떼기(ADR-0246) ·
       낭독 교정(ADR-0247). 그런데 `ship-check.sh` 는 그중 `say` 하나만 알고 있었고,
       내가 뒤의 둘을 심자 그 자리가 **「자막과 음성이 다른 문장이다」로 오작동**했다.
       (그 파일 주석이 이미 적어 뒀다: 「한쪽만 아는 필드가 제일 위험하다」.)
       \U0001F449 변환을 늘릴 자리는 **여기 한 곳**이다. 새 변환을 딴 데 심지 마라.
    """
    t = spoken_of(cut, i, text)
    t = re.sub(r"\s*//\s*", " ", t).strip()
    return respell(t, announce=False)


def segments_of(d, vd):
    """[(화자, [(줄id, 자막)…])] — **화자마다 편 전체를 한 테이크로** 굽는다 (ADR-0129).

    🔴 2026-08-28 사용자 실측 「연구선생님 발언 후에 나오는 엄마 목소리가 발언 전
    엄마 목소리와 달라」. 옛 규칙(«화자가 바뀌는 자리에서만 끊는다»)은 연구 구간이
    끼면 같은 엄마를 **두 구간으로 갈라 두 번 따로** 구웠고, TTS 는 호출마다 낭독을
    리롤하므로(ADR-0039 가 잡은 그 병) 한 편 안에서 엄마가 두 사람으로 들렸다.
    👉 테이크는 «자를 원천»이지 타임라인이 아니다 — 줄 파일(v-{lid}.mp3)로 쪼개
    합성이 제자리에 놓으므로, 한 화자의 모든 줄을 등장 순서대로 이어 **1회 호출**로
    구워도 성립한다. 화자당 테이크 하나 = 편 안에서 그 화자는 항상 한 사람이다.
    """
    meta = d.get("meta") or {}
    order, groups = [], {}
    for c in d.get("cuts", []):
        base = speaker_of(c, meta)
        for i, t in enumerate(vd.lines_of(c)):
            lid = f"{c['n']}-{i}"
            # 대본이 적어 둔 줄 화자가 먼저고(ADR-0169), 없으면 인용 줄은 아이가 읽는다(ADR-0129)
            sp = line_speaker(c, meta, t, base, i)
            # 🔴 **화자를 고른 «뒤에» 소리를 바꾼다** (ADR-0187 · 병합 2026-09-02).
            #    `say` 는 «어떻게 읽나»지 «누가 읽나»가 아니다 — 순서가 바뀌면 화자 판정이
            #    자막이 아니라 낭독문(따옴표가 없을 수 있다)을 보게 된다.
            t = spoken_line(c, i, t)              # 자막 글자 ≠ 읽는 소리 (변환은 그 함수 한 곳)
            if sp not in groups:
                groups[sp] = []
                order.append(sp)
            groups[sp].append((lid, t))
    # 🔴 「이럴 땐, 이 한마디」 — 닫힌 커튼 위에서 **엄마가 읽는** 한 줄 (2026-09-22 · ADR-0474).
    #    사장님 택1: 「엄마 목소리로 읽어 준다」 — 부모가 «어떤 톤으로 말하면 되는지»까지
    #    가져가야 시연이 된다. 글자만 띄우면 문장은 남고 말투가 안 남는다.
    #    🔴 **이 화자의 테이크 안에 넣는다** — 따로 부르면 낭독이 리롤되어 편 안에서
    #    엄마가 두 사람으로 들린다(ADR-0039 가 잡은 그 병). 컷이 아니라 카드라서
    #    `cuts[]` 를 도는 위 루프에 안 걸리므로, 여기서 그 화자 줄 끝에 붙인다.
    _say = str(meta.get("parentLine") or "").strip()
    if _say:
        _sp = str(meta.get("parentVoice") or "parent").strip() or "parent"
        if _sp not in groups:
            groups[_sp] = []
            order.append(_sp)
        groups[_sp].append((SAY_LID, _say))
    return [(sp, groups[sp]) for sp in order]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--import-audio", help="이미 승인된 원테이크 mp3 를 분할만 한다")
    # 🔴 **굽지 않고 «무엇으로 구울지»만 찍는다.** 배선(어느 연기맵·어느 보이스·어느
    #    속도)이 맞는지 확인하는 데 TTS 크레딧을 태울 이유가 없다. 시험이 이 길로
    #    «영문 대본 → 영문 맵 → 확정 보이스 셋»을 **실제 소비자**에서 증명한다.
    ap.add_argument("--plan", action="store_true",
                    help="굽지 않고 고른 연기맵·화자·보이스·속도만 찍는다 (TTS 호출 0회)")
    ap.add_argument("--takes", help="사람 녹음 폴더 — 화자 구간마다 take{tag}.mp3 (ADR-0158)")
    # 🔴 **엄마 한 마디만 먼저 굽는다** (2026-10-01 신설 · ADR-0587).
    #    사장님 지적: 「이럴 때 말 한마디는 앞으로 **항상 대본 검수할 때 같이** 줘야 해」.
    #    `meta.parentLine` 은 커튼 뒤에 나가는 엄마 목소리 한 줄인데, 지금 구조에서는
    #    **음성 단계(승인 뒤)**에 생겨서 사장님이 다 구워진 뒤에야 듣는다. 그때는
    #    고치면 편 전체를 다시 굽는 자리다.
    #    👉 이 깃발은 **그 한 줄만** 굽는다 — 아이 속마음 9줄은 안 건드린다. TTS 한 번이라
    #    승인 전에 들려 드리는 값이 거의 0 이다.
    ap.add_argument("--say-only", action="store_true",
                    help="엄마 한 마디(meta.parentLine)만 굽는다 — 대본 승인 때 같이 들려드리려고 "
                         "(아이 줄은 안 건드린다 · ADR-0587)")
    ap.add_argument("--print-script", action="store_true",
                    help="녹음 대본만 출력하고 끝낸다 — TTS·STT 를 한 번도 안 부른다")
    a = ap.parse_args()

    folder = pathlib.Path(a.folder)
    d = json.loads((folder / "storyboard.json").read_text(encoding="utf-8"))
    vd = mod("vd", str(ROOT / "scripts/acting-direction.py"))
    # 🔴 **맵은 대본의 언어가 고른다** (2026-08-31 · 계획 T11). `load_map()` 을 그냥
    #    부르면 영문 편이 한국어 페르소나·한국어 청음으로 고른 보이스로 구워진다 —
    #    소리는 나므로 렌더도 게이트도 통과한다. 언어 판정은 `_locale_loader` 하나다.
    vmap = vd.load_map_for(d)
    print(f"· 연기맵 {vmap.get('_src')} (meta.lang={(d.get('meta') or {}).get('lang') or 'ko(기본)'})")

    # 🔴 **쓸 수 없는 감정은 여기서 막는다** (T11 · 9/11 함정). 연기맵 규칙에는 «궁금»·
    #    «안심» 도 있는데 `card-map.json` 에는 없다 — 그 둘은 `pick-card.py` 에서 죽거나
    #    `gen-voice.py` 에서 normal 로 **조용히** 눌린다. 영문 작가(en-writer)가 이제
    #    `emotion` 을 직접 채우므로 살아 있는 함정이다.
    #    🔴 한국어 편에는 안 건다 — 재고에 이미 «궁금» 을 쓴 편이 있어서(규칙 «궁금-묻기»
    #    가 2026-08-21 그 편 때문에 생겼다) 지금 막으면 한국어 회귀다. 언어를 안 가리는
    #    판정 자리는 대본 관문(`check-storyboard.py`)이고 이 태스크의 파일 목록 밖이다.
    if vd._locale.resolve(d.get("meta")) != "ko":
        bads = vd.bad_emotions(d)
        if bads:
            sys.exit("❌ 대본이 «쓸 수 없는» 감정을 썼다 (brand/card-map.json 의 아홉 밖):\n"
                     + "\n".join(f"   - 컷{n}: {e!r}" for n, e in bads)
                     + f"\n   가능: {', '.join(sorted(vd.usable_emotions()))}")

    segs = segments_of(d, vd)
    if not segs:
        sys.exit("❌ 자막 줄이 없다")
    # 🔴 **원장을 쳐내는 자(`all_lids`)는 «편 전체»에서 온다** — 거르기 **전**에 잡는다.
    #    2026-10-01 에 `--say-only` 를 넣으면서 거른 뒤의 segs 로 잡았고, 그래서
    #    `all_lids` 가 `{say}` 하나가 되어 **원장이 그 한 줄만 남았다**(mp3 는 8개인데
    #    원장은 1개 → ship-check 가 「자막과 음성이 다른 문장이다」로 무너졌다).
    #    🔴 바로 아래 2073행 주석이 **이 사고를 미리 적어 뒀다**: 「구간이 «자기 줄»만
    #    남기면 … 원장이 마지막 구간만 남는다 — ship-check 가 무너진다」(ADR-0047).
    #    같은 자리를 다른 문으로 다시 밟은 것이다.
    _all_lids_full = {lid for _, ls in segs for lid, _ in ls}
    if a.say_only:
        # 🔴 «엄마 한 마디»는 컷 줄이 아니라 **카드**라 lid 가 `v-say` 다(번호가 없다).
        #    그 줄만 남긴다 — 구간이 하나로 줄어드니 뒤의 흐름이 그대로 돈다.
        segs = [(sp, [(lid, t) for lid, t in ls if not _LINE_LID.match(lid)])
                for sp, ls in segs]
        segs = [(sp, ls) for sp, ls in segs if ls]
        if not segs:
            sys.exit("❌ --say-only 인데 `meta.parentLine` 이 없다 — 구울 한 줄이 없다")
    if a.plan:
        # 🔴 속도는 «안 잰 언어»면 죽는 값이라, 계획 표에서는 죽이지 말고 **그 사실을 찍는다**
        #    (배선 확인이 속도 실측을 기다릴 이유가 없다). 진짜 굽기는 아래에서 죽는다.
        for sp, ls in segs:
            try:
                spd = f"{speed_of(sp, vd, vmap, base_speed(vd, vmap))}배"
            except SystemExit:
                spd = "❌ 미실측(T12)"
            _eng, _ecfg = vd.engine_of(vmap, sp)
            _vname = (f"tc:{_ecfg['name']}" if _eng == "typecast" else ((vmap.get('voices') or {}).get(sp) or '❌ 없음'))
            print(f"  {sp}\t엔진={_eng}\t보이스={_vname}"
                  f"\t속도={spd}\t{len(ls)}줄")
        return
    base = base_speed(vd, vmap)   # 🔴 안 잰 언어면 여기서 큰 소리로 죽는다 (T12)
    all_lids = _all_lids_full      # 🔴 거르기 전의 «편 전체» — 위 문단 참고
    if a.import_audio and a.takes:
        sys.exit("❌ --import-audio 와 --takes 를 같이 쓸 수 없다 — 테이크의 출처가 둘이 된다")
    if a.import_audio and len(segs) > 1:
        sys.exit(f"❌ --import-audio 는 화자가 하나일 때만 쓴다 (지금 {len(segs)}구간) — "
                 f"파일 하나로는 구간을 못 가른다. **화자별 사람 녹음은 `--takes <폴더>`** 를 "
                 f"쓴다 (파일 이름은 `--print-script` 가 알려준다)")
    for i, (sp, ls) in enumerate(segs, 1):
        tag = "" if len(segs) == 1 else f"-{i}{sp}"
        if len(segs) > 1:
            print(f"── 구간 {i}/{len(segs)} · 화자={sp} · {len(ls)}줄")
        _eng, _ecfg = vd.engine_of(vmap, sp)
        # 🔴 사람 녹음 갈래(--print-script · --takes · --import-audio)는 엔진과 무관하게 원테이크 대본 경로다
        if (_eng == "typecast" and _ecfg.get("mode", "lines") == "lines"
                and not (a.takes or a.import_audio or a.print_script)):
            bake_lines_typecast(a, d, vd, vmap, folder, ls, sp, tag, all_lids, _ecfg)
        else:
            bake(a, d, vd, vmap, folder, ls, sp, tag, all_lids, base)
    # 🔴 **속마음만 한 번 더 당긴다** (2026-09-30 사장님 「속마음은 좀 더 빠르게 하자 1.2배로」
    #    · ADR-0548 D5). 모든 화자 구간이 끝난 **뒤에** 한 번만 돈다.
    pace_inner(d, folder)


# 🔴 **왜 원테이크 «안»에서 못 하나.** `write_contig_lines` 는 한 화자 구간을 **통째로**
#    처리해 격자 시각에서 **연속으로** 자른다 — 줄마다 다른 배속을 넣으면 그 연속성이 깨진다.
#    그리고 같은 아이가 대사도 속마음도 하므로 **화자별 배수로도 못 가른다**(`speed_of`).
#    👉 끝난 줄 파일에 거는 **뒷손질**이 맞는 자리다.
# 🔴 그리고 이건 ADR-0039 가 경계한 «속도 널뛰기»가 **아니다** — 줄마다 값이 다른 게 아니라
#    **종류마다 하나**다(대사 1.0 · 속마음 INNER_PACE). 한 편 안에서 두 값뿐이다.
_LINE_LID = __import__("re").compile(r"^\d+-\d+$")   # 컷 줄만 속마음이다 (v-say 등 제외)
INNER_PACE = 1.2 / 1.12      # 낭독 1.12배 위에 얹어 최종 1.2배가 되게 한다


def pace_inner(d, folder):
    """속마음 줄만 `INNER_PACE` 만큼 더 당긴다 — 대사 줄은 손대지 않는다.

    🔴 **두 번 걸면 두 번 빨라진다 — 그래서 «걸었다»를 파일로 남긴다** (2026-10-01 신설).
       이 함수는 `voice/v-*.mp3` 를 **제자리에서 덮어쓴다.** 그런데 이 스크립트는
       대본이 안 바뀌면 원테이크를 다시 안 뜨고(«원테이크 그대로») **그 줄 파일을
       그대로 둔 채** 여기까지 온다. 그러면 이미 당긴 파일을 또 당긴다.
       실측(2026-10-01): 같은 폴더에 두 번 돌리자 1.256 → 1.181 → 1.113초.
       **매 실행 6%씩 복리로 빨라진다.** 아무것도 실패하지 않는다 —
       CLAUDE.md §9 의 «안 터지고 조용히 틀리는» 자리다.
       실제로 파일럿 한 편을 만들며 네 번 돌려 **약 1.3배 빠른 소리**가 나갔고,
       사장님이 「속도가 왜 이렇게 빨라진 거지」로 잡았다.
       👉 `voice/.paced.json` 에 **줄마다 (원본 크기·최종 길이)** 를 적는다.
       다음 실행에서 그 줄 파일이 **그대로면 건너뛰고**, 다시 떠져서 달라졌으면 건다.
    """
    import subprocess as _sp, json as _json, hashlib as _hl
    out = folder / "voice"
    # 🔴 **편마다 끌 수 있다 — `meta.innerPace`** (2026-10-05 · 사장님 「목소리가 너무 이상해
    #    … 너무 빠르고」). 값은 «최종 배속»이고 `1.0` 이면 **이 뒷손질을 아예 안 건다.**
    #
    # 🔴 **왜 끄는 손잡이가 필요한가 — 원장이 갈라 준다.** 전수로 보니 성과 상위 세 편
    #    (안아줘 1위 · 봐봐 2위 · 물먹고싶어 3위)에는 `voice/.paced.json` 이 **없다** —
    #    그 편들은 이 당김이 **안 걸린 채** 나갔고 그게 사장님이 좋다고 한 소리다.
    #    D5 가 선 2026-09-30 **뒤에** 구운 편(엄마어디가·나못해·이 편들)만 걸려 있다.
    #
    # 🔴 그리고 이건 레포가 이미 배운 자리다 — `atempo` **뒷손질**로 속도를 올리면
    #    아이 목소리가 «이상»해진다(그 교훈의 요지: **속도는 지시로 받고, 배속으로 깎지 않는다**).
    #    D5 는 그 교훈 뒤에 «뒷손질로 건다»를 다시 골랐고, 지금 사장님 귀가 그걸 잡았다.
    #    👉 **기본값은 안 바꾼다**(D5 는 사장님 결정이다). 편이 빠져나갈 길만 연다 —
    #       한 편씩 되돌려 들어 보고, 전 편으로 할지는 ADR 로 정한다(SCORECARD 의 자).
    _ip = (d.get("meta") or {}).get("innerPace")
    pace = INNER_PACE
    if _ip is not None:
        try:
            pace = max(1.0, min(1.5, float(_ip))) / 1.12
        except (TypeError, ValueError):
            print(f"  🔺 meta.innerPace={_ip!r} 를 숫자로 못 읽었다 — 기본값으로 간다")
    # 🔴 «1.0 배»는 «1.0 배로 거는 것»이 아니라 «안 거는 것»이다. atempo 1.0 도 한 번
    #    더 인코딩해서 소리를 깎는다 — 0초 커튼이 «안 그리는 것»인 것과 같은 자리다.
    if pace <= 1.001:
        print(f"  · 속마음 당김 **끔** (meta.innerPace={_ip}) — 원장 상위 편과 같은 조건이다")
        return
    say_lids = {f"{c['n']}-{i}" for c in d.get("cuts", []) if c.get("voWho")
                for i in range(len(c.get("vo") or []))}
    mark = out / ".paced.json"
    other = 0
    try:
        seen = _json.loads(mark.read_text())
        if not isinstance(seen, dict): seen = {}
    except Exception:
        seen = {}
    _sig = lambda f: f"{f.stat().st_size}:{_hl.sha1(f.read_bytes()).hexdigest()[:12]}"
    done = skipped = 0
    for f in sorted(out.glob("v-*.mp3")):
        lid = f.stem[2:]
        if lid in say_lids:                      # 대사 줄 — 입이 그 속도로 움직인다
            continue
        # 🔴 **«속마음»은 컷 줄뿐이다 — `{컷}-{줄}` 꼴이 아니면 손대지 않는다**
        #    (2026-10-01 · 사장님 「**엄마말 한마디**가 이상하게 녹음됫다 속도가 왜이렇게 빨라진거지」).
        #    `voice/v-say.mp3` 는 커튼 뒤에 나가는 **엄마 한마디**(`meta.parentLine` · ADR-0474)다.
        #    그런데 이 함수는 «대사면 건너뛴다»를 `say_lids`(=`{n}-{i}` 집합)로만 판정해서,
        #    lid 가 `say` 인 그 줄을 **속마음으로 세고 1.071배 당겼다.**
        #    실측(2026-10-01): 속마음 2.000→1.846 · 대사 2.000→2.000 · **한마디 2.000→1.846**.
        #    엄마가 «소리 내어 하는 말»인데 «머릿속 생각» 속도가 걸린 것이다 — ADR-0548 D5 가
        #    1.2배를 준 대상은 속마음이지 한마디가 아니다.
        #    🔴 «say» 를 이름으로 막지 않고 **꼴로** 막는다. 앞으로 다른 특수 줄이 생겨도
        #    같은 사고가 안 난다 — 모르는 이름은 «안 당긴다»가 안전한 쪽이다.
        if not _LINE_LID.match(lid):
            other += 1
            continue
        # 🔴 이미 당긴 그 파일 그대로면 두 번 걸지 않는다
        if seen.get(lid) == _sig(f):
            skipped += 1
            continue
        tmp = f.with_suffix(".pace.mp3")
        r = _sp.run(["ffmpeg", "-v", "error", "-y", "-i", str(f),
                     "-filter:a", f"atempo={pace:.6f}",
                     "-c:a", "libmp3lame", "-q:a", "2", str(tmp)],
                    capture_output=True, text=True)
        if r.returncode == 0 and tmp.exists() and tmp.stat().st_size > 0:
            tmp.replace(f); done += 1
            seen[lid] = _sig(f)                  # 당긴 «결과»를 적는다 — 다음 실행의 자다
        else:
            tmp.unlink(missing_ok=True)
            print(f"  🔺 {f.name} 속마음 당김 실패 — 원본 속도로 둔다")
    try:
        mark.write_text(_json.dumps(seen, ensure_ascii=False, indent=1))
    except Exception as e:
        print(f"  🔺 .paced.json 을 못 썼다({e}) — 다음 실행에서 또 당길 수 있다")
    if done:
        print(f"  · 속마음 {done}줄을 {pace:.3f}배 더 당겼다 "
              f"(낭독 위에 얹어 최종 {pace*1.12:.2f}배 · ADR-0548 D5) · 대사 {len(say_lids)}줄은 그대로")
    if skipped:
        print(f"  · 속마음 {skipped}줄은 **이미 당겨져 있어** 건너뛴다 "
              f"(두 번 걸면 두 번 빨라진다 · `voice/.paced.json`)")
    if other:
        print(f"  · 컷 줄이 아닌 {other}개(`v-say` 등)는 **속마음이 아니라** 안 당긴다 "
              f"— 엄마 한마디는 소리 내어 하는 말이다")


def bake(a, d, vd, vmap, folder, lines, speaker, tag, all_lids, base):
    SP = speed_of(speaker, vd, vmap, base)   # 🔴 기준 × 역할 배수 (위 speed_of)
    if abs(SP - base) > 1e-6:
        print(f"  · 낭독 속도 {SP} = 기준 {base} × {speaker} 배수 "
              f"{round(SP / base, 3)} ({vmap.get('_src')} `speeds`)")
    """한 **화자 구간**을 통짜로 굽고 줄 파일로 쪼갠다 (ADR-0047)."""
    voice = (vmap.get("voices") or {}).get(speaker)
    # 🔴 엔진 (acting-map `engine` · 2026-09-13). typecast 면 보이스 이름은 원장·회귀표 키가 되도록
    #    «tc:이름»으로 적고, 속도는 네이티브 tempo 다(pace 의 ±10% 보정은 그 위에 그대로 선다).
    ENGINE, ECFG = vd.engine_of(vmap, speaker)
    if ENGINE == "typecast":
        voice = f"tc:{ECFG['name']}"
        print(f"  · 엔진 typecast · {ECFG['name']} ({ECFG['voice_id']}) · tempo {ECFG['tempo']} · {ECFG['model']} · 감정 {ECFG['emotion']}")
    persona = (vmap.get("personas") or {}).get(speaker, "")
    PACE = vd.pace_of(vmap, speaker)          # 🔴 ADR-0376 — 없으면 옛 경로(atempo 배수)
    if ENGINE == "typecast":
        PACE = None                            # 🔴 Typecast 는 tempo(네이티브)가 속도의 권위 — 목표 속도로 리롤·보정하지 않는다
    # 🔴 12자 미만 구간(「엄마 미워!」 한 줄)엔 말 빠르기 지시를 안 넣는다 (2026-09-13 파일럿):
    #    고함 한 줄에 «1.4배 빠르게»가 얹히자 모델이 19.7초짜리 떼쓰기를 냈다. 속도는 여전히
    #    pace 경로(명목 1.0 · atempo ±10%)지만 지시문은 뺀다 — 짧은 구간의 속도는 연기다.
    _pace_chars = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
    PACE_SAY = PACE["say"] if PACE and _pace_chars >= 12 else ""
    # 🔴 **물건 화자에게는 페르소나가 없었다** (2026-08-27 실측 · 사용자 「스프레이 목소리가
    #    너무 낮아 너무 소곤소곤해」). `personas` 는 child·parent·teacher·dad 넷뿐이라
    #    `meta.propVoices` 로 들어온 화자(spray·glue·pod·drink)는 `persona` 가 **빈 문자열**로
    #    떨어졌다. 그러면 지시문이 「, 방금 겪은 일을 떠올리며 자연스럽게…」로 시작한다 —
    #    쉼표로 시작하는 문장이고 «누가 말하나»가 한 글자도 없다. 게다가 「방금 겪은 일을
    #    떠올리며」는 물건에게 **틀린 말**이다(스프레이는 겪은 사람이 아니다).
    #    실측 결과: 스프레이 테이크가 RMS −32.4dB · 유성 프레임 111개로 나왔고
    #    같은 편의 다른 다섯 테이크는 −15.6~−19.4dB · 452~595개였다. **13~17dB 작고
    #    유성이 4분의 1** — 즉 정말로 속삭였다. 음높이는 오히려 제일 높았다(중앙 356Hz).
    #    「낮다」는 귀의 표현이고 계기로는 **작다**였다.
    # 👉 물건 화자는 `personas.prop` 을 쓴다. 사람 화자의 지시문은 **한 글자도 안 바뀐다** —
    #    take 해시가 지시문을 물어서, 안 바뀌면 이미 구운 아이 테이크를 다시 굽지 않는다.
    _prop_speakers = set((d.get("meta") or {}).get("propVoices") or {})
    _is_prop = speaker in _prop_speakers
    if _is_prop and not persona:
        persona = (vmap.get("personas") or {}).get("prop", "")
    if not voice:
        sys.exit(f"❌ acting-map voices 에 화자 {speaker!r} 가 없다")

    # 🔴 **테이크의 출처는 셋 중 하나다** (ADR-0158): 사람 녹음(--takes) · 승인된 파일
    #    (--import-audio) · TTS(기본). 아래 분기는 전부 `ext` 하나만 본다 — 「--import-audio 가
    #    켜졌나」를 여러 자리에서 따로 물으면 새 경로가 하나만 빠져도 조용히 TTS 로 샌다.
    ext = None
    if a.import_audio:
        ext = pathlib.Path(a.import_audio)
    elif a.takes:
        ext = take_path(a.takes, tag)
        if ext is None:
            sys.exit(f"❌ 화자 {speaker!r} 구간의 녹음이 없다 — "
                     f"`{a.takes}/take{tag}.mp3` (또는 .wav/.m4a) 를 넣어라. "
                     f"읽을 대본은 `--print-script` 가 낸다")

    # 🔴 «빠른 템포» 는 예산 때문이고, «문장 사이 쉼» 은 분할 경계 때문이다 — 빼면 둘 다 깨진다
    #
    # 🔴 **모델이 없는 말을 지어 붙인다 — 구조로 막는다** (2026-08-23).
    # 실측: 거짓말 편이 6테이크 연속으로 첫 줄 앞에 딴 문장을 붙였다
    # (「어우 이거 너무 아깝지 않냐?」 · 「지금 세대보다 앞으로의 세대가…」 — 매번 다른 말).
    # 같은 날 말안듣 편은 한 번에 통과했다. **차이는 첫 줄이다**:
    #     거짓말  「아이가 거짓말하는」   ← 문장이 안 끝난 **조각**
    #     말안듣  「약속했는데 왜 또 저러지?」 ← 완결된 문장
    # 조각으로 시작하면 모델은 «앞에 뭔가 있었겠거니» 하고 스스로 도입부를 만든다.
    # D7(끊어 이어라)을 쓰는 한 조각으로 시작하는 편은 계속 나온다 — 대본을 고칠 게 아니라
    # **읽히는 방식**을 고쳐야 한다. 두 겹으로 막는다:
    #   ① 지시문에 «준 줄만, 아무것도 더하지 말고» 를 못박는다
    #   ② **희생 줄**을 맨 앞에 넣는다. 지어낸 말은 거기 붙고, 그 조각은 버린다.
    #      재시도로 «운 좋은 테이크»를 기다리는 것과 달리 이건 **항상** 성립한다.
    # 🔴 «문장 사이만 쉬어라」는 **D7 과 정면으로 싸운다** (2026-08-24 실측 3테이크 연속 실패).
    #    D7(끊어 이어라)은 한 문장을 여러 줄에 걸친다 — 「다음 날엔 아이들이」/「놀이에
    #    껴줬나봐요」는 한 문장이라 «문장 사이»가 없고, 그러면 무음도 없다.
    #    그런데 이 스크립트의 분할은 **무음 경계**로 줄을 자른다. 쉼이 없으면 못 자른다.
    #    실패한 줄이 전부 조각이었다: 「다음 날엔 아이들이」·「놀이에 껴줬나봐요」·「"나랑 같이 놀기」.
    #    👉 **줄마다** 쉬게 한다. 낭독이 조금 또박또박해지지만, 그게 D7 이 노린
    #    «읽어주는 호흡»이기도 하다(SUBSTANCE D7: 한 자막 = 한 호흡).
    # 🔴 물건은 «겪은 일을 떠올리는» 화자가 아니다 — 그 절만 바꿔 낀다
    _recall = ("자기를 치워 달라고 부탁하듯" if _is_prop
               else "방금 겪은 일을 떠올리며 자연스럽게")
    # 🔴 **말 빠르기는 지시로** (ADR-0376). 실측: 이 한 절이 Zephyr 1.70배 · Kore 1.23배 ·
    #    Vindemiatrix 1.32배를 냈다 — atempo 가 하던 일을 모델이 원속도로 한다.
    _g = (vmap.get("engine") or {}).get("gemini") or {}
    _clarity = (_g.get("clarity") or "").strip()
    if _g.get("clarityFor") and speaker not in (_g.get("clarityFor") or []):
        _clarity = ""   # 🔴 2026-09-13 아이는 자라고하면(09-03) 지시문 그대로 — 또렷 절은 엄마·선생님·아빠에게만
    note = (f"{persona}, {_recall}. "
            + (f"{_clarity} " if _clarity else "")
            + (f"🔴 **말 빠르기: {PACE_SAY}.** " if PACE_SAY else "")
            + f"🔴 처음부터 끝까지 **또렷하고 "
            f"고른 목소리로** — 소곤거리거나 목소리를 낮추지 마라(2026-08-26 사용자 「첫째 "
            f"말할 때 음성이 소근소근거린다」). 빠른 템포로, "
            f"**줄이 바뀔 때마다** 짧게 또렷이 쉬어라 — 한 문장이 여러 줄에 걸쳐 있어도 "
            f"줄 끝에서 반드시 한 번 쉰다. 인용 대사는 살짝 흉내내듯. "
            # 🔴 2026-09-03 사용자 「물음표 형식으로 해야지, 엄마한테 물어본다는 뜻이니까」 —
            #    자막에 「?」가 있는데 평서로 읽혀 «묻는 말»이 안 들렸다(아무렇지않은척 컷8).
            f"\U0001F534 **물음표(?)로 끝나는 줄은 끝을 올려 «묻는 말투»로** 읽어라 — "
            f"평서로 내려 읽으면 묻는 뜻이 사라진다. "
            f"아래 줄을 **있는 그대로** 읽어라 — 앞이나 뒤에 없는 말을 붙이지 말고, "
            f"줄을 합치거나 나누지도 마라:")
    # 🔴 **인용 줄은 실제 상황대로 연기한다** (2026-09-12 사용자 · ADR-0362).
    #    지시: 「음성은 실제 상황을 반영해서 원테이크로 찍어야 해 — 「엄마 미워」는
    #    진짜 아이가 화나서 소리지르는 것처럼」. 그때까지 인용의 지시는 편에 하나
    #    (「살짝 흉내내듯」)라 **화난 고함과 기대에 찬 물음이 같은 톤**으로 읽혔다.
    #    🔴 서술 줄은 **안 건드린다** — 줄마다 톤을 주면 음역이 널뛴다(ADR-0047 이
    #    그래서 «편에 하나»로 되돌린 자리다). 인용은 원래 갈라져야 하는 자리다.
    #    🔴 조건은 대본에 이미 있는 것뿐이다: 컷의 `emotion` + 줄 끝 문장부호.
    #    표는 `brand/acting-map.json` `quoteActing` — 값의 진실은 거기 하나다.
    _qa = vmap.get("quoteActing") or {}
    _by_lid = {}
    for _c in (d.get("cuts") or []):
        if _c.get("rcard"):
            continue          # 선생님이 «인용하는 말»은 연기가 아니다
        _vo = _c.get("vo") or []
        _vo = _vo if isinstance(_vo, list) else [_vo]
        _who = _c.get("voWho") or []
        for _i, _t in enumerate(_vo):
            # 🔴 그 줄의 화자가 **이 테이크의 화자와 같은가** — 같으면 «자기 인용»이다
            _w = str(_who[_i]).strip() if _i < len(_who) and _who[_i] else ""
            _self = (_w or (d.get("meta") or {}).get("speaker")) == speaker
            _by_lid[f"{_c.get('n')}-{_i}"] = (_c.get("emotion") or "", str(_t), _self)
    _acts = []
    for _n, (_lid, _txt) in enumerate(lines, start=2):   # PRIME 이 1번 줄이다
        _info = _by_lid.get(_lid)
        if not _info:
            continue
        _emo, _raw, _self = _info
        if not str(_raw).lstrip().startswith(("\u0022", "\u201c")):
            continue
        _end = str(_raw).rstrip().rstrip("\u0022\u201d")[-1:]
        _say = _qa.get("_default", "")
        # 🔴 **자기 인용은 «흉내»를 끈다** — 위 `_selfquote` 실측. 페르소나의 편 전체
        #    지시(「인용 대사는 살짝 흉내내듯」)가 흉내낼 남이 없는 자리에서 모델을
        #    한 옥타브 위로 밀었다(356Hz). 여기서 그 줄만 되돌린다.
        if _self:
            _say = _qa.get("selfSay", "")
        for _r in (_qa.get("rules") or []):
            _w = _r.get("when") or {}
            if _w.get("emotion") and _w["emotion"] != _emo:
                continue
            if _w.get("end") and _w["end"] != _end:
                continue
            _say = _r.get("say", _say); break     # «!»(고함)는 자기 인용보다 세다
        if _say:
            _acts.append(f"{_n}번째 줄은 {_say}")
    if _acts:
        # 🔴 최대 3줄 — 지시문이 301자를 넘자 TTS 가 0/7 로 오디오를 못 냈다
        note += " \U0001F534 " + " · ".join(_acts[:4]) + "."
        print("  \U0001F3AD 인용 연기: " + " / ".join(_acts[:3]))
    # 🔴 문구는 모듈 맨 위 `PRIME` 하나다 — `check-voice-align.py` 가 그걸 읽어
    #    «누출»을 잡는다(ADR-0242). 여기 다시 적으면 두 곳이 갈린다.
    script = "\n".join([PRIME] + [tts_clean(t) for _, t in lines])
    # 🔴 **사람이 읽을 대본에는 마침표를 안 붙인다** (2026-09-02 · ADR-0158 이후의 자리).
    #    `tts_clean` 의 마침표는 **TTS 가 무음 경계를 내게 하려고** 붙이는 것이다. 그런데
    #    이제 읽는 건 사람이고(ADR-0158), 사람에게 마침표는 «여기서 문장이 끝난다»는 지시다.
    #    D7(끊어 이어라)로 한 문장이 두 줄에 걸치면 이렇게 나간다:
    #        「아이들은 다투면서도.」 / 「스스로 다시 화해하고 해결해요.」
    #    앞줄에서 억양을 내려 읽게 되고, 두 줄이 한 문장으로 안 들린다.
    #    👉 TTS 입력(`script`)은 그대로 두고 **찍히는 것만** 원문으로 되돌린다.
    printed = [PRIME] + [str(t).replace("«", "").replace("»", "") for _, t in lines]

    if a.print_script:
        print(f"\n━━ 녹음 {tag or '-1' + speaker} · 화자={speaker} · {len(lines)}줄")
        print(f"   저장할 파일: take{tag}.mp3   (--takes 폴더 안에)")
        print(f"   연기 지시: {persona}")
        print("   🔴 첫 줄 「자, 시작할게요.」도 **소리 내어 읽는다** — 지어낸 말을 받아내는 "
              "희생 줄이라 나중에 버려진다. 안 읽으면 첫 자막이 밀린다.")
        print("   🔴 **줄이 바뀔 때마다 짧게 쉰다** — 한 문장이 여러 줄에 걸쳐 있어도 "
              "줄 끝에서 반드시 한 번. 분할이 그 쉼을 경계로 쓴다.")
        print("   " + "─" * 46)
        for i, line in enumerate(printed):
            print(f"   {i:>2}  {line}")
        print("   " + "─" * 46)
        return
    # 🔴 피치는 «자를 때» 걸리지만 해시에 넣는다 — 안 넣으면 피치만 바꿔도 아래
    #    «그대로» 조기 반환이 옛 줄 파일을 살려 둔다. PS=1 이면 해시가 안 변해
    #    피치 없는 화자(부모·선생님)는 재굽기가 안 일어난다.
    PS = pitch_of(speaker, vd, vmap)
    GMODEL = gemini_model(vmap, speaker)
    take_id = hashlib.sha1(
        (f"{note}|{script}|{voice}|{SP}"
         + (f"|m{GMODEL}" if GMODEL != "gemini-2.5-flash-preview-tts" else "")
         + (f"|p{PS}" if PS != 1.0 else "")
         + (f"|tc{ECFG['voice_id']}:{ECFG['model']}:{ECFG['tempo']}:{ECFG['emotion']}"
            + (f":{ECFG['preset']['preset']}{ECFG['preset'].get('intensity', 1.0)}" if ECFG.get("preset") else "")
            + (f":p{ECFG['pitch']}" if ECFG.get("pitch") else "")
            + (f":ctx{hashlib.sha1(ECFG['context'].encode()).hexdigest()[:6]}" if ECFG.get("context") and not ECFG.get("preset") else "")
            + (f":ef{ECFG['endFade'].get('db')}@{ECFG['endFade'].get('from')}" if ECFG.get("endFade") else "")
            + (f":{ECFG.get('mode')}:gap{ECFG.get('gap')}" if ECFG.get("mode") == "sentences" else "")
            + ":sent:" + tc_sentences(lines)[0] if ENGINE == "typecast" else "")   # 🔴 문장 조립 규칙이 바뀌면 지문도 바뀐다 — 안 그러면 옛 테이크를 다시 쓴다
         + f"|{NORM_VER}").encode()).hexdigest()[:10]

    out = folder / "voice"
    out.mkdir(exist_ok=True)
    onetake = out / f"_onetake{tag}.wav"   # 🔴 무손실 (ADR-0248)

    # 대본·지시·보이스·속도가 그대로면 다시 안 굽는다 — recompose 가 매번 불러도 안전하게.
    # 원테이크는 «바뀐 줄만»이 없다: 하나라도 바뀌면 편 전체가 다시다 (연속성이 목적이라서).
    ledger_p = out / ".lines.json"
    if ext is None:
        try:
            old = json.loads(ledger_p.read_text(encoding="utf-8"))
            # 🔴 속도 칸(셋째)은 **실효 atempo** 라 테이크마다 다르다(pace·speechRate) — 그 칸을
            #    넣고 견주면 «그대로»가 영영 안 맞아 부를 때마다 다시 굽는다(옛 speechRate 편이
            #    실제로 그랬을 자리). 굽기를 정하는 건 보이스·자르는 법·테이크 지문·자막이다.
            want = {lid: ledger_sig(f"ONETAKE|{voice}|{SP}|{CUT_RECIPE}|{take_id}|{t}")
                    for lid, t in lines}
            # 🔴 **자기 구간의 줄만** 견준다 (2026-08-28 고침). 전체 원장(old)과 통째로
            #    비교하면 화자가 둘 이상인 편에서 남의 화자 줄 때문에 항상 불일치 →
            #    부를 때마다 전 화자가 리롤됐다. 원테이크의 «그대로» 약속이 죽어 있었다.
            if ({k: ledger_sig(old.get(k)) for k in want} == want
                    and all((out / f"v-{lid}.mp3").exists() for lid, _ in lines)):
                print(f"· 원테이크 그대로 (take={take_id} · 대본·지시 안 바뀜)")
                return
        except Exception:
            pass

    cs = mod("cs", str(ROOT / "scripts/check-storyboard.py"))

    # 컷별 예산 — fit-to-voice 와 같은 산식: 클립 − 줄 사이 숨. scene 컷만 클립에 묶인다
    GAP = 0.12   # 🔴 fit-to-voice.py 와 같은 값이어야 한다 (ADR-0054 · 0.15 → 0.12)
    budget = {}
    line_cut = {}                         # 줄 id → 컷 번호
    for c in d.get("cuts", []):
        n_lines = len(vd.lines_of(c))
        for i in range(n_lines):
            line_cut[f"{c['n']}-{i}"] = c["n"]
    # 🔴 한마디 줄은 컷이 아니라 **카드**다 (ADR-0474) — 클립이 없으니 예산도 없다.
    #    `budget` 에 안 넣는 것이 곧 «길이 제한 없음»이다(아래 조회는 전부 `in budget` 으로
    #    막혀 있다). 여기 한 줄이 빠지면 `line_cut[lid]` 가 KeyError 로 죽는다.
    if str((d.get("meta") or {}).get("parentLine") or "").strip():
        line_cut[SAY_LID] = SAY_LID
        # 🔴 **클립이 없는 컷엔 클립 예산을 물리지 않는다** (2026-09-02).
        #    연구 카드(rcard)는 `kind == "scene"` 이지만 클립이 없다 — 카드가 화면을
        #    통째로 채운다(compose-reel-v2.sh 머리 주석이 그렇게 적어 뒀다).
        #    그런데 여기는 그걸 몰라서 **없는 클립의 5초**로 예산을 쟀다. 한국어는 같은
        #    내용을 3줄로 짧게 말해 우연히 들어갔고, 영어(14초)에서 드러났다 —
        #    두 스크립트가 «연구 컷이 뭔지»를 다르게 알던 자리다 (CLAUDE.md §9 ③).
        _has_clip = (pathlib.Path(folder) / "clips" / f"cut{c['n']}.mp4").exists()
        if c.get("kind") == "scene" and n_lines and _has_clip:
            # 🔴 **clipFrom 을 더는 빼지 않는다** (2026-08-23 · ADR-0044 이후).
            # 옛 전제: clipFrom 은 고정이고 그만큼 클립 가용이 줄어든다.
            # 지금: 한 항목이 3컷으로 늘어 **클립 하나를 나눠 쓰고**, 남은 자리가 모자라면
            # clipFrom 이 **0 으로 되감긴다**(스토리보드 갱신 · 합성 둘 다 그렇게 잡는다).
            # 그래서 «앞 컷들이 쓴 만큼 빼는» 계산은 이제 틀렸다 — 실측에서 1.3배 음성이
            # 항목마다 5초를 넘자(4.9~7.5초) 멀쩡한 테이크가 «예산 초과»로 3연속 버려졌다.
            # 한 컷이 클립보다 길면 여전히 잘리므로 **컷 하나 기준**으로만 본다.
            # 🔴 **이미 구운 클립이 있으면 그 길이가 예산이다** (2026-09-13 · 사용자 「음성만
            #    클립 속도에 알맞게 다시 굽자」). 상수 CLIP_SEC(5.04)는 «새로 구울 때» 값이고,
            #    plan-clips 는 필요초만큼만 굽는다(3~15초). 음성만 다시 구울 때 새 테이크가
            #    실제 클립보다 길면 S27 이 굽고 난 뒤에 반려한다 — 여기서 재서 테이크를 굴린다.
            #    🔴 잣대는 fit-to-voice 와 같다 — 클립이 자리보다 짧으면 **줄 사이 숨을 줄여**
            #    맞추므로(squeeze), 진짜 상한은 «말 초 ≤ 클립 가용»이다. 첫 판은 숨까지 예산에
            #    넣어 0.01~0.19초 초과로 멀쩡한 테이크 셋을 버렸다(동생만좋아하잖아 실측).
            #    한 프레임(0.033초)은 합성이 격자에 올리며 생기는 여유다.
            _clen = probe(pathlib.Path(folder) / "clips" / f"cut{c['n']}.mp4") or cs.CLIP_SEC
            _cf = float(c.get("clipFrom") or 0)
            #    🔴 잣대는 계약 S27 과 **같은 숫자**다 — «clipFrom + sec ≤ 클립 + 0.09». 여기서 더
            #    빡빡하게 재면(첫 판은 −1/30 에 +0.02) 계약이 받을 테이크를 굽기가 버린다
            #    (동생만좋아하잖아 컷5 +0.06·+0.07 로 4회 실측). 합성도 3프레임(0.1초)까지 봐준다.
            budget[c["n"]] = min(cs.CLIP_SEC - GAP * (n_lines + 1), _clen - _cf)

    # 🔴 **연구 구간 길이도 테이크 조건이다** (2026-09-02 · K86).
    #    실측: 같은 대본·같은 보이스(Vindemiatrix)·같은 속도(1.4875)인데 낭독이
    #    21.1초 → 25.3초로 리롤됐고, 연구 구간이 12.0 → 14.2초가 되어 **계약 S66 이
    #    뒤에서 반려**했다. 이 스크립트의 예산 검사는 «컷별 클립 예산»만 봤고 —
    #    연구 컷은 클립이 없어서 그 검사를 아예 안 탄다 — 그래서 통과시켰다.
    #    👉 여기서 같이 본다. 상한은 `check-storyboard.RCARD_RUN_MAX` 한 곳에서 빌린다.
    #    이러면 느린 테이크를 **사람이 아니라 루프가** 되굴린다(TAKES 안에서).
    _rcards = {c["n"] for c in d.get("cuts", [])
               if c.get("rcard") and not c.get("rpeek")}

    # 🔴 문장별 굽기의 쉼(gap)은 첫 단계 상한보다 클 수 있다 — 첫 단계는 그 쉼을 살리고, 예산이 안 맞을 때만 다음 단계로 깎는다
    _CAPS = ((max(PAUSE_CAPS[0], float(ECFG.get("gap") or 0)),) + PAUSE_CAPS[1:]) if ENGINE == "typecast" and ECFG else PAUSE_CAPS
    pause_cap = [(_CAPS[0], None)]   # overflow_of 가 고른 (줄 사이 무음 상한, 줄 안 쉼 상한) — write_contig_lines 가 쓴다
    sp_bump = [None]                       # 예산 때문에 올린 당김 (없으면 None)

    def pace_sp(segs, audio, force=False):
        """(실효 atempo, 원속도 글자/초) — ADR-0376. pace 가 없으면 (SP, None).
        목표/실측이 tol 밖이면 (None, 실측) → 테이크를 다시 굴린다. force 면(사람 녹음·
        외부 테이크) 범위 안으로 눌러서라도 돌려준다 — 승인된 테이크를 버리진 않는다.
        🔴 12자 미만 구간(「엄마 미워!」 한 줄)은 속도로 안 버린다 — 표본이 너무 짧아
        ±18% 가 잡음이고, 고함 한 줄의 «속도»는 연기이지 낭독 속도가 아니다."""
        if not PACE:
            return SP, None
        _chars = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
        _speech = speech_seconds(audio, segs)          # 무음을 뺀 말 시간
        if _speech <= 0.1 or not _chars:
            return 1.0, 0.0
        at1 = _chars / _speech
        want = PACE["target"] / at1
        if abs(want - 1.0) > PACE["tol"] and not force and _chars >= 12:
            return None, at1
        # 🔴 돌려주는 배율은 **예산 검사용 기대값**이다 — 자르기는 1.0 으로 하고 보정은 다듬은
        #    파일을 잰 «둘째 판» 한 번뿐이다(두 자리에서 각각 1.1 을 곱하면 1.21배 · 파일럿 실측).
        #    예산 검사가 이 기대값을 안 보면 «10% 빨라질 소리»를 원속도로 재서 멀쩡한 테이크를
        #    버린다(동생만좋아하잖아 테이크 3: +0.45초).
        lo, hi = PACE["atempo"]
        return round(max(lo, min(hi, want)), 3), at1

    def rcard_run_of(segs, sp=None):
        """연구 컷들이 차지하는 초 — fit-to-voice 의 `sec` 산식과 같은 모양
        (말 초 + 줄 사이 숨). 연속 여부는 계약이 보고, 여기선 합만 본다."""
        sp = sp or SP
        per_cut = {}
        for i, (lid, _) in enumerate(lines):
            n = line_cut[lid]
            if n in _rcards:
                per_cut.setdefault(n, [0.0, 0])
                per_cut[n][0] += (segs[i][1] - segs[i][0]) / sp
                per_cut[n][1] += 1
        return round(sum(sec + GAP * (k + 1) for sec, k in per_cut.values()), 2)

    def contig_lengths(audio, segs, cap=PAUSE_CAPS[0], intra_cap=None):
        """이어 붙은 조각(CONTIG)이 갖게 될 줄 길이(원속도) — 경계 한가운데에서 다음 경계까지,
        줄 사이 무음은 cap 으로 깎은 뒤. 첫 조각은 첫소리 앞 KEEP_HEAD 부터, 마지막은 끝소리 뒤 KEEP_TAIL_RUN 까지."""
        sil, total = silences_of(audio)
        a0, bN = segs[0][0], segs[-1][1]
        head = max((en for st, en in sil if st <= a0 + 0.02 and en > a0), default=a0)   # 첫소리
        tail = min((st for st, en in sil if en >= bN - 0.02 and st < bN), default=bN)   # 끝소리
        run_start = max(a0, head - KEEP_HEAD)
        run_end = min(bN, tail + KEEP_TAIL_RUN)
        mids = [(segs[i][1] + segs[i + 1][0]) / 2 for i in range(len(segs) - 1)]
        _, removed = run_intervals(sil, run_start, run_end, cap, mids, intra_cap)
        edges = [mapped_time(x, removed) for x in [run_start] + mids + [run_end]]
        return [max(0.0, edges[i + 1] - edges[i]) for i in range(len(segs))]

    def overflow_of(segs, sp=None, audio=None):
        """컷별 (말 초 − 예산) 초과. 비면 전 컷이 클립에 들어간다."""
        sp = sp or SP
        # 🔴 다듬은 줄 파일 길이로 잰다 (trimmed_seconds) — 세그먼트 길이엔 PAD·경계 무음이
        #    들어 있어 줄마다 0.04~0.1초를 더 세고, 그만큼 «초과»가 지어진다(2026-09-13 실측).
        #    이어 붙은 조각(CONTIG)이면 그 조각 길이(줄 안 쉼 포함)가 실제 자리다.
        if audio and CONTIG:
            # 🔴 무음 상한을 넓은 것부터 — 들어가는 첫 상한을 쓴다(자르는 건 무음뿐이라 소리엔 값이 없다)
            for _k, _cap in enumerate(_CAPS):
                _len = contig_lengths(audio, segs, _cap, INTRA_CAP if _k >= 2 else None)
                _pc = {}
                for i, (lid, _) in enumerate(lines):
                    _pc[line_cut[lid]] = _pc.get(line_cut[lid], 0.0) + _len[i] / sp
                if not any(n in budget and v > budget[n] + 0.09 for n, v in _pc.items()):
                    break
            # 🔴 무음을 다 깎고도 안 들어가면 당김을 **±10% 안에서** 올려 본다 (ADR-0376 상한 그대로).
            #    남의집아이 컷1 +0.16 실측 — 1.053 → 1.10 이면 들어간다. 그 위는 클립을 사는 게 맞다.
            _need = max((v / (budget[n] + 0.09) for n, v in _pc.items() if n in budget and v > budget[n] + 0.09), default=1.0)
            if _need > 1.0 and sp * _need <= 1.1 + 1e-9:
                sp_bump[0] = round(sp * _need, 3)
                sp = sp_bump[0]
                for i, (lid, _) in enumerate(lines):
                    _pc[line_cut[lid]] = 0.0
                for i, (lid, _) in enumerate(lines):
                    _pc[line_cut[lid]] += _len[i] / sp
                print(f"  · 예산 때문에 당김을 {sp} 로 올린다 (±10% 안)")
            pause_cap[0] = (_cap, INTRA_CAP if _k >= 2 else None)
        else:
            _len = trimmed_seconds(audio, segs) if audio else [b - a for a, b in segs]
        per_cut = {}
        for i, (lid, _) in enumerate(lines):
            per_cut.setdefault(line_cut[lid], 0.0)
            # 🔴 `segs` 는 **원속도** 자리다(위 synth 주석) — 실제로 나갈 길이는 그걸
            #    실효 atempo(sp) 로 나눈 값이다. 안 나누면 예산 검사가 빠른 음성을
            #    1.0배 길이로 재서 «넘친다»고 멀쩡한 테이크를 버린다.
            per_cut[line_cut[lid]] += _len[i] / sp
        # 🔴 허용 0.09초 = 계약 S27 의 허용치와 같다 (compose 는 3프레임 = 0.1초까지 받는다)
        return {n: round(sec - budget[n], 2)
                for n, sec in per_cut.items() if n in budget and sec > budget[n] + 0.09}

    va = mod("va", str(ROOT / "scripts/check-voice-align.py"))
    stt_key = env_key()

    def split_of(audio):
        """🔴 «가장 긴 무음 = 문장 경계» 휴리스틱은 폐기 (2026-08-20 사용자 반려).
        문장 안 쉼이 문장 사이 쉼보다 길면 경계가 밀려 **오프바이원**이 난다 — 마트드러눕기
        완성본이 컷2부터 자막이 한 문장씩 밀린 채 나갔다(STT 대조: 7/13줄 어긋남, 대본
        이탈은 0). 지금은 STT 강제정렬이 문장 자리(초)를 찍고, 그 자리에서 가장 가까운
        무음에 스냅한다. 근처(SNAP)에 무음이 없으면 STT 시각에서 그대로 자른다."""
        # 🔴 **희생 줄이 맨 앞에 하나 더 있다** — 경계는 그만큼 더 필요하고, 정렬도
        #    그 줄을 알아야 자리가 안 밀린다. 마지막에 첫 조각을 버린다.
        _spoken = [PRIME] + [tts_clean(t) for _, t in lines]
        sil, total = collect_silences(audio, len(_spoken) - 1)
        try:
            marks = va.line_starts(stt_key, audio, _spoken)
        except Exception as exc:
            print(f"  ✗ 강제정렬 실패: {exc}", file=sys.stderr)
            return None
        bounds, last = [], 0.0
        for i in range(len(_spoken) - 1):
            e_i = (marks.get(i) or (None, None))[1]
            s_j = (marks.get(i + 1) or (None, None))[0]
            if e_i is None and s_j is None:
                return None
            target = ((e_i + s_j) / 2 if e_i is not None and s_j is not None
                      else s_j if s_j is not None else e_i)
            # 🔴 **경계는 다음 줄이 시작한 뒤로 못 간다** (2026-08-23 실측).
            # 무음 스냅이 `start_j` 를 지나쳐 잡으면 앞 조각에 **다음 문장이 섞인다** —
            # 거짓말 7-1 이 「약해 보일까 봐요」인데 실제로는 「약해 보일까 봐요. 1위」가
            # 들어갔다. 유사도는 0.85 라 정렬 검사도 통과했고(앞부분이 맞으니까)
            # 사용자가 «문장이 2개 섞인다»로 잡아냈다. 상한을 걸어 원천 차단한다.
            _cap = s_j if s_j is not None else None
            cand = [x for x in sil if (x[0] + x[1]) / 2 > last + 0.2
                    and (_cap is None or x[0] <= _cap + 0.02)]
            pick = min(cand, key=lambda x: abs((x[0] + x[1]) / 2 - target)) if cand else None
            if pick is None or abs((pick[0] + pick[1]) / 2 - target) > SNAP:
                t = max(target, last + 0.25)
                if s_j is not None:
                    t = min(t, s_j)          # 같은 이유 — 다음 줄 시작을 넘지 않는다
                # 🔴 **여기서 그냥 자르면 낱말 한가운데가 잘린다** (2026-09-02 실측).
                #    옛 판은 `pick = (t-0.02, t+0.02)` 로 STT 시각에서 곧장 잘랐다. STT
                #    시각은 근사라 «ㅁㅗㅁ|ㅢ» 처럼 음절 안에 떨어진다 — 실측(말안듣3가지이유):
                #      컷10-0 「멈춰야 한다는 생각이」 → 들림 「멈춰야 한다는 생각이 **몸에**」
                #      컷10-1 「**몸의** 속도를 못 따라가요」 → 들림 「**내** 속도를 …」
                #    앞 조각이 「몸」을 먹고 뒤 조각이 그걸 잃었다. 사용자는 이걸
                #    「음성이 겹치고 이상하다」로 듣는다 — 2026-08-23 「문장이 2개 섞이고」와
                #    같은 병의 다른 얼굴이다.
                #    👉 경계가 놓일 수 있는 구간은 **이미 안다**(앞 줄 끝 e_i ~ 다음 줄 시작 s_j).
                #    그 안에서 **제일 조용한 지점**을 찾아 자른다. 무음이 «검출 문턱 아래»가
                #    아니어도 상대적으로 가장 조용한 곳은 항상 있다.
                _lo = max(last + 0.25, (e_i if e_i is not None else t) - 0.05)
                _hi = min(total, (s_j if s_j is not None else t) + 0.05)
                q = quietest(audio, _lo, _hi) if _hi - _lo > 0.06 else None
                if q is not None:
                    t = q
                pick = (max(t - 0.02, 0.0), min(t + 0.02, total))
            bounds.append(pick)
            last = (pick[0] + pick[1]) / 2
        # 희생 줄 조각을 버린다 — 지어낸 말이 있었다면 거기 들어 있다
        return edges_from(bounds, total)[1:]

    def verify_take(audio, segs):
        """세그먼트마다 STT 로 되받아 자막과 대조 — 정렬이 또 밀리면 여기서 걸린다.

        🔴 **«앞부분만 맞는» 조각을 잡는다** (2026-08-23 사용자 지적 「음성이 문장이 2개
        섞이고 그래」). 유사도만 보면 「약해 보일까 봐요」 vs 「약해 보일까 봐요. 1위」가
        0.85 로 통과한다 — 다음 줄이 딸려 들어갔는데도. 그래서 **다음 줄의 첫 낱말이
        들렸는가**를 따로 본다. 정렬 상한(위 split_of)이 원천 차단이고 이건 그물이다.
        🔴 길이비(실측/예측)로는 못 가른다 — 짧은 줄은 정상인데도 2.5배가 나온다
        (「1위는」 예측 0.41초, 실측 1.05초). 실측으로 확인하고 기각한 판정법이다.
        """
        bad = []
        _sil_cache = {}
        for i, (lid, text) in enumerate(lines):
            tmp = out / "_seg-verify.mp3"
            subprocess.run(["ffmpeg", "-y", "-i", str(audio),
                            "-ss", f"{segs[i][0]:.3f}", "-to", f"{segs[i][1]:.3f}",
                            "-c:a", "libmp3lame", "-q:a", "6", str(tmp)],
                           check=True, capture_output=True)
            heard = va.transcribe(stt_key, tmp)
            if va.similarity(text, heard) < va.FAIL:
                bad.append((lid, text, heard))
                continue
            # 🔴 **같은 줄을 두 번 읽었나** — CONTIG 에서도 하드다(소리가 아니라 테이크가 틀렸다).
            if doubled_read(tts_clean(text), heard):
                bad.append((lid, f"{text} ⟨두 번 읽음⟩", heard))
                continue
            # 🔴 **조각 안의 «소리 덩어리»를 따로 듣는다** (2026-09-13 실측 · 동생만좋아하잖아 엄마 한 줄 구간).
            #    정렬이 PRIME 경계를 앞으로 밀어 조각(4.4초)에 희생 줄 「자, 시작할게요」가 통째로 들어갔는데,
            #    STT 는 그걸 빼고 「동생은 애기잖아」 한 번으로 받아써서 유사도·꼬리·다음 줄 검사가 전부 통과했다.
            #    조각 안에 0.25초 넘는 쉼이 있으면 쉼으로 가른 덩어리를 각각 받아쓴다 — 어느 덩어리가 PRIME 과 닮으면
            #    «희생 줄 누출», 둘 이상이 자막 전체와 닮으면 «두 번 읽음». 둘 다 테이크를 버린다(조각으로는 못 고친다).
            _sil = _sil_cache.setdefault(str(audio), silences_of(audio)[0])
            _gaps = [(st, en) for st, en in _sil if st > segs[i][0] + 0.15 and en < segs[i][1] - 0.15 and en - st >= 0.25]
            if _gaps:
                _cuts = [segs[i][0]] + [(st + en) / 2 for st, en in _gaps] + [segs[i][1]]
                _hits, _prime = 0, False
                for _a, _b in zip(_cuts, _cuts[1:]):
                    subprocess.run(["ffmpeg", "-y", "-i", str(audio), "-ss", f"{_a:.3f}", "-to", f"{_b:.3f}",
                                    "-c:a", "libmp3lame", "-q:a", "6", str(tmp)], check=True, capture_output=True)
                    _h = va.transcribe(stt_key, tmp)
                    if va.similarity(text, _h) >= va.FAIL:
                        _hits += 1
                    elif va.similarity(PRIME, _h) >= va.FAIL:
                        _prime = True
                if _prime:
                    bad.append((lid, f"{text} ⟨희생 줄 누출 — 경계가 PRIME 앞으로 밀렸다⟩", heard))
                    continue
                if _hits >= 2:
                    bad.append((lid, f"{text} ⟨두 번 읽음 · 소리 덩어리 {_hits}개가 각각 자막과 닮음⟩", heard))
                    continue
            # 🔴 **꼬리가 잘린 조각을 잡는다** (2026-09-02 실측). 유사도만 보면
            #    「부모님 말을 안 듣는 이유」 vs 들림 「부모님 말을 안 듣는」이 **0.89** 로
            #    통과한다 — 마지막 낱말이 통째로 없는데도. FAIL(0.60)은 «다른 문장»을
            #    잡는 문턱이지 «끝이 없는 문장»을 잡는 문턱이 아니다.
            #    이건 위 «다음 줄이 딸려 들어왔나»의 **거울상**이다: 경계가 앞으로 밀리면
            #    이쪽이 잘리고 뒤 조각이 먹는다. 실측에서 둘이 짝으로 나왔다
            #    (컷10-0 이 「몸에」를 먹고 컷10-1 이 「몸」을 잃었다).
            #    👉 글자 수로 잰다 — 들린 말이 자막의 85% 미만이면 끝이 없어진 것이다.
            _n = lambda s: re.sub(r"[^0-9A-Za-z가-힣]", "", str(s or ""))
            _want, _got = _n(tts_clean(text)), _n(heard)
            if _want and len(_got) < len(_want) * 0.85:
                if CONTIG:
                    print(f"  🔺 {lid} 경계가 앞으로 밀렸다(꼬리 {len(_got)}/{len(_want)}자) — 이어 붙은 조각이라 소리는 그대로, 자막 시각만 흔들린다")
                    continue
                bad.append((lid, f"{text} ⟨꼬리 잘림 {len(_got)}/{len(_want)}자⟩", heard))
                continue
            # 🔴 **다음 줄이 딸려 들어왔나** — 유사도로는 안 걸린다(위 주석).
            #    이 조각을 «자막 + 다음 줄 앞머리» 와 견줘서 그쪽이 더 닮으면 섞인 것이다.
            if i + 1 < len(lines):
                nxt = tts_clean(lines[i + 1][1])[:6]
                if nxt and va.similarity(text + nxt, heard) > va.similarity(text, heard) + 0.05:
                    if CONTIG:
                        print(f"  🔺 {lid} 경계가 뒤로 밀렸다(다음 줄 앞머리 포함) — 이어 붙은 조각이라 소리는 그대로, 자막 시각만 흔들린다")
                        continue
                    bad.append((lid, text + " ⟨+다음 줄⟩", heard))
        (out / "_seg-verify.mp3").unlink(missing_ok=True)
        return bad

    if ext is not None:
        if ext.resolve() != onetake.resolve():
            subprocess.run(["cp", str(ext), str(onetake)], check=True)
        src = "사람 녹음" if a.takes else "외부 테이크"
        print(f"▶ {src} 분할 · {len(lines)}줄 · 화자={speaker} · {ext.name}")
        # 🔴 레벨은 **다시 녹음할 수 있는 경로에서만** 막는다. --import-audio 는 이미
        #    사람이 승인한 파일이라 하드 실패로 세우면 승인을 뒤집는 셈이다 → 경고만.
        mean, peak = levels(onetake)
        if mean is None:
            print("  ⚠️ 레벨을 못 쟀다 (ffmpeg volumedetect) — 귀로 확인해라")
        else:
            print(f"  · 레벨 평균 {mean:.1f}dBFS · 최대 {peak:.1f}dBFS")
            if mean < HUMAN_RMS_MIN:
                msg = (f"녹음이 너무 작다 — 평균 {mean:.1f}dBFS (기준 {HUMAN_RMS_MIN}dBFS). "
                       f"마이크를 가까이 두고 다시 녹음해라. 후처리로 올리면 잡음도 같이 올라온다")
                if a.takes:
                    sys.exit(f"❌ {msg}")
                print(f"  ⚠️ {msg}")
            if peak is not None and peak > HUMAN_PEAK_MAX:
                print(f"  ⚠️ 최대 {peak:.1f}dBFS — 클리핑 위험. 입력 게인을 내려라")
        segs = split_of(onetake)
        if segs is None:
            sys.exit("❌ 이 테이크는 정렬·분할할 수 없다")
        sp_take, _at1 = pace_sp(segs, onetake, force=True)   # 사람 테이크는 안 버린다 — 범위 안으로 눌러 쓴다
        for n, over in overflow_of(segs, sp_take, onetake).items():
            print(f"  ⚠️ 컷{n}: 예산 {over:+.1f}초 초과 — S38 이 막을 것이다 (사람이 승인한 테이크라 계속)")
        bad = verify_take(onetake, segs)
        if bad:
            for lid, text, heard in bad:
                print(f"  ✗ {lid} 자막 「{text}」 ≠ 들림 「{heard}」")
            sys.exit(f"❌ 분할해도 자막과 안 맞는 줄 {len(bad)}개 — 이 테이크는 못 쓴다")
    else:
        # 🔴 «예산 통과 + 자막↔음성 1:1» 를 다 만족하는 테이크가 나올 때까지 굴린다 —
        #    줄단위 시절 «짧은 테이크 재굴림»의 편 단위 판. 반쯤 맞는 테이크는 안 쓴다.
        print(f"▶ 원테이크 · {len(lines)}줄 · 화자={speaker}({voice}) · {GMODEL.split('-')[2]} · "
              + (f"말 빠르기 «{PACE['say']}» 목표 {PACE['target']} 글자/초 (다듬은 뒤 atempo ±10% 한 번)"
                 if PACE else f"atempo {SP}") + f" · 최대 {TAKES}회")
        segs = None
        sp_take = SP
        # 🔴 **같은 테이크가 있으면 다시 안 굽는다** (2026-09-13). ADR-0244 는 「자르는 법이
        #    바뀌면 다음 실행이 저절로 다시 자른다」고 적었는데, 코드에는 «있는 테이크를 다시
        #    자르는» 갈래가 없어 지문이 바뀔 때마다 TTS 를 새로 불렀다(낭독이 리롤된다 —
        #    사용자가 「대사 하나 고쳤는데 목소리가 다 바뀐다」로 듣는 자리). 원장의 테이크
        #    지문이 같고 파일이 있으면 그 테이크를 «0번 시도»로 먼저 자른다. 검사(예산·속도·
        #    STT)는 똑같이 받는다 — 떨어지면 그때 새로 굽는다.
        _reuse = False
        try:
            _old = json.loads(ledger_p.read_text(encoding="utf-8"))
            _tid = {str(_old.get(lid, "")).split("|")[4] for lid, _ in lines
                    if len(str(_old.get(lid, "")).split("|")) >= 6}
            _reuse = onetake.exists() and _tid == {take_id}
        except Exception:
            _reuse = False
        for k in range(0 if _reuse else 1, TAKES + 1):
            if k == 0:
                take_p = out / f"_onetake{tag}-try0.wav"
                subprocess.run(["cp", str(onetake), str(take_p)], check=True)
                print(f"  · 테이크 0: 있는 테이크를 다시 자른다 (take={take_id} · TTS 호출 없음)")
                segs_k = split_of(take_p)
            else:
                take_p = out / f"_onetake{tag}-try{k}.wav"   # 🔴 무손실 (ADR-0248)
                if ENGINE == "typecast":
                    # 🔴 문장 단위 텍스트 + 감정 프리셋 + 엔진 타임스탬프 (2026-09-13 · tc_sentences 주석).
                    #    낱말 수가 안 맞아 자리를 못 받으면 옛 경로(희생 줄 PRIME + STT 정렬)로 떨어진다.
                    _ts = synth_typecast_ts(typecast_key(), lines, ECFG, take_p, seed=k)
                    if _ts is None:
                        synth_onetake_typecast(typecast_key(), script, ECFG, take_p, seed=k)
                        segs_k = split_of(take_p)
                    else:
                        segs_k, _tail = _ts
                        _lim = TAIL_MAX_SENT if ECFG.get("mode") == "sentences" else TAIL_MAX
                        if _tail > _lim:
                            print(f"  ✗ 테이크 {k}: 문장 끝음이 {_tail:.2f}초로 끌린다 (상한 {_lim}) — 다시")
                            continue
                else:
                    synth_onetake(env_key(), note, script, voice, take_p, model=GMODEL)
                    segs_k = split_of(take_p)
            if segs_k is None:
                print(f"  ✗ 테이크 {k}: 정렬 실패 — 다시")
                continue
            # 🔴 **속도도 테이크 조건이다** (ADR-0376). 지시로 받은 속도가 목표에서 tol 밖이면
            #    atempo 로 끌어오지 않고 다시 굴린다 — 큰 배속이 바로 그 «이상한 소리»였다.
            sp_k, _at1 = pace_sp(segs_k, take_p)
            if PACE and sp_k is None:
                print(f"  ✗ 테이크 {k}: {probe(take_p):.1f}초 · 속도 {_at1:.2f} 글자/초 — "
                      f"목표 {PACE['target']} 의 ±{int(PACE['tol'] * 100)}% 밖 — 다시")
                continue
            over = overflow_of(segs_k, sp_k, take_p)
            if over:
                print(f"  ✗ 테이크 {k}: {probe(take_p):.1f}초 · 예산 초과 "
                      f"{sum(over.values()):.1f}초 ({', '.join(f'컷{n} +{v}' for n, v in over.items())}) — 다시")
                continue
            _run = rcard_run_of(segs_k, sp_k)
            if _run > cs.RCARD_RUN_MAX:
                print(f"  ✗ 테이크 {k}: {probe(take_p):.1f}초 · 연구 구간 {_run}초 "
                      f"> 상한 {cs.RCARD_RUN_MAX}초 (계약 S66) — 다시")
                continue
            bad = verify_take(take_p, segs_k)
            if bad:
                for lid, text, heard in bad[:3]:
                    print(f"  ✗ 테이크 {k}: {lid} 「{text}」 ≠ 「{heard}」")
                print(f"  ✗ 테이크 {k}: 자막↔음성 불일치 {len(bad)}줄 — 다시")
                continue
            print(f"  · 테이크 {k}: {probe(take_p):.1f}초 · 예산 ✓ · "
                  f"연구 {_run}초 ✓ · 자막↔음성 1:1 ✓"
                  + (f" · 속도 {_at1:.2f} 글자/초 → atempo {sp_k}" if PACE else ""))
            subprocess.run(["mv", str(take_p), str(onetake)], check=True)
            segs = segs_k
            sp_take = sp_k
            break
        for p in out.glob(f"_onetake{tag}-try*.wav"):
            p.unlink()
        if segs is None:
            sys.exit(f"❌ {TAKES}회 안에 «예산+연구 구간+정렬»을 다 만족하는 "
                     f"테이크가 없다 — 자막을 줄이거나 TAKES 를 늘려라 "
                     f"(당김으로 풀지 않는다)")
    print(f"  ✓ 테이크 {probe(onetake):.1f}초 · take={take_id}")

    try:
        ledger = json.loads(ledger_p.read_text(encoding="utf-8"))
    except Exception:
        ledger = {}

    # 🔴 **속도를 «배수»가 아니라 «목표»로 정한다** (2026-08-27 · `meta.speechRate`).
    #
    #    사고: 같은 편 안에서 물건마다 낭독 속도가 갈렸다 — 실측 글자/초
    #        스프레이 7.33 · 접착제 7.46 · 캡슐 5.94 · 음료 5.74
    #    뒤 두 개가 앞 두 개보다 **22% 느려서** 편 후반이 늘어졌고, 사용자는 그걸
    #    「전체적으로 속도가 어때? 더 빠르게 할수잇나」로 물었다. 실제로는 편 평균이
    #    벤치마크 원본(5.96)보다 이미 빨랐다(6.16) — **평균이 아니라 편차가 문제였다.**
    #
    #    편마다 손으로 배수를 적는 방식(`speeds`)으로는 못 잡는다. TTS 는 테이크마다
    #    낭독 속도를 다시 굴리므로(하루 안에 5.74~7.46) 사람이 한 번 고른 배수는 다음
    #    테이크에서 또 어긋난다. 「측정값은 표본이 늘면 다시 재라」와 같은 자리다.
    #
    # 👉 **구운 테이크를 재서 배수를 파생한다.** 테이크는 그대로 쓰므로 **재굽기 0원**.
    #    `meta.speechRate` 가 없으면 예전 그대로다(재고 편 무영향).
    _rate = float((d.get("meta") or {}).get("speechRate") or 0)
    # 🔴 **«엄마 한 마디»만 따로 미는 칸 — `meta.sayRate`(목표 글자/초)**
    #    (2026-10-01 · 사장님 「엄마 어디가 대신할 한 마디에서 너무 말이 빠른데 다른 데랑
    #     속도가 다른가」). 실측으로 사장님 귀가 맞았다 — 같은 자로 세 편을 재니:
    #
    #        EP.25 「이 노래 끝날 때까지 올게.」   7.02 글자/초
    #        EP.26 「갖고 싶구나 하지만 오늘은 안 사.」 5.00
    #        EP.27 「혼자 해도 엄마 안 가.」        5.29
    #
    #    🔴 **테이크 운이 아니었다** — 같은 글을 네 번 다시 굴려도 6.88~7.68 이었고,
    #       끊는 자리(`//`)를 옮겨도 그대로다(그건 화면 줄바꿈이라 TTS 가 안 본다).
    #       **그 엔진이 그 문장을 그 속도로 읽는다.** 쉼 때문도 아니다(−32dB 0.12초
    #       무음이 세 편 다 0.00초).
    #
    #    🔴 **그런데 손잡이가 없었다 — 있는 줄 알았는데 헛돌았다.** `meta.speechRate` 는
    #       바로 아래 `elif _rate and not PACE:` 가 쓰는데, **엄마 한 마디는 `CONTIG`** 라
    #       그 줄에 영영 안 닿는다(위 `if CONTIG:` 에서 갈라진다). 5.15 를 적고 돌려도
    #       로그에 목표 줄이 한 번도 안 찍혔다 — 실패가 아니라 «조용한 통과»다(CLAUDE.md §9).
    #       `cuts[].rate` 는 **컷**의 것이고 엄마 한 마디는 «카드»라 번호가 없다.
    #
    #    👉 그래서 CONTIG 에도 닿는 칸을 둔다. 둘을 지킨다:
    #       ⓐ **목표값이다**(배수가 아니다) — `speechRate` 와 같은 말이라 외울 게 안 늘고,
    #         구운 테이크를 **재서** 배수를 파생하니 테이크마다 흔들리는 낭독 속도가 상쇄된다.
    #       ⓑ **`take_id` 에 안 들어간다** — 자를 때만 걸리니 **재굽기 0원**이고, 값을
    #         조금 바꿔 다시 돌려도 «다른 낭독»이 섞이지 않는다(그래서 비교가 성립한다).
    #    🔺 `speechRate` 를 CONTIG 로 넓히지는 **않았다** — 그러면 같은 편의 아이 구간까지
    #       같이 움직여, 승인된 편의 소리가 조용히 바뀐다(«승인된 표본이 규격이다»).
    _say = float((d.get("meta") or {}).get("sayRate") or 0) if speaker in ("parent", "dad") else 0.0
    SP_EFF = SP
    if PACE:
        # 🔴 pace 경로(ADR-0376): 원속도(1.0)로 자르고, 아래 «둘째 판»이 다듬은 파일을 재서
        #    목표(_rate)로 ±10% **한 번만** 보정한다. sp_take(기대 배율)는 예산 검사에만 썼다.
        _rate = PACE["target"]
        SP_EFF = 1.0
        print(f"  · 말 빠르기 «{PACE['say']}» · 목표 {_rate:.2f} 글자/초 — 원속도로 자르고 다듬은 뒤 한 번 보정")
    if CONTIG:
        # 🔴 이어 붙은 조각은 둘째 판이 없다 — 예산 검사가 정한 배율(기대 보정 · 필요하면 예산 올림)을 그대로 건다.
        #    Typecast(PACE 없음)면 1.0 이다 — tempo 가 속도의 권위.
        SP_EFF = sp_bump[0] or (sp_take if sp_take else 1.0)
        if PACE or ENGINE == "typecast":
            SP_EFF = round(max(0.9, min(1.1, float(SP_EFF))), 3)   # ±10% 는 «보정»의 상한 — 지시·tempo 가 속도를 만든 경로만
        else:
            # 🔴 옛 경로(지시 없음 · base.speed × speeds = 역할 배수)는 배수를 **그대로** 건다 (2026-09-13 23:27 실측:
            #    자라고하면(09-03) 조건으로 되돌린 아이가 이 clamp 에 걸려 1.4 가 아니라 1.1 로 나갔다 — 5.2 글자/초).
            SP_EFF = round(float(SP_EFF), 3)
        print(f"  · 이어 붙은 조각 · 당김 {SP_EFF}" + ("" if PACE or ENGINE == "typecast" else " (역할 배수 그대로)"))
        if _say and not PACE:
            # 🔴 위 `meta.sayRate` 주석 — 구운 테이크를 재서 목표 글자/초로 간다(재굽기 0원).
            _chars = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
            _speech = sum(b - a for a, b in segs)
            if _speech > 0.1 and _chars:
                _at1 = _chars / _speech
                SP_EFF = round(max(0.6, min(1.8, _say / _at1)), 3)
                print(f"  · `meta.sayRate` 목표 {_say:.2f} 글자/초 · 이 테이크는 원속도에서 "
                      f"{_at1:.2f} → atempo **{SP_EFF}** (역할 배수 {SP} 를 갈음)")
                if not 0.6 - 1e-9 <= _say / _at1 <= 1.8 + 1e-9:
                    print("    🔺 상·하한(0.6~1.8)에 걸렸습니다 — 목표를 그대로 못 맞춥니다")
                elif not 0.9 <= SP_EFF <= 1.1:
                    # 🔴 pace 경로가 «보정»에 허락한 폭이 ±10% 다 — 그 밖이면 이건 보정이
                    #    아니라 **늘리기·줄이기**다(WSOLA). 소리가 상할 수 있으니 적어 둔다.
                    print(f"    🔺 {SP_EFF} 는 ±10% 밖입니다 — 느리게 «읽은» 게 아니라 "
                          f"테이크를 늘린 것입니다(엔진이 이 문장을 {_at1:.2f} 로 읽습니다)")
    elif _rate and not PACE:
        _chars = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
        _speech = sum(b - a for a, b in segs)
        if _speech > 0.1 and _chars:
            _at1 = _chars / _speech
            _want = _rate / _at1
            # atempo 는 0.5~2.0 만 받고, 1.8 위는 «기계 소리»가 들리기 시작한다(안전선)
            SP_EFF = round(max(0.6, min(1.8, _want)), 3)
            print(f"  · 목표 {_rate:.2f} 글자/초 · 이 테이크는 원속도에서 {_at1:.2f} "
                  f"→ atempo **{SP_EFF}** (역할 배수 {SP} 를 갈음)")
            if _want > 1.8 + 1e-9 or _want < 0.6 - 1e-9:
                print(f"    🔺 상·하한(0.6~1.8)에 걸렸습니다 — 목표({_want:.3f})를 "
                      f"그대로 못 맞춥니다")

    # 🔴 **게인은 테이크 하나당 한 번 잰다** (2026-09-02 · ADR-0183). 줄마다 따로 재면
    #    조용한 줄이 올라가고 큰 줄이 내려가 **한 사람이 줄마다 다른 크기로** 말한다 —
    #    원테이크가 없애려던 바로 그 병이다(ADR-0039). 그래서 통짜로 재고 통짜로 건다.
    NG, _lufs, _tp = norm_gain(onetake)
    if NG:
        print(f"  🔊 음량 {_lufs:.1f} LUFS · 트루피크 {_tp:+.1f} dBFS "
              f"→ 게인 {NG:+.2f} dB (목표 {LUFS_TARGET} LUFS · 천장 {TP_CEIL} dBFS)")
    else:
        print(f"  🔊 음량 {_lufs} LUFS · 트루피크 {_tp} dBFS — 손댈 것 없음")

    warn = 0
    clicks_left = []
    if CONTIG:
        write_contig_lines(out, onetake, segs, lines, SP_EFF, PS, NG, voice, take_id, ledger, ledger_p, all_lids,
                           cap=pause_cap[0][0], intra_cap=pause_cap[0][1], va=va, stt_key=stt_key)
        return
    for i, (lid, text) in enumerate(lines):
        seg = out / f"v-{lid}.mp3"
        # 🔴 당김은 **여기서** 건다 (위 synth 주석). 자를 자리는 원속도 기준이고,
        #    잘라낸 줄만 SP 로 압축한다 — 정렬 정확도와 빠른 말투를 둘 다 얻는다.
        # 🔴 `-ss/-t` 를 **`-i` 앞**에 둔다 = 입력 탐색. 뒤에 두면 «출력» 옵션이라
        #    atempo 가 먼저 걸리고 그 압축된 타임라인에 자를 자리를 대게 된다 —
        #    segs 는 원속도 자리라 뒤로 갈수록 어긋나고, 끝쪽 줄은 **빈 파일**이 나온다
        #    (실측: 말안듣 v-9-0 이 0바이트로 나와 ffprobe 가 죽었다).
        # 🔴 **줄 끝 죽은 시간을 잘라낸다** (2026-08-26 · 사용자 「자막과 실제 음성이 동시에
        #    넘어가지 않아」). 실측이 근거다: 울컥편 자막 칸(voSec)이 실제 mp3 보다 매 줄
        #    최대 0.40초 길었고(26개 간격 중 9개가 상한 0.40 에 붙어 있었다) 합이 6.35초였다.
        #    말이 끝나고도 자막이 0.4초 더 떠 있으니 «음성이 끊긴다»로 들린다.
        #    원인: 우리가 프롬프트로 「줄이 바뀔 때마다 반드시 쉬어라」를 시킨다(무음 경계로
        #    잘라야 하니까). 그 무음이 줄 조각의 **꼬리로 따라 들어오고**, fit-to-voice 가
        #    그걸 실측해 자막 칸으로 삼는다. 자기가 만든 무음을 자기가 칸으로 재는 셈이다.
        #    👉 조각을 자른 뒤 **앞뒤 무음만** 깎는다. 말소리는 손대지 않는다 —
        #    가운데 쉼(문장 안 호흡)은 남겨야 낭독이 안 뭉개진다.
        _a, _b = segs[i]
        # 🔴 **머리·꼬리만** 다듬는다 (2026-09-13 · 위 상수 주석 ③④). 옛 `stop_periods=-1`
        #    은 가운데 무음도 먹었다. 꼬리는 `areverse` 로 뒤집어 같은 «머리 다듬기»를 건다.
        #    `start_silence` 가 첫소리 앞 무음을 그만큼 남긴다 — 페이드가 말이 아니라 무음 위에
        #    놓인다. 가운데 쉼(문장 안 호흡·말줄임)은 이제 정말로 손대지 않는다.
        _trim = (f"silenceremove=start_periods=1:start_duration=0:start_threshold=-32dB"
                 f":start_silence={KEEP_HEAD}:detection=peak,areverse,"
                 f"silenceremove=start_periods=1:start_duration=0:start_threshold=-32dB"
                 f":start_silence={KEEP_TAIL}:detection=peak,areverse")
        # 🔴 피치 시프트 (pitch_of · ADR-0129): asetrate 가 피치×PS 와 함께 속도도 ×PS
        #    하므로 atempo 를 PS 로 나눠 **길이를 되돌린다** — 자막 칸·예산·계약이 안 움직인다.
        if PS != 1.0:
            _spd = f"asetrate={int(24000 * PS)},aresample=24000,atempo={SP_EFF / PS:.4f}"
        else:
            _spd = f"atempo={SP_EFF}"
        # 🔴 클릭 제거가 **맨 앞**이다 (위 상수 주석 ①) — atempo(WSOLA) 뒤에 두면 스파이크가
        #    번져 못 잡고, 다듬기 앞에 두어야 무음 속 클릭이 «소리»로 안 센다.
        # 🔴 게인은 **맨 뒤**에 건다. 앞에 걸면 `silenceremove` 의 −32dB 문턱이 게인만큼
        #    같이 움직여 **자르는 동작까지 바뀐다** — 레벨만 고치려던 변경이 조용히
        #    무음 트리밍을 바꾸는 셈이다. 맨 뒤면 이 변경이 바꾸는 건 크기 하나뿐이다.
        _chain = f"{DECLICK},{_trim},{_spd}" + (f",volume={NG:.2f}dB" if NG else "")
        # 🔴 여기도 **무손실 WAV** 로 받는다 (ADR-0248) — 뒤에 군더더기 제거·페이드·속도 보정이
        #    더 걸리므로, 여기서 MP3 로 구우면 그 처리가 손실 위에 손실을 얹는다.
        #    MP3 로 굽는 자리는 **맨 끝 한 곳**이다.
        _segw = seg.with_suffix(".wav")
        subprocess.run(["ffmpeg", "-y", "-ss", f"{_a:.3f}", "-t", f"{_b - _a:.3f}",
                        "-i", str(onetake), "-filter:a", _chain,
                        "-c:a", "pcm_s16le", str(_segw)],
                       check=True, capture_output=True)
        # ② 군더더기 — 페이드 **전에** 뗀다. 뗀 자리가 새 머리(꼬리)라 그 위에 페이드가 놓여야
        #    한다(옛 판은 페이드 뒤에 떼어 새 머리가 맨살이었다). STT 가 «말이었다»면 안 뗀다.
        for _where, _at in drop_edge_blobs(_segw, text, va, stt_key, out):
            print(f"  \u2702\ufe0e {_where} 군더더기 제거 {_at:.2f}초 ({_segw.name} · STT 검증)")
        # ③ **경계 페이드** (ADR-0244) — 자른 자리의 파형이 0 이 아니면 거기서 클릭이 난다.
        #    🔺 영교차 스냅은 안 쓴다: 리샘플·atempo 뒤에 «정확한 0»이 없어 자주 빗나간다.
        #    `asetpts` 가 **꼭** 앞에 와야 한다 — 앞 단계가 타임스탬프를 0 으로 안 돌려놓으면
        #    `st=0` 페이드가 «이미 지나간» 시각을 가리켜 아무 일도 안 한다(2026-09-03 실측).
        #    끝 페이드는 길이를 미리 모르므로 `areverse` 로 건다.
        _fade = (f"asetpts=N/SR/TB,afade=t=in:st=0:d={BOUNDARY_FADE},"
                 f"areverse,afade=t=in:st=0:d={END_FADE},areverse")
        _tmpw = seg.with_suffix(".fade.wav")
        subprocess.run(["ffmpeg", "-y", "-i", str(_segw), "-filter:a", _fade,
                        "-c:a", "pcm_s16le", str(_tmpw)], check=True, capture_output=True)
        os.replace(_tmpw, _segw)
        # ④ **잰다** — 스파이크가 남았으면 이 줄은 안 나간다(루프 뒤에서 멈춘다)
        _x, _sr = read_wav(_segw)
        _hits = impulse_clicks(_x, _sr) if _x else []
        if _hits:
            clicks_left.append((lid, _hits[:3]))
        subprocess.run(["ffmpeg", "-y", "-i", str(_segw), "-c:a", "libmp3lame",
                        "-q:a", "2", str(seg)], check=True, capture_output=True)
        sec = probe(seg)
        # 이상치 경고만 — 판정은 사람 귀가 한다. maxsec 은 줄단위 회귀(gen-voice.sh)와 동일
        maxsec = cs.cap_width(text) * 0.22 + 1.2
        flag = ""
        if sec > maxsec * 1.6 or sec < 0.35:
            flag = "  ⚠️ 길이 이상 — 경계가 밀렸을 수 있다. 들어보고 판단"
            warn += 1
        print(f"  · v-{lid:5s} {sec:4.1f}초 (자막폭 기대 ≤{maxsec:.1f}){flag}  「{text[:16]}」")
        # 🔴 원장 마지막 칸은 언제나 자막이다 (ship-check ②-2 계약)
        ledger[lid] = f"ONETAKE|{voice}|{SP_EFF}|{CUT_RECIPE}|{take_id}|{text}"
    # 🔴 **클릭이 남은 줄이 있으면 여기서 멈춘다** (2026-09-13 · 위 상수 주석). 「앞으로 이런
    #    문제 없도록」은 지시가 아니라 **게이트**로만 지켜진다 — 귀로 세 번 신고받은 뒤에 심었다.
    #    원장은 안 쓴다(다음 실행이 다시 자른다). 귀로 확인했고 넘기려면 VOICE_CLICK_OK=1.
    if clicks_left and not os.environ.get("VOICE_CLICK_OK"):
        for _lid, _h in clicks_left:
            print(f"  ✗ v-{_lid}: 임펄스 클릭이 남았다 {_h}")
        sys.exit(f"❌ 줄 파일 {len(clicks_left)}개에 클릭이 남았다 — 테이크를 다시 굴리거나(TAKES) "
                 f"귀로 확인한 뒤 VOICE_CLICK_OK=1 로 넘겨라")
    # 이번 편에 없는 옛 줄 엔트리는 지운다 — 남기면 --changed 류가 유령 줄을 본다.
    # 🔴 **편 전체의 줄**로 지운다 (ADR-0047). 구간이 «자기 줄»만 남기면 뒤 구간이
    #    앞 구간 엔트리를 지워서 원장이 마지막 구간만 남는다 — ship-check 가 무너진다.
    keep = all_lids
    ledger = {k: v for k, v in ledger.items() if k in keep}
    ledger_p.write_text(json.dumps(ledger, ensure_ascii=False, indent=2), encoding="utf-8")

    SP_FINAL = SP_EFF
    # 🔴 **재서 한 번 보정한다** (2026-08-27). 위 `_at1` 은 조각을 «다듬기 전» 길이로
    #    잰 값인데, 실제 줄 파일은 앞뒤 무음을 깎으므로 최종 속도가 그보다 빠르다.
    #    실측: 목표 7.25 로 걸었더니 결과가 **7.56**(4% 초과)이었다. 사용자는 견본을
    #    «다듬은 파일»로 들었으므로 그 자가 진실이다 — 결과를 재서 줄 파일을 한 번 더 민다.
    #    두 번째 atempo 는 1.0 근처(±5%)라 소리에 자국이 안 남는다.
    if _rate:
        _c = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
        _d = sum(probe(out / f"v-{lid}.mp3") for lid, _ in lines)
        _got = (_c / _d) if _d > 0.1 else 0.0
        if _got and abs(_got - _rate) / _rate > 0.02:
            _fix = round(max(0.9, min(1.1, _got / _rate)), 4)   # 느리게(=나누기) 또는 빠르게
            print(f"  · 실측 {_got:.2f} 글자/초 → 목표 {_rate:.2f} 로 {1/_fix:.3f} 배 보정")
            for lid, _t in lines:
                _p = out / f"v-{lid}.mp3"
                # 🔴 **무손실 원본에서 다시 굽는다** (2026-09-03 · ADR-0248).
                #    전에는 이미 MP3 인 `_p` 를 읽어 atempo 를 걸고 또 MP3 로 구웠다 —
                #    손실 위에 손실이고, 그 사이에 WSOLA 가 한 번 더 돌았다.
                #    줄 자르기가 남겨 둔 `.wav` 가 있으면 그걸 원본으로 쓴다.
                _src = out / f"v-{lid}.wav"
                _tmp = out / f".fix-{lid}.mp3"
                subprocess.run(["ffmpeg", "-y", "-i", str(_src if _src.exists() else _p),
                                "-filter:a", f"atempo={1/_fix:.4f}",
                                "-c:a", "libmp3lame", "-q:a", "2",
                                str(_tmp)], check=True, capture_output=True)
                os.replace(_tmp, _p)
                ledger[lid] = ledger[lid].replace(f"|{SP_EFF}|", f"|{round(SP_EFF/_fix,3)}|", 1)
            SP_FINAL = round(SP_EFF / _fix, 3)
            # 🔴 원장을 **다시 쓴다** — 위에서 한 번 썼는데 여기서 속도 칸을 고쳤다. 안 쓰면
            #    디스크의 원장은 보정 전 속도라 회귀표(speech-rate --measure)가 틀린 키로 잰다
            #    (2026-09-13 발견 · 그전엔 조용히 틀려 있었다).
            ledger_p.write_text(json.dumps(ledger, ensure_ascii=False, indent=2), encoding="utf-8")
            _d2 = sum(probe(out / f"v-{lid}.mp3") for lid, _ in lines)
            print(f"    → {_c/_d2:.2f} 글자/초")
        elif _got:
            print(f"  · 실측 {_got:.2f} 글자/초 — 목표 {_rate:.2f} 의 2% 안입니다")

    # 🔴 **쉼 기록(.gaps.json)** — `fit-to-voice.py` 가 읽는다 (ADR-0057).
    #    「쉼은 상수가 아니라 «화자가 실제로 쉰 만큼»이다」. 줄 사이 무음을 원속도로 재고
    #    당김(SP)으로 나눠 **최종 타임라인 기준**으로 남긴다.
    #    🔴 이 블록이 없으면 `fit-to-voice` 는 예외를 먹고 상수 GAP 으로 **조용히**
    #       떨어진다 — 안 터지고 기능만 죽는다. 2026-08-25 병합에서 실제로 한 번 사라졌다.
    #    🔴 구간(화자)마다 부르므로 **덮어쓰지 말고 갱신**한다 — 통째로 쓰면 마지막
    #       구간 줄만 남고 앞 구간 쉼이 사라진다(원장 `keep = all_lids` 와 같은 이유).
    _gaps = {}
    for i, (lid, _t) in enumerate(lines):
        if i + 1 < len(lines):
            _raw = max(0.0, segs[i + 1][0] - segs[i][1])
            _gaps[lid] = round(_raw / SP_FINAL, 3)   # 🔴 둘째 판까지 거친 최종 속도
    _gp = out / ".gaps.json"
    try:
        _old_g = json.loads(_gp.read_text(encoding="utf-8"))
    except Exception:
        _old_g = {}
    _old_g = {k: v for k, v in _old_g.items() if k in keep}
    _old_g.update(_gaps)
    _gp.write_text(json.dumps(_old_g, ensure_ascii=False, indent=1), encoding="utf-8")
    # 🔴 중간 WAV 를 치운다 (ADR-0248). 무손실은 «사슬을 잇는 동안»만 필요하고,
    #    남겨 두면 편당 수십 MB 가 쌓인다. 최종 산출물은 `v-*.mp3` 하나다.
    #    🔴 **원테이크는 안 지운다** — 그건 TTS 호출의 산물이라 다시 만들면 돈이고,
    #       줄을 다시 자를 때(경계 조정·재분할) 그 파일이 원본이다. 지우는 건 줄 조각뿐이다.
    for _w in out.glob("v-*.wav"):
        _w.unlink()
    print(f"✅ {len(lines)}줄 분할 · 원장 갱신{f' · ⚠️ {warn}건 확인 필요' if warn else ''}")


def write_contig_lines(out, onetake, segs, lines, sp_eff, ps, ng, voice, take_id, ledger, ledger_p, all_lids,
                       cap=PAUSE_CAPS[0], intra_cap=None, va=None, stt_key=None):
    """한 화자 구간을 **통째로** 처리하고 격자 시각에서 연속으로 잘라 줄 파일을 낸다 (CONTIG · 위 상수 주석).

    처리 사슬(구간 한 번): adeclick → (피치) → atempo → 게인. 그다음 조각: 이음새 3ms 페이드,
    구간 머리 15ms · 꼬리 50ms 페이드, 클릭 게이트, MP3. 원장·쉼·연속 표(.contig.json)를 쓴다."""
    sil, total = silences_of(onetake)
    a0, bN = segs[0][0], segs[-1][1]
    head = max((en for st, en in sil if st <= a0 + 0.02 and en > a0), default=a0)
    tail = min((st for st, en in sil if en >= bN - 0.02 and st < bN), default=bN)
    run_start = max(a0, head - KEEP_HEAD)
    run_end = min(bN, tail + KEEP_TAIL_RUN)
    tail_keep = max(0.0, run_end - tail)                 # 실제로 남긴 꼬리 무음(원속도)
    _mids0 = [(segs[i][1] + segs[i + 1][0]) / 2 for i in range(len(segs) - 1)]
    keep, removed = run_intervals(sil, run_start, run_end, cap, _mids0, intra_cap)
    mids = [mapped_time(m, removed) for m in _mids0]
    run_end_m = mapped_time(run_end, removed)
    # 🔴 조각 가장자리는 **구간 시작(run_start)** 기준이다 — 이어 붙인 run 파일의 0초가 run_start 다.
    #    0.0 을 넘겼더니 첫 조각이 테이크 머리(희생 줄)만큼 길어져 S38 이 반려했다(동생 컷1 4.63초 실측).
    edges = slice_edges(mids, run_start, run_end_m, sp_eff)
    if removed:
        print(f"  · 무음 {len(removed)}곳을 깎았다 (줄 사이 {cap}초" + (f" · 줄 안 {intra_cap}초" if intra_cap else "")
              + f" · −{sum(b - a for a, b in removed):.2f}초 · 무음 안에서만)")
    # ① 구간 통째 처리 — 남길 구간들을 이어 붙이고(무음만 걷어냄) → 클릭·당김·게인 → 격자 길이로 패딩
    run = out / f"_run-{lines[0][0]}.wav"
    if ps != 1.0:
        _spd = f"asetrate={int(24000 * ps)},aresample=24000,atempo={sp_eff / ps:.4f}"
    else:
        _spd = f"atempo={sp_eff}"
    _sel = "".join(f"[0:a]atrim=start={a:.4f}:end={b:.4f},asetpts=N/SR/TB[k{i}];" for i, (a, b) in enumerate(keep))
    _cat = "".join(f"[k{i}]" for i in range(len(keep))) + f"concat=n={len(keep)}:v=0:a=1,"
    chain = f"{_sel}{_cat}{DECLICK},{_spd}" + (f",volume={ng:.2f}dB" if ng else "") + f",apad=whole_dur={edges[-1]:.3f}[o]"
    subprocess.run(["ffmpeg", "-y", "-i", str(onetake), "-filter_complex", chain, "-map", "[o]",
                    "-c:a", "pcm_s16le", str(run)], check=True, capture_output=True)
    clicks_left, made = [], []
    n = len(lines)
    for i, (lid, text) in enumerate(lines):
        a, b = edges[i], edges[i + 1]
        seg = out / f"v-{lid}.mp3"
        segw = seg.with_suffix(".wav")
        fin = BOUNDARY_FADE if i == 0 else INNER_FADE
        fout = END_FADE if i == n - 1 else INNER_FADE
        fade = (f"asetpts=N/SR/TB,afade=t=in:st=0:d={fin},areverse,afade=t=in:st=0:d={fout},areverse")
        subprocess.run(["ffmpeg", "-y", "-ss", f"{a:.3f}", "-t", f"{b - a:.3f}", "-i", str(run), "-filter:a", fade,
                        "-c:a", "pcm_s16le", str(segw)], check=True, capture_output=True)
        if i == 0 and va is not None:
            # 🔴 구간 머리에 희생 줄(PRIME) 꼬리가 붙어 올 수 있다(「…할게요」의 「요」 → 「대요」로 들림 ·
            #    소리친밤 실측). 무음이 없어 run_start 가 그 꼬리를 못 떼면 STT 로 검증해 뗀다.
            #    길이가 줄면 이 조각의 자리도 같이 줄인다(격자 유지).
            _before = probe(segw)
            for _where, _at in drop_edge_blobs(segw, text, va, stt_key, out):
                print(f"  \u2702\ufe0e 구간 머리 군더더기 제거 {_at:.2f}초 (v-{lid} · STT 검증)")
            _after = probe(segw)
            if _after < _before - 0.005:
                _pad = round(math.ceil(_after * FPS - 1e-6) / FPS, 3)
                subprocess.run(["ffmpeg", "-y", "-i", str(segw), "-filter:a", f"apad=whole_dur={_pad:.3f}",
                                "-c:a", "pcm_s16le", str(segw.with_suffix(".p.wav"))], check=True, capture_output=True)
                os.replace(segw.with_suffix(".p.wav"), segw)
                b = a + _pad
        x, sr = read_wav(segw)
        hits = impulse_clicks(x, sr) if x else []
        if hits:
            clicks_left.append((lid, hits[:3]))
        subprocess.run(["ffmpeg", "-y", "-i", str(segw), "-c:a", "libmp3lame", "-q:a", "2", str(seg)],
                       check=True, capture_output=True)
        segw.unlink(missing_ok=True)
        made.append((lid, round(b - a, 3)))
        print(f"  · v-{lid:5s} {b - a:4.2f}초 (이어짐)  「{text[:16]}」")
        ledger[lid] = f"ONETAKE|{voice}|{sp_eff}|{CUT_RECIPE}|{take_id}|{text}"
    run.unlink(missing_ok=True)
    if clicks_left and not os.environ.get("VOICE_CLICK_OK"):
        for _lid, _h in clicks_left:
            print(f"  ✗ v-{_lid}: 임펄스 클릭이 남았다 {_h}")
        sys.exit(f"❌ 줄 파일 {len(clicks_left)}개에 클릭이 남았다 — 테이크를 다시 굴리거나(TAKES) "
                 f"귀로 확인한 뒤 VOICE_CLICK_OK=1 로 넘겨라")
    ledger = {k: v for k, v in ledger.items() if k in all_lids}
    ledger_p.write_text(json.dumps(ledger, ensure_ascii=False, indent=2), encoding="utf-8")
    # 쉼 기록 — 구간 안 경계는 0(조각 안에 들어 있다) · 마지막 줄은 남긴 꼬리 무음(전환음 자리)
    _gp = out / ".gaps.json"
    try:
        _g = json.loads(_gp.read_text(encoding="utf-8"))
    except Exception:
        _g = {}
    _g = {k: v for k, v in _g.items() if k in all_lids}
    for i, (lid, _) in enumerate(lines):
        _g[lid] = 0.0 if i < n - 1 else round(tail_keep / sp_eff, 3)
    _gp.write_text(json.dumps(_g, ensure_ascii=False, indent=1), encoding="utf-8")
    # 연속 표 — fit-to-voice 가 이 줄들의 자리를 **파일 길이 그대로** 쓴다(숨·최소자리 없음)
    _cp = out / ".contig.json"
    try:
        _c = json.loads(_cp.read_text(encoding="utf-8"))
    except Exception:
        _c = {}
    _c = {k: v for k, v in _c.items() if k in all_lids}
    _c.update({lid: sec for lid, sec in made})
    _cp.write_text(json.dumps(_c, ensure_ascii=False, indent=1), encoding="utf-8")
    _chars = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
    print(f"✅ {n}줄 이어 붙은 조각 · {edges[-1]:.2f}초 · {_chars / max(edges[-1], 0.1):.2f} 글자/초 · 원장 갱신")


def synth_line_typecast(key, text, cfg, out_wav, prev=None, nxt=None, tempo=None, seed=1):
    """줄 하나를 Typecast 로 굽는다 → 24kHz 모노 WAV. 문맥(prev/next)으로 억양을 잇는다."""
    body = {"voice_id": cfg["voice_id"], "text": text, "model": cfg["model"], "language": "kor",
            "output": {"audio_format": "mp3", "audio_tempo": float(tempo or cfg["tempo"]), "volume": 100},
            "prompt": {"emotion_type": cfg["emotion"]} if cfg["emotion"] == "smart" else {"emotion_preset": cfg["emotion"]},
            "seed": int(seed)}
    if prev:
        body["prompt"]["previous_text"] = prev
    if nxt:
        body["prompt"]["next_text"] = nxt
    for attempt in range(1, TAKES + 1):
        try:
            req = urllib.request.Request("https://api.typecast.ai/v1/text-to-speech", data=json.dumps(body).encode(),
                                         method="POST", headers={"X-API-KEY": key, "Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=120) as r:
                mp3 = r.read()
        except urllib.error.HTTPError as e:
            print(f"  ✗ 시도 {attempt}: typecast HTTP {e.code} {e.read()[:120].decode(errors='replace')}", file=sys.stderr)
            time.sleep(3 * attempt)
            continue
        tmp = out_wav.with_suffix(".tc.mp3")
        tmp.write_bytes(mp3)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(tmp), "-ar", "24000", "-ac", "1",
                        "-c:a", "pcm_s16le", str(out_wav)], check=True)
        tmp.unlink()
        return
    sys.exit(f"❌ typecast 줄 굽기 {TAKES}회 모두 실패: {text!r}")


def bake_lines_typecast(a, d, vd, vmap, folder, lines, speaker, tag, all_lids, cfg):
    """Typecast 는 배우가 고정이라 **줄마다 따로** 굽는다 (2026-09-13 · acting-map engine.typecast.mode=lines).

    ADR-0039 가 줄단위를 버린 이유(«호출마다 낭독이 리롤되어 컷마다 딴 사람»)는 Gemini 의 병이었다.
    Typecast 는 배우·seed 가 고정이라 줄마다 같은 사람이고, 문맥(previous/next_text)이 억양을 잇는다.
    그래서 경계 자르기·STT 분할·군더더기 제거가 **통째로 없다** — 조용히 틀리던 자리 셋이 사라진다.
    남는 것: 속도(pace · 네이티브 tempo 로 맞춘다) · 클립 예산 · 다듬기·페이드·클릭 게이트 · 음량 정규화.
    🔴 «속도를 못 맞추면 tempo 를 올려 다시 굽는다» — atempo 가 아니다(후처리 0 · seed 고정이라 낭독은 같다).
    """
    out = folder / "voice"
    out.mkdir(exist_ok=True)
    ledger_p = out / ".lines.json"
    PACE = vd.pace_of(vmap, speaker)
    voice = f"tc:{cfg['name']}"
    key = typecast_key()
    texts = [t for _, t in lines]
    tempo = float(cfg["tempo"])
    print(f"▶ 줄단위 typecast · {len(lines)}줄 · 화자={speaker} · {cfg['name']} tempo {tempo} · {cfg['model']} · 감정 {cfg['emotion']}"
          + (f" · 목표 {PACE['target']} 글자/초" if PACE else ""))

    def take_ids(tp):
        ids = {}
        for i, (lid, t) in enumerate(lines):
            prev = texts[i - 1] if i else ""
            nxt = texts[i + 1] if i + 1 < len(texts) else ""
            ids[lid] = hashlib.sha1(f"tc|{cfg['voice_id']}|{cfg['model']}|{cfg['emotion']}|{tp}|{prev}|{t}|{nxt}|{NORM_VER}".encode()).hexdigest()[:10]
        return ids

    # 그대로면 안 굽는다 — 원장 지문(속도 칸 제외)이 같고 파일이 있으면
    try:
        old = json.loads(ledger_p.read_text(encoding="utf-8"))
    except Exception:
        old = {}
    cs = mod("cs", str(ROOT / "scripts/check-storyboard.py"))
    _ftv = mod("ftv", str(ROOT / "scripts/fit-to-voice.py"))
    GAP = 0.12
    budget, line_cut = {}, {}
    for c in d.get("cuts", []):
        n_lines = len(vd.lines_of(c))
        for i in range(n_lines):
            line_cut[f"{c['n']}-{i}"] = c["n"]
        _has_clip = (pathlib.Path(folder) / "clips" / f"cut{c['n']}.mp4").exists()
        if c.get("kind") == "scene" and n_lines and _has_clip:
            _clen = probe(pathlib.Path(folder) / "clips" / f"cut{c['n']}.mp4") or cs.CLIP_SEC
            budget[c["n"]] = min(cs.CLIP_SEC - GAP * (n_lines + 1), _clen - float(c.get("clipFrom") or 0))

    def overflow_of_lens(lens):
        """컷별 초과 — fit-to-voice 의 자리 산식(줄마다 max(MIN_SLOT, 길이 + GAP_MIN)) 그대로."""
        per_cut = {}
        for lid, L in lens.items():
            per_cut[line_cut[lid]] = per_cut.get(line_cut[lid], 0.0) + max(_ftv.MIN_SLOT, L + _ftv.GAP_MIN)
        return per_cut, {n: round(v - budget[n], 2) for n, v in per_cut.items() if n in budget and v > budget[n] + 0.09}

    ids0 = take_ids(tempo)
    want = {lid: ledger_sig(f"ONETAKE|{voice}|{tempo}|{CUT_RECIPE}|{ids0[lid]}|{t}") for lid, t in lines}
    if ({k: ledger_sig(old.get(k)) for k in want} == want
            and all((out / f"v-{lid}.mp3").exists() for lid, _ in lines)):
        # 🔴 «그대로»도 예산은 본다 (2026-09-13 실측: 동생만좋아하잖아 컷5 가 S38 에 걸렸는데 원장이
        #    같다고 건너뛰어 같은 파일이 또 나갔다). 클립이 바뀌었거나 산식이 고쳐졌으면 다시 굽는다.
        _pc, _ov = overflow_of_lens({lid: probe(out / f"v-{lid}.mp3") for lid, _ in lines})
        if not _ov:
            print(f"· 줄단위 그대로 (typecast · 대본·배우·tempo 안 바뀜 · 클립 예산 ✓)")
            return
        print(f"· 원장은 같지만 클립 예산 초과 {', '.join(f'컷{n} +{v}' for n, v in _ov.items())} — tempo 를 올려 다시 굽는다")
        tempo = round(min(1.5, tempo * max(_pc[n] / (budget[n] + 0.09) for n in _ov)), 2)

    raws = {}
    for rnd in range(1, 4):
        for i, (lid, t) in enumerate(lines):
            w = out / f"_tc-{lid}.wav"
            synth_line_typecast(key, t, cfg, w, prev=texts[i - 1] if i else None,
                                nxt=texts[i + 1] if i + 1 < len(texts) else None, tempo=tempo)
            raws[lid] = w
        # 다듬은 길이 추정(가장자리 무음 제외 + KEEP) 으로 속도·예산을 잰다
        lens, chars = {}, 0
        for lid, t in lines:
            x, sr = read_wav(raws[lid])
            loud, step = loud_track(x, sr)
            on = next((k for k, v in enumerate(loud) if v), 0)
            off = max((k for k, v in enumerate(loud) if v), default=0)
            lens[lid] = max(0.0, (off + 1 - on) * step / sr) + KEEP_HEAD + KEEP_TAIL
            chars += len(re.sub(r"[^가-힣0-9]", "", t))
        speech = sum(lens.values()) - (KEEP_HEAD + KEEP_TAIL) * len(lines)
        at = chars / speech if speech > 0.1 else 0.0
        # 🔴 예산은 fit-to-voice 의 자리 산식 그대로(overflow_of_lens) — 줄 길이만 더하면 자리(줄 사이 숨
        #    최소 0.04 · 한 줄 최소 0.9초)를 빼먹어 계약 S38 이 굽고 난 뒤에 반려한다(동생 컷5 2.36 > 2.08 실측).
        per_cut, over = overflow_of_lens(lens)
        need = 1.0
        # 🔴 tempo 는 사용자가 고른 값이 권위다(acting-map engine.typecast.tempo · ADR-0380). pace.target 으로
        #    tempo 를 올리는 건 autoTempo 가 켜진 맵에서만 — 클립 예산(아래)은 언제나 본다.
        if cfg.get("autoTempo") and PACE and at and chars >= 12 and abs(PACE["target"] / at - 1.0) > PACE["tol"]:
            need = max(need, PACE["target"] / at)
        if over:
            need = max(need, max((per_cut[n] / (budget[n] + 0.09)) for n in over))
        print(f"  · 라운드 {rnd}: tempo {tempo} · 속도 {at:.2f} 글자/초"
              + (f" · 예산 초과 {', '.join(f'컷{n} +{v}' for n, v in over.items())}" if over else "")
              + (" ✓" if need <= 1.0 + 1e-9 else f" → tempo {round(min(1.5, tempo * need), 2)} 로 다시"))
        if need <= 1.0 + 1e-9:
            break
        new_tempo = round(min(1.5, tempo * need), 2)
        if new_tempo <= tempo + 1e-9:
            print(f"  ⚠️ tempo 상한(1.5)에서도 못 맞춥니다 — 자막을 줄이거나 클립을 다시 사세요")
            break
        tempo = new_tempo
    else:
        print("  ⚠️ 세 라운드 안에 속도·예산을 다 못 맞췄습니다 — 마지막 라운드로 갑니다")

    # 음량은 화자 통짜로 한 번 (ADR-0183)
    cat = out / f"_tc-cat{tag}.wav"
    subprocess.run(["ffmpeg", "-y", "-v", "error", *sum([["-i", str(raws[lid])] for lid, _ in lines], []),
                    "-filter_complex", "".join(f"[{i}:a]" for i in range(len(lines))) + f"concat=n={len(lines)}:v=0:a=1[o]",
                    "-map", "[o]", "-c:a", "pcm_s16le", str(cat)], check=True)
    NG, _lufs, _tp = norm_gain(cat)
    cat.unlink(missing_ok=True)
    print(f"  🔊 음량 {_lufs} LUFS · 트루피크 {_tp} dBFS → 게인 {NG:+.2f} dB" if NG else f"  🔊 음량 {_lufs} LUFS — 손댈 것 없음")

    ids = take_ids(tempo)
    ledger = old
    clicks_left = []
    _trim = (f"silenceremove=start_periods=1:start_duration=0:start_threshold=-32dB"
             f":start_silence={KEEP_HEAD}:detection=peak,areverse,"
             f"silenceremove=start_periods=1:start_duration=0:start_threshold=-32dB"
             f":start_silence={KEEP_TAIL}:detection=peak,areverse")
    _fade = (f"asetpts=N/SR/TB,afade=t=in:st=0:d={BOUNDARY_FADE},"
             f"areverse,afade=t=in:st=0:d={END_FADE},areverse")
    for lid, text in lines:
        seg = out / f"v-{lid}.mp3"
        segw = seg.with_suffix(".wav")
        chain = f"{DECLICK},{_trim}" + (f",volume={NG:.2f}dB" if NG else "") + f",{_fade}"
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(raws[lid]), "-filter:a", chain,
                        "-c:a", "pcm_s16le", str(segw)], check=True)
        raws[lid].unlink(missing_ok=True)
        x, sr = read_wav(segw)
        hits = impulse_clicks(x, sr) if x else []
        if hits:
            clicks_left.append((lid, hits[:3]))
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(segw), "-c:a", "libmp3lame", "-q:a", "2", str(seg)], check=True)
        segw.unlink(missing_ok=True)
        print(f"  · v-{lid:5s} {probe(seg):4.1f}초  「{text[:16]}」")
        ledger[lid] = f"ONETAKE|{voice}|{tempo}|{CUT_RECIPE}|{ids[lid]}|{text}"
    if clicks_left and not os.environ.get("VOICE_CLICK_OK"):
        for _lid, _h in clicks_left:
            print(f"  ✗ v-{_lid}: 임펄스 클릭이 남았다 {_h}")
        sys.exit(f"❌ 줄 파일 {len(clicks_left)}개에 클릭이 남았다 — VOICE_CLICK_OK=1 로 넘기거나 seed 를 바꿔라")
    ledger = {k: v for k, v in ledger.items() if k in all_lids}
    ledger_p.write_text(json.dumps(ledger, ensure_ascii=False, indent=2), encoding="utf-8")
    # 쉼은 실측이 없다(줄이 따로다) — 이 화자 줄의 옛 쉼 기록을 지워 fit-to-voice 가 기본 GAP 을 쓰게 한다
    _gp = out / ".gaps.json"
    try:
        _g = json.loads(_gp.read_text(encoding="utf-8"))
    except Exception:
        _g = {}
    _g = {k: v for k, v in _g.items() if k in all_lids and k not in {lid for lid, _ in lines}}
    _gp.write_text(json.dumps(_g, ensure_ascii=False, indent=1), encoding="utf-8")
    _d = sum(probe(out / f"v-{lid}.mp3") for lid, _ in lines)
    _c = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for _, t in lines)
    print(f"✅ {len(lines)}줄 typecast · tempo {tempo} · {_c / _d:.2f} 글자/초 · 원장 갱신")


if __name__ == "__main__":
    main()
