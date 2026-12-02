---
tipo: area
area: persistência e dados
status: PARCIAL
classificacao: REFATORAR
nivel: {correcao: 4, testes: 3, acoplamento: 2, clareza: 3, seguranca: 4, robustez: 3, aderencia: 2, portabilidade: 4}
fonte_codigo: [lib/core/backend/, supabase/migrations/, supabase/, scripts/]
sha: 05a8fc1aab92d43f58ad7da8b24e710f9874d281
confianca: alta
atualizado: 2026-12-02
---

# Inventário de persistência e contratos de dados (medido)

Este é o mapa do que **existe** entre app, disco e banco. [[Dados e Segurança]]
ficou como inventário de 42 linhas e nunca foi preenchido; esta nota o substitui
como insumo de engenharia. Não é auditoria de segurança e não afirma nada sobre o
Supabase remoto.

## 1. As trilhas de SQL — baseline de 2026-11-08

| Trilha | Arquivos | Tabelas | Policies | Aplicada por |
|---|---|---:|---:|---|
| Migrations versionadas | `supabase/migrations/*.sql` (11 na data da baseline) | 17 | 47 | `scripts/local_db_test.sh` |
| SQL histórico congelado | `docs/historico/sql/*.sql` (3) | — | — | ninguém; só evidência |
| Testes de banco | `supabase/tests/*.sql` (4) | — | — | aplicados sobre as migrations |

Em 2026-11-08, o SQL social e o de pacotes foram promovidos a migrations
(`202611070001_social_graph.sql` e `202611070002_content_delivery.sql`) e o
script local passou a aplicá-los, com `supabase/tests/social_schema.sql`. Os
arquivos originais ficaram congelados em `docs/historico/sql/`. O schema agora é
reproduzível a partir do repositório; **nenhuma migration foi aplicada no
projeto Supabase remoto**. O CI ainda não executa `scripts/local_db_test.sh`.

### Consequência medida no cliente

Tabelas que o Dart lê/grava e que agora são criadas por migration:

| Tabela | Uso no cliente | Migration |
|---|---|---|
| `topics` | `question_discussion_repository.dart:132` | `202611070001_social_graph.sql` |
| `topic_follows` | `question_discussion_repository.dart:97,118,123` | `202611070001_social_graph.sql` |
| `question_comments` | `question_discussion_repository.dart:41,78` | `202611070001_social_graph.sql` |
| `content_files` | `content_delivery_repository.dart:53,98,108` | `202611070002_content_delivery.sql` |

`media_assets` e `exam_media` são criadas por
`20261101002428_exam_media_publication.sql`; `docs/historico/sql/digitalization_v1.sql:2,17`
é apenas a versão histórica das mesmas tabelas.

Migradas e nunca usadas pelo app: `exam_topics`, `collections`,
`collection_exams`, `profile_follows`, `comment_votes`.

## 2. O schema atual vs o produto alvo (revalidado em 2026-12-02)

Estado descrito pelas migrations locais e pelos testes do banco local. O estado
do projeto Supabase remoto continua não verificado.

| Necessidade do produto | Estado no schema | Evidência |
|---|---|---|
| Questão discursiva (sem alternativas) | **Suportada pelas migrations locais** | `question_type = 'discursive'`; publicação não exige `correct_index`; ver `20261110220000_content_versioning_and_discursive.sql` e `20261202012326_discursive_attempt_review_and_question_kind.sql`. |
| Tipo da questão | **Existe como `question_type`** | Banco distingue `objective`/`discursive`; o parser local usa `QuestionFormat` e o domínio traduz para `QuestionType`. |
| Versão do conteúdo resolvido | **Parcialmente implementada** | `exam_versions`, `exams.current_version_id` e `attempts.exam_version_id` existem nas migrations; a entrega idempotente grava a versão. Revisão/edição posterior de prova não está disponível. |
| Procedência oficial/comunitária | **Existe e é preservada** | `exams.source_type` e o contrato de publicação distinguem `official`, `community` e `unverified`; ainda requer confirmação do banco remoto. |
| Máquina de estados de publicação | **Existe no schema** | `exams.status` e `is_public`; migrations locais removem escrita direta em `questions` após publicação. |
| Gabarito separado do enunciado | **Existe no servidor** | `private.question_keys` e leitura via RPC; o pacote público não deve incluir metadados de correção. |

O estado antigo acima foi superado pela migration de discursivas. A migration
de revisão idempotente e tipo de questão foi validada em banco local, não no
remoto. A UI ainda não recebe nem persiste resposta textual discursiva: os
rascunhos e a entrega atual usam índices inteiros. Portanto, publicação de
discursivas existe no contrato, mas resolução discursiva completa ainda não.

## 3. Contratos de leitura/escrita (cliente × banco)

Select canônico do catálogo, em `exam_repository.dart`:

```
id,title,description,category,source_name,source_type,source_url,year,
duration_minutes,attempts_count,created_at,
profiles!exams_author_id_fkey(display_name),
questions(id,exam_id,position,topic,statement,options,question_type,created_at),
exam_media(asset_id,question_position,role,alt_text,
           media_assets(id,object_key,mime_type,sha256))
```

- O `select` de `questions` **não traz gabarito** — correto, o gabarito mora em
  `private.question_keys` (`202609210001_core.sql:52-55`) e volta por RPC.
- Nem `position` nem as colunas acima têm contrato em Dart: são strings literais
  repetidas em 4 chamadas do repositório. Um rename de coluna quebra o app sem
  que o analyzer perceba.

RPCs efetivamente chamadas pelo Dart:

| RPC | Chamada | Definida em |
|---|---|---|
| `submit_exam_attempt` | `attempt_repository.dart` | `20261202012326_discursive_attempt_review_and_question_kind.sql` (assinatura idempotente de cinco argumentos) |
| `publish_exam` | `exam_publication_service.dart` | `20261201013523_scale_safety_and_index_cleanup.sql` |
| `publish_exam_with_source_url` | `exam_publication_service.dart:103,135` | `20261009120000_publish_exam_source_url.sql:4` |
| `publish_exam_with_media` | `exam_publication_service.dart:120` | `20261101002428_exam_media_publication.sql:98` |
| `publish_exam_with_metadata` | `exam_publication_service.dart` | `20261201131658_fix_metadata_publication_media.sql` |

Parâmetros de entrega: `p_exam_id`, `p_answers`, `p_review_question_ids`,
`p_duration_seconds`, `p_client_attempt_id`. Questões discursivas são omitidas
da pontuação objetiva; `expected_answer`, `rubric` e `explanation` são devolvidos
na revisão autenticada após a entrega, não no catálogo ou pacote público.
Os três `publish_exam*` coexistem como variações com assinatura diferente — o
servico escolhe qual chamar por condições de runtime
(`exam_publication_service.dart:99-137`).

## 4. Persistência local (o que está no aparelho)

| Chave / arquivo | Onde | Conteúdo | Formato |
|---|---|---|---|
| `attempt_draft_v1_$examId` | `attempt_draft_store.dart:72` | answers, review, current, elapsedSeconds, clientAttemptId | JSON em `SharedPreferences` (`:78-87`) |
| `attempt_sync_queue_v1` | `attempt_sync_service.dart:58` | fila de entregas com `clientAttemptId` | JSON único, regravado por inteiro |
| `private_exams_v1` | `local_exam_store.dart:172` | provas locais completas + `importedDocument` | JSON; espelho em `private_exams_v1_backup` (`:197`) |
| `private_exams_v1.json` (+ `.bak`, `.tmp`) | `local_exam_payload_store_io.dart:10-12` | payload grande fora das prefs | escrita com backup temporário em `path_provider` |
| `focus_timer_settings_v1` | `focus_timer_settings.dart:24` | timer total/por questão com limites 5–480 min, 15–600 s | JSON |
| `search_recent_queries_v1` | `search_page.dart:191` | histórico de buscas | JSON |

- Respostas persistidas são índices objetivos em `Map<String,int>` por
  `questionId` (`attempt_draft_store.dart`); questões discursivas ainda não têm
  armazenamento de resposta textual nem contrato de sincronização.
- O gabarito local fica **dentro** do mesmo JSON do enunciado:
  `local_exam_store.dart` serializa `{statement, options, correctIndex}` e,
  para discursivas, tipo e metadados de correção para calcular a identidade
  local. No servidor há separação (`private.question_keys`); no aparelho não.
- A identidade local da prova inclui enunciado/opções/gabarito e, para
  discursivas, tipo e metadados de correção. `ContentVersion` também inclui
  tópico. O hash SQL inicial de publicação não inclui todos esses campos; não
  existe fluxo de edição posterior que gere uma nova versão. Alinhar o contrato
  antes de implementar revisões de prova.

## 5. Cobertura de teste real desta superfície

| Superfície | Coberta por | Lacuna |
|---|---|---|
| `attempts`, idempotência, RLS de entrega | `supabase/tests/attempt_idempotency.sql`, `deployed_attempt_smoke.sql` via PGlite e `local_db_test.sh` | `local_db_test.sh` **não roda no CI** |
| `profiles`, `favorites`, `questions`, `exam_media`, Storage | — | sem asserção de RLS |
| `topics`, `topic_follows`, `question_comments`, `content_files` | — | nem existem na trilha aplicada |
| Migração local de prefs (`_backup`, payload em disco) | testes em `test/` para compressão/hash/migração | crash no meio da regravação do JSON inteiro não testado |

## 6. Por que isto trava a refatoração global

1. Sem uma única trilha de schema, não há como escrever o `ContentVersion` do
   C5 nem a migração de `answers` de posicional para `QuestionId` — não se sabe
   qual é o estado autoritativo do banco.
2. Quatro tabelas usadas pelo app não são reproduzíveis a partir do repo; um app
   novo "descobriria" o schema em produção.
3. Literais de colunas espalhados (4 select em `exam_repository.dart`, mais os
   repositórios) significa que contratos de dados não têm definição testável.
4. A decisão SharedPreferences × SQLite (ADR-0004) não pode ser tomada sem este
   inventário — agora ele existe.

## 7. Ações que este inventário destrava (não autorizadas)

- Promover o SQL solto a migrations nomeadas (ou declarar oficialmente que o
  schema social está adiado) — Lote 2.
- Escolher **uma** definição para `media_assets`/`exam_media`.
- Extrair os selects para um único módulo de contrato de dados.
- Levar `scripts/local_db_test.sh` ao CI junto com as novas migrations.

## Links

[[Dados e Segurança]] · [[../03 - Domínios/Modelo de Domínio Atual]] ·
[[../03 - Domínios/Contratos de Domínio Alvo]] ·
[[../09 - Auditoria/Áreas/12 - Supabase, schema, RLS e RPCs|área 12]] ·
[[../02 - Arquitetura/Mapa de Dependências]] ·
[[../06 - Decisões/ADR/README|ADR-0004]]
