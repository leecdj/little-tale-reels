-- 조종간 거울·승인함 — 제품 Supabase 표 여덟 (ADR-0746 D1 · 2026-10-28)
--
-- 🔴 이 파일은 **제안본**이다. 적용은 wonder-words-ai 레포가 자기 관례로 한다 — 2026-10-28 13:50 적용됨
--    (supabase/migrations/20261028140000_marketing_ops.sql · PR #1951). 이 레포는 DDL 을 돌리지 않는다(남의 레인 · 커밋 위생 3).
-- 🔴 그쪽에서 `supabase db push` 는 쓰지 않는다 — 원격 기록에 없는 옛 마이그레이션 11개가 다시 돌아 관리자 집계가 옛 판으로 간다.
--    파일 하나만 `db query -f` 로 돌리고 `migration repair` 로 기록한다(wonder-words-ai 세션 실측). 바꿀 게 생기면 같은 길로.
--
-- 꼴: 문서 본문은 jsonb 한 칸(`doc`)에 그대로 — 아티팩트 db 의 문서 꼴(P2 계획 Task 5 · P3 §3-9)을 바꾸지 않아
--     조종간 페이지의 순수 함수가 그대로 산다. 조회·필터 칸(slug · state · status · kind · at)만 열로 뺐다.
-- 권한: RLS 켬. `authenticated` 는 `public.is_admin()`(admin_dashboard.sql · SECURITY DEFINER)일 때만 읽고 쓴다.
--     스크립트(아침 시계 · 러너)는 service_role 키로 쓰므로 RLS 를 넘는다 — 그 키는 .env 에만 있고 어디에도 찍지 않는다.
-- 쓰는 쪽: scripts/supabase-mirror.py(거울·판정·계정·띠·사건) · scripts/supabase-approvals.py(승인·캡처 선점·닫기) · 2단계의 /admin 마케팅 탭.

-- ── 표 ──────────────────────────────────────────────────────────────────────
create table if not exists public.mkt_episodes (
  slug        text primary key,
  state       text,                                   -- 11단계 (설계서 §3-1) · 러너가 쓴다
  status      text,                                   -- 다섯 낱말 (계획·제작 중·예약·발행·삭제)
  doc         jsonb not null default '{}'::jsonb,     -- export-episodes.py 의 편 문서 그대로
  updated_at  timestamptz not null default now()
);

create table if not exists public.mkt_judgments (
  slug        text primary key,
  verdict     text,                                   -- 이김 · 짐 · 모름
  gate        text,                                   -- reach · follow · share · save
  doc         jsonb not null default '{}'::jsonb,     -- judge-episodes.py 의 판정 문서 그대로
  updated_at  timestamptz not null default now()
);

create table if not exists public.mkt_account (
  id          text primary key default 'snapshots',
  doc         jsonb not null default '{}'::jsonb,     -- {snapshots[], follow_attribution, ig_api_daily{}}
  updated_at  timestamptz not null default now()
);

create table if not exists public.mkt_proposals (
  slug        text primary key,
  status      text not null default 'pending',        -- pending · approved · skipped
  doc         jsonb not null default '{}'::jsonb,     -- proposal-pack.py 의 제안 문서 그대로
  updated_at  timestamptz not null default now()
);

create table if not exists public.mkt_approvals (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null,
  kind        text not null,                          -- script · pictures · final · redo-cut · skip
  cut         int,
  status      text not null default 'pending',        -- pending · running · done · failed
  note        text,
  at          timestamptz not null default now(),
  started_at  timestamptz,
  finished_at timestamptz,
  "by"        text,
  updated_at  timestamptz not null default now()
);

create table if not exists public.mkt_captures (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null,
  follows     int,
  visits      int,
  ret2        numeric,                                -- 유지 곡선 2초 % (null = 모름)
  ret5        numeric,
  ret15       numeric,
  status      text not null default 'pending',        -- pending · done · failed
  note        text,
  at          timestamptz not null default now(),
  finished_at timestamptz,
  "by"        text,
  updated_at  timestamptz not null default now()
);

create table if not exists public.mkt_strip (
  id           text primary key default 'today',
  alerts       jsonb not null default '[]'::jsonb,    -- [{level, html, meta}]
  generated_at timestamptz,
  "by"         text,
  updated_at   timestamptz not null default now()
);

create table if not exists public.mkt_events (
  day         date primary key,
  items       jsonb not null default '[]'::jsonb,     -- [{at, text, level}] · 하루 한 행에 모은다
  updated_at  timestamptz not null default now()
);

create index if not exists mkt_approvals_status_at on public.mkt_approvals (status, at);
create index if not exists mkt_captures_status_at  on public.mkt_captures  (status, at);
create index if not exists mkt_episodes_status     on public.mkt_episodes  (status);
create index if not exists mkt_proposals_status    on public.mkt_proposals (status);

-- ── updated_at 자동 갱신 (페이지가 쓸 때도 맞도록) ─────────────────────────
create or replace function public.mkt_touch() returns trigger
language plpgsql
set search_path = ''                                   -- 적용본(wonder-words-ai 20261028140000)과 같게 · search_path 고정
as $$
begin
  new.updated_at := now();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['mkt_episodes','mkt_judgments','mkt_account','mkt_proposals','mkt_approvals','mkt_captures','mkt_strip','mkt_events'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_touch', t);
    execute format('create trigger %I before update on public.%I for each row execute function public.mkt_touch()', t || '_touch', t);
  end loop;
end $$;

-- ── RLS — authenticated 는 is_admin() 일 때만 · service_role 은 넘는다 ───────
alter table public.mkt_episodes  enable row level security;
alter table public.mkt_judgments enable row level security;
alter table public.mkt_account   enable row level security;
alter table public.mkt_proposals enable row level security;
alter table public.mkt_approvals enable row level security;
alter table public.mkt_captures  enable row level security;
alter table public.mkt_strip     enable row level security;
alter table public.mkt_events    enable row level security;

drop policy if exists mkt_episodes_admin  on public.mkt_episodes;
create policy mkt_episodes_admin  on public.mkt_episodes  for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_judgments_admin on public.mkt_judgments;
create policy mkt_judgments_admin on public.mkt_judgments for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_account_admin   on public.mkt_account;
create policy mkt_account_admin   on public.mkt_account   for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_proposals_admin on public.mkt_proposals;
create policy mkt_proposals_admin on public.mkt_proposals for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_approvals_admin on public.mkt_approvals;
create policy mkt_approvals_admin on public.mkt_approvals for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_captures_admin  on public.mkt_captures;
create policy mkt_captures_admin  on public.mkt_captures  for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_strip_admin     on public.mkt_strip;
create policy mkt_strip_admin     on public.mkt_strip     for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists mkt_events_admin    on public.mkt_events;
create policy mkt_events_admin    on public.mkt_events    for all to authenticated using (public.is_admin()) with check (public.is_admin());

grant select, insert, update, delete on
  public.mkt_episodes, public.mkt_judgments, public.mkt_account, public.mkt_proposals,
  public.mkt_approvals, public.mkt_captures, public.mkt_strip, public.mkt_events
to authenticated;
-- anon·public 은 아무것도 못 한다 — 명시적으로 회수(적용본 실측: anon 읽기 401). authenticated 는 DML 만(TRUNCATE·REFERENCES·TRIGGER 회수).
-- service_role 은 RLS 를 넘으므로 정책이 필요 없다.
revoke all on
  public.mkt_episodes, public.mkt_judgments, public.mkt_account, public.mkt_proposals,
  public.mkt_approvals, public.mkt_captures, public.mkt_strip, public.mkt_events
from anon, public;
revoke truncate, references, trigger on
  public.mkt_episodes, public.mkt_judgments, public.mkt_account, public.mkt_proposals,
  public.mkt_approvals, public.mkt_captures, public.mkt_strip, public.mkt_events
from authenticated;

-- PostgREST 가 새 표를 바로 보게
notify pgrst, 'reload schema';
