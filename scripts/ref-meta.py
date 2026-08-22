#!/usr/bin/env python3
"""yt-dlp JSON → 우리 meta.json 정규화 (네트워크 없음 · 순수 변환).

    yt-dlp --dump-single-json <url> | python3 scripts/ref-meta.py > meta.json
    python3 scripts/ref-meta.py --fetched 2026-08-23 < ytdlp.json

🔴 댓글 «본문»은 담지 않는다 ([ADR-0045](../docs/decisions/0045-public-logged-out-fetch-allowed.md) §3).
   로그아웃으로 못 받기도 하지만, 받을 수 있게 되어도 안 담기로 정했다 — 수치만 쓴다.

🔴 취득에서 떼어낸 이유: 네트워크가 붙은 코드는 검증이 안 된다. 여기는 dict 하나를
   dict 하나로 바꾸는 것만 하고, yt-dlp 호출은 fetch-ref.sh 가 한다.
"""
from __future__ import annotations
import argparse, datetime, json, sys


def normalize(y: dict, fetched: str) -> dict:
    """yt-dlp 의 --dump-single-json 결과 하나를 우리 스키마로 접는다."""
    entries = y.get("entries") or []

    # 🔴 `duration` 하나로 판정하면 안 된다 (2026-08-23 실측). 실제 릴스
    #    `instagram.com/reel/RefPost0022` 의 --dump-single-json 은 duration 이 **None** 이고
    #    `_type='video'` · `vcodec='vp09…'` · `ext='mp4'` · formats 11개로 온다.
    #    duration 만 보면 릴스가 image 로 떨어지고, fetch-ref.sh 가 mp4 대신 썸네일을 받아
    #    **릴스 레인이 통째로 안 선다.** 셋 중 하나라도 서면 영상으로 본다.
    vcodec = y.get("vcodec")
    if y.get("_type") == "playlist" or entries:
        kind = "carousel"
    elif y.get("_type") == "video" or y.get("duration") or (vcodec and vcodec != "none"):
        kind = "video"
    else:
        kind = "image"

    ud = y.get("upload_date") or ""
    posted = f"{ud[0:4]}-{ud[4:6]}-{ud[6:8]}" if len(ud) == 8 and ud.isdigit() else None

    likes = y.get("like_count")
    comments = y.get("comment_count")
    # 🔴 좋아요 N 이면 나누지 않는다. 신규 게시물에서 실제로 0 이 나온다.
    engagement = round(comments / likes, 4) if likes and comments is not None else None

    m = {
        "shortcode": y.get("id"),
        "url": y.get("webpage_url"),
        "platform": "instagram",
        "kind": kind,
        "account": y.get("channel") or y.get("uploader_id"),
        "account_name": y.get("uploader"),
        "posted": posted,
        "caption": y.get("description") or "",
        "likes": likes,
        "comments": comments,
        "engagement": engagement,
        "media_count": y.get("playlist_count") or len(entries) or 1,
        "fetched": fetched,
    }

    if kind == "video":
        # duration 은 없을 수 있다(위 주석). 없으면 null 로 두고 — 실제 길이는
        # analyze-reel.sh 가 받은 mp4 에서 ffprobe 로 다시 잰다.
        d = y.get("duration")
        m["duration"] = round(float(d), 2) if d else None
        m["width"] = y.get("width")
        m["height"] = y.get("height")

    return m


def main() -> int:
    ap = argparse.ArgumentParser(description="yt-dlp JSON → meta.json")
    ap.add_argument("--fetched", default=datetime.date.today().isoformat(),
                    help="취득일 YYYY-MM-DD (기본: 오늘)")
    a = ap.parse_args()

    try:
        y = json.load(sys.stdin)
    except json.JSONDecodeError as e:
        print(f"❌ yt-dlp JSON 을 못 읽었다: {e}", file=sys.stderr)
        return 1

    json.dump(normalize(y, a.fetched), sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
