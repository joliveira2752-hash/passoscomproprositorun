# Integrações futuras

## WhatsApp
Somente a estrutura existe: tabela `outbound_messages` (fila, inacessível pelo navegador).
Nenhum envio está implementado e a interface **não** sugere que mensagens por WhatsApp sejam
enviadas. Para ativar no futuro: provedor (ex.: WhatsApp Business Cloud API), credenciais em
Edge Function/secret do Supabase (nunca no frontend) e um processador da fila.

## Lembretes agendados
Dependem de `pg_cron` ou Supabase Scheduled Functions (documentado na Fase 4). Sem isso
ativado, a interface não promete lembretes.
