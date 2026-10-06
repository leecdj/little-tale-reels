#!/usr/bin/env python3
"""대사 컷을 **우리 목소리로** 굽는다 — Wan 3.0 오디오 구동 (2026-09-24 신설 · 2026-10-06 모델 교체).

🔴 **왜 따로 있나.** `gen-clips.sh`(Kling 3.0)는 모델이 **제 소리와 제 입을 같이** 만든다.
   입은 구조상 맞지만 **목소리를 고를 수가 없다** — 사장님 판정 「찢어지는 고함처럼 들린다」가
   그 자리였다. 반대로 우리 TTS 를 나중에 얹으면 입이 이미 **다른 소리**에 굳어 있어서
   아무리 창을 밀어도 둘째 음절부터 벌어진다(`lipsync-align.py` 가 몇 주 매달린 자리다).

   👉 셋째 길이 있다: **소리를 먼저 주고 굽는다.** 이 모델은 `--audio` 로 받은 파일을
   **한 샘플도 안 바꾸고** 돌려주면서 그 소리로 입을 움직인다. 2026-09-24 실측:

     · 넣은 파일과 돌아온 파일의 무음 지도가 동일 (silencedetect · 5회 전부)
     · 같은 그림·같은 지시에 **소리만 0.7초 뒤로** 밀었더니 입도 같이 밀렸다
       (0.08초 시작 → 0.58초 시작) — 우연이 아니라 구동이다
     · 둥근 소리(「나도 우유병 줘」)는 입술이 오므라들고, 벌어지는 소리(「여기 아파」)는
       입이 네모지게 열린다. 말 사이 **0.12초 쉼에서 입술이 붙는다** — 음소 단위다
     · 값도 싸다: 2초 3크레딧 · 3초 4.5 (Kling 3.0 은 3초 5.25)

🔴 **2026-10-06 에 `wan2_7` → `wan3_0` 으로 갈았다** (사장님 확정 · ADR-0647).
   「앞으로 항상 모든 대사는 wan3_0 + 표정 잠금 이걸로」. 위 2026-09-24 실측(오디오 구동이
   맞다는 증거)은 그대로 유효하다 — **갈린 것은 «어느 오디오 구동 모델인가»뿐이다.**
   🔴 `--start-image` 가 아니라 **`--image`**(image_references)로 넣는다. wan3_0 은 둘 다
   받지만 립싱크가 서는 쪽은 `--image` 다.

🔴 **안 되는 모델은 다시 시험하지 마라** (같은 날 실측):
   `seedance_2_0` · `seedance_2_0_mini` 는 오디오를 «참조»로만 먹고 **제 소리를 새로 만든다**.
   Kling Avatar 2.0 · Sync Lipsync 2 Pro 는 웹 화면에만 있고 CLI 에 없다(모델 93 · 워크플로 22 전수).

🔴 **소리는 클립이 들고 간다** (`cuts[].clipVoice: true`). 합성기는 그 갈래에서 클립 오디오를
   그대로 쓰므로, 영상과 소리가 **한 파일**에 있으면 배치 로직이 둘을 갈라놓을 수가 없다.
   그래서 마지막에 **우리 mp3 를 다시 얹는다** — 돌아온 AAC 가 아니라 원본이 나간다.

🔴 **머리에 무음을 넣지 않는다.** 줄 mp3 의 제 앞머리 무음(≈0.13초)이 곧 합성기가 그 줄을
   놓는 자리라, 뒤로만 채우면(`apad`) 입과 자막이 **구조상** 같은 시각에 선다.

    사용법:  python3 scripts/gen-say-clips.py <편 폴더> [--cut N] [--dry-run]
"""
import argparse
import json
import math
import os
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))


def _load(name, mod):
    import importlib.util
    spec = importlib.util.spec_from_file_location(mod, os.path.join(ROOT, name))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    return m


# 🔴 **줄 사이 숨의 권위는 `fit-to-voice` 다** — 사본을 만들지 않는다 (CLAUDE.md §5).
#    `plan-clips.py` 가 같은 이유로 같은 방식으로 빌려 쓴다.
_ftv = _load("fit-to-voice.py", "_fit_to_voice")

# 🔴 **대사 컷은 `wan3_0` 이다** (2026-10-06 사장님 확정 · ADR-0647).
#    「앞으로 항상 모든 대사는 wan3_0 + 표정 잠금 이걸로 가도록」.
#    한 컷을 두 모델로 나란히 구워 보고 고르셨다(같은 그림 · 같은 mp3 · 같은 프롬프트):
#      · 입 — `wan3_0` 쪽이 **모양이 갈린다**: 다묾 → 크게 벌림 → 「오」로 오므림 → 이가 보임.
#        `wan2_7` 은 벌림·다묾 위주였다.
#      · 표정 — **둘 다** 눈물·올라간 눈썹을 지킨다. 첫 시험에서 wan3_0 이 웃음으로 샜는데
#        그건 모델 탓이 아니라 **잠금 없는 프롬프트를 손으로 쓴 탓**이었다(아래 주석).
#    🔴 값은 같은 자리다 — 3초 10.5크레딧(wan2_7 은 12.5였다).
MODEL = "wan3_0"
MIN_DUR = 2          # wan3_0 하한(2~30초)
WAN_PROMPT_MAX = 4000   # 실측 3,231자 통과 · 문서값은 미확인
TAIL = 0.35          # 말이 끝난 뒤 입이 닫힐 여유
# 🔴 **해상도는 인자로 받는다** (2026-09-30 · 사장님 「1080p 로 다시 굽는다」).
#    모델이 720p 로 내면 716×1284 인데 우리 화면은 1080×1920 이라 **1.5배 확대**된다 —
#    오늘 걷어낸 변환 중 **이것만 공짜로 안 됐다**(나머지는 후처리라 0원이었다).
#    값: 2초에 720p 3크레딧 · 1080p **5크레딧**.
#    🔴 **기본값은 1080p 다** (2026-10-02 사장님 확정 「1080p 로 가고 앞으로 항상 이렇게」).
#       한 컷으로 견줘 보고 정했다 — EP.25 컷2 를 두 해상도로 굽고 실측:
#           720p   716 × 1284   → 화면에 올리려면 **1.51배 확대** (흐려진다)
#           1080p  1076 × 1926  → **속마음 컷(Kling)과 같은 해상도** · 확대 0
#       그 1.51배가 두 가지를 만들고 있었다: ①대사 컷만 흐리다 ②대사 컷만 구도가 달라
#       («위를 얼마나 버리나»를 컷마다 따로 잡아야 했다 · ADR-0607 `v2Anchor`).
#       값 차이는 2초에 **2크레딧**이고, 그걸로 둘이 같이 사라진다.
RES = "1080p"
AR = "9:16"

# 🔴 오디오 잠금 — 「@benchmark_ar」 이 공개한 교정 프롬프트를 우리 쓰임에 맞춰 줄였다.
#    (원문은 씨댄스용이고 노래·번역 조항이 있다. 우리는 한 줄 대사라 그 조항이 없다.)
LOCK = (
    "\n\nUse the attached audio exactly as it is — do not trim, loop, stretch or pitch-shift it, "
    "and add no other sound of any kind: no room tone, no music, no second voice. "
    "The mouth follows that audio phoneme by phoneme with zero delay and zero offset — the lips "
    "round and push forward on rounded vowels, spread or open on open vowels, and come together "
    "on the bilabials. While the audio is silent the lips stay closed. If the visual and the "
    "audio ever disagree, always follow the audio."
    # 🔴 **몸은 계속 살아 있다** (2026-09-24 · EP.15 컷2 실측). 카메라를 잠그고 입만
    #    움직이게 하면, 대본의 `motion` 이 «눈만 든다」처럼 작은 컷에서 몸이 통째로 멈춘다 —
    #    `check-clip-motion` 이 0.4초 정지로 반려했다. Kling 은 제 맘대로 흔들어서 이 자리가
    #    안 났는데, Wan 은 시킨 것만 해서 **지시에 없는 것은 일어나지 않는다.**
    #    👉 연출을 바꾸지 않는다 — 연기 «밑에» 깔리는 미세 동작을 따로 시킨다.
    "\n\nUnderneath that staged action the body stays alive for every frame: quiet breathing "
    "lifts and lowers the chest and shoulders, the head settles by a hair, hair and clothing "
    "shift a little, and the eyes make small natural movements. No frame is ever identical to "
    "the one before it. This micro-movement never replaces, enlarges or repeats the staged "
    "action above — it happens underneath it, and the camera still does not move.")


def sh(*a, **kw):
    return subprocess.run(a, capture_output=True, text=True, **kw)


def dur_of(p):
    r = sh("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p))
    return float(r.stdout.strip() or 0)


def _gaps(path, floor="-45dB"):
    """말이 아닌 구간(무음)의 목록. 없으면 빈 리스트."""
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(path), "-af",
                        f"silencedetect=n={floor}:d=0.08", "-f", "null", "-"],
                       capture_output=True, text=True)
    out, start = [], None
    for line in r.stderr.splitlines():
        if "silence_start:" in line:
            start = float(line.split("silence_start:")[1].split()[0])
        elif "silence_end:" in line and start is not None:
            out.append((start, float(line.split("silence_end:")[1].split()[0]))); start = None
    return out


def _rms_db(path, a, b):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-ss", f"{a:.3f}", "-t", f"{b - a:.3f}",
                        "-i", str(path), "-af", "volumedetect", "-f", "null", "-"],
                       capture_output=True, text=True)
    for line in r.stderr.splitlines():
        if "mean_volume:" in line:
            return float(line.split("mean_volume:")[1].split()[0])
    return None


def _quiet_gap(got, src, slack=12.0):
    """원본의 «말 사이 무음»이 돌아온 파일에서도 그만큼 조용한가.

    🔴 **가장 긴 안쪽 무음 하나만 본다.** 머리·꼬리 무음은 클립 길이가 달라 비교가
       안 되고(뒤로 채운 자리다), 짧은 틈은 창이 말을 물어 늘 시끄럽게 나온다 —
       0.1초짜리 창으로 0.11초 틈을 재면 양쪽 말이 섞여 들어와 «소리가 있다»가 된다.
       그 자리에서 내가 한 번 오판했다(2026-09-24).
    """
    gs = [(a, b) for a, b in _gaps(src) if a > 0.02 and (b - a) >= 0.18]
    if not gs:
        return None
    a, b = max(gs, key=lambda g: g[1] - g[0])
    a, b = a + 0.04, b - 0.04          # 가장자리를 물지 않게 안쪽으로
    s_db, g_db = _rms_db(src, a, b), _rms_db(got, a, b)
    if s_db is None or g_db is None:
        return None
    return (s_db, g_db) if g_db > s_db + slack else None


# 🔴 **문장을 뗄 때 «소수점»에서 멈추지 않는다** (2026-10-02 실측 · ADR-0607 후속).
#    옛 식은 `r"Briskly but softly[^.]*\.\s*"` 였는데 뒤 문장이
#      「Briskly but softly — the line lands within 1.3 seconds.」
#    라서 **「1.」까지만 지우고 「3 seconds.」를 남겼다.** 대사 컷 29개 전부 그랬다 —
#    프롬프트에 엉뚱한 숫자 한 조각이 떠 있었고, 아무것도 실패하지 않았다(§9).
#    👉 마침표 뒤가 **숫자면 문장 끝이 아니다.** 그 한 줄이 이 함수의 전부다.
#    🔺 그리고 **따옴표 안의 마침표**도 문장 끝이 아니다 — 「Korean line: "엄마 어디 가."」
#       에서 `가.` 의 마침표에 멈추면 `" — mouth those syllables…` 가 남는다(실측).
#    🔺 대사는 `?`·`!` 로도 끝난다 — 마침표만 보면 「"…안 돼?" — mouth those syllables」가
#       통째로 남는다(실측 5편).
_SENT_END = re.compile(r"[.?!](?![\d\"\u201d])\s*")


def _drop(p, marker):
    """`marker` 로 시작하는 **문장 하나**를 통째로 뗀다. 없으면 그대로 돌려준다."""
    i = p.find(marker)
    if i < 0:
        return p
    m = _SENT_END.search(p, i + len(marker))
    return (p[:i] + p[m.end():]) if m else p[:i]


def _drop_through(p, marker, inner):
    """`marker` 부터 `inner` 가 든 문장의 **끝**까지 뗀다 — 중간 마침표를 건너뛴다."""
    i = p.find(marker)
    if i < 0:
        return p
    j = p.find(inner, i)
    if j < 0:
        return _drop(p, marker)
    m = _SENT_END.search(p, j + len(inner))
    return (p[:i] + p[m.end():]) if m else p[:i]


# 🔴 **입 대신 «시간대별 연기»를 준다** (2026-10-02 사장님 피드백).
#    입에 대한 글 지시를 다 떼면 모델이 얼굴을 **아무것도 안 하는** 상태로 둘 수 있다.
#    그래서 입이 아닌 것 — 눈·눈썹·턱 — 을 **시간대로** 적는다. 감정 단어는 안 쓴다
#    (「슬프게」는 모델마다 다른 얼굴이 되고, 「눈꺼풀이 반쯤 내려온다」는 한 얼굴이다).
def _acting(folder, n):
    try:
        d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        cut = next(c for c in (d.get("cuts") or []) if int(c.get("n", 0)) == int(n))
        sec = float(cut.get("sec") or 0) or None
    except Exception:
        sec = None
    head = "0.0~0.3s" if not sec else "0.0~%.1fs" % min(0.3, sec * 0.2)
    return (
        "\n\nActing beats, in this order — these are about the eyes, brows and jaw, "
        "never about the mouth shape:\n"
        f"· {head} (before the voice starts): lips together and still, jaw relaxed, "
        "one slow blink, eyes already on whoever is being addressed.\n"
        "· While the voice runs: the brows carry the line — the inner ends lift or draw "
        "together as the sentence turns; the gaze stays on the same point and does not "
        "wander; the chin rises a little on the loudest word.\n"
        "· After the voice stops: lips come together and stay closed, the brows settle "
        "back one notch, and the eyes hold on that same point for the rest of the clip."
    )


def clip_prompt(folder, n):
    """`clip-prompt.py` 가 만든 그 컷의 지시를 가져와 **오디오 구동용으로** 고친다.

    🔴 손대는 곳을 여기 다 적는다 — 조용히 고치면 다음 사람이 두 벌을 관리하게 된다:
      ① `VOICE: …` 한 문장을 뗀다. 목소리는 우리가 파일로 준다(모델이 지어내면 안 된다).
      ② 「for the entire N seconds」→「for the entire clip」. 초가 컷마다 다르다.
      ③ 음절 분해(`Mouth shape per syllable …`)와 속도 지시(`the line lands within …`)를 뗀다.
         소리가 이미 그 둘을 정한다 — 글로 또 정하면 **자가 둘**이 된다(이 레포가 제일 크게
         데인 모양이다). 지시와 소리가 다르면 모델이 어느 쪽을 들을지 우리가 모른다.
    """
    # 🔴 **Kling 의 상한을 물려받지 않는다** — 우리는 `wan3_0` 으로 굽는다 (2026-09-24 · 모델은 ADR-0647).
    #    실측: 3,231자 프롬프트가 여러 번 통과했다. 문서화된 상한은 모르므로 4,000 으로
    #    잡아 둔다 — 넉넉하지만 «무한»은 아니라, 프롬프트가 이상하게 부풀면 그래도 걸린다.
    r = sh(sys.executable, "scripts/clip-prompt.py", folder, "--cut", str(n),
           "--prompt-max", str(WAN_PROMPT_MAX))
    if r.returncode != 0:
        raise SystemExit(f"❌ clip-prompt.py 실패 (컷{n})\n{r.stderr}")
    p = r.stdout.strip()
    if not p:
        raise SystemExit(f"❌ 컷{n} 프롬프트가 비었다")
    # 🔴 **`wan3_0` 은 손질하지 않는다 — 생성기 프롬프트를 그대로 준다** (2026-10-06 · ADR-0653).
    #    아래 ①~⑤ 는 **`wan2_7` 에서 잰 판단**이다(「소리가 이미 정하니 글로 또 정하면
    #    자가 둘이 된다」). 모델을 갈자 그 전제가 안 따라왔다.
    #    실측(2026-10-06 · 같은 그림·같은 mp3·컷1):
    #      · 손질 **안 한** 프롬프트로 구운 판 → 사장님 「이 영상이 좋은 건데」
    #      · 손질 **한** 파이프라인 판      → 사장님 「속도가 다르다」
    #    갈리는 자리는 ③ 이다 — 음절 지도 · 「the line lands within N seconds」(속도) ·
    #    「mouth opens and closes with the syllables」를 떼면 wan3_0 이 **제 박자로** 움직인다.
    # 🔴 **지우지 않고 모델로 가른다** — wan2_7 로 되돌릴 일이 생기면 그 손질이 다시 맞다.
    if MODEL != "wan3_0":
        p = _drop(p, "VOICE:")                                       # ①
        p = re.sub(r"for the entire \d+(?:\.\d+)? seconds", "for the entire clip", p)   # ②
        # ③ 입에 대한 **글 지시**를 전부 뗀다 — 입은 오디오만 따라간다
        p = _drop(p, "Mouth shape per syllable")
        p = _drop(p, "Briskly but softly")
        #    🔺 `Korean line:` 은 **대사 원문을 품고 있어** 보통 문장 자르기로는 못 뗀다 —
        #       「"엄마. 물 주고 자야지."」처럼 **따옴표 안에 마침표**가 있으면 거기서 끊겨
        #       「자야지." — mouth those syllables…」가 남는다(실측 4편).
        #       그래서 «mouth those syllables» 가 든 문장의 **끝**까지를 한 덩어리로 뗀다.
        #       🔺 줄이 둘 이상인 컷은 머리가 「Korean lines in this order:」다 — 둘 다 받는다.
        for _mk in ("Korean lines in this order:", "Korean line:"):
            p = _drop_through(p, _mk, "mouth those syllables")
        #       그 뒤에 「The mouth keeps moving …」 같은 입 문장이 더 붙는 컷이 있다.
        p = _drop(p, "The mouth keeps moving")
        p = re.sub(r"[^.]*?'s mouth opens and closes with the syllables[^.]*\.\s*", "", p)
        # ④ POSE TRAVEL — 끝 그림을 2026-09-17 부터 안 보내므로 «마지막 프레임으로 가라»가
        #    가리키는 것이 없다. 남겨 두면 모델이 없는 목표를 향해 몸을 끌고 간다.
        #    한 문장이 아니라 **문단**이다 — 「POSE TRAVEL … do not hold the opening pose.」
        #    까지가 한 덩어리다. 첫 문장만 떼면 「The hands, arms … travel between them」이 남아
        #    여전히 없는 끝 그림을 가리킨다(실측).
        p = re.sub(r"🔴 POSE TRAVEL.*?do not hold the opening pose\.\s*", "", p, flags=re.S)
        #    같은 이유로 몸 설명의 «끝 프레임» 조항도 뗀다 — 문장은 살리고 그 구절만 걷는다.
        p = p.replace(", travelling from the first frame's pose to the last frame's pose", "")
        p = p.replace("Everything the two frames share", "Everything already in the first frame")
        # ⑤ **한국어 지시 안의 «입» 구절도 뗀다** — 말하는 사람 쪽만. 영어로 안 쓰고 한국어로
        #    썼다고 자가 둘인 건 똑같다. 듣는 사람의 「입이 다물린다」는 **남긴다** —
        #    그건 오디오가 못 정하는 것이고(그 사람은 말을 안 한다) 실제로 필요한 지시다.
        #    실측(EP.25 컷2): 「밀리가 수저를 놓고 몸을 앞으로 내밀며 입을 크게 벌린다」 →
        #    「밀리가 수저를 놓고 몸을 앞으로 내민다」.
        #    사이에 부사가 끼고(「살짝」·「크게」) 피동형도 쓴다(「입이 벌어져」·「입이 열리고」).
        #    그래서 **입 + 0~2 어절 + 벌/열/떼 동사**를 한 패턴으로 본다.
        #    🔺 음절 단위로 적으면 어미를 놓친다 — 「벌리」는 「벌린다」에 안 맞는다(벌·린·다).
        #       그래서 **동사의 첫 음절**만 잡고 뒤는 한글 몇 자로 받는다.
        _MOUTH_V = r"(?:벌|열|떼)[가-힣]{0,3}"
        p = re.sub(r"(?:,\s*)?\s*입(?:을|이)\s*(?:[가-힣]{1,3}\s*){0,2}" + _MOUTH_V
                   + r"(?:\s*말하는\s*모양이\s*된다)?", "", p)
        #    「— 아래턱이 내려가고 아랫니가 살짝 보인다」처럼 입 묘사를 잇는 줄표 구절도 뗀다
        p = re.sub(r"\s*—\s*아래턱이[^.\n]*", "", p)
        #    떼고 남은 어미를 다듬는다 — 「내밀」처럼 끊기면 모델이 문장을 지어낸다
        p = re.sub(r"(내밀|숙이|들|젖히|기울이)\s*\.", r"\1다.", p)
        p = re.sub(r"\s{2,}", " ", p)
    return p.strip() + _acting(folder, n) + LOCK


def build_audio(folder, cut, out, dur):
    """그 컷의 줄 mp3 를 **뒤로만** 채워 clip 길이에 맞춘다."""
    n = cut["n"]
    lines = [pathlib.Path(folder) / "voice" / f"v-{n}-{i}.mp3" for i in range(len(cut.get("vo") or []))]
    missing = [str(p) for p in lines if not p.exists()]
    if missing:
        raise SystemExit(f"❌ 컷{n}: 줄 mp3 가 없다 — {missing}. gen-voice-onetake.py 를 먼저 돌려라")
    # 🔴 **한 컷에 두 줄이면 그 사이 «숨»을 넣어 이어 붙인다** (2026-09-24 · EP.25 컷1).
    #    처음엔 여기서 거부했다 — 숨을 추측하면 입과 자막이 갈리기 때문이다. 이제는
    #    추측하지 않고 **원장을 읽는다**: `voice/.gaps.json` 이 줄마다 «그 줄 뒤 쉼»을
    #    실측으로 들고 있고, 합성기도 같은 값을 쓴다. 자가 하나여야 입이 자막과 맞는다.
    #    🔴 마지막 줄 뒤 숨은 안 넣는다 — 뒤는 `apad` 가 클립 길이까지 채운다.
    gaps = _ftv.gaps_of(folder) or {}
    if len(lines) == 1:
        fc = f"apad=whole_dur={dur}"
        ins = ["-i", str(lines[0])]
    else:
        ins, parts = [], []
        for i, f in enumerate(lines):
            ins += ["-i", str(f)]
            parts.append(f"[{i}:a]")
            g = float(gaps.get(f"{n}-{i}", 0) or 0)
            if i < len(lines) - 1 and g > 0.001:
                ins += ["-f", "lavfi", "-t", f"{g:.3f}", "-i", "anullsrc=r=44100:cl=mono"]
                parts.append(f"[{len(ins)//2 - 1}:a]")
        fc = ("".join(parts) + f"concat=n={len(parts)}:v=0:a=1[c];"
              f"[c]apad=whole_dur={dur}")
    r = sh("ffmpeg", "-v", "error", "-y", *ins,
           *(["-filter_complex", fc, "-map", "[out]"] if False else ["-af", fc] if len(lines) == 1
             else ["-filter_complex", fc]),
           "-t", str(dur), "-ar", "44100", "-ac", "1", "-b:a", "192k", str(out))
    if r.returncode != 0:
        raise SystemExit(f"❌ 컷{n}: 오디오 준비 실패\n{r.stderr}")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int, default=None)
    ap.add_argument("--dry-run", action="store_true", help="굽지 않고 견적·프롬프트만 찍는다")
    ap.add_argument("--resolution", default=RES, choices=("720p", "1080p"),
                    help=f"모델 해상도 (기본 {RES} · 1080p 는 2초에 5크레딧 vs 3)")
    a = ap.parse_args()

    folder = a.folder.rstrip("/")
    d = json.loads((pathlib.Path(folder) / "storyboard.json").read_text(encoding="utf-8"))
    work = pathlib.Path(folder) / "clips"
    work.mkdir(exist_ok=True)

    todo = [c for c in d["cuts"]
            if c.get("voWho") and c.get("kind") == "scene" and not c.get("rcard")
            and (a.cut is None or c.get("n") == a.cut)]
    if not todo:
        print("대사 컷이 없다"); return

    total = 0.0
    for c in todo:
        n = c["n"]
        img = pathlib.Path(folder) / "scenes" / f"cut{n}.png"
        if not img.exists():
            raise SystemExit(f"❌ 컷{n}: {img} 가 없다")
        # 🔴 **`sec` 이 없으면 굽지 않는다** (2026-10-01 신설 · ADR-0583).
        #    옛 판은 `float(c.get("sec") or 0)` 으로 읽어 **0 초**를 그냥 받았다. 그러면
        #    아래 mux 가 `-t 0.000` 으로 돌아 **262바이트짜리 빈 mp4** 가 나온다 —
        #    그런데 **클립은 이미 구워진 뒤**라 크레딧 3은 나갔다(2026-10-01 실측).
        #    터지지도 않는다: 빈 파일이 그대로 합성까지 간다.
        # 🔴 `sec` 은 `fit-to-voice.py` 가 쓴다. 즉 이 거부는 **순서를 못 박는 것**이다:
        #      gen-voice → **fit-to-voice** → gen-say-clips → gen-clips
        #    그 순서를 문서에만 적어 두면 다음 사람이 또 빠뜨린다(CLAUDE.md §9).
        _sec = c.get("sec")
        if _sec is None or float(_sec) <= 0:
            raise SystemExit(
                f"❌ 컷{n}: `cuts[].sec` 이 없다({_sec!r}) — 말 길이를 모르면 **0초짜리**를 "
                f"굽고 크레딧만 나간다(2026-10-01 에 262바이트 mp4 가 그렇게 나왔다).\n"
                f"   👉 먼저: python3 scripts/fit-to-voice.py {folder}\n"
                f"   순서는 gen-voice → **fit-to-voice** → gen-say-clips → gen-clips 다")
        need = float(_sec)
        dur = max(MIN_DUR, math.ceil(need + TAIL))
        aud = build_audio(folder, c, work / f".say-{n}.mp3", dur)
        prompt = clip_prompt(folder, n)

        cost = sh("higgsfield", "generate", "cost", MODEL, "--prompt", prompt,
                  "--image", str(img.resolve()), "--audio", str(aud.resolve()),
                  "--duration", str(dur), "--resolution", a.resolution, "--aspect-ratio", AR)
        cr = cost.stdout.strip().splitlines()[-1] if cost.stdout.strip() else cost.stderr.strip()
        print(f"── 컷{n} · 말 {need}초 → 클립 {dur}초 · {cr} · 프롬프트 {len(prompt)}자")
        try:
            total += float(cr.split()[0])
        except Exception:
            pass
        if a.dry_run:
            continue

        job = sh("higgsfield", "generate", "create", MODEL, "--prompt", prompt,
                 "--image", str(img.resolve()), "--audio", str(aud.resolve()),
                 "--duration", str(dur), "--resolution", a.resolution, "--aspect-ratio", AR)
        jid = (job.stdout.strip().splitlines() or [""])[-1].strip()
        if not re.fullmatch(r"[0-9a-f-]{36}", jid):
            raise SystemExit(f"❌ 컷{n}: 작업을 못 만들었다 — {job.stdout}{job.stderr}")
        print(f"   ▷ {jid} 기다리는 중…")
        w = sh("higgsfield", "generate", "wait", jid)
        url = (w.stdout.strip().splitlines() or [""])[-1].strip()
        if not url.startswith("http"):
            raise SystemExit(f"❌ 컷{n}: 실패 — {w.stdout}{w.stderr}")

        raw = work / f"cut{n}.raw.mp4"
        if sh("curl", "-sL", "-o", str(raw), url).returncode != 0 or not raw.exists():
            raise SystemExit(f"❌ 컷{n}: 내려받기 실패")

        # 🔴 **우리 mp3 를 다시 얹는다.** 돌아온 AAC 는 모델이 다시 인코딩한 것이라
        #    파형이 우리 것과 비트로 같지 않다. 입은 우리 소리로 만들어졌으니 원본을 붙인다.
        out = work / f"cut{n}.mp4"
        r = sh("ffmpeg", "-v", "error", "-y", "-i", str(raw), "-i", str(aud),
               "-map", "0:v:0", "-map", "1:a:0", "-t", f"{need:.3f}",
               "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
               "-c:a", "aac", "-b:a", "192k", str(out))
        if r.returncode != 0:
            raise SystemExit(f"❌ 컷{n}: 소리 얹기 실패\n{r.stderr}")
        # 🔴 **대사 말고 아무 소리도 없어야 한다** (2026-09-24 사장님 지시).
        #    프롬프트로 «다른 소리를 넣지 마라»라고 적어 두는 것은 **부탁이지 보장이 아니다**.
        #    돌려받은 소리를 우리 mp3 와 **재서** 확인한다 — 말 사이 무음이 원본만큼
        #    조용한가. 모델이 방 소리·숨·둘째 목소리를 얹었으면 여기서 걸린다.
        #    (합성기는 클립 소리를 `-an` 으로 버리므로 완성본엔 못 가지만, 그건 합성기의
        #     사정이지 이 단계의 보장이 아니다. 굽는 자리에서 굽는 것을 본다.)
        _q = _quiet_gap(raw, aud)
        if _q is not None:
            print(f"   🔺 컷{n}: 모델이 무음 구간에 소리를 얹었다 — 원본 {_q[0]:.0f}dB "
                  f"vs 돌아온 것 {_q[1]:.0f}dB. 귀로 확인하고 필요하면 다시 구워라")
        print(f"   ✓ {out} · {dur_of(out):.2f}초 (말 {need}초)")
        c["clipVoice"] = True     # 소리는 클립이 들고 간다

    (pathlib.Path(folder) / "storyboard.json").write_text(
        json.dumps(d, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\n합계 {total:g} 크레딧" + (" (견적만)" if a.dry_run else ""))


if __name__ == "__main__":
    main()
