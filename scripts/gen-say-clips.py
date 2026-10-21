#!/usr/bin/env python3
"""대사 컷을 굽는다 — **그림 1장 + 소리 1개 → 클립 1개, 손 안 댐** (2026-10-06 · ADR-0662).

🔴 **왜 이 꼴인가.** 사장님 질문(2026-10-06): 「AI 인플루언서들은 립싱크가 완벽한데 왜 우리만
   매번 못 푸나 — 파이프라인이 다 틀렸다는 관점으로 콘테스트를 해서 방식을 정하자.」
   같은 그림·같은 소리로 다섯 판을 굽고 **사장님이 영상으로** 고르셨다:

     ① wan3_0 · 4,524자 · clip-voice 가공      (지금까지의 방식)
     ② wan3_0 · 4,524자 · 손 안 댐
     ③ wan3_0 · 426자   · 손 안 댐              → 웃음으로 샜다
     ④ wan3_0_prime · 426자 · 손 안 댐
     ⑤ minimax_h3_max · 768p · 426자 · 손 안 댐 → 「완벽하다 좋다 이렇게 하자」
   다른 두 컷(카시트 컷1 · 정리하라면 컷1)에 ⑤ 를 그대로 대도 좋았다 → 「다 빼, 5로 다 진행」.

🔴 **그들과 우리의 차이는 모델이 아니라 «이음새 수»였다.** 옛 길은 여섯 자리에서 타이밍에
   손댔다(원테이크 분할 → 쉼 재조립 → 4,500자 프롬프트 → `clip-voice` 조각내기·우리 mp3 다시
   얹기 → `voSec` 산식 → 푸시인). 기계로 잡힌 뿌리: `clip-voice` 가 **모델이 건드린 소리**로
   잰 구간에 **우리 원본 mp3** 를 다시 얹었다. 모델이 소리를 그대로 돌려준 컷(11개 중 8개 ·
   +46ms)은 티가 안 났지만, 건드린 컷(+257ms · +394ms)에서 입과 목소리가 그만큼 갈렸다 —
   사장님 「합성 전 클립은 멀쩡한데 합성하면 느려지고 이상해진다」가 그것이다.

👉 이제 이음새는 **하나**다(그림 → 클립). 이 파일이 하는 일 전부:
   ① 그 컷의 줄 mp3 를 이어 붙여 **참조 소리**로 준다(옛 그대로 — ⑤ 가 그렇게 구워졌다).
   ② 프롬프트는 **한 문단**(≈400자): 누가 · 소리 그대로 · 표정 한 줄 · 카메라 고정.
   ③ 돌아온 클립을 **자르지도, 소리를 갈아끼우지도 않는다.** 화면 규격(1080×1920 · 30fps)으로
      맞추기만 한다 — 확대·프레임 변환은 타이밍을 안 바꾼다.
   ④ 자막 자리는 **돌아온 소리**로 잰다 — minimax 는 참조 소리를 복제 목소리로 **다시 말하므로**
      우리 TTS 의 박자가 아니다. 돌아온 소리를 줄 수만큼 잘라 `voice/v-N-i.mp3` 에 넣고
      `voSec` 을 그 길이로 적는다. 합성기는 한 글자도 안 바뀐 채 그 소리를 그 자리에 얹는다 —
      조각은 0 초부터 빈틈없이 이어지므로 **합성본의 소리 = 돌아온 소리**다.
   🔴 우리 TTS 원본은 `voice/_tts/` 에 보관한다 — 다시 구울 때 참조 소리는 거기서 온다
      (돌아온 소리를 다시 먹이면 복제의 복제가 된다).

🔴 **minimax 는 소리를 «참조»로 받는다.** 전에 「seedance 는 참조로만 먹고 제 소리를 새로
   만든다 → 안 되는 모델」이라고 적어 뒀는데(2026-09-24), 그 판단은 **「우리 소리 그대로」를
   자로 쓴 것**이었다. 사장님 눈은 「입이 소리를 따라오는가」를 봤고, 소리와 입을 **같이**
   만드는 쪽이 이겼다. 목소리는 복제라 밀리로 들린다(사장님 판정 2026-10-06).

🔺 대가: 768p → 1080p 확대(얼굴이 큰 컷이라 버틴다 · 실측) · 24 → 30fps · 길이 **5초 이상 정수**
   (2.5크레딧/초 · 5초 12.5). 5초보다 짧은 대사도 5초를 산다.

    사용법:  python3 scripts/gen-say-clips.py <편 폴더> [--cut N] [--dry-run]
    순서:    gen-voice → fit-to-voice → **gen-say-clips** → render-reel-frames → compose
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
_ftv = _load("fit-to-voice.py", "_fit_to_voice")

MODEL = "minimax_h3_max"     # ⑤ (ADR-0662). 사장님 「5로 해서 다 진행하자」
RES = "768p"                 # 이 모델은 480p/768p 뿐이다 — 1080p 는 아래서 확대한다
MIN_DUR = 5                  # 정수 초 · 5 이상 (실측: 4 → 거절 · 5=12.5 · 6=15 · 10=25 크레딧)
TAIL = 0.35                  # 말이 끝난 뒤 입이 닫힐 여유
AR = "9:16"
OUT_W, OUT_H, OUT_FPS = 1080, 1920, 30   # 합성기 화면 규격
# 🔴 **앞뒤 빈칸만 잘라낸다 — 안쪽은 손 안 댐** (2026-10-06 · ADR-0662 D3).
#    minimax 는 5초 아래를 안 판다. 0.9초짜리 대사가 5.2초 컷에 앉으면 완성본이 6초 늘고
#    (나사랑해시트 17.0 → 23.6초 실측) 빈 화면이 정지 검사에 걸린다. 영상과 소리를 **같은
#    시각**에서 자르므로 입·소리 관계는 한 프레임도 안 바뀐다 — «재배치»가 아니라 «여백 제거»다.
HEAD_KEEP = 0.12   # 첫 말 앞에 남기는 숨 (0 이면 컷이 바뀌자마자 말이 터져 급하게 읽힌다)
TAIL_KEEP = 0.35   # 마지막 말 뒤에 남기는 숨 (= TAIL)
SILENCE_DB, SILENCE_MIN = "-40dB", 0.08  # 돌아온 소리에서 말 구간을 가르는 자

# 🔴 화자 → 그림 속 누구인가. 얼굴 묘사는 대본 `face` 가 들고, 여기는 «누가 말하나»만 적는다.
_WHO_EN = {"child": "The six-year-old girl in the image",
           "parent": "The mother in the image",
           "dad": "The father in the image"}


def sh(*a, **kw):
    return subprocess.run(a, capture_output=True, text=True, **kw)


def dur_of(p):
    r = sh("ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(p))
    return float(r.stdout.strip() or 0)


def _clean_face(note):
    """대본 `face` 한 줄 → 모델에 줄 한 줄. 이모지·굵게 표시·「입이 말한다」 상투구를 뗀다
    (입은 소리가 정한다 — 글로 또 정하지 않는다)."""
    t = str(note or "")
    t = re.sub(r"[🔴🔺🔸🆕👉✅❌]", "", t)
    t = t.replace("**", "")
    t = re.sub(r"입이 말한다\s*[—-]\s*대사의 음절대로 벌어지고 닫힌다\.?\s*", "", t)
    return re.sub(r"\s{2,}", " ", t).strip(" .")


def say_prompt(cut):
    """⑤ 가 받은 그 한 문단. 바꾸려면 콘테스트를 다시 연다(`approved-sample-is-the-spec`)."""
    who = (cut.get("voWho") or ["child"])[0]
    subject = _WHO_EN.get(who, _WHO_EN["child"])
    faces = cut.get("face") or {}
    speaker_note = ""
    others = []
    for name, note in faces.items():
        cleaned = _clean_face(note)
        if not cleaned:
            continue
        if not speaker_note:
            speaker_note = cleaned          # 첫 항목이 말하는 사람 — 대본 관례
        else:
            others.append(f"{name}: {cleaned}")
    # 🔴 «카메라를 본다»는 `cuts[].gazeCamera` 가 켜진 컷에만 (ADR-0629 · S132). 그 밖은 `face` 가 시선을 든다.
    gaze = "looks into the camera and " if cut.get("gazeCamera") else ""
    p = (f"{subject} {gaze}speaks the attached audio. "
         "Use the attached audio exactly as it is — do not trim, loop, stretch or pitch-shift it, "
         "and add no other sound of any kind. Her mouth follows that audio phoneme by phoneme; "
         "while the audio is silent her lips stay closed. ")
    if speaker_note:
        p += f"Her expression (Korean, follow it exactly): {speaker_note}. "
    if others:
        p += ("Anyone else in the image listens with lips closed and does not speak — "
              + " / ".join(others) + ". ")
    p += "The camera does not move."
    return p


def _tts_dir(folder):
    d = pathlib.Path(folder) / "voice" / "_tts"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _tts_line(folder, n, i):
    """참조로 줄 우리 TTS 줄 mp3. 처음 굽는 컷이면 `voice/` 의 것을 `_tts/` 로 보관하고 그걸 쓴다."""
    keep = _tts_dir(folder) / f"v-{n}-{i}.mp3"
    live = pathlib.Path(folder) / "voice" / f"v-{n}-{i}.mp3"
    if not keep.exists():
        if not live.exists():
            return None
        shutil.copy2(live, keep)
    return keep


def build_audio(folder, cut, out, dur):
    """그 컷의 TTS 줄 mp3 를 쉼(`.gaps.json`)을 넣어 이어 붙이고 **뒤로만** 채워 참조 소리를 만든다."""
    n = cut["n"]
    lines = [_tts_line(folder, n, i) for i in range(len(cut.get("vo") or []))]
    if any(l is None for l in lines):
        raise SystemExit(f"❌ 컷{n}: 줄 mp3 가 없다 — gen-voice-onetake.py 를 먼저 돌려라")
    gaps = _ftv.gaps_of(folder) or {}
    if len(lines) == 1:
        fc, ins = f"apad=whole_dur={dur}", ["-i", str(lines[0])]
        r = sh("ffmpeg", "-v", "error", "-y", *ins, "-af", fc, "-t", str(dur),
               "-ar", "44100", "-ac", "1", "-b:a", "192k", str(out))
    else:
        ins, parts = [], []
        for i, f in enumerate(lines):
            ins += ["-i", str(f)]
            parts.append(f"[{i}:a]")
            g = float(gaps.get(f"{n}-{i}", 0) or 0)
            if i < len(lines) - 1 and g > 0.001:
                ins += ["-f", "lavfi", "-t", f"{g:.3f}", "-i", "anullsrc=r=44100:cl=mono"]
                parts.append(f"[{len(ins)//2 - 1}:a]")
        fc = "".join(parts) + f"concat=n={len(parts)}:v=0:a=1[c];[c]apad=whole_dur={dur}[out]"
        r = sh("ffmpeg", "-v", "error", "-y", *ins, "-filter_complex", fc, "-map", "[out]",
               "-t", str(dur), "-ar", "44100", "-ac", "1", "-b:a", "192k", str(out))
    if r.returncode != 0:
        raise SystemExit(f"❌ 컷{n}: 참조 소리 준비 실패\n{r.stderr}")
    return out


_la = _load("lipsync-align.py", "_lipsync_align")
_scl = _load("split-caption-lines.py", "_split_caption_lines")   # 경계 검증(받아쓰기) — 자는 하나다


def _speech_spans(path):
    """돌아온 소리의 말 구간 [(a,b)…] 와 전체 길이. 자는 `lipsync-align.envelope/spans` 하나다 —
    minimax 가 돌려준 소리는 바닥 잡음이 있어 고정 dB 의 silencedetect 로는 전체가 «말»로 잡힌다
    (실측 2026-10-06: 0.9초 대사가 4.3초로 잡혔다). 상대 문턱이 맞다."""
    total = dur_of(path)
    try:
        spans = [(float(x), float(y)) for x, y in _la.spans(_la.envelope(pathlib.Path(path)), 0)]
    except Exception:
        spans = []
    return spans, total


def split_lines(folder, n, k, clip, lines=None):
    """돌아온 클립의 소리를 **줄 수(k)만큼** 잘라 `voice/v-n-i.mp3` 에 넣고 조각 길이를 돌려준다.

    경계는 말 구간 사이 **가장 긴 쉼 k−1 개**의 한가운데다. 조각은 0초부터 빈틈없이 이어지므로
    합성기가 그대로 얹으면 돌아온 소리와 샘플까지 같다. 줄이 하나면 통째로 한 조각이다."""
    wav = pathlib.Path(folder) / "clips" / f".say-{n}.returned.wav"
    r = sh("ffmpeg", "-v", "error", "-y", "-i", str(clip), "-vn", "-ac", "1", "-ar", "44100", str(wav))
    if r.returncode != 0:
        raise SystemExit(f"❌ 컷{n}: 돌아온 소리를 못 꺼냈다\n{r.stderr}")
    spans, total = _speech_spans(wav)
    if not spans:
        raise SystemExit(f"❌ 컷{n}: 돌아온 클립에 **말이 없다** — 다시 구워라(크레딧)")
    if len(spans) < k:
        print(f"   🔺 컷{n}: 말 구간 {len(spans)}개 < 줄 {k}개 — 쉼을 못 찾아 줄을 길이 비례로 가른다")
        bounds = [total * (i + 1) / k for i in range(k - 1)]
    else:
        # 🔴 **가장 긴 쉼이 줄 경계가 아니다** (2026-10-06 실측 · 카시트 컷1). 「엄마, 내가 …」의
        #    쉼표 뒤 쉼이 제일 길어서 둘째 줄 자막이 0.68초에 떴다. 줄은 **글자 수 비례 자리**
        #    근처의 쉼이다 — 쉼 길이에 «기대 자리와의 거리»를 나눠 고른다.
        gaps = [((spans[i][1] + spans[i + 1][0]) / 2, spans[i + 1][0] - spans[i][1])
                for i in range(len(spans) - 1)]
        chars = [max(1, len(re.sub(r"\s", "", str(t)))) for t in (lines or [""] * k)]
        acc, cum = [], 0
        for c_ in chars[:-1]:
            cum += c_; acc.append(cum / sum(chars))
        speech0, speech1 = spans[0][0], spans[-1][1]
        bounds, used = [], set()
        for ratio in acc:
            want = speech0 + ratio * (speech1 - speech0)
            best = max((g for j, g in enumerate(gaps) if j not in used),
                       key=lambda g: g[1] / (1.0 + 4.0 * abs(g[0] - want)), default=None)
            if best is None:
                break
            used.add(gaps.index(best)); bounds.append(best[0])
        bounds.sort()
    edges = [0.0] + bounds + [total]
    # 🔴 **경계를 받아쓰기로 검증한다** (2026-10-06 · ADR-0670 D3). 쉼 비례 추정은 복제 목소리에서
    #    구 경계와 다르게 끊긴다(「무섭단」이 「무서｜ㅂ단」). 추정 ±0.2초(2차 ±0.45) 격자에서 양쪽
    #    조각 전사가 제 글자와 0.85 이상 닮는 첫 후보를 쓴다. 키가 없으면 추정 그대로(🔺 가 찍힌다).
    # 🔴 말 구간 수 == 어절 수면 쉼 한가운데로 확정한다 (2026-10-06 · split-caption-lines 와 같은 자)
    _wd = " ".join(str(x).strip('"') for x in (lines or [])).split(" ")
    if lines and len(lines) == k and k > 1 and len(spans) == len(_wd) >= k:
        _acc = 0
        for _i, _t in enumerate(list(lines)[:-1]):
            _acc += len(str(_t).strip('"').split(" "))
            edges[_i + 1] = round((spans[_acc - 1][1] + spans[_acc][0]) / 2, 3)
        print(f"      ✓ 말 구간 {len(spans)}개 = 어절 {len(_wd)}개 — 쉼 한가운데로 확정(받아쓰기 생략)")
    elif lines and len(lines) == k and k > 1:
        _env = _la.envelope(pathlib.Path(wav))
        _notes, _lo = [], 0.0
        for _i in range(1, k):
            _t = _scl.verified_boundary(str(wav), " ".join(str(x).strip('"') for x in lines[:_i]),   # 앞쪽은 컷 처음부터 누적
                                        " ".join(str(x).strip('"') for x in lines[_i:]),
                                        edges[_i], 0.0, total, _env, _notes, floor=_lo)
            edges[_i] = _t; _lo = _t
        for _m in _notes:
            print(f"      {_m}")
    pieces = []
    for i in range(k):
        a, b = edges[i], edges[i + 1]
        out = pathlib.Path(folder) / "voice" / f"v-{n}-{i}.mp3"
        # 가장자리 6ms 페이드 — 이음매 «지직» 방지 (split-caption-lines.EDGE_FADE 와 같은 값)
        _fi = _scl.EDGE_FADE if i == 0 else 0.0            # 묶음 가장자리에만 — 안쪽은 맨 자르기 (합성기가 한 덩어리로 잇는다)
        _fo = _scl.EDGE_FADE if i == k - 1 else 0.0
        r = sh("ffmpeg", "-v", "error", "-y", "-ss", f"{a:.4f}", "-to", f"{b:.4f}", "-i", str(wav),
               "-af", f"afade=t=in:st=0:d={_fi},afade=t=out:st={max(0.0, (b - a) - _fo):.4f}:d={_fo}",
               "-ar", "44100", "-ac", "1", "-b:a", "192k", str(out))
        if r.returncode != 0:
            raise SystemExit(f"❌ 컷{n}: 줄 {i} 조각을 못 썼다\n{r.stderr}")
        pieces.append(round(b - a, 3))
    wav.unlink(missing_ok=True)
    # 첫 말 자리는 spans 보다 −40dB 첫 소리가 믿을 만하다(「아빠,」를 spans 가 놓친 실측) — 같은 자로 본다
    _loud0 = next((t for t, db in _la.envelope(pathlib.Path(wav)) if db > -40.0), None)
    first = min(spans[0][0], _loud0) if _loud0 is not None else spans[0][0]
    if first >= 0.5:
        print(f"   🔺 컷{n}: 첫 말이 {first:.2f}초에 시작한다 — 자막이 그만큼 먼저 뜬다"
              f"(영상은 안 자른다 · ADR-0662)")
    return pieces


def _register(folder, n, pieces):
    """`fit-to-voice.slot_seconds` 가 읽는 `.contig.json` 에 조각 길이를 적는다 — 자가 하나여야 한다."""
    p = pathlib.Path(folder) / "voice" / ".contig.json"
    try:
        d = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
    except Exception:
        d = {}
    for i, sec in enumerate(pieces):
        d[f"{n}-{i}"] = sec
    p.write_text(json.dumps(d, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def _keep_spans(spans, a, b, trim_pause):
    """`[a,b]` 안에서 **남길** 구간들. `trim_pause` 가 없으면 통짜 하나다.

    말과 말 사이의 쉼이 `trim_pause` 보다 길면 그 **한가운데**를 들어낸다 — 양쪽에
    `trim_pause/2` 씩 남겨서 숨이 둘 다 조금씩 산다(한쪽에 몰면 이음새가 더 튄다)."""
    if trim_pause is None or not spans:
        return [(a, b)]
    tp = float(trim_pause)
    keep, cur = [], a
    for i in range(len(spans) - 1):
        g0, g1 = float(spans[i][1]), float(spans[i + 1][0])
        if g0 < cur or g1 > b or (g1 - g0) <= tp:
            continue
        d0, d1 = g0 + tp / 2, g1 - tp / 2
        if d1 <= d0 or d0 <= cur:
            continue
        keep.append((cur, d0))
        cur = d1
    keep.append((cur, b))
    keep = [(x, y) for x, y in keep if y - x > 0.02]
    return keep or [(a, b)]


def conform(raw, out, n=None, trim_tail=None, trim_pause=None):
    """돌아온 클립을 화면 규격으로 — 확대·프레임 변환, 그리고 **앞뒤 빈칸만** 잘라낸다.
    안쪽(말과 쉼)은 샘플 하나 안 건드린다. 영상과 소리는 같은 시각에서 잘린다.

    🔴 **옵트인 두 칸으로 «그냥 자른다»** (2026-10-21 · [ADR-0725]). 사장님이 완성본을 보고
       「그냥 자르면 되잖아」라고 하셨다 — ADR-0662 D3 의 「안쪽은 손 안 댐」을 **그 두 칸에
       한해** 갈음한다. 칸이 없으면 지금 그대로다(재고 한 줄도 안 바뀐다).

         `cuts[].trimTail`  — 마지막 말 뒤를 이 초만 남기고 자른다. `-40dB` 연장을 **안 쓴다**.
                              (실측 EP.37 컷1: 말이 1.54초에 끝나는데 꼬리가 0.96초 더 붙어
                               4.20초가 됐다 — 그 2.7초가 훅에서 얼굴이 멎는 구간이었다.)
         `cuts[].trimPause` — 말과 말 **사이**의 쉼을 이 초로 줄인다. 영상·소리를 같은 자리에서
                              같이 자르고 이어 붙인다(샘플 어긋남 없음).

    🔺 **값이 싸지 않다** — 안쪽을 자르면 그 자리에 점프컷이 생긴다. 입모양은 쉼 구간이라
       안 깨지지만 몸·머리가 튈 수 있다. 그래서 기본값이 아니라 **편이 적는 칸**이고,
       자른 뒤에는 사람이 완성본을 본다. 들어낸 길이는 아래 한 줄로 찍는다."""
    spans, total = _speech_spans(raw)
    # 🔴 **첫 소리는 spans 보다 이르다** (2026-10-06 실측 · ADR-0670 후속). `spans` 는 짧은 머리
    #    구간을 걷어내서 「아빠,」(0.16~0.5초)를 통째로 놓쳤고, 그 뒤 0.88초에서 잘라 **첫 낱말이
    #    사라졌다**(받아쓰기 「아빠, 내가」→「내가 한」이 잡았다). 그래서 머리는 −40dB 를 처음
    #    넘는 자리와 spans 중 **이른 쪽**, 꼬리는 **늦은 쪽**으로 잡는다 — 침묵을 조금 남기는 쪽이 싸다.
    _env = _la.envelope(pathlib.Path(raw))
    _loud = [t for t, db in _env if db > -40.0]
    _cf = ([spans[0][0]] if spans else []) + ([_loud[0]] if _loud else [])
    _cl = ([spans[-1][1]] if spans else []) + ([_loud[-1]] if _loud else [])
    _first = min(_cf) if _cf else 0.0
    _last = max(_cl) if _cl else total
    a = max(0.0, _first - HEAD_KEEP)
    # 🔴 `trimTail` 은 **말이 끝난 자리**에서 잰다 — `-40dB` 연장(`_last`)을 쓰지 않는다.
    #    그 연장이 바로 숨·흐느낌을 «소리»로 세어 꼬리를 남기던 자리다(ADR-0725).
    if trim_tail is not None and spans:
        b = min(total, float(spans[-1][1]) + float(trim_tail))
    else:
        b = min(total, _last + TAIL_KEEP)
    if spans and (a > 0.01 or b < total - 0.01):
        print(f"   · 컷{n}: 앞 {a:.2f}초 · 뒤 {total - b:.2f}초 빈칸을 잘라낸다"
              + ("" if trim_pause is not None else " (안쪽은 그대로)"))
    keep = _keep_spans(spans, a, b, trim_pause)
    if len(keep) == 1:
        r = sh("ffmpeg", "-v", "error", "-y", "-ss", f"{a:.3f}", "-to", f"{b:.3f}", "-i", str(raw),
               "-vf", f"scale={OUT_W}:{OUT_H}:flags=lanczos,fps={OUT_FPS},setsar=1",
               "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p",
               "-c:a", "aac", "-b:a", "192k", "-ar", "44100", str(out))
    else:
        cut = (b - a) - sum(y - x for x, y in keep)
        print(f"   · 컷{n}: 말 사이 쉼 {len(keep) - 1}곳에서 {cut:.2f}초를 들어낸다 "
              f"(쉼은 {float(trim_pause):.2f}초로 남는다 · ADR-0725)")
        parts, fc = [], []
        for i, (x, y) in enumerate(keep):
            fc.append(f"[0:v]trim=start={x:.3f}:end={y:.3f},setpts=PTS-STARTPTS[v{i}];"
                      f"[0:a]atrim=start={x:.3f}:end={y:.3f},asetpts=PTS-STARTPTS[a{i}]")
            parts.append(f"[v{i}][a{i}]")
        fc.append("".join(parts) + f"concat=n={len(keep)}:v=1:a=1[vc][ac]")
        fc.append(f"[vc]scale={OUT_W}:{OUT_H}:flags=lanczos,fps={OUT_FPS},setsar=1[vo]")
        r = sh("ffmpeg", "-v", "error", "-y", "-i", str(raw),
               "-filter_complex", ";".join(fc), "-map", "[vo]", "-map", "[ac]",
               "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p",
               "-c:a", "aac", "-b:a", "192k", "-ar", "44100", str(out))
    if r.returncode != 0:
        raise SystemExit(f"❌ 규격 맞추기 실패\n{r.stderr}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int, default=None)
    ap.add_argument("--dry-run", action="store_true", help="굽지 않고 견적·프롬프트만 찍는다")
    ap.add_argument("--resolution", default=RES, choices=("480p", "768p"),
                    help=f"모델 해상도 (기본 {RES} · 어느 쪽이든 1080p 로 확대한다)")
    ap.add_argument("--from-raw", action="store_true",
                    help="굽지 않고 저장된 clips/cutN.raw.mp4 로 규격·자막칸만 다시 만든다 (크레딧 0)")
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
        # 🔴 `sec` 은 `fit-to-voice.py` 가 쓴다 — 순서를 못 박는 거부다 (ADR-0583).
        _sec = c.get("sec")
        if _sec is None or float(_sec) <= 0:
            raise SystemExit(f"❌ 컷{n}: `cuts[].sec` 이 없다 — 먼저 python3 scripts/fit-to-voice.py {folder}")
        k = len(c.get("vo") or [])
        if k == 0:
            raise SystemExit(f"❌ 컷{n}: `vo` 가 비었다 — 대사 컷이 아니다")
        # 🔴 참조 소리 길이는 **우리 TTS 로 잰 말 길이**다 — `sec` 이 지난 굽기의 클립 길이(5.04 등)로
        #    덮여 있어도 거기에 안 끌려간다(옛 클립 길이로 새 클립을 사면 매번 1초씩 자란다).
        need = sum(dur_of(_tts_line(folder, n, i)) for i in range(k)) \
               + sum(float((_ftv.gaps_of(folder) or {}).get(f"{n}-{i}", 0) or 0) for i in range(k - 1))
        dur = max(MIN_DUR, math.ceil(need + TAIL))
        aud = build_audio(folder, c, work / f".say-{n}.mp3", dur)
        prompt = say_prompt(c)
        (work / f".say-{n}.prompt.txt").write_text(prompt, encoding="utf-8")

        argv = [MODEL, "--prompt", prompt, "--image", str(img.resolve()), "--audio", str(aud.resolve()),
                "--duration", str(dur), "--resolution", a.resolution, "--aspect-ratio", AR]
        cost = sh("higgsfield", "generate", "cost", *argv)
        cr = cost.stdout.strip().splitlines()[-1] if cost.stdout.strip() else cost.stderr.strip()
        print(f"── 컷{n} · 말 {need:.2f}초 → 클립 {dur}초 · {cr} · 프롬프트 {len(prompt)}자")
        try:
            total += float(cr.split()[0])
        except Exception:
            pass
        if a.dry_run:
            continue

        raw = work / f"cut{n}.raw.mp4"
        if a.from_raw:
            if not raw.exists():
                raise SystemExit(f"❌ 컷{n}: {raw} 가 없다 — --from-raw 는 구운 원본이 있을 때만")
            out = work / f"cut{n}.mp4"
            conform(raw, out, n, c.get("trimTail"), c.get("trimPause"))
            pieces = split_lines(folder, n, k, out, c.get("vo"))
            _register(folder, n, pieces)
            c["clipVoice"], c["voSec"], c["sec"], c["push"] = True, pieces, round(dur_of(out), 3), 0
            print(f"   ✓ {out} · {c['sec']:.2f}초 · 자막칸 {pieces} (원본에서 다시 맞춤)")
            continue

        job = sh("higgsfield", "generate", "create", *argv)
        jid = (job.stdout.strip().splitlines() or [""])[-1].strip()
        if not re.fullmatch(r"[0-9a-f-]{36}", jid):
            raise SystemExit(f"❌ 컷{n}: 작업을 못 만들었다 — {job.stdout}{job.stderr}")
        print(f"   ▷ {jid} 기다리는 중…")
        w = sh("higgsfield", "generate", "wait", jid)
        url = (w.stdout.strip().splitlines() or [""])[-1].strip()
        if not url.startswith("http"):
            raise SystemExit(f"❌ 컷{n}: 실패 — {w.stdout}{w.stderr}")

        if sh("curl", "-sL", "-o", str(raw), url).returncode != 0 or not raw.exists() or dur_of(raw) < 1:
            raise SystemExit(f"❌ 컷{n}: 내려받기 실패")

        out = work / f"cut{n}.mp4"
        # 앞뒤 빈칸만 · 안쪽은 그대로 — `trimTail`·`trimPause` 를 적은 컷만 더 자른다 (ADR-0725)
        conform(raw, out, n, c.get("trimTail"), c.get("trimPause"))
        pieces = split_lines(folder, n, k, out, c.get("vo"))  # 자막 자리는 돌아온 소리로
        _register(folder, n, pieces)
        clip_len = round(dur_of(out), 3)
        c["clipVoice"] = True       # 소리는 클립이 들고 간다 (조각 = 돌아온 소리 그대로)
        c["voSec"] = pieces
        c["sec"] = clip_len
        c["push"] = 0               # 합성기 푸시인 금지 — 모델이 제 카메라를 이미 잡았다
        print(f"   ✓ {out} · {clip_len:.2f}초 · 자막칸 {pieces}")

    (pathlib.Path(folder) / "storyboard.json").write_text(
        json.dumps(d, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\n합계 {total:g} 크레딧" + (" (견적만)" if a.dry_run else ""))


if __name__ == "__main__":
    main()
