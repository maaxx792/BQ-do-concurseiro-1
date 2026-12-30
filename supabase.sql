create table public.progresso (
  user_id uuid primary key references auth.users(id) on delete cascade,
  dados jsonb not null default '{}' check (pg_column_size(dados) < 500000),
  atualizado_em timestamptz not null default now()
);
alter table public.progresso enable row level security;
create policy "proprio progresso" on public.progresso
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
grant select, insert, update on public.progresso to authenticated;
