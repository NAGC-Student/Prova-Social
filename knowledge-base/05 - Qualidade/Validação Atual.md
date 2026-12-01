---
tipo: area
area: qualidade e validação
status: PARCIAL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [test/, qa/, .github/workflows/flutter-ci.yml]
sha: 1a2b3c4d5e6f7890abcdef1234567890abcdef12
confianca: alta
atualizado: 2026-12-01
---

# Qualidade e Validação Atual

## Validação mais recente — 2026-12-01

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
  idempotência e entrega concorrente no PostgreSQL local dedicado.
- Teste focal de avatar e `test/ux/navigation_editor_test.dart`: passaram.
  `ProfileAvatar` agora exibe um ícone de pessoa quando a imagem remota falha.
- Resultados de Explorar usam `ExamListTile` compacto e mantêm navegação ao
  tocar; `test/ux/search_filters_test.dart` passou (10 testes).
- Passaram os testes do sintético (80 questões), VUNESP 2024 (80 questões,
  alternativas visuais e páginas fonte), ENEM 2025 (90 questões) e extração de
  alternativas visuais. Os fingerprints do parser foram revisados e atualizados;
  continuam sendo fingerprints de código, não ground truth de extração.
- `python3 tool/test_docs_links.py`: **268 arquivos**, 1.854 links relativos e
  621 wikilinks, sem problemas. `git diff --check`: passou.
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
crash, fluxo completo de publicação autenticada, migrações no backend ativo e
direitos de redistribuição.
