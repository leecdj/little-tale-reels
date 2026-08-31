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
# 필요:   storyboard.json · clips/cut{n}.mp4 · frames/f-{n}-{i}.png
#         (이름은 `scripts/_clip_path.py` 가 고른다 — cut{n} → cut{n}.raw → v-{n}(재고))
#         🔴 나레이션·BGM 은 없다 — reel.mp4 는 **무음**이고 음원은 CapCut 에서 넣는다
#         (ADR-0006 §1 나레이션 없음 · ADR-0016 음원은 CapCut)
set -euo pipefail

# 🔴 실행 중 편집 방어 (2026-08-19 · 발행 세션 실측: 내가 이 파일을 고치는 사이 그쪽
#    실행이 「line 46: 를: command not found」로 죽었다 — bash 는 스크립트를 통째로 읽지
#    않고 **바이트 오프셋으로 이어 읽어서**, 실행 중에 내용이 바뀌면 옛 오프셋이 새 내용의
#    글자 중간을 가리킨다. 더 나쁜 건 exit 0 으로 «반쯤 된 채» 끝난다는 것 — 프레임은
#    새것인데 mp4 는 옛것이었다. 그래서 시작하자마자 **자기를 임시본으로 복사해 exec** 한다.
#    사본은 스크립트 위치가 다르므로 LT_ROOT 로 레포 루트를 물려준다 (CLAUDE.md ④ 의 변종:
#    포트·임시파일만이 아니라 **스크립트 파일 자체**도 세션 간 공유 자원이다).
if [ -z "${LT_SELF:-}" ]; then
  LT_ROOT="${LT_ROOT:-$(cd "${LT_ROOT:-$(dirname "$0")/..}" && pwd)}"
  _self="$(mktemp "${TMPDIR:-/tmp}/lt-self.$$.XXXXXX")"
  cp "$0" "$_self"
  LT_SELF=1 LT_ROOT="$LT_ROOT" exec bash "$_self" "$@"
fi
rm -f "$0" 2>/dev/null || true   # 사본은 fd 로 이미 열려 있어 지워도 끝까지 돈다
unset LT_SELF                    # 🔴 자식 스크립트도 자기 가드를 타야 한다 — 물려주면 자식은 무방비다
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="${LT_ROOT:?}"; cd "$ROOT"   # 가드가 항상 물려준다 — 사본 위치로 파생하면 깨진다
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

WORK="$DIR/_seg"; rm -rf "$WORK"; mkdir -p "$WORK"

python3 - "$SRC" "$DIR" "$WORK" > "$WORK/build.sh" <<'PY'
import json, os, shlex, subprocess, sys

# 🔴 클립 이름은 `_clip_path` 가 고른다 — 이 파일이 직접 조립하면 또 갈린다 (2026-08-28).
#    이 히어독은 `cd "$ROOT"` 뒤에 돌므로 `scripts/` 가 cwd 아래에 있다.
sys.path.insert(0, os.path.abspath("scripts"))
from _clip_path import clip_all, clip_names, clip_path

src, D, WORK = sys.argv[1], sys.argv[2], sys.argv[3]
W, H, FPS = 1080, 1920, 30
# 🔴 `GAP` 을 지웠다 (2026-08-19). 값이 0.45 였는데 fit-to-voice 는 0.15 다 —
#    그 어긋남이 아래 205행 주석이 적어둔 사고(«줄마다 0.3초씩 벌어졌다»)의 원인이었다.
#    그때 **쓰는 곳만 고치고 상수는 남겨둬서** 죽은 값이 다른 숫자로 앉아 있었다.
#    되살리려는 사람이 0.45 를 그대로 쓰면 같은 버그가 돌아온다. 자리를 없앤다.
#    (지금 음성 위치는 `voSec` 하나가 정한다 — 상수를 맞추는 대신 **하나를 지운** 결과다.)
d = json.load(open(src, encoding="utf-8"))
cuts, cta = d["cuts"], d.get("cta") or {}
meta = d.get("meta") or {}
# 착지 카드는 둘 다 있을 때만 나간다 — 행동만 있으면 잔소리, 속마음만 있으면 감상이다.
# 길이는 `meta.landSec`(기본 4.5초). 🔴 `make-srt.py` 와 **같은 기본값**이어야 SRT 가 안 밀린다.
# 착지 카드 길이 — `meta.landSec` 이 있으면 쓰고, 없으면 **글자수로 계산**한다.
# 계약(S29)이 2.5~4.0초 범위를 강제한다: 정지 화면이 길면 리듬이 죽는다(2026-08-18 사용자 지적).
def _land():
    # 🔴 **열린 착지만** 정지 카드를 남긴다 (ADR-0032 ④). 닫힌 착지는 착지 문구가
    # 마지막 컷 자막으로 흡수되므로 카드가 없다 — 계약 S29 가 landSec 을 오히려 반려한다.
    # 길이는 계산하지 않고 **고정**이다: 꼬리 예산이 5초뿐이고 CTA 가 2.5초를 쓰므로
    # 착지에 남는 건 2.5초 하나다. 계산할 게 없어졌으므로 계산을 지웠다.
    if str(meta.get("landing") or "resolved") != "open":
        return 0.0
    return float(meta.get("landSec") or LAND_STILL)


LAND_STILL = 2.5   # check-storyboard.py 의 LAND_STILL 과 **같은 값**이어야 한다
LAND = _land()


def dur(p):
    return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                 "-of", "csv=p=0", p], capture_output=True, text=True).stdout.strip() or 0)


def lines_of(c):
    vo = c.get("vo")
    return vo if isinstance(vo, list) else ([vo] if vo else [])


# 🔴 커버는 **1프레임**이다 (2026-08-19 사용자 지시 「영상 들어가자마자 재생되도록」).
#    1.0초로 두면 클립이 밑에서 움직여도 화면은 «제목판»으로 읽힌다 — 인스타는 0.5초에
#    넘길지 정하는데 그 1초가 통째로 제목이었다. 훅 규칙(0.5초 안에 화면이 바뀐다)을
#    커버가 정면으로 깨고 있었다.
#    1프레임만 남기는 이유: 인스타는 **첫 프레임을 기본 썸네일**로 쓴다. 그러니 제목은
#    썸네일에만 남고 시청자는 0초부터 움직임을 본다 — 둘 다 얻는다.
# 🔴 **1 → 0** (2026-08-27 사용자 「썸네일과 실제 릴스 사이에 예전 제목이 살짝 프레임으로
#    보이는데, 그거 프레임 컷 없애야지」 · ADR-0097).
#    위 문단의 근거가 죽었다: 2026-08-26 부터 커버는 `scripts/prepend-cover.sh` 가
#    **영상 머리 0.4초**로 굽는다(Buffer 가 커스텀 썸네일을 거절해서 · EXTERNAL-FACTS).
#    그래서 「첫 프레임이 썸네일」을 covov 가 맡을 일이 없어졌는데 **1프레임이 남아 있었고**,
#    그 1프레임은 `.frame.ov`(옛 세로중앙·흰 앞줄)라 새 커버 규격(`free` · 금색 앞줄)과
#    **디자인이 다르다.** 실측: 커버(f0~11) → **f12 옛 제목 한 장** → 본문(f13~).
#    33ms 라 «깜빡»으로 보이고, 사용자가 그걸 잡았다.
#    🔴 0 이면 오버레이도 자막 밀기(아래 `start = max(...)`)도 자동으로 없다.
COVER_FRAMES = 0
# 🔴 썸네일 띠가 덮는 프레임 수 — 0.4초(12f @30fps). publish-buffer 의
#    BUFFER_THUMBNAIL_MS=200 이 그 한가운데를 가리킨다(둘은 계약 관계다).
THUMB_FRAMES = 12
CLIP_SEC = 5.04
errs, out = [], []
for c in cuts:
    n, sec = c["n"], c["sec"]
    # 🔴 **클립은 `cuts[].clip` 이 정한다** (2026-08-24). 기본값은 컷 번호다.
    #    옛 동작은 «컷 번호로만» 집는 것이었고, ADR-0043 은 `cuts[].clip` 을 «생성
    #    단계에서 묶는 표시일 뿐 합성이 읽는 값이 아니다»라고 적어뒀다. 그게 함정이었다:
    #    한 항목이 3컷이 되면서(ADR-0044) 대본은 «cuts 2·3·4 → clip 2» 로 **맞게** 묶여
    #    있는데 합성은 v-2·v-3·v-4 를 집었고, v-4 에는 다음 항목 그림이 들어 있었다.
    #    실측(거짓말 편): 3위 해석 컷에 2위 클립이, 1위 세 컷 전부에 **연구 구간의
    #    «책 읽어주기» 클립**이 깔렸다. 자막은 1위를 말하는데 화면은 딴 이야기였다.
    #    사용자가 영상을 보고 잡았다 — 기계 게이트는 전부 통과했다(길이·치수·오디오만 본다).
    #    👉 대본이 «어느 클립인가»를 이미 알고 있으면 그걸 읽는다. 없으면 옛 동작 그대로다.
    # 🔴 **이름을 여기서 조립하지 않는다** (2026-08-28). 전에는 `v-{n}.mp4` 를 박아
    #    뒀는데, 2026-08-27(`d7ebcb8`)부터 굽는 쪽이 `cut{n}.mp4` 로 옮겨서 **새 편은
    #    컷마다 «없음»으로 반려**됐다 — `recompose-reel.sh`(글자만 고쳐 다시 굽는 길)가
    #    통째로 막혀 있었다. 재고가 돌아간 건 사람이 `cut*` 를 `v-*` 로 손으로 복사해
    #    뒀기 때문이다. 이제 `_clip_path` 가 cut{n} → cut{n}.raw → v-{n}(재고) 순으로 준다.
    clip = clip_path(D, c.get('clip', n))
    # 제목 카드는 자기 클립이 없다 — **첫 장면 클립을 배경으로 쓴다.**
    # 정지 이미지로 깔면 오프닝부터 화면이 멈춘다(드라마 구조의 전제가 깨진다).
    if clip is None and c.get("kind") == "title":
        clip = clip_path(D, 1)
    # 🔴 **연구 컷은 클립을 새로 굽지 않고 앞 컷 것을 되쓴다** (2026-08-22 · ADR-0043).
    # 연구 카드는 반투명 스크림 위에 뜨는 «창»이라 뒤 장면이 그대로 살아 움직인다.
    #   · 새로 구우면 → 카드에 가려 거의 안 보이는 그림에 7.5크레딧씩(편당 30~45)
    #   · 정지 이미지를 깔면 → 정지 예산이 죽는다 (실측 39%. 첫 시도가 이것이었다)
    # 그래서 **앞 컷의 클립을 되쓴다** — 0원이고, 뒤가 움직인다. 같은 클립이 연달아
    # 나오므로 컷마다 다른 구간을 집어(clipFrom 스태거) 같은 동작이 반복되지 않게 한다.
    # 🔴 **한 항목은 클립 하나를 나눠 쓴다** (2026-08-23 · ADR-0044).
    # 골격이 [호명][실물][해석] 3컷이 되면서 컷 번호는 셋인데 클립은 항목당 하나다.
    # 레퍼런스도 한 항목이 «끊기지 않는 한 장면»이라 이게 맞는 그림이다(S42 가 항목 안
    # 점프를 면제하는 이유와 같다). 없으면 **그 항목의 첫 컷 클립**을 되쓴다 —
    # 구간은 이미 clipFrom 으로 갈라져 있어 같은 그림이 반복되지 않는다.
    if clip is None and c.get("rank"):
        _first = next((x for x in cuts if x.get("rank") == c["rank"]), None)
        if _first:
            clip = clip_path(D, _first["n"])
    if clip is None and c.get("rcard"):
        _prev = [p for p in (clip_path(D, k) for k in range(n - 1, -1, -1)) if p]
        if not _prev:
            errs.append(f"컷{n}: 연구 컷인데 되쓸 앞 클립이 없다"); continue
        clip = _prev[0]
        _rc_seen = sum(1 for x in cuts if x.get("rcard") and x["n"] < n)
        _room = max(0.0, (dur(clip) or 5.0) - sec - 0.1)
        # 🔴 **스태거는 0 에서 시작하지 않는다** (2026-08-26 · 사용자 「선생님이 뒤에서
        #    말할 때 이미지가 이상하게 바꼈다」). `(_rc_seen % 3) * 1.4` 는 **세 번째
        #    연구 컷마다 0 으로 되감긴다.** 그런데 정지 파이프라인(stills-to-clips.sh)은
        #    클립 **머리 CROSSFADE(0.25초)** 에 앞 컷 그림→이 컷 그림 페이드를 굽는다.
        #    그래서 되감기 0 인 연구 컷은 «앞 장면에서 페이드인» 하는 구간에서 열리고,
        #    연구 카드가 떠 있는 한복판에서 배경 그림이 **한 번 더 바뀐다.**
        #    실측: 거짓말 컷13 · 마트 컷11 이 정확히 그 자리였다.
        #    👉 페이드 구간을 넘긴 자리에서 시작한다. 클링(움직이는) 편은 어느 구간을
        #    집어도 되므로 이 오프셋이 아무것도 안 깨뜨린다.
        _XF = 0.4      # stills-to-clips.sh CROSSFADE(0.25) 보다 넉넉히
        c["clipFrom"] = round(min(_room, _XF + (_rc_seen % 3) * 1.4), 2)
    # 🔴 **클립이 없는 컷은 앞 컷 것을 되쓴다** (2026-08-23). 골격이 자라면서 컷 수가
    # 클립 수를 넘는 자리가 계속 생긴다 — 연구 구간(ADR-0043) · 항목 3컷(ADR-0044) ·
    # 착지 결론. 그때마다 «클립 없음»으로 죽이면 사람이 매번 파일을 복사해야 하고,
    # 실제로 오늘 세 번 그걸로 합성이 멈췄다. 클립을 새로 굽는 건 7.5크레딧이고
    # 되쓰는 건 0원이다 — **화면에 필요한 건 «움직이는 배경»이지 새 그림이 아니다.**
    if clip is None:
        _back = [p for p in (clip_path(D, k) for k in range(n - 1, -1, -1)) if p]
        if _back:
            clip = _back[0]
        else:
            errs.append(f"컷{n}: 클립 없음 — {D}/clips/ 에서 "
                        f"{' · '.join(clip_names(n))} 를 찾았다 (되쓸 앞 클립도 없다)")
            continue

    # 🔴 «옆에 더 새 클립이 있는데 옛것을 집는» 사고를 막는다 (2026-08-20 실측).
    #    태우는 스크립트가 `cut{n}.mp4` 로 저장했는데 합성은 `v-{n}.mp4` 를 찾았다.
    #    둘 다 **있어서** 합성이 성공했고, 옛 그림으로 만든 클립이 그대로 나갔다 —
    #    길이·해상도·오디오 검사를 **전부 통과**해서 필름스트립을 뜨기 전엔 안 보였다.
    #    👉 이름이 갈리는 자리는 «없음»이 아니라 «둘 다 있음»이 위험하다.
    # 🔴 이제 «없음»이 아니라 **«둘 다 있음»** 만 남았다 — 위 resolver 가 순서대로 고르므로
    #    못 찾는 일은 없고, 위험한 건 옆에 더 새 파일이 갈린 이름으로 앉아 있는 경우다.
    #    (2026-08-28: 비교 대상이 늘 없어서 이 검사도 뜻이 없었다 — 한쪽이 영영 없었다.)
    _mine = clip_all(D, n)
    _newer = ([p for p in _mine[1:] if os.path.getmtime(p) > os.path.getmtime(clip) + 1]
              if clip in _mine else [])
    if _newer:
        errs.append(f"컷{n}: clips/{os.path.basename(_newer[0])} 가 "
                    f"{os.path.basename(clip)} 보다 새롭다 — 어느 쪽이 진짜인지 정하고 "
                    f"{os.path.basename(clip)} 로 놓으세요")
        continue

    # 🔴 컷 길이가 클립보다 길면 ffmpeg 는 **조용히 클립 길이만큼만** 낸다.
    # 에러도 경고도 없고, 최종 길이가 짧아진 뒤에야 알게 된다. 대사도 같이 잘린다
    # (2026-08-08 실측: 41초로 짰는데 36.1초가 나왔고 컷2·4·6이 5.04초에서 끊겼다).
    # 🔴 **클립의 어느 구간을 쓸지** (2026-08-17 신설 · `clipFrom`).
    # Kling 은 5초에 움직임을 **균등 배분**한다. 컷이 3초면 앞 60% 만 쓰이고,
    # 훅 컷의 첫 0.5초는 사실상 정지다 — 1호에서 실측으로 확인한 미달이 이것이었다.
    # 뒷구간을 쓰면 같은 클립으로 «이미 움직이는 중»을 얻는다. 재생성이 0원이다.
    cf = float(c.get("clipFrom", 0) or 0)
    cd_ = dur(clip)
    # 🔴 컷이 클립보다 긴 것은 이제 **정상**이다(음성이 길이를 정하므로). 아래에서 늘려 채운다.
    #    `voSec` 이 없는 편(자막만)에서는 옛 규칙 그대로 — 그 편은 컷이 클립을 넘으면 잘린다.
    if cd_ and not c.get("voSec") and cf + sec > cd_ + 0.05:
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
    # 🔴 **슬로모·tpad 폐지** (ADR-0032 ③ · 2026-08-18).
    # 전에는 컷이 클립보다 길면 ① 1.25배까지 setpts 로 늘리고 ② 나머지를 tpad 로
    # 마지막 프레임 정지로 때웠다. 그 결과를 freezedetect 로 재니 재고 4편이
    # **48.8~67.4% 가 정지 화면**이었다 — 꼬리가 아니라 컷 한가운데서 얼어 있었다.
    # 이제 늘리지 않는다. 넘치면 계약(S38)이 대본에서 먼저 죽이고, 여기까지 왔다면
    # 계약을 우회한 것이므로 **합성이 죽는 게 맞다.**
    avail = round((cd_ or CLIP_SEC) - cf, 2)
    if sec > avail + 0.05:
        errs.append(f"컷{n}: {sec}초인데 클립 가용은 {avail}초 — 슬로모·정지 보정은 "
                    f"폐지됐습니다(ADR-0032). 자막을 줄이거나 클립을 새로 구우세요")
    vf = [f"scale={W}:{H}:force_original_aspect_ratio=increase", f"crop={W}:{H}",
          f"fps={FPS}", "setsar=1"]
    fg = [f"[0:v]" + ",".join(vf) + "[v0]"]
    label, idx = "v0", 1
    # 🔴 커버(제목)를 **첫 컷 위에** 얹는다 (ADR-0032 ④). 앞에 정지로 붙이지 않는다 —
    #    정지가 훅 맨 앞에 오면 「0.5초에 화면이 바뀐다」가 원천적으로 불가능하다.
    if COVER_FRAMES > 0 and n == cuts[0]["n"] and os.path.exists(f"{D}/frames/f-covov.png"):
        ins += ["-i", f"{D}/frames/f-covov.png"]
        fg.append(f"[{label}][{idx}:v]overlay=0:0:"
                  f"enable='lt(n,{COVER_FRAMES})'[v{idx}]")
        label = f"v{idx}"; idx += 1
    # 🔴 **썸네일 띠** — 첫 컷 앞 THUMB_FRAMES 동안 «띠만 높인 같은 프레임»을 얹는다
    #    (2026-08-26 사용자 「첫장 썸네일만 … 원컷으로 보이게 해서, 영상 진입하면 399px 로
    #    보이고 그리드에서는 480px 로」). 그리드는 위 240px 을 버려 399px 띠의 금색 앞줄이
    #    잘리는데, 영상 띠를 키우면 화면 25% 를 늘 덮는다 — 둘을 시간으로 가른다.
    #    🔴 자막 오버레이 **뒤**에 얹는다: 첫 컷 첫 자막(f-0-0)이 399px 띠를 들고 있어서,
    #    먼저 얹으면 그 위에 옛 띠가 다시 그려진다. 순서가 이 장치의 전부다.
    #    🔴 0.4초인 이유는 1프레임(42ms)이 **인스타 재인코딩에 놓인다**는 실측이다
    #    (2026-08-26 «친구가안놀아준대» 그리드 잘림 — 옛 covov 가 1프레임이었다).
    # 🔴 자막 자리는 **음성 길이**가 정한다 (`voSec` · fit-to-voice.py). 없으면 균등 분할.
    #   균등 분할은 «묵음으로 읽는» 편에서만 맞다. 목소리를 얹으면 줄마다 길이가 달라서
    #   균등하게 자르는 순간 자막이 말과 어긋나고, 그 어긋남은 컷마다 누적된다.
    vs = c.get("voSec") or []
    share = sec / max(1, len(ls))
    bounds = []
    acc = 0.0
    for i in range(max(1, len(ls))):
        w = float(vs[i]) if i < len(vs) else share
        bounds.append((acc, acc + w)); acc += w
    for i in range(max(1, len(ls))):
        png = f"{D}/frames/f-{n}-{i}.png"
        if not os.path.exists(png):
            errs.append(f"컷{n}-{i}: frames/f-{n}-{i}.png 없음"); continue
        start, end = bounds[i]
        # 🔴 커버 프레임에는 자막·제목 띠를 얹지 않는다 (2026-08-19 사용자 판정
        #    「훅 커버는 제목만 있어야 하는데 캡션이랑 상단 제목도 있어서」).
        #    f-covov(스크림+큰 제목+Little Tale)와 f-0-0(띠+자막)이 프레임0 에 **같이**
        #    얹혀 제목이 두 번 나왔다. 컷0 첫 자막의 시작을 커버 다음 프레임으로 민다.
        if n == cuts[0].get("n") and i == 0:
            start = max(start, COVER_FRAMES / FPS)
        ins += ["-i", png]
        # 🔴 **자막 두 장이 한 프레임에 같이 얹혔다** (2026-08-26 사용자 판정 「2개 자막이
        #    섞여 있고 빛의 강도도 다르다 · 많은 부분에서 이런 현상이 발생 중」).
        #    옛 식: `between(t, start, end)`.
        #      ① ffmpeg 의 `between` 은 **양끝을 다 포함**한다. 그런데 자막 칸은 맞닿아
        #         있다(`voSec` 합 == `sec`, 실측 15컷 전부 차이 0.000) — i 번 줄이 [a,b],
        #         i+1 번 줄이 [b,c] 라 **t=b 인 프레임에서 둘 다 켜진다.**
        #      ② `:.2f` 반올림이 그걸 더 벌린다. 30fps 는 프레임 간격이 0.0333초라
        #         0.01 로 끊으면 경계가 최대 한 프레임 더 밀린다.
        #    자막 PNG 는 **화면 전체 스크림**을 품고 있어서 두 장이 겹치면 스크림이 두 번
        #    먹는다 — 글자가 둘 다 비치고 **화면이 한 겹 더 어두워진다.** 자막이 바뀌는
        #    자리마다(이 편은 24곳) 1~2 프레임씩 번쩍인다.
        #    🔴 이 레포는 **같은 병을 한 번 고쳤다** — 위 237행 주석의 「커버와 자막이
        #    프레임0 에 같이 얹혀 제목이 두 번 나왔다」가 그것이다. 그때는 커버 쪽만
        #    고쳤고 **자막↔자막 경계는 그대로 뒀다.**
        #    👉 시간이 아니라 **프레임 번호**로 끊는다. 반올림이 없고, 경계가 겹칠 수 없다.
        #       마지막 줄만 위 끝을 안 건다 — 반올림으로 꼬리 한 프레임이 «자막 없음»이
        #       되면 그것도 같은 번쩍임이다.
        n0 = int(round(start * FPS))
        n1 = int(round(min(end, sec) * FPS)) - 1
        if i == max(1, len(ls)) - 1:
            _en = f"gte(n,{n0})"
        else:
            _en = f"between(n,{n0},{max(n1, n0)})"
        fg.append(f"[{label}][{idx}:v]overlay=0:0:enable='{_en}'[v{idx}]")
        label = f"v{idx}"; idx += 1

    # 🔴 **선생님 입 모션** (2026-08-22 사용자 지시 「입이 움직이는 것처럼 진짜 말하는 것처럼」).
    # 연구 컷에만 붙는다. `f-mouth-m1|m2.png` 는 선생님만 든 투명 프레임이라, 얹으면
    # 그 자리의 입만 바뀐다(같은 CSS 로 그렸으니 자리가 어긋날 수가 없다).
    # 3단 순환: 다문(원본 프레임) → 반쯤(m1) → 활짝(m2) → 반쯤(m1). 한 바퀴 MOUTH_HZ 초.
    # 🔴 자막이 없는 구간에는 안 붙인다 — 말이 없는데 입이 움직이면 더 이상하다.
    if c.get("rcard") and ls:
        _m1, _m2 = f"{D}/frames/f-mouth-m1.png", f"{D}/frames/f-mouth-m2.png"
        if os.path.exists(_m1) and os.path.exists(_m2):
            P = 0.30                      # 한 바퀴(초) — 사람 말 속도에 맞춘 값
            for _mp, _lo, _hi in ((_m1, 0.25, 0.50), (_m2, 0.50, 0.75), (_m1, 0.75, 1.00)):
                ins += ["-i", _mp]
                # 🔴 입 모션도 **반열린 구간**이다 (2026-08-26 · 자막과 같은 병).
                #    옛 식은 (0.25,0.50)·(0.50,0.75) 를 `between` 으로 끊었는데 양끝을
                #    다 포함해서 mod(t,P)==0.50 인 프레임에 m1·m2 가 **같이** 얹혔다.
                fg.append(f"[{label}][{idx}:v]overlay=0:0:enable='"
                          f"gte(mod(t,{P}),{P*_lo:.3f})*lt(mod(t,{P}),{P*_hi:.3f})'[v{idx}]")
                label = f"v{idx}"; idx += 1

    if n == cuts[0].get("n") and os.path.exists(f"{D}/frames/f-ttlband.png"):
        ins += ["-i", f"{D}/frames/f-ttlband.png"]
        fg.append(f"[{label}][{idx}:v]overlay=0:0:"
                  f"enable='lt(n,{THUMB_FRAMES})'[v{idx}]")
        label = f"v{idx}"; idx += 1

    seg = f"{WORK}/seg-{n}.mp4"
    # 🔴 `-t` 는 **출력 쪽**에 둔다. tpad 가 있던 시절 입력 쪽에 두면 결과가 요청보다
    # 길어졌다(실측: 컷0 6.59초 요청 → 7.10초). tpad 는 ADR-0032 로 폐지됐지만
    # **자리는 그대로 둔다** — 출력 쪽이 언제나 맞고, 되돌리면 그 버그가 되살아난다.
    cmd = ["ffmpeg", "-nostdin", "-y"] + ins + [
        "-filter_complex", ";".join(fg), "-map", f"[{label}]", "-an",
        "-t", str(sec),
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
    # 🔴 **CTA 모션 전부 제거** (2026-08-23 사용자 지시 「마지막 CTA 모션 줌도 없애」).
    # 버튼 펄스에 이어 줌까지 뺀다 — 마지막 화면은 «읽는 자리»지 «보는 자리»가 아니다.
    # 정지 예산(ship-check ③-2)은 꼬리 5초를 이미 허용하므로 게이트도 안 걸린다.
    still(f"{D}/frames/f-cta.png", cta["sec"], "seg-cta.mp4", "CTA")

# 🔴 커버는 더 이상 «영상 앞의 정지»가 아니다 (ADR-0032 ④ · 2026-08-18).
# 2026-08-18 오전에 사용자 지시로 맨 앞에 정지 1.5초를 붙였는데, 같은 날 저녁 실측이
# 그 판단을 뒤집었다:
#   · 제목은 이미 `.ttl` 띠로 **전 컷 100% 구간**에 있다 → 정지 커버는 제목을 두 번 말한다
#   · 그 정지가 하필 **훅 맨 앞**이라 「0.5초에 화면이 바뀐다」가 원천적으로 불가능했다
# 이제 첫 컷 클립 **위에 1프레임만** 얹는다 — 썸네일에는 제목이 잡히고 재생은 0초부터 움직인다.
# 「초입처럼」이라는 원래 요구는 그대로 산다. `cover.png` 썸네일 파일도 그대로 나간다.
COVER = 0.0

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
# 🔴 **더킹은 2026-08-26 에 폐지됐다** (ADR-0076) — 말이 멈출 때마다 음악을 되올려서
#    「음성과 노래가 섞인다」로 들렸다. 지금은 본문 고정 + CTA 램프다. 이 줄은
#    «왜 한때 눌렀나»의 이력으로 남긴다.
# 🔴 **자막 자리(`voSec`)가 음성 위치를 정한다** (2026-08-18).
# 전에는 여기서 `dur(vp) + GAP` 으로 음성을 따로 쌓았는데, 자막 자리는 `voSec`(= 음성 + 0.15)
# 으로 잡히고 음성은 GAP(0.45)으로 쌓여서 **줄마다 0.3초씩 벌어졌다.** 컷 안에서 셋째 줄이면
# 0.6초 어긋난다 — 사용자가 본 「자막과 음성이 안 맞는다」가 이것이었다.
# 상수 두 개를 맞추는 대신 **하나를 지웠다**: 자리에서 시작 시각을 그대로 읽는다.
# 그래서 자막이 뜨는 순간과 말이 시작하는 순간이 **구조적으로 같다.**
# 🔴 커버가 앞에 붙으면 대사도 그만큼 뒤로 민다 — 안 밀면 첫 대사가 커버 위에서 나온다
voices, t0 = [], 0.0   # 커버가 앞에 안 붙으므로 대사는 0초부터다
for c in cuts:
    vs = c.get("voSec") or []
    acc = 0.0
    for i, _ in enumerate(lines_of(c)):
        vp = f"{D}/voice/v-{c['n']}-{i}.mp3"
        w = float(vs[i]) if i < len(vs) else (c["sec"] / max(1, len(lines_of(c))))
        if os.path.exists(vp):
            voices.append((vp, t0 + acc))
        acc += w
    t0 += c["sec"]
total = t0 + LAND + cta.get("sec", 0)
bgm = f"{D}/bgm.mp3" if os.path.exists(f"{D}/bgm.mp3") else None

# 🔴 효과음 — **컷 전환마다 자동으로** 깐다 (ADR-0034 ③). 대본에 `sfx` 필드가 없다:
#    사람이 컷마다 적게 만들면 안 적는다(ADR-0018 ① 파생 원칙). 컷이 이미 들고 있는
#    `seg`·`reveal`·`rank` 로 고른다.
#    첫 컷(0초)에는 안 깐다 — 0초 타격음은 훅을 가린다.
# 🔴 상대경로다. 이 파이썬은 히어독(stdin)으로 도는데 그때 `__file__` 이 «<stdin>» 으로
#    **정의돼 있어서**, abspath 로 루트를 찾으려다 레포 밖(~/dev)을 가리켰다.
#    셸이 이미 `cd "$ROOT"` 를 했으므로 상대경로가 맞고 더 짧다.
SFX_DIR = os.path.join("brand", "sfx")


def sfx_for(c):
    if c.get("reveal") or c.get("rank"):
        return "pop"
    if c.get("seg") in ("H", "P"):
        return "soft"
    return "tick"


sfx = []
_t = 0.0
for _i, c in enumerate(cuts):
    if _i:                       # 0초는 건너뛴다
        _p = os.path.join(SFX_DIR, sfx_for(c) + ".wav")
        if os.path.exists(_p):
            sfx.append((_p, _t))
    _t += c["sec"]

if not voices and not bgm and not sfx:
    out.append(f"mv {shlex.quote(f'{WORK}/mute.mp4')} {shlex.quote(f'{D}/reel.mp4')}")
    out.append("echo '  · 오디오 없음 — 무음으로 출력'")
else:
    ins = ["-i", f"{WORK}/mute.mp4"]
    idx = 1
    bgm_idx = None
    if bgm:
        ins += ["-i", bgm]; bgm_idx = idx; idx += 1
    # 🔴 **앰비언스** — 그 편의 «방 소리» (2026-08-20 신설 · `gen-ambience.py`).
    #    사운드 디자인 6층 중 우리에게 없던 층이다. 마트편은 부모 수치심 편인데
    #    **마트 소리가 없었다** — 그림엔 구경꾼을 넣고 소리엔 안 넣었다.
    #    BGM 보다 **더 아래**로 깐다: 앰비언스가 «들리면» 그건 이미 실패다.
    # 🔴 **의도적 침묵** — 반전(turn) 직전 한 박자. 사운드 6층의 마지막 자리다.
    #    `REEL-SITCOM` §1 이 「반전 직전 0.35초 무음 → 스팅이 «사이»를 만든다」로 적어뒀는데,
    #    그건 옛 사인파 BGM(`build_sc`)에만 구현돼 있었고 **Lyria 로 갈면서 사라졌다.**
    #    규칙은 문서에 남고 구현만 없어지는 형태 — 이 레포가 여러 번 겪은 것이다.
    #    이제 믹스에서 만든다: turn 컷이 시작하기 직전 구간에서 음악·앰비언스를 죽인다.
    #    (대사는 안 건드린다 — 침묵은 «배경이 빠지는 것»이지 말이 끊기는 게 아니다)
    HUSH = 0.35
    hush_at = None
    _t = float(meta.get("coverSec") or 0)
    for _c in cuts:
        if _c.get("kind") != "scene":
            continue
        if _c.get("beat") == "turn":
            hush_at = max(0.0, _t - HUSH)
            break
        _t += float(_c.get("sec") or 0)

    amb = f"{D}/ambience.mp3" if os.path.exists(f"{D}/ambience.mp3") else None
    amb_idx = None
    if amb:
        ins += ["-i", amb]; amb_idx = idx; idx += 1
    parts, labels = [], []
    for k, (vp, start) in enumerate(voices):
        ins += ["-i", vp]
        ms = int(round(start * 1000))
        parts.append(f"[{idx+k}:a]adelay={ms}|{ms}[d{k}]")
        labels.append(f"[d{k}]")
    # 🔴 효과음도 **대사와 같은 묶음**에 넣는다. 따로 얹으면 더킹 사이드체인에 안 걸려
    #    BGM 만 눌리고 효과음이 말을 덮는다 — ADR-0020 이 음원을 우리가 굽기로 한 이유
    #    (*"인스타 노래로 하니까 대사가 잘 안 들려서"*)를 그대로 재현하는 셈이다.
    _off = idx + len(voices)
    for k, (sp, start) in enumerate(sfx):
        ins += ["-i", sp]
        ms = int(round(start * 1000))
        parts.append(f"[{_off+k}:a]adelay={ms}|{ms}[s{k}]")
        labels.append(f"[s{k}]")
    if labels:
        # ⚠️ ffmpeg 는 라벨을 한 번만 소비한다 → 더킹과 최종 믹스에 둘 다 쓰려면 asplit
        parts.append("".join(labels) + f"amix=inputs={len(labels)}:normalize=0,asplit=2[vo1][vo2]")
    if bgm and labels:
        # 🔴 BGM 기준 레벨. **환경변수로 뺀 이유는 귀로 골라야 하기 때문이다** —
        #    필터 그래프만 보고 「-6dB 다」로 단정하면 안 된다(뒤에 사이드체인이 또 누른다).
        #    완성본 실측(2026-08-19): 빈 구간의 음악이 말보다 **깜깜한방 4.3dB · 미워 1.9dB**
        #    낮았다. 실무 권고는 **15dB 이상**이고 15dB 미만이면 마스킹이라고 한다.
        #    기본값은 그대로 둔다(0.5) — 바꾸는 건 청음으로 정한다: LT_BGM_VOL=0.18 로 A/B.
        #    🔴 기본값을 0.5 → **0.25** 로 내린다 (2026-08-20). 0.5 는 완성본 실측에서
        #    음악이 말보다 **4.3dB(미워는 1.9dB)** 밖에 안 낮았다 — 실무 권고는 15dB 이상이다.
        #    0.25 에서 9.9dB 가 되고 **말 레벨은 안 움직인다**(-20.8 → -21.1dB). 손해가 없다.
        #    환경변수로 남겨두는 건 A/B 를 위한 것이지 편마다 다르게 쓰라는 뜻이 아니다 —
        #    편마다 음악 크기가 다르면 피드에서 «같은 계정»으로 안 들린다.
        _bgv = float(os.environ.get("LT_BGM_VOL", "0.25"))
        _hush = ""
        if hush_at is not None:
            # between(t,a,b) 구간에서만 0 — 나머지는 그대로. 대사에는 안 건다.
            _hush = f",volume='if(between(t,{hush_at:.2f},{hush_at + HUSH:.2f}),0,1)':eval=frame"
        # 🔴 **BGM 도 돌린다** (2026-08-26 · 사용자 「화면이 끊겼다가 나온다」).
        #    실측: 거짓말 편 `bgm.mp3` 가 **35.70초**인데 영상이 **38.60초**였다 —
        #    마지막 **2.90초(착지 + CTA)에 음악이 통째로 없었다**(완성본 35.90초부터
        #    2.68초 연속 -44dB 미만). 음원은 옛 길이로 구워졌는데 음성을 다시 구우면서
        #    편이 길어진 것이다. **편 길이는 앞으로도 계속 움직인다** — 그때마다 음원을
        #    다시 굽게 두면 같은 사고가 반복된다.
        #    👉 앰비언스가 이미 하는 것(아래 `aloop`)을 BGM 도 한다. 음원이 영상보다
        #    길면 `atrim` 이 자르고, 짧으면 이어 붙는다 — 어느 쪽이든 빈 자리가 없다.
        #    🔴 454행 주석의 «착지·CTA 에 음악이 없었다» 와 **같은 증상, 다른 원인**이다.
        #    그때는 사이드체인이 제어 신호에서 끊긴 것이었고 이번엔 음원이 짧은 것이다.
        # 🔴 **음원의 «어디서부터» 쓰는지를 편이 정한다** (2026-08-27 · `meta.bgmFrom`).
        #    실측 계기: 사용자 「음악이 잘 쭉 잘 깔린게 맞나? 앞에서 좀 버벅거리는거같아서」.
        #    위험한물건 편 `bgm.mp3` 를 1초 구간으로 재니 **앞 19초가 성겼다** —
        #      0s −21.0 · 1s −32.6 · 2s −29.4 · 6s −29.8 · 12s −27.2 · 14s −25.3 · 18s −25.9
        #    그런데 20초 뒤는 −17~−13dB 로 고르다. Lyria 가 «도입부→전개»로 굽기 때문이고,
        #    우리는 그 도입부를 **대사 밑에** 깔고 있었다. 곡이 들락날락하는 것이지
        #    합성이 끊긴 게 아니라서 어느 게이트도 안 걸렸다 — 귀로만 잡힌다.
        #    👉 `aloop` 이 이미 무한 반복이므로, **시작점만 옮기면** 편 전체가 고른 구간을 쓴다.
        #    기본값 0 이라 옛 편은 한 프레임도 안 바뀐다.
        _bgf = float((meta.get("bgmFrom") or 0))
        _bgcut = f"atrim=start={_bgf:.2f},asetpts=N/SR/TB," if _bgf > 0.01 else ""
        parts.append(f"[{bgm_idx}:a]{_bgcut}volume={_bgv}{_hush},"
                     f"aloop=loop=-1:size=2e9,atrim=0:{total:.2f}[bg]")
        # 🔴 제어 신호(대사)를 **영상 끝까지 늘린다** (2026-08-18 실측으로 생긴 것).
        #    (옛 사이드체인 시절 이력 · ADR-0076 으로 폐지) 두 입력 중 하나가 끝나면 **출력도 끝났다** — 마지막 대사가
        #    18초에 끝나면 BGM 도 거기서 잘려서 **착지·CTA 에 음악이 없었다.**
        #    사용자 지적: «끝까지 CTA 까지 노래를 입혀야 해». 무음 패딩이면 더킹은 안 걸린다.
        # 🔴 제어 신호도 **소비자 수만큼 쪼갠다** (2026-08-20 실측). 앰비언스를 넣으며
        #    `[vo1p]` 를 더킹 두 곳에 그냥 썼더니 «matches no streams» 로 합성이 죽었다 —
        #    위 335행이 같은 규칙을 이미 적어뒀는데 새 소비자를 붙이며 어겼다.
        #    👉 라벨을 새로 소비할 때마다 «이 라벨을 이미 누가 먹었나»를 본다.
        # 🔴 제어 신호(`[vo1p]`·`[vo1q]`)는 **더킹을 걷으며 소비자가 사라졌다** (2026-08-26).
        #    라벨을 만들어 두고 안 쓰면 ffmpeg 가 «Output pad not connected» 로 죽는다 —
        #    335행이 적어 둔 규칙(«라벨을 새로 소비할 때마다 누가 먹었나 본다»)의 반대편이다:
        #    소비자가 없어지면 **라벨도 같이 지운다.** `[vo1]` 은 asplit 의 한쪽이라
        #    여기서 버려야 하고, anullsink 가 그 일을 한다.
        parts.append("[vo1]anullsink")
        # 🔴 **회복은 «줄 사이 쉼»보다 짧아야 한다** (2026-08-26 · 사용자 「화면이
        #    끊겼다가 나온다」). 옛 값 release=350ms 는 쉼이 **0.40초**이던 시절 값이다.
        #    오늘 `fit-to-voice` GAP_MAX 가 0.40 → **0.18** 로 줄면서(사용자 「자막과
        #    실제 음성이 동시에 넘어가지 않아」) **회복이 쉼보다 두 배 길어졌다** —
        #    BGM 이 한 번 눌리면 다음 대사까지 못 올라오고, 그래서 말이 없는 순간마다
        #    바닥이 통째로 비었다. 실측(거짓말 편): 38.6초에 **-44dB 미만 구간 30개 ·
        #    합 7.66초**, 하위10% -55.3dB. 사용자가 그중 둘을 집어냈다.
        #    🔴 **앰비언스는 이 자리를 못 메운다** — `volume=0.12` 를 먹이면 더킹 **이전에
        #    이미 -52.8dB** 다(원본 중앙값 -34.4dB). 「있는 줄 모르게 있는」이 설계 의도라
        #    레벨은 안 올린다. 바닥을 지키는 건 BGM(0.25 → -33.8dB) 몫이다.
        #    👉 release 350 → 100ms. 쉼 0.18초 안에 다 올라온다.
        #    🔴 threshold·ratio·volume 은 **안 건드린다** — 청음으로 고른 값이다(438~447행).
        #       고친 것은 «시간»뿐이고, 시간은 GAP_MAX 와 **계약 관계**다.
        # 🔴 **더킹을 걷고 «본문 잔잔 → CTA 에서 커짐»으로 바꾼다** (ADR-0076 · 사용자 확정:
        #    「음성과 노래가 섞이는데 … 그냥 CTA 까지는 노래가 잔잔하게 깔리고 CTA 때만
        #    노래가 커지는 구조는 어때?」).
        #    🔴 더킹이 «섞인다»의 원인이었다 — 사이드체인은 말이 멈출 때마다 음악을
        #    **되올린다.** 줄 사이 0.18초마다 음량이 오르내리니 배경이 아니라 «움직이는
        #    소리»가 되고, 그게 말과 겹쳐 들린다. 회복 시간을 아무리 맞춰도(오늘 350→100ms)
        #    오르내림 자체는 남는다 — 손잡이가 틀린 자리였다.
        #    👉 본문에서는 **고정 레벨**로 깔고(오르내림 0), CTA 에서 한 번만 올린다.
        #    말이 없는 CTA 는 음악이 커져도 안 겹치고, «끝났다»를 소리로 알리는 자리다.
        #    🔴 사이드체인이 사라지면서 딸린 문제 하나가 같이 사라진다: 제어 신호가 끊기면
        #    출력도 끊기던 것(495행) — 이제 BGM 이 제 길이로 혼자 간다.
        _cta_sec = float(cta.get("sec") or 0)
        _cta_at = total - _cta_sec
        _cta_gain = float(os.environ.get("LT_BGM_CTA_GAIN", "3.2"))   # 본문 대비 배수
        if _cta_sec > 0.1:
            # 0.35초에 걸쳐 올린다 — 계단으로 올리면 «툭» 소리가 난다
            _ramp = (f"volume='if(lt(t,{_cta_at:.2f}),1,"
                     f"if(lt(t,{_cta_at + 0.35:.2f}),"
                     f"1+({_cta_gain}-1)*(t-{_cta_at:.2f})/0.35,{_cta_gain}))':eval=frame")
            parts.append(f"[bg]{_ramp}[bgd]")
        else:
            parts.append("[bg]anull[bgd]")
        if amb_idx is not None:
            # 🔴 레벨 0.12 — BGM(0.25)의 절반 아래. «있는 줄 모르게 있는» 자리다.
            #    앰비언스도 대사 밑으로 눌러야 한다 — 안 누르면 말소리 대역이 두 겹이 된다.
            parts.append(f"[{amb_idx}:a]volume=0.12{_hush},"
                         f"aloop=loop=-1:size=2e9,atrim=0:{total:.2f}[ambv]")
            # 🔴 **앰비언스는 «바닥»이다 — 바닥은 사라지면 안 된다** (2026-08-26).
            #    옛 값(ratio 8 · release 400ms)은 줄 사이 쉼보다 **회복이 느렸다**:
            #    쉼은 `fit-to-voice` GAP_MAX 로 **0.18초** 상한인데 회복이 0.40초라
            #    앰비언스가 한 번 눌리면 다음 대사가 시작될 때까지 **못 올라온다.**
            #    그래서 말이 없는 순간마다 바닥이 통째로 비었다 — 실측 거짓말 편에서
            #    38.6초 동안 **-44dB 미만 구간이 30개**(중앙값 -23.6dB · 하위10% -55.3dB).
            #    사용자가 그중 둘을 집어냈다(컷1 4.12초 · 컷12 29.02초 — 화면이 정지한
            #    연구 카드 구간이라 제일 도드라진다).
            #    👉 회복을 쉼보다 **짧게** 한다(150ms < 180ms) — BGM 과 같은 이유다.
            #    🔴 다만 **바닥을 메우는 건 이쪽이 아니다.** `volume=0.12` 를 먹이면
            #    더킹 이전에 이미 -52.8dB 라(원본 중앙값 -34.4dB) 무음과 구분이 안 된다.
            #    레벨은 안 올린다 — 「있는 줄 모르게 있는」이 이 트랙의 설계 의도다(위 467행).
            # 🔴 앰비언스도 더킹을 걷는다 (BGM 과 같은 이유 · 2026-08-26).
            #    레벨이 이미 0.12 로 «있는 줄 모르게 있는» 자리라 안 눌러도 말을 안 가린다.
            #    오히려 더킹이 이 트랙을 오르내리게 만들어 «바닥이 숨 쉬는» 소리를 냈다.
            parts.append("[ambv]anull[ambd]")
            parts.append(f"[bgd][ambd][vo2]amix=inputs=3:normalize=0,"
                         f"afade=t=out:st={total-1.5:.2f}:d=1.5[a]")
        else:
            parts.append(f"[bgd][vo2]amix=inputs=2:normalize=0,"
                         f"afade=t=out:st={total-1.5:.2f}:d=1.5[a]")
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
    out.append(f"echo '  ✓ 오디오 믹스 (대사 {len(voices)}줄 + 효과음 {len(sfx)}개 + BGM 더킹)'")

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
