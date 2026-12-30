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

-- Acesso aos materiais (rode só este bloco se a parte acima já foi executada)
create table public.pastas (concurso text primary key, folder_id text not null);
alter table public.pastas enable row level security;

create table public.acessos (
  id bigint generated always as identity primary key,
  email text not null,
  concurso text not null references public.pastas,
  aprovado boolean not null default false,
  sincronizado boolean not null default false,
  permission_id text,
  erro text,
  unique (email, concurso)
);
alter table public.acessos enable row level security;
create policy "ver o proprio" on public.acessos for select to authenticated
  using (email = lower((select auth.jwt()->>'email')));
create policy "pedir acesso" on public.acessos for insert to authenticated
  with check (
    email = lower((select auth.jwt()->>'email'))
    and (select auth.jwt()->'app_metadata'->'providers') ? 'google'
    and not aprovado and not sincronizado and permission_id is null and erro is null
  );
grant select, insert on public.acessos to authenticated;
grant all on public.acessos, public.pastas to service_role;
