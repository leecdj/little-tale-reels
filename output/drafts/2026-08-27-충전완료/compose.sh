#!/usr/bin/env bash
# 「충전 완료」 — 벤치마크 RefPost0008 1:1 이식본 합성
#
# 🔴 이 편은 **자막이 0줄, 대사가 0줄, CTA 가 0장**이다. 그래서 표준 릴스 파이프라인
#    (storyboard.json → check-storyboard → render-reel-frames → compose-reel)을 타지 않는다.
#    그쪽은 «자막이 있다»를 전제로 서 있다. 여기는 장면 + 효과음뿐이다.
#    두 번째 무자막 편이 생기면 그때 scripts/ 로 올린다 (make-reel Phase 5 의 규율).
#
# 컷 자리는 원본 실측이다 (scripts/analyze-reel.sh + 프레임 전수):
#   컷1 0.000–2.000 · 컷2 2.000–6.430 · 컷3 6.430–7.970 · 컷4 7.970–10.005
# HUD 전환도 원본 실측이다 (0.1초 간격 색 판정):
#   0.0–2.0 빨강 0%  ·  2.0–8.0 없음  ·  8.0–8.6 빨강 빈칸  ·  8.7–끝 초록 100%
set -euo pipefail
cd "$(dirname "$0")"
OUT=reel.mp4
W=1080; H=1920; FPS=30

# ── ① 컷마다 «쓸 구간»을 잘라 규격화한다 ────────────────────────────
# 🔴 Kling 은 5초에 움직임을 제 마음대로 배분한다. 컷 자리가 5초보다 짧으면
#    «어느 구간을 쓸지»가 연출이다 (LESSONS §2). 필름스트립으로 실제로 보고 골랐다:
#      컷1  0.00~ : 문이 열리고 손이 내려온다 — 앞부터 쓴다
#      컷2  0.30~ : 앞 0.3초는 정지라 버린다
#      컷3  1.00~ : 가방이 떨어지고 무릎을 꿇는 구간. 2.46초를 1.6배로 당겨 1.54초에 맞춘다
#      컷4  0.00~ : 눈이 감기고 미소가 번지는 구간 — 앞부터 쓴다
# 🔴 `-t` 는 **출력** 길이다 — 배속을 걸어도 여기에 소스 길이를 넣지 않는다 (2026-08-27 실측).
#    처음엔 `-t $((dur*rate))` 로 써서 컷3 이 1.54초가 아니라 2.46초로 나왔고, 그만큼 컷4 가
#    뒤에서 잘렸다. 그런데 최종 mux 가 `-shortest` 라 **총 길이는 10.005초로 맞았고**
#    `ffprobe` 로는 아무 이상이 안 보였다. 컷 경계를 눈으로 볼 때까지 안 드러나는 자리다.
seg () { # seg <n> <ss> <출력길이> [setpts배속]
  local n="$1" ss="$2" dur="$3" rate="${4:-1}"
  local vf="scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,fps=$FPS"
  [ "$rate" != "1" ] && vf="setpts=PTS/$rate,$vf"
  ffmpeg -y -v error -ss "$ss" -i "clips/cut$n.raw.mp4" -t "$dur" \
         -vf "$vf" -an -c:v libx264 -crf 16 -pix_fmt yuv420p "clips/cut$n.cut.mp4"
}
seg 1 0.00 2.000
seg 2 0.30 4.430
seg 3 1.00 1.540 1.6
seg 4 0.00 2.035

# 🔴 컷마다 실제 길이를 **재서** 확인한다. 위 버그는 총 길이가 맞아서 안 보였다 —
#    보이는 자리는 «컷 하나하나»뿐이다.
want=(2.000 4.430 1.540 2.035)
for i in 1 2 3 4; do
  got=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "clips/cut$i.cut.mp4")
  ok=$(awk -v a="$got" -v b="${want[$((i-1))]}" 'BEGIN{d=a-b; if(d<0)d=-d; print (d<0.05)?1:0}')
  printf "  컷%s %.3fs (목표 %s) %s\n" "$i" "$got" "${want[$((i-1))]}" \
         "$([ "$ok" = 1 ] && echo ✓ || echo '❌ 어긋남')"
  [ "$ok" = 1 ] || exit 1
done

printf "file 'cut%s.cut.mp4'\n" 1 2 3 4 > clips/concat.txt
ffmpeg -y -v error -f concat -safe 0 -i clips/concat.txt -c copy clips/_joined.mp4

# ── ② 네온 배터리 HUD ────────────────────────────────────────────
# 자리는 컷마다 다르다 — **밤하늘 위에만** 놓는다(네온은 어두운 배경에서만 네온이다).
# 실측으로 «두 프레임에서 동시에 밤인» 가장 큰 자리를 찾아 잡은 값이다.
. ../../../scripts/_resolve-py.sh
"$PY" ../../../scripts/gen-battery-hud.py hud/cut1 --cx 0.667 --cy 0.190 --w 270 >/dev/null
"$PY" ../../../scripts/gen-battery-hud.py hud/cut4 --cx 0.380 --cy 0.164 --w 270 >/dev/null

ffmpeg -y -v error -i clips/_joined.mp4 \
  -i hud/cut1/battery-zero.png -i hud/cut4/battery-empty.png -i hud/cut4/battery-full.png \
  -filter_complex "\
[0][1]overlay=0:0:enable='between(t,0,2.0)'[a];\
[a][2]overlay=0:0:enable='between(t,8.00,8.60)'[b];\
[b][3]overlay=0:0:enable='gte(t,8.70)'[v]" \
  -map "[v]" -c:v libx264 -crf 16 -pix_fmt yuv420p -r $FPS clips/_hud.mp4

# ── ③ 소리 ──────────────────────────────────────────────────────
# 🔴 이 편은 소리가 대본이다. 자리는 원본 스펙트로그램에서 읽은 것이다:
#      0.0 문 열림 · 0.9 지친 발소리 · 2.85 아이 탄성 · 4.75 아이 웃음
#      7.35 가방 떨어짐 · 8.45 포옹 · 8.60 충전 차임 · 9.00 아빠 웃음
# 효과음은 합성(gen-foley.py), 웃음·탄성만 TTS(gen-voice.sh) — 그건 합성이 안 된다.
ffmpeg -y -v error \
  -i bgm.mp3 \
  -i sfx/door-open.wav -i sfx/steps-tired.wav \
  -ss 0.10 -t 0.80 -i sfx/gasp-milli.mp3 \
  -ss 0.15 -t 1.60 -i sfx/laugh-milli.mp3 \
  -i sfx/bag-drop.wav -i sfx/hug.wav -i sfx/charge.wav \
  -ss 0.10 -t 1.70 -i sfx/laugh-dad.mp3 \
  -filter_complex "\
[0:a]volume=0.30,afade=t=out:st=9.2:d=0.8[bgm];\
[1:a]volume=0.90,adelay=0|0[s1];\
[2:a]volume=0.55,adelay=900|900[s2];\
[3:a]volume=0.85,adelay=2850|2850[s3];\
[4:a]volume=0.80,adelay=4750|4750[s4];\
[5:a]volume=0.85,adelay=7350|7350[s5];\
[6:a]volume=0.70,adelay=8450|8450[s6];\
[7:a]volume=1.15,adelay=8600|8600[s7];\
[8:a]volume=0.75,adelay=9000|9000[s8];\
[bgm][s1][s2][s3][s4][s5][s6][s7][s8]amix=inputs=9:normalize=0:dropout_transition=0,\
alimiter=limit=0.95,aresample=48000[a]" \
  -map "[a]" -t 10.005 -c:a aac -b:a 192k clips/_mix.m4a

# ── ④ 합치기 ────────────────────────────────────────────────────
ffmpeg -y -v error -i clips/_hud.mp4 -i clips/_mix.m4a \
  -map 0:v -map 1:a -c:v copy -c:a copy -shortest -movflags +faststart "$OUT"

echo "✅ $OUT"
ffprobe -v error -show_entries format=duration -show_entries stream=codec_type,width,height,r_frame_rate \
        -of default=nw=1 "$OUT"
