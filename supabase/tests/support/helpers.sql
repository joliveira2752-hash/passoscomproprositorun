create schema tests;
grant usage on schema tests to anon, authenticated;

create table tests.users (label text primary key, id uuid not null);
grant select on tests.users to anon, authenticated;

create function tests.uid(p_label text) returns uuid language sql stable as $$
  select id from tests.users where label = p_label
$$;

create function tests.login(p_label text) returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims',
    json_build_object('sub', tests.uid(p_label), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;

create function tests.login_anon() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
end $$;

create function tests.logout() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end $$;

create function tests.ok(p_cond boolean, p_msg text) returns void language plpgsql as $$
begin
  if p_cond is distinct from true then
    raise exception 'FALHOU: %', p_msg;
  end if;
  raise notice 'ok - %', p_msg;
end $$;

-- Executa o SQL e exige erro (opcionalmente com SQLSTATE específico).
create function tests.throws(p_sql text, p_msg text, p_errcode text default null) returns void language plpgsql as $$
declare v_state text;
begin
  begin
    execute p_sql;
  exception when others then
    v_state := sqlstate;
    if p_errcode is not null and v_state <> p_errcode then
      raise exception 'FALHOU: % (esperado erro %, veio % — %)', p_msg, p_errcode, v_state, sqlerrm;
    end if;
    raise notice 'ok - % [%]', p_msg, v_state;
    return;
  end;
  raise exception 'FALHOU: % (o comando deveria ter sido bloqueado)', p_msg;
end $$;

-- Executa o SQL e exige um número exato de linhas afetadas.
create function tests.affects(p_sql text, p_expected integer, p_msg text) returns void language plpgsql as $$
declare v_rows integer;
begin
  execute p_sql;
  get diagnostics v_rows = row_count;
  if v_rows <> p_expected then
    raise exception 'FALHOU: % (esperado % linha(s), afetou %)', p_msg, p_expected, v_rows;
  end if;
  raise notice 'ok - %', p_msg;
end $$;

create function tests.count(p_sql text) returns bigint language plpgsql as $$
declare v bigint;
begin
  execute 'select count(*) from (' || p_sql || ') q' into v;
  return v;
end $$;

grant execute on all functions in schema tests to anon, authenticated;

