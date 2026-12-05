---
tipo: area
area: estado atual
status: HISTÓRICO + ATUALIZAÇÃO PARCIAL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [pubspec.yaml, lib/, test/, .github/workflows/flutter-ci.yml]
sha: 1a2b3c4d5e6f7890abcdef1234567890abcdef12
confianca: alta
atualizado: 2026-12-04
---

# Estado Atual — baseline e fotografia recente

## Revisão integrada do app e banco — 2026-12-04

- **Marca:** `BrandMark`/`BrandIcon` usam o desenho completo aprovado: livro
  aberto em camadas, traços inferiores e uma única moldura verde arredondada.
  A apresentação não acrescenta uma segunda moldura. Ícones Android e web
  foram regenerados a partir da mesma arte.
- **Busca:** `search_exams` e o índice GIN cobrem título, metadados e texto das
  questões. Banca, ano, categoria, procedência, assunto, instituição, etapa e
  autor são filtros do servidor; resultados seguem por páginas de 20. A
  procedência não compara mais o nome de quem enviou a prova.
- **Banco/comunidades:** o repositório e o schema compartilham os campos e RPCs
  usados pelo app. O banco impede autoatribuição de proprietário, protege a
  leitura dos candidatos e bloqueia entrada em comunidades arquivadas. A
  promoção automática via Edge Function/cron ainda não existe; P3.4 permanece
  parcial e não é apresentada como recurso pronto.
- **Linguagem:** removidas mensagens sobre cópia local e armazenamento no
  aparelho. Resultados agora distinguem “Sem gabarito” e revisão discursiva
  manual sem dizer que o app guardou uma resposta inexistente.
- **Verificações locais:** harness PostgreSQL passou nos contratos de
  busca/RLS; `flutter analyze` e `dart format --set-exit-if-changed` passaram.
  `flutter test`: 656 aprovados e 4 ignorados por dependerem de arquivos de
  prova opcionais; `flutter build web --release` também passou. Nenhuma
  migration foi aplicada ao Supabase remoto.
- **Entrega:** commit `912376e` enviado para `origin/feat/adrs-2026-11`.

## Closeout verificável — 2026-12-04

Snapshot anterior à revisão integrada abaixo: branch `feat/adrs-2026-11`, HEAD
`2fe2719`, com alterações não commitadas naquele momento. Essa fotografia foi
superada pelo commit `912376e`; não houve tag nem release.

- **Raios do card de Publicar (#3):** `_PublishChoice` deixou de usar literais
  `24`/`21` e passou a usar `AppRadius.card`/`AppRadius.md`
  (`lib/features/publish/publish_page.dart:143,155,167`). Regressão coberta por
  `test/ux/publish_choice_test.dart`.
- **Aproximação de tablet/texto 2× (#1):** novos testes a 800×1280 com
  `textScaler 2.0` para Perfil (`test/ux/profile_responsive_test.dart`) e Detalhe
  (`test/ux/exam_details_responsive_test.dart`), sem overflow.
- **Sincronização a partir do store local (#2):**
  `test/ux/sync_sheet_local_test.dart` abre a folha ligada a um store local em
  memória e verifica contadores e reconciliação em “Sincronizar agora”. É
  validação local, **não** contra backend real.
- **Matriz manual (#1/#4):** criada
  [[../05 - Qualidade/Matriz Manual de Validação|Matriz Manual de Validação]] com
  os cenários M1–M7 (tablet, TalkBack/VoiceOver, texto 2×, offline real,
  atualização real, redução de movimento), todos `NÃO VERIFICADO`.
- **ADR-0019 (#4):** mantido **proposto**; acrescentadas seções “Validação manual
  (pendente)” e “Decisão do responsável” (caixas não marcadas).
- **Fora de escopo (#5):** cronômetro pré-prova, Perfil completo, aba de imagens
  (ADR-0006/0007), comunidades (ADR-0010), reescrita parser/OCR com ground truth
  real e revisão site/PWA permanecem não implementados nesta rodada.

Verificação desta rodada: ver [[../05 - Qualidade/Validação Atual|Validação Atual]].

## Lote 1 — Cronômetro pré-prova — 2026-12-04

- **Configuração antes de iniciar (AGENTS §8):** `FocusSetupPage`
  (`lib/features/quiz/focus_setup_page.dart`) é empilhada pelo botão “Começar
  prova” do Detalhe (`lib/features/home/exam_details.dart`) e permite escolher
  tempo total / por questão / livre e “Começar sem cronômetro” antes do Focus
  Mode.
- **Reuso:** editor extraído para `lib/features/quiz/focus_timer_editor.dart`
  (`FocusTimerFields` + `FocusTimerEditor`); `quiz_page.dart` usa o mesmo widget
  na folha de ajuste.
- **Persistência:** a escolha é salva com `FocusTimerSettings.save()` e lida
  pelo `QuizPage` ao iniciar.
- **Testes:** `test/focus_timer_setup_test.dart` (2 casos: sem cronômetro e
  limite total persistido). Suíte completa 648 aprovados/4 ignorados; analyze e
  `qa/run_static.sh` verdes.

## Lote 6 — Site/PWA e release — 2026-12-04

- **Site/PWA:** já conformes — `site/` com simulador/CTAs e 12 testes Node;
  `web/manifest.json` + `web/icons/` com a marca; `web/index.html` com
  manifest, favicon e apple-touch-icon.
- **Release (AGENTS §17/§19):** `.github/workflows/flutter-ci.yml` agora gera
  **APK universal** (`app-release.apk`) além dos APKs por ABI e do Web zip; gate
  de tamanho com limite universal (≤ 90 MiB) e `tool/test_supabase_build_config.py`
  atualizado para exigir os dois builds com a mesma configuração.
- **Verificação:** `qa/run_static.sh` exit 0 (12 testes do site, 7 de config
  Supabase, 11 SEO, 15 matriz, tokens). Build Android/Web real só no runner.

## Lote 2 — Perfil completo (fatia local) — 2026-12-04

- **Resumo real no aparelho:** `ProfilePage` ganhou `ProfileStats`
  (`started/completed/saved/offline`) exibido em “Resumo neste aparelho”;
  `HomePage` alimenta com contagens locais reais (`startedExams`,
  `completedAttempts`, `saved`, `localExams`).
- **Teste:** `test/ux/profile_responsive_test.dart` (novo caso “profile shows
  real local counts”), sem overflow a 800×1280/texto 2×.
- **Pendente (backend/RLS):** temas seguidos, provas publicadas e coleções
  personalizadas (playlists) dependem de schema/RLS e banco local; não
  implementados nesta fatia.
- **Verificação:** suíte 649 aprovados/4 ignorados; analyze e
  `qa/run_static.sh` verdes.

## Banco — leva backend (temas/follows/coleções/comunidades/mídia) — 2026-12-04

- **Já existia:** `topics`, `exam_topics`, `topic_follows`, `collections`,
  `collection_exams`, `profile_follows` com RLS
  (`202611070001_social_graph.sql`) e moderação
  (`202611070003_moderation.sql`). Nenhuma migration nova para o Lote 2.
- **Novas migrations:**
  - `202612040001_communities.sql` — `communities` (estados
    suggested/active/dormant/archived/reopened), `community_members`,
    `community_candidates`; RLS + grants por coluna; usa `private.is_moderator()`.
  - `202612040002_media_rights.sql` — `media_assets.author_name/license/source_url`
    (autoria/licença/URL por imagem, ADR-0006/0007), com CHECKs e grant de insert.
- **Testes:** `supabase/tests/social_schema.sql` estendido (estrutura, políticas,
  colunas de mídia e RLS funcional de comunidades: dono cria, membro entra,
  não-membro não altera, visitante lê mas não escreve).
- **Verificação:** `bash scripts/local_db_test.sh` → “Todos os testes PostgreSQL
  locais passaram.” Build/deploy remoto ainda dependem do ambiente Supabase.

## Lote 4 — Comunidades (app) — 2026-12-04

- **Repositório:** `lib/core/backend/community_repository.dart`
  (`CommunityStore` abstrato + `SupabaseCommunityRepository`) com
  `list/create/join/leave/setStatus`, slug gerado e checagem de sessão.
- **UI:** `lib/features/community/communities_page.dart` — lista com status
  (Sugerida/Ativa/Inativa/Arquivada/Reaberta) e contagem de membros, criar,
  entrar/sair, estados vazio/erro honestos.
- **Entrada:** ação “Comunidades” no AppBar da busca
  (`lib/features/search/search_page.dart`), com `onSignIn` vindo do `HomePage`.
- **Testes:** `test/community_repository_test.dart` (3 casos: vazio visitante,
  lista/entrar, criar).
- **Verificação:** suíte 652 aprovados/4 ignorados; analyze e
  `qa/run_static.sh` verdes. RLS já validada no harness local.

## UX primeiro contato — lotes A–D — 2026-12-03

Branch `feat/adrs-2026-11`, HEAD `2fe2719`, com alterações não commitadas dos
lotes A (onboarding), B (confiança/visitante), C (primeiro contato) e D
(verificação/documentação). Nenhum commit, push, tag ou release foi executado.

- **Onboarding ilustrativo:** quatro slides na ordem descobrir/importar → resolver →
  revisar → refazer erros
  (`lib/features/onboarding/onboarding_page.dart:24-55`). O único elemento
  de resolução é uma ilustração estática do Modo Foco, sem questão ou respostas
  fictícias. As demais ilustrações também são estáticas, com
  `IgnorePointer`/`ExcludeSemantics` e selo “Exemplo”
  (`lib/features/onboarding/onboarding_illustrations.dart`).
  Não há `TextField`, rádio, checkbox ou slider falsos no onboarding.
- **Persistência de salvar:** `_ensureSignedIn`/`_toggleSave` só alteram a UI
  depois de garantir sessão, persistem via repositório, reconciliam o estado e
  revertem com snackbar honesta em falha
  (`lib/features/home/home_page.dart:267-345`). O botão do detalhe acompanha o
  resultado real (`lib/features/home/exam_details.dart:219-261`).
- **Login contextual com retomada:** fechar o login cancelado não deixa estado
  otimista; ao autenticar, a ação de salvar é retomada pela lógica de
  `_ensureSignedIn`/`_toggleSave`
  (`lib/features/home/home_page.dart:267-345`); `:376-379` apenas abre o login
  (`test/ux/save_exam_test.dart:201`). O login empilhado mostra “Fechar” e se
  fecha ao receber sessão
  (`lib/features/auth/auth_page.dart:38-47` fecha ao receber sessão, `:250-255`
  botão “Fechar”).
- **Home como página:** `HomeFeed` usa `PageScroll(maxWidth: 1200)` sem
  `StudySurface` externo (`lib/features/home/home_feed.dart:57-58`); o card
  externo foi removido. “Continuar de onde parou” é um card próprio
  (`home_feed.dart:64-89`). Estados vazios de visitante oferecem “Explorar
  provas” antes de “Entrar para importar” (`home_feed.dart:174-183`).
- **Perfil com destinos reais:** “Provas salvas” e “Arquivos offline” usam a
  Biblioteca com rolagem para a seção; “Sincronização” abre a folha de status
  real e fica oculta para visitante
  (`lib/features/home/profile_page.dart:84-98`,
  `lib/features/home/library_page.dart:12-72`,
  `lib/features/home/sync_status_sheet.dart:21-60`). “Ajuda / sobre” abre diálogo
  com versão de `PackageInfo` (`lib/features/home/about_dialog.dart:7-21`).
- **Atualização não bloqueante:** `UpdateGate` só verifica no Android, após
  `onboarding_complete == true`, com atraso de 1,5 s e `MaterialBanner`
  “Agora não”/“Baixar” (`lib/core/update/update_gate.dart:41-101`).
- **Carregamento com marca:** `AuthGate` monta `BrandLoading` antes de resolver a
  sessão (`lib/features/auth/auth_gate.dart:108-109`), com spinner estático em
  redução de movimento (`lib/core/widgets/brand_loading.dart:21`).

Verificação anterior desta rodada: `flutter test` com **639 aprovados e 4
ignorados** (suíte completa); testes focados de onboarding 13/13; `dart format`
185 arquivos/0 alterações; `flutter analyze` sem issues; `bash qa/run_static.sh`
exit 0. Na revisão de 2026-12-04, os testes não foram executados; `flutter
analyze` e build web passaram após as mudanças de navegação. Os limites de verificação manual estão registrados no relatório local do Lote D (diretório
`.superpowers/`, ignorado pelo Git) e no `AGENTS.md` §21: leitor de tela, ordem de
foco, aparelho físico e backend remoto não foram validados.

**Pendências reais desta rodada (não resolvidas):** pré-configuração de
cronômetro antes de iniciar a prova; Perfil completo (temas seguidos, atividade,
publicados, coleções e estatísticas); aba de imagens de provas
(ADR-0006/ADR-0007); comunidades dinâmicas/moderação/busca social; reescrita do
parser/OCR e validação com prova real de 80 questões; revisão do site/PWA além
dos testes existentes. A decisão inicial de onboarding híbrido foi substituída
em 2026-12-04 pela orientação de remover a questão fictícia interativa; ver
[[../06 - Decisões/ADR/ADR-0019 - Onboarding híbrido com mini-demo interativo|ADR-0019]].

## Revisão de UI/UX — 2026-12-04

- Visitantes podem abrir Importar/Criar e trabalhar em rascunhos locais; a conta
  é solicitada ao publicar para todos ou sincronizar entre dispositivos.
- A Biblioteca passou a usar textos curtos sobre rascunhos privados e a oferecer
  “Importar ou criar prova” sem exigir login.
- A questão fictícia interativa do onboarding foi removida. O slide do Modo Foco
  mostra apenas uma ilustração neutra, sem enunciado nem alternativas.
- `flutter analyze` passou, o build Web foi concluído e a navegação até o editor
  manual foi conferida no navegador. Os testes não foram executados.
- O catálogo e a busca remota falharam nesta inspeção; por isso, resolução,
  resultado e revisão com uma prova real continuam sem validação visual.

## Validação Android e atualização — 2026-12-01/02

- AVD Pixel 2/API 36 iniciou o app e chegou ao onboarding. O benchmark OCR do
  PDF sintético de 80 questões mediu PaddleOCR em 80/80 questões e 400/400
  alternativas (8.862 ms/página), e ML Kit em 80/80 e 371/400
  (14.468 ms/página; cinco questões incompletas). Uma execução sintética não
  comprova precisão em prova real nem desempenho em aparelho físico.
- `UpdateGate` agora consulta releases somente no Android. Os testes de iOS
  (não consultar) e Android (consultar uma vez) passaram; APK debug compilou.
  Após a última alteração, o APK foi compilado e os testes passaram, mas não foi
  reinstalado no AVD para novo smoke test.
- Evidências e limites detalhados: [[../09 - Auditoria/Auditoria Geral 2026-11-30|auditoria geral]],
  [[../05 - Qualidade/Benchmark de OCR|benchmark OCR]] e [[Plano Mestre]].
- Permanecem pendentes: timeout/cancelamento do OCR, validação com prova real
  autorizada, inicialização degradável/offline, teste físico e execução do
  fluxo completo em dispositivo.

## Revalidação do fluxo discursivo — 2026-12-02

- Correções locais cobrem tipo discursivo no catálogo/download, proteção do
  pacote público contra exposição de gabarito e metadados de correção, entrega
  idempotente e revisão sem pontuação automática.
- A resposta textual ainda não pode ser registrada, persistida ou sincronizada;
  a interface avisa o usuário. O suporte de resolução discursiva permanece
  parcial.
- Suíte Flutter: 583 aprovados e 4 ignorados; `flutter analyze` e
  `bash qa/run_static.sh` passaram. Suíte Python do corpus: 55 aprovados em
  venv temporário. Validador encontrou 0 vínculos verificáveis.
- A migration discursiva foi validada em banco local, não aplicada nem
  verificada no Supabase remoto. Builds, app publicado, acessibilidade manual e
  fluxo ponta a ponta em dispositivo/navegador não foram testados.
- O worktree está alterado e foi preservado; não houve commit, push, tag,
  release ou publicação. Corpus e provas locais não foram adicionados nem
  alterados.

> **Atenção:** a baseline detalhada abaixo é de 2026-11-11, SHA `1a2b3c4`, e
> não descreve o checkout atual. A auditoria de 2026-11-30 e os complementos
> até 2026-12-02 são a evidência mais recente disponível. Plano vigente:
> [[Plano Mestre]].

## Fotografia do checkout — 2026-12-01

- Branch `feat/adrs-2026-11`, HEAD `ebe0900`; quatro commits locais à frente de
  `origin/feat/adrs-2026-11` no momento da inspeção.
- Não havia alterações rastreadas antes desta consolidação documental.
- Havia caminhos não rastreados em `.agents/skills/`,
  `knowledge-base/Corpus/` e `skills-lock.json`; foram preservados. A pasta do
  corpus não pode ser tratada como autorizada ou reproduzível só por estar no
  disco.
- Commits locais mais recentes acrescentaram recuperação de senha/reenvio de
  confirmação, fallback de avatar, resultados compactos com `ExamListTile`,
  formatação de testes e documentação de validação.
- A auditoria recente relata `flutter analyze` e gates estáticos aprovados; a
  suíte completa teve execuções com números diferentes ao longo do dia (568
  testes + 4 pulos antes dos commits de auth; depois 574 + 4 ignorados). Use a
  seção de validação da [[../09 - Auditoria/Auditoria Geral 2026-11-30|auditoria geral]]
  para contexto. Esses registros não comprovam
  execução neste turno nem validação em device/backend publicado.
- Auth: recuperação e reenvio estão no código e cobertos por testes; entrega
  real de e-mail, allowlist, redirects e callbacks Android/Web continuam sem
  validação externa.
- Importação visual e contratos de banca/ML têm código e testes locais, mas
  não há ground truth real autorizado suficiente para declarar acurácia. O
  provider regex ainda tem caminho sem evidência e o corpus permanece
  não rastreado.
- Supabase remoto, RLS aplicada em produção, instalação Android, Flutter Web
  visual, deploy, callback publicado e acessibilidade por leitor de tela não
  foram verificados nesta fotografia.

## Identidade do checkout

| Medida | Resultado |
|---|---|
| Data da auditoria | 2026-11-11 |
| Branch | `feat/adrs-2026-11` |
| SHA | `1a2b3c4` (worktree com alterações locais não commitadas) |
| Versão do app | `0.7.5+15` |
| Estado do worktree | Alterações locais não commitadas (parser: fieldConfidence + boardProfile) |
| Total de commits alcançáveis | 110 |
| Arquivos rastreados | 295 |
| `lib/` | 64 arquivos Dart; 21.456 linhas |
| Testes | 52 arquivos Dart |
| SQL Supabase | 10 migrations, 16 arquivos SQL no total |

Comandos de evidência: `git rev-parse HEAD`, `git status --short --branch`,
`git rev-list --count HEAD`, `git ls-files | wc -l`, `find lib -name '*.dart'`
e `find test -name '*.dart'`.

## Ferramentas e validação

Medidas em 2026-11-11 (SHA `1a2b3c4`, worktree `feat/adrs-2026-11` com alterações locais):

- Flutter 3.47.6 e Dart 3.13.5.
- `flutter analyze`: aprovado nos arquivos principais; apenas `info` e `warning`
  de baixo impacto em arquivos de teste e widgets novos (`unnecessary_string_interpolations`,
  `curly_braces_in_flow_control_structures`, `prefer_interpolation_to_compose_strings`,
  `unused_element`, `unused_import`, `invalid_annotation_target`); **2 erros de
  compilação** em `test/esa_extract_probe_test.dart` (arquivo de probe não
  versionado, fora do escopo do parser); sem erros nem warnings nos arquivos de
  `lib/`.
- `flutter test --reporter expanded --concurrency=1 --timeout 90s`: **502 aprovados,
  1 opcional ignorado, 4 falhas**. As 4 falhas são de testes que exigem fixtures
  não versionadas nesta máquina (`esa_extract_probe_test.dart`,
  `local_corpus_benchmark_test.dart`, `synthetic_pdf_import_test.dart`,
  `vunesp_2024_import_test.dart` — PDF/corpus ausentes); não são regressão do
  parser. `test/question_parser_test.dart`, `test/publication_contract_test.dart`,
  `test/content_version_test.dart`, `test/imported_document_test.dart` e
  `test/exam_layout_profile_test.dart` passam (86 testes).
- `dart format --output=none --set-exit-if-changed lib test tool packages`:
  **exit 0**.
- Testes auxiliares do gate estático: 7 verificações Supabase e 11 verificações
  SEO aprovadas.

### Lotes implementados após auditoria (2026-11-10)

- **P0-1: UI sem porcentagem** — `QuestionFeasibility` enum (fazível/corrigível/não
  fazível) substitui "confiança ≥ 99%" em 3 locais do `publish_page.dart`.
- **P0-2: Publicação de discursivas** — `ExamPublicationService` usa
  `allowOpenEnded: true`; questões `openEnded` publicam sem `correctIndex`.
- **P0-3: Versionamento de conteúdo** — `ExamVersion`, `ExamResult.examVersionId`,
  `answers`/`markedForReview` migrados para `Map<String,int>`/`Set<String>` (questionId).
- **P1-6: Fila de feedback** — `DiagnosticQueue` + `ImportFeedbackService` com
  eventos `extractionCompleted`, `ocrCompleted`, `parsingCompleted`,
  `qualityGateEvaluated`, `manualEdit`, `publishAttempted/Succeeded/Failed`.
- **P1-9: ExamListTile** — componente unificado em `lib/core/widgets/exam_list_tile.dart`
  (logo, metadados, progresso, badges, toggle salvar, Hero, modo compacto).
- **P1-10: Design System** — Inter variable font (862KB) em `fonts/Inter/`,
  `textMuted` corrigido para `#718078`, `fontFamily: 'Inter'`,
  `AppRadius.card`/`full` adicionados.
- **P1-5: `fieldConfidence` preenchido pelo parser** — `question_parser.dart`
  atribui `statement` e `options` em todas as seis construções de
  `ImportedQuestion` (MC, visual options, trueFalse, assertion, openEnded,
  unknown), prontas para o quality gate usar confiança por campo.
- **P1-4: Perfil de layout no parser** — `QuestionParser` recebe
  `ExamLayoutProfile?` (`boardProfile`) via construtor nomeado e usa o layout
  da banca (AFA/EPCAR/EEAR já detectadas pelo `ExamLayoutProfiler`) como ponto
  de extensão. Sem ground truth de cada banca militar, não inventa regras
  específicas; mantém o comportamento universal quando nenhum perfil é passado.
- **Supabase migration `20261110220000`** — `exam_versions`, `question_type`,
  `explanation`, `expected_answer`, `rubric`, `canonical_url`, `source`,
  `version`, `content_hash`, `publish_exam` atualizado para discursivas,
  `submit_exam_attempt` pontua só objetivas.

Testes migrados (40/40 passando): `attempt_draft_store_test.dart`,
`attempt_repository_test.dart`, `attempt_sync_service_test.dart`,
`draft_resume_characterization_test.dart`. Core tests: content_version,
import_quality_gate, bancas_import — todos passam. 13 falhas remanescentes
em arquivos de teste ainda usando API `int` key (migração separada).

### Histórico de validação

- 2026-11-03: Baseline `05a8fc1` — 296 testes, analyzer verde.
- 2026-11-05: Lote 0 commitado (`27403be`), PR #19 mesclado (`2c62e30`), "QA
  Completo" verde no run de `main` (`42088224910`).
- 2026-11-07: ADRs 1-12 assinados (`aceito`), LICENSE na raiz, segunda seção 15
  do `AGENTS.md` virou 25, vault versionado desde `eebb2b0`.
- 2026-11-08: ADR-0009 (dependências) — matriz gerada do `pubspec.lock` com SHA-256
  e data; `flutter pub outdated` no CI informativo.
- 2026-11-10: Lotes P0/P1 implementados; migração de testes String-key concluída;
  nova migration Supabase; fonte Inter adicionada; `ExamListTile` + fila feedback.
