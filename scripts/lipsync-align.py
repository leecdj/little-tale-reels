#!/usr/bin/env python3
"""lipsync-align.py — **입이 우리 소리에 맞게** 대사 컷 클립의 시간을 다시 잰다.

    python3 scripts/lipsync-align.py <편 폴더> [--cut N] [--dry-run]

🔴 **무엇을 푸는가.** `gen-clips.sh` 를 `HF_SOUND=on` 으로 굽으면 Kling 3.0 이 한국어를
   음절대로 말하고 **입이 자기 소리에 맞는다**(2026-09-21 실측: 무음 구간 2.10~2.40초에
   입이 완전히 닫혔다 — wan3_0 를 기각한 그 자를 통과했다). 그런데 합성은 그 소리를 버리고
   **우리 TTS** 를 얹는다. 두 소리의 말 구간이 다르므로, 맞았던 입이 그 순간 어긋난다.

🔴 **그런데 «맞추는» 것이 기본이 아니다 — 재는 것이 기본이다** (2026-09-21 사장님 판정).
   처음엔 토막마다 `setpts` 로 늘려 우리 자리에 앉혔다. 그런데 사장님이 두 판을 나란히 보고
   **손 안 댄 쪽**을 골랐다: 어긋남이 0.1~0.2초뿐이라 눈에 안 띄는데, 0.12초짜리 쉼을
   0.52초로(4.3배) 늘린 자리는 **화면에서 걸렸다.** 얻은 것보다 잃은 것이 컸다.

   👉 그래서 기본은 **재고 판정하는 것**이다. `--sound on` 으로 구운 것 자체가 이미 대부분을
   가져간다. 늘리기(`--retime`)는 **많이 어긋난 컷에만** 손으로 건다. 어느 쪽이든 크레딧 0이다.

🔴 **상수를 박지 않는다 — 매번 잰다.** 설계할 때는 「Kling 이 우리보다 느리다(+12%/+45%)」
   를 전제했는데(EXTERNAL-FACTS 2026-09-14), 2026-09-21 안졸려 컷1 은 **반대**였다:
   마디1 은 우리가 33% 길고 마디2 는 우리가 6% 짧았다. **한 컷 안에서도 방향이 갈린다.**
   그래서 `atempo` 한 번으로는 원리적으로 못 맞추고, 구간마다 따로 재서 따로 맞춰야 한다.

🔴 **왜 silencedetect 를 안 쓰나.** Kling 산출물은 배경 소리가 끝까지 깔려 있어
   `-30dB` 로도 무음이 한 곳도 안 잡힌다(실측). 그래서 **최댓값 기준 상대 문턱**으로
   포락선을 직접 읽는다.

산출:
  clips/cutN.mp4            시간을 맞춘 영상 (소리 없음 — 합성이 우리 TTS 를 얹는다)
  clips/.lipsync-N.json     영수증 — 잰 값·늘린 배수·남은 오차. `ship-check` 가 읽는다.

계약(하네스): 쓰는 쪽 = 이 파일, 읽는 쪽 = `trim-clips.py`(건너뛴다) · `ship-check.sh`.
"""
from __future__ import annotations
import argparse
import json
import math
import os
import pathlib
import struct
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# ── 포락선 문턱 ────────────────────────────────────────────────────
# 🔴 절대 dBFS 가 아니라 **그 클립의 최댓값 대비**다. Kling 은 편마다 음량이 다르고
#    배경 소리도 다르다 — 절대값으로 자르면 어떤 편은 전부 «말», 어떤 편은 전부 «무음»이 된다.
REL_DB = 25.0       # 최댓값보다 이만큼 아래면 «말 아님»
# 🔴 문턱은 **둘 중 높은 쪽**이다 — 최댓값 기준만 쓰면 한 마디의 조용한 앞뒤가 잘린다
#    (2026-09-21 실측: 18dB 로 재니 마디2 가 1.89초 → 1.10초로 깎였고 배수가 1.61 로 튀었다).
#    바닥소음 기준을 같이 둬서, 배경음이 큰 편에서도 «말»이 통째로 번지지 않게 막는다.
FLOOR_DB = 8.0      # 바닥소음보다 이만큼 위여야 «말»
WIN = 0.02          # 포락선 창 (초)
MIN_SPAN = 0.12     # 이보다 짧은 «말»은 잡음으로 버린다
MERGE_GAP = 0.10    # 이보다 짧은 쉼은 한 마디 안의 숨으로 본다
# 🔴 쉼을 이보다 크게 늘리지 않는다 — 늘린 쉼이 화면에서 «멈춘 것»으로 읽힌다(사장님 판정).
#    넘치는 만큼은 **앞 말 구간에서 빌려** 메운다(입이 닫힌 자리라 티가 덜 난다).
GAP_MAX = 2.0
# 🔴 판정선 — 말 구간 경계가 우리 소리와 이만큼 넘게 어긋나면 사람이 본다.
#    2026-09-21 안졸려 컷1 실측 최대 **0.20초**이고 사장님이 그 판을 «좋다»고 했다.
#    그래서 0.20 은 통과여야 한다. 표본이 쌓이면 다시 잰다.
OFF_WARN = 0.25
# 🔴 **늘림비가 이 밖이면 손대지 않는다** (2026-09-23). 1.25 는 «눈에 안 띄는» 폭이다 —
#    2026-09-21 에 사장님이 받아들인 판이 1.0~1.2 자리였고, 2.0 자리는 오늘 반려됐다.
RETIME_MAX_K = 1.40
OFF_FAIL = 0.40

# 🔴 `clipVoice` 컷의 어긋남 판정선 — **표준에서 가져온다** (2026-09-30 · ADR-0534 D4 개정).
#
# 🔴 **첫 판은 «2프레임(0.083초)» 대칭이었고 그건 틀렸다.** 근거를 「업계 통설」이라고만
#    적어 뒀는데, 찾아보니 **진짜 표준이 있고 값이 비대칭이다** —
#    ITU-R BT.1359-1 (1998, 국제전기통신연합 방송 권고):
#      · **탐지 문턱**  +45 ms ~ −125 ms
#      · **수용 문턱**  +90 ms ~ −185 ms
#      · 부호 규약: 원문 *"a positive value indicates that sound is advanced with respect
#        to vision"* — **양수 = 소리가 화면보다 앞선다.**
#
# 🔴 **사람 귀는 «소리가 늦는» 쪽을 훨씬 너그럽게 듣는다** — 선행 45ms 대 지연 125ms 로
#    거의 **3배**다. 천둥이 번개보다 늦게 오는 세상에 살아서 그렇다는 게 통설이지만,
#    우리한테 중요한 건 이유가 아니라 **자를 한 값으로 두면 한쪽이 반드시 틀린다**는 것이다.
#    옛 0.083 은 선행 쪽에 **너무 느슨하고**(45 를 83 으로 봐줬다) 지연 쪽에 **너무 빡빡했다**
#    (125 를 83 으로 죄었다).
#
# 🔴 우리 부호는 ITU 와 같다 — `mouth_lag` 의 양수는 «입이 소리보다 늦다» = 소리가 먼저다.
LIPSYNC_SOUND_AHEAD_MAX = 0.045      # +45 ms — 소리가 앞서는 쪽 (예민하다)
LIPSYNC_SOUND_LATE_MAX = 0.125       # −125 ms — 소리가 늦는 쪽 (너그럽다)
# 🔺 **수용 문턱은 «경고의 경고»로만 쓴다** — 여기를 넘으면 표준이 「평균적인 시청자가
#    거슬린다고 답한 자리」라고 말한다. 반려는 여전히 안 한다(ADR-0534 D4).
LIPSYNC_ACCEPT_AHEAD = 0.090
LIPSYNC_ACCEPT_LATE = 0.185

# 🔴 **입이 몇 배까지 빨라도 되나** (2026-09-30 · ADR-0534 D5).
#    🔺 우리 실측도 표준도 없다. 1.25 는 **이 레포가 이미 쓰던 값**에서 왔다 —
#    `lipsync-align.RETIME_MAX_K` 주석: 「1.25 는 «눈에 안 띄는» 폭이다」(2026-09-23,
#    사장님이 받아들인 판이 1.0~1.2 자리였고 2.0 자리는 반려됐다).
#    🔴 **사장님이 2026-09-30 에 「빠른 게 어색하다」고 판정했다** — `SAY_K` 가 1.0 이 됐고
#    이 문턱도 1.15 로 내려왔다(ADR-0546). 여전히 **경고만** 한다.
# 🔴 **1.25 → 1.15** (2026-09-30 · ADR-0546 D4). 설계가 1.2 에서 **1.0** 으로 내려갔으므로
#    1.25 는 너무 헐렁하다 — 실측에서 **EP.22 컷8 이 1.69배**로 밀린 것을 잡아야 하고,
#    `GAP_MIN` 보정이 말 구간을 조금 먹는 여유는 남겨야 한다.
MOUTH_SPEED_WARN = 1.15


def sh(*a, **kw):
    return subprocess.run(a, capture_output=True, text=True, **kw)


def dur(path) -> float:
    r = sh("ffprobe", "-v", "error", "-show_entries", "format=duration",
           "-of", "csv=p=0", str(path))
    try:
        return float(r.stdout.strip())
    except ValueError:
        return 0.0


def envelope(video: pathlib.Path, sr: int = 16000):
    """클립 소리의 RMS 포락선 → [(초, dB)] · 소리가 없으면 빈 목록."""
    p = subprocess.run(["ffmpeg", "-v", "error", "-i", str(video), "-vn",
                        "-ac", "1", "-ar", str(sr), "-f", "s16le", "-"],
                       capture_output=True)
    raw = p.stdout
    n = len(raw) // 2
    if n == 0:
        return []
    s = struct.unpack(f"<{n}h", raw[:n * 2])
    w = max(1, int(sr * WIN))
    out = []
    for i in range(0, n - w + 1, w):
        seg = s[i:i + w]
        r = math.sqrt(sum(x * x for x in seg) / len(seg))
        out.append((i / sr, 20 * math.log10(r / 32768) if r > 0 else -99.0))
    return out


def spans(env, want: int):
    """포락선 → 말 구간 목록. `want` 마디에 맞춰 **쉼이 짧은 쪽부터** 합친다.

    🔴 구간 수를 억지로 맞추는 이유: 모델이 한 마디 안에서도 숨을 쉰다(실측 — 마디 둘짜리
       컷에서 구간 셋이 나왔다). 줄 수는 대본이 아는 값이므로 그쪽을 믿고 합친다.
    """
    if not env:
        return []
    top = max(db for _, db in env)
    _sorted = sorted(db for _, db in env)
    floor = _sorted[max(0, len(_sorted) // 10)]      # 10 분위 = 바닥소음
    # 🔴 **문턱이 최댓값에 붙으면 안 된다** (짝 시험이 찾았다 · 2026-09-21).
    #    말이 거의 끊기지 않는 클립에서는 10 분위가 **말 안쪽**에 앉는다 — 그러면
    #    `floor + FLOOR_DB` 가 최댓값을 넘어서 **말 구간이 0개**가 된다. 실제 클립엔
    #    무음이 넉넉해서 안 드러났을 뿐이고, 드러났어도 «못 쟀다»로 조용히 끝났을 자리다.
    cut = min(max(top - REL_DB, floor + FLOOR_DB), top - 6.0)
    runs, cur = [], None
    for t, db in env:
        if db >= cut:
            cur = [t, t + WIN] if cur is None else [cur[0], t + WIN]
        elif cur is not None:
            runs.append(cur); cur = None
    if cur is not None:
        runs.append(cur)
    runs = [r for r in runs if r[1] - r[0] >= MIN_SPAN]
    # 짧은 쉼은 한 마디 안의 숨
    merged = []
    for r in runs:
        if merged and r[0] - merged[-1][1] < MERGE_GAP:
            merged[-1][1] = r[1]
        else:
            merged.append(list(r))
    # 아직 많으면 **제일 짧은 쉼부터** 합쳐 줄 수에 맞춘다
    while want and len(merged) > want:
        gaps = [(merged[i + 1][0] - merged[i][1], i) for i in range(len(merged) - 1)]
        _, i = min(gaps)
        merged[i][1] = merged[i + 1][1]
        del merged[i + 1]
    return [tuple(r) for r in merged]


def our_track(d: pathlib.Path, cut: dict, tmp: pathlib.Path):
    """그 컷의 우리 TTS 를 **합성과 같은 순서로** 이어 붙여 하나의 wav 로 만든다.

    🔴 `voSec`(줄 길이)만 보면 안 된다 — 줄 파일 **안에도 쉼이 있다.** 실측(안졸려 컷1):
       우리 마디1 은 0.00~0.45 와 1.00~2.05 두 덩어리이고 그 사이 0.5초가 무음이다.
       줄 단위로 늘리면 그 0.5초 동안 **입이 계속 움직인다** — 고치려던 바로 그 병이다.
    """
    gaps = {}
    g = d / "voice" / ".gaps.json"
    if g.exists():
        gaps = json.loads(g.read_text())
    n = int(cut["n"])
    parts, pre = [], []
    for i in range(len(cut.get("vo") or [])):
        f = d / "voice" / f"v-{n}-{i}.mp3"
        if not f.exists():
            return None
        parts.append(f)
        pre.append(float(gaps.get(f"{n}-{i}") or 0.0))
    if not parts:
        return None
    ins, filt, lab = [], [], []
    for i, f in enumerate(parts):
        ins += ["-i", str(f)]
        if pre[i] > 0:
            filt.append(f"[{i}:a]adelay={int(pre[i]*1000)}|{int(pre[i]*1000)}[p{i}]")
            lab.append(f"[p{i}]")
        else:
            lab.append(f"[{i}:a]")
    filt.append("".join(lab) + f"concat=n={len(parts)}:v=0:a=1[a]")
    r = sh("ffmpeg", "-y", "-v", "error", *ins, "-filter_complex", ";".join(filt),
           "-map", "[a]", "-ac", "1", "-ar", "16000", str(tmp))
    return tmp if r.returncode == 0 else None


def plan(kl, tg, clip_len, cut_sec):
    """토막 계획 — [(클립시작, 클립끝, 목표길이, 라벨)]."""
    segs, prev_k, prev_t = [], 0.0, 0.0
    for i, ((ks, ke), (ts, te)) in enumerate(zip(kl, tg)):
        if ks - prev_k > 1e-3:           # 말 앞의 쉼
            segs.append((prev_k, ks, max(0.0, ts - prev_t), f"쉼{i}"))
        segs.append((ks, ke, te - ts, f"말{i + 1}"))
        prev_k, prev_t = ke, te
    if clip_len - prev_k > 1e-3:          # 꼬리
        segs.append((prev_k, clip_len, max(0.0, cut_sec - prev_t), "꼬리"))
    # 🔴 **꼬리를 뗄 원본이 없으면 마지막 토막을 늘려 컷 길이를 채운다** (2026-09-23 실측).
    #    Kling 이 클립 끝까지 말하면 위 `if` 가 안 걸려서 **산출물이 컷보다 짧게** 나온다 —
    #    반창고 컷2 가 0.92초인데 컷은 1.03초였고, 합성이 「클립이 컷보다 짧습니다」로 죽었다.
    #    컷의 꼬리 침묵(숨)은 우리 음성 쪽 사정이라 Kling 클립엔 대응하는 그림이 없다.
    #    그 몫은 **마지막 그림을 조금 더 붙잡는 것**이 맞다(입은 이미 다물려 있다).
    # 🔺 여기에 «한 프레임 더»를 얹어 봤다가 **걷었다** (2026-09-23): 산출물 길이가 한 치도
    #    안 변했고(1.88 그대로), `ship-check` ③-1 이 이미 **0.05초를 봐준다** — 남은 0.02초는
    #    24fps 격자의 반올림이지 «끝이 잘림»이 아니다. 안 듣는 코드에 근거 주석을 달지 않는다.
    _tot = sum(w for (_a, _b, w, _l) in segs)
    if segs and cut_sec - _tot > 1e-3:
        a_, b_, w_, l_ = segs[-1]
        segs[-1] = (a_, b_, w_ + (cut_sec - _tot), l_)
    return segs


def clamp_gaps(segs):
    """쉼 토막의 배수를 `GAP_MAX` 로 묶고, 남는 시간은 **바로 앞 토막**이 진다.

    🔴 왜: 늘린 쉼은 화면에서 «멈춘 것»으로 읽힌다(2026-09-21 사장님 판정 — 4.3배 자리가
       걸렸다). 입이 닫힌 구간이라 몇 프레임 더 붙는 것은 티가 덜 난다.
    """
    out = list(segs)
    for i, (a_, b_, want, lbl) in enumerate(out):
        src = b_ - a_
        if src <= 1e-3 or not lbl.startswith("쉼"):
            continue
        cap = src * GAP_MAX
        if want > cap and i > 0:
            pa, pb, pw, pl = out[i - 1]
            out[i] = (a_, b_, cap, lbl)
            out[i - 1] = (pa, pb, pw + (want - cap), pl)
    return out


def achieved(segs, tg):
    """늘려 맞춘 «뒤»의 말 구간 경계 어긋남 — 계획에서 그대로 나온다.

    🔴 왜 계산으로 하나: 늘려 맞춘 산출물은 **소리를 떼고** 나가므로(합성이 우리 TTS 를
       얹는다) 거기서 다시 «말»을 잴 수가 없다. 그런데 `plan` 은 토막마다 «목표 길이»를
       들고 있으므로, 그것을 이어 붙인 시각이 곧 나가는 시각이다. 프레임 격자(1/24초)만큼은
       반올림이 남는다.
    """
    t, got = 0.0, []
    for (_a, _b, want, lbl) in segs:
        if lbl.startswith("말"):
            got.append((t, t + want))
        t += want
    offs = []
    for (gs, ge), (ts, te) in zip(got, tg):
        offs += [gs - ts, ge - te]
    return max(abs(x) for x in offs) if offs else 0.0


def build(video, segs, out, fps=24):
    """토막마다 setpts 를 걸어 이어 붙인다. 목표 0초인 토막은 **버린다**(잘라내기)."""
    parts, filt, n = [], [], 0
    for (a, b, want, _lbl) in segs:
        src = b - a
        if src <= 1e-3 or want <= 1e-3:
            continue
        k = want / src
        filt.append(f"[0:v]trim=start={a:.4f}:end={b:.4f},setpts=(PTS-STARTPTS)*{k:.6f}[v{n}]")
        parts.append(f"[v{n}]")
        n += 1
    if not parts:
        return False, "붙일 토막이 없다"
    filt.append("".join(parts) + f"concat=n={n}:v=1:a=0[out]")
    r = sh("ffmpeg", "-y", "-v", "error", "-i", str(video),
           "-filter_complex", ";".join(filt), "-map", "[out]",
           "-r", str(fps), "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
           "-an", "-movflags", "+faststart", str(out))
    return r.returncode == 0, r.stderr.strip()[-400:]


HEAD_BLIP = 0.35        # 이보다 짧고
HEAD_GAP = 0.50         # 뒤에 이만큼 쉬면 — 말이 아니라 «머리의 소리»다


def drop_head_blip(sp):
    """클립 맨 앞의 **말 아닌 소리**를 떼어낸다 (문 닫는 소리 · 인코더 클릭 · 효과음).

    🔴 왜 필요한가 (2026-09-23 실측 · EP.16 컷1): 클립 소리가
       `[(0.00,0.24), (1.04,2.78)]` 인데 우리 줄은 한 마디다. 구간 수를 맞추느라
       둘을 합치면 말의 시작이 **1.04초에서 0.00초로** 끌려가고, 합성이 그 자리부터
       창을 잡아 입이 1초 늦게 열린다. 첫 구간이 **짧고 · 뒤가 길게 비면** 말이 아니다.
    """
    if len(sp) < 2:
        return sp
    (a0, a1), (b0, _) = sp[0], sp[1]
    if (a1 - a0) < HEAD_BLIP and (b0 - a1) >= HEAD_GAP:
        return sp[1:]
    # 🔴 **t=0 에 붙은 아주 짧은 것은 디코더 자국이다** (2026-09-24 실측 · EP.18 컷2).
    #    Kling 오디오는 첫 프레임이 −41dB 로 시작한다 — 그게 0.12초짜리 «말 구간»으로
    #    잡히면 위 규칙(쉼 0.50초)에 안 걸려서 **말이 0.24초 늦게 시작하는 것처럼** 남는다.
    #    맨 앞의 0.15초 이하짜리는 말이 아니다 — 사람이 그 짧게 말하고 쉬지 않는다.
    if a0 < 0.05 and (a1 - a0) <= 0.15:
        return sp[1:]
    return sp


OFFSCREEN_MIN = 10      # 이유가 이보다 짧으면 안 열린다 (빈 값·true 도 마찬가지)


def offscreen_reason(cut):
    """`cuts[].voOffScreen` 의 **이유**를 돌려준다 — 없거나 이유가 아니면 `None`.

    🔴 관용구다(`cuts[].freezeOk`·`meta.overLength`·`check-prompts` P11 과 같은 칸):
       **면제는 조용하지 않다** — 이유를 적어야 열리고, 열린 사실을 화면에 찍는다.
       `true` 나 빈 문자열로는 안 열린다.
    """
    v = cut.get("voOffScreen")
    if isinstance(v, str) and len(v.strip()) >= OFFSCREEN_MIN:
        return v.strip()
    return None


def mouth_curve(clip, fps=24):
    """입 주변의 프레임 차이 곡선 — `mouth_span` 과 같은 창, 값을 그대로 돌려준다."""
    try:
        r = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(clip),
             "-vf", f"crop=iw/3:ih/6:iw/3:ih*0.45,fps={fps},scale=64:-2,boxblur=1:1,"
                    "signalstats,metadata=print:key=lavfi.signalstats.YDIF:file=-",
             "-f", "null", "-"], capture_output=True, text=True, timeout=90).stdout
        return [float(l.strip().split("=")[-1]) for l in r.splitlines() if "YDIF" in l]
    except Exception:
        return []


def _z(v):
    if not v:
        return []
    m = sum(v) / len(v)
    sd = (sum((x - m) ** 2 for x in v) / len(v)) ** 0.5 or 1.0
    return [(x - m) / sd for x in v]


def mouth_lag(clip, ours_wav, room, fps=24, back=0.0):
    """입 움직임 곡선과 우리 목소리 세기 곡선이 **제일 잘 포개지는** 창 시작(초).

    🔴 왜 «시작점 하나»로 안 맞추나 (2026-09-23 사장님 「조금 안 맞는다」):
       입이 열리기 직전에 고개가 먼저 움직이기도 하고, 우리 줄의 첫 자음이 약하기도 하다.
       한 점으로 맞추면 그 오차가 그대로 남는다 — 실측(EP.20 컷1) 시작점 기준 0.522초 대
       곡선 기준 **0.375초**로 3.5프레임 차이였다.
    👉 두 곡선을 표준화해 한 프레임씩 밀어 보고 **상관이 제일 큰 자리**를 고른다.
       한 점이 아니라 말 전체의 리듬이 맞는 자리다. 못 재면 `None`.
    """
    M = _z(mouth_curve(clip, fps))
    if len(M) < 8:
        return None
    try:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(ours_wav),
                              "-ac", "1", "-ar", "16000", "-f", "s16le", "-"],
                             capture_output=True, timeout=90).stdout
        import array as _ar
        a = _ar.array("h"); a.frombytes(raw[:len(raw) // 2 * 2])
        w = 16000 // fps
        V = _z([math.sqrt(sum(x * x for x in a[i:i + w]) / w)
                for i in range(0, len(a) - w, w)])
    except Exception:
        return None
    if len(V) < 4:
        return None
    # 🔴 **뒤로도 찾는다** (2026-09-30 신설 · ADR-0534). 옛 판은 `range(0, …)` 이라
    #    «입이 소리보다 **늦는**» 쪽만 봤다. 그런데 `clip-voice.brisk` 는 영상을 말 1.2배로
    #    당기므로 어긋나면 **입이 앞선다** — 그 자리를 이 함수가 구조상 못 봤다.
    #    대칭으로 본다. `back=0` 이면 옛 동작 그대로다.
    lo = -int(round(back * fps))
    best, best_lag = None, None
    for lag in range(lo, int(round(room * fps)) + 1):
        if lag >= 0:
            seg = M[lag:lag + len(V)]
        else:
            seg = M[:len(V) + lag]
            if len(seg) < len(V) + lag or len(V) + lag < 4:
                continue
            seg = ([0.0] * (-lag)) + seg
        if len(seg) < len(V):
            continue
        c = sum(x * y for x, y in zip(seg, V)) / len(V)
        if best is None or c > best:
            best, best_lag = c, lag
    return None if best_lag is None else best_lag / float(fps)


# 🔴 **자는 «세 번 재서 같은 말을 할 때만» 말한다** (2026-09-30 신설 · ADR-0534 D4 개정).
#
#    근거는 리서치와 실측 둘 다다:
#    · 리서치 — 립싱크 자동 평가의 **표준** 자(SyncNet 계열 LSE-D·LSE-C)도 사람 평가와
#      상관이 제한적이고 **입 크롭 · 화질 · 밝기에 휘둘린다**
#      (`data/trends/2026-09-30-lipsync-research.md` §2).
#    · 실측 — 같은 클립을 24·48·96 fps 로 재니 **최대 125 ms 가 흔들렸다**
#      (EP.22 컷2: 0 / −125 / −31). 수렴하는 컷(EP.22 컷8: −292 / −312 / −312)과
#      **한 표에 나란히 있었다** — 값만 보면 둘을 못 가른다.
#
# 🔴 **그래서 «못 쟀다»를 답으로 인정한다.** 흔들리는 값을 내놓으면 사람이 그걸 믿고
#    없는 문제를 고친다 — 이 레포가 `mouth_span` 주석에 적어 둔 그 사고다
#    (틀린 자를 믿고 영상을 2배로 늘려 슬로모션을 만들었다).
MOUTH_LAG_RATES = (24, 48, 96)
# 세 값의 폭이 24 fps 한 프레임(≈41.7 ms)을 넘으면 «안 맞는다»로 본다.
MOUTH_LAG_SPREAD_MAX = 1.0 / 24


def mouth_lag_stable(clip, ours_wav, room, back=0.0):
    """여러 샘플링 속도로 재서 **셋이 모일 때만** 값을 준다 — 아니면 `None`.

    돌려주는 것: `(초, 잰 값들)` · 못 쟀으면 `(None, 잰 값들)`.
    부르는 쪽이 «왜 못 쟀나»를 화면에 보일 수 있게 원자료를 같이 준다.
    """
    vals = [mouth_lag(clip, ours_wav, room, fps=f, back=back) for f in MOUTH_LAG_RATES]
    got = [v for v in vals if v is not None]
    if len(got) < len(MOUTH_LAG_RATES):
        return None, vals
    if max(got) - min(got) > MOUTH_LAG_SPREAD_MAX:
        return None, vals
    return sorted(got)[len(got) // 2], vals      # 중앙값


def mouth_span(clip):
    """입이 **실제로 움직이는** 구간 (초) — 소리가 아니라 화면으로 잰다.

    🔴 왜 소리로 안 재나 (2026-09-23 실측 · 사장님 파일럿 반려에서 드러났다):
       Kling 산출물은 배경음이 끝까지 깔려 있어 포락선이 0 으로 안 떨어진다. 그러면
       `spans()` 가 **제일 큰 봉우리 하나**만 «말»로 잡는다 — EP.20 컷1 에서 실제 입은
       1.75초를 움직이는데 소리로는 **0.32초**로 잡혔고, 거기서 나온 «2.0배»를 믿고
       `--retime` 이 영상을 2배로 늘려 **슬로모션**을 만들었다. 자가 틀리면 고치는 손이
       망가뜨린다.
    🔴 화면은 안 속는다 — 말하는 컷은 입 주변이 움직이는 유일한 곳이다. 얼굴 가운데
       아래(가로 1/3 · 세로 1/6 · y 45%)만 떼어 프레임 차이를 본다. 배경음도, 음량도
       이 자를 못 흔든다.
    못 재면 `None` 을 돌려준다 — 부르는 쪽이 소리 자로 되돌아간다.
    """
    try:
        r = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(clip),
             "-vf", "crop=iw/3:ih/6:iw/3:ih*0.45,fps=24,scale=64:-2,boxblur=1:1,"
                    "signalstats,metadata=print:key=lavfi.signalstats.YDIF:file=-",
             "-f", "null", "-"], capture_output=True, text=True, timeout=90).stdout
        v = [float(l.strip().split("=")[-1]) for l in r.splitlines() if "YDIF" in l]
    except Exception:
        return None
    if len(v) < 8:
        return None
    pk = max(v)
    if pk <= 0:
        return None
    on = [i for i, x in enumerate(v) if x / pk > 0.18]
    if not on:
        return None
    return on[0] / 24.0, on[-1] / 24.0


def main():
    ap = argparse.ArgumentParser(description="대사 컷 클립을 우리 TTS 자리에 맞춘다")
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int, help="컷 번호 (없으면 대사 컷 전부)")
    ap.add_argument("--dry-run", action="store_true", help="재기만 하고 파일을 안 쓴다")
    ap.add_argument("--retime", action="store_true",
                    help="영상을 우리 소리 자리에 늘려 맞춘다 — 많이 어긋난 컷에만 (기본 꺼짐)")
    # 🔴 **판정선을 넘은 컷«만»** 맞춘다 (2026-09-23). `--retime` 을 편 전체에 걸면
    #    이미 붙어 있는 컷(어긋남 0.02초)까지 건드려 얻을 것 없이 결을 바꾼다.
    #    사람이 컷 번호를 세어 손으로 고르는 것도 답이 아니다 — 그러면 안 한다.
    ap.add_argument("--retime-bad", action="store_true",
                    help=f"어긋남이 {OFF_FAIL}초를 넘는 컷만 늘려 맞춘다 (나머지는 손 안 댄다)")
    # 🔴 **합성이 «클립의 어디부터 쓸지»를 여기서 받아 간다** (2026-09-22 사장님 ·
    #    「대사를 실제로 말하는 경우 입모양 맞추기로 했잖아 — 해결이 안 됐네」).
    #    창을 «제일 움직이는 자리»로 고르면 입이 우리 말보다 늦게 열린다 — 실측 0.36~0.54초.
    #    그 자리를 **두 곳에서 각각 재면 조용히 갈린다**(CLAUDE.md §9). 그래서 자는 여기 하나다:
    #        compose-reel-v2.sh → `lipsync-align.py <편> --cut N --print-ss`
    #    값을 못 내면 0 이 아니라 **실패로 끝난다** — 합성이 옛 움직임 판정으로 돌아간다.
    ap.add_argument("--print-ss", action="store_true",
                    help="그 컷의 창 시작(초)만 한 줄로 찍는다 — 합성이 쓴다 (--cut 필요)")
    a = ap.parse_args()
    _real = sys.stdout
    if a.print_ss:
        if not a.cut:
            sys.exit("❌ --print-ss 는 --cut 과 같이 쓴다")
        sys.stdout = sys.stderr        # 표는 stderr 로 · stdout 은 값 한 줄만

    d = pathlib.Path(a.folder)
    sb = json.loads((d / "storyboard.json").read_text())
    cuts = [c for c in sb["cuts"] if c.get("voWho")]
    if a.cut:
        cuts = [c for c in cuts if int(c["n"]) == a.cut]
    if not cuts:
        print("· 대사 컷이 없다 — 할 일 없음"); return 0

    bad = 0
    soft = 0          # 🔺 입 당김 경고 — 세기만 하고 안 막는다 (ADR-0658)
    for c in cuts:
        n = int(c["n"])
        # 🔴 **소리가 클립 자신의 것이면 맞출 게 없다** (2026-09-23 · `clip-voice.py`).
        #    그 컷은 영상과 소리가 **같은 파일**에서 나온다 — 입은 구조상 맞아 있고 창은 0 이다.
        #    여기서 다시 재면 «맞아 있는 것»에 손대는 꼴이고, `--print-ss` 가 0 이 아닌 값을
        #    내면 합성이 소리와 다른 자리를 잘라 **맞던 입을 깨뜨린다.**
        if c.get("clipVoice"):
            if a.print_ss:
                print("0.000000", file=_real); sys.stdout = _real; return 0
            # 🔴 **픽셀로 «입»을 재려던 자를 내린다** (2026-09-30 · ADR-0534 D4 재개정).
            #
            #    2026-09-30 에 `mouth_lag` 을 배선하고 「여덟 컷 중 일곱이 어긋난다」고
            #    보고했다. **그 보고가 틀렸다.** 같은 날 소리 사슬을 끝까지 재 보니
            #    한 군데도 안 어긋났다:
            #      먹인 소리 → 구운 원본 → 당긴 것 → 최종 영상 속 소리 → 나가는 줄 mp3
            #      말 구간이 **전부 같다**(실측 4컷에서 차이 **+0 ms**).
            #    즉 `wan2_7` 은 먹인 소리 그대로 입을 만들고, `brisk` 는 영상과 소리를
            #    **같이** 밀고, 합성은 그 소리를 그대로 얹는다. **desync 가 아니다.**
            #
            # 🔴 그러면 292~354 ms 는 무엇이었나 — **입이 아닌 움직임**이다.
            #    `mouth_curve` 는 화면 가운데 아래 1/3 의 프레임 차이를 본다. 투샷에서
            #    거기는 손·식탁·상대역이다. EP.22 컷8 은 그 구간 움직임이 다른 컷의
            #    **4~10배**인데 「엄마가 손가락으로 짚는」 컷이었다.
            #    리서치가 미리 경고한 자리다 — 표준 자(SyncNet 계열)조차 «입 크롭·화질·
            #    밝기»에 휘둘린다(`data/trends/2026-09-30-lipsync-research.md` §2).
            #
            # 🔴 **그래서 재는 대상을 바꾼다.** 픽셀로 입을 쫓는 대신, 이 컷의 입이
            #    **몇 배로 당겨졌나**를 말한다 — 그건 `brisk` 의 `k_say` 라서 거짓말을 못 한다.
            #    사장님이 본 「대사 말할 때 입모양이 안 맞아」의 남은 설명이 그것이다:
            #    입은 소리와 맞는데 **사람 말 속도보다 1.2배 빠르다.** 속마음 컷이
            #    괜찮은 이유와도 맞는다 — 거긴 입이 안 움직인다.
            # 🔴 **«클립 배수»가 아니라 «말 배수»다** (2026-09-30 · 같은 날 두 번째 정정).
            #    첫 판은 클립 전체 길이의 비를 냈는데 그건 **쉼까지 센 값**이다 —
            #    `brisk` 는 말을 1.2배, 쉼을 3배로 밀고 첫 쉼은 **잘라낸다.** 입은 말할 때만
            #    움직이므로 «입이 몇 배 빠른가»는 **말 구간의 비**다.
            #    실측 차이가 크다: EP.22 컷1 은 클립 1.47배인데 말은 **1.22배**다.
            _rawc = d / "clips" / f"cut{n}.raw.mp4"
            _finc = d / "clips" / f"cut{n}.mp4"
            if not (_rawc.exists() and _finc.exists()):
                print(f"\n── 컷{n} · 소리가 클립 자신의 것이다 (`clipVoice`) — 창 0 · "
                      f"🔺 원본·최종 클립이 없어 말 배수를 못 잰다")
                continue
            _sr = sum(y - x for x, y in spans(envelope(_rawc), 0))
            _sf = sum(y - x for x, y in spans(envelope(_finc), 0))
            if _sf <= 0.01:
                # 🔴 `clipVoice` 인데 최종 클립에 **말이 없다** — 소리를 클립이 들고 간다는
                #    전제가 그 컷에서 깨진 것이다. 합성이 우리 mp3 를 따로 얹어 화면엔
                #    소리가 나므로 **안 터지고 조용히 틀린다**(CLAUDE.md §9).
                print(f"\n── 컷{n} · 🔺 **`clipVoice` 인데 최종 클립에 말이 없다** "
                      f"(원본엔 {_sr:.2f}s 있다). 소리를 클립이 들고 간다는 전제가 이 컷에선 "
                      f"깨졌다 — 합성이 우리 mp3 를 따로 얹어서 **화면으론 안 드러난다** "
                      f"(ADR-0534 D5)")
                bad += 1
                continue
            _k = _sr / _sf
            if _k > MOUTH_SPEED_WARN:
                print(f"\n── 컷{n} · 🔺 **입이 {_k:.2f}배로 당겨졌다** "
                      f"(말 {_sr:.2f}s → {_sf:.2f}s). 🔴 **소리와는 맞는다** — 사슬을 끝까지 "
                      f"재서 확인했다(먹인 소리 = 구운 원본 = 최종 = 나가는 줄). 어색하면 그건 "
                      f"«안 맞는» 게 아니라 **빠른** 것이다. 고칠 자리는 `clip-voice.SAY_K` "
                      f"이거나 컷 길이다 (ADR-0534 D5)")
                # 🔴 **여기는 «경고»다. 세지만 막지 않는다** (2026-10-06 · ADR-0658).
                #    이 줄은 2026-09-30 부터 `bad += 1` 이었는데, **같은 자리의 다른 셋이
                #    전부 «경고»라고 말하고 있었다**: 찍는 표시가 🔺 이고, 상수 이름이
                #    `MOUTH_SPEED_WARN` 이고, 그 상수 위 주석이 「여전히 **경고만** 한다」다.
                #    기계만 혼자 하드였고 **아무도 그걸 몰랐다** — 커널도 「판정선 2프레임 ·
                #    경고」라고 적는다.
                #    🔴 자는 REEL-MASTER §6 의 그것이다 — 「깨지면 영상을 못 쓰는가」.
                #       실측 2026-10-06: 사장님이 1.19배 컷을 **영상으로 보고** 「좋다」고 했다.
                #       못 쓰는 영상이 아니다. 2026-10-05 에도 1.75배 시트판을 「그대로 간다」로
                #       정했는데, 그때는 이 줄 때문에 **머지가 막혔다.**
                #    🔺 **재는 것은 그대로 둔다** — 오늘 이 측정이 wan3_0 회귀를 잡았다
                #       (같은 컷이 wan2_7 1.00배 → wan3_0 1.19배 · 두 번 구워 소수점까지 같음).
                #       쓸모 있는 건 «세는 것»이었고 틀린 건 «막는 것»이었다.
                soft += 1
            else:
                print(f"\n── 컷{n} · 소리가 클립 자신의 것이다 (`clipVoice`) — 창 0 · "
                      f"✅ 입 당김 {_k:.2f}배 (문턱 {MOUTH_SPEED_WARN:.2f} · 말 {_sr:.2f}→{_sf:.2f}s)")
            continue
        raw = d / "clips" / f"cut{n}.raw.mp4"
        if not raw.exists():
            print(f"❌ 컷{n} — {raw.name} 이 없다. `HF_SOUND=on ./scripts/gen-clips.sh {d} --cut {n}`"); bad += 1; continue
        env = envelope(raw)
        if not env:
            print(f"❌ 컷{n} — 클립에 **소리가 없다**. 이 길은 `HF_SOUND=on` 으로 구운 클립에만 선다"); bad += 1; continue
        tmp = d / "clips" / f".lipsync-{n}.ours.wav"
        ours = our_track(d, c, tmp)
        if ours is None:
            print(f"❌ 컷{n} — 우리 TTS 줄 파일이 모자란다 (voice/v-{n}-*.mp3)"); bad += 1; continue
        # 🔴 **양쪽을 같은 자로 잰다.** 줄 수가 아니라 «말 구간 수»가 짝이다.
        ke_env, ou_env = env, envelope(ours)
        kl, tg = drop_head_blip(spans(ke_env, 0)), spans(ou_env, 0)
        if len(kl) != len(tg):                     # 갈리면 많은 쪽을 적은 쪽에 맞춘다
            want = min(len(kl), len(tg))
            kl, tg = drop_head_blip(spans(ke_env, want + 1))[:want] or \
                     drop_head_blip(spans(ke_env, want)), spans(ou_env, want)
            if len(kl) != want:
                kl = drop_head_blip(spans(ke_env, want))
        if not kl or len(kl) != len(tg):
            print(f"❌ 컷{n} — 말 구간이 Kling {len(kl)}개 · 우리 {len(tg)}개. 손으로 본다"); bad += 1; continue

        clip_len, cut_sec = dur(raw), float(c.get("sec") or 0)
        # 🔴 **창을 «입이 열리는 자리»에 포갠다.** 합성이 이 값을 받아 `-ss` 로 쓴다.
        #    클립이 컷보다 길다는 것(Kling 최소 3초)이 이 여유의 출처다.
        #
        # 🔴 **입의 시각은 «클립 자신의 소리»다** (2026-09-23 · 화면 자를 걷어낸 자리).
        #    `--sound on` 으로 구우면 Kling 이 소리와 입을 **한 번에** 만든다 — 그 소리가
        #    울리는 순간이 곧 입이 열리는 순간이고, 이건 재는 게 아니라 **구조상 참**이다.
        #    검출기도 얼굴 찾기도 필요 없고, 화자가 아이든 엄마든 화면 어디에 서 있든 같다.
        #
        # 🔴 화면으로 재던 자를 **걷었다.** `crop=iw/3:ih/6:iw/3:ih*0.45` 는 «얼굴 가운데
        #    아래»가 아니라 **화면의 고정된 한 칸**이었다. 컷1(밀리 클로즈업)에서는 우연히
        #    입 근처였지만, 컷2(엄마가 문간에 서서 말하는 컷)에서는 그 칸이 **침대와 벽**이다.
        #    그래서 컷1 은 맞고 컷2 만 틀리는 병이 났다 — 사장님 「첫번째 대사는 맞는데
        #    두번째는 원래 맞았던 게 다시 안 맞는다」(2026-09-23). 실측 어긋남:
        #      EP.14 컷2 소리 0.540 vs 화면 0.625 · EP.15 컷2 0.540 vs 0.292
        #      EP.19 컷2 0.700 vs 0.458 · EP.16 컷2 1.240 vs 화면이 못 잡음
        #    검출기가 엄마를 못 찾은 게 아니다 — **자가 아무도 안 보고 있었다.**
        # 🔺 `mouth_span`·`mouth_curve`·`mouth_lag` 는 **소리 없는 클립**의 뒷받침으로만
        #    남긴다(지금 길은 `--sound on` 뿐이라 거기까지 안 간다).
        _room = max(0.0, clip_len - cut_sec)
        ss = min(max(0.0, kl[0][0] - tg[0][0]), _room)
        # 🔴 우리 목소리 임시 wav 는 **창을 고른 뒤에** 지운다 — `mouth_lag` 가 그 파일을 읽는다
        tmp.unlink(missing_ok=True)
        if a.print_ss:
            # 🔴 **늘려 맞춘 컷은 창이 0 이다.** `--retime` 은 클립을 «우리 자리»로 다시
            #    지으므로 말이 이미 0초에서 시작한다 — 거기서 또 밀면 두 번 맞추는 꼴이다.
            #    영수증(`clips/.lipsync-N.json`)이 그 사실을 들고 있다.
            _rec = d / "clips" / f".lipsync-{n}.json"
            if _rec.exists():
                try:
                    if json.loads(_rec.read_text()).get("how") == "retime":
                        ss = 0.0
                except Exception:
                    pass
            print("%.6f" % ss, file=_real)
            sys.stdout = _real
            return 0
        segs = plan(kl, tg, clip_len, cut_sec)
        print(f"\n── 컷{n} · 클립 {clip_len:.2f}초 → 컷 자리 {cut_sec:.2f}초 · 말 구간 {len(kl)}개")
        print(f"   {'구간':<8}{'Kling':<18}{'우리 TTS':<18}{'배수':>7}")
        worst, gap_worst = 0.0, 0.0
        pk, pt = 0.0, 0.0
        for i, ((ks, ke), (ts, te)) in enumerate(zip(kl, tg)):
            if ks - pk > 1e-3 and ts - pt > 1e-3:      # 사이의 쉼 — 입이 닫혀 있는 자리
                gk = (ts - pt) / (ks - pk)
                gap_worst = max(gap_worst, abs(math.log(gk)))
                print(f"   {'쉼':<8}{pk:.2f}–{ks:.2f} ({ks-pk:.2f}s)  "
                      f"{pt:.2f}–{ts:.2f} ({ts-pt:.2f}s)  {gk:>7.3f}")
            k = (te - ts) / (ke - ks)
            worst = max(worst, abs(math.log(k)))
            print(f"   {'말'+str(i+1):<8}{ks:.2f}–{ke:.2f} ({ke-ks:.2f}s)  "
                  f"{ts:.2f}–{te:.2f} ({te-ts:.2f}s)  {k:>7.3f}")
            pk, pt = ke, te
        stretch, gap_stretch = math.exp(worst), math.exp(gap_worst)

        # 🔴 **판정은 «배수»가 아니라 «어긋남»이다.** 늘리지 않는 것이 기본이므로, 사람이
        #    알아야 하는 값은 «얼마나 늘려야 하나»가 아니라 «지금 얼마나 어긋나 있나»다.
        # 🔴 **합성이 창을 맞춘 «뒤»를 잰다** (2026-09-22). 전에는 클립 t=0 과 우리 t=0 을
        #    맞대고 쟀는데, 합성은 클립을 처음부터 쓰지 않는다 — 창을 말에 포개서 쓴다.
        #    그 전 값(여기선 `off_raw`)은 **화면에 안 나오는 어긋남**이라 사람을 헛되이 부른다.
        #    실측(물줘 컷2): 창 전 0.540초 → 창 뒤 **0.020초**. 컷1 은 0.02초로 붙지만
        #    말 길이가 2.4배 달라서 뒤로 갈수록 벌어진다 — 그건 아래 «배수»가 말한다.
        offs, offs_raw = [], []
        for (ks, ke), (ts, te) in zip(kl, tg):
            offs_raw += [ks - ts, ke - te]
            offs += [ks - ss - ts, ke - ss - te]
        off = max(abs(x) for x in offs)
        off_raw = max(abs(x) for x in offs_raw)
        # 🔴 **화자의 입이 화면에 없으면 «어긋남»을 판정하지 않는다** (2026-09-23 · 엄마 편
        #    파일럿 실측 · `cuts[].voOffScreen`). 이 값이 재는 것은 «입이 우리 말과 같이
        #    움직이나»인데, 엄마 편은 엄마가 **뒷모습으로만** 말한다 — 볼 입이 없다.
        #    실측(EP.28 컷2): 어긋남 1.140초로 ❌ 가 찍혔는데 그 컷엔 입이 한 프레임도 없다.
        #    고칠 수 없는 실패로 게이트를 빨갛게 두면 사람이 검사기를 안 믿게 된다(A6).
        #    🔴 **창은 그대로 잡는다 — 건너뛰지 않는다.** 창은 «입»이 아니라 «그 사람이 제
        #    소리에 맞춰 움직이는 자리»를 고르는 것이라, 얼굴이 안 보여도 몸짓·고갯짓이
        #    우리 말과 같이 간다. 그리고 `check-clip-motion` ①-6 이 이 창을 읽으므로,
        #    여기서 건너뛰면 그 검사가 **화면에 안 나가는 구간**으로 되돌아간다(오늘 고친 자리).
        #    👉 면제는 **판정 한 줄**뿐이고, 관용구대로 **이유가 있어야** 열린다
        #       (빈 값·`true` 로는 안 열린다 · `check-prompts` P11 과 같은 칸을 읽는다).
        _offscr = offscreen_reason(c)
        mark = ("✓" if off <= OFF_WARN else "🔺 사람이 본다" if off <= OFF_FAIL
                else "❌ 너무 어긋났다")
        if _offscr:
            mark = f"— 입이 화면 밖이라 **판정 안 함**: {_offscr}"
        # 🔴 **이미 늘려 맞춰 나간 컷은 그 뒤의 값으로 판정한다.** 판정은 «원본 클립이
        #    얼마나 어긋났나»가 아니라 «화면에 나가는 것이 얼마나 어긋났나»다.
        #    영수증이 그 값을 들고 있다(`--dry-run` 은 다시 계산할 재료가 없다).
        _rec = d / "clips" / f".lipsync-{n}.json"
        _after = None
        if _rec.exists():
            try:
                _r = json.loads(_rec.read_text())
                if _r.get("how") == "retime" and _r.get("offsetAfter") is not None:
                    _after = float(_r["offsetAfter"])
            except Exception:
                pass
        if _after is not None:
            off = _after
            mark = ("✓" if off <= OFF_WARN else "🔺 사람이 본다" if off <= OFF_FAIL
                    else "❌ 너무 어긋났다")
            if _offscr:
                mark = f"— 입이 화면 밖이라 **판정 안 함**: {_offscr}"
            print(f"   창 0초부터 쓴다 (늘려 맞춘 컷 — 말이 0초에서 시작한다)")
            print(f"   말 구간 경계 최대 어긋남 **{off:.3f}초** ({off*24:.1f}프레임) {mark}"
                  f"   · 늘려 맞추기 전 {off_raw:.3f}초")
        else:
            print(f"   창 {ss:.2f}초부터 쓴다 (입이 우리 말과 같이 열리는 자리)")
            print(f"   말 구간 경계 최대 어긋남 **{off:.3f}초** ({off*24:.1f}프레임) {mark}"
                  f"   · 창 맞추기 전 {off_raw:.3f}초")
        print(f"   (맞추려면 말 {stretch:.3f}배 · 쉼 {gap_stretch:.3f}배 — `--retime` 을 줄 때만 한다)")

        if a.dry_run:
            continue
        # 🔴 **많이 어긋난 컷은 오히려 손대지 않는다** (2026-09-23 사장님 판정 · 파일럿 반려).
        #    `--retime` 은 «우리 자리에 앉히기»라 길이는 0.00초로 맞는데, 그러려고 영상을
        #    **늘리거나 줄인다.** 2~4배 자리에서는 그게 눈에 보인다:
        #      · Kling 이 느리면 → 압축 → **입이 2~4배 빨리 감긴다**(사장님 「립싱크가 안 맞다」)
        #      · Kling 이 빠르거나 잘못 재면 → 확대 → **영상이 슬로모션**(「영상 자체가 너무 느리다」)
        #    실측(EP.20 컷1 파일럿): 늘리기 2.0배를 걸자 사장님 판정이 「립싱크 더 안 좋아졌다」였다.
        #    이 도구는 0.1~0.2초 어긋남을 위해 만들어진 것이고, 그 밖에서는 **고치는 게 아니라
        #    망가뜨린다.** 그래서 배수가 창 밖이면 손을 떼고 **말한다**(조용히 지나가지 않는다).
        # 🔺 **«입이 짧으면 늘려서 덮는다» 갈래는 걷었다** (2026-09-23). 그 갈래는 입의 길이를
        #    `mouth_span`(화면의 고정된 한 칸)으로 쟀는데, 그 자가 **아무도 안 보고 있었다** —
        #    같은 날 위 창 블록에서 걷어낸 그 자다. 근거가 사라진 코드를 «혹시 몰라» 남기면
        #    다음 사람이 그걸 근거로 읽는다. 입이 우리 말보다 짧아 마지막 낱말에 입이 없는
        #    문제는 **남아 있고**, 지금의 답은 «프롬프트의 음절 분해»이지 합성에서 늘리는 것이
        #    아니다(사장님이 늘리기를 반려했다).
        _k = max(stretch, 1.0 / stretch) if stretch else 1.0
        _too_far = _k > RETIME_MAX_K
        _do_retime = (a.retime or (a.retime_bad and off > OFF_FAIL)) and not _too_far
        if (a.retime or a.retime_bad) and _too_far:
            print(f"   ⏭ 늘림비 {stretch:.2f}배는 창({RETIME_MAX_K}배) 밖이라 **손 안 댄다** — "
                  f"여기서 맞추면 영상이 눈에 띄게 빨라지거나 느려진다. "
                  f"고칠 곳은 «클립을 우리 말 속도로 굽는 것»이지 합성이 아니다")
        if a.retime_bad and not _do_retime:
            print("   · 판정선 안이라 손 안 댄다 (--retime-bad)")
        out = d / "clips" / f"cut{n}.mp4"
        # 🔴 **제 입력 위에 쓰지 않는다** (2026-09-23 실측 — 클립 16개를 0.17초로 날렸다).
        #    `gen-clips.sh` 가 `cutN.mp4` 를 `cutN.raw.mp4` 의 **하드링크**로 만든다.
        #    하드링크는 «같은 파일»이라, `ffmpeg -i raw … cutN.mp4` 는 읽는 중인 파일을
        #    잘라 버린다 — 3.04초가 0.17초가 되고 **raw 까지 같이** 죽는다(같은 아이노드다).
        #    실패도 안 한다: ffmpeg 은 성공으로 끝나고 다음 굽기에서야 「클립이 짧다」가 뜬다.
        #    👉 임시 파일에 굽고 **제자리에 옮긴다.** 옮기기는 링크를 끊으므로 raw 가 산다.
        tmp_out = out.with_suffix(".part.mp4")
        off_after = None
        if _do_retime:
            segs = clamp_gaps(segs)
            off_after = achieved(segs, tg)
            ok, err = build(raw, segs, tmp_out)
            if not ok:
                tmp_out.unlink(missing_ok=True)
                print(f"❌ 컷{n} 합성 실패: {err}"); bad += 1; continue
            how = "retime"
        else:
            # 🔴 손을 안 댄다 — `--sound on` 으로 구운 그림 그대로가 산출물이다.
            #    소리는 뗀다(합성이 우리 TTS 를 얹는다 · 클립 오디오가 남으면 겹쳐 들린다).
            r = sh("ffmpeg", "-y", "-v", "error", "-i", str(raw), "-c:v", "copy",
                   "-an", "-movflags", "+faststart", str(tmp_out))
            if r.returncode != 0:
                tmp_out.unlink(missing_ok=True)
                print(f"❌ 컷{n} 소리 떼기 실패: {r.stderr.strip()[-300:]}"); bad += 1; continue
            how = "as-baked"
        os.replace(tmp_out, out)
        got = dur(out)
        rec = {"cut": n, "how": how, "clip": clip_len, "cutSec": cut_sec, "out": round(got, 3),
               # 면제를 영수증에도 적는다 — 나중에 「왜 이 컷만 안 빨갛나」를 되물을 자리다
               **({"offScreen": _offscr} if _offscr else {}),
               "offsetAfter": (round(off_after, 3) if off_after is not None else None),
               "offsetMax": round(off, 3), "offsetFrames": round(off * 24, 1),
               "kling": [[round(x, 3) for x in s_] for s_ in kl],
               "ours": [[round(x, 3) for x in s_] for s_ in tg],
               "stretch": round(stretch, 4), "gapStretch": round(gap_stretch, 4),
               "why": ("Kling 네이티브 오디오로 구운 클립이다. 입은 그 소리에 맞춰 움직이고, "
                       "합성이 우리 TTS 를 얹는다. 어긋남이 판정선 안이라 **늘리지 않았다** "
                       "(2026-09-21 사장님 판정: 늘린 판보다 손 안 댄 판이 낫다)")
               if how == "as-baked" else
               "어긋남이 커서 말 구간을 우리 자리에 늘려 맞췄다 (크레딧 0)"}
        (d / "clips" / f".lipsync-{n}.json").write_text(
            json.dumps(rec, ensure_ascii=False, indent=1))
        print(f"   ✓ {out.name} {got:.2f}초 ({how}) · 영수증 .lipsync-{n}.json")
        if off > OFF_FAIL and not _offscr:
            bad += 1
    if soft:
        print(f"\n🔺 입 당김 경고 {soft}건 — **막지 않는다**(ADR-0658). 영상으로 보고 판단하라.")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
