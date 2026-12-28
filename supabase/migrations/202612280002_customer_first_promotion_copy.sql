-- Replace generic platform promotion copy with accurate retailer-facing wording.
update public.paysaathi_site_settings
set setting_value = to_jsonb('Everyday services for your shop, in one place.'::text),
    updated_at = now()
where setting_key = 'promo_headline';

update public.paysaathi_site_settings
set setting_value = to_jsonb('Explore the digital services enabled for your account, with a simple experience built for everyday business.'::text),
    updated_at = now()
where setting_key = 'promo_description';

update public.paysaathi_site_settings
set setting_value = to_jsonb('See available services'::text),
    updated_at = now()
where setting_key = 'promo_cta_text';
