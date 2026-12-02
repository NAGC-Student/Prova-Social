---
tipo: area
area: estado atual
status: HISTÓRICO + ATUALIZAÇÃO PARCIAL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [pubspec.yaml, lib/, test/, .github/workflows/flutter-ci.yml]
sha: 1a2b3c4d5e6f7890abcdef1234567890abcdef12
confianca: alta
atualizado: 2026-12-02
---

# Estado Atual — baseline e fotografia recente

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
