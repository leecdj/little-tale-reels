#!/usr/bin/env python3
"""이야기 줄(자막 대사)을 Typecast «제품 아빠 목소리»로 굽는다 — 원테이크(Gemini) «뒤» 패스.

    TEMPO=2.0 python3 scripts/gen-voice-teacher.py output/drafts/{슬러그}
    TEMPO=1.5 ATEMPO=1.2 python3 …            # Typecast 배속 + ffmpeg atempo 조합

🔴 이름과 하는 일이 어긋난다 — 알고 두는 빚이다. 처음(2026-08-25 오후)에는 «연구 선생님»을
  아빠 목소리로 바꾸는 스크립트였는데, 사용자가 방향을 정정했다:
  「연구 선생님은 그대로 여자고, 영상 자막 대사를 남자 아빠 목소리로 — 이번 영상은
  아빠가 이미지에 나오니까」. 그래서 지금은 **rcard(연구) 줄은 안 건드리고 이야기 줄만**
  굽는다. 선생님은 원테이크(Vindemiatrix)가 그대로 굽는다.
  파일명 개명은 PR #17(정지 신호 훅이 이 파일 머리에 얹힘)이 머지된 뒤에 —
  개명하면 check-harness.py CONTRACTS 배선도 같이 바꿔야 한다(d8 과 합의됨).

🔴 화자 «누구냐»는 편이 정한다. 이 편은 casting=아빠·화면의 감정 주인이 아빠라
  이야기 목소리도 아빠다. 엄마 편이면 이 패스를 안 돌리면 된다(원테이크 Kore 그대로).

🔴 원테이크(ADR-0039)를 되돌리는 게 아니다. 원테이크는 Gemini 가 호출마다 낭독을
  리롤하는 병의 해법이었다. Typecast ssfm 은 액터 고정이라 그 병이 없다 — 줄단위 호출이
  오히려 이득이다: 무음 쪼개기·STT 검증·경계 자름 소리가 통째로 없다.

🔴 속도는 밖에서 받는다(TEMPO 필수). 처음 판은 «이야기 실측에 맞춰 보정»이었는데
  이야기 줄 «자신»을 굽게 되면서 기준이 사라졌다 — 남은 축은 «편 길이 ↔ 낭독 결»이고
  그 트레이드오프는 사용자가 고른다(1.5≈57초 · 1.5×1.2≈53초 · 2.0≈46초 실측 견적).

호출 순서 (음성판 고정 순서 — fit 이 mp3 길이를 ffprobe 로 재서 «앞»이어야 한다):
  gen-voice-onetake(선생님 포함 전체) → **이 패스(이야기 줄 덮어쓰기)** → fit-to-voice
  → stills-to-clips → render-reel-frames → compose-reel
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
ACTOR = os.environ.get("DAD_ACTOR", "tc_686dc43ebd6351e06ee64d74")

# 감정 → Typecast emotion_preset. 옛 릴스 경로(scripts/gen-voice.py)의 확정 매핑을
# 그대로 쓴다 — 2026-08-08 사용자 청음 시절 값이다. EMOTION=normal 로 전부 끌 수 있다.
EMOTION = {"이별": "sad", "좌절": "sad", "쉼": "whisper",
           "기쁨": "happy", "놀이": "happy", "관계": "happy",
           "호기심": "normal", "다짐": "normal", "전개": "normal"}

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

def synth(key: str, text: str, tempo: float, emotion: str) -> bytes:
    body = {"voice_id": ACTOR, "text": text, "model": MODEL, "language": "kor",
            "output": {"audio_format": "mp3", "audio_tempo": round(tempo, 3),
                       "audio_pitch": 0, "volume": 100},
            "prompt": {"emotion_preset": emotion}}
    req = urllib.request.Request(ENDPOINT, data=json.dumps(body).encode(), method="POST",
                                 headers={"X-API-KEY": key, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()

def main():
    if len(sys.argv) != 2:
        sys.exit("사용법: TEMPO=2.0 [ATEMPO=1.2] gen-voice-teacher.py output/drafts/{슬러그}")
    if "TEMPO" not in os.environ:
        sys.exit("❌ TEMPO 를 정해라 — 편 길이와 맞바꾸는 값이라 사용자 결정이다 "
                 "(실측 견적: 1.5≈57초 · 1.5×1.2≈53초 · 2.0≈46초)")
    tempo = float(os.environ["TEMPO"])
    atempo = float(os.environ.get("ATEMPO", "0")) or None
    flat = os.environ.get("EMOTION") == "normal"

    folder = pathlib.Path(sys.argv[1])
    d = json.loads((folder / "storyboard.json").read_text(encoding="utf-8"))
    vd = folder / "voice"
    if not vd.is_dir():
        sys.exit("❌ voice/ 가 없다 — gen-voice-onetake 를 먼저 돌려라 (순서 고정)")

    key = api_key()
    total = 0.0
    n_lines = 0
    for c in d["cuts"]:
        if c.get("rcard"):
            continue                     # 🔴 연구 선생님은 안 건드린다 — Vindemiatrix 그대로
        emo = "normal" if flat else EMOTION.get(str(c.get("emotion") or ""), "normal")
        for i, line in enumerate(c.get("vo") or []):
            out = vd / f"v-{c['n']}-{i}.mp3"
            out.write_bytes(synth(key, line, tempo, emo))
            if atempo:
                tmp = out.with_suffix(".t.mp3")
                subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(out),
                                "-filter:a", f"atempo={atempo}", "-q:a", "3", str(tmp)], check=True)
                tmp.replace(out)
            t = dur(out); total += t; n_lines += 1
            print(f"  ✓ v-{c['n']}-{i}  {t:.2f}초  [{emo}]  「{line}」")
            time.sleep(0.3)
    print(f"✅ 이야기 {n_lines}줄 · Typecast {ACTOR[:14]}… · tempo {tempo}"
          + (f" × atempo {atempo}" if atempo else "") + f" · 발화 합 {total:.1f}초")
    print("   다음: fit-to-voice → stills-to-clips → render → compose (순서 고정)")

if __name__ == "__main__":
    main()
