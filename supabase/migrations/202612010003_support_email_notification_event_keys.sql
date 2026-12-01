begin;
alter table public.ps_ticket_email_notifications
  add column if not exists event_key text;
update public.ps_ticket_email_notifications
set event_key=coalesce(message_id::text,ticket_id::text)
where event_key is null;
alter table public.ps_ticket_email_notifications
  alter column event_key set not null;
drop index if exists public.ps_ticket_email_notifications_dedupe;
create unique index if not exists ps_ticket_email_notifications_dedupe
  on public.ps_ticket_email_notifications(event_type,event_key,lower(recipient_email));
commit;