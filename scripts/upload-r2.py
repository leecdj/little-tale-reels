#!/usr/bin/env python3
"""로컬 산출물을 Cloudflare R2 에 올려 «공개 URL» 로 바꾼다.

왜 필요한가 (2026-08-18): Buffer API 에는 **파일 업로드 엔드포인트가 없다.** 미디어는
공개 HTTPS 직링크로 넘겨야 하고, Buffer 는 예약 시점이 아니라 **발행 시점**에 그 URL 을
가지러 온다 — presigned 같은 만료 URL 은 못 쓴다 (`docs/EXTERNAL-FACTS.md`).
인스타 Content Publishing API(`publish-instagram.sh` 의 `PUBLIC_IMAGE_BASE`)도 같은 것을
요구한다. 호스팅을 한 번 붙이면 두 경로가 같이 풀린다.

🔴 키에 **내용 해시**를 박는다. 큐에 올려둔 릴스를 재렌더하면 같은 이름 위에 덮이는데,
   Buffer 는 발행 시점에 가지러 오므로 **예약해둔 것과 다른 영상이 나간다.**
   해시를 박으면 판본마다 URL 이 갈려 그 사고가 원천적으로 안 난다.

🔴 올린 뒤 **공개 URL 을 직접 열어본다.** 버킷을 공개로 안 열어두면 업로드는 성공하고
   발행만 조용히 실패한다 — 그 실패는 Buffer 큐에서 하루 뒤에 드러난다.

사용법:
  scripts/upload-r2.py <슬러그> <파일...>              # 업로드 → "이름<TAB>URL"
  scripts/upload-r2.py <슬러그> <파일...> --json       # {"이름": "URL"} 로 출력
  scripts/upload-r2.py <슬러그> <파일...> --dry-run    # 올리지 않고 URL 만 계산

.env (사용자 준비 — `docs/AUTOMATION.md`):
  R2_ACCOUNT_ID · R2_ACCESS_KEY_ID · R2_SECRET_ACCESS_KEY · R2_BUCKET · R2_PUBLIC_BASE
"""
import argparse
import hashlib
import json
import os
import pathlib
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent

# 확장자 → Content-Type. R2 는 확장자로 추론하지 않는다 — 안 박으면
# application/octet-stream 으로 나가고 인스타가 영상을 못 받는다.
CONTENT_TYPES = {
    ".mp4": "video/mp4",
    ".mov": "video/quicktime",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
}

ENV_KEYS = ("R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY",
            "R2_BUCKET", "R2_PUBLIC_BASE")


def load_env(keys=ENV_KEYS):
    """os.environ 우선, 없으면 마케팅 .env. 같은 키가 여러 줄이면 **마지막 값**을 쓴다
    (.env 에 실제로 중복 줄이 있다 — gen-voice.py 와 같은 규율)."""
    out = {k: os.environ.get(k, "") for k in keys}
    path = ROOT / ".env"
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, _, v = line.partition("=")
            k = k.strip()
            if k in keys:
                v = v.strip().strip('"').strip("'")
                if v and not os.environ.get(k):
                    out[k] = v
    return out


def key_for(slug, path):
    """<슬러그>/<이름>-<내용해시8><확장자>. 판본이 다르면 URL 이 다르다."""
    p = pathlib.Path(path)
    h = hashlib.sha256(p.read_bytes()).hexdigest()[:8]
    return "%s/%s-%s%s" % (slug, p.stem, h, p.suffix.lower())


def public_url(base, key):
    return "%s/%s" % (base.rstrip("/"), key)


def verify(url, timeout=20):
    """공개로 열리는지 확인. (ok, 상태) 를 돌려준다.

    R2 공개 버킷은 HEAD 를 막는 설정이 있어서 GET 으로 1바이트만 받아본다."""
    req = urllib.request.Request(url, headers={"Range": "bytes=0-0"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            return True, "%s %s" % (res.status, res.headers.get("Content-Type", "?"))
    except urllib.error.HTTPError as e:
        return False, "HTTP %s" % e.code
    except Exception as e:                                    # 네트워크·DNS·TLS
        return False, str(e)


def upload(env, slug, files, dry_run=False, quiet=False):
    """→ [(이름, URL)]. dry-run 이면 자격증명 없이 URL 만 계산한다."""
    base = env["R2_PUBLIC_BASE"]
    pairs = [(pathlib.Path(f).name, key_for(slug, f), f) for f in files]

    if dry_run:
        return [(name, public_url(base, key)) for name, key, _ in pairs]

    import boto3                                              # dry-run 은 boto3 없이도 돈다
    from botocore.client import Config

    s3 = boto3.client(
        "s3",
        endpoint_url="https://%s.r2.cloudflarestorage.com" % env["R2_ACCOUNT_ID"],
        aws_access_key_id=env["R2_ACCESS_KEY_ID"],
        aws_secret_access_key=env["R2_SECRET_ACCESS_KEY"],
        region_name="auto",
        config=Config(signature_version="s3v4"),
    )

    out = []
    for name, key, path in pairs:
        ctype = CONTENT_TYPES.get(pathlib.Path(path).suffix.lower(),
                                  "application/octet-stream")
        with open(path, "rb") as fh:
            s3.put_object(Bucket=env["R2_BUCKET"], Key=key, Body=fh,
                          ContentType=ctype,
                          # 내용 해시가 키에 박혀 있으니 영구 캐시가 안전하다
                          CacheControl="public, max-age=31536000, immutable")
        url = public_url(base, key)
        ok, detail = verify(url)
        if not ok:
            sys.exit("❌ 올렸지만 공개로 안 열립니다: %s (%s)\n"
                     "   → R2 버킷의 Public Access(r2.dev 또는 커스텀 도메인)를 켜고,\n"
                     "     R2_PUBLIC_BASE 가 그 도메인인지 확인하세요.\n"
                     "     Buffer 는 «발행 시점»에 이 URL 을 가지러 옵니다." % (url, detail))
        if not quiet:
            print("  ✓ %s → %s (%s)" % (name, key, detail), file=sys.stderr)
        out.append((name, url))
    return out


def main():
    ap = argparse.ArgumentParser(description="로컬 미디어를 R2 에 올려 공개 URL 로 바꾼다")
    ap.add_argument("slug", help="폴더 슬러그 (예: 2026-08-16-미워)")
    ap.add_argument("files", nargs="+", help="올릴 파일들")
    ap.add_argument("--json", action="store_true", help='{"이름": "URL"} 로 출력')
    ap.add_argument("--dry-run", action="store_true", help="올리지 않고 URL 만 계산")
    a = ap.parse_args()

    for f in a.files:
        if not pathlib.Path(f).is_file():
            sys.exit("❌ 파일이 없습니다: %s" % f)

    env = load_env()
    need = ENV_KEYS if not a.dry_run else ("R2_PUBLIC_BASE",)
    missing = [k for k in need if not env.get(k)]
    if missing:
        sys.exit("❌ R2 자격증명이 없습니다 (.env): %s\n"
                 "   준비 절차는 docs/AUTOMATION.md §R2 호스팅 참조." % ", ".join(missing))

    pairs = upload(env, a.slug, a.files, dry_run=a.dry_run)
    if a.json:
        print(json.dumps(dict(pairs), ensure_ascii=False, indent=2))
    else:
        for name, url in pairs:
            print("%s\t%s" % (name, url))


if __name__ == "__main__":
    main()
