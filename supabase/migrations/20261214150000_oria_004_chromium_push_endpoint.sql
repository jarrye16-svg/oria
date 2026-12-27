-- Chromium can issue subscriptions through Google's legacy staging endpoint.
create or replace function private.push_endpoint_allowed(endpoint text)
returns boolean language sql immutable set search_path = ''
as $$
  select length(endpoint) between 20 and 2048 and (
    endpoint ~ '^https://(fcm[.]googleapis[.]com|updates[.]push[.]services[.]mozilla[.]com|web[.]push[.]apple[.]com|[a-z0-9-]+[.]push[.]apple[.]com|[a-z0-9-]+[.]notify[.]windows[.]com)/[^[:space:]#]+$'
    or endpoint ~ '^https://jmt17[.]google[.]com/fcm/send/[A-Za-z0-9_:-]+$'
  );
$$;
