#!/usr/bin/env bash
# gen-voice.sh 짝 시험 — **대사 컷의 소리를 덮지 않는가** (2026-10-22 신설 · ADR-0738)
#
# 🔴 왜 이 파일이 생겼나. 대사 컷(`clipVoice`)은 그림 1장 + 우리 TTS 1개로 minimax 클립을
#    굽고(ADR-0662), 돌아온 클립에서 `gen-say-clips.split_lines()` 가 **클립의 소리를 떠서**
#    `voice/v-{컷}-{줄}.mp3` 에 넣는다 — `voSec`·`.contig.json` 이 전부 그 조각 길이다.
#    그런데 `gen-voice.sh` 엔 `clipVoice` 가 한 글자도 없어서 그 자리에 TTS 를 덮었다:
#    2026-10-21·10-22 **두 번**, `recompose-reel.sh --keep`(voice 포함) 길에서
#    `v-1-0.mp3` 가 2.276초(클립) → 1.267초(TTS)로 바뀌고 `voSec` 은 2.276 그대로 남았다.
#    두 번 다 사람이 손으로 되돌렸다 — **기계가 없었다.**
#
# 🔴 왜 «돌려서» 보나. 이건 「파일이 어디에 떨어지나」라서 grep 으로는 증명이 안 된다.
#    그래서 TTS 호출만 가짜로 세우고(`curl` 스텁 · 돈 0원 · 네트워크 0) **진짜로 굽는다.**
#    실측으로 옛 코드는 여기서 `voice/v-1-0.mp3` 를 1.22초 → 0.98초로 덮는다.
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0
T="$(mktemp -d "${TMPDIR:-/tmp}/lt-gen-voice-test.$$.XXXXXX")"   # 🔴 $$ (CLAUDE.md §4)
trap 'rm -rf "$T"' EXIT
t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
ok() { echo "  ✓ $1"; }
no() { echo "  ✗ $1"; FAIL=1; }

# ── 픽스처 — **합성 편이다.** 실제 편을 덮지 않는다 (memory: 짝 시험이 굽는 픽스처로) ──
# 🔴 대본만 재고 편에서 가져온다 — `acting-direction.py --check` 가 모든 줄에 연기 지시를
#    요구하므로 손으로 지은 두 줄짜리 대본은 거기서 죽는다. 2026-10-17-오분만은 컷1 이
#    `clipVoice` 인 대사 컷이고 컷2~6 은 보통 컷이라 **둘을 한 픽스처에서 가른다.**
D="$T/2026-10-17-시험"; mkdir -p "$D/voice/_tts" "$T/bin"
cp output/drafts/2026-10-17-오분만/storyboard.json "$D/"
# 클립에서 뜬 조각인 «체» — 길이를 voSec(1.22 · 0.777)과 같게 맞춘다
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=1.22"  -ar 44100 -ac 1 "$D/voice/v-1-0.mp3"
ffmpeg -v error -y -f lavfi -i "sine=f=520:d=0.777" -ar 44100 -ac 1 "$D/voice/v-1-1.mp3"
cp "$D/voice/v-1-0.mp3" "$D/voice/_tts/v-1-0.mp3"   # 참조 TTS 원본이 이미 보관된 편

# TTS 스텁 — 1초치 무음 PCM 을 Gemini 응답 모양으로 돌려준다 (과금 0 · 네트워크 0)
python3 -I -c "
import base64, json, pathlib, sys
pathlib.Path(sys.argv[1]).write_text(json.dumps(
    {'candidates': [{'content': {'parts': [{'inlineData':
     {'data': base64.b64encode(b'\0' * 48000).decode()}}]}}]}))
" "$T/resp.json"
printf '#!/bin/sh\ncat "%s"\n' "$T/resp.json" > "$T/bin/curl"; chmod +x "$T/bin/curl"
run() { PATH="$T/bin:$PATH" GEMINI_API_KEY=stub-test-key TAKES=1 \
        ./scripts/gen-voice.sh "$D" --only "$1" 2>&1; }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
sec() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" | tr -d '\n'; }

# ── ① 대사 컷 — 클립이 들고 있는 소리를 덮지 않는다 ──────────────────────────
echo "▶ 대사 컷(clipVoice)의 voice/v-*.mp3 를 TTS 가 덮지 않는가"
WAS="$(sha "$D/voice/v-1-0.mp3")"; WAS_T="$(sha "$D/voice/_tts/v-1-0.mp3")"
OUT="$(run 1-0)"
t "왜 참조 자리로 가는지 한 줄 찍는다" "$OUT" "대사 컷 — 소리는 클립 것이다"
t "어디에 굽는지 말한다"               "$OUT" "voice/_tts/"
[ "$(sha "$D/voice/v-1-0.mp3")" = "$WAS" ] \
  && ok "voice/v-1-0.mp3 가 **한 바이트도** 안 바뀌었다" \
  || no "voice/v-1-0.mp3 를 덮었다 ($(sec "$D/voice/v-1-0.mp3")초) — 이게 두 번 난 사고다"
[ "$(sha "$D/voice/_tts/v-1-0.mp3")" != "$WAS_T" ] \
  && ok "참조 TTS(voice/_tts/v-1-0.mp3)는 새로 구웠다 — 다시 굽는 길이 산다" \
  || no "참조 자리에도 안 구웠다 — 대사를 고치고 클립을 다시 굽는 길이 막힌다"

# 🔴 **원장과 산출물이 같이 있나** — 이게 터지는 자리였다(plan-clips StaleVoiceError).
python3 -I - "$D" <<'PY' || FAIL=1
import json, pathlib, subprocess, sys
d = pathlib.Path(sys.argv[1])
sb = json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
c = next(x for x in sb["cuts"] if x.get("clipVoice"))
bad = 0
for i, w in enumerate(c["voSec"]):
    p = d / "voice" / f"v-{c['n']}-{i}.mp3"
    got = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                "-of", "csv=p=0", str(p)], capture_output=True,
                               text=True).stdout.strip() or 0)
    if abs(got - float(w)) > 0.05:
        print(f"  ✗ 컷{c['n']}-{i}: voSec {w}초인데 mp3 는 {got:.3f}초 — 원장과 산출물이 갈렸다")
        bad = 1
print("  ✓ voSec 과 voice/v-*.mp3 길이가 여전히 같다 (원장 = 산출물)" if not bad else "", end="")
sys.exit(bad)
PY
echo

# ── ② 보통 컷은 **그대로** voice/ 에 굽는다 — 통째로 막아버리면 안 된다 ──────
echo "▶ 보통 컷은 전처럼 voice/ 에 굽는가 (가드가 과하게 걸리면 안 된다)"
OUT2="$(run 2-0)"
t "구웠다고 말한다" "$OUT2" "✓ 2-0"
[ -f "$D/voice/v-2-0.mp3" ] && ok "voice/v-2-0.mp3 가 났다" || no "보통 컷을 안 구웠다"
[ -f "$D/voice/_tts/v-2-0.mp3" ] \
  && no "보통 컷을 참조 자리에 구웠다 — 합성기가 못 찾는다" \
  || ok "보통 컷은 참조 자리로 새지 않았다"
echo "$OUT2" | grep -q "대사 컷" && { no "보통 컷에도 «대사 컷» 줄이 붙었다"; } || ok "«대사 컷» 줄은 대사 컷에만 붙는다"

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
