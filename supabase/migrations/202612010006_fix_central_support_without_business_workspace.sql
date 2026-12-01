-- Central PaySaathi customer support must work without an active business workspace.
-- Dashboard-created tickets and their messages are personal support records (tenant_id NULL).
drop policy if exists tenant_isolation_guard on public.ps_tickets;
drop policy if exists ps_support_ticket_customer_insert on public.ps_tickets;
drop policy if exists ticket_customer_insert on public.ps_tickets;
create policy ps_support_ticket_customer_insert on public.ps_tickets
for insert to authenticated
with check (
  user_id = auth.uid()
  and assigned_agent is null
  and status = 'open'
  and tenant_id is null
);
drop policy if exists tenant_isolation_guard on public.ps_ticket_messages;

-- Do not bind central support tickets/messages to a selected business tenant.
create or replace function public.ps_enforce_row_tenant()
returns trigger
language plpgsql
security definer
set search_path to 'public','pg_temp'
as $function$
declare active_tenant uuid;
begin
  if auth.uid() is null then return new; end if;
  if tg_table_name in ('ps_tickets','ps_ticket_messages') then
    if tg_op = 'INSERT' then
      new.tenant_id := null;
      return new;
    end if;
    if old.tenant_id is null and new.tenant_id is null then
      return new;
    end if;
  end if;
  active_tenant := public.ps_current_tenant_id();
  if active_tenant is null then
    raise exception 'No active business workspace is selected' using errcode='42501';
  end if;
  if tg_op = 'INSERT' then
    if new.tenant_id is null then
      new.tenant_id := active_tenant;
    elsif new.tenant_id <> active_tenant then
      raise exception 'Cross-business record creation is not allowed' using errcode='42501';
    end if;
  else
    if old.tenant_id is distinct from active_tenant
       or new.tenant_id is distinct from old.tenant_id then
      raise exception 'Cross-business record changes are not allowed' using errcode='42501';
    end if;
  end if;
  return new;
end;
$function$;
