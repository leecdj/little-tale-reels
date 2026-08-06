#!/usr/bin/env python3
"""lt-index.py — 수집 JSON → SQLite 통합 인덱스 (증분·중복 제거·시계열).

해결하는 것 (SYSTEM-MAP ①-3·①-5·③-2):
  - 키워드별로 흩어진 JSON을 영상 단위로 합친다 (같은 영상 = videos 1행)
  - 실행 날짜마다 조회수를 snapshots에 쌓는다 → "지난주 대비 증가율" 계산 가능
  - 산문이 아니라 SQL로 묻는다 → 재현성 확보

의존성: python3 표준 라이브러리만 (sqlite3 내장). 설치 0.

사용:
  python3 lt-index.py ingest 'data/shorts/*.json' 'data/youtube/*.json' --db data/index.db
  python3 lt-index.py ingest-comments 'data/comments/*.json' --db data/index.db
  python3 lt-index.py stats --db data/index.db

파일명 규약(기존 수집 스크립트와 동일): {YYYY-MM-DD}-{키워드}.json
경로에 포함된 폴더명(youtube|shorts|research)을 source로 기록한다.
키워드→기둥 매핑: 같은 폴더의 keywords.tsv (키워드<TAB>기둥ID) — 없으면 pillar는 NULL.

⚠️ 어댑터 지점: 실데이터 필드명이 다르면 FIELD_ALIASES 만 고치면 된다.
"""
import argparse
import glob
import json
import os
import re
import sqlite3
import sys

# ── 어댑터: 실데이터 스키마가 다르면 여기만 수정 ─────────────────────────
FIELD_ALIASES = {
    "title":       ["title", "videoTitle"],
    "channel":     ["channel", "channelTitle"],
    "published":   ["published", "publishedAt"],
    "url":         ["url", "link"],
    "views":       ["views", "viewCount"],
    "likes":       ["likes", "likeCount"],
    "comments":    ["comments", "commentCount"],
    "description": ["description", "desc"],
    "seconds":     ["seconds", "durationSec", "duration_seconds"],
}
# ────────────────────────────────────────────────────────────────────

SCHEMA = """
CREATE TABLE IF NOT EXISTS videos(
  video_id   TEXT PRIMARY KEY,
  title      TEXT, channel TEXT, published TEXT, url TEXT,
  description TEXT, seconds INTEGER,
  source     TEXT,   -- youtube | shorts | research
  keyword    TEXT,   -- 최초 발견 시 파일명의 키워드
  pillar     TEXT,   -- keywords.tsv 매핑 (P1~P6), 없으면 NULL
  first_seen TEXT
);
CREATE TABLE IF NOT EXISTS snapshots(
  video_id  TEXT NOT NULL,
  snap_date TEXT NOT NULL,  -- 파일명의 수집 날짜
  views INTEGER, likes INTEGER, comments INTEGER,
  PRIMARY KEY(video_id, snap_date)
);
CREATE TABLE IF NOT EXISTS comments(
  comment_id TEXT PRIMARY KEY,
  video_id   TEXT NOT NULL,
  author     TEXT, text TEXT, likes INTEGER, published TEXT,
  snap_date  TEXT
);
CREATE INDEX IF NOT EXISTS idx_snap_date ON snapshots(snap_date);
CREATE INDEX IF NOT EXISTS idx_comments_video ON comments(video_id);
"""

FNAME_RE = re.compile(r"(\d{4}-\d{2}-\d{2})-(.+)\.json$")
VID_RES = [
    re.compile(r"[?&]v=([\w-]{6,})"),
    re.compile(r"/shorts/([\w-]{6,})"),
    re.compile(r"youtu\.be/([\w-]{6,})"),
]


def pick(rec: dict, field: str):
    for k in FIELD_ALIASES[field]:
        if k in rec and rec[k] is not None:
            return rec[k]
    return None


def to_int(v):
    if v is None:
        return None
    try:
        return int(float(str(v).replace(",", "")))
    except ValueError:
        return None


def video_id_of(rec: dict):
    if rec.get("video_id"):
        return str(rec["video_id"])
    url = pick(rec, "url") or ""
    for rx in VID_RES:
        m = rx.search(url)
        if m:
            return m.group(1)
    return None


def records_of(payload):
    """JSON 최상위가 배열이든 {items|videos|results|data|shorts: [...]}든 수용한다.

    `shorts`는 우리 collect-shorts.sh 산출물의 최상위 키다. 원본 패키지엔 없어서
    쇼츠 144편이 조용히 누락됐다(2026-08-06 실측: 312편 vs 456편).
    """
    if isinstance(payload, list):
        return payload
    if isinstance(payload, dict):
        for key in ("items", "videos", "results", "data", "shorts"):
            if isinstance(payload.get(key), list):
                return payload[key]
    return []


def load_pillar_map(db_path):
    """DB와 같은 폴더 또는 상위의 keywords.tsv: 키워드<TAB>기둥ID"""
    for d in (os.path.dirname(os.path.abspath(db_path)),
              os.path.dirname(os.path.dirname(os.path.abspath(db_path)))):
        p = os.path.join(d, "keywords.tsv")
        if os.path.exists(p):
            out = {}
            with open(p, encoding="utf-8") as f:
                for line in f:
                    parts = line.rstrip("\n").split("\t")
                    if len(parts) >= 2 and not line.startswith("#"):
                        out[parts[0].strip()] = parts[1].strip()
            return out
    return {}


def expand_globs(patterns):
    files = []
    for p in patterns:
        hits = sorted(glob.glob(p))
        if not hits:
            print(f"  (경고) 매칭 없음: {p}", file=sys.stderr)
        files += hits
    return files


def cmd_ingest(args):
    con = sqlite3.connect(args.db)
    con.executescript(SCHEMA)
    pillar_map = load_pillar_map(args.db)
    n_new, n_snap, n_skip = 0, 0, 0

    for path in expand_globs(args.files):
        m = FNAME_RE.search(os.path.basename(path))
        if not m:
            print(f"  (건너뜀) 파일명 규약 불일치: {path}", file=sys.stderr)
            continue
        snap_date, keyword = m.group(1), m.group(2)
        source = next((s for s in ("shorts", "youtube", "research")
                       if f"/{s}/" in path.replace(os.sep, "/")), args.source)
        with open(path, encoding="utf-8") as f:
            payload = json.load(f)
        for rec in records_of(payload):
            vid = video_id_of(rec)
            if not vid:
                n_skip += 1
                continue
            cur = con.execute(
                """INSERT INTO videos(video_id,title,channel,published,url,
                                      description,seconds,source,keyword,pillar,first_seen)
                   VALUES(?,?,?,?,?,?,?,?,?,?,?)
                   ON CONFLICT(video_id) DO NOTHING""",
                (vid, pick(rec, "title"), pick(rec, "channel"),
                 pick(rec, "published"), pick(rec, "url"),
                 pick(rec, "description"), to_int(pick(rec, "seconds")),
                 source, keyword, pillar_map.get(keyword), snap_date))
            n_new += cur.rowcount
            con.execute(
                """INSERT OR REPLACE INTO snapshots(video_id,snap_date,views,likes,comments)
                   VALUES(?,?,?,?,?)""",
                (vid, snap_date, to_int(pick(rec, "views")),
                 to_int(pick(rec, "likes")), to_int(pick(rec, "comments"))))
            n_snap += 1
    con.commit()
    print(f"ingest 완료: 신규 영상 {n_new} · 스냅샷 {n_snap} · video_id 추출 실패 {n_skip}")
    cmd_stats(args)


def cmd_ingest_comments(args):
    """collect-comments.sh 산출물( {snap_date, video_id, comments:[...]} )을 적재."""
    con = sqlite3.connect(args.db)
    con.executescript(SCHEMA)
    n = 0
    for path in expand_globs(args.files):
        with open(path, encoding="utf-8") as f:
            payload = json.load(f)
        vid = payload.get("video_id")
        snap = payload.get("snap_date")
        for c in payload.get("comments", []):
            con.execute(
                """INSERT OR REPLACE INTO comments
                   (comment_id,video_id,author,text,likes,published,snap_date)
                   VALUES(?,?,?,?,?,?,?)""",
                (c.get("comment_id"), vid, c.get("author"), c.get("text"),
                 to_int(c.get("likes")), c.get("published"), snap))
            n += 1
    con.commit()
    print(f"댓글 {n}건 적재 완료")


def cmd_stats(args):
    con = sqlite3.connect(args.db)
    for label, q in [
        ("영상", "SELECT COUNT(*) FROM videos"),
        ("스냅샷", "SELECT COUNT(*) FROM snapshots"),
        ("스냅샷 날짜", "SELECT COUNT(DISTINCT snap_date) FROM snapshots"),
        ("댓글", "SELECT COUNT(*) FROM comments"),
    ]:
        print(f"  {label}: {con.execute(q).fetchone()[0]}")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name, fn in [("ingest", cmd_ingest),
                     ("ingest-comments", cmd_ingest_comments)]:
        p = sub.add_parser(name)
        p.add_argument("files", nargs="+", help="JSON glob 패턴(따옴표로 감쌀 것)")
        p.add_argument("--db", default="data/index.db")
        p.add_argument("--source", default=None)
        p.set_defaults(fn=fn)
    p = sub.add_parser("stats")
    p.add_argument("--db", default="data/index.db")
    p.set_defaults(fn=cmd_stats)
    args = ap.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()
