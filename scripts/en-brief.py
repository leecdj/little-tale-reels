#!/usr/bin/env python3
"""영문 `storyboard.json` 뼈대(Task 3 · `derive-en.sh`) → 슬롯 예산(`brief.skeleton.json`).

🔴 왜 있나: Pass A(`en-brief` 에이전트)·Pass B(`en-writer` 에이전트)는 한국어 원본을
   보면 안 된다(직역이 나온다 — 설계 §4). 그래서 «몇 컷, 컷마다 줄이 몇 개, 줄마다
   초가 몇 초, 장면 그림이 어디, 클립이 몇 초까지 되나»는 사람이나 LLM 이 아니라
   **이 스크립트가 storyboard 뼈대에서 기계로 뽑는다.** 문장은 하나도 만들지 않는다 —
   한국어는 물론 영어 문장도 여기서 안 쓴다. 숫자·경로·구조뿐이다.

🔴 `width_max` 는 `_locale_en.CAP_WIDTH_MAX` 를 그대로 흘려보낸다. 그 값은 지금 `None`
   이다(T6 캘리브레이션 전) — 그럴듯한 기본값으로 메우지 않는다(절대룰 7). 소비자가
   필요하면 그 자리에서 큰 소리로 실패해야 한다.

🔴 장면 컷의 그림(`scene_png`)은 **조용히 빠지면 안 된다** — Pass B(영문 작가)는 한국어
   문장 대신 그림을 보고 대본을 쓴다(설계 §4). 그림이 없으면 작가가 아무것도 못 보고
   쓴다. 그래서 `img` 가 없으면 관례(`scenes/cut{n}.png`)로 유도하고, 유도했든 `img` 를
   그대로 썼든 **실제로 파일이 있는지 확인**한다. 못 찾으면 컷 번호를 찍어 큰 소리로
   실패한다 — 실측(task-4-report.md F1)으로 실제 편 12편 중 상당수가 이 자리에서
   조용히 비어 있었다.

🔴 **2026-08-29 task-4b — 위 게이트가 너무 넓었다.** 실측 파일럿 편(`친구가안놀아준대`)이
   이 게이트에 걸려 반려됐는데 결함편이 아니었다. 둘을 고쳤다(`resolve_scene_img`):
   ① `rcard`(연구 카드) 컷은 `kind` 가 `"scene"` 이어도 그림이 필요 없다 — 렌더러가
      정지 카드(교사+칠판)를 통째로 그린다(`check-storyboard.py` 의 관용구와 같다:
      `kind == "scene" and not rcard`). 전수 6편 13컷 전부 `img=None` 이 정상이었다.
   ② PNG 가 없어도 **클립(`clips/cut{n}.mp4` 등, `_clip_path.py` 가 이름을 고른다)이
      있으면 그 중간 프레임을 스틸로 뽑는다**(ffmpeg, 무료) — 한국어 마스터가 실제로
      그 클립을 쓴 것이므로 그림은 이미 "있다", 정지 이미지로 안 구워졌을 뿐이다.
      뽑은 스틸은 `scenes/`(한국어 폴더로 가는 심볼릭 링크) 가 아니라 `stills/`
      (이 en 폴더 자신 소유)에 둔다 — 캐시하지 않고 **매번 다시 뽑아 덮어쓴다**,
      그래서 클립이 바뀌어도 스틸이 조용히 낡은 채 남을 자리가 없다.
   ③ 셋 다 없을 때만(PNG 도 클립도 없음) 큰 소리로 실패한다 — 이 실패는 안 줄였다.

Consumes: <en 폴더>/storyboard.json (Task 3 뼈대 · meta.lang 이 언어의 단일 진실)
Produces: <en 폴더>/brief.skeleton.json

사용법: en-brief.py <en 폴더>
"""
import ast
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale  # noqa: E402
import _clip_path  # noqa: E402 — 컷 번호 → 클립 파일. 이름이 세 갈래(cut{n}.mp4 등)라
                    # 여기서 손으로 조립하지 않는다("이름을 고르는 자리를 여기 하나로 둔다").

HERE = os.path.dirname(os.path.abspath(__file__))


def _total_max_authority():
    """`scripts/check-storyboard.py` 의 `TOTAL_MAX` 를 **소스 텍스트에서 정규식으로**
    뽑는다 — 그 파일을 직접 import 하지 않는다. import 하면 모듈 레벨에서
    `_locale_en.VOICE_SPEED` 미실측 stderr 경고가 매번 찍히는 부작용이 실재한다
    (실측: `⚠️ SPEED 1.25 는 실측이 없다 ...`, `check-storyboard.py:177`). 대신
    `check-harness.py` 의 목록 계약(`LIST_CONTRACTS`)과 같은 방식 — 실행하지 않고
    텍스트로 본다."""
    path = os.path.join(HERE, "check-storyboard.py")
    txt = open(path, encoding="utf-8").read()
    m = re.search(r"TOTAL_MAX\s*=\s*(\{[^}]*\})", txt, re.S)
    if not m:
        raise SystemExit("❌ check-storyboard.py 에서 TOTAL_MAX 를 못 찾았다 — "
                          "정규식이 코드와 어긋났다")
    return ast.literal_eval(m.group(1))


# 🔴 `scripts/check-storyboard.py:TOTAL_MAX` 를 미러링한다 — 그 표가 권위고 값도
#    거기서 실측·확정됐다(F3 45→50 등, 그 파일 주석에 근거가 있다). 여기서는 작가에게
#    «이 편의 상한이 몇 초인지»를 미리 보여주는 참고값일 뿐, 실제 게이트는 여전히
#    다운스트림의 `check-storyboard.py --lang en` 이다(설계 §3-2). 사본이 표와
#    갈리면(CLAUDE.md §9 ③ — «안 터지고 조용히 틀리는» 자리) 곧바로 큰 소리로 죽는다.
TOTAL_SEC_MAX = {"F1": 38.0, "F2": 38.0, "F3": 50.0, "SC": 45.0}
_AUTHORITY = _total_max_authority()
if TOTAL_SEC_MAX != _AUTHORITY:
    raise SystemExit(f"❌ TOTAL_SEC_MAX 사본이 표와 다르다: en-brief {TOTAL_SEC_MAX} "
                      f"≠ check-storyboard.TOTAL_MAX {_AUTHORITY} — **표가 진실이다**")

# Kling 클립 상한 — 장면(kind == "scene") 컷에만 건다. 연구 카드(rcard)는 정지
# 그림이라 이 제약이 없다(설계 §2-3).
CLIP_SEC_MAX = 5.0


def build_line(i, cut, width_max):
    vo_sec = cut.get("voSec")
    if vo_sec and i < len(vo_sec):
        budget = vo_sec[i]
    else:
        n = len(cut.get("vo") or [])
        budget = (cut.get("sec") or 0.0) / n if n else 0.0
    return {"i": i, "sec_budget": budget, "width_max": width_max}


def _in_git_worktree():
    """**이 스크립트를 돌리는 체크아웃**이 git worktree 인지 기계로 가른다.

    🔴 `en_dir`(처리 대상 폴더) 이 아니라 `HERE`(이 스크립트 자신의 위치)를 기준으로
    묻는다 — `scripts/derive-en.sh` 도 같은 판정을 `$ROOT`(스크립트 자기 위치)로
    한다. `en_dir` 을 기준으로 물으면 테스트 픽스처(레포 밖 임시 폴더)에서 "레포가
    아니다 → git 실패 → 워크트리 아님"으로 항상 조용히 거짓 판정이 난다 — 우리가
    실제로 알고 싶은 건 "산출물 폴더가 어디 있나"가 아니라 "지금 이 실행이 워크트리
    체크아웃에서 도나"다.

    🔴 `scripts/derive-en.sh` 가 같은 판정을 셸로 한다(그 스크립트가 scenes 를 링크할
    때 이미 이 병을 겪는다). 여기서 다시 짜는 이유: 이건 셸/파이썬이 값 하나를
    복사해 들고 있는 게 아니라 **둘 다 `git rev-parse` 를 직접 부르는** 것뿐이다 —
    `check-storyboard.py:73-76` 의 드리프트 가드는 카피한 *상수*가 표에서 갈리는 걸
    잡는 장치이지, 언어마다 같은 시스템 호출을 자기 문법으로 표현하는 것까지 잡을
    일은 아니다(공유 모듈을 새로 만들면 이 자리 하나 때문에 그게 더 무겁다).
    git 이 없거나 실패하면 조용히 "워크트리 아님"으로 접는다 — 이 판정이 깨져도
    원래의 "그림이 없다" 실패는 그대로 나가야 한다(이건 부가 정보일 뿐이다).
    """
    try:
        common = subprocess.run(["git", "rev-parse", "--git-common-dir"], cwd=HERE,
                                 capture_output=True, text=True, check=True).stdout.strip()
        gitdir = subprocess.run(["git", "rev-parse", "--git-dir"], cwd=HERE,
                                 capture_output=True, text=True, check=True).stdout.strip()
        return bool(common) and common != gitdir
    except Exception:
        return False


def _extract_clip_still(clip_abs, out_abs):
    """클립 `clip_abs` 의 **중간 프레임**을 `out_abs` 에 정지 이미지로 뽑는다(ffmpeg).

    🔴 **캐시하지 않는다** — `out_abs` 가 이미 있어도 매번 다시 뽑아 덮어쓴다
    (`-y`). 그래서 이 함수엔 "예전에 뽑아 둔 스틸을 믿는" 경로가 아예 없다: 같은
    컷을 다시 굽거나(smooth-clip 등) 클립 내용이 바뀌면, 다음 `en-brief.py` 실행이
    곧바로 새 프레임을 낸다 — 스틸이 조용히 낡은 채 남을 자리를 원천에서 없앤 것이다
    (task-4b 지시: "stale still cannot silently survive a clip change"). 같은 클립을
    다시 돌리면 같은 프레임이 결정적으로 나오므로 반복 실행은 idempotent 하다.

    실패(ffprobe/ffmpeg 없음·손상된 클립 등)는 예외로 올린다 — 부르는 쪽이
    "그림 없음"과 같은 급으로 큰 소리로 실패시킨다.
    """
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "default=noprint_wrappers=1:nokey=1", clip_abs],
        capture_output=True, text=True)
    dur = None
    if probe.returncode == 0 and probe.stdout.strip():
        try:
            dur = float(probe.stdout.strip())
        except ValueError:
            dur = None
    mid = (dur / 2.0) if dur else 0.0
    os.makedirs(os.path.dirname(out_abs), exist_ok=True)
    ff = subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-ss", f"{mid:.3f}", "-i", clip_abs,
         "-frames:v", "1", "-q:v", "2", out_abs],
        capture_output=True, text=True)
    if ff.returncode != 0 or not os.path.isfile(out_abs):
        raise RuntimeError((ff.stderr or "").strip()[-400:] or "알 수 없는 ffmpeg 실패")


def resolve_scene_img(cut, en_dir):
    """장면 컷의 그림을 **셋 중 하나**로 정한다 — 셋 다 안 될 때만 실패한다.

    순서 (task-4b — 2026-08-29 게이트 수정):
    1. `img` 가 있으면 그걸, 없으면 관례(`cut{n}.png`)로 유도한 이름이 `scenes/`
       (한국어 원본으로 가는 심볼릭 링크) 아래 실제로 있으면 그걸 쓴다.
    2. PNG 는 없지만 `clips/`(`_clip_path.py` 가 이름을 고른다)에 클립이 있으면,
       그 중간 프레임을 스틸로 뽑아(`_extract_clip_still`) **`stills/`**(en 폴더
       자신 소유 — `scenes/` 심볼릭 링크에 쓰지 않는다. 거긴 한국어 원본 폴더고,
       스틸은 영문 파이프라인에서만 필요한 파생물이다) 아래 둔다.
    3. 둘 다 없으면 컷 번호를 찍어 큰 소리로 실패한다 — 조용한 생략은 안 된다.

    🔴 이 함수는 **연구 카드(`rcard`) 컷을 부르는 쪽이 걸러낸 뒤에만** 불린다
    (`build_cut` 참고) — 연구 카드는 그림도 클립도 필요 없는 게 정상이라 여기까지
    오면 안 된다.

    🔴 2026-08-29 실측: "그림이 아직 안 나왔다"(진짜 미렌더)와 "이 워크트리엔
    gitignore 라 그림이 애초에 안 왔다"가 이 메시지 하나로는 안 갈렸다 —
    CLAUDE.md §8 이 `.env` 로 적어둔 «키 없음과 모델 거부가 구분이 안 됐다»와
    같은 병이다. 그래서 원인을 짐작하지 않고 `_in_git_worktree()` 로 가른다.
    """
    n = cut.get("n")
    img = cut.get("img") or f"cut{n}.png"
    rel = f"scenes/{img}"
    if os.path.exists(os.path.join(en_dir, rel)):
        return rel

    clip_abs = _clip_path.clip_path(en_dir, n)
    if clip_abs:
        still_rel = f"stills/cut{n}.png"
        try:
            _extract_clip_still(clip_abs, os.path.join(en_dir, still_rel))
        except Exception as exc:  # noqa: BLE001 — ffmpeg 실패 사유를 그대로 보여준다
            print(f"❌ 컷 {n} 의 클립({clip_abs})에서 스틸 추출을 실패했습니다: {exc}")
            sys.exit(1)
        return still_rel

    if _in_git_worktree():
        cause = ("이 체크아웃은 git worktree 입니다 — output/**/*.png·*.mp4 는 .gitignore 라 "
                  "git worktree add 가 그림·클립을 안 물려줍니다. 그림이 있는 체크아웃(본 레포)"
                  "에서 돌리거나, scripts/_link-worktree.sh 로 산출물부터 이으세요.")
    else:
        cause = "워크트리가 아닙니다 — 실제 렌더가 아직 없는 것 같습니다."
    cand = " · ".join(_clip_path.clip_names(n))
    print(f"❌ 컷 {n} 의 장면 그림을 못 찾습니다: {rel} 도, 클립({cand})도 없습니다 "
          f"(storyboard.img={cut.get('img')!r}) — {cause}")
    sys.exit(1)


def build_cut(cut, width_max, en_dir):
    n_lines = len(cut.get("vo") or [])
    out = {
        "n": cut.get("n"),
        "seg": cut.get("seg"),
        "kind": cut.get("kind"),
        "sec": cut.get("sec"),
        "lines": [build_line(i, cut, width_max) for i in range(n_lines)],
    }
    # 🔴 연구 카드(`rcard`)는 `kind` 가 여전히 `"scene"` 이다 — `check-storyboard.py`
    #    의 관용구(`kind == "scene" and not rcard`)와 같은 기준으로 "진짜 촬영 장면"만
    #    가른다. rcard 컷은 렌더러가 정지 카드를 통째로 그리므로 그림도(`scene_png`)
    #    클립 상한도 필요 없다 — 키 자체를 안 만든다(조용히 None 을 넣지 않는다).
    if cut.get("kind") == "scene" and not cut.get("rcard"):
        out["scene_png"] = resolve_scene_img(cut, en_dir)
        out["clip_sec_max"] = CLIP_SEC_MAX
    return out


def build_brief(en_dir):
    sb_path = os.path.join(en_dir, "storyboard.json")
    if not os.path.isfile(sb_path):
        print(f"❌ storyboard.json 없음: {sb_path}")
        sys.exit(1)
    sb = json.load(open(sb_path, encoding="utf-8"))
    meta = sb.get("meta") or {}
    lang, mod = _locale.for_storyboard(sb)
    fmt = meta.get("format")

    return {
        "lang": lang,
        "format": fmt,
        "speaker": meta.get("speaker"),
        "voiced": meta.get("voiced"),
        "total_sec_max": TOTAL_SEC_MAX.get(fmt),
        "cuts": [build_cut(c, mod.CAP_WIDTH_MAX, en_dir) for c in sb.get("cuts", [])],
    }


def main():
    if len(sys.argv) != 2:
        print("사용법: en-brief.py <en 폴더>")
        sys.exit(2)
    en_dir = sys.argv[1]
    brief = build_brief(en_dir)
    out_path = os.path.join(en_dir, "brief.skeleton.json")
    json.dump(brief, open(out_path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ {out_path}")


if __name__ == "__main__":
    main()
