#!/usr/bin/env python3
"""무자막 릴스의 소리를 **실제로 만들어** 자리에 놓는다.

🔴 왜 생겼나 (2026-08-27 사용자 지시): *「네가 적합한 거 다 찾아서 음성도 파일로 해서 …
   캡컷에 업로드해서 내가 그 음성을 들어보고, 싫은 것만 내가 교체를 하는 거지.」*
   전에는 큐시트(SOUND.md)만 냈다 — 사람이 자리마다 소리를 «찾아» 넣어야 했다.
   이제 우리가 다 만들어 자리에 놓고, 사람은 **마음에 안 드는 것만 바꾼다.**

🔴 CapCut 은 공개 API 가 없다 (2026-08-27 확인). 라이브러리 음원을 코드로 가져올 길이
   없으므로 **우리가 만든다.** 경로 셋:
     · 음악      Lyria 3  (진짜 음악 모델 · $X/곡 · gen-bgm.py 의 함수를 그대로 쓴다)
     · 사람 소리  Gemini TTS (하품·옹알이 — 합성으로는 안 되는 것들)
     · 폴리      ffmpeg 합성 (gen-foley.py · 저작권 0 · ADR-0034 ③)

🔴 **스템에 지연을 구워 넣는다.** 파일마다 앞에 무음을 붙여 «0초에 놓으면 제자리»가 되게
   한다. CapCut 에서 트랙마다 끌어다 0:00 에 두기만 하면 되고, 자리를 손으로 안 맞춘다.
   (배터리 편이 같은 방식이었다 — make-capcut-draft.py 의 AUDIO 주석 참고)

입력:  <폴더>/cuts.json 의 meta.sound + cuts[].sfx[]
출력:  <폴더>/sfx/*.wav          — 원본 스템 (지연 없음 · 교체용)
       <폴더>/capcut/3-소리/*.wav — 지연 구워 넣은 것 (0초에 놓는다)
       <폴더>/sfx/mix.m4a        — 전부 섞은 것 (compose --with-foley 가 쓴다)

사용법:
  python3 scripts/gen-silent-audio.py output/drafts/<슬러그>
  python3 scripts/gen-silent-audio.py output/drafts/<슬러그> --no-music   # Lyria 안 부른다
"""
import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)


def run(args, **kw):
    r = subprocess.run(args, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        sys.exit("❌ 실패: %s\n%s" % (" ".join(map(str, args))[:160], r.stderr[-800:]))
    return r


def dur(path):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                        "-of", "csv=p=0", path], capture_output=True, text=True)
    try:
        return float(r.stdout.strip())
    except ValueError:
        return 0.0


# ── 음악 — Lyria 3 ──────────────────────────────────────────────────
def _lyria(folder, plan, total):
    """gen-bgm.py 의 Lyria 경로를 그대로 쓴다 — 캐시·모델 선택·요금이 거기 한 곳에 있다."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("genbgm", os.path.join(HERE, "gen-bgm.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)

    need = plan["out"] - plan["in"]
    model, price = m.lyria_model_for(max(need, 8.0))
    cache = os.path.join(folder, ".lyria")
    src, hit = m.lyria_fetch(plan["prompt"], cache, model)
    print("  ♪ Lyria %s · %s (%s)" % (model, os.path.basename(src),
                                      "캐시" if hit else "$%.2f" % price))
    out = os.path.join(folder, "bgm.mp3")
    ss = plan.get("src_ss", 0.0)
    have = dur(src)
    if ss + need > have - 0.2:
        ss = max(0.0, have - need - 0.2)
    fade_in = plan.get("fade_in", 0.4)
    fade_out = plan.get("fade_out", min(1.2, need * 0.15))
    run(["ffmpeg", "-y", "-v", "error", "-ss", "%.3f" % ss, "-i", src, "-t", "%.3f" % need,
         "-af", "afade=t=in:st=0:d=%.2f,afade=t=out:st=%.2f:d=%.2f" % (
             fade_in, max(0.0, need - fade_out), fade_out),
         "-ar", "48000", "-ac", "2", out])
    return out


# ── 스템에 지연을 구워 넣는다 ────────────────────────────────────────
def bake(src, out, at, gain_db, total, trim=None, loop_to=None):
    """앞에 무음을 붙여 «0초에 놓으면 제자리»인 파일을 만든다."""
    af = []
    if trim:
        pass  # -ss/-t 로 이미 잘랐다
    af.append("volume=%.2fdB" % gain_db)
    if at > 0:
        af.append("adelay=%d|%d" % (int(at * 1000), int(at * 1000)))
    af.append("apad")                       # 뒤를 무음으로 채워 길이를 맞춘다
    args = ["ffmpeg", "-y", "-v", "error"]
    if trim:
        args += ["-ss", "%.3f" % trim[0]]
    args += ["-i", src]
    if trim:
        args += ["-t", "%.3f" % trim[1]]
    args += ["-af", ",".join(af), "-t", "%.3f" % total,
             "-ar", "48000", "-ac", "2", out]
    run(args)
    return out


# ── 🔴 마스터 — 전체 레벨을 한 번에 올린다 (2026-08-27) ─────────────────
# 왜: 스템은 이미 `gen-foley.py` 가 피크로 정규화해 뒀는데(-10~-24dB), 그 위에 큐 게인을
#     또 걸어서 **두 번 깎였다.** 첫 믹스가 평균 -32dB 였고 끝 2초는 -49.7dB 로 거의 안 들렸다.
#     터지지도 않고 무음도 아니라서 «작다»는 걸 재기 전엔 몰랐다.
# 🔴 loudnorm 의 동적 모드를 쓰지 않는다 — 조용한 꼬리를 끌어올려 «펌핑»이 생기고,
#    그러면 우리가 일부러 만든 정적(5~7초 의심 구간)이 뭉개진다.
#    **한 번 재서 고정 게인**을 건다. 편 안의 대비는 그대로 남는다.
TARGET_LUFS = -16.0


def measure_lufs(path):
    r = subprocess.run(
        ["ffmpeg", "-v", "info", "-i", path, "-af",
         "loudnorm=I=%s:TP=-1.5:LRA=11:print_format=json" % TARGET_LUFS, "-f", "null", "-"],
        capture_output=True, text=True)
    txt = r.stderr
    i = txt.rfind("{")
    if i < 0:
        return None
    try:
        return json.loads(txt[i:txt.rfind("}") + 1])
    except ValueError:
        return None


def master(mix, target):
    """측정 → 고정 게인. 트루피크가 -1.0dBTP 를 넘지 않게 리미터를 뒤에 둔다."""
    st = measure_lufs(mix)
    if not st:
        print("     ⚠️  라우드니스를 못 쟀습니다 — 마스터를 건너뜁니다")
        return None
    have = float(st["input_i"])
    if have < -70:                       # 사실상 무음
        return None
    gain = target - have
    tmp = mix + ".master.m4a"
    run(["ffmpeg", "-y", "-v", "error", "-i", mix,
         "-af", "volume=%.2fdB,alimiter=limit=0.89" % gain,
         "-c:a", "aac", "-b:a", "192k", tmp])
    os.replace(tmp, mix)
    after = measure_lufs(mix)
    print("     마스터 %.1f → %.1f LUFS (%+.1fdB)"
          % (have, float(after["input_i"]) if after else target, gain))
    return gain


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--no-music", action="store_true")
    a = ap.parse_args()
    folder = os.path.abspath(a.folder)
    cuts = json.load(open(os.path.join(folder, "cuts.json"), encoding="utf-8"))
    sound = (cuts["meta"].get("sound") or {})
    total = round(cuts["cuts"][-1]["end"], 3)
    sfxdir = os.path.join(folder, "sfx")
    capdir = os.path.join(folder, "capcut", "3-소리")
    # 🔴 매번 **비우고** 다시 만든다. 안 비우면 큐를 고쳤을 때 옛 번호 파일이 남아
    #    CapCut 드래프트가 트랙 37개(있어야 할 건 23개)로 열린다 — 2026-08-27 실측.
    #    «지난번 것»과 «이번 것»이 파일 이름으로 안 갈린다: 큐를 하나 끼우면 번호가 전부 밀린다.
    if os.path.isdir(capdir):
        import shutil
        shutil.rmtree(capdir)
    os.makedirs(capdir, exist_ok=True)

    print("▶ %s · %.2f초" % (cuts["slug"], total))

    tracks = []          # (표시이름, 구워진 파일)
    # ── 음악 ────────────────────────────────────────────────────
    music = sound.get("music")
    if music and not a.no_music:
        try:
            src = _lyria(folder, music, total)
            out = os.path.join(capdir, "0_배경음악_%.2f초.wav" % music["in"])
            bake(src, out, music["in"], music.get("gain", -14.0), total)
            tracks.append(("배경음악", out))
        except Exception as e:                       # 🔴 곡이 없다고 편이 멈추면 안 된다
            print("  ⚠️  음악 실패 — 나머지는 계속합니다: %s" % e)

    # ── 깔개 + 한 방 효과음 ─────────────────────────────────────
    n = 0
    for c in cuts["cuts"]:
        for cue in (c.get("sfx") or []):
            stem = cue.get("stem")
            if not stem:
                continue
            src = os.path.join(sfxdir, stem if stem.endswith((".wav", ".mp3")) else stem + ".wav")
            if not os.path.exists(src):
                print("  ⚠️  스템 없음, 건너뜁니다: %s" % os.path.basename(src))
                continue
            n += 1
            label = cue.get("label") or cue["what"].split("(")[0].strip()
            label = "".join(ch for ch in label if ch not in '/\\:*?"<>|«»').strip()[:18]
            out = os.path.join(capdir, "%d_%s_%.2f초.wav" % (n, label, cue["t"]))
            bake(src, out, cue["t"], cue.get("gain", -12.0), total, trim=cue.get("trim"))
            tracks.append((label, out))

    if not tracks:
        sys.exit("❌ 만든 트랙이 하나도 없습니다 — cuts.json 의 sfx[].stem 을 채우세요")

    # ── 전부 섞는다 ─────────────────────────────────────────────
    args = ["ffmpeg", "-y", "-v", "error"]
    for _, f in tracks:
        args += ["-i", f]
    fg = "".join("[%d:a]" % i for i in range(len(tracks)))
    fg += ("amix=inputs=%d:normalize=0:dropout_transition=0,"
           "alimiter=limit=0.95,aresample=48000[a]" % len(tracks))
    mix = os.path.join(sfxdir, "mix.m4a")
    args += ["-filter_complex", fg, "-map", "[a]", "-t", "%.3f" % total,
             "-c:a", "aac", "-b:a", "192k", mix]
    run(args)
    master(mix, sound.get("target_lufs", TARGET_LUFS))

    print("  ✓ 트랙 %d개 → %s" % (len(tracks), os.path.relpath(mix, ROOT)))
    for name, f in tracks:
        print("     %-14s %s" % (name, os.path.basename(f)))
    # 🔴 믹스가 진짜 소리가 나는지 **재서** 확인한다. 무음 파일도 인코딩은 성공한다.
    r = subprocess.run(["ffmpeg", "-v", "info", "-i", mix, "-af", "volumedetect",
                        "-f", "null", "-"], capture_output=True, text=True)
    for line in r.stderr.splitlines():
        if "max_volume" in line or "mean_volume" in line:
            print("     %s" % line.split("] ")[-1])
    if "max_volume: -91" in r.stderr or "max_volume: -inf" in r.stderr:
        sys.exit("❌ 믹스가 무음입니다")


if __name__ == "__main__":
    main()
