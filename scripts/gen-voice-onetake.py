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
"""
import argparse
import base64
import hashlib
import importlib.util
import json
import os
import pathlib
import re
import subprocess
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
MODEL = os.environ.get("GEMINI_TTS_MODEL", "gemini-2.5-flash-preview-tts")
# 🔴 1.2 → 1.35 (2026-08-22 사용자 지시 「릴스니까 숏폼이니까 더 빠르게 말해야 해」).
#    `check-storyboard.py` 의 VOICE_SPEED 와 **계약 관계**다 — 한쪽만 고치면 계약이
#    예상한 길이와 실제 음성이 갈린다.
# 🔴 1.3 → 1.6 (2026-08-25 사용자 지시 「원테이크로 빠르게 읽어서 속도를 더 빠르게」).
#    아무 값이나 고른 게 아니다 — `check-storyboard.py` 의 `SPEECH_CAL` 에
#    **실측 회귀가 있는 두 속도(1.3·1.6)** 중 빠른 쪽이다. 안 잰 속도로 가면
#    계약이 어림값으로 길이를 예측하고, 그 어림이 틀리면 fit-to-voice 뒤에 S47 이 터진다.
SPEED = float(os.environ.get("SPEED", "1.6"))
TAKES = int(os.environ.get("TAKES", "3"))


def mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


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


def tts_clean(t):
    """TTS 입력 보정 — gen-voice.sh 와 같은 규칙: «» 벗기기 · 종결부호 없으면 마침표."""
    t = t.replace("«", "").replace("»", "")
    if not re.search(r"[.!?…]$", t):
        t += "."
    return t


def probe(p):
    return float(subprocess.check_output(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "csv=p=0", str(p)]).strip())


def synth_onetake(key, note, script, voice, out_mp3):
    """편 전체를 1회 호출로 굽는다 → atempo 적용된 mp3. 실패는 TAKES 회 재시도."""
    body = json.dumps({
        "contents": [{"parts": [{"text": note + "\n\n" + script}]}],
        "generationConfig": {"responseModalities": ["AUDIO"],
            "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": voice}}}},
    }, ensure_ascii=False).encode()
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{MODEL}:generateContent?key={key}")
    for attempt in range(1, TAKES + 1):
        try:
            req = urllib.request.Request(url, data=body, method="POST",
                headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=180) as r:
                resp = json.load(r)
        except urllib.error.HTTPError as e:
            print(f"  ✗ 시도 {attempt}: HTTP {e.code}", file=sys.stderr)
            continue
        parts = resp.get("candidates", [{}])[0].get("content", {}).get("parts", [])
        b64 = next((p["inlineData"]["data"] for p in parts if "inlineData" in p), None)
        if not b64:
            fin = resp.get("candidates", [{}])[0].get("finishReason", "?")
            print(f"  ✗ 시도 {attempt}: 오디오 없음 (finishReason={fin})", file=sys.stderr)
            continue
        pcm = out_mp3.with_suffix(".pcm")
        pcm.write_bytes(base64.b64decode(b64))
        # 🔴 **원테이크는 원속도로 둔다** (2026-08-22 · 실측으로 뒤집었다).
        # 전에는 여기서 atempo 를 걸었는데, 그러면 뒤따르는 **경계 찾기와 받아쓰기가
        # 당겨진 오디오 위에서** 돌아간다. 1.6 배에서 둘 다 무너졌다 —
        # 문장 사이 쉼이 0.25→0.16초로 짧아져 경계를 못 찾고, ASR 은 옆 문장을 읽어
        # 「반항이 아니에요」가 「첫째」로 들렸다. 3테이크 × 2편이 통째로 버려졌다.
        # 👉 정렬은 **깨끗한 1.0배**에서 하고, 당김은 **줄로 자를 때** 건다.
        subprocess.run(["ffmpeg", "-y", "-f", "s16le", "-ar", "24000", "-ac", "1",
                        "-i", str(pcm), "-q:a", "4", str(out_mp3)],
                       check=True, capture_output=True)
        pcm.unlink()
        return
    sys.exit(f"❌ 원테이크 {TAKES}회 모두 실패")


PAD = 0.06   # 세그먼트 가장자리에 남기는 숨 — 자르는 소리가 안 나는 최소치
SNAP = 0.9   # STT 가 찍은 경계에서 이 거리 안의 무음만 스냅 대상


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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--import-audio", help="이미 승인된 원테이크 mp3 를 분할만 한다")
    a = ap.parse_args()

    folder = pathlib.Path(a.folder)
    src = folder / "storyboard.json"
    d = json.loads(src.read_text(encoding="utf-8"))

    vd = mod("vd", str(ROOT / "scripts/acting-direction.py"))
    vmap = vd.load_map()
    speaker = (d.get("meta") or {}).get("speaker") or "child"

    # 🔴 **줄을 «역할»로 묶는다** (2026-08-24 · ADR-0056). 연구 컷(`rcard`)은 이야기
    #    선생님이 읽고 나머지는 편의 화자가 읽는다. 원테이크의 목적(«컷마다 딴 사람»을
    #    막는 것 · ADR-0039)은 **역할 안에서** 지켜지면 되므로 역할마다 한 번씩 굽는다.
    #    역할이 하나뿐인 편은 파일 이름도 동작도 예전 그대로다.
    _by_role = {}
    for c_ in d.get("cuts", []):
        _role = "teacher" if c_.get("rcard") else speaker
        for i, t in enumerate(vd.lines_of(c_)):
            _by_role.setdefault(_role, []).append((f"{c_['n']}-{i}", t))
    _tones = vmap.get("tones") or {}
    _spd = vmap.get("speeds") or {}
    # 🔴 **줄마다 속도가 다를 수 있다** (2026-08-24). 원테이크는 통짜로 굽고 줄을 잘라낼 때
    #    atempo 를 거니까(아래 «당김은 여기서 건다») 줄별 속도가 성립한다.
    #    실효 = SPEED × 역할 배수(acting-map speeds) × 컷 배수(cuts[].rate).
    _cut_rate = {c["n"]: float(c.get("rate") or 1.0) for c in d.get("cuts", [])}
    # 🔴 편이 역할 배수를 덮어쓸 수 있다 (`meta.rates`) — «이 편만 엄마를 10% 빠르게»
    #    같은 지시가 전 편에 번지지 않게 한다 (2026-08-24).
    _meta_rates = (d.get("meta") or {}).get("rates") or {}
    def _rate_of(role, lid):
        _base = _meta_rates.get(role, _spd.get(role, _spd.get("_default", 1.0)))
        return float(_base) * _cut_rate.get(int(lid.split("-")[0]), 1.0)
    SEGS = []
    for _role, _ls in _by_role.items():
        _v = (vmap.get("voices") or {}).get(_role)
        if not _v:
            sys.exit(f"❌ acting-map voices 에 화자 {_role!r} 가 없다")
        SEGS.append((_role, _v, (vmap.get("personas") or {}).get(_role, ""),
                     _tones.get(_role) or _tones.get("_default", ""), _ls))
    if not SEGS:
        sys.exit("❌ 자막 줄이 없다")
    if a.import_audio and len(SEGS) > 1:
        sys.exit(f"❌ --import-audio 는 역할이 하나인 편에서만 쓴다 (지금 {len(SEGS)}개). "
                 f"역할별로 따로 승인해야 한다")
    _MULTI = len(SEGS) > 1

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
    out = folder / "voice"
    out.mkdir(exist_ok=True)
    ledger_p = out / ".lines.json"
    # 🔴 원장은 **루프 밖에서 한 번** 읽는다 (2026-08-24 · ADR-0056). 역할마다 다시 읽으면
    #    두 번째 역할이 파일에서 읽은 옛 내용 위에 자기 줄만 얹고, 첫 역할이 방금 만든
    #    엔트리는 메모리에만 있다가 사라진다 — ship-check ②-2 가 «음성 없음»으로 잡는다.
    try:
        ledger = json.loads(ledger_p.read_text(encoding="utf-8"))
    except Exception:
        ledger = {}
    warn = 0

    for _role, voice, persona, _tone, lines in SEGS:
        note = (f"{persona}, {_tone} "
                f"아래 줄을 **있는 그대로** 읽어라 — 앞이나 뒤에 없는 말을 붙이지 말고, "
                f"줄을 합치거나 나누지도 마라:")
        PRIME = "자, 시작할게요."          # 희생 줄 — 읽히고 버려진다
        script = "\n".join([PRIME] + [tts_clean(t) for _, t in lines])
        # 🔴 속도를 해시에 섞는다 — 안 섞으면 «속도만 바꿨을 때» 옛 테이크를 그대로 쓴다.
        _rates = "|".join(f"{_rate_of(_role, lid):.3f}" for lid, _ in lines)
        take_id = hashlib.sha1(
            f"{note}|{script}|{voice}|{SPEED}|{_rates}".encode()).hexdigest()[:10]

        onetake = out / (f"_onetake-{_role}.mp3" if _MULTI else "_onetake.mp3")

        # 대본·지시·보이스·속도가 그대로면 다시 안 굽는다 — recompose 가 매번 불러도 안전하게.
        # 원테이크는 «바뀐 줄만»이 없다: 하나라도 바뀌면 편 전체가 다시다 (연속성이 목적이라서).
        if not a.import_audio:
            try:
                old = json.loads(ledger_p.read_text(encoding="utf-8"))
                # 🔴 원장에 쓰는 값과 **같은 식**이어야 한다 — 다르면 스킵이 영원히 안 걸려
                #    매번 다시 굽는다(그리고 그건 조용하다).
                want = {lid: (f"ONETAKE|{voice}|{SPEED * _rate_of(_role, lid):.4f}"
                              f"|0|{take_id}|{t}") for lid, t in lines}
                # 🔴 **이 역할의 줄만** 견준다 — 원장에는 다른 역할 줄도 있으므로 전체
                #    비교(`old == want`)는 역할이 둘인 편에서 **영원히 안 맞는다**.
                # 🔴 **쉼 기록(.gaps.json)도 있어야 «그대로»다** (2026-08-24 · ADR-0057).
                #    안 걸면 쉼 배선을 새로 넣어도 옛 편은 영원히 스킵되어 옛 리듬으로 남는다
                #    — 실제로 그렇게 한 번 헛돌았다. 마지막 줄은 다음 줄이 없어 기록이 없다.
                try:
                    _g_have = json.loads((out / ".gaps.json").read_text(encoding="utf-8"))
                except Exception:
                    _g_have = {}
                _g_need = {lid for lid, _ in lines[:-1]}
                if (all(old.get(k) == v for k, v in want.items())
                        and all((out / f"v-{lid}.mp3").exists() for lid, _ in lines)
                        and _g_need <= set(_g_have)):
                    print(f"· {_role} 테이크 그대로 (take={take_id} · 대본·지시 안 바뀜)")
                    continue
            except Exception:
                pass

        cs = mod("cs", str(ROOT / "scripts/check-storyboard.py"))

        # 컷별 예산 — fit-to-voice 와 같은 산식: 클립 − 줄 사이 숨. scene 컷만 클립에 묶인다
        GAP = 0.15
        budget = {}
        line_cut = {}                         # 줄 id → 컷 번호
        for c in d.get("cuts", []):
            n_lines = len(vd.lines_of(c))
            for i in range(n_lines):
                line_cut[f"{c['n']}-{i}"] = c["n"]
            if c.get("kind") == "scene" and n_lines:
                # 🔴 **clipFrom 을 더는 빼지 않는다** (2026-08-23 · ADR-0044 이후).
                # 옛 전제: clipFrom 은 고정이고 그만큼 클립 가용이 줄어든다.
                # 지금: 한 항목이 3컷으로 늘어 **클립 하나를 나눠 쓰고**, 남은 자리가 모자라면
                # clipFrom 이 **0 으로 되감긴다**(스토리보드 갱신 · 합성 둘 다 그렇게 잡는다).
                # 그래서 «앞 컷들이 쓴 만큼 빼는» 계산은 이제 틀렸다 — 실측에서 1.3배 음성이
                # 항목마다 5초를 넘자(4.9~7.5초) 멀쩡한 테이크가 «예산 초과»로 3연속 버려졌다.
                # 한 컷이 클립보다 길면 여전히 잘리므로 **컷 하나 기준**으로만 본다.
                budget[c["n"]] = cs.CLIP_SEC - GAP * (n_lines + 1)

        def overflow_of(segs):
            """컷별 (말 초 − 예산) 초과. 비면 전 컷이 클립에 들어간다."""
            per_cut = {}
            for i, (lid, _) in enumerate(lines):
                per_cut.setdefault(line_cut[lid], 0.0)
                # 🔴 `segs` 는 **원속도** 자리다(위 synth 주석) — 실제로 나갈 길이는 그걸
                #    SPEED 로 나눈 값이다. 안 나누면 예산 검사가 1.6배 빠른 음성을
                #    1.0배 길이로 재서 «넘친다»고 멀쩡한 테이크를 버린다.
                per_cut[line_cut[lid]] += ((segs[i][1] - segs[i][0])
                                           / (SPEED * _rate_of(_role, lid)))
            return {n: round(sec - budget[n], 2)
                    for n, sec in per_cut.items() if n in budget and sec > budget[n]}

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
                # 🔴 **숫자를 다르게 읽었나** (2026-08-24 사용자 «떼쓰는 아이 335명인데
                #    선생님은 355명이라고 하네»). 유사도로는 안 걸린다 — 한 글자만 달라서
                #    0.97 이 나온다. 그런데 **수치는 이 계정의 신뢰 장치**라(절대룰 7 ·
                #    연구 카드) 한 자리가 틀리면 편이 통째로 거짓이 된다. 자막에 숫자가
                #    있으면 들린 말에도 **같은 숫자**가 있어야 한다.
                #    🔴 한글 수사로 읽는 건 정상이다(「3위」→「삼위」) — 그때는 들린 말에
                #    아라비아 숫자가 아예 없으므로 «다른 숫자를 말했다»만 잡는다.
                _tn = re.findall(r"\d+", tts_clean(text))
                _hn = re.findall(r"\d+", str(heard))
                if _tn and _hn and set(_tn) != set(_hn):
                    bad.append((lid, text + f" ⟨숫자 {'·'.join(_tn)} → {'·'.join(_hn)}⟩", heard))
                    continue
                # 🔴 **더듬었나** (2026-08-24 사용자 «약 약해보일까봐요 와 같이 tts 녹음이
                #    잘 안 됐다»). 유사도로는 안 걸린다 — 「약 약해 보일까 봐요」 vs
                #    「약해 보일까 봐요」는 0.9 를 넘어 **통과했다**. 다음 줄 섞임(아래)과
                #    같은 형태의 구멍이다: 자막이 통째로 들어 있으면 유사도가 안 떨어진다.
                #    검출: 들린 말에서 **앞 낱말이 뒤 낱말의 시작 조각**인 자리를 찾는다
                #    (「약」+「약해」). 자막에도 그 형태가 있으면(의도한 반복) 넘어간다.
                _hw = str(heard).split()
                _tw = tts_clean(text).split()
                _st = lambda ws: {j for j in range(len(ws) - 1)
                                  if ws[j] and ws[j + 1].startswith(ws[j]) and ws[j] != ws[j + 1]}
                _stut = _st(_hw) - _st(_tw)
                if _stut:
                    _at = sorted(_stut)[0]
                    bad.append((lid, text + f" ⟨더듬음 «{_hw[_at]} {_hw[_at + 1]}»⟩", heard))
                    continue
                # 🔴 **다음 줄이 딸려 들어왔나** — 유사도로는 안 걸린다(위 주석).
                #    이 조각을 «자막 + 다음 줄 앞머리» 와 견줘서 그쪽이 더 닮으면 섞인 것이다.
                if i + 1 < len(lines):
                    nxt = tts_clean(lines[i + 1][1])[:6]
                    if nxt and va.similarity(text + nxt, heard) > va.similarity(text, heard) + 0.05:
                        bad.append((lid, text + " ⟨+다음 줄⟩", heard))
            (out / "_seg-verify.mp3").unlink(missing_ok=True)
            return bad

        if a.import_audio:
            if pathlib.Path(a.import_audio).resolve() != onetake.resolve():
                subprocess.run(["cp", a.import_audio, str(onetake)], check=True)
            print(f"▶ 외부 테이크 분할 · {len(lines)}줄 · 화자={_role}({voice})")
            segs = split_of(onetake)
            if segs is None:
                sys.exit("❌ 이 테이크는 정렬·분할할 수 없다")
            for n, over in overflow_of(segs).items():
                print(f"  ⚠️ 컷{n}: 예산 {over:+.1f}초 초과 — S38 이 막을 것이다 (사람이 승인한 테이크라 계속)")
            bad = verify_take(onetake, segs)
            if bad:
                for lid, text, heard in bad:
                    print(f"  ✗ {lid} 자막 「{text}」 ≠ 들림 「{heard}」")
                sys.exit(f"❌ 분할해도 자막과 안 맞는 줄 {len(bad)}개 — 이 테이크는 못 쓴다")
        else:
            # 🔴 «예산 통과 + 자막↔음성 1:1» 를 다 만족하는 테이크가 나올 때까지 굴린다 —
            #    줄단위 시절 «짧은 테이크 재굴림»의 편 단위 판. 반쯤 맞는 테이크는 안 쓴다.
            print(f"▶ 원테이크 · {len(lines)}줄 · 화자={_role}({voice}) · atempo {SPEED} · 최대 {TAKES}회")
            segs = None
            for k in range(1, TAKES + 1):
                take_p = out / f"_onetake-try{k}-{_role}.mp3"
                synth_onetake(env_key(), note, script, voice, take_p)
                segs_k = split_of(take_p)
                if segs_k is None:
                    print(f"  ✗ 테이크 {k}: 정렬 실패 — 다시")
                    continue
                over = overflow_of(segs_k)
                if over:
                    print(f"  ✗ 테이크 {k}: {probe(take_p):.1f}초 · 예산 초과 "
                          f"{sum(over.values()):.1f}초 ({', '.join(f'컷{n} +{v}' for n, v in over.items())}) — 다시")
                    continue
                bad = verify_take(take_p, segs_k)
                if bad:
                    for lid, text, heard in bad[:3]:
                        print(f"  ✗ 테이크 {k}: {lid} 「{text}」 ≠ 「{heard}」")
                    print(f"  ✗ 테이크 {k}: 자막↔음성 불일치 {len(bad)}줄 — 다시")
                    continue
                print(f"  · 테이크 {k}: {probe(take_p):.1f}초 · 예산 ✓ · 자막↔음성 1:1 ✓")
                subprocess.run(["mv", str(take_p), str(onetake)], check=True)
                segs = segs_k
                break
            for p in out.glob(f"_onetake-try*-{_role}.mp3"):
                p.unlink()
            if segs is None:
                sys.exit(f"❌ {TAKES}회 안에 «예산+정렬»을 다 만족하는 테이크가 없다 — "
                         f"자막을 줄이거나 TAKES 를 늘려라 (당김으로 풀지 않는다)")
        print(f"  ✓ 테이크 {probe(onetake):.1f}초 · take={take_id}")

        # 🔴 **화자가 실제로 쉰 만큼을 기록한다** (2026-08-24 사용자 «거짓말은 음성이 뭔가
        #    끊긴다»). `edges_from` 은 침묵을 버리고 `fit-to-voice` 가 **모든 줄 뒤에 똑같이
        #    0.15초**를 얹는다. 마트편처럼 줄이 어절 끝에서 끊기면 그 상수가 자연스럽지만,
        #    거짓말편은 D7(끊어 잇기)로 **문장 한가운데**를 쪼갠다 —
        #    「아이가 거짓말하는」 / 「순간 세 가지예요」 사이에 화자는 안 쉬었는데
        #    파이프라인이 0.15초를 끼워 넣어 끊겨 들렸다. 실측: 24줄 중 13곳이 문장 중간.
        #    👉 버리지 말고 남긴다. 다음 줄과의 실제 간격(원속도)을 그 줄의 실효 속도로
        #       나눠 «들리는 쉼»으로 적는다. `fit-to-voice` 가 상수 대신 이걸 쓴다.
        _gaps = {}
        for i, (lid, _t) in enumerate(lines):
            if i + 1 < len(lines):
                _raw = max(0.0, segs[i + 1][0] - segs[i][1])
                _gaps[lid] = round(_raw / (SPEED * _rate_of(_role, lid)), 3)
        _gp = out / ".gaps.json"
        try:
            _old_g = json.loads(_gp.read_text(encoding="utf-8"))
        except Exception:
            _old_g = {}
        _old_g.update(_gaps)
        _gp.write_text(json.dumps(_old_g, ensure_ascii=False, indent=1), encoding="utf-8")

        for i, (lid, text) in enumerate(lines):
            seg = out / f"v-{lid}.mp3"
            # 🔴 당김은 **여기서** 건다 (위 synth 주석). 자를 자리는 원속도 기준이고,
            #    잘라낸 줄만 SPEED 로 압축한다 — 정렬 정확도와 빠른 말투를 둘 다 얻는다.
            # 🔴 `-ss/-t` 를 **`-i` 앞**에 둔다 = 입력 탐색. 뒤에 두면 «출력» 옵션이라
            #    atempo 가 먼저 걸리고 그 압축된 타임라인에 자를 자리를 대게 된다 —
            #    segs 는 원속도 자리라 뒤로 갈수록 어긋나고, 끝쪽 줄은 **빈 파일**이 나온다
            #    (실측: 말안듣 v-9-0 이 0바이트로 나와 ffprobe 가 죽었다).
            _a, _b = segs[i]
            _sp = SPEED * _rate_of(_role, lid)
            subprocess.run(["ffmpeg", "-y", "-ss", f"{_a:.3f}", "-t", f"{_b - _a:.3f}",
                            "-i", str(onetake), "-filter:a", f"atempo={_sp:.4f}",
                            "-c:a", "libmp3lame", "-q:a", "4", str(seg)],
                           check=True, capture_output=True)
            sec = probe(seg)
            # 이상치 경고만 — 판정은 사람 귀가 한다. maxsec 은 줄단위 회귀(gen-voice.sh)와 동일
            maxsec = cs.cap_width(text) * 0.22 + 1.2
            flag = ""
            if sec > maxsec * 1.6 or sec < 0.35:
                flag = "  ⚠️ 길이 이상 — 경계가 밀렸을 수 있다. 들어보고 판단"
                warn += 1
            print(f"  · v-{lid:5s} {sec:4.1f}초 (자막폭 기대 ≤{maxsec:.1f}){flag}  「{text[:16]}」")
            # 🔴 원장 마지막 칸은 언제나 자막이다 (ship-check ②-2 계약)
            ledger[lid] = f"ONETAKE|{voice}|{_sp:.4f}|0|{take_id}|{text}"
        # 이번 편에 없는 옛 줄 엔트리는 지운다 — 남기면 --changed 류가 유령 줄을 본다
    # 🔴 **전 역할**을 센다 — 한 역할만 세면 남의 역할 줄을 지운다 (ADR-0056)
    keep = {lid for _s in SEGS for lid, _ in _s[-1]}
    ledger = {k: v for k, v in ledger.items() if k in keep}
    ledger_p.write_text(json.dumps(ledger, ensure_ascii=False, indent=2), encoding="utf-8")
    _tot = sum(len(_s[-1]) for _s in SEGS)
    _roles = " + ".join(f"{_s[0]}({len(_s[-1])})" for _s in SEGS)
    print(f"✅ {_tot}줄 분할 · {_roles} · 원장 갱신"
          f"{f' · ⚠️ {warn}건 확인 필요' if warn else ''}")


if __name__ == "__main__":
    main()
