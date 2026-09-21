#!/usr/bin/env python3
"""클립을 **살아 있는 창**으로 자른다 — 굽기 전이 아니라 굽고 «고르는» 자리 (2026-09-08 · 크레딧 0).

## 왜 (사용자 지시 2026-09-08 「클립 반복 생성 없도록 컷 만들게 시스템을 구성해야 해」)

대사를 먼저 확정하므로 컷마다 필요한 초를 **정확히 안다** — 1.3~2.5초다. 그런데 Kling 의
최소 주문 단위는 3초라(`plan-clips.CLIP_MIN`) 우리는 늘 «1.3초짜리 사건»을 3초로 시킨다.
남는 1.7초를 모델은 제 마음대로 채우고, 그 방식이 셋이다:
  ① 동작을 끝내고 **멈춘다**      ② 시작 자세로 **되돌아간다**      ③ 동작을 **두 번 한다**
셋 다 화면에서는 «같은 영상이 반복된다»로 읽힌다. 실측(2026-09-08): 두 편의 컷7 이 각각
꼬리 1.1초 정지 · 한가운데 0.4초 정지였고, 사람이 손으로 잘라서 살렸다.

🔴 **이 낭비는 못 없앤다(3초가 하한이다). 없앨 수 있는 것은 «어느 1.8초를 쓰나»이다.**
합성기는 늘 **꼬리**를 쓰는데(`meta.lineClip: "tail"`) 하필 꼬리가 ①②③ 이 사는 자리다.
`check-clip-motion.best_offset()` 은 **제일 살아 있는 창을 이미 계산한다** — 그런데
합성기가 창을 못 밀어서(그 파일 주석: 「창은 언제나 클립의 꼬리이므로 0원으로 옮길 자리가
없다」) 그 답을 아무도 안 썼다. 아는데 못 쓰는 자리를 잇는 것이 이 스크립트다:
**원본(raw)에서 그 창을 잘라 `cutN.mp4` 로 만든다. 그러면 «꼬리 = 살아 있는 창»이 된다.**

## 무엇을 안 하나
- **다시 굽지 않는다.** 크레딧 0. 잘라도 안 되는 컷(살아 있는 구간이 컷 자리보다 짧다)은
  **손대지 않고 이름만 알린다** — 그건 유료 결정이라 사람 몫이다(`check-clip-motion` 과 같은 선).
- 원본을 안 지운다. 언제나 `cutN.raw.mp4` 에서 다시 만든다 — 몇 번 돌려도 같은 결과다.
- 정지 컷(`still`)·연구 컷(`rcard`)은 건너뛴다. 거기엔 고를 창이 없다.

사용법: python3 scripts/trim-clips.py <편폴더> [--dry-run]
"""
import argparse
import json
import os
import pathlib
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _needs_img  # noqa: F401,E402  — PIL/numpy 가진 파이썬으로 자신을 다시 실행한다

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAD = 0.15          # 창 뒤에 조금 더 남긴다 — 합성이 격자에 올릴 때 모자라지 않게


def _load_motion():
    """`check-clip-motion.py` 를 **그대로 빌려 쓴다.**

    🔴 곡선·문턱을 여기에 다시 적지 않는다. 두 벌이 되면 언젠가 갈리고, 갈리면
       «게이트는 통과인데 자른 창은 다른 자리»가 된다 (CLAUDE.md §9 ③).
    """
    import importlib.util
    p = ROOT / "scripts" / "check-clip-motion.py"
    spec = importlib.util.spec_from_file_location("_ccm", str(p))
    m = importlib.util.module_from_spec(spec)
    # 🔴 argv 를 갈아끼우지 않는다 — 저 모듈은 import 시점에 «PIL 없으면 자신을 다시 실행»
    #    하는데(`_reexec_if_needed`), 그때 `sys.argv` 를 그대로 넘긴다. 스텁을 넣으면
    #    엉뚱한 파일을 실행하려 든다(2026-09-08 실측). 위 `_needs_img` 가 이미 PIL 을
    #    보장하므로 그 가드는 바로 반환한다.
    spec.loader.exec_module(m)
    return m


def dur(p):
    o = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                        "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout
    return float(o.strip() or 0)


def _needs_copy(raw, out):
    """원본을 그대로 놓아야 하나. **없을 때만이 아니라 낡았을 때도** 놓는다.

    🔴 2026-09-17 실측: 옛 판은 `not out.exists()` 뿐이었다. 컷 하나를 다시 굽고
       `trim-clips` 를 돌렸는데 `cutN.mp4` 가 **옛 테이크 그대로** 남았다 — 스크립트는
       「그대로 놓았다 ✓」라고 초록으로 보고했고, 합성은 옛 화면으로 갔다. 필름스트립이
       바이트까지 같아서 겨우 찾았다. 실패하지 않고 조용히 틀리는 자리다(CLAUDE.md §9).
    """
    if not out.exists():
        return True
    try:
        return out.stat().st_mtime < raw.stat().st_mtime
    except OSError:
        return True


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder")
    ap.add_argument("--dry-run", action="store_true", help="자르지 않고 무엇을 할지만 찍는다")
    a = ap.parse_args()

    d = pathlib.Path(a.folder)
    sb = json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
    ccm = _load_motion()

    cut_n, kept, trimmed, stuck = 0, 0, 0, []
    for c in sb.get("cuts", []):
        n = c.get("n")
        if c.get("rcard") or c.get("still"):
            continue
        raw = d / "clips" / f"cut{n}.raw.mp4"
        out = d / "clips" / f"cut{n}.mp4"
        # 🔴 **립싱크 컷은 건드리지 않는다** (2026-09-21 신설 · ADR 없음 · 사장님 지시로 생긴 길).
        #    대사 컷은 `--sound on` 으로 구워 **입이 그 소리에 맞아 있다**. 여기서 «살아 있는
        #    창»을 찾아 다시 자르면 그 맞춤이 통째로 깨진다 — 입은 여전히 움직이는데 어느
        #    음절을 말하는지가 어긋난다. 그 컷의 주인은 `lipsync-align.py` 다.
        #    영수증(`.lipsync-N.json`)이 있으면 그쪽이 이미 `cutN.mp4` 를 썼다는 뜻이다.
        if (d / "clips" / f".lipsync-{n}.json").exists():
            print(f"  ⏭  컷{n} — 립싱크 컷이라 건너뜁니다 (주인은 lipsync-align.py)")
            continue
        if not raw.exists():
            continue
        sec = float(c.get("sec") or 0)
        if sec <= 0:
            continue
        cut_n += 1
        clip_len = dur(raw)
        curve = ccm.motion_curve(str(raw))
        off, run, hrun = ccm.best_offset(curve, sec, clip_len)
        tail_run, _ = ccm.worst_run(curve, max(0.0, clip_len - sec), sec)

        if run >= ccm.MAX_RUN:
            stuck.append((n, off, run, sec))
            if not a.dry_run and _needs_copy(raw, out):
                subprocess.run(["cp", str(raw), str(out)], check=True)
            print(f"  🔺 컷{n:<2} 어느 창도 안 된다 — 제일 나은 자리 {off:.2f}초도 {run:.1f}초 멈춘다. "
                  f"**안 자른다** (다시 굽는 건 유료라 사람이 정한다)")
            continue
        # 🔴 **멀쩡한 것을 건드리지 않는다.** 꼬리가 이미 기준(MAX_RUN) 안이면 그대로 둔다 —
        #    「더 나은 창」을 좇아 매번 자르면 승인받은 화면이 조용히 바뀌고, 얻는 것도 없다.
        #    자르는 조건은 «꼬리가 실제로 나쁘고(≥MAX_RUN 의 절반) 다른 창이 뚜렷이 낫다» 뿐이다.
        if tail_run < ccm.MAX_RUN / 2 or tail_run <= run + 0.05:
            kept += 1
            # 🔴 **손댈 게 없어도 `cutN.mp4` 는 있어야 한다.** 합성기는 raw 를 안 읽는다
            #    (`compose-reel-v2.sh` 머리글). 예전엔 사람이 `cp cut*.raw.mp4 cut*.mp4` 를
            #    손으로 돌렸고, 그걸 빠뜨리면 **검은 화면**으로 합성됐다(memory: 검은 화면은
            #    컨테이너 타이밍을 본다). 이 스크립트가 그 자리를 대신하므로 여기서 복사한다.
            if not a.dry_run and _needs_copy(raw, out):
                subprocess.run(["cp", str(raw), str(out)], check=True)
                print(f"  ✓ 컷{n:<2} 꼬리가 이미 살아 있다 (정지 {tail_run:.1f}초) — 원본 그대로 놓았다")
            else:
                print(f"  ✓ 컷{n:<2} 꼬리가 이미 살아 있다 (정지 {tail_run:.1f}초 < 기준 {ccm.MAX_RUN}초) — 그대로 둔다")
            continue

        end = min(clip_len, off + sec + PAD)
        if a.dry_run:
            print(f"  ▸ 컷{n:<2} {off:.2f}~{end:.2f}초를 쓴다 (꼬리 정지 {tail_run:.1f}초 → {run:.1f}초)")
            trimmed += 1
            continue
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", f"{off:.3f}", "-i", str(raw),
                        "-t", f"{end - off:.3f}", "-c:v", "libx264", "-crf", "18", "-an",
                        "-movflags", "+faststart", str(out)],
                       check=True, stdin=subprocess.DEVNULL)
        trimmed += 1
        print(f"  ✂ 컷{n:<2} {off:.2f}~{end:.2f}초로 잘랐다 — 꼬리 정지 {tail_run:.1f}초 → {run:.1f}초 "
              f"(원본 {clip_len:.2f}초 보존)")

    print(f"✅ 잰 컷 {cut_n}개 · 자름 {trimmed} · 그대로 {kept} · 손 못 댐 {len(stuck)}  (크레딧 0)")
    if stuck:
        print("   👤 손 못 댄 컷은 **다시 굽거나**(유료) `cuts[].freezeOk` 에 이유를 적어 수용한다 — "
              + ", ".join(f"컷{n}" for n, *_ in stuck))


if __name__ == "__main__":
    main()
