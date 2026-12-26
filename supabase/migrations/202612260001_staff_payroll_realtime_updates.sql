-- Enable row-level-security filtered live updates for the Staff & Payroll workspace.
-- Supabase Realtime still evaluates each subscriber's SELECT grants and RLS policies.
do $$
declare
  v_table text;
begin
  foreach v_table in array array[
    'ps_staff_directory',
    'ps_staff_attendance',
    'ps_staff_compensation',
    'ps_staff_work_sessions',
    'ps_staff_payroll',
    'ps_staff_weekly_payroll',
    'ps_payroll_payment_settings'
  ]
  loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end
$$;
