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
SPEED = float(os.environ.get("SPEED", "1.2"))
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
        subprocess.run(["ffmpeg", "-y", "-f", "s16le", "-ar", "24000", "-ac", "1",
                        "-i", str(pcm), "-filter:a", f"atempo={SPEED}",
                        "-q:a", "4", str(out_mp3)], check=True, capture_output=True)
        pcm.unlink()
        return
    sys.exit(f"❌ 원테이크 {TAKES}회 모두 실패")


PAD = 0.06   # 세그먼트 가장자리에 남기는 숨 — 자르는 소리가 안 나는 최소치


def find_boundaries(audio, need):
    """문장 사이 무음 need 개를 (시작, 끝) 구간으로 돌려준다. 모자라면 문턱을 낮춰 재시도.

    🔴 세그먼트는 무음 **가장자리**에서 자른다(중간점 아님). 중간점으로 자르면 문장 사이
    침묵 절반씩이 양쪽 세그먼트에 들어가는데, 합성이 줄 사이 숨(GAP)을 **또** 얹어서
    같은 침묵을 두 번 산다 — 첫 실행에서 컷 예산 0.4초 초과의 정체가 이것이었다.
    """
    total = probe(audio)
    for noise, d in [("-35dB", 0.28), ("-35dB", 0.20), ("-30dB", 0.15), ("-27dB", 0.12)]:
        out = subprocess.run(
            ["ffmpeg", "-i", str(audio), "-af", f"silencedetect=noise={noise}:d={d}",
             "-f", "null", "-"], capture_output=True, text=True).stderr
        starts = [float(m) for m in re.findall(r"silence_start: ([\d.]+)", out)]
        ends = [float(m) for m in re.findall(r"silence_end: ([\d.]+)", out)]
        sil = []
        for s in starts:
            e = next((x for x in ends if x > s), total)
            if s > 0.3 and e < total - 0.3:      # 머리·꼬리 무음은 경계가 아니다
                sil.append((e - s, s, e))
        if len(sil) >= need:
            picked = sorted(sorted(sil, reverse=True)[:need], key=lambda x: (x[1]))
            return [(s, e) for _, s, e in picked]
    return None                           # 경계 부족 — 호출부가 테이크를 다시 굴린다


def edges_from(silences, total):
    """무음 구간 목록 → 세그먼트 (시작, 끝) 목록. 무음은 버리고 숨 PAD 만 남긴다."""
    segs = []
    cur = 0.0
    for s, e in silences:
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
    voice = (vmap.get("voices") or {}).get(speaker)
    persona = (vmap.get("personas") or {}).get(speaker, "")
    if not voice:
        sys.exit(f"❌ acting-map voices 에 화자 {speaker!r} 가 없다")

    # 줄 목록 — gen-voice.sh 와 같은 원천(storyboard × lines_of)
    lines = []                            # (id, 자막 원문)
    for c in d.get("cuts", []):
        for i, t in enumerate(vd.lines_of(c)):
            lines.append((f"{c['n']}-{i}", t))
    if not lines:
        sys.exit("❌ 자막 줄이 없다")

    # 🔴 «빠른 템포» 는 예산 때문이고, «문장 사이 쉼» 은 분할 경계 때문이다 — 빼면 둘 다 깨진다
    note = (f"{persona}, 방금 겪은 일을 떠올리며 자연스럽게. 빠른 템포로, "
            f"문장 사이만 또렷이 쉬고. 인용 대사는 살짝 흉내내듯:")
    script = "\n".join(tts_clean(t) for _, t in lines)
    take_id = hashlib.sha1(
        f"{note}|{script}|{voice}|{SPEED}".encode()).hexdigest()[:10]

    out = folder / "voice"
    out.mkdir(exist_ok=True)
    onetake = out / "_onetake.mp3"

    # 대본·지시·보이스·속도가 그대로면 다시 안 굽는다 — recompose 가 매번 불러도 안전하게.
    # 원테이크는 «바뀐 줄만»이 없다: 하나라도 바뀌면 편 전체가 다시다 (연속성이 목적이라서).
    ledger_p = out / ".lines.json"
    if not a.import_audio:
        try:
            old = json.loads(ledger_p.read_text(encoding="utf-8"))
            want = {lid: f"ONETAKE|{voice}|{SPEED}|0|{take_id}|{t}" for lid, t in lines}
            if old == want and all((out / f"v-{lid}.mp3").exists() for lid, _ in lines):
                print(f"· 원테이크 그대로 (take={take_id} · 대본·지시 안 바뀜)")
                return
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
            # 🔴 clipFrom 을 뺀다 — 앞을 잘라 쓴 클립(방향 손질 등)은 가용이 그만큼 짧다.
            #    첫 배선 때 이걸 빼먹어 컷5(clipFrom 1.42)가 합성 직전 검사에서 죽었다.
            budget[c["n"]] = cs.CLIP_SEC - float(c.get("clipFrom") or 0) - GAP * (n_lines + 1)

    def overflow_of(segs):
        """컷별 (말 초 − 예산) 초과. 비면 전 컷이 클립에 들어간다."""
        per_cut = {}
        for i, (lid, _) in enumerate(lines):
            per_cut.setdefault(line_cut[lid], 0.0)
            per_cut[line_cut[lid]] += segs[i][1] - segs[i][0]
        return {n: round(sec - budget[n], 2)
                for n, sec in per_cut.items() if n in budget and sec > budget[n]}

    def split_of(audio):
        total = probe(audio)
        silences = find_boundaries(audio, len(lines) - 1)
        return None if silences is None else edges_from(silences, total)

    if a.import_audio:
        subprocess.run(["cp", a.import_audio, str(onetake)], check=True)
        print(f"▶ 외부 테이크 분할 · {len(lines)}줄 · 화자={speaker}({voice})")
        segs = split_of(onetake)
        if segs is None:
            sys.exit("❌ 무음 경계가 모자라다 — 이 테이크는 분할할 수 없다")
        for n, over in overflow_of(segs).items():
            print(f"  ⚠️ 컷{n}: 예산 {over:+.1f}초 초과 — S38 이 막을 것이다 (사람이 승인한 테이크라 계속)")
    else:
        # 🔴 예산을 지키는 테이크가 나올 때까지 굴린다 — 줄단위 시절 «짧은 테이크 재굴림»의 편 단위 판
        print(f"▶ 원테이크 · {len(lines)}줄 · 화자={speaker}({voice}) · atempo {SPEED} · 최대 {TAKES}회")
        best = None                       # (초과합, take경로, segs)
        for k in range(1, TAKES + 1):
            take_p = out / f"_onetake-try{k}.mp3"
            synth_onetake(env_key(), note, script, voice, take_p)
            segs_k = split_of(take_p)
            if segs_k is None:
                print(f"  ✗ 테이크 {k}: 무음 경계 부족 — 다시")
                continue
            over = overflow_of(segs_k)
            over_sum = sum(over.values())
            print(f"  · 테이크 {k}: {probe(take_p):.1f}초 · 예산 초과 "
                  + (f"{over_sum:.1f}초 ({', '.join(f'컷{n} +{v}' for n, v in over.items())})" if over else "없음 ✓"))
            if best is None or over_sum < best[0]:
                best = (over_sum, take_p, segs_k)
            if not over:
                break
        if best is None:
            sys.exit(f"❌ {TAKES}회 모두 분할 실패")
        over_sum, take_p, segs = best
        if over_sum > 0:
            sys.exit(f"❌ {TAKES}회 굴려도 예산 초과 {over_sum:.1f}초 — "
                     f"자막을 줄이거나 클립을 새로 구워라 (당김으로 풀지 않는다)")
        subprocess.run(["mv", str(take_p), str(onetake)], check=True)
        for p in out.glob("_onetake-try*.mp3"):
            p.unlink()
    print(f"  ✓ 테이크 {probe(onetake):.1f}초 · take={take_id}")

    try:
        ledger = json.loads(ledger_p.read_text(encoding="utf-8"))
    except Exception:
        ledger = {}
    warn = 0
    for i, (lid, text) in enumerate(lines):
        seg = out / f"v-{lid}.mp3"
        subprocess.run(["ffmpeg", "-y", "-i", str(onetake),
                        "-ss", f"{segs[i][0]:.3f}", "-to", f"{segs[i][1]:.3f}",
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
        ledger[lid] = f"ONETAKE|{voice}|{SPEED}|0|{take_id}|{text}"
    # 이번 편에 없는 옛 줄 엔트리는 지운다 — 남기면 --changed 류가 유령 줄을 본다
    keep = {lid for lid, _ in lines}
    ledger = {k: v for k, v in ledger.items() if k in keep}
    ledger_p.write_text(json.dumps(ledger, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"✅ {len(lines)}줄 분할 · 원장 갱신{f' · ⚠️ {warn}건 확인 필요' if warn else ''}")


if __name__ == "__main__":
    main()
