begin;

create table if not exists public.ps_ticket_email_notifications (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.ps_tickets(id) on delete cascade,
  message_id uuid null references public.ps_ticket_messages(id) on delete cascade,
  event_type text not null check (event_type in ('ticket_created','ticket_assigned','reply')),
  recipient_email text not null,
  provider_id text,
  status text not null default 'pending' check (status in ('pending','sent','failed')),
  error_message text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create unique index if not exists ps_ticket_email_notifications_dedupe
  on public.ps_ticket_email_notifications(event_type, coalesce(message_id,ticket_id), lower(recipient_email));
alter table public.ps_ticket_email_notifications enable row level security;
revoke all on public.ps_ticket_email_notifications from public, anon, authenticated;
grant all on public.ps_ticket_email_notifications to service_role;

create or replace function public.paysaathi_my_ticket_agent_names()
returns table(ticket_id uuid, agent_name text)
language sql
stable
security definer
set search_path=public,pg_temp
as $$
  select t.id,
         coalesce(nullif(trim(p.full_name),''),'PaySaathi Support Agent')
  from public.ps_tickets t
  join public.ps_profiles p on p.id=t.assigned_agent
  where t.user_id=auth.uid()
    and auth.uid() is not null
    and t.assigned_agent is not null
    and p.role='agent'
    and p.status='active';
$$;
revoke all on function public.paysaathi_my_ticket_agent_names() from public, anon;
grant execute on function public.paysaathi_my_ticket_agent_names() to authenticated;

commit;