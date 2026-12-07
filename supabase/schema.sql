-- Banca: o grupo de pessoas que vende junto. Quem cria passa o código de convite pros outros.
create table if not exists public.bancas (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (char_length(nome) between 1 and 60),
  codigo text not null unique,
  criado_por uuid not null default auth.uid() references auth.users on delete cascade,
  criado_em timestamptz not null default now()
);

create table if not exists public.banca_membros (
  banca_id uuid not null references public.bancas on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  email text,
  entrou_em timestamptz not null default now(),
  primary key (banca_id, user_id)
);

-- Pessoas, produtos, maquininhas, feiras e vendas. Cada um é uma linha, então duas pessoas
-- vendendo ao mesmo tempo não apagam o que a outra gravou. Nada é apagado de verdade:
-- o app marca "apagado" dentro de data.
create table if not exists public.registros (
  banca_id uuid not null references public.bancas on delete cascade,
  tipo text not null check (tipo in ('config', 'pessoa', 'produto', 'maquina', 'feira', 'venda')),
  id text not null check (char_length(id) between 1 and 40),
  feira_id text,
  data jsonb not null check (octet_length(data::text) < 100000),
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid default auth.uid(),
  primary key (banca_id, tipo, id)
);

create index if not exists registros_vendas_da_feira on public.registros (banca_id, feira_id) where tipo = 'venda';

-- Fica num schema que a API não expõe: só as regras de acesso usam.
create schema if not exists privado;
grant usage on schema privado to authenticated;

create or replace function privado.eh_membro(b uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.banca_membros m where m.banca_id = b and m.user_id = (select auth.uid()))
$$;

create or replace function public.registros_carimbo()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.atualizado_em := now();
  new.atualizado_por := (select auth.uid());
  return new;
end
$$;

drop trigger if exists registros_carimbo on public.registros;
create trigger registros_carimbo before insert or update on public.registros
  for each row execute function public.registros_carimbo();

create or replace function public.criar_banca(p_nome text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  nova uuid;
  cod text;
begin
  if (select auth.uid()) is null then raise exception 'precisa entrar'; end if;
  if char_length(trim(coalesce(p_nome, ''))) = 0 then raise exception 'nome_vazio'; end if;
  loop
    cod := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    exit when not exists (select 1 from public.bancas where codigo = cod);
  end loop;
  insert into public.bancas (nome, codigo, criado_por) values (left(trim(p_nome), 60), cod, (select auth.uid())) returning id into nova;
  insert into public.banca_membros (banca_id, user_id, email) values (nova, (select auth.uid()), (select auth.jwt() ->> 'email'));
  return nova;
end
$$;

create or replace function public.entrar_na_banca(p_codigo text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  b uuid;
begin
  if (select auth.uid()) is null then raise exception 'precisa entrar'; end if;
  select id into b from public.bancas where codigo = upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g'));
  if b is null then raise exception 'codigo_invalido'; end if;
  insert into public.banca_membros (banca_id, user_id, email) values (b, (select auth.uid()), (select auth.jwt() ->> 'email'))
    on conflict (banca_id, user_id) do nothing;
  return b;
end
$$;

revoke execute on function privado.eh_membro(uuid) from public, anon;
revoke execute on function public.criar_banca(text) from public, anon;
revoke execute on function public.entrar_na_banca(text) from public, anon;
grant execute on function privado.eh_membro(uuid) to authenticated;
grant execute on function public.criar_banca(text) to authenticated;
grant execute on function public.entrar_na_banca(text) to authenticated;

alter table public.bancas enable row level security;
alter table public.banca_membros enable row level security;
alter table public.registros enable row level security;

revoke all on table public.bancas, public.banca_membros, public.registros from anon, authenticated;
grant select, update on table public.bancas to authenticated;
grant select, delete on table public.banca_membros to authenticated;
grant select, insert, update on table public.registros to authenticated;

drop policy if exists "membros veem a banca" on public.bancas;
drop policy if exists "membros renomeiam a banca" on public.bancas;
drop policy if exists "membros veem quem participa" on public.banca_membros;
drop policy if exists "cada um sai quando quiser" on public.banca_membros;
drop policy if exists "membros leem" on public.registros;
drop policy if exists "membros gravam" on public.registros;
drop policy if exists "membros alteram" on public.registros;

create policy "membros veem a banca" on public.bancas
  for select to authenticated using (privado.eh_membro(id));
create policy "membros renomeiam a banca" on public.bancas
  for update to authenticated using (privado.eh_membro(id)) with check (privado.eh_membro(id));
create policy "membros veem quem participa" on public.banca_membros
  for select to authenticated using (privado.eh_membro(banca_id));
create policy "cada um sai quando quiser" on public.banca_membros
  for delete to authenticated using (user_id = (select auth.uid()));
create policy "membros leem" on public.registros
  for select to authenticated using (privado.eh_membro(banca_id));
create policy "membros gravam" on public.registros
  for insert to authenticated with check (privado.eh_membro(banca_id));
create policy "membros alteram" on public.registros
  for update to authenticated using (privado.eh_membro(banca_id)) with check (privado.eh_membro(banca_id));

drop function if exists public.eh_membro(uuid);

-- Vendas aparecem na hora no celular de todo mundo da banca.
do $$
begin
  alter publication supabase_realtime add table public.registros;
exception when duplicate_object then null;
end
$$;

-- Usada pelo workflow que evita a pausa do plano gratuito: faz uma consulta real no banco sem expor dados.
create or replace function public.keepalive()
returns integer
language sql
security invoker
set search_path = ''
as $$ select 1 $$;

revoke execute on function public.keepalive() from public, authenticated;
grant execute on function public.keepalive() to anon;
