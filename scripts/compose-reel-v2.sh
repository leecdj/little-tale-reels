#!/usr/bin/env bash
# compose-reel-v2.sh — 클립 + 자막 프레임 + 목소리를 한 편으로 합친다.
#
# 🔴 왜 생겼나 (2026-08-23): make-reel Phase 5 가 「합성 스크립트는 아직 없다 —
#    1편은 수동 합성하고, 반복되는 단계가 드러나면 그때 스크립트로 굳힌다」였다.
#    「현관에서」를 손으로 조립하며 단계가 드러났으므로 여기 굳힌다.
#
# 규약 (전부 기존 산출물 그대로 쓴다 — 새 형식을 만들지 않는다):
#   clips/cutN.mp4      장면 컷의 5초 클립. **연구 컷(rcard)에는 없다** (카드가 화면을 채운다)
#   frames/f-N-i.png    자막 오버레이 — 장면 컷은 **투명**, 연구·착지·CTA 는 꽉 찬 판
#   voice/v-N-i.mp3     줄 단위 목소리 (gen-voice-onetake.py 산출)
#
# 🔴 **길이는 목소리가 정한다.** storyboard 의 `sec` 은 예산 검사용이고, 실제로 나갈 길이는
#    «그 줄을 읽는 데 걸린 시간 + 숨»이다. sec 을 강제하면 말이 잘리거나 빈 구간이 생긴다.
#
# 🔴 **클립은 뒤에서 잘라 쓴다.** Kling 은 5초에 움직임을 균등 배분하므로 앞 2초만 쓰면
#    움직임의 40%만 들어온다 (make-reel Phase 5). 줄 길이만큼 **끝에서** 떼어 쓴다.
#
# 사용법: ./scripts/compose-reel-v2.sh output/drafts/{슬러그}
set -euo pipefail
DIR="${1:?편 폴더가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ $SB 없음"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/lt-compose-$$-XXXXXX")"   # 🔴 고정 이름 금지 (CLAUDE.md §5)
trap 'rm -rf "$W"' EXIT
GAP=0.15

# ── 조각 목록을 대본에서 뽑는다 ────────────────────────────────────────────────
python3 - "$DIR" "$W" "$GAP" <<'PY'
import json, pathlib, subprocess, sys
d_ = pathlib.Path(sys.argv[1]); w = pathlib.Path(sys.argv[2]); gap = float(sys.argv[3])
sb = json.loads((d_ / "storyboard.json").read_text(encoding="utf-8"))

def dur(p):
    o = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                        "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout
    return float(o.strip() or 0)

rows = []
for c in sb["cuts"]:
    n = c["n"]
    lines = c.get("vo") or []
    clip = d_ / "clips" / f"cut{n}.mp4"
    for i, _ in enumerate(lines):
        v = d_ / "voice" / f"v-{n}-{i}.mp3"
        f = d_ / "frames" / f"f-{n}-{i}.png"
        if not v.exists() or not f.exists():
            sys.exit(f"❌ 조각 없음: {v.name if not v.exists() else f.name}")
        rows.append({"kind": "rcard" if c.get("rcard") else "scene",
                     "clip": str(clip) if clip.exists() else "",
                     "frame": str(f), "voice": str(v),
                     "sec": round(dur(v) + gap, 3)})
# 착지 · CTA — 목소리가 없는 정지 카드
for name, key in (("land", "landSec"), ("cta", None)):
    p = d_ / "frames" / f"f-{name}.png"
    if not p.exists():
        continue
    sec = float(sb["meta"].get("landSec", 2.5)) if key else float(sb.get("cta", {}).get("sec", 2.5))
    rows.append({"kind": "card", "clip": "", "frame": str(p), "voice": "", "sec": round(sec, 3)})

(w / "rows.json").write_text(json.dumps(rows, ensure_ascii=False, indent=1))
print(f"▶ 조각 {len(rows)}개 · 총 {sum(r['sec'] for r in rows):.1f}초")
PY

N=$(python3 -c "import json;print(len(json.load(open('$W/rows.json'))))")

# ── 조각마다 영상 한 토막 ─────────────────────────────────────────────────────
for i in $(seq 0 $((N - 1))); do
  read -r KIND CLIP FRAME SEC <<<"$(python3 -c "
import json;r=json.load(open('$W/rows.json'))[$i]
print(r['kind'], r['clip'] or '-', r['frame'], r['sec'])")"
  OUT="$W/seg-$(printf %02d "$i").mp4"
  if [ "$KIND" = "scene" ] && [ "$CLIP" != "-" ]; then
    # 🔴 클립 **끝에서** SEC 만큼 떼어 쓴다 — 움직임이 뒤에 몰려 있다
    CLEN=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$CLIP")
    SS=$(python3 -c "print(max(0.0, $CLEN - $SEC))")
    ffmpeg -y -ss "$SS" -t "$SEC" -i "$CLIP" -i "$FRAME" -filter_complex \
      "[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1[v];[v][1:v]overlay=0:0:format=auto[o]" \
      -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -preset veryfast "$OUT" >/dev/null 2>&1
  else
    # 연구 카드·착지·CTA — 꽉 찬 판을 그대로 세운다
    ffmpeg -y -loop 1 -t "$SEC" -i "$FRAME" -filter_complex \
      "[0:v]scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1[o]" \
      -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -preset veryfast "$OUT" >/dev/null 2>&1
  fi
  printf "  %s %s %.2fs\n" "$(printf %02d "$i")" "$KIND" "$SEC"
done

# ── 소리 — 줄마다 목소리 + 숨, 카드는 무음 ────────────────────────────────────
for i in $(seq 0 $((N - 1))); do
  read -r VOICE SEC <<<"$(python3 -c "
import json;r=json.load(open('$W/rows.json'))[$i]
print(r['voice'] or '-', r['sec'])")"
  # 🔴 중간 산출은 **wav** 다. AAC 조각을 `-c copy` 로 이어 붙이면 프레임 경계 때문에
  #    무음 조각이 조용히 짧아진다 — 실측: 영상 27.7초인데 소리가 23.6초에서 끊겼고
  #    착지·CTA 5초가 통째로 무음이 됐다. wav 는 길이가 정확하고 마지막에 한 번만 인코딩한다.
  AOUT="$W/aud-$(printf %02d "$i").wav"
  if [ "$VOICE" != "-" ]; then
    ffmpeg -y -i "$VOICE" -af "aresample=44100,apad" -t "$SEC" -ac 1 -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  else
    ffmpeg -y -f lavfi -t "$SEC" -i anullsrc=r=44100:cl=mono -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  fi
done

# ── 이어 붙이기 ───────────────────────────────────────────────────────────────
: > "$W/vlist.txt"; : > "$W/alist.txt"
for i in $(seq 0 $((N - 1))); do
  echo "file '$W/seg-$(printf %02d "$i").mp4'" >> "$W/vlist.txt"
  echo "file '$W/aud-$(printf %02d "$i").wav'" >> "$W/alist.txt"
done
ffmpeg -y -f concat -safe 0 -i "$W/vlist.txt" -c copy "$W/video.mp4" >/dev/null 2>&1
ffmpeg -y -f concat -safe 0 -i "$W/alist.txt" -c copy "$W/audio.wav" >/dev/null 2>&1
# 🔴 소리를 **영상 길이에 맞춰 채운 뒤** 자른다. apad 없이 -shortest 만 쓰면 소리가 짧을 때
#    영상이 잘려 착지·CTA 가 통째로 사라진다 (실측 2026-08-23).
ffmpeg -y -i "$W/video.mp4" -i "$W/audio.wav" -filter_complex "[1:a]apad[a]" \
  -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 128k -shortest "$DIR/reel.mp4" >/dev/null 2>&1

D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")
S=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$DIR/reel.mp4")
printf "\n✅ %s/reel.mp4 · %s · %.1f초\n" "$DIR" "$S" "$D"
echo "   👤 다음: ship-check → 게이트 ② (mp4 + 텍스트 시트)"
