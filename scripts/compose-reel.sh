#!/usr/bin/env bash
# 릴스 합성 — 클립 + 자막 오버레이 + 정지 프레임 → reel.mp4
#
# 설계 결정:
#  · 전환은 **하드컷**. 과거 xfade offset 계산이 버그의 원인이었고(필터 미연결),
#    상황↔해설 교차 구조에서는 하드컷이 리듬에도 낫다.
#  · 컷마다 개별 ffmpeg 으로 굽고 concat 디먹서로 잇는다 → 필터 그래프가 짧아
#    디버깅이 쉽고, NUL 인자 전달 버그가 원천적으로 없다(docs/VIDEO.md 함정 1).
#  · 오디오 트랙을 만들지 않는다. BGM 은 인스타 앱에서 얹는다(ADR-0006).
#
# 사용법: ./scripts/compose-reel.sh output/drafts/{슬러그}
# 필요:   storyboard.json · clips/v-{n}.mp4 (상황 컷) · frames/f-*.png
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

W=1080; H=1920; FPS=30
MID_LEN=2          # 중간 CTA 노출 길이(초) — 컷 **끝**에서 이만큼 앞에 뜬다
WORK="$DIR/_seg"; rm -rf "$WORK"; mkdir -p "$WORK"

# 사전 조건 — 여기서 걸러야 ffmpeg 에러 메시지를 해석하는 시간을 아낀다
python3 - "$SRC" "$DIR" <<'PY'
import json, os, sys
src, dir_ = sys.argv[1], sys.argv[2]
d = json.load(open(src, encoding="utf-8"))
errs = []
for c in d["cuts"]:
    n = c["n"]
    if not os.path.exists(f"{dir_}/frames/f-{n}.png"):
        errs.append(f"컷{n}: frames/f-{n}.png 없음 — render-reel-frames.sh 를 먼저 돌리세요")
    if c["kind"] == "situation" and not os.path.exists(f"{dir_}/clips/v-{n}.mp4"):
        errs.append(f"컷{n}: clips/v-{n}.mp4 없음 — 클립을 먼저 생성하세요")
if d.get("cta") and not os.path.exists(f"{dir_}/frames/f-cta.png"):
    errs.append("frames/f-cta.png 없음")
if any(c.get("midCta") for c in d["cuts"]) and not os.path.exists(f"{dir_}/frames/f-mid.png"):
    errs.append("frames/f-mid.png 없음 — 중간 CTA 레이어가 안 나왔습니다")

# 🔴 음성이 컷 길이를 넘으면 문장이 잘린 채로 나간다. 렌더 뒤에는 안 보이므로 여기서 막는다.
import subprocess
for c in d["cuts"]:
    f = f"{dir_}/voice/v-{c['n']}.mp3"
    if not os.path.exists(f):
        continue
    dur = float(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration",
          "-of","csv=p=0",f], capture_output=True, text=True).stdout.strip() or 0)
    if dur > c["sec"]:
        errs.append(f"컷{c['n']}: 음성 {dur:.1f}초 > 컷 {c['sec']}초 — 문장이 잘립니다. 컷을 늘리거나 대사를 줄이세요")
    elif c["sec"] - dur < 0.3:
        print(f"⚠️ 컷{c['n']}: 여유 {c['sec']-dur:.1f}초 — 숨 쉴 틈이 없습니다")

if errs:
    print("❌ 합성 전 검사 실패:"); [print("   -", e) for e in errs]; sys.exit(1)
PY

# 컷 목록을 셸이 읽을 수 있는 줄로 뽑는다: n|kind|sec|midCta여부
CUTS="$(python3 -c "
import json; d=json.load(open('$SRC',encoding='utf-8'))
for c in d['cuts']:
    print(f\"{c['n']}|{c['kind']}|{c['sec']}|{1 if c.get('midCta') else 0}\")")"
CTA_SEC="$(python3 -c "
import json; d=json.load(open('$SRC',encoding='utf-8')); print(d.get('cta',{}).get('sec',0))")"

echo "▶ 합성 · ${W}×${H} · ${FPS}fps"

while IFS='|' read -r n kind sec has_mid; do
  [ -n "$n" ] || continue
  SEG="$WORK/seg-$n.mp4"; OVL="$DIR/frames/f-$n.png"

  # 중간 CTA 는 컷 끝 MID_LEN 초 동안만 뜬다 (REEL-CTA-VARIANTS: 22초에 스치듯)
  # ⚠️ mid 의 입력 인덱스가 분기마다 다르다 — 상황 컷은 [클립·자막·mid]=2, 해설 컷은 [프레임·mid]=1.
  #    고정값 2로 쓰면 해설 컷에서 `Invalid file index 2` 로 죽는다(2026-08-07 실측).
  MID_FILTER=""; MID_IN=""; OUTLABEL="[o]"
  if [ "$has_mid" = "1" ]; then
    [ "$kind" = "situation" ] && MID_IDX=2 || MID_IDX=1
    MID_IN="-i $DIR/frames/f-mid.png"
    MID_FILTER=";[o][${MID_IDX}:v]overlay=0:0:enable='between(t,$(echo "$sec - $MID_LEN" | bc),$sec)'[o2]"
    OUTLABEL="[o2]"
  fi

  if [ "$kind" = "situation" ]; then
    # 클립을 1080×1920 으로 맞추고(1076×1924 → 살짝 크롭) 자막 오버레이를 얹는다
    ffmpeg -nostdin -y -t "$sec" -i "$DIR/clips/v-$n.mp4" -i "$OVL" $MID_IN -filter_complex \
      "[0:v]scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,fps=$FPS,setsar=1[v];[v][1:v]overlay=0:0[o]$MID_FILTER" \
      -map "$OUTLABEL" -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 \
      "$SEG" >/tmp/lt-ffmpeg.log 2>&1 || { echo "  ✗ 컷 $n 합성 실패"; tail -12 /tmp/lt-ffmpeg.log; exit 1; }
  else
    # 해설·CTA 는 정지 프레임. 그림이 이미 1080×1920 이라 스케일만 확인한다
    ffmpeg -nostdin -y -loop 1 -framerate $FPS -t "$sec" -i "$OVL" $MID_IN -filter_complex \
      "[0:v]scale=$W:$H,setsar=1[o]$MID_FILTER" \
      -map "$OUTLABEL" -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 \
      "$SEG" >/tmp/lt-ffmpeg.log 2>&1 || { echo "  ✗ 컷 $n 합성 실패"; tail -12 /tmp/lt-ffmpeg.log; exit 1; }
  fi
  printf "  ✓ 컷 %s (%s %s초%s)\n" "$n" "$kind" "$sec" \
    "$([ "$has_mid" = "1" ] && echo " +중간CTA")"
done <<< "$CUTS"

# CTA 정지 프레임
if [ "$CTA_SEC" -gt 0 ]; then
  ffmpeg -y -loop 1 -framerate $FPS -t "$CTA_SEC" -i "$DIR/frames/f-cta.png" \
    -vf "scale=$W:$H,setsar=1" -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 \
    "$WORK/seg-cta.mp4" >/tmp/lt-ffmpeg.log 2>&1 \
    || { echo "  ✗ CTA 실패"; tail -12 /tmp/lt-ffmpeg.log; exit 1; }
  echo "  ✓ CTA (${CTA_SEC}초)"
fi

# 이어붙이기
: > "$WORK/list.txt"
while IFS='|' read -r n _ _ _; do [ -n "$n" ] && echo "file 'seg-$n.mp4'" >> "$WORK/list.txt"; done <<< "$CUTS"
[ "$CTA_SEC" -gt 0 ] && echo "file 'seg-cta.mp4'" >> "$WORK/list.txt"

# 🔴 세그먼트가 다 있는지 concat **전에** 확인한다.
# concat 은 파일이 빠져도 짧은 결과물을 내놓고 exit 0 으로 끝날 수 있다(2026-08-07 실측:
# ffmpeg 가 stdin 을 먹어 해설 컷 3개가 안 만들어졌는데 5초짜리가 ✅ 로 나왔다).
MISSING=0
while read -r _ f; do
  f="${f%\'}"; f="${f#\'}"
  [ -f "$WORK/$f" ] || { echo "  ✗ 세그먼트 없음: $f"; MISSING=1; }
done < "$WORK/list.txt"
[ "$MISSING" -eq 0 ] || { echo "❌ 합성 중단 — 세그먼트가 빠졌습니다"; exit 1; }

ffmpeg -y -f concat -safe 0 -i "$WORK/list.txt" -c copy -movflags +faststart \
  "$WORK/mute.mp4" >/tmp/lt-ffmpeg.log 2>&1 \
  || { echo "❌ concat 실패"; tail -12 /tmp/lt-ffmpeg.log; exit 1; }

# ── 오디오 믹스 ────────────────────────────────────────────
# 대사를 각 컷 시작 시각에 배치하고, BGM 을 그 아래 깐다.
# 대사 구간에서는 BGM 이 자동으로 눌린다(sidechaincompress = 더킹) —
# 안 누르면 말이 음악에 묻힌다. 제품의 bgmDucking.ts 와 같은 사고방식이다.
python3 - "$SRC" "$DIR" "$WORK" <<'PY' > "$WORK/mixcmd.txt"
import json, os, sys
src, dir_, work = sys.argv[1], sys.argv[2], sys.argv[3]
d = json.load(open(src, encoding="utf-8"))

voices, t = [], 0
for c in d["cuts"]:
    f = f"{dir_}/voice/v-{c['n']}.mp3"
    if os.path.exists(f):
        voices.append((f, t))          # (파일, 시작 밀리초용 초)
    t += c["sec"]
total = t + d.get("cta", {}).get("sec", 0)
bgm = f"{dir_}/bgm.mp3" if os.path.exists(f"{dir_}/bgm.mp3") else None

if not voices and not bgm:
    print("SKIP"); raise SystemExit

ins = [f"-i {work}/mute.mp4"]
if bgm: ins.append(f"-i {bgm}")
for f, _ in voices: ins.append(f"-i {f}")

idx = 1
parts, labels = [], []
if bgm:
    bgm_idx, idx = idx, idx + 1
for i, (_, start) in enumerate(voices):
    ms = int(start * 1000)
    parts.append(f"[{idx+i}:a]adelay={ms}|{ms}[d{i}]")
    labels.append(f"[d{i}]")

if labels:
    # ⚠️ ffmpeg 는 라벨을 **한 번만** 소비한다. [vo] 를 더킹 사이드체인과 최종 믹스에
    #    둘 다 쓰려면 asplit 으로 갈라야 한다 ("matches no streams" 의 원인, 2026-08-08).
    parts.append("".join(labels) + f"amix=inputs={len(labels)}:normalize=0,asplit=2[vo1][vo2]")
if bgm and labels:
    parts.append(f"[{bgm_idx}:a]volume=0.55[bg]")
    # threshold 낮게·ratio 높게 = 말이 나오면 확실히 비켜준다
    parts.append("[bg][vo1]sidechaincompress=threshold=0.02:ratio=12:attack=5:release=350[bgd]")
    parts.append(f"[bgd][vo2]amix=inputs=2:normalize=0,afade=t=out:st={total-1.5}:d=1.5[a]")
elif bgm:
    parts.append(f"[{bgm_idx}:a]volume=0.85,afade=t=out:st={total-1.5}:d=1.5[a]")
else:
    parts.append("[vo1]anull[a];[vo2]anullsink")

print(" ".join(ins))
print(";".join(parts))
PY

if [ "$(head -1 "$WORK/mixcmd.txt")" = "SKIP" ]; then
  mv "$WORK/mute.mp4" "$DIR/reel.mp4"
  echo "  · 오디오 없음 — 무음으로 출력"
else
  MIX_IN="$(sed -n 1p "$WORK/mixcmd.txt")"
  MIX_FG="$(sed -n 2p "$WORK/mixcmd.txt")"
  # shellcheck disable=SC2086
  ffmpeg -nostdin -y $MIX_IN -filter_complex "$MIX_FG" \
    -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 160k -movflags +faststart \
    "$DIR/reel.mp4" >/tmp/lt-ffmpeg.log 2>&1 \
    || { echo "❌ 오디오 믹스 실패"; tail -14 /tmp/lt-ffmpeg.log; exit 1; }
  echo "  ✓ 오디오 믹스 (대사 + BGM 더킹)"
fi
rm -rf "$WORK"

LEN="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")"
DIM="$(ffprobe -v error -show_entries stream=width,height,r_frame_rate -of csv=p=0 "$DIR/reel.mp4")"
AUD="$(ffprobe -v error -select_streams a -show_entries stream=codec_name -of csv=p=0 "$DIR/reel.mp4")"
echo "✅ $DIR/reel.mp4"
echo "   ${LEN}초 · $DIM · 오디오=${AUD:-없음(정상)} · $(du -h "$DIR/reel.mp4" | cut -f1)"
echo "   ⚠️ BGM 은 인스타 앱에서 얹으세요 (인앱 음원이 도달에 유리)"
