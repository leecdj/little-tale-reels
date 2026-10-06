#!/usr/bin/env python3
"""층 2 검수 — **컷마다 눈으로 본 판정**이 기록됐나. `layer2.md` 를 기계가 읽는다.

🔴 왜 생겼나 (2026-08-18):
`make-reel` 「삽질 방지 규칙 ①」이 *"규격 통과 ≠ 좋은 컷. 검수는 2층이다"* 라고 적어놓고,
그 5줄을 **아무도 확인하지 않았다.** 지시가 스킬 문서에 흩어져 있었을 뿐이다.
결과: 1호 컷0을 「통과」라고 보고했다가 사용자가 보자마자 *"화면이 비었다"* 였고,
F3 1호에서도 층 2를 건너뛰고 4장을 먼저 보냈다. **두 번 같은 순서를 어겼다.**

🔴 이 스크립트가 **할 수 없는 것을 분명히 한다:**
  · 내 판정이 **맞는지**는 못 본다. 「✅」라고 적으면 그대로 받는다
  · 그림이 좋은지 나쁜지도 못 본다 — 그건 `check-render.py` 의 픽셀 게이트와 사람 몫이다

**할 수 있는 것:** 판정을 **빠뜨렸는지**는 완벽하게 본다.
  · 컷이 8개인데 7개만 적었으면 터진다
  · 근거가 「ok」·「좋음」 같은 무내용어면 터진다
  · 🔴 이 하나라도 있으면 터진다 (고치기 전에는 다음 단계로 못 간다)

즉 **판단을 강제하지는 못하지만 «판단한 척»은 막는다.** 흩어진 지시를 절차로 바꾼다.

형식 — `output/drafts/{슬러그}/layer2.md`:

    | 컷 | 채움 | 온전 | 의상 | 시선 | 표정 | 사건 | 근거 |
    |---|---|---|---|---|---|---|---|
    | cut0 | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | 손이 등 뒤로 감춰지고 눈이 살짝 내려간다 |

  채움 인물이 화면을 채우나 (배경·빈 바닥이 절반을 넘지 않나)
  온전 좌우 반토막·몸 없는 팔·복제된 몸이 없나
  의상 우비 색·장화·머리가 앞 컷과 같나
  시선 대본대로인가 (F1·F2 는 카메라를 보면 대개 틀렸고, F3 는 안내자라 정면이 맞다)
  표정 🔴 **얼굴이 상황을 연기하나** — 기본 무표정이면 장면이 라벨만 맞고 감정이 0이다
       (2026-08-18 사용자 지시. `cuts[].face` 와 대조해서 본다)
  사건 대본의 그 사건이 실제로 보이나

  판정: ✅ 통과 · 🔺 미달이지만 수용 · 🔴 실패(고쳐야 한다)

사용법:
  check-layer2.py output/drafts/2026-08-17-슬러그
  check-layer2.py <폴더> --init      # 빈 표를 만들어 준다 (컷 목록을 채워서)

종료 코드: 0 = 통과 · 1 = 실패 · 2 = 입력 오류
"""
import argparse
import glob
import json
import io
import os
import subprocess
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _clip_path import clip_path      # noqa: E402  — 클립 이름은 한 곳에서만 고른다

COLS = ("채움", "온전", "의상", "시선", "표정", "사건")
OK, WARN, BAD = "✅", "🔺", "🔴"
VERDICTS = (OK, WARN, BAD)
# 근거가 이것뿐이면 판정을 안 한 것이다 — 무엇을 보고 그렇게 판단했는지가 없다
EMPTY_NOTE = ("ok", "확인", "좋음", "좋다", "통과", "괜찮음", "괜찮다", "-", "—", "없음")
NOTE_MIN = 8


def cut_names(folder):
    """검수해야 할 컷 이름 — **대본이 진실이다.**

    🔴 옛 판은 `scenes/cut*.png` 를 **디스크에서** 읽었다. 그러면 «그 순간 파일이 있는 컷»만
       표에 오른다 — 재굽기 중이라 `_reject/` 로 옮겨 둔 컷은 **조용히 빠지고**, 그 표를
       채우면 게이트가 「층 2 검수 완료」를 찍는다. 실측(2026-09-02 · 미워): `--init` 을
       컷3·4 재굽기 도중에 돌려 **6컷 중 4컷짜리 표**가 나왔고, 그대로 채웠으면 두 컷을
       아무도 안 보고 통과했다. 빠진 쪽이 하필 이 편의 페이오프(컷4)였다.
       CLAUDE.md §9 «안 터지고 조용히 틀리는» 자리다 — 실패가 아니라 **적게 세는** 것이다.
    👉 대본의 장면 컷(연구·도려낸 컷 제외)을 세고, 그림이 없으면 **빼지 않고 알린다.**
       (없는 그림은 아래 `missing_sheet`·`deferred` 갈래가 이미 다룬다)
    """
    sb = os.path.join(folder, "storyboard.json")
    if os.path.exists(sb):
        try:
            d = json.load(open(sb, encoding="utf-8"))
            out = [f"cut{c.get('n')}" for c in (d.get("cuts") or [])
                   if c.get("kind") == "scene" and not c.get("rcard") and not c.get("excise")]
            if out:
                gone = [n for n in out
                        if not os.path.exists(os.path.join(folder, "scenes", f"{n}.png"))]
                if gone:
                    print("   🔺 그림이 아직 없는 컷도 표에 넣는다: %s — 굽는 중이면 "
                          "구운 뒤 채운다(빼면 «검수 완료»가 거짓이 된다)" % ", ".join(gone))
                return out
        except Exception as e:
            print(f"   🔺 storyboard.json 을 못 읽어 디스크로 떨어진다 — {e}")
    out = []
    for p in sorted(glob.glob(os.path.join(folder, "scenes", "cut*.png"))):
        n = os.path.basename(p)[:-4]
        if not n.endswith("-a"):
            out.append(n)
    return sorted(out, key=lambda s: int(re.sub(r"\D", "", s) or 0))


def parse(path):
    """{컷: (판정 목록, 근거)} — 🔴 칼럼 수는 COLS 로 결정한다.
    하드코딩(`cells[1:6]`)이었더니 「표정」을 추가하자 조용히 어긋났다 (2026-08-18)."""
    rows = {}
    for line in open(path, encoding="utf-8"):
        if not line.strip().startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) < len(COLS) + 2 or not cells[0].startswith("cut"):
            continue
        rows[cells[0]] = (cells[1:1 + len(COLS)], cells[1 + len(COLS)])
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--init", action="store_true", help="빈 표를 만든다")
    a = ap.parse_args()

    cuts = cut_names(a.folder)
    if not cuts:
        sys.exit(f"❌ 장면 그림이 없습니다: {a.folder}/scenes/cut*.png "
                 f"(장면 생성 Phase 4 를 먼저 돌리세요)")
    path = os.path.join(a.folder, "layer2.md")

    if a.init:
        head = ("# 층 2 검수 — 눈으로 본 판정\n\n"
                "> 🔴 **컷마다 여섯을 직접 보고 적는다.** 판정: ✅ 통과 · 🔺 미달이나 수용 · 🔴 실패\n"
                "> 근거는 «무엇을 보고 그렇게 판단했나»다 — 「ok」·「좋음」은 반려된다.\n\n"
                f"| 컷 | {' | '.join(COLS)} | 근거 |\n|---|" + "---|" * (len(COLS) + 1) + "\n")
        rows = "".join(f"| {c} | " + " | ".join(["?"] * len(COLS)) + " |  |\n" for c in cuts)
        open(path, "w", encoding="utf-8").write(head + rows)
        print(f"✅ {path} · 컷 {len(cuts)}개 — 채워 넣으세요")
        return

    if not os.path.exists(path):
        sys.exit(f"❌ {path} 가 없습니다.\n"
                 f"   층 2 검수는 **건너뛸 수 없습니다** — 규격을 통과한 그림이 좋은 그림이라는 뜻은\n"
                 f"   아닙니다(make-reel 삽질 방지 규칙 ①). 빈 표부터 만드세요:\n"
                 f"     python3 scripts/check-layer2.py {a.folder} --init")

    # 🔴 **표정 대조표가 없으면 표정 판정을 받지 않는다** (2026-08-18).
    # 내가 「표정」칼럼을 정지 끝 그림(scenes/cutN.png)으로 채웠다가 **두 컷을 거꾸로 봤다**:
    #   · cut6「억지 미소」를 🔺 로 반려했는데 클립을 보니 맞는 컷이었다
    #     (0~3.3초 입이 일자 → 4.8초에 **눈썹은 처진 채 입만** 올라간다)
    #   · cut4「눈썹·입이 안 움직인다」도 오판이었다 — 2프레임에서 둘 다 움직인다
    #   · 반대로 cut3 은 **마지막이 미소로 끝나는데** 정지 그림에선 안 보여 통과시켰다
    # 「억지 미소」·「안 무서운 척」 같은 **섞인 감정은 정지 한 장에 존재하지 않는다** —
    # 두 표정의 차이가 감정이므로 볼 것은 그림이 아니라 **전환**이다.
    # 그래서 판정 전에 `face-sheet.sh` 를 강제한다. 지시로 적어두면 또 안 본다.
    # 🔴 단 **클립이 아직 없는 컷은 대조표를 요구할 수 없다** (2026-08-21 신규 제작 실측).
    #    대조표의 원료가 클립인데 이 검사는 gate-clips(클립을 태우기 **전** 관문)에서 돈다 —
    #    소급 검수(클립이 이미 있던 편)에서 생긴 강제가 신규 경로를 원리적으로 막고 있었다.
    #    클립 없는 컷은 정지 판정을 «잠정»으로 받고, 클립이 생기면 face-sheet 재검이
    #    ship-check 경로에서 돈다. 시끄럽게 알린다 — 조용히 면제하면 재검이 잊힌다.
    # 🔴 **이 술어가 늘 «없다»로 굳어 있었다** (2026-08-28 실측). 여기는 `v-{n}.mp4` 를
    #    찾는데 2026-08-27(`d7ebcb8`)부터 굽는 쪽은 `cut{n}.mp4` 를 쓴다. 그래서 새 편은
    #    컷마다 클립이 **버젓이 있는데** «아직 없다»로 읽혀 위 잠정 경로로 전부 샜고,
    #    아래 대조표 강제(`missing_sheet`)는 **영영 빈 목록**이었다 —
    #    2026-08-18 에 «표정은 정지 그림으로 판정할 수 없다»로 세운 관문이
    #    새 편에서는 한 번도 안 걸렸다. 이름은 `_clip_path` 가 고른다(거기가 유일한 자리).
    def _clip_missing(c):
        n = c.replace("cut", "").replace("-a", "")
        return clip_path(a.folder, n) is None
    deferred = [c for c in cuts if _clip_missing(c)
                and not os.path.exists(os.path.join(a.folder, "faces", c + ".png"))]
    if deferred:
        print(f"⏳ 표정 잠정 판정 {len(deferred)}컷 ({', '.join(deferred[:6])}) — 클립이 아직 없어 "
              f"대조표를 못 굽는다. 클립 생성 후 face-sheet.sh 로 **반드시 재검**한다",
              file=sys.stderr)
    missing_sheet = [c for c in cuts if not _clip_missing(c)
                     and not os.path.exists(os.path.join(a.folder, "faces", c + ".png"))]
    if missing_sheet:
        sys.exit(f"❌ 표정 대조표가 없습니다: {len(missing_sheet)}컷 ({', '.join(missing_sheet[:4])}…)\n"
                 f"   표정은 **정지 그림으로 판정할 수 없습니다** — 섞인 감정은 전환에만 있습니다.\n"
                 f"   먼저 대조표를 구우세요:\n"
                 f"     ./scripts/face-sheet.sh {a.folder}")

    # 🔴 **판정이 그 그림들에 대해 쓰였는지 본다** (2026-08-20 신설).
    #    이 검사는 「판정이 쓰였나」만 봤고 「**이 그림들에** 대해 쓰였나」는 안 봤다.
    #    실측: 마트편 그림 16장을 04:45 에 다시 구웠는데 `layer2.md` 는 **전날 15:20** 이었다.
    #    관문은 그대로 «✅ 층 2 검수 완료 · 컷 8개 전부 판정됨» 이라고 통과시켰다 —
    #    13시간 낡은 판정으로 클립을 태울 뻔했다(8컷 ≈ 64크레딧).
    #    이 세션 되돌림의 대표 형태다: **A 를 고쳤는데 A 에서 파생된 B 가 옛것.**
    #    `ship-check.sh` 에는 「파생 신선도」 검사가 있는데 여기엔 없었다.
    #    🔴 **그런데 그 자(mtime)가 워크트리에서 거짓말을 한다** (2026-10-01 실측 ·
    #       [ADR-0601](../docs/decisions/_archive/0601-the-parent-line-had-no-handle.md)).
    #       워크트리를 새로 열면 `_link-worktree.sh` 가 그림을 **복제**하므로(§8) 그림의
    #       mtime 은 전부 «복사한 시각»이다. `layer2.md` 는 git 이 깔아 주고 그림은 그 뒤에
    #       복사되니, **아무것도 다시 안 구웠는데** 네 컷이 다 「판정 뒤에 구워졌다」로 떴다.
    #       실측 EP.25: layer2.md 22:28:37 · scenes 22:29:02 — 25초 차이가 전부였고
    #       그림 네 장은 본 체크아웃과 **해시가 같았다**.
    #       👉 그래서 **내용을 먼저 본다.** 사람이 그림을 보고 남긴 기록
    #       (`scenes/.approved` · `approve-scenes.sh`)은 **해시**라 복사에 안 흔들린다.
    #       그 해시가 지금 그림과 같으면 그림은 승인 뒤로 한 장도 안 바뀐 것이고,
    #       승인(①-A)은 층 2 판정 **뒤**에 오므로 판정은 이 그림들에 대해 쓰인 것이다.
    #       해시가 다르거나 기록이 없을 때만 옛 자(mtime)로 돌아간다.
    _appr_p = os.path.join(a.folder, "scenes", ".approved")
    _appr = ""
    try:
        _appr = io.open(_appr_p, encoding="utf-8").read().split("\n")[0].strip()
    except Exception:
        pass
    # 🔴 산식은 베끼지 않는다 — `approve-scenes.sh` 의 `_now()` **그 줄**을 그대로 돌린다
    #    (2026-09-21 에 경로 문자열 하나로 뚫린 자리다 · 그 주석 참조).
    _cur = ""
    if _appr:
        try:
            _cur = subprocess.run(
                ["bash", "-c", "cd \"$1/scenes\" && find . -maxdepth 1 -name 'cut*.png' -print0 "
                               "| sort -z | xargs -0 -r sha256sum | sha256sum | cut -d' ' -f1",
                 "_", a.folder], capture_output=True, text=True, timeout=120).stdout.strip()
        except Exception:
            _cur = ""
    _vt = os.path.getmtime(path)
    if _appr and _cur and _appr == _cur:
        _stale = []
        print(f"· 그림은 사람이 승인한 그 그림이다 (해시 {_cur[:10]}) — mtime 은 안 본다",
              file=sys.stderr)
    else:
        _stale = [c for c in cuts
                  if os.path.getmtime(os.path.join(a.folder, "scenes", c + ".png")) > _vt + 1]
    if _stale:
        sys.exit(f"❌ 판정이 그림보다 낡았습니다 — {len(_stale)}컷이 판정 뒤에 다시 구워졌습니다\n"
                 f"   ({', '.join(_stale[:5])}{'…' if len(_stale) > 5 else ''})\n"
                 f"   🔴 그림을 다시 구웠으면 **판정도 다시** 해야 합니다. 옛 판정으로 통과하면\n"
                 f"      보지도 않은 그림으로 클립을 태웁니다(컷당 ≈8크레딧).\n"
                 f"   해당 컷의 판정을 지우고 다시 보거나, 표를 새로 만드세요:\n"
                 f"     python3 scripts/check-layer2.py {a.folder} --init")

    # 컷별 `shot` — 인서트 면제 판정에 쓴다
    _shots = {f"cut{c.get('n')}": str(c.get("shot") or "")
              for c in (json.load(open(os.path.join(a.folder, "storyboard.json"),
                                       encoding="utf-8")).get("cuts") or [])}
    rows, errs, warns = parse(path), [], []
    for c in cuts:
        if c not in rows:
            errs.append(f"{c}: 행이 없다 — 컷 {len(cuts)}개 전부 판정해야 한다")
            continue
        verdicts, note = rows[c]
        # 🔴 **`shot: "insert"` 컷은 시선·표정을 판정하지 않는다** (2026-08-27 · ADR-0080 후속).
        #    인서트는 «손과 물건만»이고 얼굴이 프레임 밖이다 — 볼 얼굴이 없는데 판정을
        #    요구하면 사람이 «없는 것을 ✅» 로 적게 된다. 그게 라벨을 거짓으로 만든다.
        #    빈 칸(`—`)만 받는다. `?`(아직 안 봄)는 여전히 실패다.
        _insert = str((_shots.get(c) or "")) == "insert"
        for col, v in zip(COLS, verdicts):
            if _insert and col in ("시선", "표정"):
                if v != "—":
                    errs.append(f"{c}.{col}={v!r} — 이 컷은 `shot: \"insert\"` 라 얼굴이 "
                                f"프레임 밖이다. 시선·표정은 «—» 로 비운다")
                continue
            if v not in VERDICTS:
                errs.append(f"{c}.{col}={v!r} — {' · '.join(VERDICTS)} 중 하나여야 한다 "
                            f"(«?» 는 아직 안 본 것이다)")
            elif v == BAD:
                errs.append(f"{c}.{col} = 🔴 — 실패를 남긴 채로 다음 단계에 갈 수 없다. "
                            f"고치거나 🔺(수용)로 내리고 근거에 이유를 적어라")
            elif v == WARN:
                warns.append(f"{c}.{col} 🔺 — {note}")
        flat = re.sub(r"\s", "", note).lower()
        if len(note.strip()) < NOTE_MIN or flat in EMPTY_NOTE:
            errs.append(f"{c}: 근거가 비었다({note!r}) — **무엇을 보고** 그렇게 판단했는지 "
                        f"{NOTE_MIN}자 이상 적어라. 「ok」·「좋음」은 판정이 아니다")

    extra = [c for c in rows if c not in cuts]
    if extra:
        warns.append(f"표에 없는 컷이 적혀 있다: {extra} (지워진 장면인지 확인)")

    if errs:
        print(f"❌ 층 2 검수 미완 — {a.folder} ({len(errs)}건)")
        for e in errs:
            print("   -", e)
        sys.exit(1)
    print(f"✅ 층 2 검수 완료 · 컷 {len(cuts)}개 전부 판정됨")
    for w in warns:
        print("   🔺", w)
    print("   👤 이 파일은 «판정했다»만 증명한다 — 판정이 맞았는지는 사용자가 본다")


if __name__ == "__main__":
    main()
