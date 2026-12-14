-- Fase 8: LGPD — exportar os próprios dados e pedir exclusão da conta.
create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'exported_at', now(),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = v_me),
    'activities', coalesce((select jsonb_agg(to_jsonb(a) order by a.activity_date) from public.activities a where a.member_id = v_me), '[]'::jsonb),
    'attendance', coalesce((select jsonb_agg(to_jsonb(e)) from public.event_attendance e where e.member_id = v_me), '[]'::jsonb),
    'achievements', coalesce((select jsonb_agg(to_jsonb(m)) from public.member_achievements m where m.member_id = v_me), '[]'::jsonb),
    'deletion_requests', coalesce((select jsonb_agg(to_jsonb(d)) from public.account_deletion_requests d where d.user_id = v_me), '[]'::jsonb)
  );
end;
$$;

create or replace function public.request_account_deletion(p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  if exists (select 1 from public.account_deletion_requests where user_id = v_me and status in ('open', 'processing')) then
    raise exception 'Você já tem um pedido de exclusão em andamento.' using errcode = 'P0001';
  end if;
  insert into public.account_deletion_requests (user_id, reason) values (v_me, nullif(btrim(p_reason), ''));
  perform public.notify_permission_holders('members.manage', 'general', 'Pedido de exclusão de conta',
    'Um integrante pediu a exclusão da conta e dos dados.', '/admin/membros');
end;
$$;

revoke execute on function public.export_my_data()                   from public, anon, authenticated;
revoke execute on function public.request_account_deletion(text)     from public, anon, authenticated;
grant execute on function public.export_my_data()                    to authenticated;
grant execute on function public.request_account_deletion(text)     to authenticated;
