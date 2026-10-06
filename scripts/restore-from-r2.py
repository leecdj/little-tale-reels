#!/usr/bin/env python3
"""R2 에 올려 둔 편 산출물을 **새 컨테이너로 되받는다** (2026-09-20 신설).

왜 필요한가 — [ADR-0236](../docs/decisions/_archive/0236-artifacts-born-in-a-worktree-must-come-home.md)
의 **원격판**이다. 그 ADR 은 「편이 워크트리에서 태어나면 이진 산출물이 본 체크아웃에 한
번도 안 오고, 그 워크트리를 지우는 순간 같이 죽는다」를 잡았다. 원격 컨테이너도 워크트리와
같다 — 아니, 더 나쁘다. **컨테이너는 되살릴 수 없다.**

실측(2026-09-20): 세 편의 그림 16장($X)과 음성 40줄이 gitignore 라 컨테이너에만 있었고,
환경 설정을 고치려면 **새 세션**을 열어야 하는데 새 세션은 `main` 에서 시작한다 —
그대로 열었으면 다시 굽는 값을 또 냈다.

👉 `upload-r2.py` 가 올리고 **`.assets-r2.json`(추적된다)** 이 이름→URL 을 든다.
   이 스크립트가 그 원장을 읽어 제자리에 내려놓는다.

🔴 **원장은 git 에 들고 짝인 파일은 안 든다** — CLAUDE.md §8 이 「추적되는 원장 + 안
   추적되는 짝」을 병으로 적어 뒀다. 여기서는 그게 **설계**다(이진을 레포에 넣지 않는다).
   대신 짝을 되찾는 **길**을 같이 둔다 — 그게 없던 것이 ADR-0236 의 사고였다.

🔴 **올리는 쪽도 여기다** (`--save`). 한 파일이 «쓰는 쪽»과 «읽는 쪽»을 같이 드는 이유는
   `threads/.queued.tsv` 와 같다 — 이건 «세션 간 기억»이라, 배선이 두 파일에 갈리면
   `check-harness` 가 계약을 못 세운다(올리는 쪽이 사라져도 안 터진다).

사용법:  python3 scripts/restore-from-r2.py <편 폴더> --save   R2 로 올리고 원장을 쓴다
         python3 scripts/restore-from-r2.py <편 폴더>          원장대로 되받는다(없는 것만)
         python3 scripts/restore-from-r2.py <편 폴더> --force  덮어쓴다
"""
import argparse, json, subprocess, sys, urllib.request

# 🔴 User-Agent 가 없으면 r2.dev 가 403 을 돌려준다 (2026-09-20 실측).
# 같은 URL 을 curl 은 200, `Python-urllib/3.x` 는 403 으로 받았다 — 에이전트
# 프록시가 아니라 Cloudflare 쪽이다(프록시의 recentRelayFailures 에 안 남았다).
# 이걸 안 박아 두면 «원장도 있고 업로드도 됐는데 복원만 안 되는» 자리가 된다.
UA = "little-tale-restore/1.0 (+https://github.com/leecdj/little-tale-marketing)"
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def save(d: Path) -> int:
    """그림·음성을 R2 에 올리고 `.assets-r2.json` 에 이름→URL 을 쓴다."""
    files = sorted(d.glob("scenes/cut*.png")) + sorted(d.glob("voice/v-*.mp3"))
    if not files:
        print(f"🔺 {d.name} — 올릴 그림·음성이 없다", file=sys.stderr)
        return 1
    out = subprocess.run(
        [sys.executable, str(ROOT / "scripts/upload-r2.py"), d.name,
         *[str(f) for f in files], "--json"],
        capture_output=True, text=True)
    if out.returncode != 0 or not out.stdout.strip():
        print(out.stderr.strip()[-800:], file=sys.stderr)
        print(f"❌ {d.name} — 업로드 실패", file=sys.stderr)
        return 1
    (d / ".assets-r2.json").write_text(out.stdout, encoding="utf-8")
    print(f"✅ {d.name} — R2 에 {len(json.loads(out.stdout))}개 · 원장 .assets-r2.json")
    return 0

def dest_for(folder: Path, name: str) -> Path:
    # 이름이 곧 자리다 — cut*.png 는 scenes/, v-*.mp3 는 voice/
    if name.startswith("v-") and name.endswith(".mp3"):
        return folder / "voice" / name
    if name.startswith("cut") and name.endswith(".png"):
        return folder / "scenes" / name
    return folder / name


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folders", nargs="+")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--save", action="store_true", help="R2 로 올리고 원장을 쓴다")
    a = ap.parse_args()
    bad = 0
    if a.save:
        return 1 if sum(save(Path(f)) for f in a.folders) else 0
    for f in a.folders:
        d = Path(f)
        led = d / ".assets-r2.json"
        if not led.exists():
            print(f"🔺 {d} — 원장이 없다({led.name}). 이 편은 R2 에 안 올렸다", file=sys.stderr)
            bad += 1
            continue
        rows = json.loads(led.read_text(encoding="utf-8"))
        got = skip = 0
        for name, url in rows.items():
            p = dest_for(d, name)
            if p.exists() and not a.force:
                skip += 1
                continue
            p.parent.mkdir(parents=True, exist_ok=True)
            try:
                req = urllib.request.Request(url, headers={"User-Agent": UA})
                with urllib.request.urlopen(req, timeout=60) as r, open(p, "wb") as w:
                    w.write(r.read())
                got += 1
            except Exception as e:
                print(f"   ❌ {name}: {e}", file=sys.stderr)
                bad += 1
        print(f"✅ {d.name} — 받음 {got} · 이미 있음 {skip} · 원장 {len(rows)}")
    if bad:
        print(f"🔴 {bad}건 실패 — 위를 보라", file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
