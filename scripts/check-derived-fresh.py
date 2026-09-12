#!/usr/bin/env python3
"""파생 산출물이 **그림보다 낡았나** 를 본다 (ship-check ③-8 · ADR-0297).

🔴 왜 생겼나 (2026-09-05 · 「내거만지지마」 실측 · 사용자가 **세 번** 지적했다):
   컷0 의 표정을 고쳐 `scenes/cut0.png` 를 20:30 에 다시 구웠다. 층2 표에도
   「3차본 — 표정 수정」이라고 적었다. 그런데 **클립과 커버를 다시 안 구웠다:**

       scenes/cut0.png        20:30   ← 고친 그림
       clips/cut0.mp4         18:07   🔴 옛 그림으로 구운 클립
       frames/f-cover.png     19:36   🔴 옛 그림으로 만든 커버

   완성본과 인스타 커버에는 **옛 얼굴**이 들어가 있었고, 기록에는 «고쳤다»고
   적혀 있었다. 사람이 세 번 볼 때까지 아무 게이트도 안 걸렸다.

🔴 왜 기존 검사가 못 봤나. `ship-check` ③ 의 파생 사슬은 **대본 → 프레임 → mp4** 다.
   그림은 그 사슬에 없다 — 그림을 갈아도 대본 해시가 그대로라 ③ 은 초록을 켠다.
   `check-scene-sync.py`(P7)는 **반대 방향**을 본다(그림을 구운 뒤 자막이 바뀐 컷).
   둘 사이에 «그림을 구운 뒤 그 그림으로 아무것도 안 구운» 자리가 비어 있었다.

🔴 왜 mtime 으로 재도 되나. ③ 의 K85 주석이 「mtime 은 git 이 다시 쓴다」고 경고하는데,
   여기서 견주는 파일은 **전부 gitignore** 다 — `scenes/*.png` · `clips/*.mp4` ·
   `frames/f-*.png` · `reel.mp4`. git 이 손대지 않는다(실측으로 확인).
   그리고 `_link-worktree.sh` 는 워크트리로 옮길 때 **시각을 일부러 보존한다**
   (`cp -c` clonefile · `cp -p` 폴백) — 그 파일 98~101행이 «`check-scene-sync.py` 가
   그림 mtime 을 읽으니 지켜야 한다»고 못박아 둔 그 규약을 이 검사도 같이 탄다.
   🔴 `frames/.manifest.json` 은 **추적된다** — 그래서 프레임 쪽은 매니페스트가 아니라
   `frames/f-*.png`(안 추적) 과 견준다.

무엇을 보나 — 넷이다. 전부 «만든 것이 재료보다 낡았나»다:
   ① scenes/cut{n}.png  → clips/cut{n}.mp4
   ② clips/cut{n}.raw.mp4 → clips/cut{n}.mp4   (구운 클립을 합성 입력으로 안 옮긴 자리)
   ③ 가장 새 그림        → 가장 새 frames/f-*.png
   ④ 가장 새 그림·클립   → reel.mp4

🔴 **판정하지 않는다 — 순서만 본다.** 그림이 새것이어도 뜻이 같을 수 있다(같은 그림을
   다시 저장하기만 한 경우). 그래도 반려한다: 확인하는 값이 «다시 굽기» 한 번이고,
   틀린 채 나가는 값은 사용자가 세 번 잡는 것이다.

사용법:  python3 scripts/check-derived-fresh.py <편폴더>
        exit 0 통과 · 1 반려 · 2 볼 것 없음(그림이 없다)
"""
import os
import sys
import glob
import re

TOL = 1.0  # 같은 초에 떨어진 파일을 «낡았다»로 세지 않는다


def _m(p):
    return os.path.getmtime(p)


def audit(folder):
    """(실패 메시지들, 본 것 요약) 을 낸다. 그림이 없으면 (None, 사유)."""
    scenes = sorted(glob.glob(os.path.join(folder, "scenes", "cut*.png")),
                    key=lambda p: int(re.search(r"cut(\d+)", os.path.basename(p)).group(1))
                    if re.search(r"cut(\d+)", os.path.basename(p)) else 0)
    scenes = [p for p in scenes
              if re.fullmatch(r"cut\d+\.png", os.path.basename(p))]
    if not scenes:
        return None, "그림이 아직 없다"

    err = []
    newest_scene = max(scenes, key=_m)

    # ① 그림 → 클립  ② 구운 클립 → 합성 입력
    for p in scenes:
        n = os.path.basename(p)[:-4]           # cut3
        clip = os.path.join(folder, "clips", n + ".mp4")
        raw = os.path.join(folder, "clips", n + ".raw.mp4")
        if os.path.exists(clip) and _m(p) > _m(clip) + TOL:
            err.append(f"{n}: 그림이 클립보다 새롭다 — 고친 그림이 영상에 안 들어갔다. "
                       f"`./scripts/gen-clips.sh {folder} --cut {n[3:]}` "
                       f"(정지 컷이면 `./scripts/stills-to-clips.sh {folder}`)")
        if os.path.exists(raw) and os.path.exists(clip) and _m(raw) > _m(clip) + TOL:
            err.append(f"{n}: 구운 클립(.raw.mp4)이 합성 입력(.mp4)보다 새롭다 — "
                       f"굽고 나서 옮기지 않았다. `cp clips/{n}.raw.mp4 clips/{n}.mp4`")

    # ③ 그림 → 커버 (걱정하는 것은 «커버가 옛 그림인가»다)
    # 🔴 **예전엔 `frames/f-*.png` 의 mtime 을 봤는데 그건 틀린 자다** (2026-09-08 정정).
    #    ⓐ 자막 프레임은 **투명 오버레이**라 장면 그림에서 파생되지 않는다 — 그림을 바꿔도
    #      자막이 그대로면 다시 그릴 이유가 없다.
    #    ⓑ `render-reel-frames.sh` 는 **바뀐 것만 굽는다**(「♻︎ 그대로 두는 프레임 25/25장」).
    #      그래서 시키는 대로 다시 렌더해도 mtime 이 안 움직이고, 검사는 **계속 빨갛다.**
    #    실측(2026-09-08): 컷5 그림만 다시 구운 편에서 프레임을 두 번 렌더했는데도 실패가
    #    남았다 — 정작 `cover.png` 는 그 그림보다 **새로웠다**(커버는 멀쩡했다).
    #    🔴 «고칠 수 없는 실패»로 게이트를 붉게 두면 사람이 게이트를 안 믿는다(A6).
    #    👉 걱정의 대상을 직접 본다: **커버가 제일 새 그림보다 새로운가.**
    #       (K85 와 같은 계열 — mtime 을 대리 지표로 쓰면 파생 규칙이 바뀔 때 헛돈다)
    cover = os.path.join(folder, "cover.png")
    if os.path.exists(cover) and _m(newest_scene) > _m(cover) + TOL:
        err.append(f"커버가 그림보다 낡았다 ({os.path.basename(newest_scene)} 이 더 새롭다) — "
                   f"`./scripts/render-reel-frames.sh {folder}` 뒤 다시 합성하고 "
                   f"`./scripts/prepend-cover.sh {folder}`")

    # ④ 그림·클립 → 완성본
    reel = os.path.join(folder, "reel.mp4")
    if os.path.exists(reel):
        srcs = [newest_scene] + [c for c in glob.glob(os.path.join(folder, "clips", "cut*.mp4"))
                                 if not c.endswith(".raw.mp4")]
        stale = [s for s in srcs if _m(s) > _m(reel) + TOL]
        if stale:
            err.append(f"완성본이 재료보다 낡았다 ({', '.join(sorted(os.path.basename(s) for s in stale))}) — "
                       f"`./scripts/compose-reel-v2.sh {folder} && ./scripts/prepend-cover.sh {folder}`")

    return err, f"그림 {len(scenes)}장 · 클립 {len(glob.glob(os.path.join(folder,'clips','cut*.mp4')))}개"


def main():
    if len(sys.argv) < 2:
        print("사용법: python3 scripts/check-derived-fresh.py <편폴더>", file=sys.stderr)
        return 2
    folder = sys.argv[1].rstrip("/")
    err, info = audit(folder)
    if err is None:
        print(f"⏭  {info} — 볼 것이 없다")
        return 2
    if err:
        for e in err:
            print(f"   - {e}")
        print(f"❌ 파생이 그림보다 낡았다 · {len(err)}건 ({info})")
        return 1
    print(f"✅ 파생 사슬 최신 — 그림 → 클립 → 프레임 → 완성본 ({info})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
