#!/usr/bin/env python3
"""「때릴 때」 합성 — 속마음극장 형식 (커버 → 본편 → 닫는 커튼 → CTA).

🔴 이 편은 표준 파이프라인 밖이다(README). compose-reel-v2.sh 는 자막 1종이 컷마다
   바뀌는 편을 전제로 서 있고, 여기는 컷 길이를 대사가 정한다. 그래서 같은 모양을
   여기서 직접 조립한다 — 에셋은 표준과 **같은 것**을 쓴다(brand/assets/curtain, cta).

규약 (2026-09-19 사장님 지시):
  · 앞에 썸네일(커버) → 바로 영상 → 닫는 커튼 → CTA
  · 목소리는 **중간 공백 없이 쭉** 이어진다 — 컷 길이 = 그 컷의 말 길이 합
  · 대사 없는 영상 구간을 두지 않는다
  · 컷4 클립은 **역재생**한다 (손을 안 잡고 시작해 잡으며 끝난다)
  · 클립을 새로 굽지 않는다
"""
import json, pathlib, subprocess, sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
CURT = ROOT / "brand" / "assets" / "curtain"
W, H, FPS = 1080, 1920, 30


def run(args):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode:
        print(" ".join(str(a) for a in args[:14]), "...", file=sys.stderr)
        print(r.stderr[-1500:], file=sys.stderr)
        sys.exit(1)


def dur(p):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout
    return float(out.strip())


def main():
    sb = json.load(open(HERE / "storyboard.json", encoding="utf-8"))
    tl = json.load(open(HERE / "subs" / "timeline.json", encoding="utf-8"))
    body, cuts = tl["total"], sb["cuts"]
    cover_sec = float(sb["meta"].get("coverSec", 0.4))
    curt_sec = float(sb["meta"].get("curtainCloseSec", 0.6))
    cta_sec = float(sb["cta"]["sec"])
    (HERE / "clips").mkdir(exist_ok=True)
    # 🔴 **중간 산출물을 먼저 지운다.** 위 _subbed 사고처럼 한 단계가 안 돌면 옛 조각이
    #    그대로 이어 붙는다 — 있으면 쓰는 구조 자체를 없앤다(파일 존재를 스위치로 쓰지 않는다).
    for _stale in ("_joined", "_subbed", "_cover", "_curtain", "_cta", "_video"):
        (HERE / "clips" / f"{_stale}.mp4").unlink(missing_ok=True)

    # ── ① 컷마다 쓸 구간을 잘라 규격화 ──────────────────────────────
    #    Veo 는 정수 초만 준다. 컷 자리가 더 길면 모자란 만큼 느리게 늘린다
    #    (카메라 밀기만 있는 컷이라 5% 안쪽 감속은 눈에 안 띈다).
    for c in cuts:
        n, sec = c["n"], float(c["sec"])
        raw = HERE / "clips" / f"cut{n}.raw.mp4"
        assert raw.exists(), f"❌ {raw} 없음"
        rate = min(1.0, dur(raw) / sec)
        assert rate > 0.80, f"❌ 컷{n}: {dur(raw):.2f}s 로 {sec}s 를 못 채운다"
        vf = []
        if c.get("reverse"):
            vf.append("reverse")
        if rate < 1.0:
            vf.append(f"setpts=PTS/{rate:.6f}")
        vf.append(f"scale={W}:{H}:force_original_aspect_ratio=increase,crop={W}:{H},fps={FPS}")
        run(["ffmpeg", "-y", "-v", "error", "-i", str(raw), "-t", str(sec),
             "-vf", ",".join(vf), "-an", "-c:v", "libx264", "-crf", "16",
             "-pix_fmt", "yuv420p", str(HERE / "clips" / f"cut{n}.cut.mp4")])
        got = dur(HERE / "clips" / f"cut{n}.cut.mp4")
        flag = "✓" if abs(got - sec) < 0.06 else "❌"
        print(f"  컷{n} {got:.3f}s (목표 {sec}){' 역재생' if c.get('reverse') else ''} {flag}")
        assert flag == "✓"

    with open(HERE / "clips" / "concat.txt", "w") as f:
        for c in cuts:
            f.write(f"file 'cut{c['n']}.cut.mp4'\n")
    run(["ffmpeg", "-y", "-v", "error", "-f", "concat", "-safe", "0",
         "-i", str(HERE / "clips" / "concat.txt"), "-c", "copy",
         str(HERE / "clips" / "_joined.mp4")])

    # ── ② 자막 — 투명 PNG 를 timeline 의 자리에만 켠다 ────────────────
    # 🔴 오버레이는 **진짜 렌더러가 구운 것**을 쓴다 (2026-09-19 · 사장님 「시스템 설계를
    #    안 따른다」). frames/f-{컷}-{줄}.png 한 장에 좌상단 표지(.bug — 「속마음 극장」 +
    #    편 제목)와 하단 연기 자막이 같이 들어 있다. 손으로 그리면 색·크기·로고가 어긋난다.
    #    이 편은 줄 사이 빈 구간이 0이라 표지가 본편 내내 끊기지 않는다.
    ins, fc, prev = [], [], "[0:v]"
    for n, l in enumerate(tl["lines"], start=1):
        f = HERE / "frames" / f"f-{l['cut']}-{l['i']}.png"
        assert f.exists(), f"❌ {f} 없음 — render-reel-frames.sh 를 먼저 돌려라"
        ins += ["-i", str(f)]
        fc.append(f"{prev}[{n}:v]overlay=0:0:enable='between(t,{l['start']},{l['end']})'[v{n}]")
        prev = f"[v{n}]"

    # 🔴 **이 run() 이 빠져 있었다** (2026-09-19 · 사장님 「첫번째 이미지랑 두번째 이미지
    #    썸네일 크기 다르잖아」). 위에서 ins·fc 만 쌓고 **굽지를 않아서** clips/_subbed.mp4
    #    가 옛 실행 그대로 남았고, ③ 이 그걸 그대로 이어 붙였다. 커버는 새 프레임이고
    #    본편은 옛 프레임이라 좌상단 표지가 한 화면 안에서 두 벌로 나갔다
    #    (옛 표지: 「왜 자꾸 때리냐고요?」 · 작다). **합성은 ✅ 로 끝났고 길이도 맞았다** —
    #    CLAUDE.md §9 「안 터지고 조용히 틀리는 자리」 그 자체다.
    run(["ffmpeg", "-y", "-v", "error", "-i", str(HERE / "clips" / "_joined.mp4")] + ins +
        ["-filter_complex", ";".join(fc), "-map", prev, "-an",
         "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(FPS),
         str(HERE / "clips" / "_subbed.mp4")])

    # ── ③ 커버 · 닫는 커튼 · CTA ────────────────────────────────────
    #    커튼은 본편 마지막 프레임 위로 양쪽에서 **밀려 들어온다**. 반쪽 폭이 548px 라
    #    1080 을 덮으려면 각자 화면 밖(-548)에서 0 까지 오면 된다.
    run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-i", str(HERE / "frames" / "f-cover.png"),
         "-t", str(cover_sec), "-vf", f"scale={W}:{H},fps={FPS}",
         "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p",
         str(HERE / "clips" / "_cover.mp4")])

    # 🔴 커튼은 **마지막 프레임을 얼린 위**에서 닫는다 (2026-09-19 사장님 「영상은 그대로,
    #    반복 재생 없이 원클릭으로」). 앞선 판은 본편 끝 0.6초를 **다시 틀어서** 엄마가
    #    손을 뗐다가 다시 잡는 것처럼 보였다.
    run(["ffmpeg", "-y", "-v", "error",
         "-sseof", "-0.05", "-i", str(HERE / "clips" / "_subbed.mp4"),
         "-loop", "1", "-i", str(CURT / "halfL.png"),
         "-loop", "1", "-i", str(CURT / "halfR.png"),
         "-loop", "1", "-i", str(CURT / "valance.png"),
         "-filter_complex",
         f"[0:v]select='eq(n\\,0)',loop=loop=-1:size=1:start=0,trim=0:{curt_sec},setpts=N/{FPS}/TB[b];"
         f"[b][1:v]overlay=x='-548+548*min(1,t/{curt_sec})':y=0[l];"
         f"[l][2:v]overlay=x='{W}-548*min(1,t/{curt_sec})':y=0[r];"
         f"[r][3:v]overlay=0:0[vout]",
         "-map", "[vout]", "-t", str(curt_sec), "-an",
         "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(FPS),
         str(HERE / "clips" / "_curtain.mp4")])

    run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-i", str(HERE / "frames" / "f-cta.png"),
         "-t", str(cta_sec), "-vf", f"scale={W}:{H},fps={FPS}",
         "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p",
         str(HERE / "clips" / "_cta.mp4")])

    with open(HERE / "clips" / "all.txt", "w") as f:
        for part in ("_cover", "_subbed", "_curtain", "_cta"):
            f.write(f"file '{part}.mp4'\n")
    run(["ffmpeg", "-y", "-v", "error", "-f", "concat", "-safe", "0",
         "-i", str(HERE / "clips" / "all.txt"), "-c", "copy",
         str(HERE / "clips" / "_video.mp4")])

    # ── ④ 목소리 — 조각을 **이어 붙인다** (공백 0) + 커튼 소리 ────────
    #    옛 판은 adelay+amix 로 흩뿌렸는데 컷 길이가 말 길이와 달라 빈 구간이 생겼다.
    #    이제 컷 길이 = 말 길이 합이라 순서대로 붙이면 맞고, concat 은 amix 와 달리
    #    이음매를 합산하지 않아 잡음이 안 낀다.
    vins, vfc = [], []
    for n, l in enumerate(tl["lines"]):
        vins += ["-i", str(HERE / l["voice"])]
        vfc.append(f"[{n}:a]")
    total = cover_sec + body + curt_sec + cta_sec
    run(["ffmpeg", "-y", "-v", "error"] + vins +
        ["-filter_complex", "".join(vfc) + f"concat=n={len(tl['lines'])}:v=0:a=1[b]",
         "-map", "[b]", "-c:a", "pcm_s16le", str(HERE / "clips" / "_voice.wav")])

    cms = int(cover_sec * 1000)
    kms = int((cover_sec + body) * 1000)
    run(["ffmpeg", "-y", "-v", "error",
         "-i", str(HERE / "clips" / "_voice.wav"), "-i", str(CURT / "close.wav"),
         "-filter_complex",
         f"[0:a]adelay={cms}|{cms}[v];[1:a]adelay={kms}|{kms},volume=0.55[c];"
         f"[v][c]amix=inputs=2:normalize=0:dropout_transition=0,"
         f"alimiter=limit=0.95,aresample=48000,apad[aout]",
         "-map", "[aout]", "-t", f"{total:.3f}", "-c:a", "aac", "-b:a", "192k",
         str(HERE / "clips" / "_mix.m4a")])

    run(["ffmpeg", "-y", "-v", "error", "-i", str(HERE / "clips" / "_video.mp4"),
         "-i", str(HERE / "clips" / "_mix.m4a"), "-map", "0:v", "-map", "1:a",
         "-c:v", "copy", "-c:a", "copy", "-shortest", "-movflags", "+faststart",
         str(HERE / "reel.mp4")])

    print(f"✅ reel.mp4 — 커버 {cover_sec} + 본편 {body} + 커튼 {curt_sec} + CTA {cta_sec}"
          f" = {total:.2f}초 (실측 {dur(HERE / 'reel.mp4'):.3f})")


if __name__ == "__main__":
    main()
