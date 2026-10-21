#!/usr/bin/env bash
# compose-reel-v2.sh — 클립 + 자막 프레임 + 목소리를 한 편으로 합친다.
#
# 🔴 왜 생겼나 (2026-08-23): make-reel Phase 5 가 「합성 스크립트는 아직 없다 —
#    1편은 수동 합성하고, 반복되는 단계가 드러나면 그때 스크립트로 굳힌다」였다.
#    「현관에서」를 손으로 조립하며 단계가 드러났으므로 여기 굳힌다.
#
# 규약 (전부 기존 산출물 그대로 쓴다 — 새 형식을 만들지 않는다):
#   clips/cutN.mp4      장면 컷의 5초 클립. **연구 컷(rcard)에는 없다** (카드가 화면을 채운다 ·
#                       판 없는 흉상 컷은 직전 장면 그림을 깐다 — ADR-0343 D5)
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
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
# 🔴 **경로를 `$0` 에서 뽑으면 안 된다** (2026-08-27 실측 — 렌더가 이것 때문에 죽었다).
#    아래 «실행 중 편집 방어»가 자기를 `$TMPDIR` 로 복사해 `exec` 하므로, 두 번째 패스에서는
#    `$0` 가 임시본이고 `dirname "$0"` 는 `$TMPDIR` 다 — `halt.sh` 가 거기 있을 리 없다.
#    그러면 `|| exit 3` 이 물려 **정지 신호와 무관하게 항상 exit 3** 이 된다.
#    CLAUDE.md §8: 「안전한 척만 하는 가드는 없는 가드보다 나쁘다」 — 정확히 그 상태였다.
"${LT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}/scripts/halt.sh" check render || exit 3
DIR="${1:?편 폴더가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ $SB 없음"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/lt-compose-$$-XXXXXX")"   # 🔴 고정 이름 금지 (CLAUDE.md §5)
trap 'rm -rf "$W"' EXIT
# 🔴 **GAP 사본은 여기 없다** (2026-08-28 · ADR-0132). 전에는 `GAP=0.12` 를 들고
#    `dur(mp3) + GAP` 로 줄 자리를 **따로 쟀다** — 그런데 fit-to-voice 는 `.gaps.json`
#    의 줄별 실측 쉼(0.04~0.18)과 MIN_SLOT 을 쓰고, 클립이 짧으면 숨을 줄여(squeeze)
#    그 결과를 `cuts[].voSec` 에 적는다. 두 식이 갈리면 **«사는 초»와 «쓰는 초»가 다르다** —
#    필요한 만큼만 구운 클립(plan-clips.py)에서는 그 차이가 그대로 잘린다.
#    👉 줄 자리는 `cuts[].voSec` 이 있으면 그걸 쓰고, 없으면 `fit-to-voice.slot_seconds`
#       를 부른다. 계산은 그 파일 한 곳에만 있다(compose-reel.sh 가 2026-08-19 에 먼저
#       간 길이고, `check-constants.test.sh` 가 사본 부활을 막는다).

# ── 조각 목록을 대본에서 뽑는다 ────────────────────────────────────────────────
python3 - "$DIR" "$W" "$ROOT" <<'PY'
import importlib.util, json, pathlib, subprocess, sys
d_ = pathlib.Path(sys.argv[1]); w = pathlib.Path(sys.argv[2]); root = pathlib.Path(sys.argv[3])
sb = json.loads((d_ / "storyboard.json").read_text(encoding="utf-8"))

# 🔴 이름에 하이픈이 있어 평범한 import 가 안 된다 — `check-cast.py:87` 이 쓰는 방식 그대로.
#    그 파일은 `__main__` 가드가 있어 불러와도 아무것도 실행되지 않는다.
def _load(name, mod):
    spec = importlib.util.spec_from_file_location(mod, str(root / "scripts" / name))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m

_ftv = _load("fit-to-voice.py", "_fit_to_voice")
_gaps = _ftv.gaps_of(str(d_))          # 컷 루프 밖에서 한 번만 읽는다
# 🔴 **판 없는 흉상 갈래** (2026-09-07 · ADR-0343 D5). 연구 편의 rcard 컷은 카드가 화면을
#    채우므로 프레임을 그대로 세우면 됐다(아래 셸 «꽉 찬 판»). 되감기 편은 `meta.research`
#    가 없어 프레임이 흉상 + 자막뿐인 **투명 오버레이**라, 그대로 세우면 검은 판 위의
#    선생님이 된다. 착지 카드가 «마지막 컷 그림을 다시 쓰는» 것과 같은 논리로 **직전 장면
#    컷의 그림**을 밑에 깐다(`rows[].bg`) — 새 그림 0장. 산식은 `_reel_cuts.is_bust_episode`
#    하나다(템플릿 `BUST = !R` · check-render `bust_frames` 와 같다). 각자 세면 또 갈린다.
_rc = _load("_reel_cuts.py", "_reel_cuts")
_bust_ep = _rc.is_bust_episode(sb)
# 🔴 **배경 줄** — 장면 클립을 순서대로 이어 붙인 한 줄 (2026-09-18 · 「쭉 이어서」).
#    연구 컷이 이걸 이어 보므로 판 뒤에서 본편이 처음부터 흘러간다. 새로 굽는 것 0장.
#    🔴 클립 규격이 편마다 조금씩 달라서(1076x1924 · 1080x1920) concat demuxer 로는 못 붙인다
#    — 먼저 1080x1920 으로 맞춰 다시 인코딩한 뒤 붙인다. 한 번만 하고 재사용한다.
def _build_strip(d_, sb):
    import subprocess, pathlib
    outp = d_ / "clips" / "_bgstrip.mp4"
    srcs = [d_ / "clips" / f"cut{c['n']}.mp4" for c in sb["cuts"]
            if not c.get("rcard") and (d_ / "clips" / f"cut{c['n']}.mp4").exists()]
    if not srcs:
        return None
    newest = max(p.stat().st_mtime for p in srcs)
    if outp.exists() and outp.stat().st_mtime >= newest:
        return str(outp)                       # 이미 최신이면 다시 안 만든다
    ins, fc = [], ""
    for i, p in enumerate(srcs):
        ins += ["-i", str(p)]
        fc += (f"[{i}:v]scale=1080:1920:force_original_aspect_ratio=increase,"
               f"crop=1080:1920,setsar=1,fps=30[s{i}];")
    fc += "".join(f"[s{i}]" for i in range(len(srcs))) + f"concat=n={len(srcs)}:v=1:a=0[o]"
    subprocess.run(["ffmpeg","-y","-v","error",*ins,"-filter_complex",fc,"-map","[o]",
                    "-c:v","libx264","-crf","20","-an","-movflags","+faststart",str(outp)],
                   check=True)
    return str(outp)


_prev_img = None                        # 직전 장면 컷의 그림 — 흉상 컷이 이걸 깐다
_strip_at = 0.0                         # 연구 배경이 «본편 줄»의 어디까지 왔나 (2026-09-18)

FPS = 30
_strip = _build_strip(d_, sb) if any(str(c.get("bustBg") or "") == "strip" for c in sb["cuts"]) else None

def dur(p):
    o = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                        "-of", "csv=p=0", str(p)], capture_output=True, text=True).stdout
    return float(o.strip() or 0)

def grid(sec):
    """길이를 프레임 격자에 올린다 (아래 «격자» 주석 참고 · ADR-0129)."""
    return round(round(float(sec) * FPS) / FPS, 3)

def vosec_of(cut, n_lines):
    """`cuts[].voSec` — fit-to-voice 가 적어 둔 줄 자리. **squeeze 까지 반영된 값**이다.

    길이나 타입이 안 맞으면 `None` 을 돌려준다 — 부르는 쪽이 `slot_seconds` 로 다시 잰다.
    (대본을 손으로 고치다 줄이 늘고 voSec 은 그대로인 자리가 실제로 있다.)"""
    vs = cut.get("voSec")
    if not isinstance(vs, list) or len(vs) != n_lines:
        return None
    out = []
    for x in vs:
        if isinstance(x, bool) or not isinstance(x, (int, float)) or not float(x) > 0:
            return None
        out.append(float(x))
    return out

rows = []
# 🔴 «막대가 차오르는» 컷은 **첫 선명한 연구 컷 하나**다 (2026-08-25 · ADR-0065).
#    예고 컷(rpeek)은 보드가 흐린 자리라 거기서 차오르면 아무도 못 본다.
#    두 번째 연구 컷부터 또 차오르면 «답이 도착하는 순간»이 반복이 되어 값이 떨어진다.
_bars_cut = next((c["n"] for c in sb["cuts"] if c.get("rcard") and not c.get("rpeek")), None)
_refit = []                            # voSec 이 없어 다시 잰 컷 (아래에서 한 줄로 알린다)
for c in sb["cuts"]:
    n = c["n"]
    lines = c.get("vo") or []
    clip = d_ / "clips" / f"cut{n}.mp4"
    _bust = bool(_bust_ep and c.get("rcard"))
    # 🔴 **판편의 연구 컷도 뒤에 그림을 깐다** (2026-09-17 · K97 이 잡았다).
    #    판편(`meta.research` 있음)은 「카드가 화면을 채우니 프레임만 세우면 된다」였는데
    #    실측하니 카드 **둘레가 알파 78(≈30%)**이라 뒤가 비친다 — 아무것도 안 깔면
    #    그 자리가 **납작한 회색**이 되고, 연구 컷 셋이 자막만 다른 **같은 화면**이 된다
    #    (밥먹다일어나 실측 유사도 0.987 · K97 반려). 행 점등은 2026-08-25 에 사용자가
    #    철회했으므로 판 자체는 안 바뀐다 — 바뀔 수 있는 건 **뒤**뿐이다.
    #    👉 흉상편이 이미 쓰는 `cuts[].bustBg` 를 판편에도 그대로 쓴다. 그림 생성 0장.
    if not _bust and c.get("rcard") and str(c.get("bustBg") or "").strip():
        _bust = True
    _bg = ""; _bgss = 0.0
    if _bust:
        if not _prev_img:
            sys.exit(f"❌ 컷{n} 은 판 없는 흉상 컷인데 앞에 그림이 있는 장면 컷이 없다 — "
                     f"흉상 컷은 직전 장면 그림 위에 선다 (ADR-0343 D5)")
        # 🔴 **흉상 컷이 여럿이면 «직전 그림»은 셋 다 같은 그림이 된다** (2026-09-08 실측).
        #    흉상 구간(컷8~10) 사이에는 장면 컷이 없으므로 `_prev_img` 가 안 바뀐다 — 그래서
        #    편 끝 6.5초가 **한 장짜리 정지 화면**으로 나갔고, 사용자가 「같은 영상이 반복
        #    재생된다」로 잡았다(실측: 최종본에서 컷8↔9↔10 화면 유사도 0.95 · 편의 25%).
        #    👉 `cuts[].bustBg` 로 컷마다 깔 그림을 고른다. 선생님 줄이 가리키는 **그 순간**을
        #    깔면 화면이 2초마다 바뀌고 말과 그림이 같은 것을 말한다. 그림 생성 0장 · 0크레딧.
        #    안 적으면 옛 동작(직전 장면 그림) 그대로다.
        # 🔴 **판편의 연구 배경은 «본편을 처음부터 쭉»이다** (2026-09-18 사장님 지시
        #    「연구 선생 보드에서 뒤에 배경이 **반복 재생**되는 배경인데, 그냥 실제 영상
        #    **처음부터 나오도록** 하면 돼 — **쭉 이어서**」).
        #    옛 동작: 연구 컷마다 클립 하나를 `-stream_loop` 로 되풀이 → 2~3초짜리 같은
        #    장면이 계속 되감긴다. 사장님이 완성본에서 그걸 잡았다.
        #    👉 장면 클립을 **순서대로 이어 붙인 한 줄**(`clips/_bgstrip.mp4`)을 만들고,
        #       연구 컷은 그 줄을 **이어서** 본다(첫 연구 컷 0초부터, 다음은 그 뒤부터).
        #       새로 굽는 것은 없다 — 이미 산 클립을 붙이기만 한다(0원).
        # 🔴 **배경은 그림일 수도, 이미 산 클립일 수도 있다** (2026-09-17).
        #    판편의 연구 컷은 판이 2~3초 정지라 정지 그림을 깔아도 **화면이 안 움직인다** —
        #    K97 이 「같은 화면이 되풀이된다」로 잡았다(LINE 0.99 · CUT 0.97). 행 점등은
        #    사용자가 철회했으니 판은 안 바뀐다. 움직일 수 있는 건 뒤뿐이고, **그 움직임은
        #    이미 샀다** — 앞 장면 컷의 클립을 그대로 돌려 쓴다(생성 0장 · 0크레딧).
        _bb = str(c.get("bustBg") or "").strip()
        if _bb == "strip":
            _bg = str(d_ / "clips" / "_bgstrip.mp4")
            _bgss = _strip_at            # 이 컷이 줄의 어디서부터 보나
            _strip_at += grid(sum(c.get("voSec") or []) or float(c.get("sec") or 0))
        else:
            _bg = str((d_ / _bb) if _bb.startswith("clips/") else (d_ / "scenes" / (_bb or _prev_img)))
        if not pathlib.Path(_bg).exists():
            sys.exit(f"❌ 컷{n} 흉상 컷의 배경 그림이 없다: {_bg}"
                     + (" (cuts[].bustBg 가 가리키는 파일)" if _bb else ""))
    elif c.get("img"):
        _prev_img = str(c["img"])
    # 🔴 **줄 자리는 대본이 정한다** (2026-08-28 · ADR-0132). `voSec` 은 fit-to-voice 가
    #    음성을 재서 적은 값이고 **클립이 짧을 때의 squeeze 까지 들어 있다** — 합성이
    #    `dur(mp3)+GAP` 로 다시 재면 그 조정이 통째로 사라진다.
    _vos = vosec_of(c, len(lines))
    if lines and _vos is None:
        _refit.append(str(n))
    for i, _ in enumerate(lines):
        v = d_ / "voice" / f"v-{n}-{i}.mp3"
        f = d_ / "frames" / f"f-{n}-{i}.png"
        if not v.exists() or not f.exists():
            sys.exit(f"❌ 조각 없음: {v.name if not v.exists() else f.name}")
        # voSec 이 없으면 **같은 함수**로 다시 잰다 — 식을 여기 다시 적지 않는다.
        _sec = _vos[i] if _vos else _ftv.slot_seconds(str(d_), n, i, _gaps)
        if _sec is None:                  # 위에서 존재를 확인했으므로 여기 오면 진짜 이상하다
            sys.exit(f"❌ 컷{n} 줄{i}: 줄 자리를 못 쟀습니다 ({v})")
        rows.append({"kind": "rcard" if c.get("rcard") else "scene",
                     "clip": str(clip) if clip.exists() else "",
                     "frame": str(f), "voice": str(v),
                     # 🔴 **길이를 프레임 격자에 맞춘다** (2026-08-28 · ADR-0129).
                     #    영상 조각은 30fps 라 `-t` 가 **프레임 단위로 올림**되는데 소리
                     #    조각은 정확한 초다. 줄마다 최대 0.033초씩 영상이 길어져 누적
                     #    되고, 끝에 가면 자막이 음성보다 **0.23초 늦게** 뜬다(실측).
                     #    같은 격자에 올리면 그 드리프트가 원천적으로 0 이 된다.
                     "sec": grid(_sec),
                     # 🔴 **한 컷의 줄들은 클립을 나눠 쓴다** (2026-08-28 · ADR-0129).
                     #    전에는 줄마다 «클립 끝에서 자기 길이만큼»을 떼서, 두 줄짜리 컷은
                     #    같은 꼬리를 **두 번** 틀었다 — 사용자 「같은 장면이 2번 반복되는데」.
                     #    실측(또읽 컷5): 줄1시작↔줄2시작 화면차 4.19(=같은 프레임)인데
                     #    줄1끝↔줄2시작은 11.61 이었다. 줄 경계에서 영상이 되감긴 것이다.
                     #    👉 컷 전체 길이를 알면 «컷의 창»을 잡고 줄마다 이어 붙일 수 있다.
                     "cutSpan": 0.0, "cutOff": 0.0,
                     # 🔴 `cuts[].clipTail` — **클립의 마지막 N초만** 쓰고 컷 길이에 맞춰
                     #    늘인다 (2026-08-28 · ADR-0129). 왜 필요한가: 또읽어줘 컷9 는
                     #    시작 그림이 «낮 우비+장화», 끝 그림이 «밤 잠옷»이라 Kling 이 그
                     #    사이에서 **옷을 갈아입힌다**. 실측으로 모프는 4.0초쯤 끝난다 —
                     #    그 뒤(잠옷 구간)만 쓰면 어긋남이 화면에 안 나온다.
                     #    (근본 원인은 시작·끝 그림의 의상 불일치다. 화풍 짝 게이트는
                     #     «렌더링 기법»만 보므로 이건 못 잡는다 — LESSONS 감이다.)
                     "clipTail": float(c.get("clipTail") or 0),
                     # 🔴 그 컷만 화면을 아래로 미는 값 (위 셸 주석 참고)
                     "shiftY": int(c.get("shiftY") or 0),
                     # 🔴 막대 차오름은 **판이 있을 때만** — 흉상 갈래엔 막대가 없다(ADR-0343 D5)
                     "barsIn": bool(c.get("rcard") and n == _bars_cut and i == 0 and not _bust),
                     "bg": _bg,
                     # 🔴 배경 줄에서 **어디서부터** 보나 (2026-09-18 · 「쭉 이어서」)
                     "bgss": round(_bgss, 3) if _bg.endswith("_bgstrip.mp4") else 0})
    # 🔴 **자막이 없는 장면 컷도 완성본에 실린다** (2026-09-05 · ADR-0331).
    #    위 루프는 «자막 줄»을 돈다. 그래서 무대사 오프닝(ADR-0314 §A-4)처럼 `vo` 가 빈
    #    컷은 줄이 0개라 **조각도 0개**가 되고, 프레임도 클립도 멀쩡한데 완성본에서만
    #    통째로 사라졌다. 실측: 「속마음 극장」 두 편의 컷0(밀리가 표정만으로 여는
    #    1초)이 마스터에 한 프레임도 안 들어갔다 — 픽셀 게이트도 ship-check 도 초록이었다.
    #    사용자가 「첫 훅은 대사 없이 표정만으로」라고 설계한 그 컷이다.
    #    🔴 이건 «실패»가 아니라 **«무성한 통과»**였다(CLAUDE.md §9).
    if not lines and not c.get("rcard"):
        f0 = d_ / "frames" / f"f-{n}-0.png"
        _sec0 = float(c.get("sec") or 0)
        if not f0.exists():
            sys.exit(f"❌ 컷{n} 은 자막이 없는 장면 컷인데 프레임이 없다: {f0.name}")
        if _sec0 <= 0:
            sys.exit(f"❌ 컷{n} 은 자막이 없어 길이를 `cuts[].sec` 에서 가져와야 하는데 "
                     f"비어 있다 (무대사 컷은 자막이 길이를 못 정한다)")
        rows.append({"kind": "scene",
                     "clip": str(clip) if clip.exists() else "",
                     "frame": str(f0), "voice": "",     # 목소리 없음 — 셸이 무음으로 채운다
                     "sec": grid(_sec0),
                     "cutSpan": 0.0, "cutOff": 0.0,
                     "clipTail": float(c.get("clipTail") or 0),
                     "shiftY": int(c.get("shiftY") or 0),
                     "barsIn": False})
# 🔴 「이럴 땐, 이 한마디」는 **행이 아니다** — 닫는 커튼 조각이 그만큼 길어지고
#    글자가 그 위에 얹힌다 (2026-09-22 · ADR-0474). 사장님 말 그대로다:
#    「영상 끝나고 **커튼 닫히면 커튼 위에** 해줄 한마디」.
#    🔴 왜 별도 카드로 안 만드나: 커튼을 CSS 로 다시 그리면 주름 간격·밸런스 술이
#    영상 커튼과 미세하게 달라 **이음매가 보인다**(첫 판 실측: 주름 주기 67px vs 122px).
#    같은 픽셀 위에 얹으면 그 문제가 원천적으로 없다 — 커튼이 «닫히고 멈춘» 것이지
#    화면이 바뀐 게 아니다. 파일 확인만 여기서 하고(일찍 죽는 게 싸다) 조각은 아래 커튼 블록이 만든다.
_say_txt = str((sb.get("meta") or {}).get("parentLine") or "").strip()
if _say_txt:
    for _need, _how in ((d_ / "frames" / "f-say.png", "render-reel-frames.sh 를 다시 돌려라"),
                        (d_ / "voice" / "v-say.mp3", "gen-voice-onetake.py 를 다시 돌려라 — 엄마 테이크 안에 들어간다")):
        if not _need.exists():
            sys.exit(f"❌ meta.parentLine 이 있는데 {_need.name} 이 없다 ({_how})")

# 🔴 **«참았다가 친다» — 낙차 앞에 숨을 하나 둔다** (2026-09-22 · ADR-0478).
#    바이럴 레인이 벤치마크를 재서 준 값이다(여권사진 · 좋아요 N): 컷 길이가
#    1.43 · 1.70 · 3.04 · 1.50 · 1.70 · **5.06** · **0.74** · 2.86 · 3.57 —
#    값진 건 평균이 아니라 **분산**이다. 한 컷을 5.06초 붙잡았다가 바로 다음을 0.74초로
#    친다. 7배 차이가 **한 경계를 사이에 두고** 붙어 있다.
#    우리 편은 컷 길이가 고르다(음성이 정하니까) — 그래서 «친다»는 느낌이 안 산다.
#    🔴 같은 레인이 준 둘째 값: **정적을 악기로 쓴다.** 원본은 물소리를 뚝 끊고
#    **0.35초 침묵** 뒤에 현악을 넣는다 — 더해서가 아니라 **빼서** 만든 자리고,
#    그 편에서 제일 세게 들린다.
#    👉 `meta.beat: {cut: N, sec: 0.35}` — 컷 N **직전** 조각을 그만큼 늘린다. 말은 끝나고
#    화면은 그대로 서 있는다(소리 루프가 `apad` 로 채운다). 그다음 컷이 «친다».
#    🔴 그림·클립을 안 굽는다 — 이미 산 조각이 그만큼 더 서 있을 뿐이라 **0원**이다.
_beat = (sb.get("meta") or {}).get("beat") or {}
try:
    _bcut, _bsec = int(_beat.get("cut") or 0), float(_beat.get("sec") or 0)
except (TypeError, ValueError):
    _bcut, _bsec = 0, 0.0
_bsec = max(0.0, min(1.2, _bsec))          # 상한 1.2초 — 그 위는 «멈췄다»로 읽힌다
if _bcut and _bsec:
    import re as _re2            # `_re` 는 아래에서 들어온다 — 여기선 제 것을 쓴다
    _prev_idx = None
    for _i, _r in enumerate(rows):
        _m2 = _re2.search(r"f-(\d+)-", str(_r.get("frame", "")))
        if _m2 and int(_m2.group(1)) < _bcut and _r.get("kind") in ("scene", "rcard"):
            _prev_idx = _i
    if _prev_idx is None:
        sys.exit(f"❌ meta.beat.cut={_bcut} 앞에 늘릴 조각이 없다 — 컷 번호를 확인해라")
    rows[_prev_idx]["sec"] = grid(float(rows[_prev_idx]["sec"]) + _bsec)
    print(f"  🫁 숨 {_bsec}초 — 컷 {_bcut} «치기» 직전 (조각 {_prev_idx} 가 그만큼 더 선다)")

# 🔴 **한 컷은 한 영상이다 — 자막 줄마다 영상을 자르지 않는다** (2026-09-22 사장님 지적).
#    「같은 하나의 클립을 쓰는 건데 왜 다음 대사로 넘어갈 때 끊겼다가 새로 움직이나.
#     대사는 그냥 얹혀지기만 하는 거거든」 — 정확한 지적이었다.
#    자막이 줄마다 다르니 «자막이 구워진 영상»도 줄마다 따로 만들고 있었고, 같은 클립인데도
#    매번 새로 seek 하고 새로 인코딩해서 이음매가 생겼다.
#    👉 같은 컷·같은 클립인 연속 줄은 **영상 조각 하나**로 굽고, **자막 PNG 만**
#       `enable=between(t,a,b)` 로 겹친다. 대사가 «얹히기만» 하게 된다.
#    🔴 소리는 그대로 줄 단위다 — 영상·소리 목록을 따로 이어 붙이므로 총 길이만 맞으면 된다.
import re as _re3
_gs = None
for _i, _r in enumerate(rows):
    _m3 = _re3.search(r"f-(\d+)-(\d+)\.png$", str(_r.get("frame", "")))
    _cn = int(_m3.group(1)) if _m3 else None
    _ln = int(_m3.group(2)) if _m3 else None
    _ok = (_r.get("kind") == "scene" and _r.get("clip") and _cn is not None)
    if _ok and _ln == 0:
        _gs = _i
        _r["vframes"] = [[str(_r["frame"]), 0.0, float(_r["sec"])]]
        _r["vsec"] = float(_r["sec"])
    elif _ok and _ln and _gs is not None and rows[_gs].get("clip") == _r.get("clip"):
        _off = rows[_gs]["vsec"]
        rows[_gs]["vframes"].append([str(_r["frame"]), _off, float(_r["sec"])])
        rows[_gs]["vsec"] = grid(_off + float(_r["sec"]))
        _r["vskip"] = 1
    else:
        _gs = None
_mg = sum(1 for _r in rows if _r.get("vskip"))
if _mg:
    print(f"  🔗 자막 줄 {_mg}개를 컷 영상에 얹는다 — 줄이 바뀌어도 영상이 안 끊긴다")

# 🔴 **자막 줄이 «실제로» 뜨는 시각을 영수증으로 남긴다** (2026-09-23 · ship-check ③-3).
#    ③-3 은 «한 프레임만 어두운 자리»를 찾는데, 줄이 바뀌는 프레임은 들어오는 자막의
#    알파가 0 이라 구조적으로 어둡다 — 그래서 그 자리를 건너뛴다. 그런데 게이트는 그
#    시각을 `cuts[].voSec` 을 더해서 **따로 계산하고 있었다.** 두 곳에서 각각 재면
#    조용히 갈린다(CLAUDE.md §9): `meta.beat`(숨)가 조각 하나를 0.45초 늘리자 게이트의
#    산식만 그만큼 앞서서, 멀쩡한 줄 경계(물줘 9.43초)를 ❌ 로 반려했다.
#    👉 자는 여기 하나다. 합성이 쓰고 게이트가 읽는다 (머리는 게이트가 따로 잰다).
_cap_t, _cap_starts = 0.0, []
for _r in rows:
    if _r.get("vskip"):
        continue                       # 시간은 묶인 조각(vsec)이 들고 있다
    if _r.get("vframes"):
        for _f3, _off3, _s3 in _r["vframes"]:
            _cap_starts.append(round(_cap_t + float(_off3), 3))
        _cap_t += float(_r["vsec"])
    else:
        if _r.get("kind") in ("scene", "rcard"):
            _cap_starts.append(round(_cap_t, 3))
        _cap_t += float(_r["sec"])
(d_ / ".cap-times.json").write_text(json.dumps(
    {"lineStarts": _cap_starts, "sceneEnd": round(_cap_t, 3),
     "note": "합성 직후(커버 前) 타임라인 · ship-check ③-3 이 읽는다"},
    ensure_ascii=False))

# 🔴 **여는 구간 — 앞 몇 «컷»은 큰 손글씨 인용 한 줄만 뜬다** (meta.openCuts · ADR-0520)
#
#    진단 실측(앱 유지 그래프 · EP.14·15·16·때린게아닌데 네 편): **2초에 41~53% 가 넘긴다.**
#    포맷·길이·커튼 유무와 상관없이 넷이 같았다. 그 2초에 우리가 내보내던 것은 정지 커버
#    0.2초 + 간판 3줄이고, 셋째 줄은 답을 먼저 말한다. 벤치마크는 «움직임 + 소리 + 한 줄»이다.
#
#    🔴 **«초»가 아니라 «컷»이다** (2026-09-25 개정). 자막 PNG 는 컷 단위로만 갈아끼워지는데
#       실측 세 편의 첫 컷이 1.2~1.5초라 「2.000초」인 자리가 아예 없었다. 초로 적으면 렌더와
#       합성이 각자 반올림하게 되고 그 둘은 반드시 갈린다(CLAUDE.md §9). 컷으로 적으면
#       양쪽이 **같은 정수**를 본다 — 반올림할 것이 없다.
#    🔴 갈아 끼우는 건 «얹는 PNG»(`ovframe`) 뿐이고 영상 조각은 한 몸 그대로다. `frame` 은
#       컷의 주소라 안 건드린다 — 갈면 아래 셸이 컷 번호를 «open.png» 로 읽어 립싱크가
#       조용히 꺼진다(2026-09-24 실측).
_open_cuts_n = 0
try:
    _open_cuts_n = int((sb.get("meta") or {}).get("openCuts") or 0)
except (TypeError, ValueError):
    _open_cuts_n = 0
_open_at, _open_cuts = 0.0, []
_bug_from = _rc.first_inner_cut(sb) if str((sb.get("meta") or {}).get("bugFrom") or "") == "inner" else None
_bug_at = None
if _open_cuts_n > 0:
    _openp = d_ / "frames" / "f-open.png"
    if not _openp.exists():
        sys.exit(f"❌ meta.openCuts={_open_cuts_n} 인데 {_openp} 가 없다 — "
                 f"render-reel-frames.sh 를 먼저 돌려라 (meta.coverQuote 도 있어야 그린다)")
_scene_ns = [c["n"] for c in sb["cuts"]]
_open_ns = set(_scene_ns[:_open_cuts_n]) if _open_cuts_n > 0 else set()
_t = 0.0
import re as _re4
for _r in rows:
    if _r.get("vskip"):
        continue                       # 시간은 묶인 조각(vsec)이 들고 있다
    _mo = _re4.search(r"f-(\d+)-", str(_r.get("frame") or ""))
    _cn = int(_mo.group(1)) if _mo else None
    if _cn is not None and _cn in _open_ns:
        _r["ovframe"] = str(_openp)
        for _k in range(len(_r.get("vframes") or [])):
            _f3, _off3, _s3 = _r["vframes"][_k]
            _r["vframes"][_k] = [str(_openp), _off3, _s3]
        _open_cuts.append(_cn)
        _open_at = grid(_t + float(_r.get("vsec") or _r["sec"]))
    if _bug_from is not None and _cn == _bug_from and _bug_at is None:
        _bug_at = round(_t, 3)
    _t = grid(_t + float(_r.get("vsec") or _r["sec"]))
if _open_cuts_n > 0:
    if not _open_cuts:
        sys.exit(f"❌ meta.openCuts={_open_cuts_n} 인데 갈아 끼운 컷이 0개다 — "
                 f"대본의 첫 컷 번호를 확인해라")
    print(f"  \U0001f3ac 여는 구간 컷 {sorted(set(_open_cuts))} · {_open_at:.2f}초까지 "
          f"— 큰 손글씨 인용만 · 간판·자막 없음")
if _bug_from is not None:
    print(f"  \U0001f3ad 간판은 컷 {_bug_from}(첫 속마음)부터 — "
          + (f"{_bug_at:.2f}초" if _bug_at is not None else "그 컷을 못 찾았다"))
(d_ / ".open-at.json").write_text(json.dumps(
    {"openCuts": _open_cuts_n, "openCutNs": sorted(set(_open_cuts)),
     "openAt": round(_open_at, 3),
     "bugFromCut": _bug_from, "bugAt": _bug_at,
     "note": "합성 직후(머리 前) 타임라인 · 인용이 끝나는 시각과 간판이 서는 시각"},
    ensure_ascii=False))

# 착지 · CTA — 목소리가 없는 정지 카드
for name, key in (("land", "landSec"), ("cta", None)):
    p = d_ / "frames" / f"f-{name}.png"
    if not p.exists():
        continue
    # 🔴 **CTA 는 4초다** (2026-09-22 사장님 「cta는 4초동안있도록하자」 · ADR-0032 ④ 의 2.5 를 갈음).
    #    엔드카드에서 밀리가 손을 흔들고 저장·공유·팔로우를 읽을 시간이 2.5초로는 모자랐다.
    #    🔴 소급 없음 — 재고 편의 storyboard 에 적힌 값이 우선이고, 기본값만 4.0 이다.
    sec = float(sb["meta"].get("landSec", 2.5)) if key else float(sb.get("cta", {}).get("sec", 4.0))
    _voice = ""
    # 🔴 **엔드카드의 밀리는 손을 흔든다** (2026-09-20 사장님 지시 · ADR-0442 D2 를 영상으로).
    #    「cta에서 밀리 사진이 정지된 게 아니라 영상으로 손 흔드는 걸 원하는 건데」.
    #    새 갈래를 안 만든다 — 아래 «카드» 갈래는 `bg` 가 mp4 면 이미 `-stream_loop` 로
    #    영상을 깐다(흉상 갈래가 쓰는 길 · ADR-0343 D5). `wave-endcard.py` 가 ①손 흔드는
    #    클립을 아트 박스 자리에 앉힌 1080x1920 영상을 굽고 ②`f-cta.png` 의 그 자리를
    #    둥근 모서리째 뚫어 둔다. 그래서 여기서는 **파일이 있으면 깔기만** 한다.
    #    🔴 파일이 없으면 옛 동작 그대로(정지 그림)다 — 재고 편은 한 프레임도 안 바뀐다.
    #    🔴 배선·스크립트는 `claude/performance-review-system-upgrade-0wyc7e` 에서 이식했다
    #    (먼저 심은 쪽을 살린다 · CLAUDE.md §커밋 위생 5). 그 브랜치가 머지되면 같은 코드다.
    _wave = d_ / "frames" / "_cta-wave-bg.mp4"
    rows.append({"kind": "card", "clip": "", "frame": str(p), "voice": _voice, "sec": round(sec, 3),
                 "bg": str(_wave) if (name == "cta" and _wave.exists()) else ""})

# 🔴 컷마다 «그 컷의 줄들이 쓰는 총 길이»와 «각 줄의 시작 오프셋»을 채운다.
#    프레임 이름(f-{컷}-{줄})이 컷의 주소다 — rows 는 컷 경계를 안 들고 있다.
import re as _re
_byc = {}
for _r in rows:
    _m = _re.search(r"f-(\d+)-", str(_r.get("frame", "")))
    # 🔴 `scene` 만 본다. 연구 컷(rcard)은 클립이 있어도 **카드 판을 세우고** 클립을 안
    #    쓴다 — 여기 섞으면 아래 «클립이 짧다» 검사가 없는 죄로 편을 죽인다.
    if _m and _r.get("clip") and _r.get("kind") == "scene":
        _byc.setdefault(_m.group(1), []).append(_r)
# 🔴 **편에 따라 되감김이 더 나은 경우가 있다** (2026-08-28 사용자 판정).
#    또읽어줘 컷5(엄마가 놀라 돌아보는 컷)는 이어 붙이는 쪽이 맞았지만, 안가면안돼는
#    「오히려 더 이상해져서」 옛 동작을 유지하기로 했다. 편마다 컷 길이·움직임 배치가
#    달라 한쪽이 항상 옳지 않다 — **기본은 이어 붙이기**(새 동작)이고,
#    `meta.lineClip: "tail"` 이면 줄마다 클립 꼬리를 다시 쓴다(옛 동작).
#    🔴 **컷 단위가 먼저다** (`cuts[].lineClip`). 또읽어줘 컷9 는 이어 붙이자 아이 옷이
#    바뀌는 게 드러났다(앞부분 노란 우비+빨간 장화 → 뒤 잠옷). 되감기면 앞 절반이 안
#    보여서 그 어긋남이 가려진다 — 사용자 판정: 「빨강 장화 입은 부분 안 보이도록
#    여기서는 되감기 허용할게」. 컷5(이어 붙이는 쪽이 나은 컷)는 그대로 둔다.
_flow = str((sb.get("meta") or {}).get("lineClip") or "").strip()
_cut_flow = {str(c.get("n")): str(c.get("lineClip") or "").strip()
             for c in sb.get("cuts", [])}
# 🔴 **클립이 컷보다 짧으면 여기서 죽는다** (2026-08-28 · ADR-0132).
#    왜 하드 실패인가: 다줄 컷에서 클립이 모자라면 둘째 줄부터 `-ss` 가 안 잡혀 **영상
#    조각이 `-t` 보다 짧게** 나온다. 소리는 따로 정확히 채워지므로 그 뒤 편 전체가
#    **점점** 어긋나고, 맨 끝에서 `-shortest` 가 착지·CTA 를 조용히 잘라낸다.
#    🔴 `tpad`·정지 프레임으로 메우는 길은 **이미 폐기됐다** — [ADR-0032](
#    ../docs/decisions/0032-reel-runtime-budget-measured-on-mp4.md) ③ 이 실측으로 닫았다
#    (그 보정 때문에 편의 절반 안팎이 정지 화면이었다). 그래서 조용히 때우지 않고 멈춘다.
#    👉 «사는 초 = 쓰는 초» 가 계약이다 — `plan-clips.py` 가 컷마다 필요한 초를 재서
#       Kling 에 딱 그만큼만 산다. 여기서 걸린다는 건 그 계약이 깨졌다는 뜻이다.
#    허용치는 3프레임(0.1초)이다 — 아래 «조각 길이가 계약이다» 검사와 **같은 문턱**이라
#    여기서 통과한 것이 거기서 죽는 일이 없다.
_SHORT_TOL = 3 / FPS
_short = []
for _cn, _rs in sorted(_byc.items(), key=lambda kv: int(kv[0])):
    _f = _cut_flow.get(_cn) or _flow          # 컷이 안 적었으면 편의 값
    _tail = float(_rs[0].get("clipTail") or 0)
    _clen = dur(_rs[0]["clip"])
    if _tail > 0:
        _need, _why = _tail, f"clipTail {_tail:g}초"          # 꼬리만 떼어 늘인다
    elif _f == "tail":
        _need, _why = max(float(x["sec"]) for x in _rs), "가장 긴 줄(되감기 흐름)"
    else:
        _need, _why = sum(float(x["sec"]) for x in _rs), f"{len(_rs)}줄이 이어 붙는다"
    if _clen + _SHORT_TOL < _need:
        _short.append((int(_cn), _clen, _need, _why))
    if _f == "tail":
        continue                              # 옛 동작 — 줄마다 클립 꼬리를 다시 쓴다
    _tot = sum(float(x["sec"]) for x in _rs)
    _acc = 0.0
    for x in _rs:
        x["cutSpan"] = round(_tot, 3)
        x["cutOff"] = round(_acc, 3)
        _acc += float(x["sec"])

if _short:
    print("❌ 클립이 컷보다 짧습니다 — 자막이 음성보다 밀리고 착지·CTA 가 잘립니다",
          file=sys.stderr)
    for _n, _clen, _need, _why in _short:
        print(f"   · 컷{_n}: 클립 {_clen:.2f}초 < 필요 {_need:.2f}초 "
              f"(부족 {_need - _clen:.2f}초 · {_why})", file=sys.stderr)
    print("   👉 고칠 곳은 둘입니다 (정지 프레임으로 메우지 않습니다 — ADR-0032 ③):",
          file=sys.stderr)
    print("      ① 자막을 줄여 컷을 짧게 하고 `fit-to-voice.py` 를 다시 돌린다",
          file=sys.stderr)
    print("      ② 클립을 필요한 초로 다시 굽는다 — `plan-clips.py` 가 컷마다 필요한 "
          "초를 재서 그만큼만 산다", file=sys.stderr)
    sys.exit(1)

(w / "rows.json").write_text(json.dumps(rows, ensure_ascii=False, indent=1))
# 🔴 **장면 컷이 하나도 안 빠졌나** (2026-09-05 · ADR-0331). 위 갈래를 넣었어도, 다음에
#    누가 조각 만드는 자리를 손대면 컷이 또 조용히 사라질 수 있다 — 그때 터지는 곳이
#    없으면 «짧아진 완성본»을 아무도 못 본다(실측으로 그렇게 두 편이 나갔다).
#    프레임 이름이 컷의 주소이므로 여기서 대조한다.
_want_cuts = {str(c["n"]) for c in sb["cuts"] if c.get("kind") != "cta"}
_got_cuts = {m.group(1) for m in (_re.search(r"f-(\d+)-", str(r.get("frame", "")))
                                  for r in rows) if m}
_lost = sorted(_want_cuts - _got_cuts, key=int)
if _lost:
    sys.exit(f"❌ 컷 {', '.join(_lost)} 이 완성본에 한 조각도 안 들어간다 — 대본에는 있는데 "
             f"조각이 안 만들어졌다. 자막이 없는 컷이면 `cuts[].sec` 이 비었는지 보라 "
             f"(ADR-0331). 🔴 이대로 나가면 «짧아진 편»이 조용히 발행된다")

print(f"▶ 조각 {len(rows)}개 · 총 {sum(r['sec'] for r in rows):.1f}초")
if _refit:
    print(f"  · voSec 이 없어 컷 {', '.join(_refit)} 은 음성을 다시 쟀습니다 "
          f"(fit-to-voice.slot_seconds) — 대본이 최신이면 `fit-to-voice.py` 를 먼저 돌리세요")
PY

N=$(python3 -c "import json;print(len(json.load(open('$W/rows.json'))))")
# 🔴 썸네일 띠를 얹는 프레임 수 (30fps · 0.4초). v1 THUMB_FRAMES 와 **같은 값이어야 한다** —
#    갈리면 편마다 썸네일 오프셋이 달라진다(publish-buffer 는 BUFFER_THUMBNAIL_MS=200 고정).
THUMB_FRAMES=12
# 🔴 **`LT_CLIP_PUSH` — 클립에만 거는 아주 느린 카메라 밀기** (2026-08-27 사용자 비교 요청).
#    왜 클립에만 거나: 제목 띠·자막은 **뒤에** 얹히므로 여기서 밀어도 글자는 안 움직인다.
#    합성본 전체에 걸면 띠까지 같이 커져서 규격이 무너진다(띠 481px 이 계약이다).
#    값은 «구간 전체에 걸친 배율»이다 — 0.02 면 2% 커진다. 기본 0 = 안 건다.
#    ⚠️ 이 편 사용자는 정지 이미지 편에서 「모션이 어지럽다」로 한 번 반려했다 —
#    클립은 이미 움직이므로 다른 자리지만, 값을 올릴 때 그 이력을 본다.
PUSH="${LT_CLIP_PUSH:-0}"
# 🔴 움직임 측정에는 **numpy/PIL 있는 파이썬**이 필요하다. 기본 python3 에는 없어서
#    처음 판에서 측정이 조용히 «0» 으로 떨어졌다 — 안 터지고 기능만 죽는 그 자리다
#    (CLAUDE.md §9). 못 찾으면 측정을 건너뛰되 **말은 한다.**
MPY=""
for _c in ~/opt/anaconda3/bin/python3 /opt/homebrew/bin/python3 python3; do
  command -v "$_c" >/dev/null 2>&1 || [ -x "$_c" ] || continue
  "$_c" -c 'import numpy, PIL' >/dev/null 2>&1 && { MPY="$_c"; break; }
done
[ -n "$MPY" ] || echo "  ⚠️ numpy/PIL 파이썬이 없어 «정지 클립» 측정을 건너뜁니다"
# 🔴 **대본이 스위치다 — 파일이 아니다** (2026-08-27 실측). 전에는 «f-ttlband.png 가
#    있으면 얹는다»였는데, `meta.thumbBand` 를 뺀 뒤에도 낡은 파일이 남아 첫 0.4초에
#    큰 띠가 얹혔다 — 사용자가 「띠가 켜졌다가 작아진다」로 잡았다. 파일 존재를
#    스위치로 쓰면 «지워야 산다»가 되고, 안 지워지는 날 조용히 틀린다.
WANT_TB=$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(1 if m.get('thumbBand') else 0)" "$DIR")

# 🔴 **극장 필터** — 「배경 필터도 어떻게 해야 더 극장 같나」 (2026-09-11 · ADR-0362).
#    비네트(가장자리를 눌러 시선을 가운데로) + 아주 옅은 필름 그레인.
#    🔴 **장면 층에만 건다.** 자막·간판(오버레이)은 그 뒤에 얹히므로 안 어두워지고
#    안 거칠어진다 — 읽히는 것과 «분위기»를 가른다. 통째로 걸면 좌상단 간판이
#    비네트에 먹히고 자막 글자에 그레인이 낀다.
#    🔴 **속마음극장 편에만 건다**(`meta.series`). 재고 편은 한 픽셀도 안 바뀐다.
#    편 단위로 끄려면 `meta.theater: false`, 세기는 `meta.theaterVig`(기본 0.26 · 0~1).
THEATERFC=$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
on = bool(str(m.get('series') or '').strip()) if m.get('theater') is None else bool(m.get('theater'))
if not on:
    print(''); raise SystemExit
v = float(m.get('theaterVig', 0.26))          # 0 = 없음 · 1 = 아주 강함
g = float(m.get('theaterGrain', 5))            # noise alls
# vignette 의 angle 은 «작을수록 강하다» — 0.26 → PI/4.4 쯤
import math
ang = math.pi / (5.0 - 1.6 * max(0.0, min(1.0, v)))
print(',vignette=angle=%.4f:mode=forward,noise=alls=%d:allf=t+u' % (ang, int(round(g))))" "$DIR")
[ -n "$THEATERFC" ] && echo "  🎭 극장 필터 — 비네트 + 그레인 (장면 층만)"

# 🔴 **자막 등장** — 아래에서 떠오르며 나타난다 (2026-09-11 사용자 택1 · ADR-0362).
#    자막은 지금까지 «툭» 하고 그 자리에 있었다. 0.14초 동안 22px 올라오며 알파가
#    0→1 이 되면 눈이 «새 줄이 왔다»를 먼저 알아채고 그다음 읽는다.
#    🔴 **프레임을 다시 안 굽는다** — 같은 PNG 를 합성에서 두 층으로 갈라 쓴다:
#      y0~1299 = 간판·판 (그대로)   ·   y1300~1919 = 자막 (움직인다)
#    자르는 선 1300 은 실측이다 — 재고 네 편 전수로 «1300 을 가로지르는 덩어리»가
#    0개였다(두 줄 자막이 제일 위까지 와도 y1349 다). 흉상·연구 카드 컷은 애초에
#    이 갈래를 안 탄다(아래 rcard/bust 분기).
#    끄려면 `meta.capPop: false`, 시간은 `meta.capPopSec`(기본 0.14).
CAPSPLIT=1300
# 🔴 **훅 박스 v2 — 영상이 화면을 다 안 쓴다** (2026-10-02 · ADR-0607).
#    `meta.layout: "hookbox-v2"` 인 편은 화면 맨 위 25.5% 가 **검은 훅 박스**이고 영상은
#    그 아래 74.5% 에만 산다. 프레임 PNG 는 **투명 오버레이**라 CSS 로는 이 자리를 못 만든다 —
#    클립을 1080x1430 으로 깔고 y=490 에 놓는 건 **여기서만** 할 수 있다.
#    🔴 **세로 기준점 75%** (2026-10-02 사장님 「영상 얼굴들 잘 보이게 위로 좀 옮기면서
#       대사와 제목 띠에 얼굴들이 안 가려지게」). 왜 75 인가 —
#       그림·클립은 **1920 화면에 자막이 y1446 에 온다는 전제**로 구도를 잡았다. 그런데 v2 는
#       같은 그림을 490px 아래로 밀므로 **얼굴이 통째로 294px 내려가** 자막 상자가 입·턱을 덮는다
#       (실측: 나못해 컷5 에서 「그냥 혼자 다 해내면,」 상자가 입을 가렸다).
#       기준점 1.0(=위를 490 다 버림)이면 **옛 자리로 정확히 돌아가지만** 클로즈업은 머리가 잘린다
#       (그 컷의 머리끝이 원본 y406 이라 490 선 위다). 0.75 = 367px 올림 — 294 를 넘겨 자막에서
#       떼어내면서 머리끝 위로 123px 을 남긴다. 그 밖의 예외는 컷별 `shiftY` 가 맡는다.
#    🔺 `shiftY` 는 그대로 산다. 다만 1920 이 아니라 **1430 칸 안에서** 민다.
V2LAYOUT=$(python3 -c "import json,sys
print('1' if (json.load(open(sys.argv[1]))['meta'].get('layout') or '')=='hookbox-v2' else '0')" \
  "$DIR/storyboard.json" 2>/dev/null || echo 0)
V2_H=1430     # 1920 - round(1920*0.255)  ← 정본은 brand/reel-frame.css 의 25.5%
V2_Y=490
# 🔴 **장면 칸 높이는 한 곳에서만 말한다** (2026-10-02 · 사장님 「좌우로 찌부되었잖아」).
#    연출 필터(`PUSHFC`·`PUNCHFC`)가 끝에 **`1920` 을 박아** 두고 있었다. v1 에선 장면 칸이
#    곧 화면이라 맞았는데, v2 는 장면 칸이 **1430** 이라 1430짜리 그림을 1920 으로
#    **세로로 1.343배 늘려** 내보냈다 — 눈에는 «좌우로 찌부»로 보인다.
#    🔴 실측(EP.27 컷3): 푸시 없이 영상 행 490~1919(1430) · 푸시 걸고 **0~1919(1920)**.
#    🔴 **왜 대사 컷에서만이었나** — 푸시는 「움직임이 적은 조각이 얼어붙지 않게」 자동으로
#       걸린다(아래 CUTPUSH). 대사 컷은 카메라가 서 있어 거의 전부 걸리고, 속마음(Kling)
#       컷은 카메라가 움직여 안 걸린다. 사장님이 「속마음 말고 대사 말할 때만」이라고
#       정확히 짚은 자리다. 나는 그걸 `v2Anchor` 문제로 읽고 컷마다 자르는 자리를 만졌다 —
#       **증상을 고치고 있었다.**
#    👉 그래서 숫자를 지우고 **변수 하나**로 만든다. 필터가 캔버스를 다시 말하지 않는다.
FRH=1920
[ "$V2LAYOUT" = "1" ] && FRH=$V2_H
CAPPOP=$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
on = bool(str(m.get('series') or '').strip()) if m.get('capPop') is None else bool(m.get('capPop'))
print(('%.3f' % max(0.0, float(m.get('capPopSec', 0.14)))) if on else '0')" "$DIR")
[ "$CAPPOP" != "0" ] && echo "  ⤴︎ 자막 등장 — 아래에서 ${CAPPOP}초 떠오름"

# 🔴 닫는 커튼 설정 — 에셋 자리와 길이. `prepend-cover.sh` 의 여는 커튼과 **같은 손잡이**
#    (`meta.series` + `meta.curtainSec`)를 쓴다. 여닫이가 따로 놀면 한쪽만 켜진 편이 난다.
CURTAIN_DIR="$ROOT/brand/assets/curtain"
# 🔴 **한마디가 없으면 닫는 커튼도 없다** (2026-10-07 사장님 「한마디가 없는 경우에는 커튼을 없애자」).
#    닫는 커튼은 ADR-0474 에서 «그 위에 엄마 한마디를 얹으려고» 생긴 막이다. 2026-10-02 에
#    한마디 카드를 화면에서 내리면서 막만 남았고, 남은 막은 본문과 CTA 사이의 0.6초 공백이 됐다.
#    👉 `meta.sayCard` 가 꺼져 있으면 닫는 커튼은 0 이다 — 본문이 끝나면 **바로 CTA**.
#    🔴 **소급 없음** (2026-10-07 이후 슬러그만) · 대본이 `curtainCloseSec` 을 **적어 두면 그 값이 이긴다**
#       (한마디 없이도 막을 쓰고 싶은 편의 문). 재고는 한 프레임도 안 바뀐다.
CURTAIN_CLOSE=$(python3 -c "import json,os,re,sys
from datetime import date
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
if not str(m.get('series') or '').strip(): print(0); raise SystemExit
if 'curtainCloseSec' not in m and not m.get('sayCard'):
    _d = re.match(r'(\d{4})-(\d{2})-(\d{2})-', os.path.basename(os.path.normpath(sys.argv[1])))
    if _d and date(*map(int, _d.groups())) >= date(2026, 10, 7):
        print(0); raise SystemExit
print(max(0.0, float(m.get('curtainCloseSec', m.get('curtainSec', 0.6)))))" "$DIR")
[ -f "$CURTAIN_DIR/halfL.png" ] || CURTAIN_CLOSE=0
# 🔴 **0초 커튼은 «안 그리는 것»이지 «0초짜리를 그리는 것»이 아니다** (2026-09-22 실측).
#    아래 커튼 필터는 `t/$CURTAIN_CLOSE` 로 진행도를 잰다 — 0 이면 **0으로 나눈다.**
#    `-loop 1 -t 0.0` 과 겹쳐 ffmpeg 이 **끝나지도 죽지도 않고 매달렸다**(38분 뒤 손으로
#    죽였다). 실패가 아니라 **정지**라 로그도 종료 코드도 안 남는다 — 사람이
#    「왜 아직도 합성 중이지」로만 알아챈다.
#    🔴 가드는 아래 `[ "${CURTAIN_CLOSE:-0}" != "0" ]` 로 **있었다.** 그런데 문자열
#    비교라 값이 `0.0` 이면 「0이 아니다」로 통과한다 — 안전한 척하는 가드다(CLAUDE.md §8).
#    🔴 어쩌다 0 이 되나: 위 길이 폴백이 `curtainCloseSec` 이 없으면 **여는 커튼값**
#    (`curtainSec`)을 물려받는다. S107 이후 머리 규격은 여는 커튼을 0 으로 끄므로,
#    날짜 없는 폴더(시트콤)에서 그걸 대본에 적는 순간 **닫는 커튼까지 0** 이 된다.
awk -v v="${CURTAIN_CLOSE:-0}" 'BEGIN{exit (v+0 > 0.01)?1:0}' && CURTAIN_CLOSE=0

# 🔴 **연출 손잡이 — 컷 펀치 · 낙차 플래시 · 간판 등장** (2026-09-22 · ADR-0478).
#    사장님 지시 「더 트렌디하게 예쁘게」. 셋 다 **기본이 꺼져 있다** — 재고 편은 한
#    프레임도 안 바뀐다. 켜는 것은 대본 한 줄(`meta.punch`·`meta.flashCut`·`meta.signDrop`)이다.
#    🔴 값이 작은 것은 실수가 아니다. 이 사용자는 「모션이 어지럽다」로 한 번 반려했다.
read -r PUNCH_AMT PUNCH_SEC FLASH_CUT FLASH_SEC SIGN_DROP <<EOF
$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
p=m.get('punch') or {}
print('%.3f' % max(0.0, min(0.20, float(p.get('amount', 0) or 0))),
      '%.3f' % max(0.05, min(1.0, float(p.get('sec', 0.22) or 0.22))),
      str(m.get('flashCut') or '-'),
      '%.3f' % max(0.02, min(0.30, float(m.get('flashSec', 0.10) or 0.10))),
      '%.3f' % max(0.0, min(0.60, float(m.get('signDrop', 0) or 0))))" "$DIR")
EOF
[ "$FLASH_CUT" = "-" ] && FLASH_CUT=""
if [ "${PUNCH_AMT:-0}" != "0.000" ]; then
  echo "  🎬 컷 펀치 $(python3 -c "print(f'{float(\"$PUNCH_AMT\")*100:.0f}%')") · ${PUNCH_SEC}초 — 컷 첫 줄에만"
fi
[ -n "$FLASH_CUT" ] && echo "  ⚡️ 낙차 플래시 — 컷 $FLASH_CUT 에 한 번 (${FLASH_SEC}초)"

# 🔴 **「이럴 땐, 이 한마디」 카드는 화면에서 내렸다** (2026-10-02 사장님 「엄마 말 한마디
#    없애자 그냥 커튼 닫히면 바로 CTA 나오게 하자」). ADR-0474 의 «닫힌 커튼 위 글자»
#    조항을 갈음한다 — 커튼이 닫히면 **바로 CTA** 다.
#    🔴 **`meta.parentLine` 자체는 안 지운다.** 그 값은 두 곳에서 더 일한다:
#      ⓐ 캡션의 💡 큰따옴표 줄이 여기서 자동으로 나온다 (`make-caption.py` · v7 정본)
#      ⓑ `check-storyboard` **S101** 의 면제 조건 — 「연구 선생님을 뺐고, **대신** 부모가
#         가져갈 한 줄이 있다」. 값을 지우면 세 편이 그대로 반려된다.
#    👉 그래서 지우는 것은 «화면에 얹는 일»뿐이고, 되살리는 길은 `meta.sayCard` 다.
SAY_TXT=$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(str(m.get('parentLine') or '').strip() if m.get('sayCard') else '')" "$DIR")
# 🔴 커튼이 없는 편에는 한마디를 얹을 자리가 없다 — 조용히 빠지지 않고 소리 내고 죽는다.
if [ -n "$SAY_TXT" ] && [ "${CURTAIN_CLOSE:-0}" = "0" ]; then
  echo "❌ meta.parentLine 이 있는데 닫는 커튼이 없다 (meta.series·curtainCloseSec 확인) — 한마디는 커튼 위에 선다" >&2
  exit 1
fi

# ── 조각마다 영상 한 토막 ─────────────────────────────────────────────────────
for i in $(seq 0 $((N - 1))); do
  # 🔴 **«컷의 주소»와 «얹는 그림»은 다른 칸이다** (2026-09-24 · ADR-0520).
  #    `FRAME` 은 주소다 — 아래에서 파일 이름(`f-{컷}-{줄}`)으로 컷 번호를 뽑아 립싱크·컷
  #    펀치·낙차 플래시를 건다. 여는 구간(`meta.openSec`)은 **얹는 그림만** 여는 판으로
  #    바꾸므로, 그 자리를 `OVFRAME` 이 따로 든다(기본은 FRAME 과 같다).
  #    🔴 한 칸으로 두면 여는 컷의 CUTN 이 «open.png» 가 되어 립싱크가 조용히 꺼진다.
  read -r KIND CLIP FRAME OVFRAME SEC SHIFTY BARSIN CUTSPAN CUTOFF CLIPTAIL BGSS BG <<<"$(python3 -c "
import json;r=json.load(open('$W/rows.json'))[$i]
print(r['kind'], r['clip'] or '-', r['frame'], r.get('ovframe') or r['frame'], r['sec'], r.get('shiftY') or 0,
      1 if r.get('barsIn') else 0, r.get('cutSpan') or 0, r.get('cutOff') or 0,
      r.get('clipTail') or 0, r.get('bgss') or 0, r.get('bg') or '-')")"
  [ "$BG" = "-" ] && BG=""
  VSKIP=$(python3 -c "import json;print(1 if json.load(open('$W/rows.json'))[$i].get('vskip') else 0)")
  if [ "$VSKIP" = "1" ]; then
    printf "  %s %s (컷 영상에 얹힘)\n" "$(printf %02d "$i")" "$KIND"; continue
  fi
  VNF=$(python3 -c "import json;r=json.load(open('$W/rows.json'))[$i];print(len(r.get('vframes') or []))")
  if [ "${VNF:-0}" -gt 1 ]; then
    SEC=$(python3 -c "import json;print(json.load(open('$W/rows.json'))[$i]['vsec'])")
  fi
  OUT="$W/seg-$(printf %02d "$i").mp4"
  # 🔴 **프레임 수를 못박는다** (2026-08-28 · ADR-0129). `-t $SEC` 만으로는 길이가 안
  #    맞는다 — **클립이 24fps 인데 출력은 30fps** 라 소스에서 읽히는 프레임 수가
  #    1/24 격자로 반올림되고, 30fps 로 펴면서 조각마다 반 프레임쯤 길어진다.
  #    소리는 정확한 초라서 그 차이가 그대로 쌓인다 — 실측 끝에서 **+0.37초**.
  #    출력 프레임 수를 직접 주면 조각 길이가 계약값과 1프레임도 안 어긋난다.
  NFR=$(python3 -c "print(max(1, round(float('$SEC')*30)))")
  # 🔴 장면 컷에 클립이 없으면 **소리 내고 죽는다** (2026-08-28 실측 · CLAUDE.md §9).
  #    전에는 조용히 검은 화면으로 넘어가 exit 0 이었다 — 두 편이 자막만 뜬 채 40초
  #    검정으로 나갔고 3점 표본에서야 잡혔다. gen-clips 는 cutN.raw.mp4 를 내므로
  #    자르기 전이면 clips/cutN.mp4 로 이어 두는 것까지가 클립 단계다.
  if [ "$KIND" = "scene" ] && [ "$CLIP" = "-" ]; then
    echo "❌ 조각 $i(scene) 에 클립이 없다 — clips/cut{n}.mp4 를 만들어라 (raw 를 자르거나 복사)" >&2
    exit 1
  fi
  # 🔴 이 조각이 **컷의 첫 줄**인가 (2026-09-22 · ADR-0478). 프레임 이름이 컷의 주소다
  #    (`f-{컷}-{줄}`) — 줄 0 이면 컷이 여기서 시작한다. 컷 펀치·낙차 플래시는 이 자리에만
  #    걸린다. 줄마다 걸면 한 컷 안에서 화면이 여러 번 튀어 «어지럽다»가 된다.
  CUTN=$(basename "$FRAME"); CUTN=${CUTN#f-}; CUTLINE=${CUTN#*-}; CUTLINE=${CUTLINE%%.*}; CUTN=${CUTN%%-*}
  CLIPWIN=$(python3 -c "
import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(str(m.get('clipWindow') or '').strip())" "$DIR")
  CUTSTART=0; [ "$CUTLINE" = "0" ] && CUTSTART=1
  # 🔴 **그 컷이 회상인가** — `cuts[].flashback`. 아래 FBFC 가 이 값으로 색을 뺀다.
  CUT_FLASHBACK=$(CUTN="$CUTN" DIR="$DIR" python3 -c "
import json,os,sys
try: d=json.load(open(os.environ['DIR']+'/storyboard.json',encoding='utf-8'))
except Exception: print(0); raise SystemExit
for c in d.get('cuts') or []:
    if str(c.get('n')) == os.environ['CUTN']:
        print(1 if c.get('flashback') else 0); raise SystemExit
print(0)" 2>/dev/null || echo 0)
  if [ "$KIND" = "scene" ] && [ "$CLIP" != "-" ]; then
    # 🔴 클립에서 SEC 만큼 떼어 쓴다 — **어디서 뜰지는 아래에서 «재서» 고른다.**
    #    (이 줄은 2026-09-22 까지 「움직임이 뒤에 몰려 있다」였다. 실측으로 틀린 게
    #     드러났다 — Kling 3.0 은 동작을 마치고 가라앉으며 끝난다.)
    # 🔴 `cuts[].shiftY` — 그 컷만 화면을 **아래로** 민다 (2026-08-25).
    #    제목 띠가 커지면서(ADR-0049 · y0~495) 어른 얼굴 윗부분이 띠에 잘리는 컷이 생겼다.
    #    위 495px 는 띠가 불투명하게 덮으므로 그만큼 밀어도 **보이는 손실이 없다** —
    #    잘리는 건 아래쪽이고, 그 자리는 대개 가구·바닥이다.
    #    🔴 클립을 다시 굽지 않고 합성에서 푼다(0원). 재생성은 프레이밍 자체가
    #    틀렸을 때만 한다.
    CLEN=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$CLIP")
    # 컷의 창 = 클립 끝에서 «컷 전체»만큼 (끝이 클립 끝에 붙는다 — «사건 후» 프레임이
    # 컷의 마지막이어야 한다는 규약 그대로). 그 안에서 이 줄의 자리로 이어 간다.
    # 🔴 **고정소수점으로 찍는다 — `print(float)` 은 아주 작은 값을 «8e-06» 으로 쓴다**
    #    (2026-09-21 실측 · ffmpeg 8.1.2). `-ss 8.000000000008e-06` 에 ffmpeg 이
    #    「Invalid duration for option ss」로 죽는다 — 과학적 표기를 안 받는다.
    #    이 자리는 «클립 길이 − 컷 길이»라, 클립이 컷에 **딱 맞게 잘려 있으면**(묶음
    #    클립을 `gen-clips` 가 컷 자리대로 잘라 놓은 편이 그렇다) 0 에 아주 가까운
    #    값이 나온다. 즉 **잘 만들어진 편일수록** 이 버그를 밟는다.
    #    실측: 왜다글자야 컷1(클립 0.833008초 · 컷 0.833초)에서 합성이 rc=234 로 죽었다.
    # 🔴 **«움직임이 뒤에 몰려 있다»는 틀렸다** (2026-09-22 실측 · Kling 3.0).
    #    바로 위 주석이 그렇게 적혀 있었는데, 같은 클립을 0.8초씩 끊어 재니 반대였다:
    #        0~0.8초 0.695 · 0.8~1.6초 **1.032** · 1.6~2.4초 0.982 · 2.2~3.0초 **0.442**
    #    끝이 가운데의 **절반 이하**다 — Kling 은 동작을 마치고 **가라앉으며** 끝낸다.
    #    그래서 창을 끝에 붙이면 짧은 컷일수록 «제일 죽은 구간»만 쓴다. 실측으로도
    #    같은 0.9초를 끝에서 뜨면 0.316, 가운데서 뜨면 0.588 — **86% 차이**다.
    #    EP.22~ 세션이 「줄0 은 전부 끝에서 멈추고 줄1 은 안 멈춘다」로 먼저 잡아 줬고,
    #    그쪽 편들은 클립 여유가 +1.87초나 되는 컷도 0.40초 멈췄다(«클립이 짧아서»가 아니다).
    #
    #    👉 **가정하지 말고 잰다.** 후보 창 다섯 개의 평균 프레임 변화량을 재서 제일
    #       움직이는 자리를 고른다. 모델이 바뀌어도 이 배선은 안 낡는다.
    #    🔴 `meta.clipWindow: "end"` 를 적으면 옛 동작(끝에 붙이기)으로 돌아간다 —
    #       승인된 재고를 그대로 다시 구워야 할 때의 출구다.
    # 🔴 **소리 내어 말하는 컷은 «입»부터 맞춘다** (2026-09-22 사장님 · 「손만 말고 입모양
    #    맞추기로 했잖아 … 해결이 안 됐네」). 클립은 «--sound on» 으로 구워서 **Kling 이 제
    #    소리에 맞춰 입을 움직인다** — 그 소리는 화면에 안 나가고 우리 TTS 가 얹힌다.
    #    그런데 창을 «제일 움직이는 자리»로만 고르면 **입이 우리 말보다 늦게 열린다.**
    #    실측(EP.14 컷2): 입 0.54초 · 우리 말 0.02초 → 0.52초 늦음 → 맞춘 뒤 **0.02초**.
    #    🔴 **자는 한 곳뿐이다** — `lipsync-align.py --print-ss` 가 그 자리를 정하고,
    #       `ship-check` 의 립싱크 게이트도 **같은 값**으로 판정한다. 두 곳에서 각각 재면
    #       조용히 갈린다(CLAUDE.md §9 — 이 레포가 여러 번 밟은 자리다).
    #    🔴 소리 내지 않는 컷(속마음 나레이션)은 이 길을 안 탄다 — 입이 닫혀 있는 게 맞다
    #       (ADR-0335). 클립에 소리가 없거나 못 재면 아래 «움직임 판정»으로 조용히 돌아간다.
    _LSSS=""
    if python3 -c "
import json, sys
try: _sb = json.load(open(sys.argv[1] + '/storyboard.json', encoding='utf-8'))
except Exception: raise SystemExit(1)
raise SystemExit(0 if any(str(c.get('n')) == sys.argv[2] and (c.get('voWho') or [])
                          for c in _sb.get('cuts', [])) else 1)" "$DIR" "$CUTN" 2>/dev/null; then
      _LSSS=$(python3 "$ROOT/scripts/lipsync-align.py" "$DIR" --cut "$CUTN" --print-ss 2>/dev/null || true)
    fi
    if [ -n "$_LSSS" ]; then
      printf "  👄 컷 %s 입모양 맞춤 — 창 %s초부터 (lipsync-align 이 잰 자리)\n" "$CUTN" "$_LSSS"
      SS=$(python3 -c "print('%.6f' % (float('$_LSSS') + float('$CUTOFF')))")
    else
    SS=$(CLEN="$CLEN" SPAN="${CUTSPAN:-$SEC}" SEC="$SEC" CUTOFF="$CUTOFF"          CLIP="$CLIP" MODE="$CLIPWIN" W="$W" I="$i" DIR="$DIR" CUTN="$CUTN" python3 -c "
import os, subprocess, json, math, array
CLEN=float(os.environ['CLEN']); SPAN=float(os.environ['SPAN'] or os.environ['SEC'])
CUTOFF=float(os.environ['CUTOFF']); CLIP=os.environ['CLIP']; MODE=os.environ['MODE']
room = CLEN - SPAN
if MODE == 'end' or room <= 0.05:
    print('%.6f' % max(0.0, room + CUTOFF)); raise SystemExit

# 🔴 **창은 «이어지게» 두되, 뒷부분까지 살아 있는 자리로 고른다** (2026-09-22 사장님 지적).
#    자막 줄마다 영상을 따로 잘라 이어 붙이므로, 한 컷의 창은 **줄들이 나눠 쓴다.**
#    창 «전체 평균»으로 고르면 앞 절반만 살아 있는 자리가 뽑혀서 **둘째 줄이 통째로
#    죽은 데로 떨어진다** — 사장님 말씀 「물 달라고 하면 하고 정지되고 엄마가 또 와
#    이렇게 다시 되고」가 그것이다. 실측(물줘 컷4): 줄0 끝 정지 0.00초 · 줄1 끝 **0.47초**.
#    🔴 **줄마다 따로 고르는 길은 안 쓴다** — 그러면 줄이 바뀔 때 클립의 다른 데서
#    가져와 «점프컷»이 된다(사장님 「다음 대사 나올 때 영상이 끊기게 연결된다」).
#    👉 창은 한 덩어리로 두고, **점수를 «제일 죽은 토막»으로 매긴다**(최소값 최대화).
#       그러면 앞뒤가 고르게 살아 있는 자리가 뽑히고, 이음매는 원본 그대로라 안 보인다.
CHUNK = 0.45
def score(ss):
    try:
        r = subprocess.run(['ffmpeg','-v','error','-ss','%.6f'%ss,'-t','%.3f'%SPAN,'-i',CLIP,
             '-vf','fps=12,scale=96:171,boxblur=1:1,signalstats,'
                   'metadata=print:key=lavfi.signalstats.YDIF:file=-','-f','null','-'],
            capture_output=True, text=True, timeout=90).stdout
        v=[float(l.strip().split('=')[-1]) for l in r.splitlines() if 'YDIF' in l]
    except Exception:
        return -1.0
    if not v:
        return -1.0
    k = max(2, int(CHUNK * 12))
    worst = 1.0
    for i in range(0, max(1, len(v) - k + 1), max(1, k // 2)):
        ch = v[i:i+k]
        if len(ch) < 2:
            continue
        worst = min(worst, sum(1 for x in ch if x >= 0.9) / len(ch))
    return worst
cands = [room * i / 6.0 for i in range(7)]
print('%.6f' % max(0.0, max(cands, key=score) + CUTOFF))")
    fi
    # 🔴 `clipTail` 이 있으면 **꼬리만 떼어 컷 길이가 찰 때까지 반복**한다 —
    #    앞부분(옷이 다른 구간)을 안 쓴다.
    #    🔴 처음 판은 «setpts» 로 **늘였다**. 사용자 반려(2026-08-29 「슬로우 모션 이상해,
    #    차라리 그냥 반복으로 바꾸자」) — 또읽어줘 컷9 는 1.0초를 2.31초로 폈으니
    #    **2.31배 슬로모**였다. 늘림비는 «꼬리가 짧을수록» 커지는데, 꼬리를 짧게 떼는
    #    이유가 바로 «쓸 수 있는 구간이 적어서»다. 즉 이 손잡이는 **제일 필요한 자리에서
    #    제일 이상해진다** — 늘림은 이 손잡이와 궁합이 안 맞는다.
    #    👉 꼬리를 파일로 떠서 `-stream_loop` 으로 반복한다. 재생 속도가 원본 그대로라
    #    움직임의 결이 안 변한다. 이음매(꼬리 끝→꼬리 처음)가 한 번 보이는 게 값이므로
    #    **꼬리는 쓸 수 있는 만큼 길게 잡는다**(이음매 수 = ceil(SEC/CLIPTAIL) − 1).
    LOOPIN=()
    if python3 -c "exit(0 if float('$CLIPTAIL') > 0 else 1)"; then
      SS=$(python3 -c "print('%.6f' % max(0.0, $CLEN - float('$CLIPTAIL')))")  # 위와 같은 이유로 고정소수점
      TAILMP4="$W/tail-$(printf %02d "$i").mp4"
      # 🔴 꼬리를 **30fps 로 정규화해서** 뜬다 — 클립이 24fps 라 그냥 이어 붙이면
      #    반복 경계마다 프레임 격자가 어긋난다(ADR-0129 와 같은 병).
      ffmpeg -y -v error -ss "$SS" -i "$CLIP" -an -r 30 \
             -c:v libx264 -crf 16 -pix_fmt yuv420p -preset veryfast "$TAILMP4"
      CLIP="$TAILMP4"; SS=0; LOOPIN=(-stream_loop -1)
      echo "  · 조각 $i: 클립 꼬리 ${CLIPTAIL}초를 ${SEC}초가 찰 때까지 반복합니다"
    fi
    # 🔴 **제목 띠가 머리를 깎으면 합성이 스스로 내린다** (2026-09-05 · ADR-0305).
    #    위 `cuts[].shiftY` 주석이 2026-08-25 부터 옳게 적혀 있었는데 **손으로 적는
    #    숫자**라 2026-08-24 이후 한 편도 안 적혔다 — 「적게 만들면 안 적는다」.
    #    실측(2026-09-05): 재고 15편 중 11편이 띠에 머리가 깎인 채 나갔고, 사용자가
    #    「얼굴이 잘리는 경우가 많아」로 잡았다.
    #    👉 대본이 값을 적었으면 그게 이긴다. 안 적었으면 **쓰는 창을 재서** 채운다.
    #    🔴 `--clip "$CLIP"` — clipTail 이면 CLIP 은 이미 임시 꼬리다. 원본을 재면
    #       화면에 안 나가는 구간을 재게 된다(ADR-0253 이 잡은 그 병).
    SHIFTY_SB="$SHIFTY"      # 대본이 적은 값 — v2 는 자동 내림 대신 «자르는 자리»를 옮긴다
    if [ "$SHIFTY" = "0" ]; then
      CUTN=$(basename "$FRAME"); CUTN=${CUTN#f-}; CUTN=${CUTN%%-*}
      AUTOSY=$(python3 "$ROOT/scripts/band-shift.py" "$DIR" --cut "$CUTN" \
                       --clip "$CLIP" --ss "$SS" --sec "$SEC" 2>/dev/null || echo 0)
      case "$AUTOSY" in ''|*[!0-9]*) AUTOSY=0 ;; esac   # 못 쟀으면 0 — «안 봤다»를 «없다»로 안 읽는다
      if [ "$AUTOSY" -gt 0 ]; then
        SHIFTY="$AUTOSY"
        echo "  · 조각 $i(컷$CUTN): 제목 띠가 머리를 깎아 ${SHIFTY}px 내립니다 (ADR-0305)"
        # 🔴 `[ … ] && echo` 로 쓰면 안 된다 — 이 파일은 `set -e` 라 조건이 거짓인
        #    **정상 경우마다** 목록의 종료 상태 1 로 합성이 죽는다.
        if [ "$AUTOSY" -gt 400 ]; then
          echo "    ⚠️ ${AUTOSY}px 는 큽니다 — 프레이밍 자체를 다시 보세요"
        fi
      fi
    fi
    # 🔴 **정지처럼 보이는 클립을 합성이 스스로 살린다** (2026-08-28 사용자 「"저기
    #    오솔길로 가자" 부분에서 아이가 멈춰 있는데 움직인 거 없나」 · ADR-0129).
    #    실측(또읽어줘 8컷, 4fps 프레임간 평균차): 컷4 **1.96** 으로 최저 —
    #    다른 컷은 2.4~7.7 이었다. 즉 «느낌»이 아니라 계기로도 제일 안 움직였다.
    #    🔴 재생성이 정답이지만 클립 1개가 7.5크레딧이고 잔액이 0.23 이었다. 그리고
    #    재생성해도 **다음 편에서 또 난다** — Kling 은 컷마다 움직임 양을 다시 굴린다.
    #    👉 우리가 쓰는 «그 구간»을 재서, 문턱 아래면 아주 느린 푸시인을 건다.
    #    전역 손잡이(LT_CLIP_PUSH)와 대본(cuts[].push)이 있으면 그쪽이 이긴다.
    #    ⚠️ 값은 일부러 작다(3.5%) — 이 사용자는 정지 이미지 편에서 「모션이 어지럽다」로
    #    한 번 반려했다. 목적은 «연출»이 아니라 «얼어붙지 않게» 하는 것이다.
    CUTPUSH="$PUSH"
    if python3 -c "exit(0 if float('$PUSH') <= 0 else 1)"; then
      CUTPUSH=$([ -n "$MPY" ] && W="$W" "$MPY" - "$CLIP" "$SS" "$SEC" "$DIR" "$i" <<'PYMOTION'
import json, subprocess, sys, glob, os, tempfile, re
clip, ss, sec, d, idx = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), sys.argv[4], int(sys.argv[5])
# 대본이 이 컷에 값을 적어 뒀으면 그게 이긴다
try:
    rows = json.load(open(f"{os.environ.get('W','')}/rows.json", encoding="utf-8"))
except Exception:
    rows = []
cutn = None
if idx < len(rows):
    m = re.search(r"f-(\d+)-", str(rows[idx].get("frame", "")))
    cutn = int(m.group(1)) if m else None
try:
    sb = json.load(open(f"{d}/storyboard.json", encoding="utf-8"))
    for c in sb.get("cuts", []):
        if c.get("n") == cutn and c.get("push") is not None:
            print(f"{float(c['push']):.4f}"); raise SystemExit
except SystemExit:
    raise
except Exception:
    pass
# 🔴 **«평균»으로 재면 멈춤이 안 잡힌다** (2026-09-22 사장님 지적 · 실측).
#    옛 판은 프레임 차이의 **평균**이 2.2 밑일 때만 밀었다. 그런데 Kling 클립은
#    «대부분 얼어 있다가 가끔 확 움직이는» 꼴이라 평균이 문턱을 넘는다 —
#    실측: EP.14 컷1 은 프레임의 **82%가 정지**인데 평균이 2.2 를 넘어 밀기가 안 걸렸다.
#    사장님이 보시는 것은 평균이 아니라 **멈춰 있는 그 1.4초**다.
#    👉 **정지 프레임 «비율»과 «최장 연속»으로 판정한다.** 둘 중 하나만 걸려도 민다.
#    ⚠️ 값은 일부러 작다(3.5%) — 목적은 «연출»이 아니라 «얼어붙지 않게» 하는 것이다.
# 🔴 **성기게 재면 멈춤이 안 보인다** (2026-09-22 두 번째 실측). 위 판정을 비율·연속으로
#    바꾸고도 안 걸렸다 — `fps=4` 로 떠서 0.9초 창의 **비교가 3개뿐**이었기 때문이다.
#    0.5초 멈춤을 3개로는 못 잡는다. 초당 12장으로 뜨고 흐림을 걸어(그레인 제거) 다시 쟀다:
#        컷1 정지 60% · 최장 0.50초   컷2 48% · 0.67초   컷5(다가가는 컷) **0% · 0.00초**
#    문턱은 그 실측에서 나왔다.
SAMPLE_FPS = 12                          # 초당 이만큼 떠서 본다 (옛 판 4 → 0.5초를 못 봄)
STILL, PUSH_FOR_STILL = 2.2, 0.035      # 평균 문턱(옛 판 · 남겨 둔다)·기본 밀기
FRAME_STILL = 0.9                        # 프레임 하나가 «안 움직였다»고 볼 차이 (12fps 기준)
STILL_RATIO = 0.35                       # 정지 프레임이 이 비율을 넘으면 민다
STILL_RUN_SEC = 0.3                      # 또는 이만큼 연속으로 멈추면 민다
try:
    import numpy as np
    from PIL import Image
except Exception:
    print("0"); raise SystemExit
with tempfile.TemporaryDirectory() as td:
    subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{ss:.3f}", "-t", f"{sec:.3f}",
                    "-i", clip, "-vf", f"fps={SAMPLE_FPS},scale=160:-2,boxblur=1:1",
                    f"{td}/%03d.png"], check=True)
    fs = sorted(glob.glob(f"{td}/*.png"))
    if len(fs) < 3:
        print("0"); raise SystemExit
    a = [np.asarray(Image.open(f).convert("L"), dtype=float) for f in fs]
    diffs = [float(np.abs(a[i] - a[i - 1]).mean()) for i in range(1, len(a))]
    mv = float(np.mean(diffs))
    # 한 칸이 1/SAMPLE_FPS 초다
    still = [d < FRAME_STILL for d in diffs]
    ratio = sum(still) / len(still)
    run = cur = 0
    for x in still:
        cur = cur + 1 if x else 0
        run = max(run, cur)
    run_sec = run / float(SAMPLE_FPS)
print(f"{PUSH_FOR_STILL:.4f}"
      if (mv < STILL or ratio >= STILL_RATIO or run_sec >= STILL_RUN_SEC) else "0")
PYMOTION
)
      CUTPUSH="${CUTPUSH:-0}"
      if python3 -c "exit(0 if float('$CUTPUSH') > 0 else 1)"; then
        echo "  · 조각 $i: 움직임이 적어 푸시인 $(python3 -c "print(f'{float(\"$CUTPUSH\")*100:.1f}%')") 를 겁니다"
      fi
    fi
    # 🔴 **썸네일 띠** — 맨 앞 조각의 첫 THUMB_FRAMES 프레임에 «띠만 높인 같은 화면»을 얹는다.
    #    v1(compose-reel.sh)에 있던 걸 **v2 로 포팅**한다 (2026-08-27). 그 전까지 v2 로
    #    합성한 편은 `f-ttlband.png` 를 굽고도 아무도 안 얹어 **조용히 빠져 있었다** —
    #    렌더도 합성도 통과하고 산출물만 틀린 자리다(CLAUDE.md §9). 입 모션이 v2 로
    #    오면서 빠졌던 것과 같은 종류의 회귀다(위 주석 참조).
    #    0.4초인 이유: 1프레임(33ms)은 인스타 재인코딩이 놓친다(prepend-cover.sh 실측).
    # 밀기 — 2배로 키워 zoompan 을 돌리고 다시 1080x1920 으로 낸다(계단 방지)
    PUSHFC=""
    if python3 -c "exit(0 if float('$CUTPUSH') > 0 else 1)"; then
      # 🔴 **zoompan 을 쓰지 않는다** (2026-08-28 실측 · 사용자 「자막과 영상이 매핑이
      #    안 되는 경우가 있어」). zoompan 은 기본 25fps 로 **다시 타이밍을 잡는다** —
      #    30fps 소스 2.633초가 **2.466초**로 나왔다(6% 손실). 푸시가 걸린 컷마다 영상이
      #    짧아져 뒤가 통째로 앞당겨졌고, 자막(영상에 구워진다)이 음성과 어긋났다.
      #    `fps=30` 을 줘도 2.067초로 더 나빠졌다 — 이 필터는 길이를 보존하지 않는다.
      #    👉 **crop 으로 민다.** 프레임을 새로 만들지 않고 매 프레임을 잘라 들어가므로
      #    길이가 1프레임도 안 변한다(같은 조건 실측 2.633초 = 입력 그대로).
      PUSH_W2=2160; PUSH_H2=$((FRH * 2))
      PUSHFC=",scale=${PUSH_W2}:${PUSH_H2},crop=w='floor(${PUSH_W2}/(1+${CUTPUSH}*min(t/${SEC}\,1))/2)*2':h='floor(${PUSH_H2}/(1+${CUTPUSH}*min(t/${SEC}\,1))/2)*2':x='(in_w-out_w)/2':y='(in_h-out_h)/2',scale=1080:${FRH},setsar=1"
    fi
    # 🔴 **컷 펀치 — 컷이 바뀌는 순간에만 살짝 밀려 들어온다** (2026-09-22 · ADR-0478).
    #    사장님 지시: 「더 트렌디하게 예쁘게」. 지금 컷 경계는 전환이 아니라 **끊김**이다 —
    #    아무 일도 없이 화면만 바뀐다.
    #    🔴 **일부러 작다.** 이 사용자는 정지 이미지 편에서 「모션이 어지럽다」로 반려한 적이
    #    있다(위 CUTPUSH 주석). 그래서 ⓐ컷의 **첫 줄에서만** ⓑ0.22초 안에 끝나고
    #    ⓒ5%만 민다. 줄마다 걸면 한 컷 안에서 화면이 여러 번 튄다.
    #    🔴 `crop` 으로 민다 — `zoompan` 은 길이를 안 보존한다(위 PUSHFC 주석의 그 사고).
    PUNCHFC=""
    # 🔴 **가드가 또 문자열 비교였다** (2026-09-22 · da3888a6 에서 같은 병을 고쳐 놓고
    #    바로 다음 커밋에서 새로 만들었다). `PUNCH_AMT` 는 `'%.3f'` 로 찍혀서 꺼져 있을 때
    #    **"0.000"** 인데, `!= "0"` 은 그걸 「0이 아니다」로 읽는다 — **손잡이를 껐는데
    #    zoompan 이 모든 컷 첫 줄에 걸렸다.**
    #    🔴 그게 오늘의 「대사 중간에 영상이 멈춘다」의 실체다. 이분 탐색으로 찍었다:
    #        9fdd0475 0.27초 · 07b0f3cf 0.27초 · da3888a6 0.27초 · **99c9c036 1.30초**
    #    같은 파일의 `PUSHFC` 주석이 「zoompan 은 타이밍을 다시 잡는다 — 쓰지 마라」고
    #    적어 두었는데, 그 경고를 옆에 두고 같은 필터를 켠 채로 내보냈다.
    #    🔴 그래서 숫자로 잰다 — 이 레포에서 **세 번째** 같은 사고다.
    if [ "$KIND" = "scene" ] && [ "$CUTSTART" = "1" ] \
       && awk -v v="${PUNCH_AMT:-0}" 'BEGIN{exit (v+0 > 0.001)?0:1}'; then
      # 🔴 **`crop` 은 시간 표현식을 못 받는다** (2026-09-22 실측). `crop` 의 `w`·`h` 는
      #    **설정할 때 한 번만** 계산되고 그 자리엔 `t` 가 없다 — ffmpeg 이
      #    「Error when evaluating the expression」로 죽는다(첫 판이 그렇게 죽었다).
      #    🔴 `zoompan` 을 **길이 보존 모드**로 쓴다: `d=1` 이면 입력 한 장이 출력 한 장이고,
      #    `fps=30`·`s=1080x1920` 을 박으면 이 필터가 타이밍을 다시 잡지 않는다.
      #    (위 PUSHFC 주석의 «zoompan 은 6% 짧아진다»는 **그 셋을 안 준** 경우다 — 실측으로
      #    2초 60프레임이 그대로 나오는 것을 확인했다.) 시간은 `on/30`(프레임 번호)으로 센다.
      PUNCHFC=",zoompan=z='1+${PUNCH_AMT}*max(0\,1-(on/30)/${PUNCH_SEC})':d=1:fps=30:s=1080x${FRH}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)',setsar=1"
    fi
    # 🔴 **낙차 플래시는 편에 한 번뿐이다** (ADR-0478). `meta.flashCut` 이 가리키는 컷의
    #    첫 줄에서만 흰빛이 한 번 스친다 — 「사실은」이 열리는 그 자리다. 컷마다 넣으면
    #    그게 곧 «어지럽다»이고, 한 번만 있으면 **그 컷이 이 편의 사건**이라고 말한다.
    # 🔴 **낙차 플래시는 껐다** (2026-09-23 사장님 「속마음 대사 나오는 장면 클립 나오기 전에
    #    flash 같은 화면 전환이 있는데 없애」). 켜려면 대본에 `meta.flashCut` 을 다시 적는다 —
    #    **기본은 없음**이고, 여덟 편의 대본에서도 그 칸을 지웠다.
    FLASHFC=""
    if [ "$KIND" = "scene" ] && [ -n "${FLASH_CUT:-}" ] && [ "$CUTSTART" = "1" ] \
       && [ "$CUTN" = "$FLASH_CUT" ]; then
      FLASHFC=",fade=t=in:st=0:d=${FLASH_SEC}:color=white"
    fi
    # 🔴 **회상 컷의 «생김새»는 합성이 준다** (2026-10-16 · ADR-0345 D3 이 미결로 적어 둔 빚).
    #    `docs/PRODUCTION.md` 는 「회상은 색을 빼고 가장자리를 흐리게」라고 규격을 적어 두고
    #    **「합성 처리는 미결 · 지금은 그림·클립의 톤만 바뀐다」**고 남겨 뒀다. 실측(EP.36 컷4):
    #    프롬프트에 「색을 빼고 가장자리를 흐려라」를 써도 **모델이 안 따른다** — 평범한
    #    따뜻한 실내로 나왔다. 글로 부탁하는 자리가 아니라 **필터로 주는 자리**다.
    # 🔴 왜 합성이 맞나: ① 결정적이다(모델 운에 안 맡긴다) ② 크레딧 0 ③ 한 번 심으면
    #    앞으로 모든 회상 컷이 같은 꼴이다 — 편마다 프롬프트로 빌면 편마다 다르게 나온다.
    # 🔺 세기는 «알아보되 거슬리지 않게»다 — 채도 **0.70** · 살짝 따뜻하게 · **약한** 비네트.
    # 🔴 **0.42 → 0.70 · 비네트 PI/4.4 → PI/6** (2026-10-21 사장님 「회상컷 너무 흐려 너무
    #    회상처럼 보여」 · 네 안을 눈으로 보고 B 를 고르셨다).
    #    왜 0.42 가 과했나 — **두 번 걸려 있었다.** 컷의 `scene` 지시문에도 「색을 빼고
    #    가장자리를 흐린다」가 적혀 있어서 **그림이 이미 바랜 채로 구워졌고**, 그 위에
    #    이 필터가 또 얹혔다. 위 문단이 「모델이 안 따른다」고 적은 것은 EP.36 컷4 한 장의
    #    실측이었는데, EP.37 컷4 에서는 **모델이 따랐다** — 한 장으로 「안 따른다」를
    #    규칙으로 세운 자리다(CLAUDE.md §9).
    #    👉 그래서 자는 둘 다 고친다: 필터는 여기서 0.70 으로 내리고, **지시문에서는
    #    색 얘기를 뺀다**(그림은 평소대로 또렷하게 · `docs/REEL-MASTER.md` 회상 줄).
    #    더 빼면 흑백처럼 읽혀 「옛날 일」이 아니라 「다른 영상」이 된다.
    FBFC=""
    if [ "$KIND" = "scene" ] && [ "${CUT_FLASHBACK:-0}" = "1" ]; then
      FBFC=",eq=saturation=0.70:contrast=0.99:brightness=0.01,colorbalance=rs=0.04:gs=0.015:bs=-0.035,vignette=angle=PI/6"
    fi
    # 자막 층을 갈라 «떠오르게» 한다 — 위 CAPPOP 문단. 0 이면 옛 한 층 그대로다.
    # 🔴 **한 컷은 한 영상이다** (2026-09-22 사장님). 같은 클립을 쓰는 줄들이 «조각»으로
    #    갈려 있어서, 줄이 바뀔 때마다 새로 seek·인코딩된 토막이 이어 붙었다 — 그 이음매가
    #    「대사 중간에 영상이 멈췄다 다시 움직인다」였다. 이제 줄이 여럿이면 영상은 하나로
    #    굽고 **자막 장만** 시간창(`enable=`)으로 얹는다. 대사가 «얹히기만» 한다.
    NFRIN=1
    if [ "${VNF:-1}" -gt 1 ]; then
      OVFC=$(W="$W" I="$i" CAPPOP="$CAPPOP" CAPSPLIT="$CAPSPLIT" python3 -c "
import json, os
r = json.load(open(os.environ['W'] + '/rows.json'))[int(os.environ['I'])]
fr = r['vframes']; pop = float(os.environ['CAPPOP']); sp = int(os.environ['CAPSPLIT'])
out = []
if pop > 0:
    # 윗층(간판·제목 띠)은 줄이 바뀌어도 **같은 그림**이라 한 번만 얹는다.
    # 🔴 이 자르기는 1080x1920 을 전제한다 — 그래서 «떠오름»을 켠 편에서만 쓴다.
    out.append('[1:v]crop=1080:%d:0:0[ftop]' % sp)
    out.append('[v][ftop]overlay=0:0:format=auto[oa0]')
    src = 'oa0'
    for k, (f, off, sec) in enumerate(fr):
        out.append(\"[%d:v]crop=1080:%d:0:%d,format=rgba,fade=t=in:st=%.3f:d=%s:alpha=1[fc%d]\"
                   % (k + 1, 1920 - sp, sp, off, os.environ['CAPPOP'], k))
        y = \"'%d+22*(1-min(1,max(0,t-%.3f)/%s))'\" % (sp, off, os.environ['CAPPOP'])
        # 🔴 **반닫힌 구간이다** (2026-09-23 · ship-check ③-3 이 잡았다). «between» 은
        #    **양끝을 포함**해서 맞닿은 두 창이 경계 프레임에 둘 다 참이 된다 — 자막 두 장이
        #    한 프레임에 겹쳐 거기만 1.1~1.5 어두워진다(번쩍임). 실측 물줘 9.43초 · 봐봐 9.47초.
        # 🔴 **끝을 «떠오름»만큼 늘린다 — 그 사이가 크로스페이드다** (2026-09-23).
        #    반닫힘으로 겹침은 없앴는데, 들어오는 줄의 알파가 0 에서 시작하니 경계 프레임에
        #    **글자가 한 장도 없는** 순간이 생겨 그 프레임이 도로 어두워졌다(자막은 밝다).
        #    나가는 줄을 그 램프 동안 남겨 두면 «둘 다 없음»도 «둘 다 꽉 참»도 아니게 된다.
        # 🔺 **«크로스페이드»를 시도했다가 걷었다** (2026-09-23 · 실물을 보고).
        #    나가는 줄을 «pop» 만큼 남겨 두면 «빈 프레임»은 없어진다 — 그런데 나가는 줄은
        #    **안 흐려진다**(fade 는 들어오는 쪽에만 걸려 있다). 그래서 3~4 프레임 동안
        #    두 문장이 **또렷하게 겹쳐** 읽을 수 없는 덩어리가 됐다. 실물 캡처로 확인했다.
        #    남은 «한 프레임 빔»은 33ms 짜리고, 들어오는 줄이 알파 0 에서 시작하는 한
        #    구조적으로 생긴다. 겹친 글자보다 이쪽이 훨씬 작은 값이다.
        out.append(\"[%s][fc%d]overlay=x=0:y=%s:eval=frame:format=auto:enable='gte(t,%.3f)*lt(t,%.3f)'[oa%d]\"
                   % (src, k, y, off, off + sec, k + 1))
        src = 'oa%d' % (k + 1)
else:
    # 🔴 떠오름이 꺼진 편은 **안 자른다** — 프레임을 통째로 시간창으로 얹는다.
    #    화면 규격을 가정하지 않으므로 어떤 크기에서도 돈다(짝 시험은 108x192 로 돈다).
    src = 'v'
    for k, (f, off, sec) in enumerate(fr):
        out.append(\"[%s][%d:v]overlay=0:0:format=auto:enable='gte(t,%.3f)*lt(t,%.3f)'[oa%d]\"
                   % (src, k + 1, off, off + sec, k + 1))
        src = 'oa%d' % (k + 1)
out.append('[%s]null[oa]' % src)
print(';'.join(out))")
      FRIN=()
      while IFS= read -r _f; do FRIN+=(-loop 1 -t "$SEC" -r 30 -i "$_f"); done < <(
        W="$W" I="$i" python3 -c "
import json, os
for f, _, _ in json.load(open(os.environ['W'] + '/rows.json'))[int(os.environ['I'])]['vframes']:
    print(f)")
      NFRIN=$VNF
    elif [ "$CAPPOP" != "0" ]; then
      OVFC="[1:v]crop=1080:$CAPSPLIT:0:0[ftop];[1:v]crop=1080:$((1920-CAPSPLIT)):0:$CAPSPLIT,format=rgba,fade=t=in:st=0:d=$CAPPOP:alpha=1[fcap];[v][ftop]overlay=0:0:format=auto[o1];[o1][fcap]overlay=x=0:y='$CAPSPLIT+22*(1-min(1,t/$CAPPOP))':eval=frame:format=auto[oa]"
      # 🔴 **자막이 떠오르려면 프레임 입력이 «흐르는 영상»이어야 한다** (2026-09-11 실측).
      #    `-i "$FRAME"` 은 PNG 한 장이라 **t=0 프레임 하나**만 낸다. 옛 한 층 합성에서는
      #    overlay 의 `eof_action=repeat` 이 그 한 장을 끝까지 되풀이해서 아무 문제가 없었다.
      #    그런데 `fade=t=in` 을 걸면 그 **유일한 프레임의 알파가 0** 이 되고, 되풀이되는 것도
      #    그 0짜리 프레임이라 **자막이 영상 내내 안 보인다.** 사용자가 첫 산출물에서 바로
      #    잡았다(「자막 안 나오던데」). 픽셀로 확인: 자막 자리 흰 화소 **0개**.
      #    🔴 합성은 성공으로 끝났고 조각 길이 계약도 통과했다 — CLAUDE.md §9 의 그 자리다.
      FRIN=(-loop 1 -t "$SEC" -r 30 -i "$OVFRAME")
    else
      OVFC="[v][1:v]overlay=0:0:format=auto[oa]"
      FRIN=(-i "$OVFRAME")
    fi
    # 🔴 `${TBIN[@]+...}` — macOS 기본 bash 3.2 는 **빈 배열 확장을 «미설정»으로 본다.**
    #    `set -u` 아래서 `"${TBIN[@]}"` 만 쓰면 첫 조각 다음에 곧바로 unbound variable 로
    #    죽는다(2026-08-27 실측 — 조각 01 에서 합성이 멈췄다).
    TBFC=";[oa]null[o]"
    TBIN=()
    if [ "$i" = "0" ] && [ "$WANT_TB" = "1" ] && [ -f "$DIR/frames/f-ttlband.png" ]; then
      TBIN=(-loop 1 -t "$SEC" -i "$DIR/frames/f-ttlband.png")
      # 🔴 입력 번호는 **자막 장 수 + 1** 이다(줄이 여럿이면 2 가 아니다).
      TBFC=";[oa][$((NFRIN + 1)):v]overlay=0:0:enable='lt(n,$THUMB_FRAMES)'[o]"
    fi
    # 🔴 **`shiftY` 는 위로도 민다** (2026-09-23 사장님 「밀리 얼굴이 너무 밑에 있다 —
    #    영상을 새로 굽는 게 아니라 얼굴이 더 위에 뜨도록」 · EP.18 컷5).
    #    그 컷은 Kling 이 얼굴을 낮게 잡아서 **자막 상자가 입을 덮었다.** 줌은 답이 아니었다 —
    #    머리가 이미 화면 폭의 87% 라 확대하면 머리카락이 좌우로 잘리고, 가운데 아래에 있는
    #    점은 확대해도 잘 안 올라간다(위로 1px 올리려면 확대로 5.7px 이 필요하다 · 실측).
    #    👉 **올리고 아래를 메운다.** 메우는 자리는 노란 우비·흐린 보도라 `fillborders=smear`
    #    한 줄이면 이음매가 안 보인다(180px 로 실물 확인).
    #    🔴 아래 «자동 내림»(ADR-0305)과 싸우지 않는다 — 그건 `shiftY` 가 0 일 때만 돈다.
    if [ "$SHIFTY" -lt 0 ]; then
      SHIFTFC="crop=1080:$((1920 + SHIFTY)):0:$((-SHIFTY)),pad=1080:1920:0:0,fillborders=bottom=$((-SHIFTY)):mode=smear"
    else
      # 🔴 **위에 생기는 빈 자리는 «검정»이 아니라 «번짐»이다** (2026-09-24).
      #    음수 방향은 처음부터 `fillborders=...:mode=smear` 로 메우고 있었는데 양수만
      #    단색이었다 — 300px 을 밀면 화면 위 15%가 검은 띠가 되고, 간판 바로 위라
      #    눈에 제일 먼저 들어온다. 번짐은 맨 윗줄 픽셀을 늘려 «벽이 이어진» 것처럼 보인다.
      SHIFTFC="pad=1080:$((1920+SHIFTY)):0:$SHIFTY,crop=1080:1920:0:0,fillborders=top=$SHIFTY:mode=smear"
    fi
    # 🔴 v2 는 1430 칸 · 그 밖은 1920 칸 (위 V2LAYOUT 주석)
    if [ "$V2LAYOUT" = "1" ]; then
      # 🔴 **자르는 자리를 정수리가 정한다** (2026-10-02 사장님 「엄마 어디가 대답할 때
      #    상단 띠에 얼굴이 가려진다」). 고정 0.75 는 클로즈업에서 머리를 깎는다.
      #    ADR-0305 의 자동 내림(`band-shift.py`)이 이미 **정수리를 재고 있다** — v2 에선
      #    그 답을 «내리기»가 아니라 **«위를 얼마나 버릴까»**로 쓴다. 내리면 위가 번짐으로
      #    메워지는데, 자르는 자리를 옮기면 **원래 있던 그림**이 그대로 들어온다.
      #      화면 y = 490 + (원본 y − 자르는 자리)
      #      정수리가 띠 아래로 30px 들어오려면  자르는 자리 ≤ 정수리 − 30
      #      그리고 얼굴을 자막에서 떼려면 자르는 자리는 **클수록** 좋다 → min(490, …)
      #    못 쟀으면 옛 값(367 = 0.75)으로 간다 — «안 봤다»를 «없다»로 안 읽는다.
      #    🔺 **자동은 아직 못 믿는다** — `band-shift.py` 의 정수리 검출은 밀리의 «밝은
      #       주황 곱슬»에 맞춰져 있어 어두운 실내(EP.25 식당)에선 한 컷도 안 잡힌다
      #       (실측: 세 편 14컷 전부 ⏭). 그래서 **대본이 적은 값이 먼저**고, 없으면
      #       정수리 기록, 그것도 없으면 0.75 다. 검출기를 v2 로 넓히는 건 따로 연다.
      V2OFF=$(CUTN="$CUTN" DIR="$DIR" python3 -c "
import json, os
D, n = os.environ['DIR'], os.environ['CUTN']
# ① 대본이 적은 값 — cuts[].v2Anchor (0~1). 사람이 일부러 정한 자리는 기계가 안 뒤집는다
try:
    sb = json.load(open(D + '/storyboard.json', encoding='utf-8'))
    for c in sb.get('cuts') or []:
        if str(c.get('n')) == n and c.get('v2Anchor') is not None:
            print(int(round(max(0.0, min(1.0, float(c['v2Anchor']))) * 490))); raise SystemExit
except SystemExit:
    raise
except Exception:
    pass
# ② 잰 정수리 — 화면 y = 490 + (원본 y − 자르는 자리). 띠 아래로 30px 들어오게
try:
    rec = json.load(open(D + '/clips/.band-shift.json', encoding='utf-8'))
    print(max(0, min(490, int(rec[n]['crown']) - 30))); raise SystemExit
except SystemExit:
    raise
except Exception:
    pass
print(490)" 2>/dev/null || echo 490)
      case "$V2OFF" in ''|*[!0-9]*) V2OFF=490 ;; esac
      [ "$V2OFF" = "490" ] || echo "  · 조각 $i(컷$CUTN): 정수리를 지키려고 위를 ${V2OFF}px 만 버립니다 (ADR-0305 · v2)"
      # 🔴 v2 는 자동 내림을 **안 쓴다** — 자르는 자리가 그 일을 한다. 대본이 손으로 적은
      #    값은 그대로 산다(사람이 일부러 민 자리는 기계가 뒤집지 않는다).
      SHIFTY="$SHIFTY_SB"
      if [ "$SHIFTY" -lt 0 ]; then
        V2SHIFT="crop=1080:$((V2_H + SHIFTY)):0:$((-SHIFTY)),pad=1080:$V2_H:0:0,fillborders=bottom=$((-SHIFTY)):mode=smear"
      else
        V2SHIFT="pad=1080:$((V2_H+SHIFTY)):0:$SHIFTY,crop=1080:$V2_H:0:0,fillborders=top=$SHIFTY:mode=smear"
      fi
      SCENEFC="[0:v]scale=1080:${V2_H}:force_original_aspect_ratio=increase,crop=1080:${V2_H}:(in_w-1080)/2:${V2OFF},setsar=1,${V2SHIFT},setsar=1${PUSHFC}${PUNCHFC}${FLASHFC}${FBFC}${THEATERFC},pad=1080:1920:0:${V2_Y}:color=0x121016,setsar=1"
      # 🔴 **마지막 pad 앞에서 캔버스가 1430 이 아니면 비율이 깨진 것이다** (2026-10-02).
      #    연출 필터가 끝에 제 캔버스를 다시 말하면(`scale=1080:1920`·`s=1080x1920`) 1430
      #    짜리 그림이 1920 으로 늘어난다 — 합성은 **성공하고** 그림만 찌그러진다
      #    (CLAUDE.md §9 「안 터지고 조용히 틀리는 자리」). 그래서 **숫자로** 센다:
      #    pad 앞 구간의 모든 `scale=1080:N`·`s=1080xN` 은 N = $V2_H 여야 한다.
      #    🔺 문자열 비교가 아니다 — 이 파일은 그 병을 세 번 앓았다(PUNCH_AMT 주석).
      V2BAD=$(SFC="${SCENEFC%%,pad=1080:1920*}" H="$V2_H" python3 -c "
import os, re
bad = [n for n in re.findall(r'(?:scale=1080:|s=1080x)(\d+)', os.environ['SFC'])
       if int(n) != int(os.environ['H'])]
print(' '.join(bad))")
      if [ -n "$V2BAD" ]; then
        echo "  ❌ v2 장면 캔버스가 틀렸습니다 — 조각 $i(컷$CUTN): ${V2BAD} (있어야 할 값 $V2_H)" >&2
        echo "     연출 필터(PUSHFC·PUNCHFC)가 \$FRH 가 아니라 숫자를 박았습니다." >&2
        exit 1
      fi
    else
      SCENEFC="[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,$SHIFTFC,setsar=1${PUSHFC}${PUNCHFC}${FLASHFC}${FBFC}${THEATERFC}"
    fi
    ffmpeg -y ${LOOPIN[@]+"${LOOPIN[@]}"} -ss "$SS" -t "$SEC" -i "$CLIP" "${FRIN[@]}" ${TBIN[@]+"${TBIN[@]}"} -filter_complex \
      "${SCENEFC}[v];$OVFC$TBFC" \
      -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -frames:v "$NFR" -preset veryfast "$OUT" >/dev/null 2>&1
    # 🔴 **조각 길이가 계약이다** (2026-08-28 신설). 자막은 이 영상에 구워져 있고 음성은
    #    따로 붙으므로, 조각이 기대 길이와 다르면 그 뒤 전부가 밀려 **자막↔음성이 어긋난다.**
    #    실제로 났다(zoompan 6% 손실). 안 터지고 조용히 틀리던 자리라 여기서 잡는다.
    GOT=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo 0)
    # 🔴 **프레임으로 잰다** — 30fps 에서 길이는 1/30(0.033초) 단위로 양자화된다.
    #    초로 ±2% 를 걸었더니 2.216초 기대에 2.266초(=68프레임)가 걸렸다 — 결함이 아니라
    #    반올림이다. 잡으려는 건 zoompan 이 낸 6%(5프레임 이상) 급 어긋남이다.
    python3 -c "
import sys
got, want = float('$GOT'), float('$SEC')
sys.exit(0 if abs(round(got*30) - round(want*30)) <= 3 else 1)" || {
      echo "❌ 조각 $i 길이가 어긋납니다: ${GOT}초 (기대 ${SEC}초) — 자막과 음성이 밀립니다" >&2
      exit 1; }
  else
    # 연구 카드·착지·CTA — 꽉 찬 판을 그대로 세운다
    # 🔴 **선생님 입 모션** (2026-08-22 사용자 지시 「입이 움직이는 것처럼 진짜 말하는 것처럼」).
    #    옛 `compose-reel.sh` 에 있던 기능인데 **v2 로 오면서 빠졌다** — 회귀다(2026-08-25 발견).
    #    `f-mouth-m1|m2.png` 는 선생님만 든 투명 프레임이라 얹으면 그 자리의 입만 바뀐다
    #    (같은 CSS 로 그렸으니 자리가 어긋날 수 없다).
    #    3단 순환: 다문(원본) → 반쯤(m1) → 활짝(m2) → 반쯤(m1). 한 바퀴 0.75초(옛 0.30 · 아래 P 주석).
    #    🔴 연구 컷에만 붙인다 — 말이 없는데 입이 움직이면 더 이상하다.
    M1="$DIR/frames/f-mouth-m1.png"; M2="$DIR/frames/f-mouth-m2.png"
    # 🔴 **막대가 차오른다** (2026-08-25 · ADR-0065). 첫 선명한 연구 컷 **첫 줄**의
    #    앞머리 0.36초 동안 채움 0.15 → 0.45 → 0.75 를 얹고 그 뒤는 기준 프레임(=100%)이다.
    #    `f-bars-*.png` 는 그 프레임을 채움만 바꿔 구운 **같은 화면**이라 다른 데가 안 튄다.
    #    🔴 입 모션보다 **먼저** 얹는다 — 순서를 바꾸면 막대 프레임이 입을 덮어
    #    앞머리 0.36초 동안 입이 멈춘다(그 자리가 말이 시작되는 자리다).
    B1="$DIR/frames/f-bars-1.png"; B2="$DIR/frames/f-bars-2.png"; B3="$DIR/frames/f-bars-3.png"
    BARSOK=0
    [ "$BARSIN" = "1" ] && [ -f "$B1" ] && [ -f "$B2" ] && [ -f "$B3" ] && BARSOK=1
    # 🔴 **판 없는 흉상 컷은 마지막 장면 그림을 밑에 깐다** (2026-09-07 · ADR-0343 D5).
    #    `rows[].bg` 가 있으면 그 그림을 클립과 같은 규격(increase+crop)으로 세우고 그 위에
    #    투명 프레임(흉상 + 자막)을 얹은 것이 기준층 [b] 다. 없으면 예전처럼 프레임 자체가
    #    판이다. 입 모션·막대는 그 위에 그대로 얹힌다 — 입력 번호가 하나 밀리므로 `O` 로 센다.
    #    🔴 그림이 빠지면 여기서 죽는다 — 검은 판 위에 선생님만 서는 건 «조용히 틀린» 산출물이다.
    BGIN=(); O=0
    BASEFC="[0:v]scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1[b];"
    if [ -n "$BG" ]; then
      [ -f "$BG" ] || { echo "❌ 조각 $i: 흉상 컷의 배경 그림이 없다: $BG" >&2; exit 1; }
      # 🔴 배경이 **클립**이면 `-loop 1`(정지 그림용)이 아니라 `-stream_loop` 다.
      #    `-loop 1` 을 mp4 에 주면 ffmpeg 이 첫 프레임만 되풀이해 정지 화면이 된다.
      case "$BG" in
        # 🔴 «본편 줄»은 되풀이가 아니라 **이어 보기**다 — 이 컷이 볼 자리에서 시작한다
        #    (2026-09-18 사장님 「반복 재생되는 배경인데 … 실제 영상 처음부터 쭉 이어서」).
        #    줄이 모자라면 `-stream_loop` 가 뒤를 채운다(편이 짧을 때의 안전망).
        *_bgstrip.mp4) BGIN=(-stream_loop -1 -ss "$BGSS" -t "$SEC" -i "$BG") ;;
        *.mp4) BGIN=(-stream_loop -1 -t "$SEC" -i "$BG") ;;
        *)     BGIN=(-loop 1 -t "$SEC" -i "$BG") ;;
      esac
      O=1
      # 극장 필터는 **그림 층**에만 — 흉상·자막(프레임)은 그 뒤에 얹히므로 안 먹는다
      BASEFC="[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1${THEATERFC}[bg];[bg][1:v]overlay=0:0:format=auto[b];"
    fi
    if [ "$KIND" = "rcard" ] && [ -f "$M1" ] && [ -f "$M2" ]; then
      # 🔴 한 바퀴 0.30 → 0.75초 (2026-09-13 사용자 「입 모양이 너무 빨리 바뀐다 · 2~3배 느리게」 · 2.5배).
      #    창은 바퀴의 1/4 씩: 다문 0~.1875 · 반쯤 .1875~.375 · 활짝 .375~.5625 · 반쯤 .5625~.75
      P=0.75
      if [ "$BARSOK" = "1" ]; then
        BIN="-loop 1 -t $SEC -i $B1 -loop 1 -t $SEC -i $B2 -loop 1 -t $SEC -i $B3"
        BFC="[b][$((4 + O)):v]overlay=0:0:enable='lt(t,0.12)'[bb1];\
[bb1][$((5 + O)):v]overlay=0:0:enable='between(t,0.12,0.24)'[bb2];\
[bb2][$((6 + O)):v]overlay=0:0:enable='between(t,0.24,0.36)'[bs];"
        BSRC="bs"
      else
        BIN=""; BFC=""; BSRC="b"
      fi
      # shellcheck disable=SC2086
      ffmpeg -y ${BGIN[@]+"${BGIN[@]}"} -loop 1 -t "$SEC" -i "$FRAME" -loop 1 -t "$SEC" -i "$M1" \
             -loop 1 -t "$SEC" -i "$M2" -loop 1 -t "$SEC" -i "$M1" $BIN -filter_complex \
        "${BASEFC}\
$BFC\
[$BSRC][$((1 + O)):v]overlay=0:0:enable='between(mod(t,$P),0.1875,0.375)'[m1];\
[m1][$((2 + O)):v]overlay=0:0:enable='between(mod(t,$P),0.375,0.5625)'[m2];\
[m2][$((3 + O)):v]overlay=0:0:enable='between(mod(t,$P),0.5625,0.75)'[o]" \
        -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -frames:v "$NFR" -preset veryfast "$OUT" >/dev/null 2>&1
    else
    # 🔴 **탭 물결** (2026-09-22 · ADR-0496). CTA 카드에서 칩 셋이 차례로 «눌린다».
    #    연구 컷 입모양이 쓰는 길 그대로다 — 같은 크기의 전체 프레임을 `enable=` 시간창으로
    #    겹친다. 물결은 칩 안에만 있으므로 카드는 한 픽셀도 안 흔들린다.
    #    🔴 밑에 깔린 손 흔드는 영상은 **끊기지 않는다** — 겹치는 장들도 아트 박스가
    #       뚫려 있어서 같은 자리가 계속 투명하다.
    _TAPD="$(dirname "$FRAME")"
    if [ "$KIND" = "card" ] && [ "$(basename "$FRAME")" = "f-cta.png" ] \
       && [ -f "$_TAPD/f-ctatap-1a.png" ]; then
      # 칩 하나당 0.30초(작게 .12 → 크게 .18), 칩 사이 0.22초 쉼. 첫 물결은 0.45초 뒤 —
      # 카드가 눈에 들어올 틈을 주고 나서 누른다(샘플도 카드가 먼저 선다).
      TAPFC=""; TAPIN=(); k=0
      for _n in 1 2 3; do
        for _st in a b; do
          TAPIN+=(-loop 1 -t "$SEC" -i "$_TAPD/f-ctatap-$_n$_st.png")
          _at=$(python3 -c "
n,st=int('$_n'),'$_st'
base=0.45+(n-1)*0.52
print('%.3f %.3f' % ((base,base+0.12) if st=='a' else (base+0.12,base+0.30)))")
          _a=${_at%% *}; _b=${_at##* }
          _src=$([ "$k" = 0 ] && echo "b" || echo "tp$k")
          k=$((k+1))
          TAPFC="$TAPFC[$_src][$((k + O)):v]overlay=0:0:enable='between(t,$_a,$_b)'[tp$k];"
        done
      done
      # shellcheck disable=SC2086
      ffmpeg -y ${BGIN[@]+"${BGIN[@]}"} -loop 1 -t "$SEC" -i "$FRAME" \
        ${TAPIN[@]+"${TAPIN[@]}"} -filter_complex \
        "${BASEFC}${TAPFC}[tp$k]null[o]" \
        -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -frames:v "$NFR" -preset veryfast "$OUT" >/dev/null 2>&1
      echo "    👆 탭 물결 3회"; : > "$W/f-cta-taps"
    else
    ffmpeg -y ${BGIN[@]+"${BGIN[@]}"} -loop 1 -t "$SEC" -i "$FRAME" -filter_complex \
      "${BASEFC}[b]null[o]" \
      -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -frames:v "$NFR" -preset veryfast "$OUT" >/dev/null 2>&1
    fi
    fi
  fi
  printf "  %s %s %.2fs\n" "$(printf %02d "$i")" "$KIND" "$SEC"
done

# ── 소리 — 줄마다 목소리 + 숨, 카드는 무음 ────────────────────────────────────
# 🔴 **한 클립 위의 자막 조각들은 소리를 «한 덩어리»로 잇는다** (2026-10-06 사장님 「같은 클립인데 대사가 다음
#    캡션으로 넘어갈 때 끊긴다 — 한 캡션일 때는 안 그랬다」 · ADR-0670 후속). 전에는 조각마다 `apad -t SEC` 로
#    **따로** 채우고 잘랐다 — SEC 는 1/30초 격자라 조각마다 최대 16ms 가 잘리거나 무음이 끼고, 자막이 한 줄씩
#    바뀌면서 그 경계가 말 한가운데로 들어와 «끊김»으로 들렸다. 👉 `vframes` 묶음(같은 클립의 연속 줄)은 조각
#    mp3 를 **그대로 이어 붙여** 묶음 길이(vsec)로 한 번만 채운다. 안쪽 경계는 사라진다. vskip 조각은 소리를 안 낸다.
for i in $(seq 0 $((N - 1))); do
  # 🔴 **`clipVoice` 컷은 클립의 소리 트랙을 그대로 쓴다** (2026-10-06 실측). 조각 mp3 를 이어 붙이면 조각마다
  #    인코더 패딩이 끼어 경계마다 밀린다 — 카시트 컷1 을 원본과 맞대니 상관 0.90 · 잔차 46% 였다. 조각은 자막
  #    자리(voSec)·받아쓰기 검사용이고, **나가는 소리는 cutN.mp4 의 그것**이다(조각이 거기서 떠진 것이라 같은 시간축).
  read -r VOICE SEC VSKIP NMEM <<<"$(python3 -c "
import json,re,os;rows=json.load(open('$W/rows.json'));r=rows[$i]
mem=0
if r.get('vframes'):
    j=$i+1
    while j<len(rows) and rows[j].get('vskip'): mem+=1; j+=1
voice=r['voice'] or '-'
m=re.search(r'f-(\d+)-0\.png$', str(r.get('frame','')))
if m and r.get('clip') and os.path.exists(r['clip']):
    try:
        sb=json.load(open(os.path.join('$DIR','storyboard.json'),encoding='utf-8'))
        c=next((x for x in sb.get('cuts') or [] if int(x.get('n',-1))==int(m.group(1))),None)
        if c and c.get('clipVoice'): voice=r['clip']; mem=0
    except Exception: pass
print(voice, r.get('vsec') if r.get('vframes') else r['sec'], 1 if r.get('vskip') else 0, mem)")"
  # 🔴 중간 산출은 **wav** 다. AAC 조각을 `-c copy` 로 이어 붙이면 프레임 경계 때문에
  #    무음 조각이 조용히 짧아진다 — 실측: 영상 27.7초인데 소리가 23.6초에서 끊겼고
  #    착지·CTA 5초가 통째로 무음이 됐다. wav 는 길이가 정확하고 마지막에 한 번만 인코딩한다.
  AOUT="$W/aud-$(printf %02d "$i").wav"
  if [ "$VSKIP" = "1" ]; then
    continue
  fi
  if [ "$VOICE" != "-" ] && [ "${NMEM:-0}" -gt 0 ]; then
    _AIN=(-i "$VOICE"); _NIN=1
    for _m in $(seq 1 "$NMEM"); do
      _MV="$(python3 -c "import json;print(json.load(open('$W/rows.json'))[$i+$_m]['voice'] or '-')")"
      [ "$_MV" = "-" ] && continue
      _AIN+=(-i "$_MV"); _NIN=$((_NIN + 1))
    done
    _ACAT="$(python3 -c "import sys;n=int(sys.argv[1]);print(''.join(f'[{k}:a]' for k in range(n))+f'concat=n={n}:v=0:a=1')" "$_NIN")"
    ffmpeg -y "${_AIN[@]}" -filter_complex "${_ACAT},aresample=44100,apad[a]" -map "[a]" -t "$SEC" -ac 1 -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  elif [ "$VOICE" != "-" ]; then
    ffmpeg -y -i "$VOICE" -af "aresample=44100,apad" -t "$SEC" -ac 1 -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  else
    ffmpeg -y -f lavfi -t "$SEC" -i anullsrc=r=44100:cl=mono -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  fi
done

# ── 🔴 닫는 커튼 — 선생님 말이 끝나면 막이 내린다 (2026-09-11 · ADR-0362) ──────
#    사용자 지시: 「연구선생님 말 끝나면 닫는 커튼 나와야 하고」.
#    자리는 **마지막 이야기 조각 뒤 · 카드(착지·CTA) 앞**이다 — 극이 끝나고 막이
#    내린 다음에 광고가 붙는 순서다. 카드 위에 커튼을 덮으면 CTA 를 가린다.
#    🔴 소리는 무음 조각으로 같이 늘린다 — 안 늘리면 영상만 길어져 **뒤가 통째로
#    밀린다**(위 «조각 길이가 계약이다» 와 같은 사고다).
CLOSE_AT=-1
if [ -n "${CURTAIN_DIR:-}" ] && [ "${CURTAIN_CLOSE:-0}" != "0" ]; then
  for i in $(seq 0 $((N - 1))); do
    _k=$(python3 -c "import json;print(json.load(open('$W/rows.json'))[$i].get('kind') or '')")
    [ "$_k" = "card" ] && { CLOSE_AT=$i; break; }
  done
  [ "$CLOSE_AT" = "-1" ] && CLOSE_AT=$N        # 카드가 없으면 맨 뒤
fi
if [ "$CLOSE_AT" != "-1" ]; then
  # 🔴 **병합된 줄은 영상 조각이 없다** — 뒤로 걸어가 실제로 있는 조각을 찾는다
  #    (2026-09-22 · 컷 영상 병합을 넣으면서 이 자리가 깨졌다: seg-06 이 없는데 찾았다).
  _prev=$((CLOSE_AT - 1))
  while [ "$_prev" -ge 0 ] && [ ! -f "$W/seg-$(printf %02d "$_prev").mp4" ]; do
    _prev=$((_prev - 1))
  done
  _src="$W/seg-$(printf %02d "$_prev").mp4"
  ffmpeg -y -v error -sseof -0.05 -i "$_src" -frames:v 1 "$W/close-last.png"
  # 🔴 「이럴 땐, 이 한마디」 — 커튼이 닫힌 **뒤** 그 위에 글자가 뜬다 (ADR-0474).
  #    조각을 하나 더 만들지 않고 이 조각을 늘린다. 커튼 애니메이션은 `min(1,t/CLOSE)`
  #    로 이미 클램프돼 있어서, 늘린 구간에서는 **닫힌 채 멈춰 있다.**
  SAY_SEC=0; SAY_FRAME=""; SAY_VOICE=""
  if [ -n "$SAY_TXT" ]; then
    SAY_FRAME="$DIR/frames/f-say.png"; SAY_VOICE="$DIR/voice/v-say.mp3"
    # 🔴 **여운 0.7 → 0.1 초** (2026-09-23 사장님 「한마디 다 읽으면 0.1초 후에 바로 CTA」).
    #    옛 값은 「부모가 따라 말할 틈」을 주려던 것인데, 실물에서 **멈춘 것처럼** 읽혔다 —
    #    닫힌 커튼 위 정지 화면이라 0.7초가 «여운»이 아니라 «끊김»이 된다.
    #    따라 말할 틈은 CTA 4초가 이미 준다(그 구간도 정지 카드다).
    SAY_SEC=$(python3 -c "
import json,subprocess,sys
m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
d=float(subprocess.run(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',sys.argv[2]],
                       capture_output=True,text=True).stdout.strip() or 0)
print('%.3f' % (round((float(m.get('saySec') or 0) or (d + 0.1 + float(sys.argv[3])))*30)/30))" "$DIR" "$SAY_VOICE" "${SIGN_DROP:-0}")
  fi
  _CTOT=$(python3 -c "print('%.3f' % (float('$CURTAIN_CLOSE') + float('$SAY_SEC')))")
  SAYIN=(); SAYFC="[v0]null[v]"
  if [ -n "$SAY_TXT" ]; then
    SAYIN=(-loop 1 -t "$_CTOT" -i "$SAY_FRAME")
    # 🔴 커튼이 **다 닫힌 뒤에** 뜬다 — 닫히는 도중에 글자가 보이면 막이 글자를 덮고 지나간다.
    if python3 -c "exit(0 if float('${SIGN_DROP:-0}') > 0 else 1)"; then
      # 🔴 **간판이 «쿵» 내려앉는다** (2026-09-22 · ADR-0478). 그냥 뜨면 «떠 있는 글자»고,
      #    위에서 내려와 멈추면 **걸린 간판**이 된다 — 극장 문법이 그때 완성된다.
      #    이징은 ease-out(1-(1-x)²) 이라 끝에서 감속한다. 커튼 여닫이와 같은 식이다.
      SAYFC="[v0][4:v]overlay=x=0:y='-160+160*(1-pow(1-min(1\,max(0\,t-$CURTAIN_CLOSE)/$SIGN_DROP)\,2))':eval=frame:enable='gte(t,$CURTAIN_CLOSE)'[v]"
      echo "  🪧 간판이 ${SIGN_DROP}초 동안 내려앉습니다"
    else
      SAYFC="[v0][4:v]overlay=x=0:y=0:enable='gte(t,$CURTAIN_CLOSE)'[v]"
    fi
  fi
  ffmpeg -y -v error -loop 1 -t "$_CTOT" -r 30 -i "$W/close-last.png" \
    -i "$CURTAIN_DIR/halfL.png" -i "$CURTAIN_DIR/halfR.png" -i "$CURTAIN_DIR/valance.png" \
    ${SAYIN[@]+"${SAYIN[@]}"} \
    -filter_complex "\
[0:v][1:v]overlay=x='-548+548*(1-pow(1-min(1\,t/$CURTAIN_CLOSE)\,2))':y=0:eval=frame[a];\
[a][2:v]overlay=x='1080-548*(1-pow(1-min(1\,t/$CURTAIN_CLOSE)\,2))':y=0:eval=frame[b];\
[b][3:v]overlay=x=0:y='-250+250*(1-pow(1-min(1\,t/$CURTAIN_CLOSE)\,2))':eval=frame[v0];\
$SAYFC" \
    -map "[v]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -preset veryfast "$W/seg-close.mp4"
  # 🔴 **닫는 하프** — 여는 것의 **거울상**이다(내려오는 글리산도). 같은 음들을 방향만
  #    바꾸면 귀가 «닫힌다»를 바로 안다 — 소리를 하나 더 만들 이유가 없다.
  if [ -f "$CURTAIN_DIR/close.wav" ]; then
    ffmpeg -y -v error -i "$CURTAIN_DIR/close.wav" \
      -af "volume=0.55,aresample=44100,apad" -t "$_CTOT" -ac 1 \
      -c:a pcm_s16le "$W/aud-close.wav"
    echo "  🎵 닫는 하프 (내려오는 글리산도)"
  else
    ffmpeg -y -v error -f lavfi -t "$_CTOT" -i anullsrc=r=44100:cl=mono \
      -c:a pcm_s16le "$W/aud-close.wav"
  fi
  # 🔴 한마디는 **엄마 목소리로 읽어 준다** (2026-09-22 사장님 택1). 글자만 띄우면
  #    문장은 남고 **말투가 안 남는다** — 부모가 가져가는 건 «어떤 톤으로 말하나»까지다.
  #    하프 위에 겹쳐 깐다(하프는 0.55로 이미 낮다). 시작은 커튼이 다 닫힌 시점.
  if [ -n "$SAY_TXT" ]; then
    # 🔴 **간판 등장음** (2026-09-22 · ADR-0478). 새 소리를 만들지 않는다 — 이미 있는
    #    `sfx-sparkle-ding` 을 쓴다. 간판이 내려앉는 그 순간에 한 번, 목소리보다 **앞**이다
    #    (소리가 먼저 오면 눈이 그리로 간다). 목소리는 간판이 멈춘 뒤에 시작한다.
    _DING="$ROOT/brand/assets/sfx/sfx-sparkle-ding.wav"
    _SAY_AT=$(python3 -c "print('%.3f' % (float('$CURTAIN_CLOSE') + float('${SIGN_DROP:-0}')))")
    _SMS=$(python3 -c "print(int(float('$_SAY_AT')*1000))")
    _DMS=$(python3 -c "print(int(float('$CURTAIN_CLOSE')*1000))")
    if [ -f "$_DING" ] && python3 -c "exit(0 if float('${SIGN_DROP:-0}') > 0 else 1)"; then
      ffmpeg -y -v error -i "$W/aud-close.wav" -i "$SAY_VOICE" -i "$_DING" -filter_complex \
        "[1:a]aresample=44100,adelay=${_SMS}|${_SMS},apad[s];\
[2:a]aresample=44100,volume=0.42,adelay=${_DMS}|${_DMS},apad[d];\
[0:a][s][d]amix=inputs=3:duration=first:normalize=0[a]" \
        -map "[a]" -t "$_CTOT" -ac 1 -c:a pcm_s16le "$W/aud-close-say.wav" \
        && mv "$W/aud-close-say.wav" "$W/aud-close.wav"
      echo "  ✨ 간판 등장음 (sfx-sparkle-ding)"
    else
      ffmpeg -y -v error -i "$W/aud-close.wav" -i "$SAY_VOICE" -filter_complex \
        "[1:a]aresample=44100,adelay=${_SMS}|${_SMS},apad[s];[0:a][s]amix=inputs=2:duration=first:normalize=0[a]" \
        -map "[a]" -t "$_CTOT" -ac 1 -c:a pcm_s16le "$W/aud-close-say.wav" \
        && mv "$W/aud-close-say.wav" "$W/aud-close.wav"
    fi
    echo "  🗣  한마디 «$SAY_TXT» — 엄마 목소리 ${SAY_SEC}초"
  fi
  echo "  🎭 닫는 커튼 ${CURTAIN_CLOSE}초 — 조각 $CLOSE_AT(카드) 앞"
fi

# ── 이어 붙이기 ───────────────────────────────────────────────────────────────
: > "$W/vlist.txt"; : > "$W/alist.txt"
for i in $(seq 0 $((N - 1))); do
  if [ "$i" = "$CLOSE_AT" ]; then
    echo "file '$W/seg-close.mp4'" >> "$W/vlist.txt"
    echo "file '$W/aud-close.wav'" >> "$W/alist.txt"
  fi
  if [ "$(python3 -c "import json;print(1 if json.load(open('$W/rows.json'))[$i].get('vskip') else 0)")" != "1" ]; then
    echo "file '$W/seg-$(printf %02d "$i").mp4'" >> "$W/vlist.txt"
    echo "file '$W/aud-$(printf %02d "$i").wav'" >> "$W/alist.txt"   # vskip 조각의 소리는 묶음 머리가 들고 갔다
  fi
done
if [ "$CLOSE_AT" = "$N" ]; then
  echo "file '$W/seg-close.mp4'" >> "$W/vlist.txt"
  echo "file '$W/aud-close.wav'" >> "$W/alist.txt"
fi
ffmpeg -y -f concat -safe 0 -i "$W/vlist.txt" -c copy "$W/video.mp4" >/dev/null 2>&1
ffmpeg -y -f concat -safe 0 -i "$W/alist.txt" -c copy "$W/audio.wav" >/dev/null 2>&1

# ── 전환음 — BGM 대신, 편당 1종을 컷 경계마다 (2026-08-28 · ADR-0117) ──────────
# 🔴 BGM 은 폐지됐다(사용자 확정 «배경음악 없애자, 화면 전환음으로 몰입»). 은행은
#    brand/assets/sfx/ — 특수한 편만 meta.sfx 로 덮는다.
#    경계 = 조각 누적 시각(마지막 끝 제외) — 소리가 컷이 바뀌는 그 순간에 떨어진다.
# 🔴 기본은 sfx-tick (2026-08-28 사용자 «"혼난 뒤 아이 머릿속"에 활용했던 화면 전환
#    소리로 대체하자» · ADR-0129). 혼난뒤(=미워)는 compose-reel.sh 구판의 brand/sfx/
#    은행에서 경계 5곳 중 4곳이 tick 이었다 — 그 파일을 sfx-tick.wav 로 승격했다.
#    합성 청취로 고른 sfx-pluck-soft 는 은행에 남긴다(meta.sfx 로 선택 가능).
SFXNAME=$(python3 -c "
import json
try: m=json.load(open('$DIR/storyboard.json')).get('meta') or {}
except Exception: m={}
print(m.get('sfx') or 'sfx-tick')")
SFXF="$(cd "$(dirname "$0")/.." && pwd)/brand/assets/sfx/${SFXNAME}.wav"
AMIX="$W/audio.wav"
if [ -f "$SFXF" ]; then
  # 🔴 경계는 **컷**이 바뀔 때만이다 — 조각(rows)은 자막 «줄» 단위라 그대로 쓰면
  #    줄 바뀔 때마다 울린다(첫 합성 실측 22곳 — 1.8초마다 띵). 프레임 이름의 컷 번호
  #    (f-N-i)로 가른다. 사용자 규격: «화면 전환 시» 1종 (ADR-0117).
  # 🔴 **전환음이 안 나는 자리 셋** (2026-08-28 사용자 확정 · ADR-0129):
  #      ① 훅 썸네일 다음 — 커버→본편 경계는 `prepend-cover.sh` 가 이미 깐다.
  #         여기서 또 깔면 0.4초 사이에 두 번 울린다(커버 끝 + 본편 첫 경계).
  #         👉 첫 경계는 건너뛴다.
  #      ② CTA 바로 전 — 착지·CTA 는 «여운»이라 타격음이 그 위에 얹히면 끊긴다.
  #      ③ 연구 선생님 낭독 «중» — 연구 구간은 카드 하나를 여러 줄로 읽는 한 호흡이다.
  #         구간 안쪽 컷 경계에서 울리면 선생님 말이 토막 난다. 들어가는 경계
  #         (장면→연구)는 화면이 실제로 바뀌므로 **남긴다**.
  # 🔴 **넷째 자리 — 앞 줄 뒤에 «무음이 없는» 경계** (2026-09-02 사용자 반려
  #    「선생님께 문자를 썼어요 하고 화면전환음도 겹친다. 구조적으로 문제 같다」).
  #    맞는 지적이고 원인이 구조다: 전환음은 **컷 경계**에 놓이는데 그 자리는 곧
  #    **다음 대사의 첫 음절**이다 — 음성을 「앞에 침묵을 두지 말고」로 굽기 때문에
  #    (gen-voice-onetake 의 지시문) 경계에 무음이 없다. 그러면 타격음이 말 위에 얹힌다.
  #    👉 `voice/.gaps.json` 이 **줄 뒤 무음**을 이미 재 놨다. 그걸 쓴다:
  #      · 무음이 `SFX_MIN_GAP` 보다 짧으면 → **안 울린다** (놓을 자리가 없다)
  #      · 있으면 경계보다 **앞으로 당겨** 무음 한가운데에 놓는다
  #    실측(이 편): 2-0 의 무음이 **0.0초**였다 — 사용자가 지목한 바로 그 자리다.
  DELAYS=$(python3 -c "
import json, os, re
rows=json.load(open('$W/rows.json'))
try:
    gaps=json.load(open(os.path.join('$DIR','voice','.gaps.json'), encoding='utf-8'))
except Exception:
    gaps={}
SFX_MIN_GAP=0.15
def key(r):
    m=re.search(r'f-(\d+)-(\d+)', str(r.get('frame','')))
    return (m.group(1), m.group(2)) if m else (str(r.get('frame','')), '')
def cid(r):
    return key(r)[0]
t=0.0; out=[]; first=True
for i, r in enumerate(rows[:-1]):
    t+=float(r['sec'])
    nxt=rows[i+1]
    if cid(nxt) == cid(r):
        continue                      # 같은 컷 안 — 줄만 바뀐다
    if first:
        first=False; continue         # ① 훅 다음 (커버 전환음과 겹친다)
    if nxt.get('kind') == 'card':
        continue                      # ② CTA·착지 바로 전
    if r.get('kind') == 'rcard' and nxt.get('kind') == 'rcard':
        continue                      # ③ 연구 낭독 «중» (들어가는 경계는 남는다)
    # 🔴 **전환음은 선생님이 나오기 «직전» 한 번뿐이다** (2026-09-12 사용자 확정 ·
    #    「화면 전환음이 여러 번 나오는데, 연구선생님 나오기 전에만 나오면 되는 거야.
    #    다 없애」). 옛 규칙은 «컷 경계마다»(ADR-0117)라 한 편에 다섯 번까지 울렸다 —
    #    이야기가 이어지는 자리마다 소리가 끼어들어 «장면이 바뀐다»가 값을 잃었다.
    #    이제 한 번만 운다. 그 한 번이 **드라마 → 해설**의 경계이고, 거기서만
    #    화면의 성격이 실제로 바뀐다(사람이 말하다가 선생님이 선다).
    if not (r.get('kind') != 'rcard' and nxt.get('kind') == 'rcard'):
        continue
    n, li = key(r)
    gap=float(gaps.get('%s-%s' % (n, li), 0) or 0)
    if gap < SFX_MIN_GAP:
        continue                      # ④ 앞 줄 뒤에 무음이 없다 — 말 위에 얹힌다
    at=max(0.0, t - min(gap*0.6, 0.25))   # 무음 안쪽으로 당긴다
    out.append(str(int(round(at*1000))))
print(' '.join(out))")
  if [ -n "$DELAYS" ]; then
    NB=0; FC=""; MIXIN="[0:a]"
    for ms in $DELAYS; do
      FC="${FC}[1:a]adelay=${ms}|${ms}[s$NB];"
      MIXIN="${MIXIN}[s$NB]"; NB=$((NB+1))
    done
    # normalize=0 — 목소리 레벨을 안 건드린다. 전환음은 짧고 조용해서 얹기만 하면 된다.
    # 🔴 **그런데 «조용하다»는 가정이었지 측정이 아니었다** (2026-09-03 · ADR-0252).
    #    `normalize=0` 은 **더하기**다. 마스터가 −0.6dB 인 편에 전환음이 얹히면 합이
    #    풀스케일을 친다 — 실측으로 `.reel.pre-cover` 가 **0.0dB** 가 나왔고
    #    `ship-check ③-6`(ADR-0183)이 반려했다. 0 을 넘은 소리는 인스타의 AAC
    #    재인코딩에서 잘려 «지직»으로 들린다 — ADR-0183 이 잡으려던 바로 그 소리다.
    #    🔴 **전에는 왜 안 났나:** 음성이 MP3 를 세 세대 거치며 피크가 깎여 나갔다.
    #    ADR-0248 이 사슬을 무손실로 바꾸자 **마스터의 진짜 피크가 그대로 합에 들어왔다** —
    #    ADR-0248 이 만든 결함이 아니라, 그것이 **가려져 있던 구멍을 드러냈다.**
    #    👉 천장은 **더하는 자리에서** 지킨다. 위쪽(화자별 정규화)은 자기 것만 알고,
    #       합이 얼마가 될지는 여기만 안다. `level=disabled` 라 메이크업 게인을 안 넣는다 —
    #       넘는 봉우리만 눌리고 나머지 레벨은 그대로다(피크가 천장 아래면 무변화).
    ffmpeg -y -i "$W/audio.wav" -i "$SFXF" -filter_complex \
      "${FC}${MIXIN}amix=inputs=$((NB+1)):duration=first:normalize=0,alimiter=limit=-1.5dB:level=disabled[a]" \
      -map "[a]" -c:a pcm_s16le "$W/audio-sfx.wav" >/dev/null 2>&1 && AMIX="$W/audio-sfx.wav"
    echo "  ♪ 전환음 ${SFXNAME} × ${NB}곳"
  fi
else
  echo "  ⚠️ 전환음 없음: $SFXF — 무음 경계로 나간다 (ADR-0117)"
fi

# ── 클로징 노래 — 엔드카드 구간에만 (2026-09-21 신설 · 사장님 확정) ───────────────
# 🔴 **BGM 폐지(ADR-0117)와 충돌하지 않는다.** 그 결정은 「대사 위에 깔리는 배경음악」을
#    없앤 것이고, 이건 **대사가 끝난 뒤** 닫는 커튼 + CTA 카드 구간에만 깔리는 «극장 클로징»이다.
#    사장님 지시(2026-09-21): 「cta화면에서는 bye bye bye처럼 대사 있고 극장 클로징 노래를
#    넣고싶은데」 → 후보 3종 중 **playful** 채택.
# 🔴 **손으로 섞지 않는다.** 2026-09-21 에 오분만을 손 ffmpeg 으로 섞었는데, 그러면
#    다음 편에서 아무도 그 단계를 모른다(규격이 사람 기억에 산다). 굽는 자리에 둔다.
# 🔴 음량 정규화 **앞**에 넣는다 — 뒤에 넣으면 노래만 −14 밖에 남아 천장을 친다.
# 🔴 곡은 편 폴더의 `closing.mp3` 다. 없으면 조용히 건너뛴다(옛 편은 한 프레임도 안 바뀐다).
#    새 곡은 `python3 scripts/gen-bgm.py <출력.mp3> --sec 6 --mood playful` 로 굽는다.
# 🔴 **컷 안 «그 순간»의 효과음** (2026-10-06 사장님 「대사 없는 절에 효과음이나 음악을」 · ADR-0670 후속).
#    `cuts[].sfx: [{"name":"sfx-tick","at":0.8,"vol":0.9}]` — 이름은 brand/assets/sfx/<name>.wav,
#    `at` 은 그 컷 시작부터의 초. 전환음(컷 경계 1종)과 다른 자리다 — 이건 **화면 속 사건**의 소리다
#    (카시트 컷4: 버클이 꽂히는 「딸깍」). 컷 시작 시각은 rows.json 에서 센다 — 자막 자리 산식(.cap-times)과
#    같은 격자라 어긋나지 않는다. 없으면 한 줄도 안 돈다.
_SFXMIX="$(python3 - "$DIR" "$W/rows.json" "$ROOT/brand/assets/sfx" <<'PYSFX'
import json, re, sys, os
d, rows_p, sfxdir = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    sb = json.load(open(os.path.join(d, "storyboard.json"), encoding="utf-8"))
    rows = json.load(open(rows_p, encoding="utf-8"))
except Exception:
    sys.exit(0)
want = {int(c["n"]): c["sfx"] for c in (sb.get("cuts") or []) if isinstance(c.get("sfx"), list) and c["sfx"]}
if not want:
    sys.exit(0)
t, starts = 0.0, {}
for r in rows:
    if r.get("vskip"):
        continue
    m = re.search(r"f-(\d+)-0\.png$", str(r.get("frame", "")))
    if m:
        starts.setdefault(int(m.group(1)), t)
    t += float(r.get("vsec") if r.get("vframes") else r.get("sec") or 0)
out = []
for n, items in want.items():
    if n not in starts:
        continue
    for it in items:
        f = os.path.join(sfxdir, f"{it.get('name','sfx-tick')}.wav")
        if not os.path.exists(f):
            print(f"MISSING {f}", file=sys.stderr); continue
        out.append(f"{f}|{int((starts[n] + float(it.get('at', 0))) * 1000)}|{float(it.get('vol', 0.9))}|{n}|{it.get('name','sfx-tick')}")
print("\n".join(out))
PYSFX
)"
if [ -n "$_SFXMIX" ]; then
  _IN=(-i "$AMIX"); _FC=""; _LBL=""; _k=1
  while IFS='|' read -r _f _ms _vol _n _nm; do
    [ -z "$_f" ] && continue
    _IN+=(-i "$_f"); _FC+="[${_k}:a]volume=${_vol},adelay=${_ms}|${_ms},apad[x${_k}];"; _LBL+="[x${_k}]"
    echo "  🔔 효과음 ${_nm} — 컷${_n} +$(python3 -c "print(f'{int(\"$_ms\")/1000:.2f}')")초"
    _k=$((_k + 1))
  done <<<"$_SFXMIX"
  if [ "$_k" -gt 1 ] && ffmpeg -y -v error "${_IN[@]}" -filter_complex \
      "${_FC}[0:a]${_LBL}amix=inputs=${_k}:duration=first:normalize=0,alimiter=limit=-1.5dB:level=disabled[a]" \
      -map "[a]" -c:a pcm_s16le "$W/audio-sfx.wav" >/dev/null 2>&1; then
    AMIX="$W/audio-sfx.wav"
  else
    echo "  🔺 효과음을 못 섞었습니다 — 없이 나갑니다" >&2
  fi
fi

if [ -f "$DIR/closing.mp3" ]; then
  # 🔴 **한마디 카드가 있으면 노래는 CTA 구간만이다** (2026-09-22 · ADR-0474).
  #    그 카드에는 엄마 목소리가 얹히는데, 노래를 커튼부터 깔면 **말 위에 음악**이 된다 —
  #    ADR-0117 이 폐지한 바로 그것이다. 커튼에는 이미 제 소리(닫는 하프)가 있다.
  #    한마디가 없는 편은 종전 그대로(닫는 커튼 + CTA)라 재고는 한 프레임도 안 바뀐다.
  _CLOSE_LEN="$(python3 -c "
import json,sys
sb=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
cta=(sb.get('cta') or {}).get('sec') or 0
_m=(sb.get('meta') or {})
say=(str(_m.get('parentLine') or '').strip() if _m.get('sayCard') else '')
print(f'{float(cta) + (0.0 if say else float(sys.argv[2])):.2f}')" "$DIR" "${CURTAIN_CLOSE:-0}")"
  _TOTAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$AMIX")"
  # 🔺 **펀치 여운(`tailHoldSec`)에는 음악이 못 닿는다** (2026-10-07 실측).
  #    여운은 템포·먹스 **뒤**에 붙는데 그 먹스가 `-shortest` 라, 여기서 소리를 미리 늘려도
  #    도로 잘린다(늘려 보고 −91 dB 그대로인 것을 확인했다). 👉 음악이 있는 펀치 편은
  #    **`meta.tailHoldSec: 0`** 으로 둔다 — 음악이 끝나는 자리에서 영상도 끝난다.
  #    되살리려면 여운 단계(§펀치 여운)에서 음악을 섞어야 한다.
  # 🔴 **`meta.tailMusicCut: N` — 컷 N 시작부터 끝까지가 창이다** (ADR-0680 D3).
  #    펀치 엔딩은 커튼도 CTA 도 없어 닫는 창이 0 인데, 사장님이 「대사 없는 절에 음악을」
  #    하셨다. 창은 **둘 중 긴 쪽**이라 꼬리 음악을 켜도 닫는 구간이 줄지 않는다.
  #    대사 위에는 안 깔린다 — 자르는 자리는 그 컷의 시작이다.
  _TMC="$(python3 -c "import json,sys;m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {};print(int(m.get('tailMusicCut') or 0))" "$DIR")"
  if [ "${_TMC:-0}" -gt 0 ]; then
    _TMS="$(python3 - "$W/rows.json" "$_TMC" <<'PYTM'
import json, re, sys
rows = json.load(open(sys.argv[1], encoding="utf-8")); n = int(sys.argv[2]); t = 0.0
for r in rows:
    if r.get("vskip"): continue
    m = re.search(r"f-(\d+)-0\.png$", str(r.get("frame", "")))
    if m and int(m.group(1)) == n:
        print(f"{t:.3f}"); break
    t += float(r.get("vsec") if r.get("vframes") else r.get("sec") or 0)
PYTM
)"
    [ -n "$_TMS" ] && _CLOSE_LEN="$(python3 -c "print(f'{max(float(\"$_CLOSE_LEN\"), float(\"$_TOTAL\") - float(\"$_TMS\")):.2f}')")" \
      && echo "  🎵 꼬리 음악 — 컷${_TMC}(${_TMS}초)부터 끝까지 ${_CLOSE_LEN}초"
  fi
  _AT="$(python3 -c "print(f'{max(0.0, float(\"$_TOTAL\") - float(\"$_CLOSE_LEN\")):.3f}')")"
  _MS="$(python3 -c "print(int(float(\"$_AT\")*1000))")"
  _FO="$(python3 -c "print(f'{max(0.1, float(\"$_CLOSE_LEN\") - 0.7):.2f}')")"
  # 🔴 **끝 곡은 조용히 들어온다** (2026-10-07 사장님 「너무 크지 않게 · fade in 넣어서」).
  #    기본 소리 0.30(옛 0.45) · 페이드인 0.9초(옛 0.35). 편마다 `meta.closingVol`·`meta.closingFadeIn` 으로 바꾼다.
  #    창이 짧으면 페이드인이 창을 다 먹으므로 창의 40% 로 묶는다.
  _CVOL="$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
import os; print(f\"{float(os.environ.get('LT_CLOSING_VOL') or m.get('closingVol') or 0.30):.2f}\")" "$DIR")"
  _CFI="$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(f'{min(float(m.get(\"closingFadeIn\") or 0.9), float(sys.argv[2]) * 0.4):.2f}')" "$DIR" "$_CLOSE_LEN")"
  if ffmpeg -y -v error -i "$AMIX" -i "$DIR/closing.mp3" -filter_complex \
      "[1:a]atrim=0:${_CLOSE_LEN},asetpts=PTS-STARTPTS,afade=t=in:st=0:d=${_CFI},afade=t=out:st=${_FO}:d=0.7,volume=${_CVOL},adelay=${_MS}|${_MS},apad[s];[0:a][s]amix=inputs=2:duration=first:normalize=0,alimiter=limit=-1.5dB:level=disabled[a]" \
      -map "[a]" -c:a pcm_s16le "$W/audio-closing.wav" >/dev/null 2>&1; then
    AMIX="$W/audio-closing.wav"
    _CWHERE="CTA"
    [ "$(python3 -c "import json,sys
try: print(1 if (json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('cta') or {}) else 0)
except Exception: print(0)" "$DIR")" = "0" ] && _CWHERE="꼬리"
    awk -v v="${CURTAIN_CLOSE:-0}" 'BEGIN{exit (v+0 > 0.01)?0:1}' && _CWHERE="닫는 커튼 + $_CWHERE"
    [ "${_TMC:-0}" -gt 0 ] && _CWHERE="컷${_TMC}부터 ${_CWHERE}"
    echo "  🎵 클로징 노래 ${_AT}초부터 ${_CLOSE_LEN}초 · 소리 ${_CVOL} · 페이드인 ${_CFI}초 (${_CWHERE})"
  else
    echo "  🔺 클로징 노래를 못 섞었습니다 — 노래 없이 나갑니다: $DIR/closing.mp3" >&2
  fi
fi

# ── 탭음 — 물결이 번지는 그 순간 (2026-09-22 · ADR-0496) ──────────────────────
# 🔴 **새 소리를 만들지 않는다** — 이미 있는 `brand/sfx/pop.wav`(0.14초)를 쓴다.
#    간판 등장음이 `sfx-sparkle-ding` 을 그대로 쓴 것과 같은 규율이다.
# 🔴 자리는 **CTA 구간의 시작 + 물결 시각**이다. 영상 쪽(`enable=`)과 같은 산식을
#    쓴다 — 두 자리에 숫자를 따로 적으면 갈라지고, 갈라진 날 소리가 물결보다 먼저 난다.
# 🔴 정규화 **앞**이다(노래와 같은 이유).
_POP="$ROOT/brand/sfx/pop.wav"
if [ -f "$_POP" ] && [ -f "$W/f-cta-taps" ]; then
  _CTASEC="$(python3 -c "
import json,sys; print(float((json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('cta') or {}).get('sec') or 0))" "$DIR")"
  _T2="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$AMIX")"
  _CTA_AT="$(python3 -c "print(f'{max(0.0, float(\"$_T2\") - float(\"$_CTASEC\")):.3f}')")"
  _PFC="$(python3 -c "
at=float('$_CTA_AT')
parts=[]; mix=['[0:a]']
for n in range(3):
    ms=int((at + 0.45 + n*0.52 + 0.02)*1000)
    parts.append(f'[{n+1}:a]aresample=44100,volume=0.34,adelay={ms}|{ms},apad[p{n}]')
    mix.append(f'[p{n}]')
print(';'.join(parts) + ';' + ''.join(mix) + 'amix=inputs=4:duration=first:normalize=0[a]')")"
  if ffmpeg -y -v error -i "$AMIX" -i "$_POP" -i "$_POP" -i "$_POP" \
      -filter_complex "$_PFC" -map "[a]" -c:a pcm_s16le "$W/audio-taps.wav" >/dev/null 2>&1; then
    AMIX="$W/audio-taps.wav"
    echo "  👆 탭음 3회 (${_CTA_AT}초부터)"
  else
    echo "  🔺 탭음을 못 섞었습니다 — 소리 없이 물결만 나갑니다" >&2
  fi
fi

# ── 음량을 인스타 기준(−14 LUFS)으로 올린다 (2026-09-20 신설) ──────────────────
# 🔴 왜 여기냐: 우리 편은 −18 LUFS 로 나가고 있었다. 인스타는 올린 영상을 **−14 로
#    맞춰 재생**하므로 우리 영상만 남의 영상보다 작게 들린다 — 첫 3초에 소리가 작으면
#    스크롤을 멈출 이유가 하나 줄어든다. `ship-check` ③-6 이 이걸 잡는데, 잡기만 하고
#    고치는 자리가 없어서 사람이 매번 손으로 두 패스를 돌렸다. 굽는 자리에서 끝낸다.
# 🔴 **두 패스다.** 한 패스(동적) loudnorm 은 조용한 구간을 끌어올려 숨소리를 키운다.
# 🔴 `-ar 48000` 을 빼면 loudnorm 이 **96kHz** 로 내놓는다 (2026-09-19 실측).
LNJ="$(ffmpeg -hide_banner -nostats -i "$AMIX" -af loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | awk '/^\{/,/^\}/')"
LNV="$(printf '%s' "$LNJ" | python3 -c "
import json,sys
try:
    d = json.load(sys.stdin)
    print(d['input_i']); print(d['input_tp']); print(d['input_lra']); print(d['input_thresh'])
except Exception:
    pass
" 2>/dev/null)"
if [ "$(printf '%s\n' "$LNV" | grep -c .)" = "4" ]; then
  M_I="$(printf '%s\n' "$LNV" | sed -n 1p)"; M_TP="$(printf '%s\n' "$LNV" | sed -n 2p)"
  M_LRA="$(printf '%s\n' "$LNV" | sed -n 3p)"; M_TH="$(printf '%s\n' "$LNV" | sed -n 4p)"
  # 🔴 **`linear=true` 는 천장을 안 지킨다** (2026-09-21 실측 · 사장님 지적).
  #    두 패스 loudnorm 의 둘째 패스는 «고정 게인»이라, 잰 값대로 올리다가 `TP=-1.5` 를
  #    넘겨도 눌러 주지 않는다. 실측(오분만): 완성본 트루 피크 **−0.45 dBFS** — `TP=-1.5`
  #    를 적어 놓고도 1dB 넘게 넘었다. 인스타는 올린 영상을 다시 인코딩하므로 이 여유가
  #    없으면 그 과정에서 깨진다.
  #    🔴 `ship-check` ③-6 은 이걸 **통과시켰다** — 그쪽 문턱이 0 dBFS 라 −0.45 는 초록이다.
  #    「규격을 적어 둔 값」과 「기계가 막는 값」이 달랐던 자리다.
  # 🔴 **리미터를 «마지막 표본율»에서 돈다 — `aresample=48000` 이 그 사이에 선다**
  #    (2026-09-21 실측 · 엄마처럼해줘 편이 `ship-check` ③-6 에 막혔다: 트루 피크 **−0.4 dBFS**).
  #    위 줄이 리미터를 「정규화 뒤」에 놓아 고쳤다고 적어 놓고도 값이 안 지켜진 이유는
  #    **loudnorm 이 192kHz 로 내놓기 때문**이다(실측). 리미터는 192k 에서 −1.5 를 지키는데,
  #    그 뒤 인코더가 48k 로 내리면서 표본 사이에 숨어 있던 봉우리가 **실제 표본이 된다** —
  #    1.1dB 가 그렇게 돌아왔다. 리미터가 «마지막»이 아니라 «마지막에서 둘째»였던 것이다.
  #    👉 내려놓고 누른다. 순서가 규격이다.
  # 👉 정규화 **뒤에** 리미터를 한 번 더 건다. `level=disabled` 라 메이크업 게인이 없어
  #    넘는 봉우리만 눌리고 나머지 레벨(−14 LUFS)은 그대로다.
  # 🔴 **천장이 −1.5 → −2.5 다** (2026-09-23 실측). `alimiter` 가 누르는 것은 **표본 봉우리**인데
  #    게이트(③-6)와 loudnorm 이 보는 것은 **트루 피크**다 — 표본 사이에 숨은 봉우리가
  #    오버샘플링에서 살아나 둘 사이에 약 1dB 가 벌어진다. 실측: 표본 −1.5 로 눌렀는데
  #    트루 피크가 우유병 **−0.45** · 물줘 −1.46 · 반창고 −1.38 이었고, 우유병이 천장(−0.5)을 넘었다.
  #    즉 «−1.5 로 눌렀다»와 «트루 피크가 −1.5 다»는 다른 말이다. 1dB 낮춰 그 차이를 덮는다.
  #    🔺 잃는 것은 최대 1dB 의 봉우리뿐이다 — 음량(−14 LUFS)은 `level=disabled` 라 안 바뀐다.
  if ffmpeg -y -v error -i "$AMIX" \
      -af "loudnorm=I=-14:TP=-1.5:LRA=11:measured_I=$M_I:measured_TP=$M_TP:measured_LRA=$M_LRA:measured_thresh=$M_TH:linear=true,aresample=48000,alimiter=limit=-2.5dB:level=disabled" \
      -ar 48000 -c:a pcm_s16le "$W/audio-norm.wav" >/dev/null 2>&1; then
    AMIX="$W/audio-norm.wav"
    echo "  🔊 음량 $M_I → −14 LUFS (2패스)"
  else
    echo "  ⚠️ 음량 보정 실패 — 원본 음량으로 나간다 (ship-check ③-6 이 잡는다)"
  fi
else
  echo "  ⚠️ 음량을 못 쟀다 — 원본 음량으로 나간다 (ship-check ③-6 이 잡는다)"
fi

# 🔴 소리를 **영상 길이에 맞춰 채운 뒤** 자른다. apad 없이 -shortest 만 쓰면 소리가 짧을 때
#    영상이 잘려 착지·CTA 가 통째로 사라진다 (실측 2026-08-23).
# 🔴 **`+faststart` 가 여기 없었다** (2026-09-20 · 사장님 「버퍼에 올라간 거 폰에서 깨지게
#    나온다. 클릭하면 영상은 열리지만」). 그 증상 그대로다 — 기본 먹스는 `moov` 를 **맨 뒤**에
#    둔다(실측: ftyp free mdat moov). 썸네일·미리보기는 앞머리만 range 로 받아 메타데이터를
#    읽으므로 **읽을 게 없어 깨지고**, 통째로 받는 재생은 멀쩡하다. 「열리니까 괜찮다」로
#    넘어가기 쉬운 자리라 게이트도 같이 심었다(`ship-check` ③-8).
#    🔴 중간 산출물에는 이미 붙어 있었다(위 `-movflags +faststart`) — **마지막 먹스만** 빠져서
#    아무 검사에도 안 걸렸다. 파이프라인 끝이 제일 안 보이는 자리다.
# 🔴 **리미터를 여기서 한 번 더 건다 — 여기가 진짜 마지막이다** (2026-09-24 실측 · EP.20).
#    위 정규화 블록에도 `alimiter` 가 있고 로그도 「음량 보정 완료」를 찍는데, EP.20 의
#    완성본은 **표본 +0.19 dBFS** 로 나왔다(물줘는 −2.43 이라 같은 코드가 편마다 달랐다).
#    실측으로 가른 것: ①같은 소리에 리미터를 먹이면 −2.50 으로 정확히 눌린다 ②그걸 AAC
#    128k 로 구워도 −2.43 이다(인코딩 손실 0.07dB). 즉 **리미터는 멀쩡한데 그 소리에 안
#    닿았다** — 위 블록이 «성공»을 찍고도 눌리지 않은 길이 있다는 뜻이다.
#    🔴 원인을 다 밝히기 전에도 **천장은 지켜야 한다.** 인스타는 올린 영상을 다시
#    인코딩하므로 0dB 를 넘긴 소리는 거기서 «지직»으로 깨진다(사장님이 EP.19 에서
#    들으신 그 소리다). 그래서 위 블록은 그대로 두고, **인코더 바로 앞**에 하나 더 세운다.
#    `level=disabled` 라 넘는 봉우리만 눌리고 −14 LUFS 는 안 바뀐다 — 이미 눌린 편은
#    한 샘플도 안 변한다(물줘 실측 −2.43 → −2.43).
# 🔴 **완성본 템포** (`meta.tempo` · 2026-10-07 사장님 「속도는 더 빠르게가 좋다」 — 1.15 확정).
#    영상과 소리를 **같은 배수**로 민다: 립싱크·자막 자리는 비율이라 그대로고 목소리 높이도 안 변한다
#    (`atempo` 는 피치 보존). 없으면 1.0 이라 재고는 한 프레임도 안 바뀐다.
_TEMPO="$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
t=float(m.get('tempo') or 1.0)
print(f'{t:.3f}' if 0.5 <= t <= 2.0 else '1.000')" "$DIR")"
if [ "$_TEMPO" = "1.000" ]; then
  ffmpeg -y -i "$W/video.mp4" -i "$AMIX" \
    -filter_complex "[1:a]apad,alimiter=limit=-2.5dB:level=disabled[a]" \
    -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 128k -movflags +faststart \
    -shortest "$DIR/reel.mp4" >/dev/null 2>&1
else
  echo "  ⏩ 완성본 템포 ${_TEMPO}배 — 영상·소리를 같이 민다 (meta.tempo)"
  # 🔴 **자막 시각 영수증도 같이 민다** — `.cap-times.json` 은 템포 전 시각이라 그대로 두면
  #    `ship-check` ③-3(한 프레임 번쩍임)이 **엉뚱한 프레임**을 보고 반려한다(2026-10-07 실측).
  #    자는 여기 하나다: 합성이 쓰고 게이트가 읽는다(이 파일 머리 §영수증).
  python3 -c "
import json,sys,pathlib
p=pathlib.Path(sys.argv[1])/'.cap-times.json'; t=float(sys.argv[2])
if p.exists():
    d=json.loads(p.read_text(encoding='utf-8'))
    def _sc(v):
        if isinstance(v,list): return [_sc(x) for x in v]
        if isinstance(v,(int,float)): return round(v/t,3)
        return v
    if isinstance(d,dict):
        d={k:(_sc(v) if k in ('lineStarts','sceneEnd','starts') else v) for k,v in d.items()}
    else:
        d=_sc(d)
    p.write_text(json.dumps(d,ensure_ascii=False),encoding='utf-8')
" "$DIR" "$_TEMPO"
  ffmpeg -y -i "$W/video.mp4" -i "$AMIX" \
    -filter_complex "[0:v]setpts=PTS/${_TEMPO}[v];[1:a]apad,atempo=${_TEMPO},alimiter=limit=-2.5dB:level=disabled[a]" \
    -map "[v]" -map "[a]" -c:v libx264 -crf 18 -preset veryfast -pix_fmt yuv420p -r 30 \
    -c:a aac -b:a 128k -movflags +faststart -shortest "$DIR/reel.mp4" >/dev/null 2>&1
fi

# 🔴 **먹스한 것을 다시 재서, 넘쳤으면 한 번 더 누른다** (2026-09-24 · 원인 미상).
#    위 `alimiter` 는 **손으로 같은 명령을 돌리면 −2.44 를 낸다**(EP.17 오디오로 실측).
#    그런데 이 스크립트 안에서 돌면 편에 따라 **+0.49 dBFS** 가 나온다 — EP.20 은 −2.36,
#    EP.17 은 +0.49 로 같은 코드가 갈렸다. AAC 오버슈트도 아니고(128k 실측 0.1dB)
#    리미터가 고장난 것도 아니다(같은 소리에 먹이면 정확히 −2.50). **이유를 못 찾았다.**
#    🔴 그래서 설명 대신 **보장**을 건다: 결과를 재고 천장을 넘었으면 다시 눌러 덮는다.
#    넘친 소리는 인스타 재인코딩에서 «지직»으로 깨진다(사장님이 EP.19 에서 들으신 그것).
#    안 넘친 편은 이 갈래를 안 타므로 한 프레임도 안 바뀐다.
#    🔺 이 자리가 조용해지면 원인을 못 찾은 채로 묻힌다 — 고칠 사람을 위해 실측을 위에 남긴다.
_PK=$(ffmpeg -hide_banner -i "$DIR/reel.mp4" -af "aresample=192000,astats=metadata=1:reset=0" \
        -f null - 2>&1 | grep -m1 "Peak level dB" | sed 's/.*: *//')
if [ -n "$_PK" ] && awk -v v="$_PK" 'BEGIN{exit (v+0 > -1.0)?0:1}'; then
  echo "  🔎 트루 피크 ${_PK} dBFS — 천장을 넘었다. 한 번 더 누른다"
  if ffmpeg -y -v error -i "$DIR/reel.mp4" \
       -af "alimiter=limit=-2.5dB:level=disabled" \
       -map 0:v -map 0:a -c:v copy -c:a aac -b:a 128k -movflags +faststart \
       "$W/reel-lim.mp4" && mv "$W/reel-lim.mp4" "$DIR/reel.mp4"; then
    _PK2=$(ffmpeg -hide_banner -i "$DIR/reel.mp4" -af "aresample=192000,astats=metadata=1:reset=0" \
             -f null - 2>&1 | grep -m1 "Peak level dB" | sed 's/.*: *//')
    echo "  🔊 다시 누름 → ${_PK2} dBFS"
  else
    echo "  ⚠️ 다시 누르기 실패 — ship-check ③-6 이 막는다"
  fi
fi

# ── 🔴 펀치 엔딩의 «여운 정지» — 마지막 프레임을 조금 더 들고 끝낸다 (2026-10-05 · ADR-0626) ──
#    사장님 B 엔딩 규격: 「컷5 펀치 클로즈업 **0.5초 정지** 후 바로 끝」. 커튼도 카드도
#    없으니 영상이 대사 끝에서 **뚝** 끊긴다 — 그 0.5초가 «끝났다»는 신호 전부다.
# 🔴 **왜 여기인가.** 컷 조각(`seg-NN.mp4`)을 늘리면 그 컷의 «클립 길이 ≥ 컷 길이» 검사와
#    자막 타이밍이 같이 밀린다(위 「클립이 컷보다 짧습니다」가 그 자리다). 완성본 뒤에
#    붙이면 **대본·자막·음성 타임라인을 한 칸도 안 건드린다** — `prepend-cover.sh` 가
#    머리에 하는 일의 거울상이다.
# 🔴 재인코딩이 한 번 더 들어간다(`tpad` 는 copy 로 안 된다). 그래서 **펀치 편에서만** 돈다 —
#    `full` 편은 이 갈래를 안 타고 한 프레임도 안 바뀐다.
# 🔴 소리도 같이 늘린다(`apad`) — 안 늘리면 `-shortest` 없이 먹스된 파일에서 영상만 길어져
#    마지막 0.5초에 스트림 길이가 어긋난다. 정지 구간은 **무음**이 맞다(음악이 없는 편이다).
read -r _ENDKIND _TAILHOLD <<EOF
$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
e=str(m.get('ending') or 'full')
print(e, '%.3f' % max(0.0, min(2.0, float(m.get('tailHoldSec', 0.5) or 0))))" "$DIR")
EOF
if [ "$_ENDKIND" = "punch" ] && awk -v v="${_TAILHOLD:-0}" 'BEGIN{exit (v+0 > 0.01)?0:1}'; then
  # 🔴 **길이를 못 박는다.** `apad` 는 끝이 없어서 `-shortest` 로는 안 멈춘다 — 영상은 10.3초인데
  #    소리만 17.4초가 된 파일이 나왔다(2026-10-07 실측). 꼬리 음악이 켜진 편은 위에서 소리를
  #    이미 여운만큼 늘려 뒀으므로 여기서 채울 것이 **없을 수도** 있다. 둘 다 `-t` 로 닫는다.
  _HFIN="$(python3 -c "print(f'{float(\"$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")\") + float(\"$_TAILHOLD\"):.3f}')")"
  if ffmpeg -y -v error -i "$DIR/reel.mp4" \
       -vf "tpad=stop_mode=clone:stop_duration=$_TAILHOLD" \
       -af "apad" -t "$_HFIN" \
       -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p \
       -c:a aac -b:a 128k -movflags +faststart \
       "$W/reel-hold.mp4" && mv "$W/reel-hold.mp4" "$DIR/reel.mp4"; then
    echo "  ⏹  펀치 여운 ${_TAILHOLD}초 — 마지막 프레임을 들고 끝낸다 (커튼·카드·엔딩곡 없음)"
  else
    # 🔴 조용히 넘기지 않는다 — 실패하면 «뚝 끊기는» 영상이 그대로 나간다.
    echo "  ❌ 펀치 여운 정지를 못 붙였다 — reel.mp4 는 대사 끝에서 바로 끊긴다" >&2
    exit 1
  fi
fi

D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")
S=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$DIR/reel.mp4")
# 🔴 **낡은 `.reel.pre-cover.mp4` 를 치운다** (2026-10-16 실측).
#    그 파일은 `prepend-cover.sh` 가 «커버를 붙이기 전 판»으로 남기는 것이고,
#    `ship-check` 는 **reel.mp4 − pre-cover = 머리 길이**로 읽는다. 그런데 커버를
#    안 쓰도록 바꾼 뒤(coverLeadSec 0) 옛 파일이 그대로 남아, 머리가 **0초인데 2.1초**로
#    계산됐다 → 자막 경계 건너뛰기가 통째로 2.1초 밀려 **멀쩡한 프레임이 「오버레이가
#    겹쳤습니다」로 반려**됐다(EP.34 6.00초). 터지지 않고 조용히 틀리던 자리다.
#    👉 새 reel.mp4 를 쓴 순간 옛 pre-cover 는 **거짓**이다. 여기서 지운다.
#    (`prepend-cover.sh` 가 바로 뒤에 돌면 자기가 다시 만든다.)
rm -f "$DIR/.reel.pre-cover.mp4"
printf "\n✅ %s/reel.mp4 · %s · %.1f초\n" "$DIR" "$S" "$D"
echo "   👤 다음: ship-check → 게이트 ② (mp4 + 텍스트 시트)"
