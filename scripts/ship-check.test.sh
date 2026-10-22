#!/usr/bin/env bash
# ship-check.sh 짝 시험 — «아직 안 한 일»과 «결함»을 가르는가 (ADR-0586)
#
# 🔴 왜 이 파일이 생겼나 — ship-check 는 1,245줄에 판정 자리가 24개인데 **짝 시험이
#    하나도 없었다.** 2026-10-01 에 마트 편에 돌린 ❌ 9건 중 **8건이 결함이 아니라
#    «아직 안 돌렸다»**였고, 사람은 9줄을 읽고 어느 게 진짜인지 골라야 했다.
#    그걸 가르는 코드를 넣었으니 **가르는지**를 여기서 못 박는다.
set -uo pipefail
cd "$(dirname "$0")/.."
PASS=0; FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; PASS=$((PASS+1));
      else echo "  ✗ $1 — 받음: $(echo "$2" | tr '\n' ' ' | cut -c1-120)"; FAIL=$((FAIL+1)); fi; }
tn(){ if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 나오면 안 되는 것이 나왔다"; FAIL=$((FAIL+1));
      else echo "  ✓ $1"; PASS=$((PASS+1)); fi; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
D="$TMP/2026-10-26-시험"; mkdir -p "$D"
# 🔴 재고 편 하나를 **대본만** 복사한다 — 산출물이 하나도 없으니 「아직 안 한 일」이
#    전부 서고, 「결함」은 안 선다. 둘을 가르는지 보기에 제일 깨끗한 표본이다.
cp output/drafts/2026-10-17-오분만/storyboard.json "$D/"

OUT="$(./scripts/ship-check.sh "$D" 2>&1 || true)"

echo "▶ ship-check — 할 일 / 결함 가르기"
t  "«아직 안 한 일» 덩어리를 낸다"        "$OUT" "아직 안 한 일 [0-9]+건"
t  "그 안에 번호를 매긴다"                 "$OUT" "   1\. "
t  "붙여넣을 명령 블록을 낸다"             "$OUT" "붙여넣어 한 번에 돌리세요"
t  "closing.mp3 는 «할 일»로 간다"         "$OUT" "gen-bgm.py"
t  "CTA 그림도 «할 일»로 간다"             "$OUT" "use-cta.sh"
t  "--fix 를 알려 준다"                    "$OUT" "ship-check.sh .* --fix"
t  "🔴 그래도 게이트는 막는다"             "$OUT" "게시 전 점검 실패"
t  "끝 줄이 둘을 가른다"                   "$OUT" "🔧 는 돌리면 되고, ❌ 는 고쳐야"
# 🔴 «명령이 없는 할 일»은 목록에만 있고 명령 블록에는 없어야 한다 — layer2.md 는
#    사람이 글을 써야 하는 자리라 돌릴 명령이 없다.
t  "명령 없는 할 일도 목록에는 뜬다"       "$OUT" "layer2.md 가 없다"
tn "그런데 명령 블록에 가짜 명령을 안 만든다" "$(echo "$OUT" | sed -n '/붙여넣어/,/또는:/p')" "layer2"

# ══ 🔴 ①-9 × B 펀치 엔딩 — 엔딩곡이 «없는 것»이 규격이다 (2026-10-05 · ADR-0626) ══
# 🔴 왜 묶나 — ①-9 는 「`closing.mp3` 가 없으면 **할 일**」이라고 판정한다(위 28행).
#    그런데 사장님 B 엔딩 편에는 커튼·엔드카드·엔딩곡이 **한 덩어리로 없다.** 노래는
#    「커튼 + CTA 구간」에만 깔리는 극장 클로징이라 그 구간이 없으면 **깔 자리가 없다** —
#    없는 물건을 조르면 이 게이트가 거짓말을 하고, 펀치 편은 영원히 발행이 막힌다.
# 🔴 **거꾸로가 더 위험해서 같이 본다.** 펀치 편에 `closing.mp3` 가 남아 있으면 compose 가
#    그걸 집어서 **카드도 커튼도 없는 본편 끝에 노래만** 깐다. 그건 «아직 안 한 일»이
#    아니라 **결함**이라 `bad`(❌)여야 한다 — ADR-0586 의 todo↔bad 구분이 여기도 선다.
DP="$TMP/2026-10-26-펀치"; mkdir -p "$DP"
python3 - "$DP" <<'PY'
import json, pathlib, sys
d = pathlib.Path(sys.argv[1])
sb = json.loads(pathlib.Path("output/drafts/2026-10-17-오분만/storyboard.json").read_text(encoding="utf-8"))
sb["meta"]["ending"] = "punch"
sb["meta"]["curtainCloseSec"] = 0
sb["meta"].pop("sayCard", None)
sb.pop("cta", None)
(d / "storyboard.json").write_text(json.dumps(sb, ensure_ascii=False, indent=2), encoding="utf-8")
PY
OUTP="$(./scripts/ship-check.sh "$DP" 2>&1 || true)"

echo "▶ ①-9 × 펀치 엔딩 (ADR-0626)"
t  "🔴 펀치 편에 엔딩곡을 조르지 않는다"       "$OUTP" "펀치 엔딩 — 엔딩곡 없음이 규격이다"
tn "그래서 gen-bgm 할 일이 안 선다"             "$OUTP" "gen-bgm\.py"
tn "CTA 그림도 안 조른다 (카드가 없다)"         "$OUTP" "use-cta\.sh"

# 🔴 거꾸로 — 노래가 남아 있으면 **결함**이다
: > "$DP/closing.mp3"
OUTP2="$(./scripts/ship-check.sh "$DP" 2>&1 || true)"
t  "🔴 펀치 편에 closing.mp3 가 있으면 ❌ 로 잡는다" "$OUTP2" "closing\.mp3 가 있다"
t  "지우는 명령을 알려 준다"                          "$OUTP2" "rm .*closing\.mp3"
tn "그걸 «할 일»로 내리지 않는다 (결함이다)"          "$OUTP2" "🔧 .*closing\.mp3 가 있다"
rm -f "$DP/closing.mp3"

# 🔴 바닥이 펀치에만 열렸나 — `full` 편(맨 위 $OUT)은 그대로 엔딩곡을 조른다
t  "🔴 full 편은 여전히 엔딩곡을 조른다 (면제가 새지 않는다)" "$OUT" "gen-bgm\.py"


# ══ 🔴 ② × 대사 컷 — «원장 = 산출물» (2026-10-22 · ADR-0738) ═════════════════
# 🔴 왜 묶나 — ② 는 「자리(voSec) vs 음성(mp3)」을 재는데, 대사 컷(`clipVoice`)에서는
#    그 자를 못 댄다(들리는 소리가 그 mp3 가 아니다 · ADR-0534). 그래서 2026-10-02 에
#    `continue` 로 **통째로 건너뛰게** 했고, 그 뒤로 이 컷들은 **아무 자도 안 받았다.**
#    그 사이로 사고가 두 번 지났다: `gen-voice.sh` 가 `voice/v-1-0.mp3`(클립에서 뜬 조각)
#    를 TTS 로 덮었는데 `voSec` 은 그대로라, `plan-clips.py` 를 **따로** 돌릴 때만 터졌다.
# 🔴 그 mp3 가 무엇이어야 하는지는 정해져 있다 — `gen-say-clips` 가 한 번의 자르기로
#    조각과 `voSec` 을 **같이** 쓴다(ADR-0662). 그래서 갈리면 누가 덮은 것이다.
SAY="$TMP/2026-10-26-대사"; mkdir -p "$SAY/voice/_tts"
cp output/drafts/2026-10-17-오분만/storyboard.json "$SAY/"      # 컷1 이 clipVoice 인 편
# `_tts/` 가 있어야 «ADR-0662 길로 구운 편»이다 — 그 전 wan 갈래 편엔 자를 안 댄다
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=0.777" -ar 44100 -ac 1 "$SAY/voice/_tts/v-1-0.mp3"
cp "$SAY/voice/_tts/v-1-0.mp3" "$SAY/voice/_tts/v-1-1.mp3"
cp "$SAY/voice/_tts/v-1-0.mp3" "$SAY/voice/v-1-1.mp3"           # 컷1 둘째 줄은 멀쩡하다(0.777)
# 🔴 첫 줄만 **덮인 꼴**로 둔다 — voSec 1.22초 자리에 0.60초짜리 mp3
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=0.60" -ar 44100 -ac 1 "$SAY/voice/v-1-0.mp3"
OUTS="$(./scripts/ship-check.sh "$SAY" 2>&1 || true)"

echo "▶ ② × 대사 컷 — TTS 가 클립 소리를 덮은 편을 잡는가"
t  "🔴 덮였다고 말한다"                 "$OUTS" "TTS 가 클립 소리를 덮었다"
t  "어느 줄인지 지목한다"               "$OUTS" "컷1-0"
t  "두 길이를 같이 보여 준다"           "$OUTS" "0\.60초다 — 대본 voSec 1\.22초"
t  "크레딧 0 으로 되살리는 법을 준다"   "$OUTS" "gen-say-clips\.py .* --cut 1 --from-raw"
tn "«할 일»이 아니라 결함이다"          "$OUTS" "🔧 .*클립 소리를 덮었다"
tn "멀쩡한 둘째 줄은 안 건다"           "$OUTS" "컷1-1: 소리가 클립 것인"

# 🔴 거꾸로 — 길이가 맞으면 **아무 말도 안 해야 한다**. 자가 헛돌면 멀쩡한 편이 반려된다
#    (ship-check ② 의 주석이 적어 둔 그 병: 「그걸 자로 대면 멀쩡한 편을 반려한다」).
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=1.22" -ar 44100 -ac 1 "$SAY/voice/v-1-0.mp3"
OUTS2="$(./scripts/ship-check.sh "$SAY" 2>&1 || true)"
tn "🔴 길이가 맞는 편은 통과시킨다"     "$OUTS2" "클립 소리를 덮었다"

# 🔴 `_tts/` 가 없는 편(그 전 wan 갈래 · ADR-0534)에는 자를 안 댄다 — **앞으로만** 적용
rm -rf "$SAY/voice/_tts"
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=0.60" -ar 44100 -ac 1 "$SAY/voice/v-1-0.mp3"
OUTS3="$(./scripts/ship-check.sh "$SAY" 2>&1 || true)"
tn "🔴 참조 TTS 가 없는 옛 편은 안 건다 (재고를 소급해 막지 않는다)" "$OUTS3" "클립 소리를 덮었다"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" = 0 ]
