-- Migration 0008 retired the server-side AI coach and dropped its conversation
-- tables. The Expo client keeps a coach screen that saves its on-device guidance
-- history, so the tables are restored here with the same shape, RLS, and grants
-- that 0001/0002 originally applied. Nothing in the native app reads them.

create table if not exists public.coach_conversations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null default 'Coach chat' check (char_length(title) between 1 and 120),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists coach_conversations_user_updated_idx
  on public.coach_conversations (user_id, updated_at desc);

create table if not exists public.coach_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.coach_conversations (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null check (role in ('user', 'assistant')),
  content text not null check (char_length(content) between 1 and 12000),
  created_at timestamptz not null default now()
);

create index if not exists coach_messages_conversation_idx
  on public.coach_messages (conversation_id, created_at);

alter table public.coach_conversations enable row level security;
alter table public.coach_messages enable row level security;

drop policy if exists "coach_conversations_own" on public.coach_conversations;
create policy "coach_conversations_own" on public.coach_conversations
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "coach_messages_own" on public.coach_messages;
create policy "coach_messages_own" on public.coach_messages
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

grant select, insert, update, delete on public.coach_conversations to authenticated;
grant select, insert, update, delete on public.coach_messages to authenticated;
