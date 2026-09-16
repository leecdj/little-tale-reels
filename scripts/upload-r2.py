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
  scripts/upload-r2.py --list marketing영상/           # 그 접두어 아래 키를 최근 것부터 (읽기 전용)

.env (사용자 준비 — `docs/AUTOMATION.md`):
  R2_ACCOUNT_ID · R2_ACCESS_KEY_ID · R2_SECRET_ACCESS_KEY · R2_BUCKET · R2_PUBLIC_BASE
"""
import argparse
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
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
    # 🔴 PDF 를 안 적어두면 `application/octet-stream` 으로 올라가고, 그러면 브라우저가
    #    **미리보기 대신 내려받기**를 한다 (2026-08-25 실측). DM 으로 링크를 보내는
    #    리드 마그넷은 폰에서 바로 열려야 하므로 타입을 박아준다.
    ".pdf": "application/pdf",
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


def _need_boto3():
    """boto3 를 가진 인터프리터로 «스스로 옮겨 타고» 다시 실행한다.

    🔴 왜 (2026-08-19): 이 기계에는 파이썬이 여럿이고 boto3 는 그중 하나(anaconda 3.9)에만
       있다. 기본 `python3` 이 3.14 로 바뀌자 업로드가 ModuleNotFoundError 로 죽었다.
       같은 병을 이 레포가 이미 다섯 번 겪었고 `scripts/_resolve-py.sh` 가 그래서 생겼다 —
       다만 그건 PIL·numpy 를 본다. 부르는 쪽(publish-buffer.sh · check-keys.sh)마다 고치면
       여섯 번째가 되므로, **이 파일이 자기 인터프리터를 책임진다.**
       그러면 누가 어떤 python3 로 부르든 결과가 같다.
    """
    try:
        import boto3
        from botocore.client import Config
        return boto3, Config
    except ImportError:
        pass

    if os.environ.get("LT_R2_REEXEC"):        # 무한 재실행 방지
        sys.exit("❌ boto3 를 가진 파이썬을 못 찾았습니다: pip install boto3")

    import glob as _glob
    cands = ["python3"]
    for pat in ("~/opt/*conda*/bin/python3", "~/*conda*/bin/python3",
                "/opt/*conda*/bin/python3", "/opt/homebrew/bin/python3",
                "/usr/local/bin/python3", "/usr/bin/python3"):
        cands += sorted(_glob.glob(os.path.expanduser(pat)))
    for c in cands:
        exe = shutil.which(c) if os.sep not in c else (c if os.access(c, os.X_OK) else None)
        if not exe or os.path.realpath(exe) == os.path.realpath(sys.executable):
            continue
        if subprocess.run([exe, "-c", "import boto3"], capture_output=True).returncode == 0:
            print("  ⓘ boto3 를 가진 파이썬으로 옮겨 탑니다: %s" % exe, file=sys.stderr)
            os.execve(exe, [exe, os.path.abspath(__file__)] + sys.argv[1:],
                      {**os.environ, "LT_R2_REEXEC": "1"})
    sys.exit("❌ boto3 를 가진 파이썬을 못 찾았습니다: pip install boto3")


def key_for(slug, path):
    """<슬러그>/<이름>-<내용해시8><확장자>. 판본이 다르면 URL 이 다르다."""
    p = pathlib.Path(path)
    h = hashlib.sha256(p.read_bytes()).hexdigest()[:8]
    return "%s/%s-%s%s" % (slug, p.stem, h, p.suffix.lower())


def public_url(base, key):
    """🔴 **URL 은 퍼센트 인코딩해서 내보낸다.** 키 자체는 한글이어도 R2 에 잘 들어가지만,
    그 URL 을 **남에게 주면** 상대가 못 읽는다 — Buffer 가 정확히 이렇게 거절했다:

        Invalid post: Image could not be read from its URL.  (×8)

    우리 `verify()` 는 스스로 인코딩해서 열기 때문에 «200 이니 괜찮다»로 보였다.
    확인이 통과하는데 상대는 못 읽는 상태였다 — 확인 범위가 우리 쪽에서 끝났던 것이다.
    (2026-08-20 실측. 릴스는 통과했는데 Buffer 가 영상은 나중에 가지러 가기 때문으로 보인다 —
     즉 «통과했다»가 «읽을 수 있다»를 뜻하지 않았다.)
    """
    return "%s/%s" % (base.rstrip("/"), urllib.parse.quote(key, safe="/"))


def verify(url, timeout=20, tries=3, wait=3):
    """공개로 열리는지 확인. (ok, 상태) 를 돌려준다.

    🔴 **User-Agent 를 반드시 준다.** Cloudflare 는 파이썬 기본 UA(`Python-urllib/x.y`)를
       봇으로 보고 **403** 을 준다 — 같은 URL 이 curl 로는 200 이다(2026-08-19 실측:
       기본 UA 403 · `curl/8.7.1` 200 · `Mozilla/5.0` 200 · `little-tale/1.0` 200).

    🔴 이걸 찾기까지 원인을 **세 번 잘못 짚었다**: ①`Range` 헤더 ②전파 지연 ③UA.
       ①②는 curl 로 재고 urllib 로 실패한 것을 각각 헤더 탓·시간 탓으로 읽은 것이었다.
       **두 변수를 같이 움직이면서 재면 매번 틀린 원인이 나온다** —
       하나를 고정하고 재야 한다(마지막에 URL·시각을 고정하고 헤더만 바꿔서 잡았다).

    ⚠️ 403 을 「버킷이 비공개」로 읽으면 **멀쩡한 버킷을 고치라고 사용자에게 시킨다.**
       실제로 그럴 뻔했다 — 확인 도구가 틀리면 확인이 거짓말을 한다.
    """
    # 🔴 **URL 경로를 퍼센트 인코딩한다.** 슬러그가 한글이라(`2026-08-07-떼쓰기`)
    #    urllib 이 'ascii' codec can't encode 로 죽는다. 그런데 그 예외가 아래
    #    except 로 잡혀 **「올렸지만 공개로 안 열립니다 → 버킷 공개를 켜세요」**로 나갔다.
    #    업로드는 멀쩡히 성공했는데 **사용자에게 멀쩡한 버킷을 고치라고 시킨 것이다.**
    #    (2026-08-20 실측 — 같은 파일의 UA 사고와 **같은 병**이다: 확인 도구가 틀리면
    #     확인이 거짓말을 하고, 그 거짓말은 엉뚱한 데를 고치게 만든다)
    parts = urllib.parse.urlsplit(url)
    url = urllib.parse.urlunsplit((
        parts.scheme, parts.netloc,
        # `safe` 에 `%` 를 넣어 **이미 인코딩된 URL 을 또 인코딩하지 않는다** —
        # public_url() 이 인코딩해서 주는데 여기서 또 하면 `%ED` 가 `%25ED` 가 된다.
        urllib.parse.quote(parts.path, safe="/%"),
        parts.query, parts.fragment))
    req = urllib.request.Request(url, headers={"User-Agent": "little-tale-marketing/1.0"})
    last = ""
    for i in range(tries):
        try:
            with urllib.request.urlopen(req, timeout=timeout) as res:
                res.read(64)                              # 앞부분만 읽고 끊는다
                return True, "%s %s" % (res.status, res.headers.get("Content-Type", "?"))
        except urllib.error.HTTPError as e:
            last = "HTTP %s" % e.code
        except Exception as e:                            # 네트워크·DNS·TLS
            last = str(e)
        if i < tries - 1:
            time.sleep(wait)
    return False, last


def upload(env, slug, files, dry_run=False, quiet=False):
    """→ [(이름, URL)]. dry-run 이면 자격증명 없이 URL 만 계산한다."""
    base = env["R2_PUBLIC_BASE"]
    pairs = [(pathlib.Path(f).name, key_for(slug, f), f) for f in files]

    if dry_run:
        return [(name, public_url(base, key)) for name, key, _ in pairs]

    boto3, Config = _need_boto3()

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


def list_keys(env, prefix):
    """접두어 아래 키를 **최근 것부터** 돌려준다 — [(key, url, lastmodified), ...].

    왜 (2026-09-16): 보관함을 맥으로 «당기려면» R2 에 무엇이 있는지 먼저 알아야 한다.
    같은 편의 판본이 여럿일 수 있어서(키에 내용 해시가 박히므로) **최근 것이 먼저** 나와야
    당기는 쪽이 첫 줄만 취하면 된다.
    """
    boto3, Config = _need_boto3()
    s3 = boto3.client(
        "s3",
        endpoint_url="https://%s.r2.cloudflarestorage.com" % env["R2_ACCOUNT_ID"],
        aws_access_key_id=env["R2_ACCESS_KEY_ID"],
        aws_secret_access_key=env["R2_SECRET_ACCESS_KEY"],
        config=Config(signature_version="s3v4"), region_name="auto",
    )
    out = []
    token = None
    while True:
        kw = {"Bucket": env["R2_BUCKET"], "Prefix": prefix}
        if token:
            kw["ContinuationToken"] = token
        r = s3.list_objects_v2(**kw)
        for o in r.get("Contents", []):
            out.append((o["Key"], public_url(env["R2_PUBLIC_BASE"], o["Key"]), o["LastModified"]))
        if not r.get("IsTruncated"):
            break
        token = r.get("NextContinuationToken")
    out.sort(key=lambda t: t[2], reverse=True)
    return out


def main():
    ap = argparse.ArgumentParser(description="로컬 미디어를 R2 에 올려 공개 URL 로 바꾼다")
    ap.add_argument("slug", nargs="?", help="폴더 슬러그 (예: 2026-08-16-미워)")
    ap.add_argument("files", nargs="*", help="올릴 파일들")
    ap.add_argument("--json", action="store_true", help='{"이름": "URL"} 로 출력')
    ap.add_argument("--dry-run", action="store_true", help="올리지 않고 URL 만 계산")
    ap.add_argument("--list", metavar="접두어",
                    help="그 접두어 아래 키를 «키<TAB>URL» 로 최근 것부터 찍는다 (아무것도 안 올린다)")
    a = ap.parse_args()

    # 🔴 목록 모드는 **아무것도 올리지 않는다** — 읽기 전용이다.
    if a.list:
        env = load_env()
        missing = [k for k in ENV_KEYS if not env.get(k)]
        if missing:
            sys.exit("❌ R2 자격증명이 없습니다 (.env): %s" % ", ".join(missing))
        rows = list_keys(env, a.list)
        if a.json:
            print(json.dumps([{"key": k, "url": u} for k, u, _ in rows], ensure_ascii=False, indent=2))
        else:
            for k, u, _ in rows:
                print("%s\t%s" % (k, u))
        return

    if not a.slug or not a.files:
        sys.exit("❌ 슬러그와 올릴 파일이 필요합니다 (목록만 보려면 --list <접두어>)")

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
