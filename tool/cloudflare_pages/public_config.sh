# Configuração pública do cliente web. A chave publicável vai no JavaScript do
# site e só acessa o que a RLS permite. Nunca coloque aqui uma chave
# service_role ou sb_secret. Variáveis definidas no painel têm prioridade.
: "${SUPABASE_URL:=https://hrfsphtwslcjnpvcwdxl.supabase.co}"
: "${SUPABASE_ANON_KEY:=sb_publishable__C7YM-EoJQgqdduVFb0WTQ_53AXMEgp}"
export SUPABASE_URL SUPABASE_ANON_KEY
