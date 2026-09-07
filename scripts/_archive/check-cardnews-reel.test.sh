#!/usr/bin/env bash
# check-cardnews-reel.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 있나 (2026-09-01 · P1 게이트 감사 §3-①): 살아 있는 경로다 — make-reel SKILL.md 가
#    「③ 게이트 — 반드시」로 부른다. 그런데 G1~G6 여섯 규칙에 짝 시험이 0건이었다.
#    탄생 사고부터가 «렌더 성공 + 픽셀 게이트 통과» 뒤에서 났다(2026-08-26 · Buffer 4편 중
#    2편이 그리드에서 잘림) — 이 검사기가 조용히 죽으면 그 사고가 그대로 재발한다.
#
# 여기서 못 박는 것:
#   G1 정사각 타일 크롭 (실사고: 내사람 1장 top 56px → 첫 줄 통째 소실)
#   G2 프로필 그리드(3:4) 가로 크롭
#   G3 .reel-plan.json ↔ slides.json 장 수 (+ 커버 칸 제외)
#   G4 진행 바 컷마다 (i+1)칸 점등 — mp4 실제 프레임 전수
#   G5 9:16 만 인스타 UI 띠(위 200 · 아래 320)를 본다
#   G6 🔴 9:16 자막의 who:"ink" 누락 → 그 장만 옛 47px 자막으로 «조용히» 떨어진다
#      (실사고: 내사람 6·7장 — 렌더도 게이트도 통과했고 사람이 폰트 차이로 잡았다)
#
# 🔴 픽스처 그림·영상은 **ffmpeg 로만** 만든다 (check-deleted.test.sh 의 원칙 — 의존성이
#    하나면 «못 돌린 것»과 «실패»가 안 갈린다). 검사기 자체가 G4 에서 numpy/Pillow 를
#    요구하므로 파이썬은 검사기와 같은 길(_resolve-py.sh)로 찾는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }
. scripts/_resolve-py.sh          # $PY — numpy/Pillow 있는 파이썬 (없으면 여기서 죽는다)

t() { # t <이름> <출력> <기대 정규식>
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
  else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi
}

png() { ffmpeg -y -v error -f lavfi -i "color=c=black:s=1080x$2:d=1" -frames:v 1 "$1"; }
mk()  { mkdir -p "$TMP/$1"; echo "$TMP/$1"; }
run() { "$PY" scripts/check-cardnews-reel.py "$1" 2>&1; }

# 안전한 한 줄 — 자리를 전부 명시해 CSS 기본값에 안 기댄다 (검사기는 CSS 를 실시간으로
# 읽으므로, 픽스처가 CSS 기본 자리에 기대면 CSS 를 고칠 때마다 시험이 흔들린다).
SAFE='{"who":"ink","text":"아이 말에 숨은 신호","top":"600px","left":"88px","maxWidth":"904px"}'

# ── ① 규격 안 4:5 — 통과 + G6 은 9:16 전용 ─────────────────────────────────
D="$(mk pass45)"; png "$D/slide-0.png" 1350
printf '%s' '[{"type":"scene","lines":[{"text":"아이 말에 숨은 신호","top":"400px","left":"88px","maxWidth":"904px"}]}]' > "$D/slides.json"
OUT="$(run "$D")"; RC=$?
t "① 규격 안 첫 장은 통과한다"                 "$OUT" "첫 컷 그리드 안전대 통과"
t "① 종료코드 0"                               "$RC"  "^0$"
t "① 4:5 는 who 없는 자막을 G6 로 안 잡는다"   "$(printf '%s' "$OUT" | grep -c 'G6')" "^0$"
t "① 4:5 는 릴스 UI 띠(G5)를 안 본다 (레터박스)" "$(printf '%s' "$OUT" | grep -c 'G5')" "^0$"

# ── ② G1 — 실사고 재현: 내사람 1장 top 56px → 1:1 크롭선(135) 위 ───────────
D="$(mk g1_crop)"; png "$D/slide-0.png" 1350
printf '%s' '[{"type":"scene","lines":[{"text":"첫 줄이 잘리는 자리","top":"56px","left":"88px","maxWidth":"904px"}]}]' > "$D/slides.json"
OUT="$(run "$D")"; RC=$?
t "② G1 정사각 타일 크롭을 잡는다 (실사고 top 56px)" "$OUT" "G1 1장 글자가 정사각 타일 밖"
t "② 종료코드 1"                                     "$RC"  "^1$"

# ── ③ G2 — 가로가 3:4 그리드 밖 (PR #31 «가로도 본다» 계열) ─────────────────
D="$(mk g2_wide)"; png "$D/slide-0.png" 1350
printf '%s' '[{"type":"scene","lines":[{"text":"판 끝까지 밀어 쓴 줄","top":"400px","left":"0px","maxWidth":"1080px"}]}]' > "$D/slides.json"
OUT="$(run "$D")"
t "③ G2 프로필 그리드 크롭을 잡는다"        "$OUT" "G2 1장 글자가 프로필 그리드 밖"
t "③ 세로가 멀쩡하면 G1 은 안 뜬다 (독립)"   "$(printf '%s' "$OUT" | grep -c 'G1')" "^0$"

# ── ④ G3 — 계약 장 수 + 커버 칸 제외 ────────────────────────────────────────
D="$(mk g3_stale)"; png "$D/slide-0.png" 1350
printf '%s' '[{"type":"scene","lines":[{"text":"한 장","top":"400px","left":"88px","maxWidth":"904px"}]},{"type":"scene","lines":[]}]' > "$D/slides.json"
printf '%s' '{"bar":{"on":false},"rows":[{"start":0,"sec":1}]}' > "$D/.reel-plan.json"
OUT="$(run "$D")"; RC=$?
t "④ G3 슬라이드만 고치고 안 구운 편을 잡는다" "$OUT" "G3 계약 불일치"
t "④ 종료코드 1"                               "$RC"  "^1$"
# 🔴 커버 칸(cover: true)은 slides.json 에 없는 게 규격이다 (2026-08-27 신설 · 릴스 프레임
#    규격으로 따로 굽는다). 안 빼면 커버 있는 편이 **전부** G3 로 떨어진다(실측: 배터리·내사람).
D="$(mk g3_cover)"; png "$D/slide-0.png" 1350
printf '%s' '[{"type":"scene","lines":[{"text":"한 장","top":"400px","left":"88px","maxWidth":"904px"}]}]' > "$D/slides.json"
printf '%s' '{"bar":{"on":false},"rows":[{"cover":true,"start":0,"sec":0.6},{"start":0.6,"sec":1}]}' > "$D/.reel-plan.json"
OUT="$(run "$D")"; RC=$?
t "④ 커버 칸은 장 수 대조에서 뺀다"            "$OUT" "첫 컷 그리드 안전대 통과"
t "④ 종료코드 0"                               "$RC"  "^0$"
# 🔴 «안 본 것»을 «통과»라고 말하지 않는다 — 바가 꺼진 편은 성공 문장에서 그 대목이 빠진다
t "④ 바 없는 편은 «진행 바 전수»를 주장하지 않는다" "$(printf '%s' "$OUT" | grep -c '진행 바')" "^0$"

# ── ⑤ G4 — 진행 바 전수: mp4 실제 프레임에서 점등 칸을 센다 ─────────────────
#    check-deleted.test.sh 의 ffmpeg 픽스처 선례 그대로 — 검은 판 위에 트랙 4칸을 깔고
#    k번 칸을 t=k 부터 점등한다(=바른 바). 틀린 바는 1번 칸을 t=0 부터 켠다.
#    좌표는 계약과 같은 산수다: seg = (1080 - 2·40 - 20·3)/4 = 235.
bar_mp4() { # bar_mp4 <경로> <2번째 칸 점등 시각>
  local vf="" k
  for k in 0 1 2 3; do
    vf="$vf,drawbox=x=$((40 + k * 255)):y=1260:w=235:h=12:color=0x303030:t=fill"
  done
  local on=(0 "$2" 2 3)
  for k in 0 1 2 3; do
    vf="$vf,drawbox=x=$((40 + k * 255)):y=1260:w=235:h=12:color=white:t=fill:enable='gte(t,${on[$k]})'"
  done
  ffmpeg -y -v error -f lavfi -i "color=c=0x101010:s=1080x1350:d=4:r=30" \
    -vf "${vf#,}" -c:v libx264 -crf 18 -preset ultrafast -pix_fmt yuv420p "$1"
}
G4S='[{"type":"scene","lines":[{"text":"한 장","top":"400px","left":"88px","maxWidth":"904px"}]},{"type":"scene","lines":[]},{"type":"scene","lines":[]},{"type":"scene","lines":[]}]'
G4P='{"bar":{"on":true,"n":4,"mx":40,"gap":20,"y":1260,"h":12,"color":"0xFFFFFF","track":"0x303030"},"rows":[{"start":0,"sec":1},{"start":1,"sec":1},{"start":2,"sec":1},{"start":3,"sec":1}]}'
D="$(mk g4_ok)"; png "$D/slide-0.png" 1350
printf '%s' "$G4S" > "$D/slides.json"; printf '%s' "$G4P" > "$D/.reel-plan.json"
bar_mp4 "$D/reel.mp4" 1
OUT="$(run "$D")"; RC=$?
t "⑤ 바른 진행 바는 전수 통과한다"             "$OUT" "진행 바 4컷 전수 통과"
t "⑤ 종료코드 0"                               "$RC"  "^0$"
D="$(mk g4_bad)"; png "$D/slide-0.png" 1350
printf '%s' "$G4S" > "$D/slides.json"; printf '%s' "$G4P" > "$D/.reel-plan.json"
bar_mp4 "$D/reel.mp4" 0        # 2번째 칸이 t=0 부터 켜져 있다 → 1번 컷이 2칸 점등
OUT="$(run "$D")"; RC=$?
t "⑤ G4 칸 수가 어긋난 컷을 잡는다"            "$OUT" "G4 1번 컷의 진행 바가 2칸 점등"
t "⑤ 종료코드 1"                               "$RC"  "^1$"

# ── ⑥ G5 — 9:16 만 인스타 UI 띠를 본다 ─────────────────────────────────────
D="$(mk g5_top)"; png "$D/slide-0.png" 1920
printf '%s' '[{"type":"scene","lines":['"$SAFE"']},{"type":"scene","lines":[{"who":"ink","text":"상단 UI 를 침범한 줄","top":"100px","left":"88px","maxWidth":"904px"}]}]' > "$D/slides.json"
OUT="$(run "$D")"
t "⑥ G5 상단 UI 띠(200px) 침범을 잡는다"       "$OUT" "G5 2장 글자가 릴스 상단 UI 아래"
D="$(mk g5_bottom)"; png "$D/slide-0.png" 1920
printf '%s' '[{"type":"scene","lines":['"$SAFE"']},{"type":"scene","lines":[{"who":"ink","text":"하단 UI 를 침범한 줄","top":"1560px","left":"88px","maxWidth":"904px"}]}]' > "$D/slides.json"
OUT="$(run "$D")"
t "⑥ G5 하단 UI 띠(320px) 침범을 잡는다"       "$OUT" "G5 2장 글자가 릴스 하단 UI 아래"

# ── ⑦ G6 — 🔴 사고 재현: who:"ink" 누락 → 조용히 옛 자막 (내사람 6·7장) ─────
#    렌더는 성공했고 게이트도 통과했다 — 사람이 「마지막 두 장 폰트가 다르다」로 잡았다.
#    한 편 안에서 자막이 두 벌이면 그건 디자인이 아니라 사고다.
D="$(mk g6_noink)"; png "$D/slide-0.png" 1920
printf '%s' '[{"type":"scene","lines":['"$SAFE"']},{"type":"scene","lines":['"$SAFE"']},{"type":"scene","lines":[{"text":"who 가 빠진 줄","top":"600px","left":"88px","maxWidth":"904px"}]}]' > "$D/slides.json"
OUT="$(run "$D")"; RC=$?
t "⑦ G6 who:ink 누락 장을 잡는다 (실사고 재현)" "$OUT" "G6 3장 자막에 who:\"ink\" 가 없습니다"
t "⑦ 빠진 장«만» 잡는다 (1·2장은 조용)"         "$(printf '%s' "$OUT" | grep -c 'G6')" "^1$"
t "⑦ 종료코드 1"                                "$RC"  "^1$"

# ── ⑧ 규격 안 9:16 — 전부 ink · 안전 지대 → 통과 ───────────────────────────
D="$(mk pass916)"; png "$D/slide-0.png" 1920
printf '%s' '[{"type":"scene","lines":['"$SAFE"']},{"type":"scene","lines":['"$SAFE"']}]' > "$D/slides.json"
OUT="$(run "$D")"; RC=$?
t "⑧ 규격 안 9:16 은 통과한다"                 "$OUT" "첫 컷 그리드 안전대 통과"
t "⑧ 종료코드 0"                               "$RC"  "^0$"

echo
[ "$FAIL" = 0 ] && echo "✅ check-cardnews-reel.py 검증 통과" || { echo "❌ check-cardnews-reel.py 검증 실패"; exit 1; }
