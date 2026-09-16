#!/usr/bin/env bash
# Kling 3.0 네이티브 오디오 «탐침» — 컷 하나만 굽고 잰다 (2026-09-06 · ADR-0344 D3).
#
# 왜: 사용자 「힉스필드가 직접 대사도 읽도록 해」. 리서치 요약(원문 미열람)은 Kling 3.0 이
#     한국어 대사를 프롬프트에서 목소리+입 모양으로 같이 만든다고 한다. 우리는 그 모델을
#     쓰면서 `--sound off` 로 꺼 두고 있었다. 🔴 켜기 전에 넷을 재야 한다:
#       ① 정말 한국어로 말하나  ② 크레딧이 얼마나 더 드나  ③ 같은 인물 두 컷의 목소리가 같나
#       ④ 입 모양이 우리 «프롬프트 흉내»보다 나은가
#     이 스크립트는 ①②를 컷 하나로 잰다. ③④는 사람이 듣고 본다.
#
# 사용:  ./scripts/_probe-kling-audio.sh output/drafts/<슬러그> <컷번호>
# 전제:  `.env` · higgsfield CLI · Higgsfield 로그인. 원격 컨테이너에서도 돈다(2026-09-16 · npm + 토큰).
# 산출:  <폴더>/clips/probe-audio-<컷>.mp4 · docs/superpowers/plans/_probe-kling-audio.md 에 한 줄 추가
# 🔴 예산: 3초 컷 하나 ≈ 4.5~5.25크레딧(COST.md) — «견적»을 먼저 찍고 넘으면 멈춘다.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${1:?폴더}"; N="${2:?컷 번호}"
HF="$("$ROOT/scripts/_resolve-higgsfield.sh" 2>/dev/null || true)"
[ -x "$HF" ] || { echo "❌ higgsfield CLI 없음 — npm i -g @higgsfield/cli (docs/USER-TASKS.md P3)" >&2; exit 1; }
[ -f "$ROOT/.env" ] || { echo "❌ .env 없음 — 키가 없어 굽지 못합니다" >&2; exit 1; }
PY="${PYTHON:-python3}"
LOG="$ROOT/docs/superpowers/plans/_probe-kling-audio.md"
[ -f "$LOG" ] || printf '# Kling 3.0 네이티브 오디오 탐침 원장\n\n| 날짜 | 편 | 컷 | 견적 off→on | 실청구 | 오디오 | 길이 | 한국어? | 메모 |\n|---|---|---|---|---|---|---|---|---|\n' > "$LOG"

# 대사 한 줄과 화자 — 대본에서 그대로 (지어내지 않는다)
# 🔴 bash 3.2(macOS) 는 `< <( … <<'PYX' … )` 안의 heredoc 을 못 읽고 본문을 낱말로 펼친다
#    (2026-09-14 실측: 물먹고싶어 컷1 에서 dict 리터럴이 다섯 갈래로 brace-expand 됐다).
#    그래서 파이썬을 임시 파일로 먼저 내려놓고 실행한다.
_PYF="$(mktemp "${TMPDIR:-/tmp}/lt-probe.$$.XXXXXX")"; trap 'rm -f "$_PYF"' EXIT
cat > "$_PYF" <<'PYX'
import json, sys
d = json.load(open(f"{sys.argv[1]}/storyboard.json", encoding="utf-8"))
c = next(x for x in d["cuts"] if str(x.get("n")) == sys.argv[2])
who = (c.get("voWho") or ["child"])[0] if isinstance(c.get("voWho"), list) else "child"
ko = {"child": "밀리", "sibling": "토리", "parent": "엄마", "dad": "아빠", "teacher": "선생님"}.get(who, who)
line = " ".join(str(v).strip().strip('"') for v in (c.get("vo") or []))
print(ko, line.replace("\n", " "))
PYX
read -r WHO LINE < <("$PY" "$_PYF" "$DIR" "$N")
[ -n "$LINE" ] || { echo "❌ 컷$N 에 대사가 없습니다 — 대사 있는 컷으로" >&2; exit 1; }

# 🔴 네이티브 오디오 프롬프트 꼴은 «화자 이름: "대사" (감정)» 이 요약에서 본 전부다 — 실측으로 확정할 자리
# 🔴 대사 줄을 **먼저** 만들고 그 길이만큼 clip-prompt 의 상한을 당긴다 — Kling 3.0 은 2500자를
#    넘으면 사유 없이 failed (2026-09-14 실측 · clip-prompt.py 머리말). 두 마디 사이 «한 박자 쉼»도 여기 적는다.
# 🔴 목소리 묘사는 **화자를 따라간다** (2026-09-16). 옛 줄은 화자와 무관하게 「One child voice」를
#    박았다 — 엄마가 말하는 컷에서 프롬프트가 자기와 싸운다(아이 목소리 ↔ 어른 얼굴).
case "$WHO" in
  엄마|선생님) VOICEDESC="One adult female voice" ;;
  아빠)        VOICEDESC="One adult male voice" ;;
  *)           VOICEDESC="One child voice" ;;
esac
SUFFIX=" Korean lip-synced dialogue — ${WHO}: \"${LINE}\" ${VOICEDESC}, natural pace, no music."
_RES=$(printf %s "$SUFFIX" | "$PY" -c "import sys; print(len(sys.stdin.read()))")   # 코드포인트로 센다 (bash ${#} 는 로케일 따라 바이트)
BASE=$("$PY" "$ROOT/scripts/clip-prompt.py" "$DIR" --cut "$N" --reserve "$_RES")
[ -n "$BASE" ] || { echo "❌ 컷$N 클립 프롬프트가 비었다(상한 초과면 위 메시지대로 줄여라)" >&2; exit 1; }
P="${BASE}${SUFFIX}"
echo "   프롬프트 $(printf %s "$P" | "$PY" -c "import sys; print(len(sys.stdin.read()))")자 (상한 2500 · 코드포인트)"
A="$DIR/scenes/cut${N}-a.png"; B="$DIR/scenes/cut${N}.png"
IMG=(--start-image "$A" --end-image "$B"); [ -f "$A" ] || IMG=(--start-image "$B")
[ -f "$B" ] || { echo "❌ 그림 없음: $B — 먼저 gen-scenes" >&2; exit 1; }
SEC=3
echo "▶ 견적 비교 (컷$N · ${SEC}초 · pro)"
OFF=$("$HF" generate cost kling3_0 --prompt "$BASE" "${IMG[@]}" --aspect-ratio 9:16 --duration $SEC --mode pro --sound off 2>&1 | tail -1)
ON=$("$HF"  generate cost kling3_0 --prompt "$P"    "${IMG[@]}" --aspect-ratio 9:16 --duration $SEC --mode pro --sound on  2>&1 | tail -1)
echo "   off: $OFF"; echo "   on : $ON"
"$PY" - "$ON" <<'PYX' || { echo "❌ 견적이 상한(12크레딧)을 넘습니다 — 멈춥니다" >&2; exit 1; }
import re, sys
m = re.search(r"([\d.]+)", sys.argv[1]); v = float(m.group(1)) if m else 99
sys.exit(0 if v <= 12 else 1)
PYX
BAL0=$("$HF" account status 2>&1 | tail -1)
echo "▶ 컷$N 네이티브 오디오로 굽는 중 — 대사: ${WHO}: \"${LINE}\""
RES=$("$HF" generate create kling3_0 --prompt "$P" "${IMG[@]}" --aspect-ratio 9:16 --duration $SEC --mode pro --sound on \
      --wait --wait-timeout 20m --wait-interval 5s --json 2>&1) || { echo "❌ 생성 실패"; echo "$RES" | tail -20; exit 1; }
URL=$(printf %s "$RES" | "$PY" "$ROOT/scripts/_hf-result-url.py"); [ -n "$URL" ] || { echo "❌ 결과 URL 없음"; exit 1; }
OUT="$DIR/clips/probe-audio-${N}.mp4"; mkdir -p "$DIR/clips"
curl -fsSL --max-time 300 -o "$OUT" "$URL"
BAL1=$("$HF" account status 2>&1 | tail -1)
AUD=$(ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$OUT" 2>/dev/null | head -1)
D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo 0)
echo "  ✓ $OUT · ${D}s · 오디오 ${AUD:-없음 ✗} · 잔액 $BAL0 → $BAL1"
printf '| %s | %s | %s | %s → %s | %s → %s | %s | %.2f | (듣고 적기) | (③④ 사람 판정) |\n' \
  "$(date +%F)" "$(basename "$DIR")" "$N" "$OFF" "$ON" "$BAL0" "$BAL1" "${AUD:-없음}" "$D" >> "$LOG"
echo "📝 $LOG 에 한 줄 추가했습니다. 🔴 «한국어?»·«목소리 일관»·«입 모양» 세 칸은 듣고 보고 손으로 채우세요."
