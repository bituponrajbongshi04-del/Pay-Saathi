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
