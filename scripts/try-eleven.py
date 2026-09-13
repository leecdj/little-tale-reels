#!/usr/bin/env python3
"""ElevenLabs v3 청음 시험 — 아이(또는 선생님) 목소리 후보를 같은 대사로 굽는다 (2026-09-13 · 사용자
「아이 목소리 아직 이상해, ElevenLabs v3 로 시험해봐」).

🔴 파이프라인이 아니다 — 시험 도구다. 결과 mp3 는 스크래치에 두고, 채택은 ADR 로 한다(ADR-0376 의
   Alternatives 가 «품질이 이유면 재론» 이라고 열어 둔 자리 · ADR-0039 가 비용으로 기각했던 것).

준비: `.env` 에  ELEVENLABS_API_KEY=...  한 줄 (elevenlabs.io → 프로필 → API Keys). 키는 사람이 넣는다.

    python3 scripts/try-eleven.py --search                       # 한국어·young 공유 목소리 목록 + 미리듣기 URL
    python3 scripts/try-eleven.py --search --gender female --q "child"
    python3 scripts/try-eleven.py --add <public_owner_id>:<voice_id> --name 밀리후보1   # 내 라이브러리에 담기
    python3 scripts/try-eleven.py --voice <voice_id> [--voice <voice_id> ...] --out <폴더>
        [--model eleven_v3] [--stability 0.5] [--speed 1.0] [--tag "[childlike tone]"]
        [--speaker child|teacher] [--episode output/drafts/…]   # 대사는 편에서 그 화자 줄을 가져온다

기본 대사: 그말이안나와 아이 줄 9개(사용자가 «이상하다»고 한 바로 그 편). 각 후보마다
① 원테이크(줄마다 줄바꿈)로 굽고 ② 길이·글자/초를 찍는다. 청음은 사람 몫이다.
"""
import argparse
import json
import os
import pathlib
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
API = "https://api.elevenlabs.io"
DEFAULT_LINES = ["엄마한테는 그냥", "혼자 놀았다고 했어", "사실 그때 놀이터에서", "말이 안 나왔어",
                 "같이 놀자고", "말하는 게 무서워", "인사해야 되나", "다가가면 되나", "그래서 그냥 옆에 앉았어"]


def env_key():
    v = os.environ.get("ELEVENLABS_API_KEY")
    if not v and (ROOT / ".env").exists():
        for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
            if line.startswith("ELEVENLABS_API_KEY="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not v:
        sys.exit("❌ ELEVENLABS_API_KEY 없음 — .env 에 한 줄 넣어라 (elevenlabs.io → API Keys). 키는 사람이 넣는다.")
    return v


def call(key, method, path, body=None, query=None, raw=False):
    url = API + path + (("?" + urllib.parse.urlencode({k: v for k, v in (query or {}).items() if v not in (None, "")})) if query else "")
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"xi-api-key": key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            return r.read() if raw else json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f"❌ {method} {path} → HTTP {e.code}: {e.read()[:300].decode(errors='replace')}")


def search(key, a):
    q = {"language": a.lang, "page_size": 40, "age": a.age, "gender": a.gender, "search": a.q}
    res = call(key, "GET", "/v1/shared-voices", query=q)
    voices = res.get("voices") or []
    print(f"▶ 공유 목소리 {len(voices)}개 (language={a.lang} age={a.age or '-'} gender={a.gender or '-'} q={a.q or '-'})")
    for v in voices:
        print(f"  {v.get('name'):24s} age={v.get('age') or '-':10s} {v.get('gender') or '-':7s} "
              f"accent={v.get('accent') or '-':12s} free={'Y' if v.get('free_users_allowed') else 'n'} "
              f"use={(v.get('use_case') or '-')[:14]:14s}  --add {v.get('public_owner_id')}:{v.get('voice_id')}")
        if v.get("preview_url"):
            print(f"      🔊 {v['preview_url']}")
        if v.get("descriptive") or v.get("description"):
            print(f"      · {(v.get('descriptive') or '')} {(v.get('description') or '')[:120]}")
    print("\n▶ 내 라이브러리 (v2/voices):")
    mine = call(key, "GET", "/v2/voices", query={"page_size": 100})
    for v in mine.get("voices") or []:
        lab = v.get("labels") or {}
        print(f"  {v.get('name'):24s} {v.get('voice_id')}  {lab.get('language') or '-'} {lab.get('age') or '-'} {lab.get('gender') or '-'}  [{v.get('category')}]")


def add(key, a):
    owner, vid = a.add.split(":", 1)
    res = call(key, "POST", f"/v1/voices/add/{owner}/{vid}", body={"new_name": a.name or f"lt-{vid[:6]}"})
    print("✅ 담았다:", res)


def lines_of(a):
    if not a.episode:
        return DEFAULT_LINES
    sb = json.loads((pathlib.Path(a.episode) / "storyboard.json").read_text(encoding="utf-8"))
    base = (sb.get("meta") or {}).get("speaker") or "child"
    out = []
    for c in sb.get("cuts", []):
        vo = c.get("vo") or []
        if isinstance(vo, str):
            vo = [vo]
        who = c.get("voWho") or []
        for i, t in enumerate(vo):
            text = t if isinstance(t, str) else (t.get("text") or "")
            sp = (who[i] if i < len(who) and who[i] else None) or ("teacher" if c.get("rcard") else (c.get("speaker") or base))
            if sp == a.speaker:
                out.append(text.replace("«", "").replace("»", "").replace("//", " ").strip())
    return out


def synth(key, a, voice_id, lines, out):
    text = "\n".join(lines)
    if a.tag:
        text = a.tag + " " + text
    body = {"text": text, "model_id": a.model,
            "voice_settings": {"stability": a.stability, "similarity_boost": 0.75,
                               "style": a.style, "speed": a.speed, "use_speaker_boost": True}}
    if a.model != "eleven_multilingual_v2":
        body["language_code"] = "ko"
    mp3 = call(key, "POST", f"/v1/text-to-speech/{voice_id}", body=body,
               query={"output_format": "mp3_44100_128"}, raw=True)
    out.write_bytes(mp3)
    dur = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(out)],
                               capture_output=True, text=True).stdout.strip() or 0)
    txt = subprocess.run(["ffmpeg", "-i", str(out), "-af", "silencedetect=n=-32dB:d=0.15", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    sil = sum(float(x) for x in re.findall(r"silence_duration: ([\d.]+)", txt))
    chars = sum(len(re.sub(r"[^가-힣0-9]", "", t)) for t in lines)
    return dur, dur - sil, chars


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--search", action="store_true")
    ap.add_argument("--lang", default="ko")
    ap.add_argument("--age", default="young", help="young | middle_aged | old | '' (전부)")
    ap.add_argument("--gender", default="")
    ap.add_argument("--q", default="")
    ap.add_argument("--add", help="public_owner_id:voice_id")
    ap.add_argument("--name")
    ap.add_argument("--voice", action="append", default=[])
    ap.add_argument("--model", default="eleven_v3")
    ap.add_argument("--stability", type=float, default=0.5, help="v3: 0 Creative · 0.5 Natural · 1 Robust")
    ap.add_argument("--style", type=float, default=0.0)
    ap.add_argument("--speed", type=float, default=1.0, help="0.7~1.2 (네이티브)")
    ap.add_argument("--tag", default="", help='v3 오디오 태그 — 예: "[childlike tone]"')
    ap.add_argument("--speaker", default="child")
    ap.add_argument("--episode", help="대사를 가져올 편 폴더 (없으면 그말이안나와 아이 9줄)")
    ap.add_argument("--out", default=str(ROOT / "output" / "held" / "eleven-test"))
    a = ap.parse_args()
    key = env_key()
    if a.search:
        return search(key, a)
    if a.add:
        return add(key, a)
    if not a.voice:
        sys.exit("--search · --add · --voice 중 하나")
    lines = lines_of(a)
    out = pathlib.Path(a.out); out.mkdir(parents=True, exist_ok=True)
    print(f"▶ {a.model} · {len(lines)}줄 · stability {a.stability} · speed {a.speed} · tag {a.tag or '-'} → {out}")
    for vid in a.voice:
        p = out / f"{a.speaker}-{vid[:8]}-{a.model}-s{a.stability}{('-' + a.tag.strip('[]').replace(' ', '_')) if a.tag else ''}.mp3"
        dur, speech, chars = synth(key, a, vid, lines, p)
        print(f"  {vid}  {dur:5.1f}s (말 {speech:.1f}s · {chars}자 → {chars / max(speech, 0.1):.2f} 글자/초)  → {p.name}")
    print("👤 들어보고 고르세요 — 채택은 ADR 로(ADR-0376 Alternatives · ADR-0039 재론 조건 «품질»)")


if __name__ == "__main__":
    main()
