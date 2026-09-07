#!/usr/bin/env bash
# 완성본의 «연구 카드 구간»만 새 프레임으로 덮는다 — 파이프라인을 다시 돌리지 않는다.
#
# 왜 생겼나 (2026-09-03 · 사용자 지시 「연구 카드를 대사에 알맞게 구조화하여 잘보이게」):
#   예약된 릴스 세 편의 연구 판이 **자기 대사와 딴 얘기를 하고 있었다**. 고칠 것은
#   `meta.research` 한 덩어리인데, `compose-reel-v2.sh` 를 다시 돌리면 컷 길이·음성
#   창·전환음이 전부 다시 계산된다 — 사용자가 승인한 완성본이 아니게 된다
#   (원칙: `edit-master-not-pipeline` · `swap-head-cover.sh` 와 같은 계열).
#
# 🔴 연구 컷은 **클립이 없다** — `f-{n}-{i}.png` 정지판 + 선생님 입 모션(3단 순환)이
#    전부다. 그래서 `compose-reel-v2.sh` 의 그 자리와 **같은 레시피**로 조각을 다시 굽고
#    마스터의 그 프레임 구간만 갈아끼우면 픽셀이 계약대로 맞는다. 소리는 안 건드린다.
#
# 🔴 **레시피를 여기 베껴 두면 갈린다.** compose 쪽이 바뀌면 이 스크립트가 조용히 옛
#    화면을 굽는다 — 그래서 짝 시험(`swap-research-card.test.sh`)이 두 곳의 필터 문자열이
#    같은지를 본다.
#
# 사용법:
#   ./scripts/swap-research-card.sh <폴더> <마스터.mp4> <출력.mp4> [새커버.png]
#     · 구간·길이는 storyboard.json 에서 **계산**한다(compose 의 rows 와 같은 식).
#     · 넷째 인자를 주면 머리 커버(0..coverSec*30-1 프레임)도 같이 덮는다.
#   ./scripts/swap-research-card.sh --plan <폴더> <마스터.mp4>   # 계산만 보여준다
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

_plan() {   # _plan <폴더> <마스터> → "커버프레임 시작 끝 총프레임" + 조각 목록(stdout)
  python3 - "$1" "$2" <<'PLANPY'
import json, os, subprocess, sys

d, master = sys.argv[1], sys.argv[2]
sb = json.load(open(os.path.join(d, "storyboard.json"), encoding="utf-8"))
meta = sb["meta"]


def grid(sec):
    return round(round(float(sec) * 30) / 30, 6)


rows = []
for c in sb["cuts"]:
    lines = c.get("vo") or []
    vos = c.get("voSec")
    if lines and not vos:
        sys.exit("❌ voSec 이 없는 컷이 있다 — 이 도구는 «이미 나간 판»만 다룬다: 컷%s" % c["n"])
    for i, _ in enumerate(lines):
        rows.append({"kind": "rcard" if c.get("rcard") else "scene", "cut": c["n"], "line": i,
                     "nfr": round(grid(vos[i]) * 30), "sec": grid(vos[i])})
for name, key in (("land", "landSec"), ("cta", None)):
    if not os.path.exists(os.path.join(d, "frames", "f-%s.png" % name)):
        continue
    sec = float(meta.get("landSec", 2.5)) if key else float((sb.get("cta") or {}).get("sec", 2.5))
    rows.append({"kind": "card", "cut": name, "line": 0, "nfr": round(round(sec, 3) * 30),
                 "sec": round(sec, 3)})

bars_cut = next((c["n"] for c in sb["cuts"] if c.get("rcard") and not c.get("rpeek")), None)
cover = round(max(0.4, float(meta.get("coverSec") or 0.4)) * 30)
total = cover + sum(r["nfr"] for r in rows)

got = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-count_frames",
                      "-show_entries", "stream=nb_read_frames", "-of", "csv=p=0", master],
                     capture_output=True, text=True).stdout.strip()
if str(total) != got:
    sys.exit("❌ 계산한 %s프레임과 마스터의 %s프레임이 다르다 — 이 마스터는 이 대본에서 "
             "나온 판이 아니다(사람이 손본 판일 수 있다)." % (total, got))

f, first, last, segs = cover, None, None, []
for r in rows:
    if r["kind"] == "rcard":
        if first is None:
            first = f
        last = f + r["nfr"]
        segs.append("%s %s %d %.6f %d" % (r["cut"], r["line"], r["nfr"], r["sec"],
                                          1 if (r["cut"] == bars_cut and r["line"] == 0) else 0))
    f += r["nfr"]
if first is None:
    sys.exit("❌ 연구 컷이 없다")
print("META %d %d %d %d" % (cover, first, last, total))
print("\n".join(segs))
PLANPY
}

if [ "${1:-}" = "--plan" ]; then
  _plan "${2:?폴더}" "${3:?마스터}"
  exit 0
fi

DIR="${1:?폴더 경로}"; SRC="${2:?마스터 mp4}"; OUT="${3:?출력 mp4}"; COVER="${4:-}"
[ -f "$DIR/storyboard.json" ] || { echo "❌ storyboard.json 없음"; exit 1; }
[ -f "$SRC" ] || { echo "❌ 마스터 없음: $SRC"; exit 1; }
[ -z "$COVER" ] || [ -f "$COVER" ] || { echo "❌ 커버 없음: $COVER"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/lt-swaprc-$$-XXXX")"
trap 'rm -rf "$W"' EXIT

PLAN="$(_plan "$DIR" "$SRC")"
read -r _ COVN RSTART REND TOTAL <<<"$(printf '%s\n' "$PLAN" | head -1)"
echo "▶ $(basename "$DIR") · 총 ${TOTAL}프레임 · 연구 구간 ${RSTART}..$((REND-1)) ($((REND-RSTART))프레임)"
[ -z "$COVER" ] || echo "   머리 커버 0..$((COVN-1)) ($COVN프레임) 도 덮습니다"

# ── ① 연구 조각을 compose-reel-v2.sh 와 **같은 레시피**로 다시 굽는다 ────────────
M1="$DIR/frames/f-mouth-m1.png"; M2="$DIR/frames/f-mouth-m2.png"
B1="$DIR/frames/f-bars-1.png"; B2="$DIR/frames/f-bars-2.png"; B3="$DIR/frames/f-bars-3.png"
[ -f "$M1" ] && [ -f "$M2" ] || { echo "❌ 선생님 입 프레임이 없습니다"; exit 1; }
P=0.30
: > "$W/vlist.txt"
# 🔴 파이프로 while 을 돌리지 않는다 — 서브셸이라 `exit 1` 이 이 스크립트를 못 죽인다
#    (조각 하나가 실패해도 «성공»으로 이어 붙는다). 목록을 파일로 떨어뜨려 읽는다.
printf '%s\n' "$PLAN" | tail -n +2 > "$W/segs.txt"
I=0
while read -r CUT LINE NFR SEC BARSIN; do
  FRAME="$DIR/frames/f-$CUT-$LINE.png"
  [ -f "$FRAME" ] || { echo "❌ 프레임 없음: $FRAME"; exit 1; }
  SEGOUT="$W/rc-$(printf %02d "$I").mp4"
  BARSOK=0
  [ "$BARSIN" = "1" ] && [ -f "$B1" ] && [ -f "$B2" ] && [ -f "$B3" ] && BARSOK=1
  if [ "$BARSOK" = "1" ]; then
    BIN="-loop 1 -t $SEC -i $B1 -loop 1 -t $SEC -i $B2 -loop 1 -t $SEC -i $B3"
    BFC="[b][4:v]overlay=0:0:enable='lt(t,0.12)'[bb1];\
[bb1][5:v]overlay=0:0:enable='between(t,0.12,0.24)'[bb2];\
[bb2][6:v]overlay=0:0:enable='between(t,0.24,0.36)'[bs];"
    BSRC="bs"
  else
    BIN=""; BFC=""; BSRC="b"
  fi
  # 🔴 `-nostdin` — ffmpeg 은 기본으로 stdin 을 읽는다. 이 while 은 목록 파일을 stdin
  #    으로 받으므로, 없으면 **ffmpeg 이 남은 줄을 먹어** 다음 반복이 반 토막 난 줄을
  #    읽는다(실측: 「7 1 64 …」가 「1 64 …」로 밀려 f-1-64.png 를 찾았다).
  # shellcheck disable=SC2086
  ffmpeg -nostdin -y -v error -loop 1 -t "$SEC" -i "$FRAME" -loop 1 -t "$SEC" -i "$M1" \
         -loop 1 -t "$SEC" -i "$M2" -loop 1 -t "$SEC" -i "$M1" $BIN -filter_complex \
    "[0:v]scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1[b];\
$BFC\
[$BSRC][1:v]overlay=0:0:enable='between(mod(t,$P),0.075,0.150)'[m1];\
[m1][2:v]overlay=0:0:enable='between(mod(t,$P),0.150,0.225)'[m2];\
[m2][3:v]overlay=0:0:enable='between(mod(t,$P),0.225,0.300)'[o]" \
    -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -frames:v "$NFR" -preset veryfast "$SEGOUT"
  echo "file '$SEGOUT'" >> "$W/vlist.txt"
  I=$((I + 1))
done < "$W/segs.txt"
ffmpeg -y -v error -f concat -safe 0 -i "$W/vlist.txt" -c copy "$W/rcard.mp4"
RCN=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$W/rcard.mp4")
WANT=$((REND - RSTART))
[ "$RCN" = "$WANT" ] || { echo "❌ 새 연구 구간이 ${RCN}프레임 — ${WANT}프레임이어야 합니다"; exit 1; }

# ── ② 마스터에 되박는다. **소리는 그대로 복사**한다 ─────────────────────────────
#    한 번만 인코딩한다 — 머리·본문·꼬리를 따로 굽고 붙이면 세대 손실이 두 번 쌓인다.
if [ -n "$COVER" ]; then
  ffmpeg -y -v error -i "$SRC" -i "$W/rcard.mp4" -loop 1 -framerate 30 -t 3 -i "$COVER" -filter_complex "\
[0:v]split=2[s1][s2];\
[2:v]scale=1080:1920,setsar=1,fps=30,trim=start_frame=0:end_frame=${COVN},setpts=PTS-STARTPTS[cov];\
[s1]trim=start_frame=${COVN}:end_frame=${RSTART},setpts=PTS-STARTPTS[mid];\
[1:v]setpts=PTS-STARTPTS[rc];\
[s2]trim=start_frame=${REND},setpts=PTS-STARTPTS[tail];\
[cov][mid][rc][tail]concat=n=4:v=1:a=0[v]" \
    -map "[v]" -map 0:a -c:a copy \
    -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart "$OUT"
else
  ffmpeg -y -v error -i "$SRC" -i "$W/rcard.mp4" -filter_complex "\
[0:v]split=2[s1][s2];\
[s1]trim=start_frame=0:end_frame=${RSTART},setpts=PTS-STARTPTS[head];\
[1:v]setpts=PTS-STARTPTS[rc];\
[s2]trim=start_frame=${REND},setpts=PTS-STARTPTS[tail];\
[head][rc][tail]concat=n=3:v=1:a=0[v]" \
    -map "[v]" -map 0:a -c:a copy \
    -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart "$OUT"
fi

# ── ③ 검증 — 프레임 수와 **소리**가 한 톨도 안 달라야 한다 ─────────────────────
AFT=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$OUT")
[ "$AFT" = "$TOTAL" ] || { echo "❌ 프레임 수가 ${TOTAL} → ${AFT} 로 달라졌습니다"; exit 1; }
A0=$(ffmpeg -v error -i "$SRC" -map 0:a -f md5 - | sed 's/^MD5=//')
A1=$(ffmpeg -v error -i "$OUT" -map 0:a -f md5 - | sed 's/^MD5=//')
[ "$A0" = "$A1" ] || { echo "❌ 소리가 바뀌었습니다 ($A0 → $A1)"; exit 1; }
printf '✅ %s · %s프레임 · 소리 동일(%s)\n' "$OUT" "$AFT" "${A0:0:12}"
