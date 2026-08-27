"""레퍼런스 폴더에서 «그 영상»을 찾는다 — 이름 규칙이 둘이라 한 곳에서만 안다.

🔴 왜 있나 (2026-08-27). `fetch-ref.sh` 가 고정 이름 `source.mp4` 를 버리고
   `<shortcode>.mp4` 로 저장하게 바뀌었다(CLAUDE.md §4 — 고정 이름은 충돌 지점이다.
   분해기의 기본 출력 경로가 입력 파일 이름에서 나오는데 전부 `source` 면 서로 다른
   벤치마크가 한 경로에서 섞인다). 그런데 **읽는 쪽 둘**(`ref-transcript.py`·
   `ref-beats.py`)이 `source.mp4` 를 박아 두고 있었다. 그대로 뒀으면 새로 받은
   레퍼런스마다 «❌ source.mp4 가 없다 — 영상 레퍼런스에만 쓴다»로 죽는다:
   **원인은 이름 규칙인데 메시지는 «네 입력이 캐러셀이다»라고 말한다.**
   이 레포가 §9 에서 「안 터지고 조용히 틀리는 자리」라고 부르는 그 모양이다.

   이미 받아 둔 폴더엔 `source.mp4` 가 남아 있으므로 **둘 다 받는다.**
   쓰는 쪽이 하나면 읽는 쪽도 하나여야 한다 — 그래서 여기 한 곳에만 둔다.
"""
import pathlib


def ref_video(ref_dir):
    """`<shortcode>.mp4` → `source.mp4` → 폴더에 하나뿐인 `*.mp4` 순으로 찾는다.

    못 찾으면 None. 부르는 쪽이 «캐러셀이라 없다»와 «이름이 달라 못 찾았다»를
    구분해 말할 수 있도록 예외를 던지지 않는다.
    """
    d = pathlib.Path(ref_dir)
    for name in (d.name + ".mp4", "source.mp4"):
        p = d / name
        if p.exists():
            return p
    mp4s = sorted(p for p in d.glob("*.mp4") if p.is_file())
    return mp4s[0] if len(mp4s) == 1 else None


def missing_msg(ref_dir):
    d = pathlib.Path(ref_dir)
    return (f"❌ {d} 에서 영상을 못 찾았다 — «{d.name}.mp4» 도 «source.mp4» 도 없다. "
            f"캐러셀 레퍼런스면 영상 도구를 쓸 자리가 아니고(자막이 그림 안에 있다), "
            f"영상인데 이러면 `./scripts/fetch-ref.sh <url> {d}` 로 다시 받아라")
