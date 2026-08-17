#!/usr/bin/env bash
# 릴스 합성 — 클립 + 대사별 자막 + 음성 + BGM → reel.mp4
#
# 설계 결정:
#  · 전환은 **하드컷**. 과거 xfade offset 계산이 버그의 원인이었고(VIDEO.md 함정),
#    드라마 구조에서는 하드컷이 리듬에도 낫다.
#  · **대사 한 줄 = 자막 한 장.** 말이 바뀌면 글자도 바뀌어야 자막이지, 안 바뀌면 배경이다.
#  · 컷마다 개별 ffmpeg 으로 굽고 concat 으로 잇는다 → 필터 그래프가 짧아 디버깅이 쉽다.
#  · ffmpeg 명령은 파이썬이 셸 스크립트로 써서 bash 가 실행한다. NUL 인자 전달 버그를
#    원천적으로 피한다(VIDEO.md 함정 1).
#
# 사용법: ./scripts/compose-reel.sh output/drafts/{슬러그}
# 필요:   storyboard.json · clips/v-{n}.mp4 · frames/f-{n}-{i}.png
#         🔴 나레이션·BGM 은 없다 — reel.mp4 는 **무음**이고 음원은 CapCut 에서 넣는다
#         (ADR-0006 §1 나레이션 없음 · ADR-0016 음원은 CapCut)
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

WORK="$DIR/_seg"; rm -rf "$WORK"; mkdir -p "$WORK"

python3 - "$SRC" "$DIR" "$WORK" > "$WORK/build.sh" <<'PY'
import json, os, shlex, subprocess, sys

src, D, WORK = sys.argv[1], sys.argv[2], sys.argv[3]
W, H, FPS, GAP = 1080, 1920, 30, 0.45     # GAP = 대사 사이 숨
d = json.load(open(src, encoding="utf-8"))
cuts, cta = d["cuts"], d.get("cta") or {}
meta = d.get("meta") or {}
# 착지 카드는 둘 다 있을 때만 나간다 — 행동만 있으면 잔소리, 속마음만 있으면 감상이다.
# 길이는 `meta.landSec`(기본 4.5초). 🔴 `make-srt.py` 와 **같은 기본값**이어야 SRT 가 안 밀린다.
LAND = float(meta.get("landSec") or 4.5) if (meta.get("insight") and meta.get("takeaway")) else 0.0


def dur(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                 "-of", "csv=p=0", p], capture_output=True, text=True).stdout.strip() or 0)


def lines_of(c):
    vo = c.get("vo")
    return vo if isinstance(vo, list) else ([vo] if vo else [])


errs, out = [], []
for c in cuts:
    n, sec = c["n"], c["sec"]
    # 제목 카드는 자기 클립이 없다 — **첫 장면 클립을 배경으로 쓴다.**
    # 정지 이미지로 깔면 오프닝부터 화면이 멈춘다(드라마 구조의 전제가 깨진다).
    clip = f"{D}/clips/v-{n}.mp4"
    if c.get("kind") == "title" and not os.path.exists(clip):
        clip = f"{D}/clips/v-1.mp4"
    if not os.path.exists(clip):
        errs.append(f"컷{n}: {clip} 없음"); continue

    # 🔴 컷 길이가 클립보다 길면 ffmpeg 는 **조용히 클립 길이만큼만** 낸다.
    # 에러도 경고도 없고, 최종 길이가 짧아진 뒤에야 알게 된다. 대사도 같이 잘린다
    # (2026-08-08 실측: 41초로 짰는데 36.1초가 나왔고 컷2·4·6이 5.04초에서 끊겼다).
    # 🔴 **클립의 어느 구간을 쓸지** (2026-08-17 신설 · `clipFrom`).
    # Kling 은 5초에 움직임을 **균등 배분**한다. 컷이 3초면 앞 60% 만 쓰이고,
    # 훅 컷의 첫 0.5초는 사실상 정지다 — 1호에서 실측으로 확인한 미달이 이것이었다.
    # 뒷구간을 쓰면 같은 클립으로 «이미 움직이는 중»을 얻는다. 재생성이 0원이다.
    cf = float(c.get("clipFrom", 0) or 0)
    cd_ = dur(clip)
    if cd_ and cf + sec > cd_ + 0.05:
        errs.append(f"컷{n}: clipFrom {cf}초 + 컷 {sec}초 = {cf + sec}초 > 클립 {cd_:.1f}초 "
                    f"— 조용히 잘립니다. clipFrom 을 줄이거나 컷을 줄이세요")

    ls = lines_of(c)

    # 🔴 자막 타이밍 = 컷 시간을 줄 수로 **균등 분할**한다 (2026-08-17 수정).
    #   나레이션은 ADR-0006 으로 폐기됐다. 옛 코드는 `voice/v-{n}-{i}.mp3` 길이로 타이밍을
    #   잡고, 파일이 없으면 **자막을 컷 전체에 깔았다** — 컷에 자막이 두 줄이면 둘이
    #   동시에 겹쳐 나간다(대본이 컷당 1줄이라 아직 안 터졌을 뿐이다).
    #   `make-srt.py` 와 **같은 규칙**이어야 mp4 와 CapCut용 SRT 가 어긋나지 않는다.
    # -ss 를 **입력 앞**에 둔다(입력 탐색) — 출력 타임스탬프가 0부터 다시 시작하므로
    # 아래 자막 overlay 의 `between(t,…)` 계산을 건드릴 필요가 없다.
    ins = (["-ss", f"{cf:.2f}"] if cf else []) + ["-i", clip]
    fg = [f"[0:v]scale={W}:{H}:force_original_aspect_ratio=increase,"
          f"crop={W}:{H},fps={FPS},setsar=1[v0]"]
    label, idx = "v0", 1
    share = sec / max(1, len(ls))
    for i in range(max(1, len(ls))):
        png = f"{D}/frames/f-{n}-{i}.png"
        if not os.path.exists(png):
            errs.append(f"컷{n}-{i}: frames/f-{n}-{i}.png 없음"); continue
        start, end = i * share, (i + 1) * share
        ins += ["-i", png]
        fg.append(f"[{label}][{idx}:v]overlay=0:0:enable='between(t,{start:.2f},{min(end, sec):.2f})'[v{idx}]")
        label = f"v{idx}"; idx += 1

    seg = f"{WORK}/seg-{n}.mp4"
    cmd = ["ffmpeg", "-nostdin", "-y", "-t", str(sec)] + ins + [
        "-filter_complex", ";".join(fg), "-map", f"[{label}]", "-an",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-preset", "medium", "-crf", "20", seg]
    out.append(" ".join(shlex.quote(x) for x in cmd) +
               f" >/tmp/lt-ffmpeg.log 2>&1 || {{ echo '  ✗ 컷 {n} 실패'; tail -12 /tmp/lt-ffmpeg.log; exit 1; }}")
    out.append(f"echo '  ✓ 컷 {n} ({sec}초 · 대사 {len(ls)}줄"
               f"{f' · 클립 {cf}초부터' if cf else ''})'")

def still(png, sec, seg, label):
    """정지 프레임 하나를 sec 초짜리 세그먼트로 굽는다 (착지 카드 · CTA 공용)."""
    if not os.path.exists(png):
        errs.append(f"{png} 없음"); return
    cmd = ["ffmpeg", "-nostdin", "-y", "-loop", "1", "-framerate", str(FPS),
           "-t", str(sec), "-i", png, "-vf", f"scale={W}:{H},setsar=1", "-an",
           "-c:v", "libx264", "-pix_fmt", "yuv420p", "-preset", "medium", "-crf", "20",
           f"{WORK}/{seg}"]
    out.append(" ".join(shlex.quote(x) for x in cmd) +
               f" >/tmp/lt-ffmpeg.log 2>&1 || {{ echo '  ✗ {label} 실패'; tail -12 /tmp/lt-ffmpeg.log; exit 1; }}")
    out.append(f"echo '  ✓ {label} ({sec}초)'")


# 착지 카드 → CTA 순서다. 정지 화면 둘이 뒤에 붙으므로 **꼬리가 길어지는지** 봐야 한다:
# 합성 뒤 analyze-reel.sh 의 컷 밀도로 확인한다.
if LAND:
    still(f"{D}/frames/f-land.png", LAND, "seg-land.mp4", "착지 카드")
if cta.get("sec"):
    still(f"{D}/frames/f-cta.png", cta["sec"], "seg-cta.mp4", "CTA")

if errs:
    print("echo '❌ 합성 전 검사 실패:'")
    for e in errs:
        print(f"echo '   - {e}'")
    print("exit 1")
    raise SystemExit

# concat 목록
names = ([f"seg-{c['n']}.mp4" for c in cuts]
         + (["seg-land.mp4"] if LAND else [])
         + (["seg-cta.mp4"] if cta.get("sec") else []))
out.append(": > " + shlex.quote(f"{WORK}/list.txt"))
for nm in names:
    out.append(f"echo {shlex.quote('file ' + repr(nm))} >> {shlex.quote(f'{WORK}/list.txt')}")
# 🔴 세그먼트 실재 확인 — concat 은 파일이 빠져도 짧은 결과물을 내고 exit 0 으로 끝날 수 있다
for nm in names:
    out.append(f"[ -f {shlex.quote(f'{WORK}/{nm}')} ] || {{ echo '❌ 세그먼트 없음: {nm}'; exit 1; }}")
out.append(f"ffmpeg -nostdin -y -f concat -safe 0 -i {shlex.quote(f'{WORK}/list.txt')} -c copy "
           f"{shlex.quote(f'{WORK}/mute.mp4')} >/tmp/lt-ffmpeg.log 2>&1 "
           "|| { echo '❌ concat 실패'; tail -12 /tmp/lt-ffmpeg.log; exit 1; }")

# ── 오디오 믹스 ───────────────────────────────────────────
# 대사를 절대 시각에 배치하고 BGM 을 아래 깐다. 대사 구간에서 BGM 이 자동으로 눌린다
# (sidechaincompress = 더킹). 안 누르면 말이 음악에 묻힌다.
voices, t0 = [], 0.0
for c in cuts:
    t = t0
    for i, _ in enumerate(lines_of(c)):
        vp = f"{D}/voice/v-{c['n']}-{i}.mp3"
        if os.path.exists(vp):
            voices.append((vp, t)); t += dur(vp) + GAP
    t0 += c["sec"]
total = t0 + LAND + cta.get("sec", 0)
bgm = f"{D}/bgm.mp3" if os.path.exists(f"{D}/bgm.mp3") else None

if not voices and not bgm:
    out.append(f"mv {shlex.quote(f'{WORK}/mute.mp4')} {shlex.quote(f'{D}/reel.mp4')}")
    out.append("echo '  · 오디오 없음 — 무음으로 출력'")
else:
    ins = ["-i", f"{WORK}/mute.mp4"]
    idx = 1
    bgm_idx = None
    if bgm:
        ins += ["-i", bgm]; bgm_idx = idx; idx += 1
    parts, labels = [], []
    for k, (vp, start) in enumerate(voices):
        ins += ["-i", vp]
        ms = int(round(start * 1000))
        parts.append(f"[{idx+k}:a]adelay={ms}|{ms}[d{k}]")
        labels.append(f"[d{k}]")
    if labels:
        # ⚠️ ffmpeg 는 라벨을 한 번만 소비한다 → 더킹과 최종 믹스에 둘 다 쓰려면 asplit
        parts.append("".join(labels) + f"amix=inputs={len(labels)}:normalize=0,asplit=2[vo1][vo2]")
    if bgm and labels:
        parts.append(f"[{bgm_idx}:a]volume=0.5[bg]")
        parts.append("[bg][vo1]sidechaincompress=threshold=0.02:ratio=12:attack=5:release=350[bgd]")
        parts.append(f"[bgd][vo2]amix=inputs=2:normalize=0,afade=t=out:st={total-1.5:.2f}:d=1.5[a]")
    elif bgm:
        parts.append(f"[{bgm_idx}:a]volume=0.85,afade=t=out:st={total-1.5:.2f}:d=1.5[a]")
    else:
        parts.append("[vo1]anull[a];[vo2]anullsink")
    cmd = ["ffmpeg", "-nostdin", "-y"] + ins + [
        "-filter_complex", ";".join(parts), "-map", "0:v", "-map", "[a]",
        "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart",
        f"{D}/reel.mp4"]
    out.append(" ".join(shlex.quote(x) for x in cmd) +
               " >/tmp/lt-ffmpeg.log 2>&1 || { echo '❌ 오디오 믹스 실패'; tail -14 /tmp/lt-ffmpeg.log; exit 1; }")
    out.append(f"echo '  ✓ 오디오 믹스 (대사 {len(voices)}줄 + BGM 더킹)'")

print(f"echo '▶ 합성 · {W}×{H} · {FPS}fps · 총 {total:.0f}초'")
print("\n".join(out))
PY

bash "$WORK/build.sh"
rm -rf "$WORK"

LEN="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")"
DIM="$(ffprobe -v error -select_streams v -show_entries stream=width,height,r_frame_rate -of csv=p=0 "$DIR/reel.mp4")"
AUD="$(ffprobe -v error -select_streams a -show_entries stream=codec_name -of csv=p=0 "$DIR/reel.mp4")"
echo "✅ $DIR/reel.mp4"
echo "   ${LEN}초 · $DIM · 오디오=${AUD:-없음} · $(du -h "$DIR/reel.mp4" | cut -f1)"
