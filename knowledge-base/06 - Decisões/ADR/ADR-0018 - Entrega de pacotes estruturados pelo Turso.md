---
tipo: adr
area: entrega de conteúdo e armazenamento
status: ACEITO COM ROLLOUT PENDENTE
classificacao: PARCIAL
fonte_codigo:
  - lib/core/backend/content_delivery_repository.dart
  - supabase/functions/turso-packages/
  - supabase/migrations/20261201160000_turso_package_provider.sql
  - supabase/migrations/20261202002736_turso_package_write_limits.sql
  - turso/migrations/0001_content_packages.sql
confianca: média
atualizado: 2026-12-01
---

# ADR-0018 — Entrega de pacotes estruturados pelo Turso

- **Status:** arquitetura aceita; Turso provisionado; migrations Supabase e deploy da Edge Function pendentes
- **Data:** 2026-12-01
- **Responsáveis:** responsável pelo projeto, por solicitação explícita

## Contexto

Provas já são convertidas em JSON gzip e podem ser baixadas para uso offline.
O PDF original permanece no aparelho de quem importa e não deve ser hospedado
nem redistribuído. Supabase segue como fonte de verdade de Auth, catálogo,
autoria, visibilidade, versões e metadados. O pedido é aliviar armazenamento
dos pacotes sem tornar a autorização dependente de um segundo banco.

Turso Cloud anuncia plano Free com 5 GB de armazenamento, 500 milhões de rows
read e 10 milhões de rows written por mês, sem cartão. Excedentes e cobrança
dependem do plano/configuração; as cotas podem bloquear operações se forem
atingidas. Em consulta somente de leitura em 2026-12-01, a CLI da conta usada
mostrou plano `starter`, overages desabilitados, 5 GB de storage, 500 milhões
de rows read, 10 milhões de rows written e uso atual de 16 kB / menos de 0,1M
de leituras e escritas. O site de preços chama a faixa gratuita de `Free`,
enquanto a CLI e a documentação de uso usam `Starter`; conferir a fatura do
painel antes de assumir preço nominal. A documentação atual classifica
**Turso Database on Turso Cloud** como opt-in beta; a classificação é do
produto Cloud, não da maturidade do engine. Esta decisão mantém libSQL estável
até revisão explícita. O anúncio de aquisição pela Supabase (2026-10-02) diz
que a plataforma Turso continua operando; não há indicação de migração
obrigatória para o projeto.
Fontes: [preços Turso](https://turso.tech/pricing),
[uso e cobrança Turso](https://docs.turso.tech/help/usage-and-billing) e
[status de recursos Turso](https://docs.turso.tech/feature-status), além do
[anúncio da aquisição](https://turso.tech/blog/turso-is-joining-supabase).

## Decisão

- Guardar somente `questions.json.gz` e `manifest.json.gz` em BLOBs no Turso;
  máximo de 4 MiB comprimidos e 16 MiB descompactados.
- Manter `content_files` no Supabase como metadados imutáveis e autoridade de
  visibilidade. O app acessa os bytes exclusivamente por
  `supabase/functions/turso-packages`.
- Para upload, a Edge Function valida a sessão via Supabase Auth, autoria da
  prova, vínculo da versão, formato JSON/gzip, SHA-256 e limites. Primeiro
  reserva atomicamente uma linha `pending` e contabiliza a quota no Postgres;
  grava o BLOB no Turso e então marca o metadado como `ready`. O
  `SUPABASE_SERVICE_ROLE_KEY` fica apenas no servidor. A migration revoga
  INSERT direto de clientes em `content_files`.
- Para download, a Edge Function primeiro consulta `content_files` com o JWT
  do chamador; para visitante usa identidade anon. Só consulta o BLOB se a RLS
  retornar metadados visíveis. A função confere que bytes retornados ainda
  correspondem ao hash e aos tamanhos registrados.
- `TURSO_DATABASE_URL` é o endpoint HTTPS da API, obtido com
  `turso db show <database> --http-url`; a URL `libsql://` de `--url` não serve
  para o handler, que usa `/v2/pipeline`. `TURSO_DATABASE_URL` e
  `TURSO_AUTH_TOKEN` são secrets do ambiente Edge, assim como a chave
  service-role já disponível no ambiente; nenhuma delas é variável Flutter nem
  conteúdo de log. A função executa SQL com bind parameters e CORS limitado ao
  site oficial e localhost de desenvolvimento.
- Pacotes existentes em Supabase Storage continuam legíveis. Novos uploads
  falham explicitamente se o Turso não estiver configurado; não há fallback
  silencioso para outro armazenamento.
- PDFs e respostas/gabaritos privados não fazem parte do BLOB.

## Alternativas

- **Manter todos os pacotes no Supabase Storage:** menos infraestrutura e já
  mantém leitura existente, mas não libera a cota de arquivos usada por novos
  pacotes.
- **Guardar BLOBs no Postgres Supabase:** simplifica transação/autorização, mas
  consome justamente a cota de banco que motivou a investigação.
- **Acessar Turso diretamente pelo Flutter:** rejeitado porque exporia token
  privilegiado e separaria autorização da RLS.
- **Usar o engine Turso em beta opt-in:** adiado; libSQL oferece caminho de
  operação mais maduro sem depender do recurso beta.

## Consequências e riscos

- O sistema opera dois bancos: Postgres controla autorização/metadados e Turso
  armazena bytes imutáveis. Uma falha entre a escrita Turso e o registro
  Postgres pode deixar BLOB órfão; a publicação mantém questões relacionais
  como caminho de recuperação.
- Remoção de metadados por cascata de conta não apaga automaticamente bytes no
  Turso. Limpeza auditável é requisito antes de habilitar exclusão de usuários.
- O limite de 4 MiB mantém a requisição JSON/base64 abaixo do teto configurado
  da função e limita exposição a payloads grandes. A compressão é validada
  descompactando sob limite.
- O plano atual observado pela CLI tem overages desabilitados; ao atingir quota,
  a documentação Turso diz que queries passam a falhar com `BLOCKED`. Isso
  limita cobrança automática, mas transforma o limite em indisponibilidade.
  A quota de escrita local (1 GiB comprimido cumulativo) é menor que os 5 GB
  anunciados para o plano, mas mede payload, não o espaço real de páginas,
  índices e metadados do banco.
- `turso db show` indica que a proteção contra exclusão da base está desativada.
  Ativá-la e conferir o contador de locations no painel antes de habilitar
  publicação; a CLI relata 2/3 locations usadas, embora a única base listada
  mostre uma instância em `aws-sa-east-1`.
- O RLS do Supabase continua sendo necessário e foi testado localmente. O
  smoke test real do Turso não valida ainda o fluxo completo da Edge Function;
  deploy, monitoramento e proteção contra invocações anônimas de alto volume
  seguem pendentes. `verify_jwt=false` é necessário neste endpoint misto para
  permitir download público; o rate limit por usuário só atua após uma
  invocação e validação Auth, portanto não limita o custo de invocações.

## Rollout e reversão

1. [x] Criar `prova-social-content` em `aws-sa-east-1` (São Paulo), usando
   libSQL estável.
2. [x] Aplicar `turso/migrations/0001_content_packages.sql` e verificar tabela
   e índice.
3. [x] Criar token limitado a `content_packages:data_read` e
   `content_packages:data_add`, com expiração em 90 dias; salvar localmente em
   `supabase/functions/.env` (modo `600`, ignorado pelo Git) e cadastrar
   `TURSO_DATABASE_URL`/`TURSO_AUTH_TOKEN` no projeto Supabase vinculado.
4. [x] Confirmar que `content_files` não contém linhas do provedor removido.
5. [x] Recuperar e revisar as cinco migrations aplicadas que estavam ausentes
   do checkout. Os arquivos locais agora usam as versões remotas
   (`20261201131658` a `20261201131729`), o histórico do CLI está alinhado e o
   SQL da última migration foi comparado byte a byte.
6. [ ] Aplicar `20261201160000_turso_package_provider.sql` e
   `20261202002736_turso_package_write_limits.sql`. A listagem remota de
   migrations em 2026-12-01 mostra ambas pendentes; nenhuma foi aplicada.
7. [ ] Deployar `turso-packages` com `verify_jwt = false`: a função faz
   validação própria de sessão para upload e usa RLS para toda leitura.
8. [ ] Antes de abrir acesso, decidir proteção upstream contra invocações
   públicas e manter downloads públicos para visitantes; considerar separar
   uploads autenticados e downloads públicos em funções diferentes.
9. [ ] Smoke-testar o fluxo Edge completo antes de liberar publicação.

Até concluir os passos pendentes, a função não está publicada e novos uploads
Turso pelo app não estão habilitados; leituras legadas em Supabase Storage
permanecem funcionando.

## Implementação local e validação

Implementação local: chamada Flutter via Functions, handler Edge, schema Turso,
migration Postgres e testes automatizados com serviços upstream simulados.
Os dez testes Node da função e `bash scripts/local_db_test.sh` passaram,
incluindo quotas, privilégios e reserva concorrente. O endpoint HTTPS real do
Turso passou um teste de inserção/leitura de BLOB; a linha temporária foi
removida. A CLI confirma o plano `starter`, overages desabilitados, 16 kB de
storage e zero linhas/bytes na tabela `content_packages`. O projeto Supabase
`Prova Social` está ativo no plano Free, banco com 13 MB, zero metadados Turso e
zero Edge Functions implantadas. A organização já usa seus dois projetos
gratuitos. A lista remota mostra `20261201160000` e `20261202002736` pendentes;
nenhuma migration foi aplicada e nenhuma função foi publicada.

O banco e o schema Turso foram provisionados, os secrets cadastrados e um
smoke test real de escrita/leitura HTTPS foi concluído; o BLOB temporário foi
removido. A Edge Function ainda não foi publicada. Nenhum token é versionado
ou incluído nesta nota.

Em 2026-12-01, um teste de capacidade temporário inseriu 32 BLOBs de 4 MiB
(128 MiB), leu um BLOB completo via CLI e removeu todas as linhas; a consulta
final confirmou zero linhas/bytes. Os BLOBs eram `zeroblob`, então o teste mede
somente a camada de armazenamento, não JSON/gzip nem o fluxo da Edge Function.
O volume ficou limitado a cerca de 2,5% da cota atual de 5 GB; não foi um teste
de saturação do plano.
