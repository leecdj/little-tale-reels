#!/usr/bin/env python3
"""컷이 «정지한 구간»에 앉아 있지 않은가 — 클립 창을 재서 본다.

🔴 왜 있나 (2026-08-27 실측 · 사용자 「스프레이 왜 계속 멈추는거야 다른거는 잘 움직이는데」를
   **두 번** 받았다). Kling 은 5초 안에 움직임을 자기 마음대로 배치하므로 클립마다 죽은
   구간이 생긴다. 위험한물건 편 실측(프레임 간 차이 · 0.5초 구간):

       (⚠️ 아래 `v-N` 은 **옛 이름**이다 — 지금 굽는 이름은 `cut{n}.mp4` 다. 이 표를 잰
        2026-08-27 당시엔 사람이 손으로 복사해 둔 `v-*.mp4` 가 있었다 · ADR-0135)
       v-2 스프레이  1.5s 0.18 · 2.0s 0.18   ← 1.0초가 죽었다
       v-4 접착제    4.5s 0.13               ← 1.5초
       v-6 캡슐      5.0s 0.20               ← 0.5초
       v-8 음료      최저 0.47               ← 0초

   그런데 `cuts[].clipFrom` 은 **사람이 고르는 숫자**였다. 첫 판은 0 이라 죽은 1.0초를
   컷 한가운데 놓았고, 고친 판은 0.5초를 컷 «맨 앞»에 놓았다 — 내가 「자막 뜨는 자리라
   괜찮다」고 판단했고 **사용자는 또 멈춤으로 봤다.** 사람의 판단이 두 번 틀린 자리다.

   🔴 그리고 이 사고는 어느 게이트도 안 잡는다. `gate-clips.sh` 는 **클립을 굽기 전**에
   도니 클립을 볼 수가 없고, 그 뒤로는 길이·자막·픽셀만 본다. 「화면이 멈췄다」는
   규격 위반이 아니라서다.

👉 컷마다 **실제로 쓰는 창**(`clipFrom` ~ `clipFrom+sec`)을 재고, 죽은 구간이 문턱을
   넘으면 반려한다. 그리고 **대안 clipFrom 을 계산해서 알려준다** — 고칠 수 있으면
   숫자 하나이고, 어느 창으로도 안 되면 «클립을 다시 구워라»가 답이다(그건 유료라
   사람이 결정한다).

사용법:
    python3 scripts/check-clip-motion.py output/drafts/{슬러그}
    python3 scripts/check-clip-motion.py output/drafts/{슬러그} --cut 2   # 한 컷만
"""
import argparse
import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _clip_path import clip_names, clip_path      # noqa: E402  — 이름은 한 곳에서만 고른다

FPS = 10          # 재는 눈금
DEAD = 1.2        # 얼굴칸 기준 (실측: 말할 때 3~19 · 멈췄을 때 0.19~0.74).
#                 🔴 옛 값 0.30 은 «화면 전체» 자의 값이다 — 자를 바꾸면 문턱도 바꾼다.
#                 smooth-clip.py 와 같은 값을 쓴다(두 도구가 갈리면 서로 고치려 든다).
MAX_RUN = 0.40    # 정지가 이보다 길게 이어지면 반려. 사용자가 0.5초를 잡아냈다
# 🔴 **컷 «머리»의 정지는 더 나쁘다** (2026-08-27 · 사용자 「저 스프레인 데요 할때 또
#    안움직인다」). 나는 죽은 0.5초를 컷 맨 앞으로 옮기고 「자막이 뜨는 자리라 멈춤으로
#    안 읽힌다」고 판단했는데 **사용자는 바로 그 자리를 지적했다.** 컷이 시작하는 순간
#    화면이 정지해 있으면 시선이 «움직이지 않는 그림»에 먼저 닿는다. 가운데 정지는
#    이미 보던 것이 잠깐 서는 것이라 덜 걸린다.
HEAD = 0.60       # 컷 앞 이만큼을 «머리»로 본다
K2_LIVE = 1.0     # 첫 컷이 «정지 이미지»가 아니라고 볼 최소 평균 움직임 (아래 K2 정정 주석)
HEAD_RUN = 0.20   # 머리 안에서는 이 정도만 허용한다 (MAX_RUN 의 절반)
SLIDE = 0.05      # 대안 창을 미는 간격


def _reexec_if_needed():
    try:
        import numpy  # noqa: F401
        from PIL import Image  # noqa: F401
        return
    except ImportError:
        pass
    if os.environ.get("_LT_REEXEC") == "1":
        sys.exit("❌ numpy/PIL 을 가진 파이썬을 못 찾았습니다")
    cands = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                           "/opt/*conda*/bin/python3")
             for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
            ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
    for py in cands:
        if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
            continue
        if subprocess.run([py, "-c", "import numpy, PIL"], capture_output=True).returncode:
            continue
        sys.exit(subprocess.run([py] + sys.argv,
                                env=dict(os.environ, _LT_REEXEC="1")).returncode)
    sys.exit("❌ numpy/PIL 을 가진 파이썬을 못 찾았습니다")


_reexec_if_needed()
import numpy as np                                     # noqa: E402
from PIL import Image                                  # noqa: E402


# 🔴 **화면 전체가 아니라 «얼굴칸»으로 잰다** (2026-08-27 · 사용자 두 번째 지적 뒤 정정).
#    첫 판은 프레임 전체의 차이를 썼는데, 그러면 «팔이 멈춘 것»과 «입이 멈춘 것»이 안
#    갈리고 배경이 넓어서 얼굴 신호가 희석된다. 실측(v-2 스프레이):
#        전체로 재면   멈춘 구간 1.0초
#        얼굴칸으로 재면 멈춘 구간 **1.6초** (0.19~0.74 vs 말할 때 3~19)
#    시청자가 보는 건 얼굴이다. `smooth-clip.py` 와 **같은 함수**를 쓴다 — 두 도구가
#    다른 자를 쓰면 한쪽이 «통과»라고 한 것을 다른 쪽이 고치려 든다(실제로 그랬다).
def _face_curve(clip):
    import importlib.util
    _p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "smooth-clip.py")
    _s = importlib.util.spec_from_file_location("_smoothclip", _p)
    _m = importlib.util.module_from_spec(_s)
    _s.loader.exec_module(_m)
    return _m.face_curve(clip)[0]


def motion_curve(clip):
    """컷이 쓰는 «얼굴칸»의 프레임 간 차이 곡선 — [(초, 값)]."""
    return _face_curve(clip)


def _motion_curve_whole(clip):
    """(옛 방식 · 참고용) 클립 전체의 «프레임 간 차이» 곡선."""
    tmp = tempfile.mkdtemp(prefix="lt-motion-")
    try:
        subprocess.run(["ffmpeg", "-v", "error", "-i", clip, "-vf",
                        f"fps={FPS},scale=160:-1", os.path.join(tmp, "%04d.png")],
                       check=True, capture_output=True)
        fs = sorted(glob.glob(os.path.join(tmp, "*.png")))
        prev, out = None, []
        for i, f in enumerate(fs):
            a = np.asarray(Image.open(f).convert("L")).astype(float)
            if prev is not None:
                out.append((i / FPS, float(np.abs(a - prev).mean())))
            prev = a
        return out
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def worst_run(curve, start, length):
    """창 안에서 가장 긴 «정지» 구간의 길이(초)와 그 시작점."""
    pts = [(t, v) for t, v in curve if start - 1e-6 <= t < start + length]
    run, best, run_at, best_at = 0, 0, None, None
    for t, v in pts:
        if v < DEAD:
            if run_at is None:
                run_at = t
            run += 1
            if run > best:
                best, best_at = run, run_at
        else:
            run, run_at = 0, None
    return best / FPS, best_at


def mean_of(curve, start, length):
    pts = [v for t, v in curve if start - 1e-6 <= t < start + length]
    return sum(pts) / len(pts) if pts else 0.0


def best_offset(curve, length, clip_len):
    """죽은 구간이 가장 짧은 창. 머리 정지에 벌점을 크게 주고, 같으면 평균이 큰 쪽."""
    best = None
    off = 0.0
    while off + length <= clip_len + 1e-6:
        run, _ = worst_run(curve, off, length)
        hrun, _ = worst_run(curve, off, min(HEAD, length))
        # 머리 정지는 2배로 센다 — 위 HEAD 주석의 실측 근거
        key = (-(run + hrun), mean_of(curve, off, length))
        if best is None or key > best[0]:
            best = (key, off, run, hrun)
        off += SLIDE
    # 🔴 클립이 컷보다 짧으면 **밀 자리가 없어** 후보가 하나도 안 쌓인다 (2026-09-03).
    #    예전엔 `bad` 가 잘 안 서서 여기까지 안 왔는데, 창을 꼬리로 고치자(ADR-0253)
    #    바로 터졌다 — 부르는 쪽이 셋으로 풀어 받으므로 `None` 을 돌려주면 안 된다.
    if best is None:
        return 0.0, 99.0, 99.0
    return best[1], best[2], best[3]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    # 🔴 **마스터에서 도려낸 컷은 안 본다** (`excise: true` · 2026-08-27).
    #    그 구간은 완성본에 한 프레임도 안 들어가므로 «정지»가 시청자에게 도달하지 않는다.
    #    안 걸러내면 게이트가 **나가지도 않는 화면**을 근거로 재굽기를 권한다 —
    #    실제로 컷1 을 그렇게 두 번 보고했다(도려낸 건 같은 세션에서 내가 한 것이다).
    # 🔴 **정지가 형식인 컷도 안 본다** (`cuts[].still: true` · 2026-09-01 · K77).
    #    `meta.clipMotion: "still"` 은 **편 전체**에만 걸린다. 그런데 한 편 안에서
    #    Kling 컷과 정지 컷을 **섞는** 편성이 생겼다 — 이탈 전 구간만 클립을 사고
    #    (평균시청 5초 · `data/trends/2026-09-01-motion-measured.md`) 뒤쪽은 정지로 둔다.
    #    그 편에는 `clipMotion` 을 못 켠다(앞 컷들은 진짜 클립이다). 그래서 이 검사가
    #    **일부러 정지로 만든 컷을 보고 「클립을 다시 구우세요(7.5크레딧)」라고 권했다** —
    #    실측: 깜깜한방 컷3·7 에 15크레딧을 태우라고 했다. 설계대로 만든 것을 «고장»으로
    #    본 것이고, 시키는 대로 했으면 정지 편성의 절감분이 통째로 날아간다.
    #    🔴 «안 본다»가 아니라 **«정지가 맞다고 확인한다»** 로 적는다 — 아래에서 따로 센다.
    # ── K2. 첫 컷은 정지가 아니다 ── (2026-09-05 · ADR-0307)
    #
    # 🔴 사용자 지시: 「첫 클립 제일 앞에 거는 정지 이미지 말고 클립으로 가자」
    #    (2026-09-05 · 2026-09-02-옆에서지켜볼때 를 보고).
    #
    # 🔴 왜 첫 컷만 다른가. 이 파일은 이미 「컷 **머리**의 정지는 더 나쁘다」(HEAD_RUN)를
    #    알고 있다 — 시선이 «움직이지 않는 그림»에 먼저 닿기 때문이다. **편의 머리**는
    #    그 논리의 극단이다: 릴스는 첫 1초에 이탈이 결정되는데, 거기서 화면이 멈춰 있으면
    #    시청자는 그것을 «영상»이 아니라 «사진»으로 본다.
    #
    # 🔴 무엇을 봤나. `cuts[].still`(K77)과 `cuts[].freezeOk`(K83)는 둘 다 옳은 출구인데,
    #    **첫 컷에까지 열려 있었다.** 실측(2026-09-05 · 재고 7편):
    #        내가하려고했는데 · 미워 · 옆에서지켜볼때   첫 컷 `still: true`
    #        내거만지지마 · 자라고하면                  첫 컷 `freezeOk`
    #    일곱 편 중 **다섯 편**이 정지 화면으로 시작하고 있었고, 게이트는 전부 초록이었다.
    #    출구가 잘못된 게 아니라 **출구에 문턱이 없었다.**
    #
    # 🔴 편 전체가 정지 편성인 경우(`meta.clipMotion: "still"`)는 뺀다 — 그 편엔 클립이
    #    아예 없어서 「첫 컷을 클립으로」가 성립하지 않는다. 대신 **소리 내어 알린다**
    #    (조용한 면제는 다음 사람이 규칙을 못 믿게 만든다).
    _ship = [c for c in (d.get("cuts") or [])
             if c.get("kind") == "scene" and not c.get("rcard") and not c.get("excise")]
    _first = _ship[0] if _ship else None
    _all_still = str((d.get("meta") or {}).get("clipMotion") or "") == "still"
    _k2 = None
    if _first is not None and not _all_still:
        _why = ("`cuts[].still`" if _first.get("still")
                else "`cuts[].freezeOk`" if _first.get("freezeOk") else None)
        if _why:
            _k2 = (f"K2 컷{_first.get('n')} 은 **편의 첫 컷**인데 {_why} 로 정지를 열어 뒀다 — "
                   f"첫 컷은 정지로 시작하지 않는다(2026-09-05 사용자 「첫 클립 제일 앞에 "
                   f"거는 정지 이미지 말고 클립으로 가자」 · ADR-0307). 이탈이 첫 1초에 "
                   f"결정되는 자리라 여기서 멈추면 시청자는 영상을 «사진»으로 본다. "
                   f"클립을 다시 구우세요(7.5크레딧 $X) — 유료이므로 사람이 결정합니다. "
                   f"정지 편성 편이면 `meta.clipMotion: \"still\"` 로 편 전체를 선언하세요")
    elif _all_still:
        print("  ⏭  `meta.clipMotion: \"still\"` — 편 전체가 정지 편성이라 K2(첫 컷)를 안 건다")

    _still = [c for c in (d.get("cuts") or [])
              if c.get("kind") == "scene" and not c.get("rcard")
              and not c.get("excise") and c.get("still")]
    cuts = [c for c in (d.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard")
            and not c.get("excise") and not c.get("still")]
    # 🔴 첫 컷이 K2 에 걸렸으면 **재기까지 한다** — 「정지라고 적혀 있다」와 「정말 멈춰
    #    있다」는 다른 사실이고, 사람이 다음에 볼 것은 뒤쪽이다.
    if _k2 and _first not in cuts:
        cuts = [_first] + cuts
    # 🔴 K2 로 되돌린 첫 컷은 «뺐다»고 말하지 않는다 — 안 뺐으니까. 게이트가 자기가 한
    #    일과 다른 말을 하면 다음 사람이 로그로 판정을 못 한다.
    _still_msg = [c for c in _still if not (_k2 and c is _first)]
    if _still_msg:
        print("  ⏭  정지 컷 %s — `cuts[].still` 이라 정지 검사에서 뺀다 "
              "(크레딧 0 · 클립을 사지 않는 자리다)"
              % ", ".join("컷%s" % c.get("n") for c in _still_msg))

    # 🔴 **잰 컷을 센다** (2026-08-28). 전에는 파일이 없으면 그냥 `continue` 였고,
    #    이름이 `v-{n}.mp4` 로 낡아 있어서(2026-08-27 `d7ebcb8` 이 `cut{n}.mp4` 로 옮겼다)
    #    **한 컷도 안 열고 «✅ 모든 컷이 살아 있는 창을 쓴다»** 를 찍었다. 위 docstring 의
    #    실측표(`v-2 스프레이` …)가 이 이름으로 적혀 있는데, 그건 사람이 `cut*.mp4` 를
    #    `v-*.mp4` 로 손으로 복사해 둔 편에서 잰 것이다 — 복사가 없으면 게이트가 눈을 감는다.
    #    👉 «못 잰 것»을 조용히 넘기지 않는다. 하나도 못 쟀으면 그건 통과가 아니다
    #    (CLAUDE.md §9 ② «0건 ✓» 거짓 보고).
    fails, seen, skipped, measured = [], {}, [], 0
    _first_avg = None      # 첫 컷의 실측 평균 움직임 — K2 가 «정지인가»를 이걸로 판정한다
    warns = []   # 🔴 사람이 `cuts[].freezeOk` 에 이유를 적어 수용한 정지 (K83)
    for c in cuts:
        n = c.get("n")
        if a.cut is not None and n != a.cut:
            continue
        clip = clip_path(folder, n)
        if clip is None:
            skipped.append((n, "클립 파일이 없다"))
            continue
        if clip not in seen:
            seen[clip] = motion_curve(clip)
        curve = seen[clip]
        if not curve:
            skipped.append((n, f"움직임을 못 쟀다 ({os.path.basename(clip)})"))
            continue
        measured += 1
        clip_len = curve[-1][0] + 1 / FPS
        sec = float(c.get("sec") or 0)
        # 🔴 **합성기가 실제로 쓰는 창을 잰다** (2026-09-03 · ADR-0253).
        #    이 검사는 `clipFrom`(기본 0)부터 쟀는데, `compose-reel-v2.sh` 는
        #    `SS = 클립길이 − 컷길이 + 줄오프셋` 으로 **클립 «끝»에 창을 붙인다**
        #    (「끝이 클립 끝에 붙는다 — «사건 후» 프레임이 컷의 마지막이어야 한다」).
        #    즉 `clipFrom` 은 합성기가 **안 읽는다.**
        #    🔴 실측(자라고하면 컷0): 마스터의 컷0 첫 프레임을 클립 전체와 대조했더니
        #    **클립 1.59초** 지점이었다(검사가 보던 창은 0.00~1.41초). 검사가
        #    **한 번도 화면에 안 나가는 구간**을 재고 있었다 — 통과도 반려도 근거가 없었다.
        #    👉 창의 끝을 클립 끝에 붙인다. 클립이 컷보다 짧으면(반복·늘림) 0 에서 시작한다.
        cf = max(0.0, clip_len - sec)
        # 🔴 **대사 컷은 «끝에 붙이는» 창을 안 쓴다** (2026-09-23 · 같은 병의 두 번째 재발).
        #    ADR-0253 이 이 자리를 한 번 고쳤는데(「합성기가 실제로 쓰는 창을 잰다」), 그 뒤에
        #    입모양 맞추기가 들어오면서 합성기는 `voWho` 컷의 창을 **`lipsync-align --print-ss`**
        #    에서 받아 간다 — 이 검사만 옛 규칙에 남아 있었다.
        #    실측(EP.15 컷2): 검사가 본 창 1.87~2.90초, 화면에 나간 창 **0.54~1.57초**.
        #    검사는 한 번도 안 나가는 구간을 보고 「어느 창으로도 안 된다」고 반려했다.
        #    👉 자는 한 곳이다 — 합성기와 **같은 명령**을 부른다(값을 다시 계산하지 않는다).
        if c.get("voWho"):
            try:
                _r = subprocess.run(
                    [sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                  "lipsync-align.py"),
                     folder, "--cut", str(n), "--print-ss"],
                    capture_output=True, text=True, timeout=180)
                _v = (_r.stdout or "").strip().splitlines()
                if _v:
                    cf = max(0.0, min(float(_v[-1]), max(0.0, clip_len - sec)))
            except Exception:
                pass
        _declared = float(c.get("clipFrom") or 0)
        if _declared and abs(_declared - cf) > 0.05:
            print(f"     🔺 컷{n} `clipFrom: {_declared}` 은 합성기가 안 읽는다 — "
                  f"실제 창은 {cf:.2f}초부터다 (ADR-0253)")
        run, at = worst_run(curve, cf, sec)
        hrun, _ = worst_run(curve, cf, min(HEAD, sec))
        avg = mean_of(curve, cf, sec)
        if _first is not None and c is _first:
            _first_avg = avg
        bad = run >= MAX_RUN or hrun >= HEAD_RUN
        tag = "🔴" if bad else "✅"
        print(f"  {tag} 컷{n:<2} 창 {cf:.2f}~{min(cf + sec, clip_len):.2f}초 · "
              f"평균 움직임 {avg:.2f} · 가장 긴 정지 {run:.1f}초"
              + (f" ({at:.1f}초 지점)" if at is not None else "")
              + (f" · 머리 정지 {hrun:.1f}초" if hrun >= HEAD_RUN else ""))
        if not bad:
            continue
        # 🔴 **처방에서 `clipFrom` 을 뺐다** (2026-09-03 · ADR-0253). 합성기가 그 칸을
        #    안 읽으므로 「clipFrom 을 바꾸면 0원에 낫는다」는 **헛말**이었다 — 시키는 대로
        #    해도 화면은 1픽셀도 안 변한다. 헛말을 하는 게이트는 사람이 게이트를 안 믿게 만든다.
        #    창은 언제나 클립의 **꼬리**이므로 0원으로 옮길 자리가 없다. 남는 길은 셋뿐이다.
        bo, br, bh = best_offset(curve, sec, clip_len)
        # 🔴 **«사람이 결정한다»에 결정을 적을 칸을 준다** (2026-09-02 · K83).
        #    「유료이므로 사람이 결정합니다」라고 해 놓고 정작 **결정을 적을 자리가 없으면**,
        #    사람이 「안 굽는다」로 정해도 게이트는 계속 붉고 붉은 게이트를 안고 배포하는
        #    습관이 생긴다(A6).
        #    🔴 **이 판정을 맨 앞으로 올렸다** (2026-09-03 · ADR-0253). 예전엔 「창을 밀면
        #    낫는다」 갈래가 앞에 있어서, 밀어서 나을 수 있는 컷은 사람이 수용해도
        #    **freezeOk 에 닿지도 못하고 계속 반려**됐다. 그런데 합성기는 창을 못 미므로
        #    그 갈래의 전제 자체가 없어졌다 — 사람의 결정이 먼저다.
        #    🔴 빈 값·`true` 로는 안 열린다. 이유가 없으면 그냥 반려다.
        # 🔴 **첫 컷에서 `freezeOk` 는 «진짜 움직이는 클립»에만 열린다** (K2 · ADR-0307).
        #    막을 것은 «정지 이미지로 시작»이지 «잠깐 멈추는 클립»이 아니다 — 실측 근거는
        #    아래 K2_LIVE 문단에 있다. 정지(0.01~0.06)와 클립(3.9~20.9)은 자릿수가 다르다.
        # 🔴 **립싱크 컷의 «정지»는 말 사이의 쉼이다** (2026-09-21 신설 · K86).
        #    대사 컷은 `--sound on` 으로 굽는다(ADR-0534 D1 · 사장님 「입모양이 최고 문제점」).
#    🔺 그 길은 2026-09-24 에 `wan2_7`(오디오 구동)로 옮겼다 — 이 문단은 `lipsync: true`
#    를 켠 옛 컷에만 선다(ADR-0534 가 Kling 네이티브 소리를 기각했다).
        #    두 마디 사이에서 **입이 닫히고 얼굴이 잠깐 멎는다** — 그게 이 검사에 «정지»로
        #    잡힌다. 실측(안졸려 컷1): 2.0초 지점 0.4초 정지인데, 립싱크 영수증이 재 둔
        #    무음 구간이 **2.04~2.44초**다. 같은 자리다.
        #    🔴 눈감고 통과시키지 않는다 — 영수증의 무음 구간과 **겹칠 때만** 연다.
        #    거기 안 걸린 정지는 진짜 멈춘 것이라 그대로 반려된다.
        #    없으면 이 갈래는 안 열린다(영수증이 없다 = 소리 없이 구웠다 = 쉼이 없다).
        _ls = os.path.join(folder, "clips", f".lipsync-{n}.json")
        if at is not None and os.path.exists(_ls):
            try:
                with open(_ls, encoding="utf-8") as _f:
                    _sp = json.load(_f).get("kling") or []
            except Exception:
                _sp = []
            _gaps = [(_sp[i][1], _sp[i + 1][0]) for i in range(len(_sp) - 1)]
            _a, _b = at, at + run
            _ov = max((min(_b, g1) - max(_a, g0) for g0, g1 in _gaps), default=0.0)
            if run > 0 and _ov / run >= 0.6:
                warns.append(f"컷{n} 정지 {run:.1f}초는 **말 사이의 쉼**이다 "
                             f"({at:.1f}~{_b:.1f}초 · 영수증의 무음 구간과 {_ov/run:.0%} 겹친다) — "
                             f"대사 컷이라 입이 닫히고 잠깐 멎는 자리다. 통과.")
                continue
        if (isinstance(c.get("freezeOk"), str) and len(c["freezeOk"].strip()) >= 10
                and not (_k2 and c is _first and avg < K2_LIVE)):
            warns.append(f"컷{n} 정지 {run:.1f}초를 **사람이 수용했다** — {c['freezeOk'].strip()}")
            continue
        # 🔴 **«사람이 결정한다»에 결정을 적을 칸을 준다** (2026-09-02 · K83).
        #    바로 위 문구가 「유료이므로 사람이 결정합니다」인데, 정작 **결정을 적을 자리가
        #    없었다.** 그래서 사람이 「안 굽는다」로 정해도 게이트는 계속 붉고, 붉은 게이트를
        #    안고 배포하는 습관이 생긴다 — A6 이 적어 둔 조항(고칠 수 없는 실패로 게이트를
        #    붉게 두면 검사기를 안 믿는다)이 그대로 걸린다.
        #    👉 `cuts[].freezeOk` 에 **이유를 적으면** 통과시키되 **화면에 그 이유를 같이 찍는다**
        #       (`meta.overLength`·`cuts[].still` 과 같은 관용구 — 면제는 조용하지 않다).
        #    🔴 빈 값·`true` 로는 안 열린다. 이유가 없으면 그냥 반려다.
        else:
            fails.append(f"컷{n} 은 **어느 창으로도** 안 된다 — 제일 나은 자리"
                         f"({bo:.2f}초)도 {br:.1f}초 멈춘다"
                         f"{f' (머리 {bh:.1f}초)' if bh >= HEAD_RUN else ''}. 컷 자리가 {sec:.2f}초인데 "
                         f"이 클립의 살아 있는 구간이 그보다 짧다. 클립을 다시 굽거나"
                         f"(7.5크레딧 $X) 대사를 나눠 컷을 짧게 하세요 — 유료이므로 "
                         f"사람이 결정합니다")

    # 🔴 **못 본 컷을 먼저 말한다.** 정지가 0건이어도 «안 본 것»이 있으면 그건 부분 통과다.
    for n, why in skipped:
        print(f"  ⏭ 컷{n:<2} 안 쟀다 — {why}")

    for w in warns:
        print("   🔺 " + w)
    # 🔴 **K2 가 막는 것은 «정지 이미지»지 «잠깐 멈추는 클립»이 아니다** (2026-09-05 정정 ·
    #    사용자 판정). 원문은 첫 컷에서 `still`·`freezeOk` 를 **무조건** 닫았는데, 그러면
    #    분명히 움직이는 클립도 «잠깐 멈춤» 하나로 무한 재굽기가 된다 — 실측: 미워 컷0 을
    #    **여섯 번** 구웠고 매번 0.5초 안팎이 남았다(Kling 이 컷마다 움직임 양을 다시 굴린다).
    #    사용자 원문은 「첫 클립 제일 앞에 거는 **정지 이미지** 말고 클립으로 가자」다.
    #    실측으로 둘은 자릿수가 다르다 — 같은 자(얼굴칸 곡선 평균):
    #        정지(켄번즈·얼어붙은 클립)  0.01 · 0.03 · 0.04 · 0.06
    #        진짜 클립                 3.93 · 4.87 · 7.97 · 8.25 · 10.20 · 10.79 · 15.52 · 20.87
    #    문턱 1.0 은 그 사이를 넉넉히 가른다(정지 쪽 15배 · 클립 쪽 4배 여유).
    #    🔴 `still: true`(켄번즈)는 언제나 0 근처라 여전히 막힌다 — 규칙의 뜻은 그대로다.
    if _k2 and _first_avg is not None and _first_avg >= K2_LIVE:
        print(f"   🔺 K2 컷{_first.get('n')} 은 정지를 열어 뒀지만 **실제로 움직인다** "
              f"(평균 {_first_avg:.2f} ≥ {K2_LIVE}) — «정지 이미지로 시작»이 아니므로 통과시킨다")
        _k2 = None
    # 🔴 K2 는 **맨 앞에** 세운다 — 편의 첫 컷이 정지면 나머지 판정은 다 부차적이다
    if _k2:
        fails.insert(0, _k2)
    if fails:
        print("❌ 클립 정지 검사 실패:")
        for f in fails:
            print("   - " + f)
        sys.exit(1)

    # 🔴 **하나도 못 쟀으면 통과가 아니다** (2026-08-28). 이 게이트는 2026-08-27 에
    #    `v-{n}.mp4` 라는 이름으로 태어났는데 **같은 날** `d7ebcb8` 이 굽는 쪽을
    #    `cut{n}.mp4` 로 옮겼다 — 그래서 사람이 옛 이름으로 복사해 둔 편에서만 돌았고
    #    나머지는 «실패»가 아니라 **헛돌았다.**
    if measured == 0:
        want = [c.get("n") for c in cuts] if a.cut is None else [a.cut]
        print(f"❌ 클립 정지 검사를 **한 컷도 못 돌렸다** — 잰 컷 0 / 대상 {len(want)}")
        print(f"   찾은 이름: {' · '.join(clip_names('N'))}  (폴더: {folder}/clips/)")
        print( "   클립을 먼저 만드세요 — ./scripts/gen-clips.sh 또는 ./scripts/stills-to-clips.sh")
        print( "   👤 «검사할 게 없었다»는 «통과»가 아닙니다 (CLAUDE.md §9)")
        sys.exit(2)

    print(f"✅ 클립 정지 검사 통과 — 잰 컷 {measured}개가 살아 있는 창을 쓴다"
          + (f" (안 잰 컷 {len(skipped)}개는 위에 있다)" if skipped else ""))


if __name__ == "__main__":
    main()
