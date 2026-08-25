#!/usr/bin/env python3
"""연구 선생님 줄만 Typecast 로 굽는다 — 원테이크(Gemini) «뒤»에 덧대는 패스.

    python3 scripts/gen-voice-teacher.py output/drafts/{슬러그}

🔴 왜 생겼나 (2026-08-25 사용자 확정 「Typecast-dad 로 가자」):
  선생님 목소리를 남자·아빠 결로 바꾸는데, Gemini 남성 보이스를 음높이 실측으로 걸러보니
  둘뿐이었고(153·139Hz) 사용자가 **제품이 쓰는 아빠 액터**(personas.ts · 125.5Hz)를 골랐다.
  같은 배우가 앱에서 동화를 읽고 릴스에서 연구를 설명한다 — 목소리가 곧 브랜드 서명이 된다.

🔴 원테이크(ADR-0039)를 되돌리는 게 아니다. 원테이크는 Gemini 가 호출마다 낭독을
  리롤하는 문제(한 편에서 음높이 한 옥타브)의 해법이었다. Typecast ssfm 은 액터가
  고정이라 그 병이 없다 — 그래서 선생님 구간은 **줄단위 호출**로 돌아가도 되고,
  오히려 이득이 있다: 무음 경계 쪼개기가 없으니 STT 검증도, 경계 자름 소리도 없다.
  (이야기 화자(parent·child)는 원테이크 그대로다 — 이 스크립트는 rcard 줄만 만진다.)

🔴 속도는 상수가 아니라 **보정**이다. 이야기 화자(Gemini + atempo)와 선생님(Typecast
  native tempo)은 엔진이 달라 같은 숫자가 같은 빠르기가 아니다. 그래서 이 스크립트는
  ① 편의 «이야기 줄» mp3 들에서 실제 말속도(폭/초)를 재고
  ② 선생님 첫 줄을 tempo 1.0 으로 구워 말속도를 잰 뒤
  ③ 둘의 비로 tempo 를 계산해 전 줄을 굽는다.
  이야기 속도가 바뀌면(d8 의 SPEED 개편 등) 선생님도 자동으로 따라온다 — 상수를 두면
  한쪽만 고쳐질 때마다 어긋난다(오늘 병합에서 정확히 그 사고를 봤다).

호출 순서 (음성판 고정 순서에 한 칸 끼어든다):
  gen-voice-onetake(이야기) → **gen-voice-teacher(연구)** → fit-to-voice → stills-to-clips
  → render-reel-frames → compose-reel
  🔴 fit-to-voice «앞»이어야 한다 — fit 은 줄 mp3 길이를 ffprobe 로 재서 자리를 쓴다.
"""
from __future__ import annotations
import os
import sys
import subprocess
import json, os, pathlib, subprocess, sys, time, urllib.request
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
_halt = os.path.join(os.path.dirname(os.path.abspath(__file__)), "halt.sh")
if os.path.exists(_halt) and subprocess.run([_halt, "check", "voice"]).returncode == 3:
    sys.exit(3)

ROOT = pathlib.Path(__file__).resolve().parent.parent
ENDPOINT = "https://api.typecast.ai/v1/text-to-speech"
MODEL = "ssfm-v30"

# 🔴 제품 personas.ts 의 아빠 액터 그대로 (2026-08-25 사용자 청음 확정 · 125.5Hz).
#    바꿀 일이 생기면 여기 하나만 바꾼다 — acting-map voices 는 Gemini 이름 공간이라
#    엔진이 다른 이 값을 거기 섞지 않는다(섞으면 원테이크가 Gemini 보이스로 오해한다).
ACTOR = os.environ.get("TEACHER_ACTOR", "tc_686dc43ebd6351e06ee64d74")
EMOTION = "normal"          # 연구 선생님 — 담담·또렷 (acting-map personas.teacher 와 같은 결)
TEMPO_MAX = 1.5             # Typecast tempo 안전 상한 — 그 위는 발음이 뭉개진다

# 자막 폭(가중) — check-storyboard 와 같은 계산. 말속도를 «폭/초»로 잰다.
def width(t: str) -> float:
    s = 0.0
    for ch in t:
        s += 0.35 if ch.isspace() else (1.0 if "가" <= ch <= "힣" else 0.55)
    return s

def dur(p) -> float:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout.strip()
    return float(out) if out else 0.0

def api_key() -> str:
    env = os.environ.get("TYPECAST_API_KEY")
    if env and env.isascii() and len(env) > 20:
        return env
    vals = []
    envp = ROOT / ".env"
    if envp.exists():
        for line in envp.read_text(encoding="utf-8").splitlines():
            if line.startswith("TYPECAST_API_KEY="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
                if v.isascii() and len(v) > 20:
                    vals.append(v)
    if not vals:
        sys.exit("❌ TYPECAST_API_KEY 없음 → .env (docs/USER-TASKS.md U4-1)")
    return vals[-1]

def synth(key: str, text: str, tempo: float) -> bytes:
    body = {"voice_id": ACTOR, "text": text, "model": MODEL, "language": "kor",
            "output": {"audio_format": "mp3", "audio_tempo": round(tempo, 3),
                       "audio_pitch": 0, "volume": 100},
            "prompt": {"emotion_preset": EMOTION}}
    req = urllib.request.Request(ENDPOINT, data=json.dumps(body).encode(), method="POST",
                                 headers={"X-API-KEY": key, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()

def main():
    if len(sys.argv) != 2:
        sys.exit("사용법: gen-voice-teacher.py output/drafts/{슬러그}")
    folder = pathlib.Path(sys.argv[1])
    d = json.loads((folder / "storyboard.json").read_text(encoding="utf-8"))
    vd = folder / "voice"
    vd.mkdir(exist_ok=True)

    story, teach = [], []   # (컷n, 줄i, 문장)
    for c in d["cuts"]:
        for i, line in enumerate(c.get("vo") or []):
            (teach if c.get("rcard") else story).append((c["n"], i, line))
    if not teach:
        sys.exit("❌ rcard 줄이 없다 — 연구 구간이 없는 편이다")

    # ① 이야기 말속도 실측 — 원테이크가 이미 구워둔 줄 파일에서
    rates = []
    for n, i, line in story:
        p = vd / f"v-{n}-{i}.mp3"
        if p.exists() and (t := dur(p)) > 0.3:
            rates.append(width(line) / t)
    if not rates:
        sys.exit("❌ 이야기 줄 mp3 가 없다 — gen-voice-onetake 를 먼저 돌려라 (순서 고정)")
    rates.sort()
    target = rates[len(rates) // 2]          # 중앙값 — 짧은 줄의 요동을 버린다

    key = api_key()

    # ② 선생님 기준 말속도 — 제일 긴 줄 하나를 tempo 1.0 으로
    ref_n, ref_i, ref_line = max(teach, key=lambda t: width(t[2]))
    probe = vd / ".teacher-probe.mp3"
    probe.write_bytes(synth(key, ref_line, 1.0))
    base = width(ref_line) / dur(probe)
    tempo = min(max(target / base, 1.0), TEMPO_MAX)
    print(f"▶ 이야기 {target:.2f} 폭/초 · 선생님@1.0 {base:.2f} 폭/초 → tempo {tempo:.3f}"
          + ("  ⚠️ 상한에 걸림 — 이야기가 그만큼 빠르다" if tempo >= TEMPO_MAX else ""))

    # ③ 전 줄 굽기
    for n, i, line in teach:
        out = vd / f"v-{n}-{i}.mp3"
        out.write_bytes(synth(key, line, tempo))
        print(f"  ✓ v-{n}-{i}  {dur(out):.2f}초  「{line}」")
        time.sleep(0.3)
    probe.unlink(missing_ok=True)
    print(f"✅ 연구 선생님 {len(teach)}줄 · Typecast {ACTOR[:14]}… · tempo {tempo:.3f}")
    print("   다음: fit-to-voice → stills-to-clips → render → compose (순서 고정)")

if __name__ == "__main__":
    main()
