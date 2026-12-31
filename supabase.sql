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

-- Códigos de acesso de uso único (liberação automática)
create table public.codigos (
  id bigint generated always as identity primary key,
  codigo_hash text not null unique,
  tipo text not null default 'venda' check (tipo in ('venda','transferencia')),
  origem_email text,
  usado_por text,
  usado_em timestamptz,
  ativo boolean not null default true,
  criado_em timestamptz not null default now()
);
alter table public.codigos enable row level security;
grant all on public.codigos to service_role;

create table public.tentativas_codigo (
  email text primary key,
  falhas int not null default 0,
  bloqueado_ate timestamptz
);
alter table public.tentativas_codigo enable row level security;
grant all on public.tentativas_codigo to service_role;

insert into public.pastas (concurso, folder_id)
values ('geral', '1N1REqQJJUD2ybRHudk6MXMIYfkX9Ox_2')
on conflict (concurso) do update set folder_id = excluded.folder_id;

create or replace function public.resgatar_codigo(p_codigo text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower((select auth.jwt()->>'email'));
  v_hash text;
  v_codigo public.codigos%rowtype;
  v_tent public.tentativas_codigo%rowtype;
begin
  if v_email is null or not ((select auth.jwt()->'app_metadata'->'providers') ? 'google') then
    return 'sem_login_google';
  end if;
  if exists (select 1 from public.acessos where email = v_email and aprovado) then
    return 'ja_tem_acesso';
  end if;
  select * into v_tent from public.tentativas_codigo where email = v_email;
  if v_tent.bloqueado_ate is not null and v_tent.bloqueado_ate > now() then
    return 'bloqueado';
  end if;
  v_hash := encode(sha256(convert_to(regexp_replace(upper(p_codigo), '[^A-Z0-9]', '', 'g'), 'UTF8')), 'hex');
  select * into v_codigo from public.codigos
    where codigo_hash = v_hash and ativo and usado_por is null
    for update;
  if not found then
    insert into public.tentativas_codigo (email, falhas, bloqueado_ate)
    values (v_email, 1, null)
    on conflict (email) do update set
      falhas = public.tentativas_codigo.falhas + 1,
      bloqueado_ate = case when public.tentativas_codigo.falhas + 1 >= 5
        then now() + interval '1 hour' else public.tentativas_codigo.bloqueado_ate end;
    return 'codigo_invalido';
  end if;
  update public.codigos set usado_por = v_email, usado_em = now() where id = v_codigo.id;
  if v_codigo.tipo = 'transferencia' and v_codigo.origem_email is not null
     and v_codigo.origem_email <> v_email then
    update public.acessos set aprovado = false
      where email = v_codigo.origem_email and aprovado;
  end if;
  insert into public.acessos (email, concurso, aprovado)
  values (v_email, 'geral', true)
  on conflict (email, concurso) do update set aprovado = true, erro = null;
  delete from public.tentativas_codigo where email = v_email;
  return 'ok';
end;
$$;
revoke all on function public.resgatar_codigo(text) from public, anon;
grant execute on function public.resgatar_codigo(text) to authenticated;

create or replace function public.gerar_transferencia()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower((select auth.jwt()->>'email'));
  v_alfabeto text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_raw text := '';
  v_codigo text;
  i int;
begin
  if v_email is null or not exists (
    select 1 from public.acessos where email = v_email and aprovado) then
    raise exception 'sem acesso ativo';
  end if;
  update public.codigos set ativo = false
    where tipo = 'transferencia' and origem_email = v_email and usado_por is null;
  for i in 1..12 loop
    v_raw := v_raw || substr(v_alfabeto, 1 + floor(random() * length(v_alfabeto))::int, 1);
  end loop;
  v_codigo := substr(v_raw,1,4) || '-' || substr(v_raw,5,4) || '-' || substr(v_raw,9,4);
  insert into public.codigos (codigo_hash, tipo, origem_email)
  values (encode(sha256(convert_to(v_raw, 'UTF8')), 'hex'), 'transferencia', v_email);
  return v_codigo;
end;
$$;
revoke all on function public.gerar_transferencia() from public, anon;
grant execute on function public.gerar_transferencia() to authenticated;

-- Exclusão da própria conta pelo usuário logado
create or replace function public.excluir_conta()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower((select auth.jwt()->>'email'));
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then raise exception 'sem login'; end if;
  -- desaprova acessos (webhook revoga no Drive) e apaga dados do usuário
  update public.acessos set aprovado = false where email = v_email;
  delete from public.progresso where user_id = v_uid;
  delete from public.tentativas_codigo where email = v_email;
  delete from auth.users where id = v_uid;
end;
$$;
revoke all on function public.excluir_conta() from public, anon;
grant execute on function public.excluir_conta() to authenticated;
-- Níveis de acesso: 1=Materiais, 2=Materiais+Anki, 3=geral
alter table public.codigos add column if not exists nivel int not null default 1 check (nivel in (1,2,3));
alter table public.acessos add column if not exists nivel int not null default 3 check (nivel in (1,2,3));
-- quem já tinha acesso mantém tudo liberado (default 3 acima cobre as linhas existentes)

create or replace function public.resgatar_codigo(p_codigo text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower((select auth.jwt()->>'email'));
  v_hash text;
  v_codigo public.codigos%rowtype;
  v_tent public.tentativas_codigo%rowtype;
  v_nivel_atual int;
begin
  if v_email is null or not ((select auth.jwt()->'app_metadata'->'providers') ? 'google') then
    return 'sem_login_google';
  end if;
  select * into v_tent from public.tentativas_codigo where email = v_email;
  if v_tent.bloqueado_ate is not null and v_tent.bloqueado_ate > now() then
    return 'bloqueado';
  end if;
  v_hash := encode(sha256(convert_to(regexp_replace(upper(p_codigo), '[^A-Z0-9]', '', 'g'), 'UTF8')), 'hex');
  select * into v_codigo from public.codigos
    where codigo_hash = v_hash and ativo and usado_por is null
    for update;
  if not found then
    insert into public.tentativas_codigo (email, falhas, bloqueado_ate)
    values (v_email, 1, null)
    on conflict (email) do update set
      falhas = public.tentativas_codigo.falhas + 1,
      bloqueado_ate = case when public.tentativas_codigo.falhas + 1 >= 5
        then now() + interval '1 hour' else public.tentativas_codigo.bloqueado_ate end;
    return 'codigo_invalido';
  end if;
  select coalesce(max(nivel), 0) into v_nivel_atual
    from public.acessos where email = v_email and aprovado;
  if v_codigo.tipo = 'venda' and v_nivel_atual >= v_codigo.nivel then
    return 'ja_tem_acesso'; -- não consome o código
  end if;
  update public.codigos set usado_por = v_email, usado_em = now() where id = v_codigo.id;
  if v_codigo.tipo = 'transferencia' and v_codigo.origem_email is not null
     and v_codigo.origem_email <> v_email then
    update public.acessos set aprovado = false
      where email = v_codigo.origem_email and aprovado;
  end if;
  insert into public.acessos (email, concurso, aprovado, nivel)
  values (v_email, 'geral', true, v_codigo.nivel)
  on conflict (email, concurso) do update
    set aprovado = true, erro = null,
        nivel = greatest(public.acessos.nivel, excluded.nivel);
  delete from public.tentativas_codigo where email = v_email;
  return 'ok';
end;
$$;
revoke all on function public.resgatar_codigo(text) from public, anon;
grant execute on function public.resgatar_codigo(text) to authenticated;

create or replace function public.gerar_transferencia()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := lower((select auth.jwt()->>'email'));
  v_alfabeto text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_raw text := '';
  v_codigo text;
  v_nivel int;
  v_tam int;
  i int;
begin
  if v_email is null then raise exception 'sem acesso ativo'; end if;
  select max(nivel) into v_nivel from public.acessos where email = v_email and aprovado;
  if v_nivel is null then raise exception 'sem acesso ativo'; end if;
  update public.codigos set ativo = false
    where tipo = 'transferencia' and origem_email = v_email and usado_por is null;
  v_tam := case v_nivel when 1 then 12 when 2 then 14 else 16 end;
  for i in 1..v_tam loop
    v_raw := v_raw || substr(v_alfabeto, 1 + floor(random() * length(v_alfabeto))::int, 1);
  end loop;
  v_codigo := substr(v_raw,1,4) || '-' || substr(v_raw,5,4) || '-' || substr(v_raw,9,4)
    || case when v_tam > 12 then '-' || substr(v_raw,13) else '' end;
  insert into public.codigos (codigo_hash, tipo, origem_email, nivel)
  values (encode(sha256(convert_to(v_raw, 'UTF8')), 'hex'), 'transferencia', v_email, v_nivel);
  return v_codigo;
end;
$$;
revoke all on function public.gerar_transferencia() from public, anon;
grant execute on function public.gerar_transferencia() to authenticated;
