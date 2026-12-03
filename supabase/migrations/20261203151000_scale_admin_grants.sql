-- The admin role (service_role, used only by supabase/register_scale.py on the Mac) registers scales.
-- Phones and scales never get table rights: they use the functions in 20261203150000_scale_link.sql.
grant select, insert, update, delete on table public.scales, public.scale_claims to service_role;
