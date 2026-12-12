-- ROXS RUNNER · el ranking en PostgreSQL (Amplify Gen 3)
-- La tabla guarda el mejor puntaje de cada persona. Dos funciones forman la API:
-- top_ranking() para leer y subir_puntaje() para escribir (rutas /rest/rpc/<nombre>).
-- Cada "aws amplifygen3 deploy" aplica este archivo una sola vez por entorno.
-- Una vez desplegado, NO lo edites: los cambios van en una migración nueva.

-- 1. La tabla: una fila por persona (id = el usuario que inició sesión)
create table public.ranking (
  id      text primary key default auth.uid()
          references auth."user"(id) on delete cascade,
  nombre  text not null check (char_length(nombre) between 1 and 20),
  puntaje integer not null check (puntaje between 0 and 100000),
  fecha   timestamptz not null default now()
);
create index ranking_puntaje_idx on public.ranking (puntaje desc);

-- 2. Seguridad por fila (RLS): cada persona ve solo su fila.
--    Nadie escribe directo en la tabla: solo a través de subir_puntaje().
alter table public.ranking enable row level security;
create policy "ranking_select_own" on public.ranking for select
  to authenticated using ((select auth.uid()) = id);
grant select on public.ranking to authenticated;

-- 3. "GET /ranking": el top 10, público, solo nombre y puntaje
create function public.top_ranking()
  returns table (nombre text, puntaje integer)
  language sql stable security definer set search_path = ''
as $$
  select r.nombre, r.puntaje
  from public.ranking r
  order by r.puntaje desc, r.fecha asc
  limit 10
$$;
revoke execute on function public.top_ranking() from public;
grant execute on function public.top_ranking() to anon, authenticated;

-- 4. "POST /ranking": guarda solo si es tu primer puntaje o superaste tu récord
create function public.subir_puntaje(p_puntaje integer, p_nombre text)
  returns table (nombre text, posicion integer, total integer, record boolean)
  language plpgsql security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_id     text := (select auth.uid());
  v_nombre text := coalesce(left(nullif(btrim(p_nombre), ''), 20), 'jugador');
  v_record boolean;
begin
  if v_id is null then
    raise exception 'Inicia sesión para subir tu puntaje' using errcode = '42501';
  end if;
  if p_puntaje is null or p_puntaje < 0 or p_puntaje > 100000 then
    raise exception 'Puntaje inválido' using errcode = '22023';
  end if;

  insert into public.ranking as r (id, nombre, puntaje)
  values (v_id, v_nombre, p_puntaje)
  on conflict (id) do update
    set nombre = excluded.nombre, puntaje = excluded.puntaje, fecha = now()
    where r.puntaje < excluded.puntaje;
  v_record := found;  -- false: no superaste tu récord y no cambió nada

  return query
    select r.nombre,
           (select count(*)::integer + 1 from public.ranking o where o.puntaje > r.puntaje),
           (select count(*)::integer from public.ranking),
           v_record
    from public.ranking r
    where r.id = v_id;
end
$$;
revoke execute on function public.subir_puntaje(integer, text) from public;
grant execute on function public.subir_puntaje(integer, text) to authenticated;
