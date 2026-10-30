#!/usr/bin/env bash
# lane-check.sh <기준> <칸브랜치> <허용경로>...
# 칸 브랜치가 허용 경로만 바꿨는지 본다. 0 통과 · 1 허용 밖 있음 · 2 사용법 오류.
# 허용경로: 끝이 / 이면 그 디렉터리 아래 전부, 아니면 정확히 같은 파일만.
# 파일을 쓰지 않는다. bash 3.2 호환(mapfile·연관배열 없음).
set -u

if [ "$#" -lt 3 ]; then
  echo "사용법: lane-check.sh <기준> <칸브랜치> <허용경로>... (인자 3개 이상)" >&2
  exit 2
fi

base=$1
branch=$2
shift 2

if ! git rev-parse --verify --quiet "${base}^{commit}" >/dev/null 2>&1; then
  echo "기준을 커밋으로 풀 수 없다: ${base}" >&2
  exit 2
fi
if ! git rev-parse --verify --quiet "${branch}^{commit}" >/dev/null 2>&1; then
  echo "칸 브랜치를 커밋으로 풀 수 없다: ${branch}" >&2
  exit 2
fi

total=0
bad=0
badlist=""
nl='
'

while IFS= read -r -d '' f; do
  total=$((total + 1))
  ok=0
  for a in "$@"; do
    case "$a" in
      */)
        case "$f" in
          "$a"*) ok=1; break ;;
        esac
        ;;
      *)
        if [ "$f" = "$a" ]; then ok=1; break; fi
        ;;
    esac
  done
  if [ "$ok" -eq 0 ]; then
    bad=$((bad + 1))
    badlist="${badlist}✗ ${f}${nl}"
  fi
done < <(git -c core.quotepath=false diff --name-only -z "${base}...${branch}")

if [ "$bad" -gt 0 ]; then
  printf '%s' "$badlist" >&2
  echo "✗ 허용 밖 ${bad}개 / 전체 ${total}개"
  exit 1
fi
echo "✓ 허용 경로만 바뀜 (${total}개)"
exit 0
