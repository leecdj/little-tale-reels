#!/usr/bin/env python3
"""하네스 자체를 검사한다 — «안 터지고 조용히 틀리는» 자리를 기계로 잡는다.

🔴 왜 있나 (2026-08-25):
   이 레포의 게이트는 «터지는 것»은 잘 잡는다. 못 잡는 건 **침묵**이다.
   하루에 셋이 났고 셋 다 실패하지 않았다:

   ① `voice/.gaps.json` 을 **읽는 쪽만 남고 쓰는 쪽이 사라졌다.** `fit-to-voice.py` 가
      예외를 먹고 상수 GAP 으로 떨어졌다. 두 파일은 각각 멀쩡했다 — 깨진 건 «사이»다.
   ② `for f in $(git ls-files)` 가 한글 경로를 건너뛰고 「0건 ✓」이라고 **거짓 보고**했다.
   ③ 렌더가 아는 타입과 검사기가 아는 타입이 갈렸다(카드뉴스 `scene` · top5 포스터).
      검사기는 «실패»가 아니라 **헛돌았다.**

   셋의 공통 성질: **한쪽만 바뀌어도 아무도 안 죽는다.**

무엇을 보나:
  ① 파일 계약 — 중간 산출물마다 «쓰는 스크립트 ≥1 · 읽는 스크립트 ≥1»
  ② 목록 계약 — 렌더 템플릿이 아는 타입 ↔ 검사기가 아는 타입
  ③ 전수 검사 안전성 — `git ls-files` 를 그대로 루프에 쓰는 코드 (①의 원인)
  ④ 이름 계약 — «부르는데 정의가 없는» 이름 (파이썬 모듈 레벨 · 템플릿 JS)
  ⑤ 규칙 계약 — 검사기가 내는 문구 ↔ 시험이 단언하는 문구 (양방향)
  ⑥ 합성 경로 계약 — 대본을 굽는 체인이 «만들 때»와 «고칠 때» 한 벌인가 (③의 변종)
  ⑦ ADR 사슬 계약 — 갈음(supersedes)이 양쪽 문서에 적혔고 가리키는 번호가 실존하는가

무엇을 안 보나:
  · 산출물의 내용 — 그건 check-storyboard/check-render/check-slides 몫이다
  · «읽는 쪽 없는 결정» — 사용자 확정이 코드에 안 박히고 채팅에만 남는 것.
    ①의 거울상인데 기계로 만들 방법을 아직 못 찾았다. **알고 있는 구멍**이다.
"""
import os
import re
import pathlib
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _repo_files import repo_files, repo_root      # noqa: E402

# ══ ① 파일 계약 ═══════════════════════════════════════════════════════════
# 🔴 여기 적힌 것만 검사한다. 그리고 **안 적힌 것은 아래 ①-b 가 보고**한다 —
#    표가 낡으면 검사가 조용히 줄어들기 때문이다(그게 이 파일이 막으려는 병이다).
CONTRACTS = [
    {
        "art": ".approved-script",
        "writers": ["approve-script.sh"],
        "readers": ["export-episodes.py"],
        "why": "**게이트 ① 승인 기록**(sha256 한 줄 + 시각 · P2 · 2026-10-16). 조종간의 「대본 승인」이 이 파일이 되고 "
               "`ops/runner.sh script` 가 그 뒤에 그림을 굽는다. 🔴 조용히 틀릴 자리라 표에 적는다: 기록이 안 남아도 그림은 "
               "굽히고 편은 그대로 간다 — `export-episodes.folder_state` 만 script-approved 를 못 읽어 진행판 레일이 한 칸 뒤에 선다. "
               "`ops/runner.sh` 는 approve-script.sh 를 **부르기만** 하므로 쓰는 쪽에 안 적는다.",
    },
    {
        "art": ".r2-urls.json",
        "writers": ["ops/runner.sh"],
        "readers": ["export-episodes.py"],
        "why": "**그림의 R2 공개 URL 목록**(ADR-0753 D2 · 2026-10-28). `ops/runner.sh script|redo-cut` 가 upload-r2.py 로 올린 뒤 scenes/ 에 쓰고 "
               "`export-episodes.py` 가 doc.pictures 로 싣는다 — /admin 마케팅 조종간은 https 만 그린다. 🔴 조용히 틀릴 자리: 안 써지면 그림은 "
               "구워져 있는데 화면엔 자리 표시만 나온다. 러너는 db 에 직접 쓰지 않으므로 이 파일이 유일한 길이다.",
    },
    {
        "art": ".r2-video.json",
        "writers": ["ops/runner.sh"],
        "readers": ["export-episodes.py"],
        "why": "**완성본의 R2 공개 URL**(ADR-0753 D2). `ops/runner.sh ship` 이 ship-check 통과 뒤 올리고 쓴다 · doc.video 로 실린다. "
               "안 써지면 «완성본 승인» 카드에 영상이 없다.",
    },
    {
        "art": ".runner-note",
        "writers": ["ops/runner.sh"],
        "readers": ["export-episodes.py"],
        "why": "**러너의 편 메모**(ADR-0753 D2) — finish() 가 NOTE 를 적고 doc.note 로 실린다(「그림 N장 · 승인 대기」 · 「R2 키 없음」). "
               "없어도 터지지 않고 카드의 설명 줄만 빈다.",
    },
    {
        "art": "data/script-feedback",
        "writers": ["request-apply.py"],
        "readers": [".claude/skills/littletale-script/SKILL.md", "reel-writer"],
        "why": "**사장님이 지시함에서 고친 대사의 원장**(ADR-0755 D4 · 2026-10-29) — `request-apply.py --settle` 이 대사가 바뀐 컷마다 "
               "`{at, slug, cut, before, after, instruction, by}` 한 줄을 `data/script-feedback/<slug>.jsonl` 에 덧붙이고, `littletale-script` 스킬 4·6번과 "
               "`reel-writer` 가 대본을 쓰기 전에 읽는다(스킬 7-5 「고친 방식은 4·6번에 추가한다」를 파일로 푼 것 — 러너는 git 을 안 써서 스킬 본문을 못 고친다 · ADR-0718). "
               "🔴 조용히 틀릴 자리: 쓰는 쪽이 사라지면 사장님이 고친 말이 다음 대본에 안 돌아오고, 그 사실을 아무도 못 본다 — 대본은 그대로 나온다.",
    },
    {
        "art": "data/hook-material",
        "writers": ["collect-hook-material.sh"],
        "readers": [".claude/skills/cockpit-propose/SKILL.md"],
        "why": "**월요 첫마디 재료**(ADR-0755 D5 · 2026-10-29) — `collect-hook-material.sh <week>` 가 네이버 지식iN·카페 스니펫 · YouTube 댓글 · Reddit(--merge) 을 "
               "`data/hook-material/<week>.json` 으로 모으고, `cockpit-propose` 3-1 이 reel-writer 의 첫마디 표에 재료로 준다. 인스타 댓글 원천은 **없다**(ADR-0045 §3). "
               "🔴 조용히 틀릴 자리: 쓰는 쪽이 사라져도 후보 6개는 나온다 — 재료 없이 지어낸 첫마디(스킬 4번 「지어낸 겉말」)가 올라가고 아무것도 안 터진다.",
    },
    {
        "art": ".ship-check.ok",
        "writers": ["ops/runner.sh"],
        "readers": ["export-episodes.py"],
        "why": "**ship-check 통과 표식**(P2 · 2026-10-16). `ops/runner.sh ship` 이 하드 점검을 **통과했을 때만** 쓰고 "
               "`export-episodes.folder_state` 가 ship-checked 로 읽는다 — 조종간 진행판의 «완성본 승인» 버튼이 이 파일에 달려 있다. "
               "🔴 조용히 틀릴 자리: 안 써지면 편은 baked 에 머물고 버튼이 안 선다. 터지는 것도 비는 것도 없다.",
    },
    {
        "art": ".stage.png",
        "writers": ["gen-stage.sh"],
        "readers": ["gen-scenes.sh"],
        "why": "편이 서는 **방을 사람 없이 그린 한 장** — 모든 끝 그림의 배경 참조다 "
               "(2026-09-24 · ADR-0514 · 사장님 「영상 클립별로 배경 등이 잘 연결이 안 돼」). "
               "🔴 조용히 틀릴 자리라 표에 적는다: 이 판이 안 붙어도 그림은 **다 나온다.** "
               "터지는 것도 비는 것도 없고, 컷마다 방이 조금씩 다른 완성본이 그대로 게이트를 "
               "통과한다 — 사람이 영상을 봐야 안다. 실제로 그렇게 여러 편이 나갔고 사장님이 "
               "찾았다. 🔴 `gen-scene.sh` 는 읽는 쪽에 안 적는다 — 바이트는 거기서 읽지만 "
               "경로를 `SCENE_PLACE_REF` **환경변수**로 받으므로 이 파일 이름이 거기 없다. "
               "배선이 끊기면 `gen-scenes.sh` 쪽이 먼저 끊긴다(판을 굽지도, 넘기지도 않게 된다).",
    },
    {
        "art": ".open-at.json",
        "writers": ["compose-reel-v2.sh"],
        "readers": ["ship-check.sh"],
        "why": "**여는 구간이 실제로 끝난 시각** (2026-09-24 · ADR-0520). 진단의 테스트 "
               "변수는 «첫 2초» 하나인데, 자막 PNG 는 줄 단위로 얹히므로 2.000초 한복판에서 "
               "못 간다 — 합성이 제일 가까운 줄 경계를 골라 여기 적는다. 🔴 조용히 틀릴 "
               "자리라 표에 적는다: 이 파일이 없어도 영상은 **다 나온다**(옛 규격 그대로). "
               "터지는 것도 비는 것도 없고, 첫 2초만 안 바뀐 편이 게이트를 통과한다 — 그러면 "
               "EP.17~19 원장이 「바꿨다고 적고 안 바꾼 편」으로 오염된다. ship-check ③-4c 가 "
               "그걸 본다. 🔴 대본의 `meta.openSec` 을 게이트가 따로 계산하면 안 된다 — "
               "`.cap-times.json` 이 이미 배운 자리다(CLAUDE.md §9).",
    },
    {
        "art": ".cap-times.json",
        "writers": ["compose-reel-v2.sh"],
        "readers": ["ship-check.sh"],
        "why": "자막 줄이 **실제로 뜨는 시각**(합성 직후 타임라인). ship-check ③-3 은 «한 "
               "프레임만 어두운 자리»를 찾는데, 줄이 바뀌는 프레임은 들어오는 자막의 알파가 "
               "0 이라 구조적으로 어둡다 — 그 자리를 건너뛰려면 시각을 알아야 한다. 🔴 예전엔 "
               "게이트가 `cuts[].voSec` 을 더해 **따로 계산했고**, 합성이 넣은 숨"
               "(`meta.beat` · ADR-0478)을 모른 채 0.45초 앞선 자리를 재서 멀쩡한 줄 경계를 "
               "반려했다(물줘 9.43초). 같은 값을 두 곳에서 재면 조용히 갈린다(CLAUDE.md §9) — "
               "그래서 자는 합성 한 곳이다. 🔴 이 파일이 없는 옛 편은 게이트가 옛 산식으로 "
               "떨어진다(그 편들엔 숨이 없어 두 값이 같다).",
    },
    {
        "art": ".lipsync-",
        "writers": ["lipsync-align.py"],
        "readers": ["trim-clips.py", "ship-check.sh"],
        "why": "대사 컷 클립의 **입↔소리 영수증** (2026-09-21 신설 · 사장님 「내가 생각하는 "
               "우리 영상 최고 문제점이 입모양이 안맞는거야」). 잰 값(Kling 말 구간 · 우리 TTS "
               "말 구간 · 최대 어긋남)과 «손댔나 안 댔나»가 여기 남는다. 🔴 읽는 쪽이 둘인 "
               "이유가 다르다: `trim-clips.py` 는 이 파일이 있으면 **그 컷을 건드리지 않는다** "
               "— 거기서 «살아 있는 창»을 다시 찾아 자르면 맞아 있던 입이 통째로 깨진다. "
               "`ship-check.sh` ①-10 은 이 파일이 **없으면 실패**한다 — 없다는 건 소리 없이 "
               "구웠다는 뜻이고, 그 편은 이 개선을 아예 안 받은 것이다. 🔴 조용히 틀릴 자리라 "
               "표에 적는다: 영수증이 사라져도 클립 파일은 멀쩡히 있어서 아무것도 안 터진다.",
    },
    {
        "art": ".assets-r2.json",
        "writers": ["restore-from-r2.py"],
        "readers": ["restore-from-r2.py"],
        "why": "편의 그림·음성을 R2 에 올린 «이름→URL» 원장. 🔴 ADR-0236 의 **원격판**이다 — "
               "그 ADR 은 「워크트리에서 태어난 산출물은 워크트리를 지우면 같이 죽는다」를 "
               "잡았는데 원격 컨테이너는 더 나쁘다: **되살릴 수 없다.** 실측(2026-09-20) 세 편의 "
               "그림 16장($X)과 음성 40줄이 gitignore 라 컨테이너에만 있었고, 환경 설정을 "
               "고치려면 새 세션을 열어야 하는데 새 세션은 main 에서 시작한다 — 그대로 열었으면 "
               "다시 굽는 값을 또 냈다. 🔴 쓰는 쪽과 읽는 쪽이 같은 파일인 이유는 "
               "`threads/.queued.tsv` 와 같다: 이건 «세션 간 기억»이라 배선이 두 파일에 갈리면 "
               "올리는 쪽이 사라져도 안 터진다.",
    },
    {
        "art": "_cta-wave-bg.mp4",
        "writers": ["wave-endcard.py"],
        "readers": ["compose-reel-v2.sh"],
        "why": "엔드카드의 밀리를 «손 흔드는 영상»으로 깔아 주는 1080x1920 배경 "
               "(2026-09-20 사장님 지시 · ADR-0442 D2 를 영상으로). 🔴 이 자리가 "
               "«조용히 틀릴» 수 있는 자리다 — 파일이 없으면 compose 가 **아무 말 없이** "
               "옛 동작(정지 그림)으로 돌아간다. 그게 재고 편을 안 건드리려고 고른 설계이자 "
               "동시에 위험이다: `render-reel-frames.sh` 가 `f-cta.png` 를 새로 구울 때마다 "
               "뚫어 둔 구멍이 메워지므로 **뚫는 일은 렌더 끝에서 같이** 일어나야 한다"
               "(지시로 적어두면 안 돌린다 · CLAUDE.md §9). 되돌리기는 "
               "`wave-endcard.py <폴더> --revert` 다.",
    },
    {
        "art": "threads/.queued.tsv",
        "writers": ["threads-refill.py"],
        "readers": ["threads-refill.py"],
        "why": "스레드 큐에 «어느 편을 이미 올렸나». 2026-09-04 신설 — Buffer 무료 플랜이 "
               "대기 10개라 14편이 한 번에 안 들어가고, 매일 자리가 나는 만큼 보충한다. "
               "🔴 쓰는 쪽과 읽는 쪽이 같은 파일인 이유는 이게 «세션 간 기억»이라서다 — "
               "본문 첫 줄로 맞추면 원고를 고치는 순간 키가 바뀌어 같은 편이 두 번 올라간다"
               "(질문 제거로 전 편의 마지막 문단이 실제로 바뀌었다). 그래서 슬러그→post id "
               "를 적고, 그 id 가 Buffer 에 아직 있는지 실물로 대조한다.",
    },
    {
        # 🔴 이름을 «prompt.txt» 로 둔다 — 실제 파일은 `cut{n}.prompt.txt` 이고,
        #    이 검사는 basename 을 스크립트에서 grep 하므로 glob(`*`)이나
        #    f-string 자리(`cutN`)를 쓰면 못 찾는다.
        "art": "scenes/prompt.txt",
        "writers": ["scene-prompt.py"],
        "readers": ["gen-scenes.sh", "check-prompts.py"],
        "why": "장면 그림 프롬프트. 2026-08-27 신설 — 대본을 고치고 scene-prompt.py 를 "
               "안 돌리면 **낡은 프롬프트로 굽는다**(P5 가 그걸 잡는다). 읽는 쪽이 둘인 "
               "이유는 관문(check-prompts.py)이 굽는 쪽과 같은 파일을 봐야 «굽기 전»이 "
               "성립하기 때문이다. 🔴 컷당 파일은 **둘**이다 — `cut{n}.prompt.txt`(끝)와 "
               "`cut{n}-a.prompt.txt`(시작). 2026-08-31 까지 관문이 끝만 읽어서 굽는 것의 "
               "절반이 무검사로 지나갔다(ADR-0145).",
    },
    {
        "art": "quote.json",
        "writers": ["fetch-quote-clip.sh"],
        "readers": ["fetch-quote-clip.sh"],
        "why": "인용편(ADR-0265)의 출처 원장 — 제목·채널·게시일·URL·발췌 구간. 2026-09-03 "
               "신설. 🔴 지금은 쓰는 쪽과 읽는 쪽이 **같다**(합계 15초 상한을 재려고 자기가 "
               "쓴 것을 다시 읽는다). 🔴 **화면 출처 표기는 이 파일이 아니라 대본이 진다** — "
               "2026-09-03 에 `check-storyboard.py` **S87** 을 심었고, 그것은 quote.json 이 "
               "아니라 `storyboard.json` 의 `cuts[].quoteSource` 를 본다. 화면에 나가는 건 "
               "원장이 아니라 대본이기 때문이다. 그래서 이 표의 readers 는 여전히 자기 자신뿐이고, "
               "그건 결함이 아니라 «원장은 사람이 옮겨 적을 값을 보관할 뿐»이라는 뜻이다.",
    },
    {
        "art": "scenes/.cta-src",
        "writers": ["use-cta.sh"],
        "readers": ["ship-check.sh"],
        "why": "CTA 그림을 «어느 화풍으로» 꺼냈나. 2026-08-27 신설 — 3D 편에 은행의 평면 2D "
               "CTA 가 나갔는데 길이·자막·픽셀 게이트가 전부 통과했다. 화풍은 «틀린 픽셀»이 "
               "아니라 «다른 픽셀»이라 규격으로 안 걸린다. 쓰는 쪽이 사라지면 읽는 쪽이 "
               "«스탬프 없음»으로 하드 실패하므로 조용히 틀릴 자리는 없다.",
    },
    {
        "art": ".subtitle-plan.json",
        "writers": ["plan-scene-subtitle.py"],
        "readers": ["check-scene-subtitle.py"],
        "why": "장면 자막의 «자리·지면·크기» 계약. 쓰는 쪽이 그림을 재서 정하고 읽는 쪽이 "
               "렌더본에서 확인한다. 🔴 여기 `ground` 는 **계획**이지 렌더가 실제로 그린 "
               "색이 아니다 — 검사기가 그걸 믿고 그쪽 극단만 글자로 찾다가 «계획은 잉크인데 "
               "렌더는 흰 글자»를 통째로 못 봤다(ADR-0105). 쓰는 쪽이 사라지면 읽는 쪽은 "
               "«.subtitle-plan.json 없음» 으로 하드 실패한다.",
    },
    {
        "art": "voice/.gaps.json",
        "writers": ["gen-voice-onetake.py"],
        "readers": ["fit-to-voice.py"],
        "why": "ADR-0057 쉼=실측. 2026-08-25 병합에서 쓰는 쪽이 사라지자 "
               "fit-to-voice 가 예외를 먹고 상수로 조용히 떨어졌다 — 이 검사의 계기다.",
    },
    {
        "art": "voice/.contig.json",
        "writers": ["gen-voice-onetake.py"],
        "readers": ["fit-to-voice.py"],
        "why": "2026-09-13 이어 붙은 조각(CONTIG). 같은 화자 줄은 원테이크를 격자에서 연속으로 잘라 "
               "자리 = 조각 길이다. 쓰는 쪽이 사라지면 fit-to-voice 가 숨·최소자리를 얹어 조각 사이에 "
               "무음이 끼고, 읽는 쪽이 사라지면 조각이 잘려 「나 나나를」이 돌아온다.",
    },
    {
        "art": "voice/_tts/",
        "writers": ["gen-say-clips.py", "gen-voice.sh"],
        "readers": ["gen-say-clips.py", "ship-check.sh"],
        "why": "ADR-0662 대사 컷의 **참조 TTS** 원본. 돌아온 소리를 다시 먹이면 복제의 복제가 되므로 "
               "다시 구울 때 참조는 여기서 온다. ADR-0738 이 `gen-voice.sh` 를 두 번째 쓰는 쪽으로 "
               "넣었다 — 대사 컷의 TTS 가 `voice/v-*.mp3`(클립에서 뜬 조각)를 덮던 것을 여기로 돌렸다. "
               "쓰는 쪽이 사라지면 대사를 고쳐도 참조가 옛 글인 채 굳고, 이 폴더가 «있나»로 ship-check ② "
               "가 옛 wan 갈래 편과 가르므로 읽는 쪽이 사라지면 재고 편이 거짓 반려된다.",
    },
    {
        "art": "voice/.lines.json",
        "writers": ["gen-voice-onetake.py", "gen-voice.sh"],
        "readers": ["ship-check.sh", "check-voice-align.py", "recompose-reel.sh"],
        "why": "음성 원장 — «어떤 문장으로 구웠는지». 없으면 자막↔음성 대조가 불가능하다.",
    },
    {
        "art": "frames/.manifest.json",
        "writers": ["render-reel-frames.sh"],
        "readers": ["ship-check.sh", "render-reel-frames.sh"],
        "why": "프레임 지문 — 다시 구울지 판단한다. 2026-08-25 에 «굽기 전에 쓰는» 버그로 "
               "안 구운 프레임을 «그대로»로 건너뛰어 옛 글귀가 그대로 나갔다.",
    },
    {
        # 🔴 이름이 «.plan.json» 이 아니다 — `render-motion-card.sh` 가 이미
        #    `motion/.plan.json` 을 쓰고, 이 검사는 basename 만 grep 하므로
        #    같은 이름이면 두 무관한 산출물이 한 계약으로 뭉개진다.
        "art": "clips/.clip-plan.json",
        "writers": ["plan-clips.py"],
        "readers": ["gen-clips.sh", "check-storyboard.py", "ship-check.sh",
                    "stills-to-clips.sh"],
        "why": "컷마다 «몇 초를 굽나»의 계약 (ADR-0132). 2026-08-28 신설 — 전에는 "
               "`--duration 5` 하드코딩이라 구운 초의 53.4%를 버렸다. 쓰는 쪽이 "
               "사라지면 `gen-clips.sh` 가 «계획 없음»으로 크레딧을 안 태우고 죽으므로 "
               "조용히 틀릴 자리는 없다. 🔴 합성(compose-reel-v2.sh)은 **읽는 쪽이 "
               "아니다** — 창은 storyboard 와 클립 파일에서 나온다(ADR-0129, PR #94 가 "
               "그 경로를 이미 없앴다).",
    },
    {
        "art": "clips/.band-shift.json",
        "writers": ["band-shift.py"],
        "readers": ["band-shift.py"],
        "why": "제목 띠가 머리를 깎아 **합성이 스스로 내린** 값의 원장 (ADR-0305 · "
               "컷 → {shiftY, crown, band}). 2026-09-05 사용자 확정 「자동으로 내리고 "
               "기록한다」의 «기록» 쪽이다. 🔴 이 파일이 없어도 화면은 옳게 나간다 — "
               "쓰는 쪽이 사라져도 **조용히 틀리지 않고 기록만 사라진다.** 그래서 여기 "
               "적는 값은 «누가 읽나»가 아니라 «왜 남기나»다: 자동으로 고치는 기계가 "
               "무엇을 고쳤는지 안 남기면, 다음 사람이 그림과 화면이 왜 다른지 못 찾는다.",
    },
    {
        # 🔴 이름이 «.plan.json» 이 아니라 «motion/.plan.json» — 위 `clips/.clip-plan.json`
        #    항목 주석이 겹침을 피하려고 스스로 이름을 바꾼 바로 그 산출물이다.
        #    여기 등록 안 하면 basename 검사가 «표에 없다」로 매번 🔺 를 찍는다
        #    (2026-08-28 이 branch 가 그 경고를 냈다 — Task 8 몫으로 미뤄 뒀던 것).
        "art": "motion/.plan.json",
        "writers": ["render-motion-card.sh"],
        "readers": ["render-motion-card.sh"],
        "why": "모션판(top5 트랙) 프레임 계획 — 몇 장을 몇 초씩 보여줄지. 같은 스크립트가 "
               "①에서 쓰고 ②(작업본)를 거쳐 곧바로 다시 읽는다(자기완결형 계약). "
               "`clips/.clip-plan.json` 과 베이스네임만 다르지만 무관한 산출물이다.",
    },
    {
        "art": "caption-question.json",
        "writers": ["mine-questions.py"],
        "readers": ["check-comment.py", "make-caption.py"],
        "why": "캡션 착지 질문의 근거 — 맘카페 실측 후보와 채택 기록 (ADR-0144). "
               "쓰는 쪽이 사라지면 게이트(Q1)가 «실패»가 아니라 **모든 편을 반려**하고, "
               "읽는 쪽이 사라지면 근거 없는 질문이 조용히 통과한다. "
               "🔴 읽는 쪽이 둘인 이유 (2026-09-01 · ADR-0162): v4 캡션은 **질문 한 줄**이라 "
               "그 줄이 곧 캡션이다 — 생성기(`make-caption.py`)가 같은 파일을 읽지 않으면 "
               "생성본과 근거가 갈리고, 갈린 걸 게이트가 매번 반려한다. 생성기 쪽이 "
               "사라지면 «실패»가 아니라 `meta.ask` 로 **조용히 떨어진다**.",
    },
]

# 🔴 **ffmpeg 도 «쓰는 쪽»이다** (2026-09-20 신설). `wave-endcard.py` 는 배경 영상을
#    `subprocess` 로 ffmpeg 에 시켜 만드는데, 위 토큰은 전부 «파이썬이 직접 연다» 꼴이라
#    하나도 안 걸렸다 — 계약이 «더 이상 쓰지 않는다»로 하드 실패했다. 쓰는 방법이
#    늘어난 것이지 계약이 깨진 게 아니다.
WRITE_TOKENS = (r"\.write_text\(", r"json\.dump\(", r'open\([^)]*["\']w', r'open\([^)]*["\']a', r"^\s*mv\s",
                r">\s*\"?\$", r"\.write\(", r"ffmpeg", r"str\(\s*\w+\s*\)\s*\]")
# 🔴 쓰는/읽는 쪽이 **에이전트**인 계약이 있다 (`brief.skeleton.json` · `brief.en.md`).
#    에이전트 파일은 산문이라 위의 «코드 모양» 토큰이 하나도 안 걸린다 — 그대로 두면
#    모든 에이전트 계약이 «더 이상 쓰지 않는다»로 하드 실패한다. 그래서 액터 종류마다
#    증거의 **모양**을 가른다: 코드는 쓰기 호출, 산문은 **쓰기 동사**다.
#    읽는 쪽은 원래 토큰이 `None`(언급만으로 증거)이라 갈릴 게 없다.
AGENT_WRITE_TOKENS = (r"쓴다", r"써요", r"낸다", r"만든다", r"저장한다")
READ_TOKENS = (r"\.read_text\(", r"json\.load", r"\bopen\(", r"grep\s", r"-f\s+\"?\$",
               r"\bcat\s", r"\[\s*-f")
# 🔴 경로를 **변수에 담아 나중에 쓰는** 패턴을 반드시 본다 — 이 레포가 거의 다 그렇다:
#      ledger_p = out / ".lines.json"   …  ledger_p.write_text(...)   (파이썬)
#      LEDGER="$DIR/voice/.lines.json"  …  > "$LEDGER"                (셸)
#    파일 이름 «근처»만 보면 이런 코드를 «안 쓴다»고 오판한다(첫 판이 그랬다).
HANDLE_PY = re.compile(r"^\s*(\w+)\s*=\s*[^=].*")
HANDLE_SH = re.compile(r"^\s*(\w+)=")


def _handles(lines, base):
    """파일 이름 + 그 이름(또는 그 이름을 담은 변수)이 나온 줄에서 대입된 변수들.

    🔴 **전파시킨다.** 셸이 파이썬 히어독에 환경변수로 넘기는 패턴이 흔하다:
         LEDGER="$DIR/voice/.lines.json"  →  LEDGER="$LEDGER" python3 -c '
         p = os.environ["LEDGER"]         →  p.write_text(...)
       한 번만 보면 `p` 를 못 찾아 «안 쓴다»고 오판한다.
    """
    hs = {base}
    for _ in range(3):                      # 3단계면 이 레포의 모든 사례를 덮는다
        grew = False
        for l in lines:
            if not any(h in l for h in hs):
                continue
            for rx in (HANDLE_PY, HANDLE_SH):
                m = rx.match(l)
                if m and m.group(1) not in ("if", "for", "while", "return") \
                        and m.group(1) not in hs:
                    hs.add(m.group(1)); grew = True
        if not grew:
            break
    return hs


def _evidence(path, art, tokens):
    """이 파일이 `art` 를 그 역할로 실제로 다루면 «증거 줄 번호»를 준다.

    `tokens` 가 None 이면 «코드에서 언급하기만 해도» 증거로 친다.
    🔴 읽는 쪽을 느슨하게 두는 이유: 오늘 사라진 건 **쓰는 쪽**이었다. 읽는 쪽까지
       토큰으로 조이면 `newer "$F"` 같은 자기 함수마다 오탐이 나서 소음이 된다.
       읽는 쪽에서 정말 위험한 건 «아무도 안 읽는 죽은 산출물»이고, 그건 언급 0으로 잡힌다.
    """
    base = os.path.basename(art)
    try:
        lines = open(path, encoding="utf-8", errors="ignore").read().split("\n")
    except OSError:
        return None
    hs = _handles(lines, base)
    for i, l in enumerate(lines, 1):
        if l.lstrip().startswith("#"):      # 주석은 증거가 아니다 — 주석만 남고 코드가
            continue                        # 사라지는 게 정확히 오늘 난 사고다
        if not any(h in l for h in hs):
            continue
        if tokens is None:
            return i
        for t in tokens:
            if re.search(t, l):
                return i
    return None


def _actor_path(root, name):
    """쓰는/읽는 쪽은 스크립트일 수도, 에이전트일 수도 있다.

    🔴 계약의 취지(쓰는 쪽이 사라지면 읽는 쪽이 조용히 깨진다)는 에이전트에도 그대로
       적용된다 — `brief.en.md` 를 쓰는 쪽이 사라지면 `en-writer` 가 한국어 원본을 보게
       되고, 보면 직역이 된다(설계 §4). 그런데 옛 판은 `scripts/` 아래 파일만 찾아서
       에이전트 이름을 적으면 «없어졌다»로 하드 실패했다."""
    if "/" in name:  # 레포 상대 경로(ops/runner.sh 처럼 scripts/ 밖의 액터 · P2 · 2026-10-16)
        p = os.path.join(root, name)
        return p if os.path.exists(p) else None
    for p in (os.path.join(root, "scripts", name),
              os.path.join(root, ".claude", "agents", f"{name}.md")):
        if os.path.exists(p):
            return p
    return None


def _write_tokens_for(path):
    """액터가 산문(에이전트)이면 쓰기 동사가 증거다 — 코드 토큰은 안 걸린다."""
    return AGENT_WRITE_TOKENS if path.endswith(".md") else WRITE_TOKENS


def check_file_contracts(root, fails, notes):
    for c in CONTRACTS:
        art, base = c["art"], os.path.basename(c["art"])
        w_ok, r_ok = [], []
        for name in c["writers"]:
            p = _actor_path(root, name)
            if p is None:
                fails.append(f"C1 {art}: 쓰는 쪽 `{name}` 이 없어졌다 "
                             f"(scripts/{name} · .claude/agents/{name}.md 둘 다 없다) — "
                             f"표(CONTRACTS)를 고치거나 파일을 되살려라")
                continue
            ln = _evidence(p, art, _write_tokens_for(p))
            (w_ok if ln else fails).append(
                f"{name}:{ln}" if ln else
                f"C1 🔴 {art}: `{name}` 이 이 파일을 **더 이상 쓰지 않는다.** "
                f"읽는 쪽({', '.join(c['readers'])})은 그대로라 «조용히» 깨진다. — {c['why']}")
        for name in c["readers"]:
            p = _actor_path(root, name)
            if p is None:
                fails.append(f"C1 {art}: 읽는 쪽 `{name}` 이 없어졌다 "
                             f"(scripts/{name} · .claude/agents/{name}.md 둘 다 없다)")
                continue
            ln = _evidence(p, art, None)
            (r_ok if ln else fails).append(
                f"{name}:{ln}" if ln else
                f"C1 🔴 {art}: `{name}` 이 이 파일을 **더 이상 읽지 않는다.** "
                f"쓰는 쪽만 남으면 죽은 산출물이다 — 지우든지 읽든지 정해라")
        if w_ok and r_ok:
            notes.append(f"  ✓ {art}  쓰기 {', '.join(w_ok)}  ·  읽기 {', '.join(r_ok)}")

    # ①-b 표에 없는 중간 산출물 — 표가 낡는 걸 막는다
    declared = {os.path.basename(c["art"]) for c in CONTRACTS}
    seen = {}
    for p in repo_files(under="scripts"):
        if not p.endswith((".py", ".sh")):
            continue
        txt = open(os.path.join(root, p), encoding="utf-8", errors="ignore").read()
        for m in re.findall(r"\.[a-z][a-z0-9-]*\.json", txt):
            if m not in declared and not m.endswith(".next.json"):
                seen.setdefault(m, set()).add(os.path.basename(p))
    for art, who in sorted(seen.items()):
        if len(who) > 1:      # 한 스크립트 안에서만 쓰면 «사이»가 없다 — 계약이 아니다
            notes.append(f"  🔺 {art} 가 표(CONTRACTS)에 없다 — {len(who)}개 스크립트가 "
                         f"주고받는다({', '.join(sorted(who))}). 계약이면 표에 적어라")


# ══ ② 목록 계약 ═══════════════════════════════════════════════════════════
# 렌더가 아는 «종류»와 검사기가 아는 «종류»가 갈리면, 검사기는 실패하지 않고 **헛돈다**.
LIST_CONTRACTS = [
    {"name": "릴스 착지(landing)",
     "a": ("scripts/check-storyboard.py", r"LANDINGS\s*=\s*\(([^)]*)\)"),
     "b": ("brand/templates/reel-frame.html", None),
     "why": "ADR-0055 가 research 를 더했을 때 한쪽만 알면 조용히 갈린다"},
]


def check_list_contracts(root, fails, notes):
    for lc in LIST_CONTRACTS:
        pa, ra = lc["a"]
        fa = os.path.join(root, pa)
        if not os.path.exists(fa):
            fails.append(f"C2 {lc['name']}: `{pa}` 이 없다")
            continue
        m = re.search(ra, open(fa, encoding="utf-8", errors="ignore").read())
        if not m:
            fails.append(f"C2 {lc['name']}: `{pa}` 에서 목록을 못 찾았다 "
                         f"(정규식 `{ra}` — 코드가 바뀌었으면 여기도 고쳐라)")
            continue
        kinds = [k.strip().strip('"\'') for k in m.group(1).split(",") if k.strip()]
        pb, _ = lc["b"]
        fb = os.path.join(root, pb)
        txt = open(fb, encoding="utf-8", errors="ignore").read() if os.path.exists(fb) else ""
        missing = [k for k in kinds if k and k not in txt]
        if missing:
            notes.append(f"  🔺 {lc['name']}: `{pb}` 에 안 보이는 종류 {missing} — "
                         f"렌더가 모르는 값이면 화면에서 조용히 빠진다. {lc['why']}")
        else:
            notes.append(f"  ✓ {lc['name']}  {kinds}")


# ══ ②-b 캐스트 목록 계약 ═════════════════════════════════════════════════
# 🔴 왜 있나 (2026-09-06 실측 사고):
#    친구 배역이 «토리» → «호두» 로 개명되면서 그림 파일과 캐스트 README 는 옮겼는데
#    **코드의 배우 목록 네 곳이 안 따라왔다.** 터진 데는 하나도 없었다:
#      · `scene-prompt.signatures()` 가 「토리」를 찾다가 못 찾자, README 블록의 「호두」 줄이
#        **머리 낱말로 안 잡히고 앞 배우의 서명에 이어 붙었다** — 호두가 통째로 사라졌다.
#        그 배우가 나오는 편은 서명 없이 구워져 «이름 없는 아이»가 됐을 것이다.
#      · `acting-direction.CAST` 에 「호두」·「선생님」이 없어 그 얼굴들이 **표정 지시를 못 받았다**
#        (CLAUDE.md 「화면에 선 사람은 전부 표정을 연기한다」 · ADR-0035).
#    👉 이름은 **README 서명 블록이 정본**이고, 코드 목록은 그걸 따라야 한다.
CAST_LISTS = [
    ("scripts/scene-prompt.py", r"SIGN_NAMES\s*=\s*\(([^)]*)\)",
     "서명을 읽을 이름 — README 블록과 **정확히 같아야** 한다", True),
    ("scripts/scene-prompt.py", r"CAST_NAMES\s*=\s*\(([^)]*)\)",
     "프롬프트에서 이름을 알아보는 목록 — 서명 있는 배우를 **다 담아야** 한다", False),
    ("scripts/acting-direction.py", r"^CAST\s*=\s*\(([^)]*)\)",
     "표정 지시를 받을 배우 — 서명 있는 배우를 **다 담아야** 한다", False),
]


def _sheet_sign_names(root):
    """캐스트 README 의 «프롬프트에 쓰는 영문 서명» 블록에 실제로 있는 한국어 이름."""
    f = os.path.join(root, "brand", "assets", "character", "README.md")
    if not os.path.exists(f):
        return None
    txt = open(f, encoding="utf-8", errors="ignore").read()
    part = txt.split("프롬프트에 쓰는 영문 서명", 1)
    if len(part) < 2 or "`" * 3 not in part[1]:
        return None
    body = part[1].split("`" * 3)[1]
    out = []
    for line in body.splitlines():
        if not line.strip():
            continue
        head = line.split()[0]
        # 머리 낱말 = 짧은 한글 이름. 이어지는 설명 줄은 영문이라 안 걸린다.
        if 2 <= len(head) <= 4 and not head[0].isascii() and head not in out:
            out.append(head)
    return out


def check_cast_lists(root, fails, notes):
    sheet = _sheet_sign_names(root)
    if sheet is None:
        fails.append("C2b 캐스트 README 의 «프롬프트에 쓰는 영문 서명» 블록을 못 찾았다 — "
                     "배우 이름의 정본이 사라지면 나머지 목록을 대조할 데가 없다")
        return
    for path, rx, why, exact in CAST_LISTS:
        f = os.path.join(root, path)
        if not os.path.exists(f):
            fails.append(f"C2b `{path}` 이 없다")
            continue
        m = re.search(rx, open(f, encoding="utf-8", errors="ignore").read(), re.M)
        if not m:
            fails.append(f"C2b `{path}` 에서 배우 목록을 못 찾았다 (정규식 `{rx}`) — "
                         f"코드가 바뀌었으면 여기도 고쳐라")
            continue
        got = [k.strip().strip('"\'') for k in m.group(1).split(",") if k.strip()]
        missing = [n for n in sheet if n not in got]
        if missing:
            fails.append(f"C2b `{path}` 의 배우 목록에 {missing} 이 없다 — {why}. "
                         f"README 서명 블록에는 {sheet} 가 있다. "
                         f"🔴 개명·새 배역은 **터지지 않고 조용히 빠진다**(서명 없이 구워진다)")
            continue
        extra = [n for n in got if n not in sheet]
        if exact and extra:
            fails.append(f"C2b `{path}` 의 배우 목록에 README 서명 블록에 없는 {extra} 가 있다 — "
                         f"{why}. 서명이 없는 이름을 머리 낱말로 찾으면 **그 줄이 앞 배우의 "
                         f"서명에 이어 붙는다**(2026-09-06 에 호두가 그렇게 사라졌다)")
        elif extra:
            notes.append(f"  ✓ 캐스트 목록 `{os.path.basename(path)}` — 서명 {len(sheet)}명 포함 "
                         f"(+시트 없는 배역 {extra})")
        else:
            notes.append(f"  ✓ 캐스트 목록 `{os.path.basename(path)}` — {got}")


# ══ ③ 전수 검사 안전성 ════════════════════════════════════════════════════
SWEEP_BAD = [
    (r"for\s+\w+\s+in\s+\$\(git\s+ls-files", "`for f in $(git ls-files)` — 한글 경로가 "
     "이스케이프돼 **조용히 건너뛴다.** `scripts/_repo_files.py` 를 쓰거나 `-z` + `xargs -0`"),
    (r"git\s+ls-files[^|\n]*\|\s*while\s+read", "`git ls-files | while read` — 같은 병이다. "
     "`-z` 와 `read -d ''` 를 쓰거나 `_repo_files.py`"),
]
# 🔴 자기 자신과 **자기 테스트**는 뺀다 — 테스트는 «나쁜 예»를 일부러 문자열로 들고 있다.
SWEEP_SKIP = ("scripts/check-harness.py", "scripts/_repo_files.py",
              "scripts/check-harness.test.sh")


def check_sweeps(root, fails, notes):
    hit = 0
    for p in repo_files():
        if p in SWEEP_SKIP or not p.endswith((".py", ".sh")):
            continue
        for i, line in enumerate(
                open(os.path.join(root, p), encoding="utf-8", errors="ignore").read().split("\n"), 1):
            if line.lstrip().startswith("#"):
                continue
            for pat, why in SWEEP_BAD:
                if re.search(pat, line):
                    fails.append(f"C3 {p}:{i} — {why}")
                    hit += 1
    if not hit:
        notes.append("  ✓ 전수 검사가 한글 경로를 건너뛰는 자리 없음")


# ══ ④ 이름 계약 — «호출은 있는데 정의가 없다» ═══════════════════════════
# 🔴 2026-08-25 에 **세 번** 났다. 전부 병합이 «쓰는 쪽»은 남기고 «정의»만 지운 형태다:
#    · `brTitle`      (reel-frame.html) → ReferenceError → **커버가 12KB 백지**로 나갔다
#    · `TTL_Y2_MAX`   (check-render.py) → NameError → 게이트가 통째로 죽었다
#    · R11-11 면제 블록 (check-render.py) → 연구 프레임 6장이 오반려됐다
#    셋 다 **문법 검사를 통과한다**(파싱은 멀쩡하다). 픽셀 게이트도 못 잡았다 —
#    커버는 `f-cover` 가 R11-1(불투명)만 받아서 **백지여도 통과**시킨다. 그런데 커버는
#    「영상 첫 1초 + 피드 그리드 썸네일」이라 사람에겐 제일 크게 보인다.
#    🔴 **게이트 사각지대 × 노출 최대**의 조합이고, 실제로 굽고 눈으로 봐야 나왔다.
#    제보: jueunlee-20 · 04
#
# 파이썬은 정적으로 잡힌다 — 모듈 레벨에서 «참조하는 이름 ⊆ 정의 ∪ import ∪ builtins».
# 템플릿 JS 는 `node --check` 로 **못 잡는다**(문법은 멀쩡하고 실행해야 난다) — 그래서
# 여기서는 «같은 파일 + 짝 .js 안에 정의가 있나»만 본다. 완전하진 않지만 오늘 셋 중
# 둘을 잡는다. 나머지 반쪽은 렌더가 콘솔 에러 0 을 확인하는 쪽이다(별건).
import ast
import builtins as _bi

PY_TARGETS = ("scripts/check-render.py", "scripts/check-storyboard.py",
              "scripts/check-slides.py", "scripts/gen-voice-onetake.py",
              "scripts/fit-to-voice.py", "scripts/scene-prompt.py",
              # 수사 표 — `check-storyboard.py`(S71)·`check-voice-align.py` 가 같이 쓴다 (ADR-0137)
              "scripts/_korean_num.py", "scripts/check-voice-align.py")
JS_PAIRS = [("brand/templates/reel-frame.html", "brand/reel-frame.js"),
            ("brand/templates/storyboard.html", "brand/reel-frame.js")]
JS_GLOBALS = {"document", "window", "console", "Math", "JSON", "Object", "Array", "String",
              "Number", "Boolean", "Date", "RegExp", "Promise", "Map", "Set", "parseInt",
              "parseFloat", "isNaN", "encodeURIComponent", "decodeURIComponent", "fetch",
              "setTimeout", "requestAnimationFrame", "getComputedStyle", "if", "for",
              "while", "switch", "catch", "function", "return", "typeof", "new"}

# CSS 함수 — 인라인 스타일을 템플릿 문자열로 조립할 때 `<script>` 안에 나타난다.
# JS 정의가 있을 리 없으므로 «호출»에서 뺀다 (위 C4 주석 참조).
CSS_FUNCS = {"rgba", "rgb", "hsl", "hsla", "var", "calc", "clamp",
             "translatex", "translatey", "translate", "scale", "rotate",
             "url", "blur", "inset", "repeat", "attr"}


def check_names(root, fails, notes):
    for rel in PY_TARGETS:
        p = os.path.join(root, rel)
        if not os.path.exists(p):
            continue
        try:
            tree = ast.parse(open(p, encoding="utf-8").read(), rel)
        except SyntaxError as e:
            fails.append(f"C4 {rel}:{e.lineno} 문법 오류 — {e.msg}")
            continue
        # 🔴 모듈 던더는 파이썬이 넣어 준다 — AST 에는 «정의»로 안 보인다
        defined = set(dir(_bi)) | {"__file__", "__name__", "__doc__", "__package__",
                                   "__spec__", "__loader__", "__builtins__", "__debug__"}
        for n in ast.walk(tree):
            if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                defined.add(n.name)
            elif isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store):
                defined.add(n.id)
            elif isinstance(n, ast.arg):
                defined.add(n.arg)
            elif isinstance(n, (ast.Import, ast.ImportFrom)):
                for a in n.names:
                    defined.add((a.asname or a.name).split(".")[0])
            elif isinstance(n, ast.ExceptHandler) and n.name:
                defined.add(n.name)
            elif isinstance(n, (ast.comprehension,)):
                pass
        bad = {}
        for n in ast.walk(tree):
            if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Load) and n.id not in defined:
                bad.setdefault(n.id, n.lineno)
        for name, ln in sorted(bad.items()):
            fails.append(f"C4 🔴 {rel}:{ln} — `{name}` 을 **쓰는데 정의가 없다.** "
                         f"문법 검사는 통과한다 — 그 줄이 실행될 때 NameError 로 죽는다. "
                         f"병합이 «쓰는 쪽»만 남기고 정의를 지웠는지 확인하라 (2026-08-25 에 두 번)")
        if not bad:
            notes.append(f"  ✓ {rel}  모듈 레벨 이름 전부 정의됨")

    for tpl, js in JS_PAIRS:
        pt = os.path.join(root, tpl)
        if not os.path.exists(pt):
            continue
        raw = open(pt, encoding="utf-8", errors="ignore").read()
        # 🔴 **`<script>` 안만 본다.** 옛 판이 `<style>` 까지 훑어 CSS 함수(`var()`·`rgba()`
        #    ·`repeat()`)를 「정의 없는 호출」로 잡았다 — 가드가 헛짖으면 사람이 가드를 끈다.
        src = "\n".join(re.findall(r"<script[^>]*>(.*?)</script>", raw, re.S | re.I))
        if not src.strip():
            continue
        pj = os.path.join(root, js)
        lib = open(pj, encoding="utf-8", errors="ignore").read() if os.path.exists(pj) else ""
        both = src + "\n" + lib
        # 🔴 **주석은 코드가 아니다** (2026-08-26 병합에서 실측). 이 레포 주석은 한글
        #    산문이라 「판정 기준은 cur(채움 상태)가 아니라」 같은 줄이 `cur()` 호출로
        #    잡혔다. 양쪽 부모는 각각 통과하는데 **병합본만** 실패해서, 병합이 정의를
        #    지운 줄 알고 한참 팠다. 바로 위 주석이 「가드가 헛짖으면 사람이 가드를
        #    끈다」고 적어 둔 바로 그 자리다 — `/* */` 와 줄 주석을 먼저 걷어낸다.
        #    (URL 의 `//` 를 자르지 않도록 줄 주석은 «줄이 //로 시작할 때»만 본다.)
        scan = re.sub(r"/\*.*?\*/", " ", src, flags=re.S)
        scan = "\n".join("" if l.lstrip().startswith("//") else l
                         for l in scan.split("\n"))
        # 🔴 **템플릿 문자열 안의 CSS 도 코드가 아니다** (2026-08-27 실측).
        #    위 주석이 «`<style>` 안만 본다» 로 CSS 를 걸렀는데, 이 템플릿은 CSS 를
        #    **JS 템플릿 문자열**로도 만든다: ` style="--cover-scrim:rgba(23,19,31,${_cs})"`.
        #    그러면 `rgba(` 가 `<script>` 안에 있으므로 「정의 없는 호출」로 잡힌다 —
        #    실제로 커버 스크림 손잡이를 넣자 C4 가 헛짖었다. 바로 위 주석이 「가드가
        #    헛짖으면 사람이 가드를 끈다」고 적어 둔 그 자리라 여기서 막는다.
        #    `style="…"` 안만 지운다 — 통째로 지우면 템플릿 안의 **진짜 호출**
        #    (`${esc(x)}`·`${brTitle(t)}`)을 못 봐서 가드가 죽는다.
        scan = re.sub(r'style="[^"]*"', ' ', scan)
        # 호출되는 이름 — `foo(` 꼴. 정의는 `function foo` · `const foo =` · `foo:` 를 본다
        called = set(re.findall(r"\b([a-z_]\w{2,})\s*\(", scan))
        # 🔴 **CSS 함수는 `<style>` 밖에도 있다** (2026-08-27 실측). 위 주석이 `<style>` 만
        #    걷어냈는데, 이 템플릿은 인라인 스타일을 **템플릿 문자열**로 조립한다:
        #      style="--cover-scrim:rgba(23,19,31,${_scrim})"
        #    그건 `<script>` 안이라 스캐너가 `rgba()` 를 「정의 없는 JS 호출」로 잡았다.
        #    같은 자리에 적힌 교훈이 그대로 적용된다 — 가드가 헛짖으면 사람이 가드를 끈다.
        called -= CSS_FUNCS
        bad = []
        for name in sorted(called):
            if name in JS_GLOBALS:
                continue
            if re.search(rf"(function\s+{name}\b|\b(const|let|var)\s+{name}\s*=|\b{name}\s*[:=]\s*(function|\()|\.{name}\s*\()", both):
                continue
            bad.append(name)
        for name in bad:
            ln = next((i for i, l in enumerate(src.split("\n"), 1) if name + "(" in l), 0)
            fails.append(f"C4 🔴 {tpl}:{ln} — `{name}()` 을 **부르는데 정의가 없다.** "
                         f"`node --check` 는 이걸 통과시킨다(문법은 멀쩡하다) — 실행해야 난다. "
                         f"2026-08-25 에 `brTitle` 이 이 모양으로 사라져 **커버가 백지**로 나갔다")
        if not bad:
            notes.append(f"  ✓ {tpl}  부르는 함수 전부 정의됨 ({js} 포함)")



# ══ ⑤ 규칙 계약 — 검사기가 내는 문구 ↔ 시험이 단언하는 문구 ═══════════════
# 🔴 2026-08-27~29 사흘에 **세 번** 났다. 병 이름은 하나다 —
#    «규칙을 바꾸면서 그 규칙의 시험을 안 옮긴다.» 셋 다 **사람이 빨간 줄을 보고서야**
#    알았고, 하나는 낡은 픽스처가 진짜 원인을 가려서 오진하기까지 했다.
#
#    ① ADR-0119 — S61 을 「예고 요구」에서 「예고 금지」로 **반전**하면서 그 규칙을
#       단언하던 시험을 안 옮겼다. 덤으로 새 금지 루프를 옛 요구 가지 안에 그대로 둬서
#       (rpeek 이 하나도 없을 때만 도는 가지가 rpeek 을 찾았다) **나흘간 한 번도 안 돌았다.**
#
#    ② ADR-0129 — 같은 검사기의 S68 문구를 「따옴표」에서 「작은따옴표」로 좁히면서
#       시험을 안 만졌다.
#
#    ③ 커밋 0628760 — check-fonts.py 를 자막 종류별로 가르면서 그 시험을 안 만졌다.
#       F2 문구가 「자막 N장」에서 「연기 자막 N장」으로 바뀌었는데 단언은 그대로였다.
#
#    ④와 성질이 같다: 한쪽만 바뀌어도 **아무도 안 죽는다.** 시험은 «검사기에 없는 문구»를
#    기다리다 조용히 빨개지거나(①②③), 아예 아무도 안 재는 규칙이 생긴다
#    (2026-08-27 에 S65·S67·S68 이 그 상태였다 — 시험 0건).
#
# 두 방향을 본다:
#   ⑤-a 시험 → 검사기 : `t "…" "…" "<기대 패턴>"` 의 기대 패턴이 **규칙 번호로 시작하는데**
#                        짝인 검사기가 낼 수 있는 문구에 없다
#   ⑤-b 검사기 → 시험 : 검사기가 `err.append("<규칙번호> …")` 로 내는데
#                        **어느 .test.sh 도** 그 규칙 번호를 안 건드린다
#
# 🔴 **경고(🔺)만 낸다 — 반려하지 않는다.** 신설 시점에 재고가 이미 어긋나 있고, 규칙마다
#    「시험이 낡았나 / 검사기가 낡았나」 판정이 갈려서 사람이 봐야 한다. 재고를 치운 뒤
#    `fails` 로 올리는 게 다음 걸음이다. 대신 «절이 헛돌면» 그건 반려한다(아래 C5 fails).
#
# 🔴 정확한 정규식 대조는 못 한다 — f-string 자리에 무엇이 들어올지 모른다. 그래서
#    **오탐이 적은 쪽**으로 짰다. 못 잡는 건 있어도 헛짖지는 않게:
#      ⓐ 기대 패턴이 **규칙 번호로 시작하고 그 뒤에 한글이 있을 때만** 본다.
#         「계약 통과」·「^0$」·「^P3$」(값 단언)는 규칙 문구가 아니다.
#      ⓑ **첫 와일드카드(`.*`·`[`·`(`…)에서 자른다** — 그 뒤는 픽스처 값이 섞인다
#         (`"S30 컷.*할머니.*배우가 아니다"` 의 «할머니»는 검사기에 없는 게 정상이다).
#         맨 `.` 은 자르지 않고 **점 글자**로 본다 — 이 레포에선 `meta.title` 꼴이다.
#      ⓒ **문구 중간의** f-string 자리는 «공백 없는 한 덩이»만 먹는다. 통째로 먹게 두면
#         「F2 §」의 § 가 뒷문장을 전부 삼켜 ③이 통과한다.
#      ⓓ **문구 끝의** f-string 자리(`f"R11-8 {v}"`)는 무엇이든 먹는다 — 뒤에 올 글자를
#         알 방법이 없다. 실제로 check-render.py 가 이 꼴로 낸다.
#      ⓔ **부정 헬퍼(안 나와야 한다)는 안 본다** — 폐지된 규칙이 안 되살아나는지 재는 게
#         정상이라 전부 오탐이 된다. 🔴 **이름이 둘이다 — `tn` 과 `nt`.** 첫 판은 `n?t` 라
#         `tn` 을 못 알아봤고, 이 레포의 부정 헬퍼는 **`tn` 이 다수**다(2026-10-05 실측:
#         `tn` 77곳 · `nt` 6곳). 그래서 `tn` 줄에서 ⓔ도 「첫 덩이 = 시험 이름」 pop 도
#         같이 샜다 (ADR-0616 이 `check-storyboard.test.sh` 에서 그 자리를 밟았다).
#    독스트링은 **안 본다** — 폐지된 규칙을 설명만 남겨 둔 검사기가 전부 초록이 된다.
RULE_RX = r"[A-Z]{1,3}[0-9]{1,3}(?:-[a-z][a-z0-9]*)?"
_HOLE, _TAIL, _SEP = "\x00", "\x01", "\x02"   # 문구 중간 자리 · 문구 끝 자리 · 문구 경계
_RULE_HEAD = re.compile(r"^[\s🔴🔺✓✗▶·]*(" + RULE_RX + r")[ :]")
_HANGUL = re.compile(r"[가-힣]")
_CUT_META = set("*+?|()[]{}")                 # 여기서 자른다 (맨 `.` 은 뺀다 — ⓑ)


def _py_messages(path):
    """비-독스트링 문자열 리터럴 → [(조각 리스트, 줄번호)].

    f-string 은 «고정 부분»만 조각으로 남긴다 — 조각 사이가 곧 자리(hole)다.
    """
    try:
        tree = ast.parse(open(path, encoding="utf-8").read(), path)
    except (OSError, SyntaxError, ValueError):
        return []
    docs = set()
    for n in ast.walk(tree):
        if isinstance(n, (ast.Module, ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            b = n.body[0] if n.body else None
            if isinstance(b, ast.Expr) and isinstance(b.value, ast.Constant) \
                    and isinstance(b.value.value, str):
                docs.add(id(b.value))
    out = []
    for n in ast.walk(tree):
        if isinstance(n, ast.Constant) and isinstance(n.value, str) and id(n) not in docs:
            out.append(([n.value], n.lineno))
        elif isinstance(n, ast.JoinedStr):
            frags, cur = [], ""
            for v in n.values:
                if isinstance(v, ast.Constant) and isinstance(v.value, str):
                    cur += v.value
                else:
                    frags.append(cur); cur = ""
            frags.append(cur)
            out.append((frags, n.lineno))
    return out


def emitted_rules(path):
    """검사기가 «규칙 번호로 시작하는 문구»로 내는 규칙 → 첫 줄 번호."""
    rules = {}
    for frags, ln in _py_messages(path):
        m = _RULE_HEAD.match(frags[0])
        if m:
            rules.setdefault(m.group(1), ln)
    return rules


def _haystack(path):
    """검사기가 낼 수 있는 문구 전부를 한 줄로 — 자리와 경계를 sentinel 로 남긴다."""
    out = []
    for frags, _ in _py_messages(path):
        if len(frags) > 1 and frags[-1] == "":      # 문구가 자리로 끝난다 (ⓓ)
            out.append(_HOLE.join(frags[:-1]) + _TAIL)
        else:
            out.append(_HOLE.join(frags))
    return _SEP.join(out)


def rule_greps(path):
    r"""시험이 **grep 으로 재는** 문구를 전부 뽑는다 → [(줄번호, 문구)].

    🔴 `t` 의 셋째 인자만 보면 부족하다 (2026-08-29 실측). 이 레포의 시험은 규칙 문구를
       세 자리에 넣는다:
         ① `t "이름" "$(…)" "S61 예고 컷이 없다"`            — 셋째 인자
         ② `t "이름" "$(cnt 'S68 meta.title 에 따옴표' …)" "^1$"`
            — **헬퍼의 grep 패턴**. 셋째 인자는 `^1$` 라 규칙이 안 보인다.
            ADR-0129 의 S68 이 정확히 이 자리에서 낡았다.
         ③ 줄바꿈이 `\` 가 아니라 **열린 따옴표**로 이어지는 `t` — 마지막 물리 줄에
            패턴만 남는다. ADR-0119 의 「S61 예고 컷이 본문」이 그 꼴이었다.
       그래서 «따옴표로 묶인 덩이»를 전부 훑고 **규칙 번호로 시작하는 것만** 남긴다.

    안 보는 것: 주석 줄 · `echo`/`printf` 줄(구역 제목이 규칙 번호로 시작한다) ·
    `t`/`tn`/`nt` 의 **첫 큰따옴표 덩이**(그건 시험 «이름»이지 패턴이 아니다) ·
    `tn`·`nt` 줄 전체(«안 나와야 한다»는 폐지 확인이라 전부 오탐이 된다).

    🔴 **부정 헬퍼 이름은 둘이다 — `tn` 과 `nt`.** 둘을 다 알아야 한다(2026-10-05).
    """
    try:
        raw = open(path, encoding="utf-8").read().split("\n")
    except OSError:
        return []
    # 🔴 **히어독 본문은 셸이 아니다.** 이 레포의 시험은 픽스처를 파이썬 히어독으로 굽는데,
    #    거기엔 `"pillar": "P2 정서·공감"` 처럼 규칙 번호 꼴로 시작하는 **값**이 들어 있다.
    #    안 걷어내면 그게 전부 「검사기가 못 내는 문구」로 잡힌다 (2026-08-29 실측 3건).
    body, delim = [False] * len(raw), None
    for k, l in enumerate(raw):
        if delim is not None:
            body[k] = True
            if l.strip() == delim:
                body[k] = True; delim = None
            continue
        m = re.search(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1", l)
        if m:
            delim = m.group(2)
    joined, i = [], 0
    while i < len(raw):
        if body[i]:
            i += 1; continue
        ln, cur = i + 1, raw[i]
        while cur.rstrip().endswith("\\") and i + 1 < len(raw) and not body[i + 1]:
            i += 1
            cur = cur.rstrip()[:-1] + " " + raw[i]
        joined.append((ln, cur))
        i += 1

    out = []
    for ln, s in joined:
        st = s.lstrip()
        if st.startswith("#") or re.match(r"(echo|printf)\b", st):
            continue
        # 🔴 부정 헬퍼 이름이 **둘**이다 — `tn` 77곳 · `nt` 6곳 (2026-10-05 실측).
        #    `n?t` 는 `tn` 을 못 알아봐서 둘이 샜다: 건너뛰기가 안 걸리고(ⓔ),
        #    아래 «첫 큰따옴표 덩이 = 시험 이름» pop 도 안 돌아 **제목**이 패턴으로 읽혔다.
        #    교체 순서가 중요하다 — `t` 를 먼저 두면 `tn` 이 `t` 로 먹힌다.
        head = re.match(r"(nt|tn|t)\s+\"", st)
        if head and head.group(1) in ("nt", "tn"):
            continue
        # 🔴 큰따옴표는 **차례로 짝을 짓는다**(정규식으로 «$ 없는 덩이»만 찾으면 `"$o"` 를
        #    건너뛰면서 짝이 어긋나 그 뒤 덩이를 통째로 놓친다 — 2026-08-29 실측).
        #    작은따옴표는 따로 훑는다: `"$(cnt 'S68 …' …)"` 처럼 `$( )` 안에서 따옴표가
        #    새로 열리는 꼴이 흔한데, 차례 짝짓기는 그 안쪽을 못 본다.
        spans, i2 = [], 0
        while i2 < len(s):
            if s[i2] == "\\":
                i2 += 2; continue
            if s[i2] == '"':
                j2, buf = i2 + 1, ""
                while j2 < len(s):
                    if s[j2] == "\\":
                        buf += s[j2 + 1:j2 + 2]; j2 += 2; continue
                    if s[j2] == '"':
                        break
                    buf += s[j2]; j2 += 1
                spans.append((i2, True, buf)); i2 = j2 + 1
                continue
            i2 += 1
        spans += [(m.start(1), False, m.group(1)) for m in re.finditer(r"'([^'\n]*)'", s)]
        spans.sort()
        if head:                       # 첫 큰따옴표 덩이 = 시험 이름
            for k, (_, dq, _t) in enumerate(spans):
                if dq:
                    spans.pop(k); break
        out += [(ln, txt) for _, _, txt in spans]
    return out

def rule_phrase(pattern):
    """기대 패턴 → (규칙 번호, 첫 와일드카드 앞까지의 고정 문구). 규칙 단언이 아니면 (None, None)."""
    p = pattern[1:] if pattern.startswith("^") else pattern
    m = re.match(r"(" + RULE_RX + r")(?![0-9A-Za-z])", p)
    if not m:
        return None, None
    buf, i = "", 0
    while i < len(p):
        c = p[i]
        if c == "\\" and i + 1 < len(p):
            nx = p[i + 1]
            if nx in "sdwSDWbB<>":            # \s \d \w … 는 와일드카드다
                break
            buf += nx; i += 2; continue
        if c == "." and p[i + 1:i + 2] in ("*", "+", "?"):
            break
        if c == "$" and i == len(p) - 1:      # 끝 앵커
            break
        if c in _CUT_META:
            break
        buf += c; i += 1
    tail = buf[len(m.group(1)):]
    if not _HANGUL.search(tail):              # ⓐ — 값 단언(`^P3$`·`P2`)은 규칙 문구가 아니다
        return None, None
    return m.group(1), buf


def _lit_ends(s, si, H, hi, memo):
    """고정 문구 `s[si:]` 를 `H[hi:]` 에 맞춰 본다 → 가능한 끝 위치들.

    · `_HOLE`(문구 중간 자리)은 **공백 없는 0글자 이상**을 먹는다 (값 하나가 들어간다)
    · `_TAIL`(문구 끝 자리)은 **무엇이든** 먹는다 — 뒤에 올 글자를 알 방법이 없다
    · `_SEP` 은 못 넘는다 — 서로 다른 append 를 이어 붙인 문구는 화면에 안 나온다
    """
    key = (si, hi)
    if key in memo:
        return memo[key]
    memo[key] = res = set()
    while True:
        if si == len(s):
            res.add(hi); break
        if hi == len(H) or H[hi] == _SEP:
            break
        hc = H[hi]
        if hc == _TAIL:
            res.add(hi); break                 # 나머지를 통째로 먹는다
        if hc == _HOLE:
            res |= _lit_ends(s, si, H, hi + 1, memo)        # 0글자를 먹고 끝난다
            k = si
            while k < len(s) and not s[k].isspace():
                k += 1
                res |= _lit_ends(s, k, H, hi + 1, memo)     # 한 덩이를 먹고 이어 맞춘다
            break
        if s[si] != hc:
            break
        si += 1; hi += 1
    memo[key] = res
    return res


def _fits(phrase, rule, H):
    """`phrase` 가 `H` 에 앉는가 — **규칙 번호가 고정 부분으로 박힌 자리**에서만 시작한다."""
    for m in re.finditer(re.escape(rule) + r"(?![0-9A-Za-z])", H):
        i = m.start()
        if i and (H[i - 1].isalnum() or H[i - 1] == "-"):
            continue
        if _lit_ends(phrase, 0, H, i, {}):
            return True
    return False


def stale_assertions(test_path, checker_path):
    """시험이 단언하는데 검사기가 낼 수 없는 문구 → [(줄번호, 패턴, 규칙)]."""
    H = _haystack(checker_path)
    out = []
    for ln, pat in rule_greps(test_path):
        rule, phrase = rule_phrase(pat)
        if rule and not _fits(phrase, rule, H):
            out.append((ln, pat, rule))
    return out


def asserted_rules(test_path):
    """이 시험이 건드리는 규칙 번호 — 주석 줄은 뺀다."""
    try:
        raw = open(test_path, encoding="utf-8").read().split("\n")
    except OSError:
        return set()
    body = "\n".join("" if l.lstrip().startswith("#") else l for l in raw)
    return {m.group(0) for m in re.finditer(
        r"(?<![0-9A-Za-z])" + RULE_RX + r"(?![0-9A-Za-z])", body)}


def untested_rules(checker_path, test_paths):
    """검사기가 내는데 **어느 시험도** 안 건드리는 규칙 → {규칙: 줄번호}."""
    seen = set()
    for tp in test_paths:
        seen |= asserted_rules(tp)
    return {r: ln for r, ln in emitted_rules(checker_path).items() if r not in seen}


def unpaired_rule_checkers(py_paths):
    """규칙을 내는데 **짝 시험 파일이 아예 없는** 검사기 → {경로: {규칙: 줄번호}}.

    🔴 ⑤-b 의 「어느 .test.sh 도 안 잰다」만으로는 이게 안 보인다 — 규칙 번호가
       검사기끼리 겹치기 때문이다. `G1` 은 score-rules.test.sh 에도 `B1` 은
       make-caption.test.sh 에도 있는데, 그건 check-cardnews-reel 을 재는 게 아니다.
       그 겹침에 가려 「6개 중 3개만 무검증」으로 보고됐다 (2026-08-29 실측).
       짝이 없다는 건 겹침과 무관하게 **통째로 무검증**이라는 뜻이다.
    """
    out = {}
    for p in py_paths:
        if os.path.exists(p[:-len(".py")] + ".test.sh"):
            continue
        rules = emitted_rules(p)
        if len(rules) >= 2:
            out[p] = rules
    return out


def check_rule_contracts(root, fails, notes):
    # 🔴 `scripts/_archive/` 는 뺀다 (2026-09-01 · P1 게이트 감사 §3-②). 보관 = «레포 검사
    #    대상에서 뺀다»가 결정의 절반이다 — 안 빼면 check-poster.py 처럼 규칙을 든 채
    #    보관된 검사기가 영원히 「짝 시험 없음」 🔺 를 찍고, 그 소음이 진짜 경고를 가린다.
    #    보관본을 되살리면 이 필터 밖으로 나오므로 그때 다시 잡힌다.
    tests = sorted(p for p in repo_files(under="scripts")
                   if p.endswith(".test.sh") and "/_archive/" not in p)
    tpaths = [os.path.join(root, p) for p in tests]

    measured = 0
    for t in tests:                                          # ⑤-a 시험 → 검사기
        c = t[:-len(".test.sh")] + ".py"
        cp = os.path.join(root, c)
        if not os.path.exists(cp):
            continue
        tp = os.path.join(root, t)
        n_rule = sum(1 for _, p in rule_greps(tp) if rule_phrase(p)[0])
        if not n_rule:
            continue
        measured += n_rule
        stale = stale_assertions(tp, cp)
        for ln, pat, rule in stale:
            notes.append(f"  🔺 C5 {t}:{ln} — {rule} 단언 {pat!r} 을 "
                         f"`{os.path.basename(c)}` 가 **낼 수 없다.** 규칙을 바꾸고 시험을 "
                         f"안 옮겼거나(2026-08-27~29 에 세 번), 검사기 쪽이 죽었다")
        if not stale:
            notes.append(f"  ✓ {os.path.basename(c)} ↔ {os.path.basename(t)}  "
                         f"규칙 단언 {n_rule}건 전부 검사기에 있다")

    # 🔴 이 절이 **헛돌면** 위 셋과 같은 병이다 — 그건 경고가 아니라 반려다.
    if measured < 50:
        fails.append(f"C5 규칙 단언을 {measured}건밖에 못 읽었다 — 시험 문법이 바뀌었는지 "
                     f"`test_expectations()` 를 확인하라. 이 절이 헛돌고 있다")

    pys = [os.path.join(root, p) for p in
           sorted(p for p in repo_files(under="scripts")
                  if p.endswith(".py") and "/_archive/" not in p)]
    orphan = unpaired_rule_checkers(pys)
    for cp, rules in sorted(orphan.items()):
        rel = os.path.relpath(cp, root)
        notes.append(f"  🔺 C5 {rel} — 규칙 {len(rules)}개인데 **짝 시험이 아예 없다** "
                     f"({os.path.basename(cp)[:-3]}.test.sh): {', '.join(sorted(rules))}. "
                     f"다른 .test.sh 에 같은 번호가 있어도 그건 이 검사기를 재는 게 아니다")
    for cp in pys:                                           # ⑤-b 검사기 → 시험
        c = os.path.relpath(cp, root)
        if cp in orphan:
            continue                  # 위에서 통째로 보고했다
        emitted = emitted_rules(cp)
        if len(emitted) < 2:          # 규칙 체계가 아닌 파일 — 우연히 걸린 문자열이다
            continue
        gap = untested_rules(cp, tpaths)
        if gap:
            notes.append(f"  🔺 C5 {c} — 규칙 {len(gap)}/{len(emitted)}개를 **어느 .test.sh 도 "
                         f"안 잰다**: " + ", ".join(f"{r}(:{ln})" for r, ln in sorted(gap.items())))


# ── C8. 한 번호가 **두 규칙**이 되는 자리 ────────────────────────────────
# 🔴 2026-09-02 실측. 하루에 두 브랜치가 각각 `S73`·`S74` 를 새로 심었고 **둘 다 main 에
#    들어왔다.** 그래서 `check-storyboard.py` 에 같은 번호가 두 번 정의됐다:
#      S73 = 줄 단위 화자(ADR-0169)  ↔  S73 = 연구 선생님 해설 톤(ADR-0180)
#      S74 = 판은 호명 컷에만(ADR-0171) ↔ S74 = 연구 구간 쉬운 말(ADR-0173)
#    **아무 검사도 이걸 못 봤다.** ⑤ 는 «규칙 문구 ↔ 시험 단언»만 보고, 시험 쪽도 같은
#    번호를 grep 하니 **양쪽이 서로를 만족시켰다** — 다른 규칙의 시험이 내 규칙의 증거로
#    쓰였다. 반려 메시지를 받은 사람은 어느 규칙에 걸렸는지 알 수 없고, 규칙을 지우면
#    남의 시험이 깨진다.
# 🔴 세는 건 **머리글**이다(`# ── SNN.`). 한 규칙이 메시지를 여럿 내는 건 정상이라
#    메시지로 세면 못 가른다. 머리글은 규칙 하나에 하나다.
_RULE_DEF = re.compile(r"^\s*#\s*──\s*(" + RULE_RX + r")\.\s+(.*)$")
_TITLE_DROP = re.compile(r"ADR-[0-9]{4}|[0-9]{4}-[0-9]{2}-[0-9]{2}|[0-9]+")


def _title_words(t):
    """머리글 제목을 «글자 두 짝» 집합으로 — 표기·조사에 흔들리지 않게.

    🔴 낱말로 자르면 조사가 붙어 안 맞는다(「숫자를」 ≠ 「숫자」). 이 레포 제목은
       한국어라 그 병이 «가끔»이 아니라 항상이다. 그래서 글자 bigram 으로 잰다.
    """
    t = re.split(r"──|\(", t)[0]             # 제목 뒤의 유래·근거·괄호주는 뺀다
    t = _TITLE_DROP.sub(" ", t)
    t = re.sub(r"[^0-9A-Za-z가-힣]+", "", t)
    return {t[i:i + 2] for i in range(len(t) - 1)}


def rule_definitions(path):
    """검사기 안의 «규칙 머리글» → {규칙: [(줄번호, 제목)]}

    🔴 한 규칙을 **두 자리에서 강제하는 것은 정상**이다 (예: S71 은 위에서 표를 세우고
       아래 루프에서 재는데, 두 자리 다 머리글을 단다). 그래서 «몇 번 적혔나»로는 못
       가른다 — **제목이 같은 규칙을 말하는가**로 가른다.
    """
    out = {}
    try:
        lines = open(path, encoding="utf-8", errors="ignore").read().split("\n")
    except OSError:
        return out
    for i, ln in enumerate(lines, 1):
        m = _RULE_DEF.match(ln)
        if not m:
            continue
        out.setdefault(m.group(1), []).append((i, m.group(2).strip()))
    return out


def _same_rule(a, b):
    """두 머리글이 «같은 규칙»을 말하는가 — 낱말 겹침으로 잰다."""
    wa, wb = _title_words(a), _title_words(b)
    if not wa or not wb:
        return True            # 잴 게 없으면 안 막는다 (거짓 반려가 더 비싸다)
    # 🔴 겹침 계수(∩ / 짧은 쪽)다. 자카드가 아니다 — 두 번째 자리의 머리글은 대개 «짧게
    #    다시 말한 것»이라, 길이가 다르다는 이유로 갈라지면 안 된다.
    return len(wa & wb) / min(len(wa), len(wb)) >= 0.4


def check_rule_numbers(root, fails, notes):
    pys = [os.path.join(root, p) for p in
           sorted(p for p in repo_files(under="scripts")
                  if p.endswith(".py") and "/_archive/" not in p)]
    seen = 0
    for cp in pys:
        defs = rule_definitions(cp)
        seen += len(defs)
        for rule, places in sorted(defs.items()):
            if len(places) < 2:
                continue
            # 같은 규칙을 두 자리에서 강제하는 건 정상이다 — 제목이 갈릴 때만 잡는다
            if all(_same_rule(places[0][1], t) for _, t in places[1:]):
                continue
            rel = os.path.relpath(cp, root)
            where = " · ".join(f"{ln}줄 「{t[:26]}」" for ln, t in places)
            fails.append(
                f"C8 🔴 {rel} 에 **{rule} 이 {len(places)}번 정의**됐다 — {where}. "
                f"두 브랜치가 같은 번호를 따로 심고 둘 다 머지되면 이렇게 된다. "
                f"반려 메시지가 어느 규칙인지 못 가르고, ⑤ 의 «규칙↔시험» 짝도 "
                f"남의 시험으로 만족돼 헛돈다. 나중에 심은 쪽을 옮겨라 — "
                f"번호는 `./scripts/rule-claim.sh {re.sub(r'[0-9].*', '', rule) or 'S'}` "
                f"로 **받는다**(세지 않는다 · ADR-0193)")

    # 🔴 이 절이 헛돌면 그것 자체가 병이다 — 머리글 문법이 바뀌면 조용히 0건이 된다.
    if seen < 40:
        fails.append(f"C8 규칙 머리글을 {seen}개밖에 못 읽었다 — `# ── SNN.` 표기가 "
                     f"바뀌었는지 `_RULE_DEF` 를 확인하라. 이 절이 헛돌고 있다")
    else:
        notes.append(f"  ✓ 규칙 머리글 {seen}개 — 한 번호가 두 규칙이 된 자리 없다")


def check_rule_numbers_cross(root, fails, notes):
    """C8-b — 같은 번호가 **파일을 건너** 두 뜻이 되는 자리.

    🔴 왜 C8 본절과 **다른 함수**인가 (2026-10-05 · 이 절의 «시험»이 사고를 냈다):
       이 절은 `root` 밑을 glob 으로만 세므로 **임시 폴더로도 잰다.** 그런데 본절과 한
       함수에 있던 동안은 시험이 그 길을 못 봤다 — 본절이 `repo_files()`(cwd 의 git 을
       본다)를 쓰기 때문이다. 그래서 시험은 픽스처 둘을 **레포 안 `scripts/` 에** 잠깐
       두고 harness 를 통째로 돌렸고, 그 몇 초 사이에 **같은 체크아웃을 쓰는** 다른
       세션이 `check-harness.py` 를 돌리면 그 픽스처를 **진짜 검사기로 읽어 유령 반려**를
       받았다. 워크트리는 작업 파일을 가르지만 본 체크아웃은 워크트리를 안 판 세션이 다
       같이 쓰고, `premerge-check.sh` 도 거기서 이 검사기를 돌린다. 실측 2026-10-05
       (`fix/c5-knows-both-negative-helpers` 세션): 「C8 한 번호가 두 규칙」 + 미배선
       2건이 뜨는데 전부 유령이고, **반려가 가리키는 파일은 몇 초 뒤 사라져 있다** —
       디버깅이 제일 비싼 꼴이다. CLAUDE.md §「세션이 여럿이다」 4 가 적은 그 자리인데
       하필 그 규칙을 재는 시험 자신에게 안 걸려 있었다.
       👉 절을 떼니 시험이 레포를 **안 건드린다** — 충돌이 줄어든 게 아니라 없어졌다.
          («고정 이름»을 `$$` 로 가르는 것으로는 안 풀린다: 이름이 갈려도 그 파일은
          여전히 `scripts/` 안이라 남의 harness 가 읽는다.)
    🔺 C8 **본절은 같이 안 떼었다.** 본절은 `repo_files()` 로 세고 그건 cwd 의 git 을
       보므로 임시 root 로는 못 잰다 — 떼어도 시험이 레포 밖으로 못 나간다. 본절의
       시험은 `rule_definitions()` 를 직접 불러 임시 파일로 잰다(그 길이 이미 있다).
    """
    # ── C8-b. 같은 번호가 **파일을 건너** 두 뜻이 되는 자리 ── (2026-10-01 · ADR-0580)
    #
    # 🔴 C8 본절은 «한 파일 안»만 본다. 그래서 **파일을 건넌 충돌은 구조적으로 못 봤다.**
    #    2026-10-01 전수 실측으로 **13개**가 나왔다:
    #      · `P1`  = 「장면에 사람이 몇인가」(check-prompts) ↔ 「이름칸이 비었다」(check-profile)
    #      · `R1`  = 「치수」(check-render) ↔ 「연구 인용이 없다」(check-comment)
    #      · `S1~S5` = 대본(check-storyboard) ↔ 자막·장면 대조(check-scene-subtitle)
    #    병은 C8 본절과 **같다** — 시험이 규칙을 번호로 grep 하니 **남의 시험이 내 규칙의
    #    증거**가 된다. `S61` 이 그 병으로 **열흘 넘게** 안 보였다.
    # 🔴 메시지 앞머리로 센다(머리글이 아니라). 검사기 대부분이 머리글을 안 달기 때문이다 —
    #    `check-storyboard.py` 는 규칙 92개에 머리글이 **둘뿐**이다. 머리글로만 보면 이
    #    절도 조용히 0건이 된다(위 `seen < 40` 가드가 지키는 그 병).
    import glob as _glob          # 🔴 이 파일은 glob 을 함수 안에서 들여온다(1460줄과 같은 꼴)
    _MSG_RID = re.compile(r'append\(\s*f?"([A-Z]{1,2}\d{1,3}(?:-\d+)?)\s')
    _owner = {}
    for cp in sorted(_glob.glob(os.path.join(root, "scripts", "check-*.py"))):
        try:
            _src = open(cp, encoding="utf-8").read()
        except Exception:
            continue
        for _rid in set(_MSG_RID.findall(_src)):
            _owner.setdefault(_rid, set()).add(os.path.basename(cp))
    _cross = {k: sorted(v) for k, v in _owner.items() if len(v) > 1}
    if _cross:
        for _rid, _files in sorted(_cross.items()):
            fails.append(
                f"C8 🔴 **{_rid} 이 두 검사기에서 다른 뜻**이다 — {' ↔ '.join(_files)}. "
                f"시험이 규칙을 **번호로** 찾으므로 남의 시험이 내 규칙의 증거가 된다"
                f"(S61 이 그 병으로 열흘 넘게 안 보였다). 나중에 심은 쪽을 옮겨라 — "
                f"번호는 `./scripts/rule-claim.sh <접두어>` 로 **받는다**(ADR-0193)")
    else:
        notes.append(f"  ✓ 번호가 파일을 건너 겹치는 자리 없다 — 검사기 "
                     f"{len({f for v in _owner.values() for f in v})}개 전수")


# ── C19. 예약 원장이 «실물»보다 뒤처졌나 ── (2026-09-30 신설 · ADR-0562)
# 🔴 C8 은 **한 파일 안에서** 같은 번호가 두 규칙이 된 자리를 본다. 그런데 2026-09-30 의
#    사고는 그 밖에서 났다 — `./scripts/rule-claim.sh C` 가 **C13·C14 를 내줬고**, 둘 다
#    `docs/SCORECARD.md` 가 이미 쓰는 번호였다. C8 은 아무 말도 안 했다: 두 번호가 **다른
#    파일**에 있었고 한쪽은 `.py` 도 아니었다.
# 🔴 뿌리는 «원장이 둘인데 서로를 모른다»다. 예약 ref(`refs/rule-claims/*`)는 C14 까지였고
#    실물은 C18 까지였다. 발급기는 뒤처진 쪽을 보고 셌다 — «받는다»가 «센다»로 되돌아간 것이다.
# 🔴 그래서 여기서 재는 것은 겹침이 아니라 **뒤처짐**이다. 접두어마다
#    「예약 최댓값 ≥ 실물 최댓값」이면 다음 발급은 반드시 빈 번호다.
#    실물 = `scripts/**/*.py` 의 규칙 머리글 + `docs/**/*.md` 의 **원장 정의 행**
#           (표의 **첫 칸**이 번호인 줄. 본문 인용은 안 센다 — 세면 아무 토큰이 번호를 태운다).
# 🔴 원격을 못 읽으면 **막지 않고 말한다.** 번호를 못 받아 사람이 손으로 세는 게 더 나쁘다
#    (`_rule_number.sh` 가 403 에서 배운 것과 같은 판단).
_RULE_NS = ("S", "P", "R11", "R", "C", "A", "B", "Q", "K", "E")
_DOC_RULE_ROW = re.compile(r"^\|\s*\*{0,2}`?([A-Z]{1,3}-?[0-9]{1,3})`?\*{0,2}\s*\|")


def _ns_num(token, ns):
    """«R11-21» 이 R11 의 21 인가 R 의 11 인가 — 접두어를 주고 물어야 안 헷갈린다."""
    m = re.match("^" + ns + r"-?([0-9]{1,3})$", token)
    return int(m.group(1)) if m else None


def _rule_real_max(root):
    """실물 최댓값 {접두어: 번호} — 코드 머리글 + 문서 원장 정의 행."""
    mx = {ns: 0 for ns in _RULE_NS}

    def take(token):
        for ns in _RULE_NS:                     # R11 이 R 보다 앞에 있어야 한다
            n = _ns_num(token, ns)
            if n is not None:
                mx[ns] = max(mx[ns], n)
                return

    for rel in repo_files():
        if rel.endswith(".py"):
            rx = _RULE_DEF
        elif rel.endswith(".md"):
            rx = _DOC_RULE_ROW
        else:
            continue
        try:
            lines = open(os.path.join(root, rel), encoding="utf-8",
                         errors="ignore").read().split("\n")
        except OSError:
            continue
        for ln in lines:
            m = rx.match(ln)
            if m:
                take(m.group(1))
    return mx


def _rule_claimed_max():
    """원격 예약 최댓값 {접두어: 번호}. 원격을 못 읽으면 None."""
    try:
        out = subprocess.run(["git", "ls-remote", "origin", "refs/rule-claims/*"],
                             capture_output=True, text=True, timeout=25)
    except Exception:
        return None
    if out.returncode != 0:
        return None
    mx = {ns: 0 for ns in _RULE_NS}
    for line in out.stdout.split("\n"):
        m = re.search(r"refs/rule-claims/([A-Z0-9]{1,3})/0*([0-9]{1,3})\b", line)
        if m and m.group(1) in mx:
            mx[m.group(1)] = max(mx[m.group(1)], int(m.group(2)))
    return mx


def check_rule_ledger(root, fails, notes):
    real = _rule_real_max(root)
    if sum(1 for v in real.values() if v) < 6:
        fails.append(f"C19 실물 규칙 번호를 접두어 {sum(1 for v in real.values() if v)}개에서밖에 "
                     f"못 읽었다 — 머리글(`# ── SNN.`)이나 원장 표 표기가 바뀌었는지 "
                     f"`_DOC_RULE_ROW` 를 확인하라. 이 절이 헛돌고 있다")
        return
    claimed = _rule_claimed_max()
    if claimed is None:
        notes.append("  🔺 C19 origin 의 예약 원장을 못 읽었다(오프라인) — 뒤처짐을 못 쟀다")
        return
    behind = [(ns, claimed[ns], real[ns]) for ns in _RULE_NS if claimed[ns] < real[ns]]
    for ns, c, r in behind:
        fails.append(
            f"C19 🔴 «{ns}» 예약 원장이 실물보다 뒤처졌다 — 예약 {ns}{c} / 실물 {ns}{r}. "
            f"이 상태에서 `./scripts/rule-claim.sh {ns}` 는 **{ns}{c + 1} 부터** 내주는데 "
            f"그 번호는 이미 남의 것이다(2026-09-30 에 C13·C14 가 그렇게 두 번째 주인을 "
            f"얻었다 · ADR-0562). 메우려면 `./scripts/rule-claim.sh --backfill`")
    if not behind:
        notes.append(f"  ✓ 예약 원장이 실물을 다 안다 — 접두어 {len(_RULE_NS)}개 "
                     f"(가장 앞선 곳: S{real['S']} · K{real['K']} · C{real['C']})")


# ══ ⑤-c 쉘 인용 계약 ═════════════════════════════════════════════════════
# ── C20. 쉘의 «확장되는» 자리에 든 안 막힌 백틱 ── (2026-10-01 신설 · ADR-0603)
#
# 🔴 2026-10-01 재합성 로그에 이게 세 번 찍혔다:
#       ./scripts/compose-reel-v2.sh: line 1016: pop: command not found
#    `OVFC=$(... python3 -c "` 블록 안, **파이썬 주석**에 `pop` 이라고 적혀 있었다.
#    그 큰따옴표는 **쉘의 것**이라 bash 가 백틱을 명령 치환으로 읽고 `pop` 을 실행했다.
#    그땐 주석이라 산출물이 안 상했다. 하지만 같은 병이 **글을 지우는** 자리도 있었다:
#      `scripts/publish-buffer.sh` 의 도움말이 「`--at <ISO8601Z>` 로 직접 주거나」였는데,
#      실제로 찍히는 건 「로 직접 주거나」였다 — **알려 주려던 플래그 이름이 사라진다.**
#    (`<ISO8601Z>` 는 백틱 안에서 «리다이렉트»라 문법 오류가 났다. 뒤에 낱말이
#     하나만 더 있었다면 `>` 가 **그 이름의 파일을 비웠을 것이다.**)
#
# 🔴 공통 성질은 CLAUDE.md §9 그대로다 — **아무것도 실패하지 않는다.** 백틱 안의 말이
#    진짜 명령이면 그게 돌고, 치환 결과가 코드 줄 안에 있었으면 필터 문자열이 조용히 망가진다.
#
# 🔴 순진한 정규식으로는 못 잡는다 — 한 번 해 봤더니 거짓 양성이 150건이었다.
#    **쉘 주석 안의 백틱은 무해한데**(이 레포는 주석을 마크다운처럼 쓴다 — 백틱 4002개 ·
#    143개 파일) 거짓 양성의 대부분이 거기였다. 그래서 상태 기계로 읽는다:
#      · 히어독    — `<<'PY'` 는 안전 · `<<PY` 는 **본문이 확장된다**
#      · 작은따옴표 · `$'...'` — 안전
#      · `#` 주석  — 안전 (낱말 머리에서만 주석이다. 큰따옴표 «안»의 `#` 은 주석이 아니다)
#      · `\`` 로 막아 둔 것 — 안전
#      · 중첩 `$( )` · `${ }` · `$(( ))` — 각자 제 문맥으로 다시 읽는다
#
# 🔺 **백틱 명령 치환 자체는 금지가 아니다.** 다만 이 레포는 전수로 **0건**이다(전부
#    `$( )`). 그래서 확장되는 자리의 백틱은 사실상 «말»이고, 관례는 «» 로 감싸는 것이다.
#    일부러 백틱 치환을 쓸 일이 생기면 `$( )` 로 쓰면 된다 — 그게 이미 이 레포의 문법이다.
_SH_WORDBREAK = set(" \t\n;|&(){}<>")


class _ShellLexer:
    """쉘을 «인용 상태»로 읽어 확장 문맥의 백틱만 골라낸다.

    짝 시험(`check-harness.test.sh`)은 이걸 **bash 실측과 견준다** — 꾸민 입력을
    실제로 돌려 `command not found` 가 몇 번 찍히는지 세고, 그 수와 맞는지 본다.
    「문법을 흉내냈다」가 아니라 「bash 와 같은 답을 낸다」가 이 판정기의 합격선이다.
    """

    def __init__(self, src):
        self.s = src
        self.n = len(src)
        self.i = 0
        self.line = 1
        self.hits = []        # (줄번호, 백틱 안의 말, 어떤 문맥)
        self.pending = []     # 대기 중인 히어독 (구분자, 막혔나, 탭 떼나)

    def adv(self, k=1):
        for _ in range(k):
            if self.i < self.n and self.s[self.i] == "\n":
                self.line += 1
            self.i += 1

    def _eat_backtick(self, kind):
        """백틱 한 쌍을 먹고 기록한다. 쉘과 같게 — 다음 «안 막힌» 백틱까지가 내용이다."""
        startline = self.line
        self.adv()
        buf = []
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\\" and self.i + 1 < self.n:
                buf.append(self.s[self.i + 1]); self.adv(2); continue
            if c == "`":
                self.adv(); break
            buf.append(c); self.adv()
        self.hits.append((startline, "".join(buf), kind))

    def _expanding(self, stop_dq, kind):
        """확장되는 덩어리 — 큰따옴표 속 · 안 막힌 히어독 본문.
        특수문자는 `$` `` ` `` `\\` 뿐이다. **작은따옴표는 글자 그대로다.**"""
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\\":
                nxt = self.s[self.i + 1] if self.i + 1 < self.n else ""
                self.adv(2 if nxt else 1)
                continue
            if c == '"' and stop_dq:
                self.adv(); return
            if c == "`":
                self._eat_backtick(kind); continue
            if c == "$" and self.i + 1 < self.n:
                nxt = self.s[self.i + 1]
                if nxt == "(":
                    if self.s[self.i + 2:self.i + 3] == "(":
                        self.adv(3); self._arith(); continue
                    self.adv(2); self.cmd(nested=True); continue
                if nxt == "{":
                    self.adv(2); self._braceexp(); continue
            self.adv()

    def _arith(self):
        d = 0
        while self.i < self.n:
            c = self.s[self.i]
            if c == "(":
                d += 1
            elif c == ")":
                if d == 0:
                    self.adv(2); return
                d -= 1
            self.adv()

    def _braceexp(self):
        # ${VAR:-...} 의 기본값도 확장된다 — 여기 백틱도 돈다
        d = 0
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\\":
                self.adv(2); continue
            if c == "'":
                self.adv(); self._single(); continue
            if c == '"':
                self.adv(); self._expanding(True, "dq"); continue
            if c == "`":
                self._eat_backtick("paramexp"); continue
            if c == "{":
                d += 1
            elif c == "}":
                if d == 0:
                    self.adv(); return
                d -= 1
            self.adv()

    def _single(self):
        while self.i < self.n and self.s[self.i] != "'":
            self.adv()
        self.adv()

    def _ansi(self):
        # $'...' — `\` 가 막고 확장은 없다
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\\":
                self.adv(2); continue
            if c == "'":
                self.adv(); return
            self.adv()

    def _heredoc_op(self):
        """`<<` 바로 뒤를 읽어 (구분자, 막혔나, 탭 떼나). 히어독이 아니면 None."""
        strip = False
        if self.i < self.n and self.s[self.i] == "-":
            strip = True; self.adv()
        while self.i < self.n and self.s[self.i] in " \t":
            self.adv()
        if self.i < self.n and self.s[self.i] in "<&":
            return None                       # `<<<`(히어스트링) · `<<&` 는 히어독이 아니다
        quoted = False
        delim = []
        while self.i < self.n:
            c = self.s[self.i]
            if c in ("'", '"'):
                quoted = True
                q = c; self.adv()
                while self.i < self.n and self.s[self.i] != q:
                    delim.append(self.s[self.i]); self.adv()
                self.adv(); continue
            if c == "\\":
                quoted = True; self.adv()
                if self.i < self.n:
                    delim.append(self.s[self.i]); self.adv()
                continue
            if c in _SH_WORDBREAK:
                break
            delim.append(c); self.adv()
        return ("".join(delim), quoted, strip) if delim else None

    def _heredoc_bodies(self):
        for delim, quoted, strip in self.pending:
            start = self.i
            end = self.n
            while self.i < self.n:
                eol = self.s.find("\n", self.i)
                if eol == -1:
                    eol = self.n
                raw = self.s[self.i:eol]
                probe = raw.lstrip("\t") if strip else raw
                if probe.rstrip("\r") == delim:
                    end = self.i
                    self.adv(eol - self.i + (1 if eol < self.n else 0))
                    break
                self.adv(eol - self.i + (1 if eol < self.n else 0))
            if quoted:
                continue                      # `<<'PY'` — 본문은 글자 그대로다
            sub = _ShellLexer(self.s[start:end])
            sub._expanding(False, "heredoc<<%s" % delim)
            base = self.s[:start].count("\n")
            for ln, content, kind in sub.hits:
                self.hits.append((base + ln, content, kind))
        self.pending = []

    def cmd(self, nested=False):
        """명령 문맥. `nested` 면 짝이 안 맞는 `)` 에서 돌아온다(`$( )` 안)."""
        prev = "\n"
        pdepth = 0
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\n":
                self.adv()
                if self.pending:
                    self._heredoc_bodies()
                prev = "\n"; continue
            if c == "\\":
                self.adv(2); prev = "x"; continue
            if c == "#" and prev in _SH_WORDBREAK:
                while self.i < self.n and self.s[self.i] != "\n":
                    self.adv()
                prev = "\n"; continue
            if c == "'":
                self.adv(); self._single(); prev = "x"; continue
            if c == '"':
                self.adv(); self._expanding(True, "dq"); prev = "x"; continue
            if c == "$" and self.i + 1 < self.n:
                nxt = self.s[self.i + 1]
                if nxt == "'":
                    self.adv(2); self._ansi(); prev = "x"; continue
                if nxt == '"':
                    self.adv(2); self._expanding(True, "dq"); prev = "x"; continue
                if nxt == "(":
                    if self.s[self.i + 2:self.i + 3] == "(":
                        self.adv(3); self._arith(); prev = "x"; continue
                    self.adv(2); self.cmd(nested=True); prev = "x"; continue
                if nxt == "{":
                    self.adv(2); self._braceexp(); prev = "x"; continue
            if c == "`":
                self._eat_backtick("bare"); prev = "x"; continue
            if c == "<" and self.s[self.i + 1:self.i + 2] == "<":
                self.adv(2)
                op = self._heredoc_op()
                if op:
                    self.pending.append(op)
                prev = "x"; continue
            if nested:
                if c == "(":
                    pdepth += 1
                elif c == ")":
                    if pdepth == 0:
                        self.adv(); return
                    pdepth -= 1
            self.adv()
            prev = c
        if self.pending:
            self._heredoc_bodies()


def shell_expanding_backticks(src):
    """확장 문맥의 백틱을 [(줄, 내용, 문맥)] 으로. 맨 명령 문맥(`bare`)은 빼고 돌려준다 —
    거기 백틱은 «문법 오류로 바로 터지는» 쪽이라 이 규칙이 잡으려는 침묵이 아니다."""
    lx = _ShellLexer(src)
    lx.cmd()
    return [h for h in lx.hits if h[2] != "bare"]


def check_shell_backticks(root, fails, notes):
    bad = []
    for rel in repo_files():
        if not rel.endswith(".sh"):
            continue
        try:
            src = open(os.path.join(root, rel), encoding="utf-8", errors="ignore").read()
        except OSError:
            continue
        for ln, content, kind in shell_expanding_backticks(src):
            flat = " ".join(content.split())
            bad.append("C20 «%s»: %s:%d — 확장되는 자리(%s)의 안 막힌 백틱 "
                       "`%s` — 쉘이 명령으로 실행합니다. «» 로 감싸세요"
                       % (rel.rsplit("/", 1)[-1], rel, ln, kind, flat[:60]))
    if bad:
        fails.extend(bad)
    else:
        notes.append("  ✓ C20 확장 문맥의 안 막힌 백틱 0건 (.sh 전수)")


# ══ ⑥ 합성 경로 계약 ═════════════════════════════════════════════════════
# 🔴 2026-08-29 실측 (ADR-0138). `recompose-reel.sh` ⑦ 이 **v1**(`compose-reel.sh`)을
#    부르고 있었다. 편은 전부 v2 로 굽는데(음성·전환음·연구 카드 입 모션·막대·썸네일 띠가
#    v2 에만 있다) 텍스트 수정 루프만 v1 로 돌아갔고, 커버(`prepend-cover.sh`)는 그 체인에
#    아예 없었다. 또읽어줘 컷9 는 `cuts[].clipTail` 로 클립 꼬리만 쓴다 — 시작 그림의
#    «빨간 장화» 구간을 피하려고. 그 필드를 **아는 건 v2 뿐**이라, 글자만 고쳐 재합성을
#    돌리면 v1 이 필드를 무시하고 장화 구간이 다시 화면에 나왔다.
#    **스크립트는 성공으로 끝나고 아무도 안 터진다** — §9 ③ 「렌더가 아는 타입과 검사기가
#    아는 타입이 갈려 검사기가 헛돌았다」와 같은 병이고, 이번엔 «렌더»가 둘이었다.
#
# 그래서 여기 **배선을 적는다**. 셋을 본다:
#   ⓐ 대본을 굽는 합성기는 **하나**다 (둘이면 아는 필드 집합이 갈린다)
#   ⓑ 체인을 부르는 자리가 **전부 같은 체인**을 부른다 (만들 때 ↔ 고칠 때)
#   ⓒ «합성 때만» 효과가 있는 대본 필드를 담당 스크립트가 **실제로 읽는다**
COMPOSE_CHAIN = {
    # 대본(storyboard.json)을 굽는 체인 — 이 **순서 그대로** 불려야 한다
    "steps": ["compose-reel-v2.sh", "prepend-cover.sh"],
    # 체인을 부르는 자리. 하나라도 빠뜨리면 «만들 때»와 «고칠 때»의 산출물이 갈린다
    "callers": ["scripts/recompose-reel.sh", ".claude/skills/make-reel/SKILL.md"],
    # 🔴 **합성 «때만» 듣는 대본 필드.** 계약(check-storyboard)·렌더·픽셀 게이트는 이 값을
    #    안 본다 — 그래서 합성기가 갈리면 지시가 «조용히» 무시된다. 새 필드를 심으면 여기
    #    적어라. 안 적으면 다음 사람이 합성기를 바꿀 때 무엇이 사라지는지 알 길이 없다.
    "fields": {
        "clipTail":  "compose-reel-v2.sh",   # 클립 꼬리만 쓴다 (ADR-0129 · 이 사고의 필드)
        "lineClip":  "compose-reel-v2.sh",   # 줄마다 되감을지 이어 붙일지 (ADR-0129)
        "shiftY":    "compose-reel-v2.sh",   # 그 컷만 화면을 아래로 민다
        "push":      "compose-reel-v2.sh",   # 정지처럼 보이는 클립에 느린 푸시인
        "thumbBand": "compose-reel-v2.sh",   # 첫 0.4초 썸네일 띠
        "sfx":       "compose-reel-v2.sh",   # 컷 전환음 (ADR-0117)
        "coverSec":  "prepend-cover.sh",     # 커버 머리 몇 초 (ADR-0097)
        "bgmFrom":   "prepend-cover.sh",     # 커버 밑 음악이 뜨는 자리
    },
}
# 합성기를 «세는» 자리 — `scripts/compose-*.sh` 중 storyboard.json 을 읽는 것.
# (`compose-silent-reel.sh` 는 cuts.json 을 읽는 **다른 포맷**이라 여기 안 걸린다 —
#  무자막 편은 자막 0줄이라 storyboard 경로가 통째로 성립하지 않는다.)
COMPOSER_PREFIX = "compose-"
COMPOSER_INPUT = "storyboard.json"


def _code_lines(path):
    """주석이 아닌 줄만 «(줄번호, 내용)» 으로. 주석은 증거가 아니다 —
    주석만 남고 코드가 사라지는 게 이 파일이 잡으려는 병이다(위 ① 참조)."""
    try:
        lines = open(path, encoding="utf-8", errors="ignore").read().split("\n")
    except OSError:
        return []
    return [(i, l) for i, l in enumerate(lines, 1) if not l.lstrip().startswith("#")]


def check_compose_chain(root, fails, notes):
    sdir = os.path.join(root, "scripts")
    steps = COMPOSE_CHAIN["steps"]

    # ⓐ 대본을 굽는 합성기는 하나다
    live = []
    for f in sorted(os.listdir(sdir)):
        if not f.startswith(COMPOSER_PREFIX) or not f.endswith(".sh") or f.endswith(".test.sh"):
            continue
        if any(COMPOSER_INPUT in l for _, l in _code_lines(os.path.join(sdir, f))):
            live.append(f)
    want = [s for s in steps if s.startswith(COMPOSER_PREFIX)]
    if live != want:
        fails.append(f"C6 🔴 대본을 굽는 합성기가 {live} 다 — 표(COMPOSE_CHAIN)가 아는 건 "
                     f"{want}. 둘 이상이면 **아는 필드 집합이 갈린다**: 한쪽만 아는 필드는 "
                     f"다른 쪽이 불릴 때 조용히 무시된다(2026-08-29 `clipTail`). 하나로 "
                     f"모으든지, 어느 편이 어느 쪽으로 가는지 조건을 명시적으로 가르고 "
                     f"이 표에 적어라")
    else:
        notes.append(f"  ✓ 대본 합성기 하나 — {', '.join(live)}")

    # ⓑ 부르는 자리가 체인을 전부 부른다
    for caller in COMPOSE_CHAIN["callers"]:
        p = os.path.join(root, caller)
        if not os.path.exists(p):
            fails.append(f"C6 {caller} 이 없다 — 표(COMPOSE_CHAIN)를 고쳐라")
            continue
        body = _code_lines(p)
        missing = [s for s in steps if not any(s in l for _, l in body)]
        if missing:
            fails.append(f"C6 🔴 {caller} 이 합성 체인의 {missing} 를 안 부른다. "
                         f"«만들 때»와 «고칠 때»가 갈리면 산출물이 갈린다 — 실제로 났다: "
                         f"재합성에 prepend-cover 가 없어서 글자를 한 번 고칠 때마다 "
                         f"커버가 사라졌고(합성기가 reel.mp4 를 통째로 새로 쓴다) 아무도 "
                         f"안 터졌다")
        else:
            notes.append(f"  ✓ {caller}  체인 {' → '.join(steps)}")

    # ⓒ 합성 전용 필드를 담당 스크립트가 실제로 읽는다
    dead = []
    for field, owner in sorted(COMPOSE_CHAIN["fields"].items()):
        p = os.path.join(sdir, owner)
        if not os.path.exists(p) or not any(field in l for _, l in _code_lines(p)):
            dead.append(f"{field}({owner})")
    if dead:
        fails.append(f"C6 🔴 합성 전용 필드를 담당 스크립트가 **더 이상 안 읽는다**: "
                     f"{', '.join(dead)}. 대본에 그 필드를 적어도 아무 일도 안 일어난다 — "
                     f"게이트는 전부 통과하고 화면만 틀리다(`prepend-cover.sh` 의 "
                     f"`coverSec` 이 정확히 그랬다: 대본에 적어도 0.4 가 박혀 있었다). "
                     f"읽든지, 표(COMPOSE_CHAIN)에서 지워라")
    else:
        notes.append(f"  ✓ 합성 전용 필드 {len(COMPOSE_CHAIN['fields'])}개 전부 읽힌다 — "
                     f"{', '.join(sorted(COMPOSE_CHAIN['fields']))}")


# ══ ⑦ ADR 사슬 계약 ═══════════════════════════════════════════════════════
# 🔴 왜 있나 (2026-09-01 · 통합 감사): «끝 = push + PR» 이 서기 전, 두 세션이 같은 결정을
#    따로 하고 **ADR 번호가 넷 겹쳤다**(CLAUDE.md §7). 그리고 갈음(supersedes)을 한쪽
#    문서에만 적으면 — X 는 「Y 를 갈음했다」는데 Y 는 자기가 죽은 줄 모른다 — 다음 사람이
#    Y 를 읽고 **폐지된 결정을 근거로 판단**한다. «결정의 유일한 권위»(CLAUDE.md 지식 배선)가
#    문서끼리 모순이면 권위가 아니다. 네 가지를 본다:
#      ① 번호 파일 전부 frontmatter 존재 + `adr:` == 파일명 번호
#      ② X.supersedes 에 Y 가 있으면 Y.superseded-by 에 X
#         (부분 갈음 «NNNN (§n 만)» 꼴 허용 — 번호만 뽑아 대조)
#      ③ supersedes·superseded-by 가 가리키는 번호의 파일 실존
#      ④ 같은 번호 파일 2개 금지
ADR_DIR = os.path.join("docs", "decisions")
_ADR_FILE_RE = re.compile(r"^(\d{4})-.+\.md$")
_ADR_NUM_RE = re.compile(r"\b(\d{4})\b")


def _adr_frontmatter(path):
    """파일 머리의 `--- … ---` 블록을 {키: 값} 으로. 블록이 없으면 None."""
    try:
        lines = open(path, encoding="utf-8", errors="ignore").read().split("\n")
    except OSError:
        return None
    if not lines or lines[0].strip() != "---":
        return None
    fm = {}
    for l in lines[1:]:
        if l.strip() == "---":
            return fm
        k, sep, v = l.partition(":")
        if sep:
            fm[k.strip()] = v.strip()
    return None                                   # 닫는 `---` 가 없다 — 블록이 아니다


def check_adr_chain(root, fails, notes):
    d = os.path.join(root, ADR_DIR)
    if not os.path.isdir(d):
        fails.append(f"C7 {ADR_DIR} 폴더가 없다 — 결정의 유일한 권위가 사라졌다")
        return
    # 🔴 **보관함(`_archive/`)까지 센다** (2026-10-02). 쓰지 않는 결정을 내려 두기
    #    시작했는데, 한 층만 보면 ⓐ보관된 번호를 «없는 번호»로 읽고 ⓑ같은 번호가
    #    본 폴더와 보관함에 하나씩 있어도 못 잡는다. 보관은 «지금 길에서 내려오는 것»이지
    #    번호가 풀리는 게 아니다.
    by_num = {}                                   # 번호 → [파일명…]
    _dirs = [(d, "")]
    _arch = os.path.join(d, "_archive")
    if os.path.isdir(_arch):
        _dirs.append((_arch, "_archive/"))
    for _dd, _pre in _dirs:
        for name in sorted(os.listdir(_dd)):
            m = _ADR_FILE_RE.match(name)
            if m:
                by_num.setdefault(m.group(1), []).append(_pre + name)

    # ④ 같은 번호 파일 2개 — 두 세션이 같은 번호를 받은 흔적이다 (CLAUDE.md §7 실측)
    for num, names in sorted(by_num.items()):
        if len(names) > 1:
            fails.append(f"C7 ADR 번호 {num} 파일이 {len(names)}개다: {', '.join(names)} — "
                         f"한 번호 한 결정이다. `./scripts/branch-start.sh` 가 번호를 "
                         f"발급하는 이유가 이 충돌이다")

    fm_of = {}                                    # 번호 → frontmatter (첫 파일 기준)
    for num, names in sorted(by_num.items()):
        for name in names:
            fm = _adr_frontmatter(os.path.join(d, name))
            # ① frontmatter 존재 + adr: == 파일명 번호
            if fm is None:
                fails.append(f"C7 {name}: frontmatter 가 없다 — 머리에 `---` 블록으로 "
                             f"`adr: {num}` 을 적는다 (사슬 대조가 이 블록을 읽는다)")
                continue
            got = str(fm.get("adr") or "").strip()
            if got != num:
                fails.append(f"C7 {name}: `adr:` 이 {got!r} — 파일명 번호 {num} 와 같아야 "
                             f"한다. 갈리면 인용 검사와 사슬 대조가 서로 다른 문서를 본다")
            fm_of.setdefault(num, fm)

    n_links = 0
    for num, fm in sorted(fm_of.items()):
        for field in ("supersedes", "superseded-by", "partially-superseded-by"):
            for ref in _ADR_NUM_RE.findall(str(fm.get(field) or "")):
                # ③ 가리키는 번호의 파일 실존
                if ref not in by_num:
                    fails.append(f"C7 {by_num[num][0]}: `{field}:` 가 가리키는 {ref} 의 "
                                 f"파일이 {ADR_DIR} 에 없다 — 없는 결정을 갈음할 수는 없다")
        # ② X.supersedes 의 Y → Y.superseded-by 에 X (부분 갈음도 번호만 뽑아 대조)
        for ref in _ADR_NUM_RE.findall(str(fm.get("supersedes") or "")):
            n_links += 1
            # 🔴 **부분 갈음은 셋째 칸으로 선다** (2026-10-06 · ADR-0634).
            #    `status` 는 두 값(accepted/superseded)뿐이라 「조항 하나만 갈음됐다」를 못 적는다.
            #    그래서 0170 이 «한 조항만» 갈음됐는데 통째로 `superseded` 가 되어 보관함에 갔고,
            #    **커널이 절대룰 8 의 권위로 그 번호를 세 번 부르는 채로** 두 주를 갔다.
            #    👉 뒤 고리는 `superseded-by` 든 `partially-superseded-by` 든 하나면 선다.
            tgt = fm_of.get(ref) or {}
            back = _ADR_NUM_RE.findall(str(tgt.get("superseded-by") or "")) + \
                   _ADR_NUM_RE.findall(str(tgt.get("partially-superseded-by") or ""))
            if ref in fm_of and num not in back:
                fails.append(f"C7 {by_num[num][0]} 가 {ref} 를 갈음한다는데 "
                             f"{by_num[ref][0]} 의 `superseded-by:`·`partially-superseded-by:` "
                             f"어디에도 {num} 이 없다 — 한쪽에만 적힌 갈음은 죽은 문서를 산 것처럼 읽게 만든다")
    if not any(f.startswith("C7") for f in fails):
        notes.append(f"  ✓ ADR {len(by_num)}개 문서 — frontmatter·번호·갈음 사슬 "
                     f"{n_links}건 정합")


# ── C21. ADR 경로 링크가 실존 파일을 가리키는가 ── (2026-10-05 · ADR-0634)
#
#    번호 인용(`ADR-NNNN`)은 `check-adr-citations` 가 보관함까지 읽어 지키지만, 사람이
#    클릭하는 **경로 링크**는 아무도 안 봤다 — 10-02 보관 뒤 565곳이 없는 파일을 가리킨
#    채 사흘을 갔다. 실패가 아니라 «아무도 안 재는 자리»였다(§9 부류).
#    판정은 `scripts/adr-relink.py --check` 와 **같은 함수**다 — 자는 한 곳에만 둔다.
def check_adr_links(root, fails, notes):
    import importlib.util
    p = os.path.join(root, "scripts", "adr-relink.py")
    if not os.path.exists(p):
        fails.append("C21 scripts/adr-relink.py 가 없다 — ADR 경로 링크를 잴 자가 없다")
        return
    spec = importlib.util.spec_from_file_location("adr_relink", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    broken, _, _ = mod.scan(root, fix=False)
    if broken:
        head = " · ".join(f"{s}:{ln}" for s, ln, _ in broken[:5])
        fails.append(f"C21 ADR 경로 링크 {len(broken)}곳이 없는 파일을 가리킨다 — "
                     f"`python3 scripts/adr-relink.py` 로 고친다. 예: {head}")
    else:
        notes.append("  ✓ ADR 경로 링크 — 전수 실존")


# ── C22. 보관함 프런트매터가 «왜 내려왔는지»를 말하는가 ── (2026-10-06 · ADR-0634)
#
#    10-02 보관 79편은 **이동만 했다** — `status` 가 `accepted` 인 채로 남아서, 그 ADR 을
#    연 세션은 「이 결정은 길에서 내려왔다」는 신호를 하나도 못 받는다. 스펙이 이 결함을
#    이름 불러 적었는데 **검사기를 안 심어서** 아무도 다시 안 봤다(§9 부류를 새로 만든 셈).
#    🔺 경고다 — 영상이 못 나가는 자리가 아니고, 남은 자리는 사람 판단이 걸려 있다.
def check_archive_frontmatter(root, fails, notes):
    d = os.path.join(root, ADR_DIR, "_archive")
    if not os.path.isdir(d):
        return
    bad = []
    for name in sorted(os.listdir(d)):
        if not _ADR_FILE_RE.match(name):
            continue
        fm = _adr_frontmatter(os.path.join(d, name)) or {}
        st = str(fm.get("status") or "").strip()
        why = str(fm.get("archived-why") or "").strip()
        if st not in ("archived", "superseded") or not why:
            bad.append(name[:4])
    if bad:
        notes.append(f"  🔺 보관함 프런트매터 — {len(bad)}편이 «왜 내려왔는지»를 말하지 않는다"
                     f" ({' '.join(bad)}). `status:`·`archived-why:` 를 채운다")
    else:
        notes.append(f"  ✓ 보관함 프런트매터 — 전수 완결")




# ── C9. 검사기가 **어느 게이트에도 안 걸린** 자리 ── (2026-09-03 · ADR-0241)
#
#    이 레포는 검사기를 만들고 **배선을 잊는 병**을 세 번 앓았다:
#      · 규칙 ⑨ face-sheet   — 「확인하라」로만 적혀 안 지켜졌다
#      · 규칙 ⑯ board        — 같은 병
#      · `check-cast.py`     — 2026-08-26 에 «배우 얼굴 일관성 기계 ④»로 만들어 놓고
#                              **부르는 곳을 안 만들었다.** 2026-08-31 감사가 「ADR 0건 ❌」로
#                              적어 뒀는데도 아무도 안 이었고, 2026-09-03 에 와이드 컷의
#                              머리색이 갈린 채 **모든 게이트를 통과해** 마스터까지 갔다.
#                              사용자가 완성본을 보고 잡았다.
#
#    🔴 이 부류는 «실패»하지 않는다 — **헛돌 뿐이다**(CLAUDE.md §9). 파일 계약(①)은
#    「쓰는 쪽↔읽는 쪽」을 보는데, 고아 검사기는 아무것도 안 쓰고 안 읽으니 안 보인다.
#
#    그래서 여기서 «부르는 쪽»을 본다. 새 검사기를 심고 배선을 잊으면 여기서 막힌다.
#    일부러 손으로만 돌리는 것은 STANDALONE 에 **이유와 함께** 적는다 — 이유가 없으면
#    허용목록이 그냥 «다 통과»가 된다.
STANDALONE_CHECKERS = {
    "check-css.py":              "브랜드 토큰 점검용 손 도구 — 편 파이프라인에 안 걸린다 (다른 레인)",
    "check-profile.py":          "계정 간판(brand/profile.json) 전용 — 편이 아니라 프로필을 고칠 때 손으로 돌린다 (CLAUDE.md 지식 배선 표)",
    "check-flow.py":             "대본 흐름(사건/상태) 진단 — 스프린트 중 규칙 번호를 못 받아 게이트 밖에 둔다 (ADR-0348 · 끝나면 승격 판단)",
}


def check_gate_wiring(root, fails, notes):
    """`scripts/check-*.py|sh` 가 **다른 파일에서 한 번이라도 불리는가**."""
    import glob
    sdir = os.path.join(root, "scripts")
    subjects = sorted(
        os.path.basename(p) for p in
        glob.glob(os.path.join(sdir, "check-*.py")) + glob.glob(os.path.join(sdir, "check-*.sh"))
        # 🔴 `*.test.sh` 는 뺀다 — 시험은 게이트가 아니라 «바뀐 검사기의 짝»으로
        #    premerge 가 이름으로 찾아 돌린다(고정 호출자가 없는 게 정상이다).
        if not os.path.basename(p).endswith(".test.sh")
    )
    # 뒤질 곳: scripts/ 전부 + .claude/ (스킬·에이전트·훅)
    # 🔴 **문서에 이름이 적힌 것은 «배선»이 아니다.** 첫 판이 `.md` 를 같이 뒤졌더니
    #    `check-css.py`·`check-profile.py` 가 「2곳·1곳에서 부른다」로 통과했는데, 그 곳들은
    #    전부 문서였다 — 즉 이 검사 자체가 헛돌았다(만들자마자 그 병에 걸렸다).
    #    도는 것만 센다: `.py`·`.sh`, 그리고 스킬이 실제로 명령을 적는 `.claude/**.md`.
    haystack = []
    for base in (sdir, os.path.join(root, ".claude")):
        for dirpath, _dirs, files in os.walk(base):
            for f in files:
                if not f.endswith((".py", ".sh")):
                    continue
                # 🔴 **시험은 배선이 아니다.** 시험은 검사기를 «돌려 보는» 것이지
                #    파이프라인에 «거는» 것이 아니다 — 고아 검사기도 시험은 있다.
                if f.endswith(".test.sh"):
                    continue
                # 🔴 **이 파일 자신도 뺀다.** 아래 STANDALONE_CHECKERS 표와 주석이
                #    이름을 적고 있어서, 안 그러면 «허용목록에 적었다»가 곧 «배선됐다»가
                #    된다 — 검사가 제 꼬리를 물고 통과한다(첫 판이 실제로 그랬다).
                if os.path.join(dirpath, f) == os.path.abspath(__file__):
                    continue
                haystack.append(os.path.join(dirpath, f))
    for name in subjects:
        callers = []
        for h in haystack:
            if os.path.basename(h) == name:
                continue          # 자기 자신
            try:
                with open(h, encoding="utf-8", errors="ignore") as _fh:
                    _txt = _fh.read()
                if name in _txt:
                    callers.append(os.path.relpath(h, root))
            except OSError:
                continue
        if callers:
            notes.append(f"  ✓ {name} — {len(callers)}곳에서 부른다")
        elif name in STANDALONE_CHECKERS:
            notes.append(f"  🔺 {name} — 손 도구로 등록됨: {STANDALONE_CHECKERS[name]}")
        else:
            fails.append(
                f"{name} 를 **부르는 곳이 없습니다** — 만들어 놓고 배선을 잊은 자리입니다. "
                f"게이트(`gate-clips.sh`·`ship-check.sh`·`premerge-check.sh`)에 `step` 으로 걸거나, "
                f"일부러 손으로만 돌리는 것이면 `check-harness.py` 의 STANDALONE_CHECKERS 에 "
                f"**이유와 함께** 적으세요 (ADR-0241)"
            )


# ── C10. 살아 있는 지시 문서가 «없는 스크립트»를 시키지 않는가 ──────────
# ── C11. 코드가 스스로 «ADR 없음»이라 적어 둔 자리 ──────────────────────
# ── C12. 발행된 편의 대본이 레포에 있는가 ────────────────────────────────
#   (2026-09-30 신설 · ADR-0534 를 쓰다가 드러난 자리들)
#
# 🔴 **왜 셋을 한 자리에 두나.** 사장님 지적이 근인이다 — 「계속 세션별로 하는 말이 달라서」.
#    2026-09-30 에 그 원인을 전수로 재 보니 꼴이 하나였다: **같은 사실에 권위가 둘 있고,
#    어느 쪽도 다른 쪽을 안 본다.** 그래서 세션은 각자 읽은 쪽을 믿고 다른 답을 낸다.
#    그날 찾은 다섯 중 셋이 **코드나 문서가 스스로 적어 둔 것을 아무도 안 읽어서** 생겼다:
#      · 커널은 「클립은 Kling 하나」인데 나흘 전부터 대사 컷은 `wan2_7` 이었다
#        — `clip-prompt.py` 가 「**ADR 없음**」이라고 적어 뒀는데 아무도 안 읽었다 (→ C11)
#      · 커널은 「카드뉴스 트랙은 보관」인데 매일 나가고 있었다 (→ C10 의 이웃 자리)
#      · 발행된 편(`때릴때`)의 **대본이 브랜치 하나에만** 있었다 (→ C12)
#    👉 사람 눈에만 있던 자를 기계로 옮긴다.

# 🔴 **«살아 있는 지시 문서»만 본다.** ADR·계획서·감사 리포트는 «그때 그랬다»는 **기록**이라
#    없어진 스크립트를 말해도 옳다. 전수로 재면 51종이 걸리는데 그중 47종이 그런 기록이다
#    (2026-09-30 실측). 기록을 반려하면 이 검사가 소음이 되고, 소음이 된 검사는 안 읽힌다.
LIVE_DOC_GLOBS = ("CLAUDE.md", "docs/*.md",
                  ".claude/skills/*/SKILL.md", ".claude/skills/*/refs/*.md")
# 🔴 **글자 범위를 ASCII 로 묶지 않는다** — 이 레포가 여러 번 데인 자리다(CLAUDE.md §9:
#    `git ls-files` 가 한글 경로를 건너뛰고 «0건 ✓»라고 거짓 보고했다). 실측
#    (2026-09-30): 첫 판이 `[A-Za-z0-9_.-]` 라 짝 시험의 한글 이름을 **못 잡았다** —
#    시험이 아니었으면 「참조가 전부 실재한다」로 조용히 통과했을 자리다.
_SCRIPT_REF = re.compile(r"(?:\./)?(scripts/[^\s`'\"()\[\],;]+\.(?:sh|py))")


def check_doc_commands(root, fails, notes):
    """살아 있는 문서가 가리키는 `scripts/…` 가 실재하는가 (C10)."""
    seen = 0
    for g in LIVE_DOC_GLOBS:
        for p in sorted(pathlib.Path(root).glob(g)):
            if not p.is_file():
                continue
            seen += 1
            try:
                txt = p.read_text(encoding="utf-8")
            except (OSError, UnicodeDecodeError):
                continue
            rel = str(p.relative_to(root))
            for ref in sorted(set(_SCRIPT_REF.findall(txt))):
                # 🔴 **와일드카드·자리표시자는 명령이 아니다** — 「`scripts/*.test.sh` 를
                #    돌려라」는 산문이지 특정 파일을 가리키는 게 아니다. 이걸 안 거르면
                #    검사가 산문을 반려하고, 그러면 사람이 검사를 끈다(2026-09-30 실측).
                if any(c in ref for c in "*?{}<>"):
                    continue
                if (pathlib.Path(root) / ref).exists():
                    continue
                fails.append(
                    f"C10 {rel} 이 `{ref}` 를 시키는데 **그 파일이 없다** — "
                    f"문서가 없는 명령을 시키면 다음 세션이 «내가 뭘 잘못했나»를 찾는다. "
                    f"보관됐으면 `scripts/_archive/…` 로 고치고 «보관»이라고 적어라")
    if seen < 10:
        fails.append(f"C10 살아 있는 지시 문서를 {seen}개밖에 못 읽었다 — glob 이 바뀌었는지 본다")
    else:
        notes.append(f"  ✓ C10 지시 문서 {seen}개의 `scripts/…` 참조가 전부 실재한다")


# 🔴 코드가 스스로 «이 결정엔 ADR 이 없다»고 적어 둔 자리. 그 줄은 **다음 사람에게
#    보내는 편지**인데, 코드 주석이라 아무도 안 읽는다. 2026-09-30 에 그중 하나가
#    나흘 동안 커널과 어긋나 있었다(ADR-0534 가 그 자리다).
_NO_ADR = re.compile(r"ADR\s*(?:이|가)?\s*없|ADR\s*로\s*안\s*적")


def check_undocumented_decisions(root, fails, notes):
    """코드에 «ADR 없음»이라고 적힌 자리가 남아 있는가 (C11)."""
    hits = []
    for p in repo_files(under="scripts"):
        sp = str(p)
        # 🔴 **짝 시험은 그 문구를 인용해야 한다** — 안 그러면 이 규칙을 시험할 수가 없다.
        #    실측(2026-09-30): 시험을 쓰자마자 C11 이 **자기 시험을 잡아** 레포가 빨개졌다.
        #    `C5` 가 「시험이 규칙을 번호로 grep 한다」로 앓은 것과 같은 병이다.
        if "_archive" in sp or sp.endswith(("check-harness.py", ".test.sh")):
            continue
        try:
            lines = (pathlib.Path(root) / sp).read_text(encoding="utf-8").splitlines()
        except (OSError, UnicodeDecodeError):
            continue
        for i, ln in enumerate(lines, 1):
            if _NO_ADR.search(ln):
                hits.append(f"{sp}:{i}")
    if hits:
        fails.append(
            f"C11 코드가 «ADR 없음»이라고 적어 둔 자리가 {len(hits)}곳 — {', '.join(hits[:4])}"
            f"{' …' if len(hits) > 4 else ''}. "
            f"결정의 유일한 권위는 `docs/decisions/` 다(CLAUDE.md 지식 배선). "
            f"ADR 을 쓰고 그 번호를 주석에 적거나, 결정이 아니면 그 문구를 지워라 — "
            f"**둘 다 안 하면 커널과 코드가 갈린다**(2026-09-30 에 나흘 갈려 있었다)")
    else:
        notes.append("  ✓ C11 «ADR 없음»이라고 적힌 자리가 없다")


# 🔴 발행된 편의 대본이 레포에 있어야 한다. 실측(2026-09-30): `2026-09-29-때릴때` 는
#    성과 기록이 있는데(=나갔다) 폴더 전체가 **브랜치 하나에만** 있었다. 그 브랜치를
#    지웠으면 «무엇을 내보냈는지»를 영영 못 찾는다. 2026-09-24 에도 같은 일이 있었다.
# 🔴 소급 면제 — 이 날짜 이전 편은 «드래프트 폴더»라는 관례가 굳기 전이다(실측 4건).
EPISODE_FOLDER_SINCE = "2026-09-01"


# ── C23. littletale-script 스킬이 있으면 4·6번 끝에 피드백 원장 포인터가 서는가 ── (2026-10-29 · ADR-0755)
#
#    사장님 원문 스킬은 «고친 대사를 4·6번에 추가한다»(7-5)고 적었는데 러너는 git 을 안 쓴다(ADR-0718).
#    그래서 D4 가 추가를 `data/script-feedback/*.jsonl` 로 풀었고, 스킬 4·6번 끝에 「그 파일을 읽어라」 한 줄이 서야
#    다음 대본이 사장님 교정을 받는다. 🔴 조용히 틀릴 자리: 줄이 빠져도 대본은 나온다 — 교정만 안 돌아온다.
#    파일이 없으면 ⓘ 만(막지 않는다 · 사장님 원문이 오기 전엔 러너가 picked 를 집지 않는다 · D2).
P5_SKILL = ".claude/skills/littletale-script/SKILL.md"
P5_FEEDBACK = "data/script-feedback"


def check_p5_skill_pointer(root, fails, notes):
    p = os.path.join(root, P5_SKILL)
    if not os.path.isfile(p):
        notes.append(f"  ⓘ C23 `{P5_SKILL}` 이 아직 없다 — 사장님 원문이 오기 전엔 러너가 picked 첫마디를 집지 않는다(ADR-0755 D2)")
        return
    try:
        txt = open(p, encoding="utf-8").read()
    except (OSError, UnicodeDecodeError):
        fails.append(f"C23 `{P5_SKILL}` 을 못 읽었다"); return
    secs = {}
    cur = None
    for ln in txt.splitlines():
        m = re.match(r"^##\s+(\d+)\.", ln)
        if m:
            cur = m.group(1); secs.setdefault(cur, [])
            continue
        if cur is not None:
            secs[cur].append(ln)
    missing = [n for n in ("4", "6") if not any(P5_FEEDBACK in l for l in secs.get(n, []))]
    if missing:
        fails.append(
            f"C23 `{P5_SKILL}` 의 {'·'.join(missing)}번 끝에 `{P5_FEEDBACK}/*.jsonl` 을 읽으라는 줄이 없다 — "
            f"사장님이 지시함에서 고친 대사가 다음 대본에 안 돌아온다(ADR-0755 D4). 원문은 한 글자도 고치지 말고 "
            f"그 절 끝에 포인터 한 줄만 덧붙여라")
    else:
        notes.append(f"  ✓ C23 littletale-script 스킬 4·6번이 `{P5_FEEDBACK}` 원장을 가리킨다")


# ── C24. 조종간 스킬 셋의 P5 배선 ── (2026-10-29 · ADR-0755)
#
#    러너·제안자·주간 커밋은 예약 세션이 «이 파일만 읽고» 돈다 — 명령줄이 스킬에 그대로 없으면 러너가 추론하고, 추론은 세션마다 다르다.
#    🔴 가장 비싼 자리는 «스킬 파일 검사가 선점 뒤에 오는 것»이다 — slug 를 채운 PATCH 는 되돌릴 길이 없다(Review Focus 5).
P5_SKILLS = (".claude/skills/cockpit-runner/SKILL.md", ".claude/skills/cockpit-propose/SKILL.md", ".claude/skills/cockpit-ledger-commit/SKILL.md")
_P5_ARTIFACT_NEG = ("않", "안 ", "은퇴", "안쓴", "더 쓰지", "없다")


def check_p5_skill_wiring(root, fails, notes):
    txt = {}
    for rel in P5_SKILLS:
        p = os.path.join(root, rel)
        try:
            txt[rel] = open(p, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError):
            fails.append(f"C24 `{rel}` 을 못 읽었다 — 조종간 스킬 셋이 한 벌이어야 한다(ADR-0755)"); return
    runner, propose, ledger = (txt[r] for r in P5_SKILLS)
    bad = []
    need = [(runner, "request-apply.py", "러너 §3 에 `request-apply.py` 가 없다 — 지시(mkt_requests)를 «그 컷만» 고치는 손이 빠졌다"),
            (runner, "--snapshot", "러너에 `request-apply.py --snapshot`(바꾸기 전 컷 찍기)이 없다"),
            (runner, "--settle", "러너에 `request-apply.py --settle`(파급 계산 · 지시 밖 컷 되돌리기)이 없다"),
            (runner, "--from picked", "러너에 picked 선점(`claim … --from picked --where slug=is.null --set slug=…`)이 없다"),
            (propose, "hooks-pack.py", "제안자에 `hooks-pack.py`(첫마디 후보 → 행)가 없다"),
            (propose, "--hooks", "제안자에 `supabase-mirror.py --hooks`(mkt_hooks 올리기)가 없다"),
            (ledger, "script-feedback", "주간 커밋 원장 목록에 `data/script-feedback` 이 없다 — 사장님이 고친 대사가 main 에 안 간다"),
            (ledger, "hook-material", "주간 커밋 원장 목록에 `data/hook-material` 이 없다")]
    for body, token, why in need:
        if token not in body:
            bad.append(why)
    i_skill, i_claim = runner.find("littletale-script/SKILL.md"), runner.find("--from picked")
    if i_claim >= 0 and (i_skill < 0 or i_skill > i_claim):
        bad.append("러너의 `littletale-script/SKILL.md` 존재 검사가 picked **선점**(`--from picked`)보다 **먼저** 서 있지 않다 — "
                   "slug 를 채운 뒤 스킬이 없으면 되돌릴 길이 없다(ADR-0755 D2 · Review Focus 5)")
    for rel, body in txt.items():
        for i, ln in enumerate(body.splitlines(), 1):
            if "ArtifactData" in ln and not any(k in ln for k in _P5_ARTIFACT_NEG):
                bad.append(f"`{rel}:{i}` 이 ArtifactData 를 부른다 — 아티팩트 조종간은 은퇴했다(ADR-0753)")
    if bad:
        fails.append("C24 조종간 스킬 셋의 P5 배선이 빠졌다(ADR-0755): " + " · ".join(bad))
    else:
        notes.append("  ✓ C24 조종간 스킬 셋 — 지시(snapshot·settle) · 첫마디(스킬 검사 → 선점) · 후보(hooks-pack·--hooks) · 원장 둘 · ArtifactData 호출 0")


def check_published_episodes(root, fails, notes):
    """성과 기록이 있는 편의 폴더가 레포에 있는가 (C12)."""
    ins = pathlib.Path(root) / "data" / "insights"
    if not ins.is_dir():
        return
    missing, seen = [], 0
    for f in sorted(ins.glob("*.json")):
        slug = f.stem
        if slug.startswith("_"):
            continue
        if slug[:10] < EPISODE_FOLDER_SINCE:
            continue
        seen += 1
        if any((pathlib.Path(root) / d / slug).is_dir()
               for d in ("output/drafts", "output/held")):
            continue
        missing.append(slug)
    if missing:
        fails.append(
            f"C12 성과 기록은 있는데 **폴더가 레포에 없는 편** {len(missing)}편 — "
            f"{', '.join(missing[:4])}{' …' if len(missing) > 4 else ''}. "
            f"기록이 있다는 건 **나갔다는 뜻**이다. 대본이 브랜치에만 있으면 그 브랜치를 "
            f"지우는 순간 «무엇을 내보냈는지»를 못 찾는다 — 2026-09-24 와 09-30 에 두 번 났다. "
            f"`output/drafts/` 나 `output/held/` 로 건져 와라")
    else:
        notes.append(f"  ✓ C12 {EPISODE_FOLDER_SINCE} 이후 발행 편 {seen}편의 폴더가 다 있다")


def main():
    root = repo_root()
    fails, notes = [], []
    print("▶ ① 파일 계약 — 쓰는 쪽 ↔ 읽는 쪽")
    check_file_contracts(root, fails, notes)
    # 🔴 예전엔 여기가 `startswith(("  ✓ voice", "  ✓ frames", "  🔺"))` 로 좁게 걸러
    #    출력했다 — CONTRACTS 가 voice/frames 둘뿐이던 시절의 화이트리스트가 그대로
    #    남아, 그 뒤 늘어난 계약(scenes/prompt.txt · .subtitle-plan.json · .reel-plan.json ·
    #    clips/.clip-plan.json · motion/.plan.json)의 «✓» 성공 줄이 전부 조용히
    #    삼켜졌다(2026-08-29 실측 — 이 브랜치가 clips 계약을 새로 달았는데 그
    #    긍정 증거가 한 번도 안 찍혔다). notes 는 check_file_contracts() 가 만든
    #    ✓/🔺 줄만 담으므로 거를 이유가 없다 — 전부 찍는다.
    print("\n".join(notes) or "")
    notes.clear()
    print("▶ ② 목록 계약 — 렌더가 아는 종류 ↔ 검사기가 아는 종류")
    check_list_contracts(root, fails, notes)
    check_cast_lists(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ③ 전수 검사 안전성")
    check_sweeps(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ④ 이름 계약 — 호출은 있는데 정의가 없는 자리")
    check_names(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑤ 규칙 계약 — 검사기가 내는 문구 ↔ 시험이 단언하는 문구")
    check_rule_contracts(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑤-b 규칙 번호 계약 — 한 번호가 두 규칙이 아닌가 · 원장이 실물을 아는가")
    check_rule_numbers(root, fails, notes)
    check_rule_numbers_cross(root, fails, notes)
    check_rule_ledger(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑤-c 쉘 인용 계약 — 확장되는 자리에 «말»로 쓴 백틱이 없는가")
    check_shell_backticks(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑥ 합성 경로 계약 — 대본을 굽는 체인이 한 벌인가")
    check_compose_chain(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑦ ADR 사슬 계약 — 갈음이 양쪽에 적혔는가")
    check_adr_chain(root, fails, notes)
    check_adr_links(root, fails, notes)
    check_archive_frontmatter(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑧ 게이트 배선 계약 — 검사기를 부르는 곳이 있는가")
    check_gate_wiring(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ⑨ 문서 ↔ 코드 계약 — 둘이 같은 말을 하는가")
    check_doc_commands(root, fails, notes)
    check_undocumented_decisions(root, fails, notes)
    check_published_episodes(root, fails, notes)
    check_p5_skill_pointer(root, fails, notes)
    check_p5_skill_wiring(root, fails, notes)
    print("\n".join(notes))
    if fails:
        print("\n❌ 하네스 계약 실패:")
        for f in fails:
            print(f"   - {f}")
        return 1
    print("\n✅ 하네스 계약 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
