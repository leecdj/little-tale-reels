# Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 에게 주는 일 — 릴스 인사이트에서 «팔로우·프로필 방문·건너뛰기» 읽어 오기

읽는 자리 (릴스 하나마다):
  · 팔로우 · 프로필 방문 → 릴스 인사이트 → **참여**
  · 건너뛰기 비율        → 릴스 인사이트 → **개요** → «조회수에 영향을 미치는 요인»
    (인스타가 «추산치»라고 적는 그 숫자다)

🔴 **숫자만 채워서 그 줄을 그대로 돌려라.** 인스타가 «--» 로 안 주는 칸은
   그 인자를 **지운다**(0 으로 적지 않는다 — 0 과 «모름»은 다른 칸이다).
🔴 작업 폴더: ~/dev/little-tale-marketing

## 17편 (조회 많은 순)

# 2026-10-08-안아줘  ·  조회 N  ·  https://www.instagram.com/reel/DdtWD6SAh_w/
python3 scripts/log-insight.py 2026-10-08-안아줘 --follows ? --visits ? --skip ?

# 2026-10-05-봐봐  ·  조회 N  ·  https://www.instagram.com/reel/Ddp-5Nnjw88/
python3 scripts/log-insight.py 2026-10-05-봐봐 --follows ? --visits ? --skip ?

# 2026-10-11-반창고  ·  조회 N  ·  https://www.instagram.com/reel/DdyUor9DfBO/
python3 scripts/log-insight.py 2026-10-11-반창고 --follows ? --visits ? --skip ?

# 2026-08-28-안가면안돼  ·  조회 N  ·  https://www.instagram.com/reel/Dcnt9DgDraj/
python3 scripts/log-insight.py 2026-08-28-안가면안돼 --follows ? --visits ? --skip ?

# 2026-10-07-먹여줘  ·  조회 N  ·  https://www.instagram.com/reel/DdsevVIjrKw/
python3 scripts/log-insight.py 2026-10-07-먹여줘 --follows ? --visits ? --skip ?

# 2026-10-09-내가안했어  ·  조회 N  ·  https://www.instagram.com/reel/DdvKk5VlYll/
python3 scripts/log-insight.py 2026-10-09-내가안했어 --follows ? --visits ? --skip ?

# 2026-10-06-우유병  ·  조회 N  ·  https://www.instagram.com/reel/DdqvOctDVix/
python3 scripts/log-insight.py 2026-10-06-우유병 --follows ? --visits ? --skip ?

# 2026-10-04-물줘  ·  조회 N  ·  https://www.instagram.com/reel/Ddp-bM4E7HQ/
python3 scripts/log-insight.py 2026-10-04-물줘 --follows ? --visits ? --skip ?

# 2026-08-28-또읽어줘  ·  조회 N  ·  https://www.instagram.com/reel/DcqdccqlKkt/
python3 scripts/log-insight.py 2026-08-28-또읽어줘 --follows ? --visits ? --skip ?

# 2026-10-01-잠만자잖아  ·  조회 N  ·  https://www.instagram.com/reel/DdjKKMtEjeR/
python3 scripts/log-insight.py 2026-10-01-잠만자잖아 --follows ? --visits ? --skip ?

# 2026-10-03-안졸려  ·  조회 N  ·  https://www.instagram.com/reel/DdjaHIFFFVn/
python3 scripts/log-insight.py 2026-10-03-안졸려 --follows ? --visits ? --skip ?

# 2026-09-22-밥먹다일어나  ·  조회 N  ·  https://www.instagram.com/reel/DdivEQWAm8_/
python3 scripts/log-insight.py 2026-09-22-밥먹다일어나 --follows ? --visits ? --skip ?

# 2026-09-23-한번만더  ·  조회 N  ·  https://www.instagram.com/reel/DdlGQRXDgok/
python3 scripts/log-insight.py 2026-09-23-한번만더 --follows ? --visits ? --skip ?

# 2026-09-02-자라고하면  ·  조회 N  ·  https://www.instagram.com/reel/DdBqMTkDi_1/
python3 scripts/log-insight.py 2026-09-02-자라고하면 --follows ? --visits ? --skip ?

# 2026-09-02-동생한테양보해  ·  조회 N  ·  https://www.instagram.com/reel/Dc0j2cZCKgs/
python3 scripts/log-insight.py 2026-09-02-동생한테양보해 --follows ? --visits ? --skip ?

# 2026-09-16-동생만좋아하잖아  ·  조회 N  ·  https://www.instagram.com/reel/DdZg3lHgCSD/
python3 scripts/log-insight.py 2026-09-16-동생만좋아하잖아 --follows ? --visits ? --skip ?

# 2026-10-13-다해야돼  ·  조회 ?  ·  https://www.instagram.com/reel/Dd6KmzyAHgD/
python3 scripts/log-insight.py 2026-10-13-다해야돼 --follows ? --visits ? --skip ?

## 그리고 계정 30일 한 줄 (인사이트 → 개요 → 프로필 활동)

python3 scripts/log-insight.py --account --period 30d \
    --views ? --viewers ? --reactions ? --profile-visits ? --followers ? --net-followers ?

## 다 돌린 뒤

python3 scripts/log-insight.py --show        # 사람이 넣은 값만 다시 본다
python3 scripts/rank-performance.py          # 세 관문(도달·체류·팔로우)이 채워진다
