# AUTOMATION — 매일 자동 운영 (사람은 승인만)

> 목표: **생성 → 게시까지 자동.** 사람이 하는 건 승인 하나.

## 전체 흐름

```
월 08:00  유튜브 트렌드 갱신              (자동)
매일 09:00  카드뉴스 1건 생성 → drafts     (자동) → 맥 알림 "승인해주세요"
           ↓
           👤 승인 = 폴더를 approved 로 이동   ← 사람은 여기만
           ↓
매일 21:00  승인본을 인스타 캐러셀 게시     (자동) → 알림 "게시 완료"
```

**승인 방법 (둘 중 편한 것)**
- 채팅에서: **"승인할게"** → 내가 옮김
- 직접: Finder에서 `output/drafts/{폴더}` → `output/approved/`로 드래그

게시 이력은 `output/posted.log`에 남고, **같은 폴더는 두 번 게시되지 않는다.**

## 설치 (지금 바로 가능)

```bash
cd ~/dev/little-tale-marketing && ./scripts/setup-cron.sh install
```
확인·해제: `./scripts/setup-cron.sh status` / `remove`

⚠️ **맥이 켜져 있어야 실행된다**(절전 중엔 건너뜀). 항상 돌게 하려면 맥 절전 해제 또는
클라우드 실행이 필요 — 우선 로컬로 시작하고, 매일이 안정되면 옮긴다.

## 게시 자동화에 필요한 것 (사용자 준비 — 내가 대신 못 함)

인스타 자동 게시는 **공식 Content Publishing API**로 합법이다. 단 전제가 있다:

| # | 준비물 | 소요 | 비고 |
|---|--------|------|------|
| 0 | ~~인스타 계정 개설~~ | — | ✅ **완료** — `@littletale_official` (2026-08-03) |
| 1 | 인스타 계정을 **프로페셔널(비즈니스/크리에이터)**로 전환 | 5분 | 앱에서 설정 → 계정 유형 |
| 2 | **페이스북 페이지** 생성 + 인스타와 연결 | 10분 | API 요건 |
| 3 | **Meta 개발자 앱** 생성 | 15분 | developers.facebook.com |
| 4 | `instagram_business_content_publish` 권한 **앱 검수** | **2~4주** ⏳ | 가장 긴 구간 — 먼저 신청할 것 |
| 5 | **장기 액세스 토큰** 발급 → `.env` | 10분 | 60일마다 갱신 필요 |
| 6 | **공개 이미지 호스팅** | 30분 | 아래 참조 |

> 계정 생성·비밀번호 입력·권한 승인은 **내가 대신할 수 없다**(정책). 위 6개는 직접 해야 한다.
> 하되, 각 단계에서 막히면 물어보면 화면 보고 안내한다.

### 왜 이미지 호스팅이 필요한가
인스타 API는 로컬 파일을 못 받고 **공개 URL만** 받는다. 추천 순서:
1. **Cloudflare R2** (무료 10GB, S3 호환) — 가장 무난
2. **Supabase Storage** — 제품이 이미 Supabase를 쓰니 계정 재사용 가능
3. **GitHub 공개 레포 + raw URL** — 가장 간단·무료. 단 이미지 전용 레포를 따로 만들 것
   (이 마케팅 레포는 전략 문서가 있어 공개 금지)

발급 후 `.env`에:
```
IG_USER_ID=17841400000000000
IG_ACCESS_TOKEN=EAA...
PUBLIC_IMAGE_BASE=https://your-host.example.com/cardnews
```

## Buffer 큐 적재 (검수를 안 기다리는 길) — 2026-08-18 신설

위 6단계 중 **4번(앱 검수 2~4주)이 게시를 막고 있다.** Buffer 를 거치면 그 구간을 안 기다린다 —
Buffer 가 이미 승인받은 앱이고, 우리는 채널 연결과 API 키 발급만 하면 된다 ([ADR-0025](decisions/0025-buffer-queue-via-r2.md)).

```bash
./scripts/publish-buffer.sh output/drafts/2026-08-16-미워                    # 큐 다음 자리
./scripts/publish-buffer.sh <폴더> --at 2026-08-19T10:00:00.000Z            # 시각 지정(UTC)
./scripts/publish-buffer.sh <폴더> --dry-run                                 # 안 올리고 페이로드만
```

🔴 **이건 «게시»가 아니라 «큐 적재»다.** 발행 버튼은 사람이 Buffer 에서 누른다 — 대외 노출물의
되돌리기 비용이 다르다(PRINCIPLES **P8**). 적재 이력은 `output/queued.log` 에 쌓이고,
실제 게시 원장인 `output/posted.log` 는 건드리지 않는다.

### 왜 R2 를 먼저 거치나
**Buffer API 에는 파일 업로드 엔드포인트가 없다.** 미디어는 공개 HTTPS 직링크여야 하고,
Buffer 는 예약 시점이 아니라 **발행 시점**에 그 URL 을 가지러 온다 — presigned 같은 만료 URL 은
못 쓴다. 인스타 API 의 `PUBLIC_IMAGE_BASE` 와 **같은 요구**라, R2 를 한 번 붙이면 두 경로가 같이 풀린다.

`scripts/upload-r2.py` 는 키에 **내용 해시**를 박는다(`reel-e8cd94a6.mp4`). 큐에 올려둔 릴스를
재렌더해도 예약해둔 URL 이 안 덮이기 때문이다 — 안 그러면 **예약한 것과 다른 영상이 나간다.**

### 준비 (사용자 — 30분)
| # | 할 일 | 어디 |
|---|-------|------|
| 1 | R2 버킷 생성 | Cloudflare 대시보드 → R2 (무료 10GB) |
| 2 | 버킷 **Public Access** 켜기 (`r2.dev` 또는 커스텀 도메인) | 버킷 → Settings → Public access |
| 3 | R2 API 토큰 발급 (Object Read & Write) | R2 → Manage API Tokens |
| 4 | Buffer 가입 → 인스타 채널 연결 | buffer.com |
| 5 | Buffer API 키 발급 | publish.buffer.com/settings/api |

`.env` 에:
```
R2_ACCOUNT_ID=...
R2_ACCESS_KEY_ID=...
R2_SECRET_ACCESS_KEY=...
R2_BUCKET=littletale-media
R2_PUBLIC_BASE=https://pub-xxxxxxxx.r2.dev
BUFFER_API_KEY=...
BUFFER_CHANNEL_ID=          # 비워두면 인스타 채널을 자동으로 찾는다
```

### 대화로 큐에 꽂기 (MCP)
`.mcp.json` 에 Buffer 공식 MCP 서버가 등록돼 있다(`https://mcp.buffer.com/mcp`). 채널 조회·초안
작성·큐 확인을 대화에서 바로 할 수 있다. 단 **`.env` 가 아니라 셸 환경변수**를 읽으므로
`~/.zshrc` 에 `export BUFFER_API_KEY=...` 를 넣어야 붙는다(안 넣으면 서버가 401 로 뜬다).

미디어 업로드는 MCP 가 못 한다 — 파일 → 공개 URL 은 위 스크립트 몫이다.

### 무료 플랜에서 알고 있어야 할 것
- **채널 3개 · 채널당 대기 10개.** 발행되면 자리가 도니 «총 10개»가 아니라 «동시 대기 10개»다.
- **첫 댓글 자동 등록이 없다**(유료 + 프로페셔널 계정 + 자동발행 릴스 전용). 스크립트가 끝에
  `comment.txt` 를 꺼내 주니 발행 직후 손으로 붙인다.
- 인스타 음악·효과가 붙은 영상은 자동발행이 아니라 **폰 알림 발행**으로 떨어진다. 우리 릴스는
  자체 오디오라 해당 없다.
- 릴스 요건: MP4 **H.264**(HEVC·MOV 불가) · 3초~15분 · 4:5~9:16 · 300MB 이하.
  우리 `compose-reel.sh` 는 `libx264 + yuv420p + faststart`, 1080×1920, 30초대 → 전부 안쪽이다.

## 지금 당장 되는 것 / 나중에 되는 것

| | 상태 |
|---|---|
| 트렌드 수집·분석 | ✅ 지금 자동 |
| 주제 선정·카피·이미지·렌더 | ✅ 지금 자동 |
| 매일 스케줄 실행 + 알림 | ✅ 지금 자동 (cron 설치하면) |
| 캡션·해시태그 생성 | ✅ 지금 자동 |
| **Buffer 큐 적재** | ✅ 지금 자동 (R2 + Buffer 키만 넣으면) — 발행 버튼은 사람이 |
| **인스타 직접 게시** | ⏳ **API 검수 통과 후 자동.** 그 전엔 Buffer 경로로 간다 |
| 스레드 게시 | 🔜 Threads API 있음 — 인스타 안정화 후 추가 |
| 틱톡 게시 | 🔜 영상 파이프라인 이후 |

## 제약 (알고 있어야 할 것)

- **캐러셀 최대 10장** (우리는 8장 — 여유 있음). 1:1 비율 기준, 우리 1080×1080 적합.
- **하루 50건 게시 한도** — 매일 1건이라 무관.
- **토큰 60일 만료** — 갱신 알림을 캘린더에 걸어둘 것.
- **알고리즘 리스크**: API 게시가 도달을 낮춘다는 통설이 있으나 확정된 근거는 없다.
  게시 시작 후 도달·저장을 `SWIPE-FILE.md`에 기록해 실제로 확인한다.

## 문제가 생기면
- 로그: `logs/YYYY-MM-DD.log`
- 게시 이력: `output/posted.log`
- 수동 실행: `./scripts/daily-run.sh create` / `publish` / `trends`
