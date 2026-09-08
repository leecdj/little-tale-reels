#!/usr/bin/env python3
"""storyboard.json 의 `vo`(대사)를 배역·감정별로 Typecast 음성으로 만든다.

왜 필요한가: 릴스에 목소리를 얹기로 했는데(ADR-0011), 대사마다 배역·감정·속도를
손으로 맞추면 편마다 톤이 흔들린다. 배역과 감정은 `storyboard.json` 이 이미 들고 있으니
여기서 기계적으로 매핑한다.

🔴 배역 보이스는 **제품과 같은 것**을 쓴다 (`wonder-words-ai` `_shared/tts/personas.ts`).
   릴스를 본 부모가 앱을 열었을 때 같은 목소리가 나와야 브랜드가 이어진다.
   아이 보이스는 제품에서 6후보 청음으로 확정한 것이다(2026-07-16).

🔴 키는 **마케팅 전용** `TYPECAST_API_KEY` 만 쓴다. 제품 키로 폴백하지 않는다 —
   제품 크레딧이 마르면 결제 고객의 읽어주기가 통째로 멈춘다
   (`docs/COST.md` 함정 · `gen-scene.sh` 와 같은 규율).

사용법:
  python3 scripts/gen-voice.py output/drafts/{슬러그}
  → {폴더}/voice/v-{컷번호}.mp3
"""
import argparse
import json
import os
import pathlib
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
ENDPOINT = "https://api.typecast.ai/v1/text-to-speech"
MODEL = "ssfm-v30"   # 제품 typecastAdapter.ts 와 동일
LANG = "kor"

# 배역 → (actor_id, tempo). actor_id 는 제품 personas.ts 의 확정값.
# tempo: 제품은 "책 읽어주기"라 0.9 지만, 릴스는 짧은 포맷이라 빠르다
# (2026-08-08 사용자 청음 확정 — 0.9 는 늘어지고 1.15 는 따뜻함이 날아간다).
# 🔴 **TTS 는 항상 1.10 이상이다** (2026-08-19 사용자 지시 — 「음성 읽기 TTS 는 항상 빠르게
#    해야 돼. 1.1 로 항상 해야 돼. 1.0 말고」). 배역별로 다르게 두지 않는다 —
#    한 편 안에서 속도가 갈리면 같은 아이가 컷마다 다른 사람처럼 들린다.
#
# ⚠️ **여기는 릴스 속도를 정하지 않는다.** 처음에 「우리 릴스는 대부분 child 라 여기가
#    실효 속도를 정한다」고 적었는데 **틀렸다**. 릴스 목소리는 `gen-voice.sh`(Gemini TTS)가
#    굽고 속도는 `brand/acting-map.json` 의 `base.speed` + 톤 델타에서 나온다(1.10~1.25).
#    이 파일은 옛 Typecast 경로이고 **부르는 곳이 지금 하나도 없다** —
#    「1.1 로 고쳤다」고 말하면서 실제로는 아무것도 안 바뀐 상태를 한 번 만들었다.
#    사용자 규칙의 실제 강제 지점은 `scripts/acting-direction.py` 의 `SPEED_FLOOR` 다.
CAST = {
    "child":   ("tc_632a759503f3cb7b9c8a717b", 1.10),
    "mom":     ("tc_68ddea1e462b169ddd20b74d", 1.10),
    "dad":     ("tc_686dc43ebd6351e06ee64d74", 1.10),
    # 이야기 선생님 — 제품에 없는 배역이라 Typecast 웹에서 직접 고른 액터다
    # (2026-08-08 사용자 선정: 40대 전문직 여성 톤. API 로는 보이스 목록 조회가 401 이라 웹에서 고른다).
    # 캐릭터가 정장 입은 40대라 grandma 보이스와 안 맞아 교체했다.
    "teacher": ("tc_673eca75a1aae856ff42b80e", 1.05),
}

# 감정 태그(card-map.json 키) → Typecast emotion_preset.
# 작가가 감정을 따로 안 적어도 목소리가 장면을 따라가게 하는 다리다.
# ssfm-v30 프리셋: normal | happy | sad | angry | whisper | toneup | tonedown
EMOTION = {
    "이별": "sad", "좌절": "sad",
    "쉼": "whisper",
    "기쁨": "happy", "놀이": "happy", "관계": "happy",
    "호기심": "normal", "다짐": "normal", "전개": "normal",
}
DEFAULT_EMOTION = "normal"


def api_key():
    """마케팅 .env 의 TYPECAST_API_KEY. 여러 줄이면 **쓸 수 있는 마지막 값**을 쓴다.

    자리표시자를 지우지 않고 실제 키를 덧붙이는 실수가 있었다(2026-08-08) —
    비ASCII/짧은 값은 건너뛴다.
    """
    env = os.environ.get("TYPECAST_API_KEY")
    if env and env.isascii() and len(env) > 20:
        return env
    path = ROOT / ".env"
    vals = []
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.startswith("TYPECAST_API_KEY="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
                if v.isascii() and len(v) > 20:
                    vals.append(v)
    if not vals:
        sys.exit("❌ 마케팅 TYPECAST_API_KEY 없음 → .env (docs/USER-TASKS.md U4-1)")
    return vals[-1]


def synth(key, text, speaker, emotion):
    actor, tempo = CAST[speaker]
    body = {
        "voice_id": actor, "text": text, "model": MODEL, "language": LANG,
        "output": {"audio_format": "mp3", "audio_tempo": tempo,
                   "audio_pitch": 0, "volume": 100},
        "prompt": {"emotion_preset": emotion},
    }
    req = urllib.request.Request(
        ENDPOINT, data=json.dumps(body).encode(), method="POST",
        headers={"X-API-KEY": key, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", help="output/drafts/{슬러그}")
    a = ap.parse_args()

    folder = pathlib.Path(a.folder)
    src = folder / "storyboard.json"
    if not src.exists():
        sys.exit(f"❌ storyboard.json 없음: {src}")
    d = json.loads(src.read_text(encoding="utf-8"))

    out = folder / "voice"
    out.mkdir(exist_ok=True)
    key = api_key()
    made = 0

    for c in d["cuts"]:
        vo = c.get("vo")
        if not vo:
            continue
        # 드라마는 주고받는다 — 한 컷에 대사가 여러 줄일 수 있다.
        # 옛 스키마(dict 하나)도 받아준다.
        lines = vo if isinstance(vo, list) else [vo]
        for i, line in enumerate(lines):
            speaker = line.get("speaker")
            if speaker not in CAST:
                sys.exit(f"❌ 컷{c['n']}: 알 수 없는 배역 {speaker!r} (가능: {', '.join(CAST)})")
            # 감정은 line.emotion 이 우선, 없으면 컷의 감정 태그에서 끌어온다
            emo = line.get("emotion") or EMOTION.get(c.get("emotion", ""), DEFAULT_EMOTION)
            text = line["text"]
            try:
                data = synth(key, text, speaker, emo)
            except urllib.error.HTTPError as e:
                detail = e.read()[:200].decode(errors="replace")
                sys.exit(f"❌ 컷{c['n']}-{i} 합성 실패 {e.code}: {detail}")
            (out / f"v-{c['n']}-{i}.mp3").write_bytes(data)
            print(f"  ✓ 컷{c['n']}-{i} · {speaker} · {emo} · {len(data)//1024}KB  「{text[:22]}」")
            made += 1

    if not made:
        print("⚠️ 대사(vo)가 있는 컷이 없습니다 — 무음으로 갑니다")
    else:
        print(f"✅ {out}/ · {made}개")


if __name__ == "__main__":
    main()
