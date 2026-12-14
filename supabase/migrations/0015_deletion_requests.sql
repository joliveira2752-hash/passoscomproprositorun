-- Tratamento dos pedidos de exclusão de conta (LGPD) por quem tem members.manage.
create or replace function public.list_deletion_requests(p_status text default 'open')
returns table (id uuid, user_id uuid, full_name text, member_role text, reason text, status text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_permission('members.manage');
  return query
    select d.id, d.user_id, p.full_name, p.role, d.reason, d.status, d.created_at
    from public.account_deletion_requests d join public.profiles p on p.id = d.user_id
    where (p_status = 'open' and d.status in ('open', 'processing')) or (p_status <> 'open' and d.status = p_status)
    order by d.created_at;
end;
$$;

-- 'complete' apaga a conta e os dados pessoais (cascata); 'reject' só encerra o pedido com aviso.
create or replace function public.process_deletion_request(p_id uuid, p_action text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_req record;
  v_role text;
begin
  perform public.require_permission('members.manage');
  select * into v_req from public.account_deletion_requests where id = p_id and status in ('open', 'processing') for update;
  if not found then
    raise exception 'Pedido não encontrado ou já tratado.' using errcode = 'P0001';
  end if;
  if p_action = 'reject' then
    if char_length(btrim(coalesce(p_note, ''))) < 3 then
      raise exception 'Informe o motivo da recusa.' using errcode = 'P0001';
    end if;
    update public.account_deletion_requests set status = 'rejected', processed_by = auth.uid(), processed_at = now() where id = p_id;
    perform public.notify_user(v_req.user_id, 'general', 'Pedido de exclusão não atendido', left(p_note, 900), null);
    perform public.log_admin_action('deletion_rejected', 'profile', v_req.user_id, '{}'::jsonb);
  elsif p_action = 'complete' then
    select role into v_role from public.profiles where id = v_req.user_id;
    if v_role = 'owner' then
      raise exception 'O dono não pode ser excluído. Transfira a titularidade antes.' using errcode = 'P0001';
    end if;
    if v_role = 'admin' and not public.has_role('owner') then
      raise exception 'Só o dono pode excluir um administrador.' using errcode = 'P0001';
    end if;
    if v_req.user_id = auth.uid() then
      raise exception 'Você não pode tratar o seu próprio pedido.' using errcode = 'P0001';
    end if;
    perform public.log_admin_action('account_deleted', 'profile', v_req.user_id, '{}'::jsonb);
    delete from auth.users where id = v_req.user_id;
  else
    raise exception 'Ação inválida.' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.list_deletion_requests(text)            from public, anon, authenticated;
revoke execute on function public.process_deletion_request(uuid, text, text) from public, anon, authenticated;
grant execute on function public.list_deletion_requests(text)            to authenticated;
grant execute on function public.process_deletion_request(uuid, text, text) to authenticated;
