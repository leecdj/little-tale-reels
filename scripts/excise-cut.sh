#!/usr/bin/env bash
# 완성본에서 컷 하나를 **도려낸다** — 파이프라인을 다시 돌리지 않는다.
#
# 🔴 왜 있나 (2026-08-27). 사용자가 「저 공간 자체를 릴스에서 장면과 다같이 크롭하란거엿어」로
#    컷 하나를 빼라고 했다. 대본에서 줄을 지우면 S5(SEG_ORDER)·S22(열린 고리)가 깨지고
#    그건 «편 구조를 다시 쓰라»는 뜻이 된다. 그래서 대본은 두고 **마스터를 자른다**
#    (memory: edit-master-not-pipeline).
#
# 🔴 **경계를 «대본 초»로 계산하면 프레임이 어긋난다** — 이 스크립트가 생긴 실제 이유다.
#    compose 는 컷마다 `-t <sec>` 로 굽는데 30fps 에서 그 값이 프레임 수로 내림된다.
#    누적하면 대본 초와 실물 경계가 갈린다. 실측(위험한물건):
#        대본 계산  컷0 끝 4.270초 · 컷1 끝 6.560초
#        실물 경계  컷0 끝 4.2667초(프레임 128) · 컷1 끝 6.5333초(프레임 196)
#    4.27 로 자르니 **컷1 첫 프레임이 남고**(사용자 「우리가 cut한 장면이 살짝 보여서
#    끊기는 느낌」) 6.56 으로 이으니 **컷2 첫 프레임이 사라졌다.** 한 프레임씩 양쪽으로
#    틀린 것이라 자막 표본검사로는 안 잡힌다 — 자막은 멀쩡했다.
#    👉 경계를 **실물에서 찾는다**: 장면 전환 검출로 기대 시각 근처의 실제 경계를 잡고
#      프레임 번호로 자른다.
#
# 사용법: ./scripts/excise-cut.sh output/drafts/{슬러그} [입력.mp4]
#   대본에서 `excise: true` 인 컷을 찾는다. 산출 = {폴더}/reel.mp4 (원본은 .reel.pre-excise.mp4)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
D="${1:?폴더 경로가 필요합니다}"
SRC="${2:-$D/reel.mp4}"
[ -f "$SRC" ] || { echo "❌ $SRC 없음"; exit 1; }

FPS=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0 "$SRC" | awk -F/ '{printf "%.6f", $1/$2}')

# ── 기대 경계 (대본) ───────────────────────────────────────────
read -r EXP_A EXP_B GAP N <<EOF
$(python3 - "$D" <<'PY'
import json, sys
d = json.load(open(sys.argv[1] + "/storyboard.json", encoding="utf-8"))
cuts = [c for c in d["cuts"] if c.get("kind") == "scene"]
t = 0.0
for c in cuts:
    if c.get("excise"):
        print(f"{t:.3f} {t + float(c['sec']):.3f} {float(c['sec']):.3f} {c['n']}")
        break
    t += float(c.get("sec") or 0)
else:
    print("- - - -")
PY
)
EOF
[ "$EXP_A" != "-" ] || { echo "❌ 대본에 excise:true 인 컷이 없습니다"; exit 1; }
echo "▶ 컷$N 을 도려냅니다 — 대본 기대 경계 ${EXP_A}초 ~ ${EXP_B}초 (${GAP}초)"

# ── 실물 경계 (장면 전환 검출) ─────────────────────────────────
BOUNDS=$(ffmpeg -v info -t "$(python3 -c "print(f'{float('$EXP_B')+2:.2f}')")" -i "$SRC" \
  -vf "select='gt(scene,0.2)',showinfo" -an -f null - 2>&1 \
  | grep -oE "pts_time:[0-9.]+" | cut -d: -f2 | tr '\n' ' ')
echo "   검출된 전환: $BOUNDS"

read -r CUT_A CUT_B <<EOF
$(python3 - "$EXP_A" "$EXP_B" "$FPS" <<'PY' "$BOUNDS"
import sys
exp_a, exp_b, fps = float(sys.argv[1]), float(sys.argv[2]), float(sys.argv[3])
found = [float(x) for x in sys.argv[4].split()] if len(sys.argv) > 4 else []
TOL = 0.35   # 이 안에서만 스냅한다 — 밖이면 검출이 다른 것을 잡은 것이다


def snap(want, label):
    near = [f for f in found if abs(f - want) <= TOL]
    if not near:
        print(f"# 🔺 {label} 경계를 못 찾아 대본 값을 씁니다 ({want:.3f}초)", file=sys.stderr)
        return want
    got = min(near, key=lambda f: abs(f - want))
    if abs(got - want) > 0.01:
        print(f"# · {label} 경계 {want:.3f} → 실물 {got:.3f}초 "
              f"({(got - want) * fps:+.1f} 프레임)", file=sys.stderr)
    return got


a, b = snap(exp_a, "앞"), snap(exp_b, "뒤")
print(f"{round(a * fps)} {round(b * fps)}")
PY
)
EOF
echo "   프레임: 0~$((CUT_A-1)) 을 남기고 ${CUT_A}~$((CUT_B-1)) 을 버리고 ${CUT_B}~ 을 잇습니다"

SA=$(python3 -c "print(f'{$CUT_A / $FPS:.6f}')")
SB=$(python3 -c "print(f'{$CUT_B / $FPS:.6f}')")
BAK="$D/.reel.pre-excise.mp4"
[ "$SRC" = "$D/reel.mp4" ] && cp "$SRC" "$BAK"
TMP="${TMPDIR:-/tmp}/lt-excise-$$"; mkdir -p "$TMP"; trap 'rm -rf "$TMP"' EXIT

# 🔴 영상은 **프레임 번호**로, 소리는 그 프레임의 초로 자른다 — 초로 영상을 자르면
#    부동소수 반올림이 경계 프레임을 한 장 넘나든다(위 실측이 그것이다).
ffmpeg -y -v error -i "$SRC" -filter_complex "\
[0:v]trim=start_frame=0:end_frame=${CUT_A},setpts=PTS-STARTPTS[v0];\
[0:a]atrim=start=0:end=${SA},asetpts=PTS-STARTPTS[a0];\
[0:v]trim=start_frame=${CUT_B},setpts=PTS-STARTPTS[v1];\
[0:a]atrim=start=${SB},asetpts=PTS-STARTPTS[a1];\
[v0][a0][v1][a1]concat=n=2:v=1:a=1[v][a]" \
  -map "[v]" -map "[a]" -c:v libx264 -crf 18 -preset medium -pix_fmt yuv420p \
  -c:a aac -b:a 192k -movflags +faststart "$TMP/out.mp4"
mv "$TMP/out.mp4" "$D/reel.mp4"
DUR=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$D/reel.mp4")
echo "✅ $D/reel.mp4 · $(python3 -c "print(f'{$DUR:.2f}')")초 (원본은 $(basename "$BAK"))"
