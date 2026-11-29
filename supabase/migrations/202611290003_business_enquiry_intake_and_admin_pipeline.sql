-- Business enquiry intake with anonymous insert only and platform-admin RPC management.
create table if not exists public.ps_business_enquiries (
 id uuid primary key default gen_random_uuid(),
 business_name text not null,
 contact_name text,
 email text not null,
 phone text,
 business_type text not null,
 customer_count integer,
 team_size integer,
 services text,
 domain_status text,
 message text,
 status text not null default 'new' check(status in ('new','contacted','qualified','closed')),
 internal_notes text,
 source text not null default 'business-page',
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 updated_by uuid references auth.users(id)
);
alter table public.ps_business_enquiries enable row level security;
revoke all on public.ps_business_enquiries from public, anon, authenticated;
grant insert (business_name,contact_name,email,phone,business_type,customer_count,team_size,services,domain_status,message,source)
 on public.ps_business_enquiries to anon,authenticated;
-- No direct read or update access is granted to browser roles; admin RPCs handle those actions.
drop policy if exists "Public can submit valid business enquiries" on public.ps_business_enquiries;
create policy "Public can submit valid business enquiries"
 on public.ps_business_enquiries for insert to anon,authenticated
 with check (
  length(trim(business_name)) between 2 and 100
  and length(trim(business_type)) between 2 and 100
  and length(trim(email)) between 5 and 254
  and email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'
  and (phone is null or length(phone)<=30)
  and (customer_count is null or customer_count between 0 and 10000000)
  and (team_size is null or team_size between 1 and 10000)
  and length(coalesce(services,''))<=300
  and length(coalesce(domain_status,''))<=100
  and length(coalesce(message,''))<=2000
  and source='business-page'
 );
create or replace function public.ps_platform_list_business_enquiries()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v jsonb;
begin
 if auth.uid() is null or not public.is_paysaathi_admin() then
  raise exception 'Platform administrator access required' using errcode='42501';
 end if;
 select coalesce(jsonb_agg(to_jsonb(e) order by e.created_at desc),'[]'::jsonb) into v
 from public.ps_business_enquiries e;
 return v;
end; $$;
create or replace function public.ps_platform_update_business_enquiry(
 p_id uuid,p_status text,p_internal_notes text default null
) returns boolean language plpgsql security definer set search_path=''
as $$
declare v_status text:=lower(trim(coalesce(p_status,'')));
begin
 if auth.uid() is null or not public.is_paysaathi_admin() then
  raise exception 'Platform administrator access required' using errcode='42501';
 end if;
 if v_status not in ('new','contacted','qualified','closed') then
  raise exception 'Invalid enquiry status' using errcode='22023';
 end if;
 if length(coalesce(p_internal_notes,''))>2000 then
  raise exception 'Internal notes are too long' using errcode='22023';
 end if;
 update public.ps_business_enquiries set status=v_status,
  internal_notes=nullif(trim(p_internal_notes),''),
  updated_at=now(),updated_by=auth.uid() where id=p_id;
 if not found then raise exception 'Business enquiry not found' using errcode='P0002'; end if;
 return true;
end; $$;
revoke all on function public.ps_platform_list_business_enquiries() from public,anon;
revoke all on function public.ps_platform_update_business_enquiry(uuid,text,text) from public,anon;
grant execute on function public.ps_platform_list_business_enquiries() to authenticated;
grant execute on function public.ps_platform_update_business_enquiry(uuid,text,text) to authenticated;
