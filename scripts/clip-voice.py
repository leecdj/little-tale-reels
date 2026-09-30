#!/usr/bin/env python3
"""clip-voice.py — 대사 컷의 «소리»를 클립 자신의 것으로 바꾼다 (입모양 100%).

    python3 scripts/clip-voice.py <편 폴더> [--cut N] [--say 1.2] [--gap 3.0] [--dry-run]

🔴 **무엇을 푸는가** (2026-09-23 사장님 지시 · I안 채택).
   지금까지는 Kling 이 «자기 소리»에 맞춰 입을 움직인 클립에 **우리 TTS 를 얹었다.**
   두 목소리의 속도가 달라서, 어느 한 점을 맞추면 나머지가 벌어졌다 — 창 맞추기·retime·
   DTW·후시 립싱크를 다 해봤지만 **구조상 못 이긴다**(들리는 소리가 입을 만든 소리가 아니다).

👉 그래서 **입을 만든 그 소리를 그대로 쓴다.** 세 단계다:
   ① `voice_change` — Kling 소리를 **우리 목소리(복제본)**로 갈아끼운다. 목소리 변환이라
      **타이밍이 안 변한다** (실측: 말 구간 0.90→0.90 · 1.66→1.64 · 2.82→2.82).
   ② 속도 — **영상과 소리를 같은 배수로 같이** 민다. 둘의 관계가 안 변하니 입이 안 깨진다.
      쉼은 더 세게 줄인다(입이 닫혀 멈춘 자리라 티가 안 난다 — 「느리다」의 절반이 침묵이다).
   ③ 그 소리를 **줄별 mp3 로 잘라 `voice/v-N-i.mp3` 에 넣는다.** 그러면 뒤의 기계
      (`fit-to-voice` → 자리 → 자막 창 → 합성)가 **하나도 안 바뀐 채** 새 타이밍을 따라간다.
      자리 계산은 `.contig.json`(=조각 길이 그대로)에 등록해 `slot_seconds` 가 그대로 쓰게 한다.

🔴 컷의 영상과 소리가 **같은 파일에서 나오므로 창(`-ss`)은 0 이다.** `cuts[].clipVoice` 가
   그 사실을 들고 있고 `lipsync-align --print-ss` 가 그걸 보고 0 을 돌려준다(맞출 게 없다).

계약(하네스): 쓰는 쪽 = 이 파일, 읽는 쪽 = `lipsync-align.py` · `compose-reel-v2.sh`.
"""
from __future__ import annotations
import argparse, importlib.util, json, os, pathlib, shutil, subprocess, sys, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("la", ROOT / "scripts" / "lipsync-align.py")
la = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(la)

# 🔴 복제 목소리는 사장님이 higgsfield 웹에서 한 번 만든 것이다(40크레딧/개 · 2026-09-23).
#    이름으로 찾는다 — id 를 박아 두면 다시 만들었을 때 조용히 옛 것을 쓴다.
VOICE_NAME = {"child": "Milly", "parent": "MillyMom", "dad": "MillyMom"}
# 🔴 **대사와 속마음은 속도가 다르고, 그게 맞다** (2026-09-23 사장님 확정).
#    실측: 대사(Kling ×1.2) **3.5 음절/초** · 속마음(Gemini 1.4배) **4.1~5.9 음절/초**.
#    한 편 안에서 둘이 갈리는데, 사장님 판정은 「그대로 둔다 — 대사는 또박또박, 속마음은
#    빠르게. 소리 내어 하는 말 vs 머릿속 생각이라 이게 자연스럽다」였다.
#    👉 **맞추려 들지 마라.** 이 값을 흔들기 전에 이 줄을 먼저 읽는다.
#
# 🔴 **읽었고, 2026-09-30 에 뒤집혔다 — `SAY_K` 1.2 → 1.0** (ADR-0546).
#    사장님 지적: 「대사 말할 때 **입모양이 안 맞아서** … 우리만 계속 반복 실수 삽질을」.
#    재 보니 **desync 가 아니었다** — 먹인 소리 = 구운 원본 = 최종 = 나가는 줄 mp3 가
#    네 컷에서 **+0 ms** 로 같았다. 남은 설명은 «빠르다»였고, 같은 컷을 두 판으로 구워
#    나란히 낸 뒤 사장님이 **B(1.0배)** 를 골랐다.
#    🔴 **두 판정은 같은 값을 다른 축에서 봤다** — 09-23 은 *속마음과 견줘서*(또박또박한 쪽),
#    09-30 은 *입모양을 보고*(빠른 쪽). 둘 다 사장님 판정이고 뒤엣것이 이긴다.
#    🔴 **위 문단을 지우지 않는다** — 「왜 1.2 였나」의 답이 거기 있다(PRINCIPLES P7).
#    🔺 **쉼은 그대로 3배로 민다** — 입이 닫혀 멈춘 자리라 당겨도 티가 안 나고,
#       전환음·잡소리를 막는 장치가 거기 걸려 있다.
# 🔴 **쉼도 안 당긴다 — 1.0** (2026-09-30 · ADR-0548). 사장님 지적: 보내 주신 모델 원본과
#    우리 최종을 견줘 「여기선 대사 안 씹히는데」. 재 보니 **말은 한 글자도 안 잃었고
#    쉼이 눌려 있었다** — 「우리 연필부터 **0.26초** 꺼내보자」가 우리 판에서 **0.12초**였다.
#    단어가 붙어 들리는 게 «씹힘»의 실체다. 👉 말도 쉼도 안 건드린다.
SAY_K, GAP_K, GAP_MIN = 1.0, 1.0, 0.10       # 말·쉼 모두 1.0 (ADR-0546 · ADR-0548)
# 🔴 **대사가 끝나면 컷도 끝난다** (2026-09-30 사장님 지시 · ADR-0548).
#    「대사 끝나고도 엄마 얼굴을 줌인하네」 — EP.22 컷8 은 말이 2.34초에 끝나는데 클립이
#    2.92초였다. 남은 0.58초가 `endOnFace` 자동 줌이었다. 숨 한 번만 남기고 끊는다.
TAIL_AFTER_SAY = 0.16
HEAD_PAUSE_MAX = 0.12                        # 첫 쉼은 이만큼만 남긴다 (아래 brisk 주석)


def sh(*a, **kw):
    return subprocess.run(a, capture_output=True, text=True, **kw)


def voices():
    r = sh("higgsfield", "voices", "list")
    out = {}
    for ln in r.stdout.splitlines()[1:]:
        p = ln.split()
        if len(p) >= 3 and p[2] == "element":
            out[p[1]] = p[0]
    return out


def voice_change(clip: pathlib.Path, vid: str, out: pathlib.Path):
    r = sh("higgsfield", "generate", "workflow", "voice_change",
           "--video", str(clip), "--voice-id", vid, "--voice-type", "element")
    job = (r.stdout or "").strip().splitlines()[-1] if r.stdout.strip() else ""
    if not job or " " in job:
        return None, (r.stderr or r.stdout)[-300:]
    w = sh("higgsfield", "generate", "wait", job)
    url = next((l.strip() for l in reversed((w.stdout or "").splitlines())
                if l.strip().startswith("http")), "")
    if not url:
        return None, (w.stderr or w.stdout)[-300:]
    urllib.request.urlretrieve(url, out)
    return out, None


def chain(k):
    parts, kk = [], k
    while kk > 2.0: parts.append("atempo=2.0"); kk /= 2.0
    while kk < 0.5: parts.append("atempo=0.5"); kk /= 0.5
    parts.append("atempo=%.6f" % kk)
    return ",".join(parts)


def _src_fps(src: pathlib.Path, default="30") -> str:
    """원본의 프레임률을 그대로 돌려준다 — 바꾸면 프레임을 버리거나 지어낸다."""
    r = sh("ffprobe", "-v", "error", "-select_streams", "v",
           "-show_entries", "stream=r_frame_rate", "-of", "csv=p=0", str(src))
    v = (r.stdout or "").strip()
    if "/" in v:
        try:
            a, b = v.split("/")
            if float(b) and 1 <= float(a) / float(b) <= 120:
                return v
        except (ValueError, ZeroDivisionError):
            pass
    return default


def brisk(src: pathlib.Path, out: pathlib.Path, k_say, k_gap, asrc: pathlib.Path = None):
    """말은 `k_say`, 쉼은 `k_gap` 배로 민다 — **영상과 소리를 같이** 민다.

    🔴 `asrc` — **소리를 어디서 떠 오나** (2026-09-30 신설 · ADR-0548).
       안 주면 클립 자신의 소리를 쓴다(옛 동작). 주면 그 파일에서 뜬다.
       왜 필요한가: 대사 컷의 클립은 `wan2_7` 이 **78 kbps AAC** 로 돌려준 것인데,
       그 소리는 **우리가 먹인 192 kbps mp3 를 다시 인코딩한 것**이다. 시간은 같고
       음질만 깎였다. 사장님 지적(2026-09-30): 「클립에서는 대사가 뭉개져서」.
       👉 **시간은 클립에서, 소리는 원본에서** 뜬다. 같은 구간을 같은 배수로 미므로
       둘의 관계는 안 변한다.
       🔺 `k_say ≠ 1.0` 이면 `atempo` 가 원본에도 걸린다 — 그래도 클립 소리에 걸던 것과
       같은 값이라 어긋나지 않는다."""
    sp = la.drop_head_blip(la.spans(la.envelope(src), 0))
    if not sp:
        return None, "말 구간을 못 찾았다"
    # 🔴 **대사가 끝나면 컷도 끝난다** (ADR-0548). 마지막 말 뒤를 숨 한 번만 남기고 자른다.
    total = min(la.dur(src), sp[-1][1] + TAIL_AFTER_SAY)
    segs, prev = [], 0.0
    for a, b in sp:
        if a - prev > 1e-3: segs.append((prev, a, k_gap, False))
        segs.append((a, b, k_say, True)); prev = b
    if total - prev > 1e-3: segs.append((prev, total, k_gap, False))
    # 🔴 **첫 쉼은 «줄이는» 게 아니라 «잘라낸다»** (2026-09-24 사장님 「엄마 립싱크가
    #    퇴화했다」 · 구조 분석). 입과 소리는 같은 파일이라 서로는 완벽히 맞는데, **둘 다
    #    자막보다 늦게** 시작해서 어긋난 것처럼 보였다. 실측(EP.19 컷2): 클립이 앞에서
    #    1.22초를 쉬는데 3배로만 줄이니 **0.41초가 남았고**, 자막은 컷 시작(0.00초)에 뜬다.
    #    그 구간은 **입이 닫혀 멈춰 있다** — 버려도 잃는 게 없다. 한 프레임 남짓만 남긴다.
    #    🔺 0 으로 만들지는 않는다 — 컷이 바뀌자마자 말이 터지면 급하게 읽힌다.
    if segs and not segs[0][3]:
        a, b, k, _ = segs[0]
        keep = min(b - a, HEAD_PAUSE_MAX)
        segs[0] = (b - keep, b, 1.0, False)
    vf, af, vl, al = [], [], [], []
    for i, (a, b, k, is_say) in enumerate(segs):
        have = b - a
        kk = k if is_say or have / k >= GAP_MIN else max(1.0, have / GAP_MIN)
        vf.append(f"[0:v]trim=start={a:.4f}:end={b:.4f},setpts=(PTS-STARTPTS)/{kk:.6f}[v{i}]")
        # 🔴 **말이 아닌 구간은 «소리를 지운다»** (2026-09-23 사장님 「앞으로 클립 구울 때
        #    대사 말고 아무 소리 안 들리게」). 재우기만 하면 방 소음·문 소리·딴 목소리가
        #    작게라도 남는다 — 실측 EP.16 컷1 은 대사 앞에 「어?」가 0.36초 붙어 있었다.
        #    🔴 프롬프트로 막는 길은 지금 막혀 있다 — 클립 프롬프트가 상한(2480자)에 붙어
        #    있어서 한 줄을 더 넣으려면 다른 규칙을 빼야 한다. 여기는 **확실하고 0원**이다.
        #    말 구간의 앞뒤 8ms 는 재운다(무음으로 뚝 끊기면 «탁» 소리가 난다).
        _A = 1 if asrc else 0
        if is_say:
            _d = (b - a) / kk
            af.append(f"[{_A}:a]atrim=start={a:.4f}:end={b:.4f},asetpts=PTS-STARTPTS,{chain(kk)},"
                      f"afade=t=in:st=0:d=0.008,afade=t=out:st={max(0.0, _d - 0.008):.4f}:d=0.008[a{i}]")
        else:
            # 🔴 **음소거는 «클립 소리를 쓸 때»의 장치다** (2026-09-30 · ADR-0548).
            #    2026-09-23 에 사장님이 「대사 말고 아무 소리 안 들리게」라고 한 것은
            #    Kling 클립이 **방 소음·문 소리·딴 목소리**를 안고 왔기 때문이다.
            #    이제 소리를 우리 TTS 원본에서 뜬다(`asrc`) — 거기엔 지울 잡음이 없고,
            #    지우면 **앞 단어의 여운까지 잘려 씹혀 들린다.** 그래서 원본을 쓸 땐 안 지운다.
            _mute = "" if asrc else ",volume=0"
            af.append(f"[{_A}:a]atrim=start={a:.4f}:end={b:.4f},asetpts=PTS-STARTPTS,{chain(kk)}"
                      f"{_mute}[a{i}]")
        vl.append(f"[v{i}]"); al.append(f"[a{i}]")
    # 🔴 **가장자리를 재운다** (2026-09-23 사장님 「클립 넘어갈 때 화면 전환음이 생겼다」).
    #    클립 소리는 방 소음을 안고 온다 — TTS 줄의 바닥(−70dBFS)보다 **12~17dB 시끄럽다.**
    #    그 상태로 컷이 바뀌면 바닥이 계단처럼 뚝 떨어져 «전환음»으로 들린다. 게다가 Kling
    #    오디오는 **첫 프레임이 −41dB** 로 시작하는데(디코더 아티팩트), 쉼을 3배로 압축하면
    #    그게 맨 앞 30ms 에 붙어 «탁» 소리가 된다. 실측: 컷1 머리 −34.3dB · 컷2 꼬리 −26.6dB.
    #    👉 컷 소리의 **머리와 꼬리만** 재운다. 컷 «안»은 안 건드린다 — 줄 조각은 같은 소리를
    #       이어 자른 것이라 그 경계엔 계단이 없다(거기까지 재우면 없던 딥이 생긴다).
    #    🔴 `highpass` 는 방 소음의 저역(에어컨·핸들링)을 걷는다 — 말은 안 건드린다.
    #    🔴 재우는 길이는 **그 컷의 쉼 안에서** 정한다 — 상수로 박으면 쉼이 짧은 컷에서
    #       말의 첫 음절을 먹는다. 앞뒤 쉼의 80% 까지만 쓰고 0.15초를 넘기지 않는다.
    def _out_len(a, b, k, is_say):
        have = b - a
        return have / (k if is_say or have / k >= GAP_MIN else max(1.0, have / GAP_MIN))
    _lens = [_out_len(*g) for g in segs]
    _head_room = _lens[0] if not segs[0][3] else 0.0
    _tail_room = _lens[-1] if not segs[-1][3] else 0.0
    _fi = min(0.15, max(0.02, _head_room * 0.8))
    _fo = min(0.12, max(0.02, _tail_room * 0.8))
    _total = sum(_lens)
    _end = max(0.0, _total - _fo)
    af.append(f"[0:a]anull[_ignore]" if False else "")
    af = [x for x in af if x]
    fc = ";".join(vf + af) + ";" + "".join(v + a for v, a in zip(vl, al)) + \
         f"concat=n={len(vl)}:v=1:a=1[v][ac];" \
         f"[ac]highpass=f=70,afade=t=in:st=0:d={_fi:.3f}," \
         f"afade=t=out:st={_end:.3f}:d={_fo:.3f}[a]"
    _ins = ["-i", str(src)] + (["-i", str(asrc)] if asrc else [])
    r = sh("ffmpeg", "-y", "-v", "error", *_ins, "-filter_complex", fc,
           "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-crf", "18",
           # 🔴 **소리 설정을 주지 않으면 ffmpeg 이 기본값으로 떨어뜨린다** (2026-09-30 실측).
           #    `clipVoice` 컷은 **합성이 클립의 소리를 그대로 쓴다** — 여기서 깎이면
           #    그게 그대로 나간다. 실측: 먹인 192 kbps 가 산출물에서 **59 kbps** 였다.
           #    소리를 원본에서 떠 오게 고쳐 놓고도(asrc) 이 한 줄이 없어 헛수고였다.
           "-c:a", "aac", "-b:a", "192k", "-ar", "44100",
           # 🔴 **프레임률을 바꾸지 않는다** (2026-09-30 · ADR-0548 D6). 옛 값은 `-r 24`
           #    였는데 모델은 **30fps** 로 내고 합성은 **다시 30fps** 로 올린다 —
           #    30 → 24 → 30 이라 **프레임을 20% 버렸다가 다시 채웠다.** 입이 떨리는 자리다.
           #    실측(EP.22 컷6): 원본 90프레임 → brisk 47 → 합성 30fps.
           #    사장님 지적 「원본 영상 그대로 안 쓰는 것 같은데, 거기서 뭔가를 더 하는 것 같은데」.
           #    👉 원본의 프레임률을 읽어 그대로 쓴다. 못 읽으면 30 으로 둔다(모델의 기본값).
           "-pix_fmt", "yuv420p", "-r", _src_fps(src), str(out))
    return (out, None) if r.returncode == 0 else (None, r.stderr[-300:])


# 🔴 **자는 «대본과 닮았나»가 아니라 «바꾸고 나서 더 나빠졌나»다** (2026-09-23 두 번째 실측).
#    처음엔 대본과의 닮음에 0.55 문턱을 걸었는데 **틀린 컷이 통과했다**:
#      · 우유병 컷1  0.62 「나도 **우엽땅** 줘!」  · 먹여줘 컷1  0.67 「엄마 **밥** 줘」
#    STT 는 원래 조금씩 잘못 듣는다 — 그 잡음까지 문턱 하나로 가르려니 안 됐다.
#    👉 **Kling 원본도 같이 되읽어** 둘을 견준다. 원본이 0.95 인데 바꾼 게 0.62 면
#    **바꾸면서 망가진 것**이고, 원본도 0.65 면 STT 가 원래 그렇게 듣는 것이다.
SAY_DROP = 0.15     # 원본보다 이만큼 넘게 떨어지면 «바꾸다 망가졌다»
SAY_FLOOR = 0.50    # 그리고 이 아래로 내려가면 원본이 뭐든 안 쓴다


def heard_ok(clip: pathlib.Path, want: str):
    """목소리를 바꾼 뒤 **되읽어서** 대본과 대조한다 — (닮음, 들린 말) 또는 (None, 이유).

    🔴 **왜 필요한가** (2026-09-23 실측 · 사장님 「EP.15 는 한국어로 말 안 한다」).
       `voice_change` 는 목소리만 입히는 게 아니라 **음소를 다시 만든다.** 짧고 세게
       외치는 줄에서 한국어를 놓친다:
         · EP.15 컷1  Kling 「엄마! 나 봐! 봐봐!」 → 바꾼 뒤 **「올라 납작 타다」**
         · EP.18 컷1  Kling 「엄마 안아줘」     → 바꾼 뒤 **「엘리나 앉아 줘」**
         · EP.14 컷1  Kling 「엄마 물 줘」      → 바꾼 뒤 「엄마 물 줘」   ← 그래서 멀쩡했다
       🔴 **EP.14 하나가 잘 나왔다고 16컷에 그대로 걸었다.** 「한 컷 먼저 굽고 확인」을
       하고도 한 컷으로 판정한 것이다 — 표본 하나로 모델을 고르면 틀린다(삽질방지 ④).
    👉 안 맞으면 그 컷은 **원본 Kling 소리를 그대로 쓴다.** 목소리가 조금 달라지는 것보다
       **말이 뭉개지는 것이 훨씬 비싸다.** 자막과 다른 말이 나가면 편이 통째로 죽는다.
    """
    try:
        _spec = importlib.util.spec_from_file_location(
            "va", ROOT / "scripts" / "check-voice-align.py")
        va = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(va)
        key = va.env_key()
        if not key:
            return None, "STT 키가 없다"
        tmp = clip.with_suffix(".heard.mp3")
        r = sh("ffmpeg", "-y", "-v", "error", "-i", str(clip), "-vn", "-ac", "1",
               "-ar", "16000", "-c:a", "libmp3lame", "-b:a", "128k", str(tmp))
        if r.returncode:
            return None, "소리를 못 뗐다"
        heard = va.transcribe(key, tmp)
        tmp.unlink(missing_ok=True)
        if not heard:
            return None, "못 알아들었다"
        return va.similarity(want, heard), heard
    except Exception as e:
        return None, f"되읽기 실패: {e}"


def split_lines(clip: pathlib.Path, d: pathlib.Path, n: int, nlines: int):
    """클립 소리를 **줄 수에 맞춰** 잘라 `voice/v-N-i.mp3` 로 쓴다.

    🔴 조각은 «앞 쉼 + 말»이다 — 이어 붙이면 클립 소리 그대로가 된다. 그래야 자리와
       화면이 한 치도 안 어긋난다(마지막 조각은 꼬리 침묵까지 안는다).
    🔴 자리 계산은 `.contig.json` 에 등록해 `slot_seconds` 가 **조각 길이 그대로** 쓰게 한다 —
       `.gaps.json` 의 숨 보정은 «따로 구운 TTS» 를 위한 것이라 여기선 자를 두 번 대는 셈이다.
    """
    env = la.envelope(clip)
    sp = la.drop_head_blip(la.spans(env, 0))
    if len(sp) != nlines:
        sp = la.drop_head_blip(la.spans(env, nlines))
        if len(sp) != nlines:
            return None, f"말 구간 {len(sp)}개 ≠ 자막 {nlines}줄"
    total = la.dur(clip)
    cuts, prev = [], 0.0
    for i, (a, b) in enumerate(sp):
        end = total if i == len(sp) - 1 else b + (sp[i + 1][0] - b) / 2.0
        cuts.append((prev, end)); prev = end
    out = []
    for i, (a, b) in enumerate(cuts):
        p = d / "voice" / f"v-{n}-{i}.mp3"
        r = sh("ffmpeg", "-y", "-v", "error", "-i", str(clip), "-ss", f"{a:.4f}",
               "-t", f"{b - a:.4f}", "-vn", "-ac", "1", "-ar", "44100",
               "-c:a", "libmp3lame", "-b:a", "192k", str(p))
        if r.returncode:
            return None, r.stderr[-200:]
        out.append((f"{n}-{i}", round(la.dur(p), 3)))
    return out, None


def main():
    ap = argparse.ArgumentParser(description="대사 컷의 소리를 클립 자신의 것으로 바꾼다")
    ap.add_argument("folder"); ap.add_argument("--cut", type=int)
    ap.add_argument("--say", type=float, default=SAY_K)
    ap.add_argument("--gap", type=float, default=GAP_K)
    ap.add_argument("--dry-run", action="store_true")
    # 🔴 **`voice_change` 는 이제 꺼져 있다** (2026-09-23 사장님 판정). 목소리를 바꾸면
    #    짧고 센 줄에서 **말이 망가진다** — 되읽기 가드로 걸러 봤지만 STT 닮음으로는 못 가른다
    #    (실측: EP.19 0.83 · EP.20 0.78 · EP.21 0.80 이 다 «통과»였는데 귀에는 틀렸다).
    #    👉 사장님이 고른 길은 **Kling 목소리를 프롬프트로 고치는 것**이다 —
    #    「여섯 살」 + 「느낌표 빼기」(`clip-prompt._voice_clause` · `_calm_line`).
    #    대사와 속마음의 목소리가 갈리는 것은 **받아들인 값**이다.
    #    배선은 남긴다(`--voice`) — 복제 목소리가 좋아지면 다시 켜면 된다.
    ap.add_argument("--voice", action="store_true",
                    help="복제 목소리로 갈아끼운다 (기본 꺼짐 — 말이 망가진다)")
    a = ap.parse_args()
    d = pathlib.Path(a.folder)
    sb = json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
    cuts = [c for c in sb["cuts"] if c.get("voWho")]
    if a.cut:
        cuts = [c for c in cuts if int(c["n"]) == a.cut]
    if not cuts:
        print("· 대사 컷이 없다 — 할 일 없음"); return 0
    vm = voices()
    miss = {VOICE_NAME.get((c.get("voWho") or ["child"])[0], "Milly") for c in cuts} - set(vm)
    if miss:
        sys.exit(f"❌ 복제 목소리가 없다: {sorted(miss)} — higgsfield 웹에서 만든 뒤 다시 부른다\n"
                 f"   지금 있는 것: {sorted(vm) or '없음'}")

    contig = {}
    cp = d / "voice" / ".contig.json"
    if cp.exists():
        try: contig = json.loads(cp.read_text())
        except Exception: contig = {}
    bad = 0
    for c in cuts:
        n = int(c["n"]); who = (c.get("voWho") or ["child"])[0]
        name = VOICE_NAME.get(who, "Milly")
        raw = d / "clips" / f"cut{n}.raw.mp4"
        if not raw.exists():
            print(f"❌ 컷{n} — {raw.name} 이 없다"); bad += 1; continue
        lines = [l for l in (c.get("vo") or []) if str(l).strip()]
        # 🔴 **`cuts[].sayWindow: [a, b]` — 클립의 어느 구간만 쓸지 대본이 정한다**
        #    (2026-09-23 사장님 「그 부분 안 들리게 크롭해서」). Kling 이 대사 앞뒤에
        #    **딴 말**을 붙일 때가 있다 — 실측: EP.16 컷1 앞에 「어?」 0.36초 ·
        #    EP.21 컷2 뒤에 「토나」 0.74초. 둘 다 본 대사와 0.5초 넘게 떨어진 딴 덩어리다.
        #    🔴 자동으로 못 가른다 — 물줘 컷1 은 같은 한 줄을 **두 덩어리로** 말한다.
        #    「짧은 것을 버려라」로 하면 그 편이 깨진다. 그래서 **사람이 적는 칸**이다.
        _sw = c.get("sayWindow")
        if isinstance(_sw, list) and len(_sw) == 2:
            _cut = d / "clips" / f"cut{n}.win.mp4"
            _r = sh("ffmpeg", "-y", "-v", "error", "-ss", f"{float(_sw[0]):.3f}",
                    "-to", f"{float(_sw[1]):.3f}", "-i", str(raw), "-c:v", "libx264",
                    "-crf", "18", "-pix_fmt", "yuv420p", "-r", "24", "-c:a", "aac", str(_cut))
            if _r.returncode:
                print(f"❌ 컷{n} sayWindow 자르기 실패: {_r.stderr[-200:]}"); bad += 1; continue
            print(f"   ✂︎ sayWindow {_sw[0]}~{_sw[1]}초만 쓴다 ({la.dur(raw):.2f} → {la.dur(_cut):.2f}초)")
            raw = _cut
        print(f"\n── 컷{n} · {who}({name}) · 자막 {len(lines)}줄 · 클립 {la.dur(raw):.2f}초")
        if a.dry_run:
            print(f"   (dry-run) voice_change → 말 {a.say}배 · 쉼 {a.gap}배"); continue
        if not a.voice:
            _src = raw
            c.pop("clipVoiceKept", None)
            print(f"   · Kling 목소리를 그대로 쓴다 (`--voice` 없음 · 크레딧 0)")
            br = d / "clips" / f"cut{n}.brisk.mp4"
            # 🔴 **소리는 «먹인 원본»에서 뜬다** (2026-09-30 · ADR-0548).
            #    `.say-N.mp3` 는 `gen-say-clips` 가 모델에 먹인 그 파일이다(192 kbps).
            #    클립이 돌려준 것은 같은 소리의 78 kbps AAC 다 — 시간은 같고 음질만 깎였다.
            _asrc = d / "clips" / f".say-{n}.mp3"
            _asrc = _asrc if _asrc.exists() else None
            _, err = brisk(_src, br, a.say, a.gap, asrc=_asrc)
            if err:
                print(f"❌ 컷{n} 속도: {err}"); bad += 1; continue
            got, err = split_lines(br, d, n, len(lines))
            if err:
                print(f"❌ 컷{n} 줄 자르기: {err}"); bad += 1; continue
            shutil.copy2(br, d / "clips" / f"cut{n}.mp4")
            for k, v in got:
                contig[k] = v
            c["clipVoice"] = True
            print(f"   ✓ {la.dur(raw):.2f}초 → {la.dur(br):.2f}초 · 줄 자리 "
                  + " · ".join(f"{k} {v:.2f}초" for k, v in got))
            continue
        vo = d / "clips" / f"cut{n}.voiced.mp4"
        # 🔴 **이미 목소리를 바꿔 둔 파일이 있으면 다시 안 산다** — 속도·가장자리만 고치는
        #    재시도가 크레딧을 또 태우면 안 된다(1크레딧/컷이지만 값의 문제가 아니라 습관이다).
        if vo.exists() and la.dur(vo) > 0.5:
            print(f"   · 이미 바꾼 목소리를 쓴다 ({vo.name}) — 크레딧 0")
        else:
            _, err = voice_change(raw, vm[name], vo)
            if err:
                print(f"❌ 컷{n} voice_change: {err}"); bad += 1; continue
        # 🔴 **되읽어 대조한다 — 안 맞으면 원본 소리로 돌아간다** (위 `heard_ok` 주석).
        _want = " ".join(str(x) for x in lines)
        _s0, _h0 = heard_ok(raw, _want)      # Kling 원본
        _s1, _h1 = heard_ok(vo, _want)       # 목소리 바꾼 뒤
        _src = vo
        if _s1 is None or _s0 is None:
            print(f"   🔺 되읽기를 못 했다 — 바꾼 목소리를 그대로 쓴다")
        elif _s1 < SAY_FLOOR or (_s0 - _s1) > SAY_DROP:
            print(f"   🔴 목소리를 바꾸니 말이 망가졌다 — 원본 {_s0:.2f}「{_h0}」 → "
                  f"바꾼 뒤 {_s1:.2f}「{_h1}」")
            print(f"   👉 이 컷은 **Kling 원본 소리**를 쓴다 (목소리는 달라도 말은 산다)")
            _src = raw
            c["clipVoiceKept"] = True
        else:
            print(f"   ✓ 말이 살아 있다 — 원본 {_s0:.2f} → 바꾼 뒤 {_s1:.2f}「{_h1}」")
            c.pop("clipVoiceKept", None)
        br = d / "clips" / f"cut{n}.brisk.mp4"
        _, err = brisk(_src, br, a.say, a.gap)
        if err:
            print(f"❌ 컷{n} 속도: {err}"); bad += 1; continue
        got, err = split_lines(br, d, n, len(lines))
        if err:
            print(f"❌ 컷{n} 줄 자르기: {err}"); bad += 1; continue
        shutil.copy2(br, d / "clips" / f"cut{n}.mp4")
        for k, v in got:
            contig[k] = v
        c["clipVoice"] = True
        print(f"   ✓ {la.dur(raw):.2f}초 → {la.dur(br):.2f}초 · 줄 자리 "
              + " · ".join(f"{k} {v:.2f}초" for k, v in got))
    if not a.dry_run:
        cp.write_text(json.dumps(contig, ensure_ascii=False, indent=1))
        (d / "storyboard.json").write_text(json.dumps(sb, ensure_ascii=False, indent=1) + "\n")
        print(f"\n✓ `.contig.json` · `storyboard.json`(clipVoice) 갱신 — "
              f"이제 `fit-to-voice.py` 를 돌려 자리를 다시 잰다")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
