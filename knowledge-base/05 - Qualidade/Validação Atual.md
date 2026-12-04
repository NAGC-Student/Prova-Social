---
tipo: area
area: qualidade e validação
status: PARCIAL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [test/, qa/, .github/workflows/flutter-ci.yml]
sha: 1a2b3c4d5e6f7890abcdef1234567890abcdef12
confianca: alta
atualizado: 2026-12-04
---

# Qualidade e Validação Atual

## Closeout verificável — 2026-12-04

- **Novos testes (5 aprovados):**
  `test/ux/publish_choice_test.dart` (1), `test/ux/profile_responsive_test.dart`
  (2), `test/ux/exam_details_responsive_test.dart` (1) e
  `test/ux/sync_sheet_local_test.dart` (1).
- **Cobertura:** card de Publicar usa `AppRadius.card`; Perfil e Detalhe a
  800×1280 com texto 2× sem overflow; folha de sincronização lendo contadores do
  store local e reconciliando em “Sincronizar agora”.
- **Limite:** a folha de sincronização é validada **apenas** com store local em
  memória; não há chamada ao backend real. Tablet 800×1280, TalkBack/VoiceOver,
  offline real e atualização real continuam `NÃO VERIFICADO` na
  [[Matriz Manual de Validação]].
- **Comandos executados nesta rodada:** `dart format` 189 arquivos/0 alterações;
  `flutter analyze` sem issues; `flutter test` **646 aprovados e 4 ignorados**;
  `bash qa/run_static.sh` exit 0 (documentação: 276 arquivos, 1.916 links
  relativos e 650 wikilinks sem problemas; tokens de design sem fontSize
  literal; 12 testes do site aprovados).

## Lote 1 — Cronômetro pré-prova — 2026-12-04

- **Novo teste:** `test/focus_timer_setup_test.dart` (2 aprovados) cobre
  “Começar sem cronômetro” (limite `none` persistido) e escolha de limite total
  persistida antes de abrir o `QuizPage`.
- **Comandos:** `dart format` 192/0; `flutter analyze` sem issues; `flutter test`
  **648 aprovados e 4 ignorados**; `bash qa/run_static.sh` exit 0.
- **Limite:** validação em aparelho (timer real, TalkBack) continua na
  [[Matriz Manual de Validação]].

## Lote 6 — Site/PWA e release — 2026-12-04

- **Site:** 12 testes Node verdes (simulador, fallback de ABI, rotas, paleta AA).
- **Release:** workflow gera APK universal + ABIs + Web; gate de tamanho
  universal ≤ 90 MiB; `tool/test_supabase_build_config.py` atualizado (2 builds).
- **Comandos:** `bash qa/run_static.sh` exit 0; YAML do workflow validado.
- **Limite:** build Android/Web e deploy Cloudflare só executam no runner; não
  verificados localmente.

## Lote 2 — Perfil (fatia local) — 2026-12-04

- **Novo teste:** `profile shows real local counts` em
  `test/ux/profile_responsive_test.dart` (Resumo com 2/3/4/1).
- **Comandos:** `flutter analyze` sem issues; `flutter test` **649 aprovados e 4
  ignorados**; `bash qa/run_static.sh` exit 0.
- **Limite:** temas seguidos, publicados e coleções exigem backend/RLS; não
  cobertos aqui.

## Banco — migrations e RLS — 2026-12-04

- **Migrations aplicadas localmente:** `202612040001_communities.sql`,
  `202612040002_media_rights.sql`.
- **Teste:** `supabase/tests/social_schema.sql` estendido com estrutura,
  políticas, colunas de mídia e RLS funcional de comunidades.
- **Comando:** `bash scripts/local_db_test.sh` → “Todos os testes PostgreSQL
  locais passaram.”
- **Limite:** aplicação remota (Supabase) e RLS com JWT real não foram exercidas;
  o harness usa `auth.uid()` via `request.jwt.claim.sub` local.

## Lote 4 — Comunidades (app) — 2026-12-04

- **Novo teste:** `test/community_repository_test.dart` (3 aprovados) com
  `CommunityStore` falso: estado vazio do visitante, lista/entrar e criar.
- **Comandos:** `flutter analyze` sem issues; `flutter test` **652 aprovados e 4
  ignorados**; `bash qa/run_static.sh` exit 0.
- **Limite:** Supabase real (RLS com JWT) não exercido no app; RLS validada no
  harness local.

## Persistência local de provas — 2026-12-02

- `flutter test test/ux/local_exam_test.dart test/content_version_test.dart
  test/local_payload_store_test.dart`: **32 testes passaram**. Cobrem
  round-trip discursivo e metadados, mudança de resposta/rubrica/explicação na
  identidade da tentativa, preservação do payload após falha, continuidade da
  fila, recuperação file-backed do backup anterior e contagem de imagens
  combinando previews (200 bytes) e imagem de alternativa (16 bytes). Base64
  malformado é rejeitado explicitamente.
- `flutter analyze lib/core/backend/local_exam_store.dart
  test/ux/local_exam_test.dart`: sem issues; `dart format --output=none
  --set-exit-if-changed` e `git diff --check` passaram.
- Ampliação da verificação: `flutter analyze` do projeto inteiro passou sem
  issues; `flutter test` passou com **590 testes e 4 skips**.
- A recuperação é testada pelo `LocalExamStore` com diretório temporário real:
  duas versões são gravadas, o primário é corrompido e o backup restaura a
  primeira versão sem sobrescrever o arquivo corrompido. Isso não simula crash
  do sistema operacional nem valida `getApplicationSupportDirectory` em
  aparelho.
- O build APK e o smoke test descritos abaixo pertencem à rodada de validação
  Android anterior; a correção de contagem de bytes é local e não alterou UI,
  por isso o APK não foi reconstruído nesta rodada.
- `./tool/flutter_with_supabase.sh build apk --debug --no-pub` passou na rodada
  anterior usando configuração local ignorada pelo Git; nenhuma credencial foi
  exibida. Instalei o APK no AVD Pixel 2/API 36: abriu o onboarding, o botão
  “Pular” levou à Home e as cinco abas de navegação apareceram. O processo
  permaneceu ativo; não houve `FATAL EXCEPTION`, ANR ou erro Flutter fatal no
  logcat.
- A Home mostrou “Não foi possível carregar as provas” e a opção de tentar
  novamente. O AVD reportou estado sem conexão; o catálogo/backend remoto não
  foi validado. O teste comprova o estado de erro recuperável, não a leitura
  bem-sucedida de catálogo.
- O AVD foi desligado ao final para liberar recursos; o APK permanece instalado
  nele.

## Corpus, Edge Function e migrations locais — 2026-12-02

- O pacote `knowledge-base/Corpus/prova-social-corpus` passou em **55 testes**
  com `pytest`, `ruff check .` e `ruff format --check .`. A rodada corrigiu
  30 findings automaticamente e 3 manualmente, além de formatar 16 arquivos Python;
  os dados brutos/normalizados continuam excluídos pelo `.gitignore` do corpus.
- `node --test supabase/functions/turso-packages/handler.test.mjs`: **10/10**
  testes passaram.
- `./scripts/local_db_test.sh`: passou aplicando todas as migrations no banco
  PostgreSQL local dedicado, incluindo testes de schema/RLS, quotas, reservas e
  concorrência. Nenhuma migration foi aplicada ao Supabase hospedado.
- A suíte Python foi executada em `.venv` local ignorado pelo Git; nenhuma
  dependência foi adicionada ao manifesto do app.

## Validação Android e update gate — 2026-12-01/02

- O AVD Pixel 2/API 36 iniciou o app e chegou à Home após pular o onboarding.
  A Home mostrou o estado recuperável de falha de catálogo enquanto o emulador
  estava sem conexão. O benchmark OCR
  sintético mediu PaddleOCR: 80/80 questões, 400/400 alternativas, ordem
  correta, média de 8.862 ms/página; ML Kit: 80/80, 371/400, ordem correta,
  média de 14.468 ms/página e cinco questões com menos de duas alternativas.
  Uma única fixture sintética não mede acurácia em provas reais.
- `flutter test test/ux/startup_test.dart test/github_release_service_test.dart`:
  10 testes passaram. Os novos casos confirmam que iOS não consulta releases e
  Android consulta uma vez. `flutter analyze` nos dois arquivos Dart alterados
  não encontrou issues; `dart format` não mudou arquivos e `git diff --check`
  passou.
- `flutter build apk --debug --no-pub`: passou em 70,9 s. Depois, o APK foi
  recompilado com a configuração local via
  `./tool/flutter_with_supabase.sh build apk --debug --no-pub`, instalado e
  aberto no AVD; o onboarding e a navegação até a Home foram verificados.
  Permanece o aviso de compatibilidade futura porque `paddleocr_android` aplica
  Kotlin Gradle Plugin legado.
- Não houve validação em aparelho físico, execução da suíte completa nesta
  etapa final, acesso ao GitHub em tempo real nem publicação. O relatório do
  benchmark está em [[Benchmark de OCR]].

## Validação do fluxo discursivo — 2026-12-02

Resultados desta rodada no checkout local:

- Suíte Flutter completa: **583 aprovados e 4 ignorados**. Os quatro skips
  continuam ligados a fixtures/corpus local ou probes opcionais; a extração
  real da ESA não foi validada. O fluxo ITA já havia passado com fixture cujo
  SHA-256 corresponde ao manifesto, removida após o teste.
- Testes direcionados de discursivas: **28 aprovados**. Cobrem preservação do
  tipo, entrega idempotente com gabarito nulo, revisão pós-entrega e estado sem
  correção automática.
- `flutter analyze`: sem issues.
- `bash qa/run_static.sh`: passou; `dart format` verificou 173 arquivos, 0
  alterados; 7 verificações Supabase, 15 testes da matriz, 1 teste do validador,
  11 testes SEO e 12 testes Node do site passaram. A etapa de formatação emitiu
  aviso de resolução de `flutter_lints` ao ler o pacote local
  `packages/paddleocr_android`, sem falhar o gate.
- `bash scripts/local_db_test.sh`: passou no PostgreSQL local dedicado, com
  migrations, hardening, idempotência e quotas/reservas. Isso não verifica o
  estado remoto do Supabase.
- Testes Python do pacote `knowledge-base/Corpus/prova-social-corpus`: **55
  aprovados** em venv temporário com `.[dev]`; nenhuma dependência foi
  adicionada ao projeto. O resultado sintético não mede fidelidade em provas
  reais.
- `qa/validate_corpus_answer_links.py`: **0 vínculos verificáveis** no corpus
  visível nesta execução. A contagem não equivale a qualidade de OCR nem a
  ground truth adjudicado.
- Verificador de Markdown: 269 arquivos, 1.881 links relativos e 626 wikilinks,
  sem problemas. `git diff --check`: passou.
- O RPC/migration de revisão discursiva foi testado apenas localmente. Não
  houve acesso ao Supabase hospedado, build em aparelho, teste de leitor de
  tela, validação visual Flutter Web ou publicação.

### Contratos discursivos confirmados e limite aberto

- `question_type` é preservado em catálogo e download. O pacote público omite
  gabarito e metadados de correção; a resposta esperada, rubrica e explicação
  são devolvidas somente após entrega autenticada pelo RPC.
- Questões discursivas não entram na pontuação automática. A revisão informa
  que resposta textual não foi registrada e que não há correção automática.
- O app ainda só armazena respostas objetivas como índice inteiro. Persistência
  de texto discursivo, retomada offline e sincronização desse tipo de resposta
  permanecem pendentes de decisão e implementação.
- O hash SQL de publicação não cobre os mesmos campos que o hash Dart local.
  Como a escrita direta de questões após publicação está removida e não há
  fluxo de revisão posterior identificado, a mudança foi adiada; alinhar esse
  contrato antes de introduzir edição/versionamento de prova.

## Validação anterior — antes das cotas Turso (2026-12-01)

Resultados medidos no checkout após o commit `bb5e55b` e os lotes locais de
fallback de avatar, apresentação da busca, recuperação de senha e reenvio de
confirmação:

- `flutter analyze`: sem issues.
- `flutter test --reporter compact`: **574 testes aprovados e 4 ignorados**
  após adicionar recuperação de senha e reenvio de confirmação; permanecem 4
  pulos opcionais/de fixtures, conforme listado abaixo. Os pulos são o benchmark do
  corpus não provisionado, ausência dos PDFs ESA, o probe ESA opt-in e o fixture
  ITA ausente. O fluxo ITA também foi executado com PDF cujo SHA-256 confere
  com o manifesto e passou antes da remoção do arquivo temporário.
- O fluxo local de recuperação trata `passwordRecovery`, valida a nova senha e
  sua confirmação, chama `updateUser` e apresenta orientação para links
  expirados/inválidos. O cadastro permite reenviar confirmação via
  `OtpType.signup`, mostra feedback e aplica cooldown de 60 segundos; rate
  limits também desativam temporariamente o botão. Os seis testes de
  `test/features/auth/` passaram. Entrega de e-mail, allowlist e callback real
  em Android/Web não foram testados.
- `bash qa/run_static.sh`: passou após o lote de autenticação; `dart format`
  verificou 173 arquivos sem alterações, analyzer sem issues, documentação,
  matriz, testes de configuração e 12 testes do site passaram. O formatter
  emitiu um aviso ao resolver `flutter_lints` no pacote local
  `packages/paddleocr_android`, sem falhar.
- `bash scripts/local_db_test.sh`: passou com as migrations, hardening, RLS,
  idempotência e entrega concorrente no PostgreSQL local dedicado. Nesta rodada,
  o teste também passou após endurecer o INSERT de `content_files`: registro
  `ready` exige prefixo do proprietário, prova/versão e SHA-256; chave
  arbitrária e status `pending` são rejeitados.
- Pacotes Turso: sete testes Node da Edge Function passaram (sessão, autoria,
  hash, tamanho, RLS de download e bytes). `flutter analyze` não encontrou
  issues; `flutter test test/digital_exam_service_test.dart
  test/content_package_test.dart` passou (3 testes), e `dart format` não mudou
  o arquivo Dart alterado. `bash scripts/local_db_test.sh` passou, incluindo
  a revogação de INSERT direto e a policy do provedor. O smoke test SQLite do
  schema Turso passou. Também houve teste real HTTPS de escrita/leitura de BLOB
  no Turso; o registro temporário foi removido. Banco, schema e secrets Turso
  estão configurados. As migrations Supabase aplicadas foram alinhadas com os
  arquivos locais; `20261201160000_turso_package_provider.sql` continua
  pendente. `db push --dry-run` exige `SUPABASE_DB_PASSWORD`; a aplicação via
  Management API foi cancelada na confirmação do cliente e não executou SQL.
  A Edge Function ainda não foi publicada, portanto o fluxo completo de upload
  pelo app não está disponível.
- Histórico do ensaio de carga máxima no Supabase local: perfil `full` com
  20 mil usuários, 4.500 provas, 161.300 questões, 500 mil tentativas,
  1.877.777 respostas e 100 mil comentários, entre as demais tabelas sociais;
  banco final de 856 MB.
  Só foram criadas linhas de teste marcadas `LOADTEST`, sem gabaritos
  inventados. Rampa `pgbench` read-only sob RLS por 15 s: 8/16/32/48 clientes
  alcançaram 1.289/1.368/1.265/1.318 TPS, com 0 falhas; latência média
  6,19/11,67/25,21/36,23 ms. Cache aquecido e hardware local; não são SLO de
  produção. Esse conjunto `full` foi removido após o ensaio; os números são
  históricos, não o estado atual do banco.
- Povoamento atual do corpus no Supabase local: `--profile corpus` carrega uma
  cópia de cada um dos 45 documentos elegíveis, com 1.613 questões e 45
  versões; 10 itens inválidos foram ignorados. Após compactação local, o banco
  está em 17 MB. As 45 provas estão como rascunhos privados
  (`is_public=false`, `source_type=unverified`);
  não foram criados gabaritos, tentativas/respostas, comentários, favoritos,
  follows ou coleções. O papel `anon` confirmou 0 provas visíveis. PDFs não
  foram copiados. Como a extração automática não é ground truth e os direitos
  de redistribuição não estão confirmados, os dados permanecem somente locais;
  nada foi enviado ao Supabase hospedado ou ao Turso.
- `python3 scripts/local_db_corpus_loadtest.py --clear` remove apenas os dados
  `LOADTEST`; `--profile corpus --dry-run` valida o volume antes da carga.
- Estimativa de pacote de questões no formato do app, com gzip Python nível 6:
  3.617.468 bytes sem compressão e 1.062.713 bytes comprimidos (70,6% menor);
  o maior pacote textual foi 55.275 bytes/95 questões (1,32% do teto de 4 MiB).
  É aproximação local sem imagens, não uma medição byte a byte do encoder Dart.
- Após a carga anterior, `question_reports` estava vazio mas seus índices ainda
  ocupavam 4.464 kB. `VACUUM FULL` local reduziu a relação a 56 kB e o banco de
  22 MB para 17 MB; o utilitário agora inclui essa tabela na limpeza. Isso é
  manutenção do banco de teste, não uma instrução para bloquear tabela em
  produção.
- Turso: teste remoto temporário com 32 BLOBs de 4 MiB (128 MiB no total),
  gravação em 4,26 s e leitura completa de um BLOB via CLI em 5,36 s. As linhas
  foram removidas e a verificação final encontrou zero linhas/bytes (16 kB de
  armazenamento). Os BLOBs `zeroblob` testaram capacidade de armazenamento,
  não o contrato gzip/Edge; à época, o plano Turso ainda não tinha sido
  confirmado, por isso o teste ficou limitado. A consulta posterior desta
  rodada confirmou o plano e os limites ativos. O Supabase hospedado não recebeu
  dados sintéticos; consulta final confirmou 0 usuários/provas sintéticos,
  0 provas totais e 0 metadados
  em `content_files`.
- Teste focal de avatar e `test/ux/navigation_editor_test.dart`: passaram.
  `ProfileAvatar` agora exibe um ícone de pessoa quando a imagem remota falha.
- Resultados de Explorar usam `ExamListTile` compacto e mantêm navegação ao
  tocar; `test/ux/search_filters_test.dart` passou (10 testes).
- Passaram os testes do sintético (80 questões), VUNESP 2024 (80 questões,
  alternativas visuais e páginas fonte), ENEM 2025 (90 questões) e extração de
  alternativas visuais. Os fingerprints do parser foram revisados e atualizados;
  continuam sendo fingerprints de código, não ground truth de extração.
- `python3 tool/test_docs_links.py`: **269 arquivos**, 1.865 links relativos e
  626 wikilinks, sem problemas. `git diff --check`: passou.
- O teste unitário do validador de vínculos passou, mas a execução encontrou
  **0 vínculos verificáveis** no corpus visível ao repositório; isso não comprova
  qualidade de extração.
- `pytest -q` no pacote `knowledge-base/Corpus/prova-social-corpus`: **55
  aprovados** em ambiente virtual temporário. A restrição `PyMuPDF>=1.24,<2`
  evitou a resolução para PyMuPDF 2.x e seu extra `onnxruntime`.
- A suíte Python revelou associação incorreta de imagens/tabelas: `_linear_items`
  enfileirava assets antes de todo o texto da página. Corrigido para preservar a
  ordem dos blocos; o benchmark sintético voltou a **1,0**. Isso valida apenas a
  fixture sintética, não extração de provas reais.
- `ruff format --check` e lint focado no parser alterado passaram. A verificação
  Ruff ampla ainda aponta 26 achados no pacote Python, incluindo imports e
  anotações em módulos fora do escopo desta correção.
- O ground truth autorizado para provas reais e a versão reproduzível do
  sub-repositório do corpus seguem pendentes. A contagem de vínculos
  verificáveis não mede fidelidade da extração.
- O probe ESA foi tornado opt-in e grava saída em `build/qa/esa-2024-extract.txt`.
  Não foi possível medir sua duração nem validar seu texto: o PDF não está
  disponível localmente e o endpoint oficial falhou por TLS/DNS. Não declarar
  esse caminho validado até executá-lo com fonte e hash confirmados.
- Ground truth autorizado e estratégia para versionar o corpus sem PDFs
  completos seguem pendentes. `.agents/`, `skills-lock.json` e o repositório
  aninhado `knowledge-base/Corpus/prova-social-corpus/` permanecem locais e não
  foram enviados no commit; o diretório do corpus contém documentos integrais.
- Builds em aparelho, teste OCR nativo e validação visual em navegador/aparelho
  não foram executados nesta rodada.

## Baseline histórico — 2026-11-11

Medido em 2026-11-11 (SHA `1a2b3c4`, branch `feat/adrs-2026-11`,
worktree com alterações locais):

- `flutter analyze`: apenas `info` de baixo impacto em `lib/` (6 issues,
  sem erros nem warnings); 2 erros de parse em `test/esa_extract_probe_test.dart`
  (probe não versionado, fora do escopo do parser).
- `dart format --output=none --set-exit-if-changed lib test tool packages`:
  **exit 0** para todos os arquivos Dart parseáveis; `test/esa_extract_probe_test.dart`
  não pode ser analisado (erro de sintaxe pré-existente).
- `flutter test --reporter expanded --concurrency=1 --timeout 90s`: **502 aprovados,
  1 opcional ignorado, 4 falhas**. As 4 falhas são de testes que exigem fixtures
  não versionadas nesta máquina (`esa_extract_probe_test.dart`,
  `local_corpus_benchmark_test.dart`, `synthetic_pdf_import_test.dart`,
  `vunesp_2024_import_test.dart` — PDF/corpus ausentes); não são regressão do
  parser.
- `bash qa/run_static.sh`: **exit 0**, incluindo `node --test site/tests/site.test.cjs`
  (4 testes) ao lado das 7 verificações Supabase e 11 SEO.
- Nenhum caminho `/home/nikolas` permanece em `test/`, `tool/`, `qa/`,
  `scripts/`, `site/`, `web/` ou `.github/`.

## CI

Diagnóstico lido nos logs do Actions em `NAGCODE-Dev/Prova-Social`, não deduzido:

- push do PR #18 (`05a8fc1`, run 41760190392): **QA Completo** falhou em "QA
  estático" por `dart format` nos três probes (`Changed test/_corpus_*_probe_test.dart`).
- schedule de 2026-11-05 (run 42047549926): falhou antes, em "Resolver dependências
  Android" — `Could not download kotlin-compiler-embeddable-2.2.21.jar`, **504 do
  JetBrains Releases**. Transitório, sem relação com o Lote 0; o QA Completo nem
  executou.
- schedule de 2026-11-04 (run 41849374037): verde — a janela entre os dois runs é o
  que separa o transitório do real.

**Estado de 2026-11-05 (final):** a correção está **no `main` do upstream** — PR
#19 mesclado no merge `2c62e30`, com `27403be`, `eebb2b0`, `46eb9a0`, `ff3be0c`,
`8ffbba4` e `0bfd894`. Evidência de CI: run do PR `42086824717` **success** em
5m15s (QA Completo 4m19s) e run de `push` em `main` `42088224910` com QA Completo e
"Resolver dependências Android" `success`. `git push upstream main` continua 403
para `NAGC-Student` e o fork não registra Actions; a mesclagem só foi possível com
a conta `NAGCODE-Dev` ativa no `gh` (devolvida em seguida). `qa-full` voltou a
rodar em `schedule` (`flutter-ci.yml:134`) e os testes do site entraram no gate
estático (`qa/run_static.sh`). Evitar imprimir conteúdo extraído de prova nos logs:
os probes agora gravam relatórios em arquivo.

## Auditoria das 18 áreas

- **18 de 18** áreas auditadas no SHA `05a8fc1`, com notas em
  [[../09 - Auditoria/Áreas/Mapa das Áreas|Mapa das Áreas]].
- **Placar:** 16 **EVOLUIR**, 2 **REFATORAR** (Domínio e Supabase), nenhuma
  **MANTER** ou **REESCREVER**.
- **Média geral:** 2,92/5. Mais fortes: clareza (3,44), segurança (3,39) e
  portabilidade (3,33). Mais fracos: aderência (2,17), robustez (2,39) e testes
  (2,56).
- **Achados de validação mais relevantes:** CI vermelho por formatação; probes
  não portáveis; ausência de `integration_test/`, cobertura, goldens e teste
  nativo do Paddle; RLS social e Storage sem cobertura; site com 4 testes fora
  do CI; release sem APK universal e sem checksums; APK arm64 de 82 MB.
- **Síntese e ordem dos lotes:**
  [[../09 - Auditoria/Síntese da Refatoração|Síntese da Refatoração]].
- **Detalhes:** [[../09 - Auditoria/Áreas/14 - Testes, QA e benchmark|área 14]]
  e [[../09 - Auditoria/Áreas/15 - CI-CD, releases, site, Web e PWA|área 15]].

## Benchmark do parser

O script `qa/run_corpus_benchmark.sh` aplica `PdfTextExtractor`,
`QuestionParser` e `ImportQualityGate` aos 46 PDFs únicos disponíveis; sem
ground truth, 2.419 detectadas é uma contagem candidata, não uma métrica de
precisão. O runner Linux não verifica OCR nativo nem preservação visual.

## Scanner (área 9)

- 11 arquivos de teste do scanner: **105 aprovados, 1 ignorado** em 2026-11-04.
  O ignorado é o caderno ENEM 2025, cujo PDF não está versionado; o teste de
  gabarito do ENEM executou.
- VUNESP 2024: 32 páginas, 80 questões, ordem 1–80, quatro questões visuais com
  alternativas vazias, previews e quality gate `review`.
- Sintético: 8 páginas, 80 questões em duas colunas, sem revisão pendente.
- ENEM 2025 (quando o PDF existe): 90 questões em 32 páginas, ≥85 com cinco
  alternativas e ≤12 para revisão.
- O fixture VUNESP está versionado com licença não verificada; é QA local, não
  conteúdo de produto.
- Não coberto: OCR nativo em aparelho, câmera/galeria, fidelidade visual,
  fórmulas, feedback remoto e precisão/recall contra ground truth.
- Detalhes e critérios de aceite em
  [[../09 - Auditoria/Áreas/09 - Importação, OCR, parser e quality gate|Auditoria da área 9]].

## Suíte completa

- **Estado Flutter: 561 testes aprovados, 4 ignorados** (resultado medido em
  2026-11-30, descrito acima).
- O pacote Python do corpus passou em **55 testes** em 2026-12-01. O benchmark
  sintético voltou a 1,0 após corrigir a associação de assets; provas reais
  continuam sem ground truth autorizado.
- No baseline histórico de 2026-11-11: **502 testes aprovados, 1 ignorado e 4
  falhas** por fixtures não versionadas.
- Testes de caracterização migrados (40/40): `attempt_draft_store_test.dart`,
  `attempt_repository_test.dart`, `attempt_sync_service_test.dart`,
  `draft_resume_characterization_test.dart`.
- Core tests: content_version, import_quality_gate, bancas_import — todos passam.

## Não verificado

Mobile/desktop real, navegador real, leitores de tela, execução offline após
crash, fluxo completo de publicação autenticada e direitos de redistribuição.
O estado de migrations remotas foi consultado nesta rodada; as duas migrations
de Turso permanecem comprovadamente pendentes.

## Validação desta rodada — 2026-12-01 (após cotas e investigação)

- `sh scripts/local_db_test.sh`: passou com todas as migrations no PostgreSQL
  local, incluindo quotas, política de visibilidade de `pending`, idempotência e
  reserva concorrente em duas sessões (um `reserved`, um `existing`, uma linha e
  um incremento).
- `node --test supabase/functions/turso-packages/handler.test.mjs`: **10/10**
  testes passaram, cobrindo autenticação, ownership, hash, rate limit, quota,
  idempotência e leitura protegida.
- `flutter test test/publication_characterization_test.dart`: **9/9** testes
  passaram, incluindo a falha parcial do pacote sem sugerir republicar.
- `flutter analyze lib/core/backend/exam_publication_service.dart
  lib/features/publish/publish_page.dart
  test/publication_characterization_test.dart`: sem issues nos três alvos.
- `git diff --check`: passou.
- `python3 tool/test_docs_links.py`: 269 Markdown, 1.867 links relativos e 626
  wikilinks verificados; nenhum problema encontrado.

Esta rodada não executou a suíte completa Flutter, o build, testes em staging,
nem verificações de dispositivo. A nova migration de quotas e a Edge Function
continuam locais; nenhuma alteração remota ou publicação foi feita.

## Investigação de conta e rollout — 2026-12-01

Consultas remotas somente de leitura confirmaram:

- Turso CLI `v1.0.34`: plano `starter`, overages desabilitados, 16 kB de storage,
  menos de 0,1M rows read/written; consulta da tabela confirmou zero pacotes
  (0 BLOB bytes). A quota documentada é 5 GB storage, 500M reads e 10M writes;
  com overage desabilitado, ultrapassar limite resulta em `BLOCKED`, não em
  faturamento automático. O preço público usa o rótulo `Free`, diferente da
  CLI/documentação de uso (`Starter`); valor nominal confirmado no painel não
  foi necessário para provar que overages estão desabilitados.
- Supabase organization `free`, projeto ativo, banco 13 MB, zero metadados Turso,
  zero registros `pending` e nenhuma Edge Function implantada. Existem dois
  projetos Free ativos, a cota padrão da conta.
- A listagem `supabase migration list --linked` mostrou as migrations de
  provedor e quotas locais sem registro remoto. Nenhuma escrita, deploy ou
  publicação foi feita.
- Docs oficiais consultados: Turso pricing/usage/feature status e anúncio de
  aquisição pela Supabase; Supabase billing/quotas, Edge Function pricing e
  cost control. O changelog Supabase foi lido; a CLI local é `2.122.0` e
  `supabase_flutter` está em `2.18.3`, então as mudanças do CLI v3 (local por
  padrão/confirmar hosted changes) e o SDK Flutter v3 alpha não foram adotadas.
  O produto Turso Cloud permanece
  opt-in beta (feature status de 2026-11-29), embora o engine esteja
  production-ready.
- `turso db show` indicou proteção contra exclusão desativada e 2/3 locations
  consumidas na organização; a base listada mostra só uma instância em
  `aws-sa-east-1`. O painel deve esclarecer esse contador e a proteção deve ser
  habilitada antes de aceitar uploads reais.

Nova lacuna de controle encontrada: a função Edge ainda não publicada usa
`verify_jwt=false` para manter downloads públicos. O rate limit por usuário
atua depois da invocação; a função também lê/interpreta o corpo de até 6 MiB
antes de validar Auth. Assim, essas cotas locais não limitam invocações anônimas,
nem egress/leituras de downloads. Antes do rollout, decidir proteção upstream
ou separar upload autenticado de download público. Na conta Free, 500 mil
invocações/mês estão incluídas; respostas de erro continuam contando (preflight
OPTIONS excluído), e excesso persistente pode restringir o serviço. Essa
lacuna não gera uso atual desta função, pois ainda não há Edge Functions
publicadas.

Não foi possível verificar por consulta automatizada o histórico de faturas,
os gastos mensais agregados do Supabase, nem o significado do contador Turso
“2/3 locations” (a listagem mostra um banco com uma instância em `sa-east-1`).
Isso não altera a validação de zero packages, mas deve ser conferido no painel
antes de adicionar réplicas ou planejar tráfego. A proteção contra exclusão
também não foi alterada remotamente por esta rodada.
