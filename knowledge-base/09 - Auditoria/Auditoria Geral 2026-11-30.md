---
tipo: auditoria
area: estado geral e corpus
status: PARCIAL
classificacao: BLOQUEADO
atualizado: 2026-11-30
---

# Auditoria geral — 2026-11-30 (atualizada em 2026-11-30)

## Escopo e limites

Fotografia do checkout local em `feat/adrs-2026-11`, com muitas alterações já
presentes antes desta auditoria. Nenhuma delas foi revertida. Não houve commit,
push, release, publicação, acesso ao Supabase remoto nem teste em dispositivo.
As provas e imagens locais do corpus não foram abertas nem alteradas.

Esta auditoria revalida os gates estáticos disponíveis, o site, os scripts e o
corpus presente no checkout. Não substitui os walkthroughs de cada fluxo, a
revisão de licença dos documentos nem as validações remotas e em aparelho.

## Corpus: versão reproduzível sem PDFs

### Proposta baseada na estrutura existente (não aplicada como decisão)

1. Manter no controle de versão apenas código, schemas, catálogo de fontes,
   manifests com IDs estáveis, URLs, SHA-256, proveniência e estado de licença,
   além de fixtures e ground truth sintéticos criados pelo projeto.
2. Tratar cada baseline como uma versão imutável do manifesto mais a versão do
   extrator/parser. `qa/update_corpus.py` materializa os documentos em
   `build/qa/military-exams` e valida o digest antes de aceitar o arquivo; os
   bytes ficam ignorados pelo Git.
3. Não versionar PDFs completos nem extrações automáticas. Ground truth real só
   pode ser versionado depois de autorização/licença explícita; se isso não for
   permitido, registrar apenas o identificador, digest, esquema e localização
   privada autorizada, sem conteúdo ou URL assinada no repositório.
4. Isolar o projeto do corpus como repositório de código sem dados e fixá-lo no
   app por um commit imutável, ou absorver seu código no repositório principal.
   A escolha do limite e a criação do primeiro commit/remote exigem autorização;
   o `.git` local atual não tem commits nem remote, então não há referência
   reproduzível a fixar.

Esta estratégia preserva a regra de não redistribuir provas e separa
reprodutibilidade do parser da permissão para compartilhar conteúdo. Neste
checkout, ela ainda não está implementada: `knowledge-base/Corpus/` continua
não rastreada no repositório principal, e os 23 vínculos verificáveis do
validador são metadados, não ground truth nem evidência de qualidade. O único
ground truth inequívoco disponível para testes é o sintético criado pelo
projeto. Não gerar anotações reais nem promover saídas automáticas para
referência sem autorização.

## Estado observado

| Área | Estado | Evidência atual |
|---|---|---|
| Compilação/análise Flutter | **Funcional no analyzer** | Revalidação completa: `flutter analyze` terminou sem issues. Isso não substitui os testes de execução nem valida PDFium. |
| Formatação Dart | **Quebrado** | `qa/run_static.sh` ainda encontra 27 arquivos que `dart format` alteraria; o comando foi somente de verificação e não reformatou esses arquivos. |
| Site | **Funcional no teste automatizado** | Testes Node do site: 12 passaram, 0 falharam. Isso não valida Flutter Web nem navegador visual. |
| Testes Flutter | **Parcial** | Revalidação: 561 passaram e 4 foram pulados por dependerem de corpus local/opcional. Os testes com PDFium e as verificações de estrutura sintética, VUNESP, ITA e ENEM passaram; a extração real da ESA continua não verificada sem o PDF local. |
| Testes Python do corpus | **Funcional no sintético** | Em 2026-11-30, a dependência foi limitada a PyMuPDF 1.x; instalação em venv temporário e `pytest -q` passaram (55 testes). O benchmark sintético mede 1,0 após corrigir a associação de assets. Ground truth real continua ausente; não é evidência de qualidade em provas reais. |
| Catálogo/manifesto do corpus | **Parcial** | 98 linhas de manifesto, 97 PDFs brutos locais, 67 JSON normalizados e 2 arquivos em ground truth. O verificador encontrou 23 provas com vínculo verificável e não reportou erro. |
| Caminho padrão do corpus | **Corrigido nesta rodada** | O corpus atual está em `knowledge-base/Corpus/prova-social-corpus`; os defaults antigos apontavam para `/home/nikolas/Corpus/prova-social-corpus`, que não existe nesta máquina. `qa/run_incremental_corpus.sh` e o validador agora usam o caminho do checkout. |
| Integridade do validador | **Corrigido nesta rodada** | JSON normalizado inválido era ignorado silenciosamente. O validador agora retorna erro e o novo teste de regressão passa. |
| Matriz de dependências | **Corrigido nesta rodada** | O gate encontrou a matriz desatualizada após as alterações de dependências; foi regenerada a partir do `pubspec.lock` atual e `--check` passou. |
| Repositório do corpus | **Não verificável/reprodutibilidade bloqueada** | Existe um `.git` aninhado sem commits; o repositório principal mostra `knowledge-base/Corpus/` como não rastreado. Assim, a implementação e os dados do corpus não são parte reproduzível do checkout versionado. |
| Supabase/RLS, Auth e deep links em produção | **Não verificável** | Exigiria ambiente remoto e/ou dispositivo; não foi feito acesso remoto nesta auditoria. |
| Android/APK, Flutter Web e fluxo ponta a ponta | **Não verificado** | Analyzer não tem erros, mas os testes completos não estão verdes; builds e fluxos em dispositivo/navegador não foram executados. Nenhum artefato foi publicado. |

### Observação sobre dados do corpus

O `.gitignore` do corpus exclui documentos brutos e saídas automáticas. Isso é
coerente com a regra do produto de não redistribuir provas completas, mas deve
ser preservado quando a fronteira do repositório for resolvida. Não adicionar
PDFs brutos ou saídas automáticas ao repositório principal. O estado atual não
permite concluir que os documentos locais têm autorização para republicação.

## Correções executadas

1. Corrigido fechamento de widget em `lib/features/quiz/quiz_ui.dart` e import
   de `ValueListenable` em `lib/features/quiz/quiz_timer.dart`.
2. Corrigida referência ao tipo `MLEvidence` no provider e teste do classificador.
3. Atualizados os defaults dos scripts de QA para localizar o corpus deste
   checkout sem depender de caminho absoluto por máquina.
4. O validador de associação passou a falhar explicitamente para JSON inválido;
   adicionado teste executável pelo gate estático.
5. Adicionado README ao pacote Python, que era referenciado em `pyproject.toml`
   mas não existia.
6. Reconstruída a API de `exam_metadata_suggester.dart`, removidas as cópias
   duplicadas sem descartar as assinaturas extras da primeira seção local,
   restauradas as heurísticas/helper ausentes e adicionado o adaptador de API
   usado pelo perfil de layout e pelo provider. Ajustadas normalização e
   identificação de caderno/colorido para os casos cobertos pelos testes.
7. Restaurada a busca externa contextual quando a busca do catálogo fica vazia,
   com domínios HTTPS de fontes conhecidas, feedback de erro e progresso; removido
   o duplicado de importação JSON não chamado e limpos avisos do analyzer nos
   arquivos tocados.
8. No perfil visitante mobile, incluído um CTA explícito de login. Corrigido o
   `NavigationRail` desktop para não combinar `extended` com rótulos incompatíveis
   e para manter largura finita no item da conta; os testes de navegação e perfil
   passaram em 320 px e 1280 px.
9. O teste de resultado em branco agora identifica o contador “Em branco” pelo
   próprio rótulo, evitando confundir o valor 5 com outra métrica da tela.
10. Regenerada a matriz de dependências e confirmado que ela corresponde aos
    manifests atuais.
11. Realizada limpeza do checkout: `flutter clean` removeu `build/` (2,6 GB)
    e caches Dart; removidos os dois logs de build antigos e o `node_modules/`
    da raiz, que continha apenas Supabase CLI 2.120 sem manifesto nem chamadas
    no projeto (o CLI global 2.122 permanece disponível). `flutter pub get
    --offline` restaurou a resolução Dart sem recriar os artefatos de build.
12. Movido o relatório de baseline de `docs/benchmark/` para
    `knowledge-base/05 - Qualidade/`, corrigido o antigo README que apontava
    para documentação externa abandonada e atualizado o índice do vault.
    PDFs e corpus locais foram preservados por serem usados por testes e por
    ainda dependerem de decisão de licença/versionamento.
13. O bootstrap de `flutter test` agora disponibiliza o índice de assets
    PDFium gerado pelo Flutter no caminho consultado por `pdfium_dart`; o teste
    de limite de páginas e as extrações PDF deixaram de falhar por ausência de
    `libpdfium.so`.
14. Revisado o diff do parser: as mudanças que divergiam do fingerprint eram
    equivalentes em comportamento (bloco com chaves e construção equivalente
    de regex). Atualizados os fingerprints após os testes estruturais completos
    do PDF sintético e do VUNESP. Isso não transforma o PDF VUNESP em ground
    truth integral nem altera seu status de licença não verificada.
15. O teste OCR do ITA valida o SHA-256 do manifesto e agora é pulado com
    mensagem explícita quando o PDF local não está preparado. Foi executado
    com o PDF oficial temporário, cujo hash conferiu, e o arquivo foi removido
    ao final da validação.
16. O probe da ESA deixou de executar em toda a suíte: agora é opt-in, grava o
    texto em `build/qa/esa-2024-extract.txt` e tem asserções mínimas de leitura.
    A execução real continua pendente porque o endpoint oficial falhou por
    TLS/DNS neste ambiente; nenhum timeout foi declarado resolvido por medição.
17. A instalação do pacote Python do corpus revelou que `PyMuPDF>=1.24`
    resolvia para 2.x, trazendo uma dependência ONNX não usada e de download
    pesado. O limite `<2` manteve a API 1.x do extrator. A suíte então expôs que
    `_linear_items` listava imagens/tabelas antes do texto, causando vínculos
    errados de assets e score sintético 0,915. A ordem dos blocos foi
    preservada; 55 testes passaram e o benchmark sintético retornou 1,0.

O provider regex ainda contém um caminho que retorna `null` para evidência,
portanto a nova API não significa que a fusão regex/ML esteja integrada. As
correções também não validam o benchmark OCR de corpus real.

## Verificações executadas

- `python3 tool/test_validate_corpus_answer_links.py`: passou (1 teste).
- `python3 qa/validate_corpus_answer_links.py`: passou; 23 vínculos verificáveis.
- `python3 -m compileall -q src tests` dentro do pacote corpus: passou.
- Instalação `.[dev]` e `pytest -q` do pacote corpus em venv temporário:
  passaram (55 testes). A avaliação em prova real ainda depende de ground truth
  autorizado.
- `ruff format --check` e lint focado no parser passaram. `ruff check src tests`
  amplo ainda aponta 26 achados de lint no pacote; eles não foram ampliados para
  esta correção pontual.
- `flutter test test/core/ml/banca_classifier_service_test.dart`: passou (7).
- Testes direcionados do parser, Focus Mode, busca e classificador: passaram (47).
- `flutter test`: 561 passaram e 4 foram pulados. Passaram os testes do PDF
  sintético (80 questões e alternativas determinísticas), VUNESP (80 questões,
  casos de alternativas visuais e páginas fonte), ENEM 2025 (90 questões),
  extração visual e caminho OCR do ITA. Três pulos são benchmarks/probes que
  dependem do corpus local ou de ativação explícita; o quarto é o teste ITA
  após remover o PDF temporário. A extração ESA real ainda não foi medida: o
  arquivo não está local e o endpoint oficial não pôde ser acessado com TLS/DNS
  válidos. O ground truth integral autorizado e a estratégia de versionamento
  do corpus continuam pendentes.
- `flutter test test/synthetic_pdf_import_test.dart` e
  `flutter test test/vunesp_2024_import_test.dart`: passaram após revisar os
  resultados estruturais e atualizar o fingerprint do parser.
- `flutter test test/visual_option_image_extractor_test.dart` e
  `flutter test test/enem_2025_import_test.dart`: passaram com PDFium; o teste
  ENEM verificou as 90 questões no PDF local não versionado.
- `flutter test test/ita_scanned_ocr_flow_test.dart`: passou com o PDF oficial
  ITA cujo SHA-256 coincide com o manifesto; depois, o caminho sem fixture foi
  repetido e pulou explicitamente.
- `flutter analyze`: passou sem issues após as correções.
- `git diff --check`: passou.
- `python3 tool/test_docs_links.py`: passou após esta rodada (268 arquivos,
  1.854 links relativos e 621 wikilinks).
- `flutter test test/ux/navigation_editor_test.dart`: passou (22 testes),
  incluindo visitante/login em viewport mobile e desktop.
- `flutter test test/scoring_definitions_characterization_test.dart --plain-name
  'branco é apresentado como revisão, nunca como erro'`: passou após tornar o
  finder específico do contador “Em branco”.
- `python3 tool/test_docs_links.py`: passou após reorganização (267 arquivos,
  1.854 links relativos, 620 wikilinks).
- Testes Node do site: 12 passaram.
- `flutter analyze`: passou sem issues.
- `dart format --output=none --set-exit-if-changed lib test tool packages
  integration_test`: ainda falha em 27 arquivos; a formatação global foi
  deliberadamente deixada para um lote separado, sem reformatação ampla.
- `python3 tool/generate_dependency_matrix.py --check`: passou depois de
  regenerar `knowledge-base/05 - Qualidade/Matriz de dependências.md`.
- `flutter clean` + `flutter pub get --offline`: passaram; a pasta `build/`
  ficou removida e a resolução Dart foi recriada (72 KB em `.dart_tool/`).
- `flutter analyze` depois da limpeza: passou sem issues.
- `bash qa/run_static.sh`: executado; o site (12 testes), analyzer,
  documentação e testes do validador passaram. Na execução, o gate acusou a
  matriz antes da regeneração e os 27 arquivos fora do formato; a checagem da
  matriz passou quando repetida após a regeneração.
- `flutter test test/ux/focus_responsive_test.dart`: passou após restaurar a API.
- `pip install -e ".[dev]"` em ambiente temporário: metadados passaram após
  adicionar o README, mas o download do wheel PyMuPDF foi interrompido; testes
  Python do corpus não executados.
- `git diff --check`, formatação dos arquivos Dart tocados e `bash -n` dos
  scripts alterados: passaram.

## Plano priorizado

### P0 — Restaurar um checkout verificável

1. Reproduzir o probe ESA em ambiente com o PDF oficial local e validar a
   duração/saída antes de declarar esse caminho verificado. Não contornar o
   erro TLS/DNS nem atualizar expectativa de extração sem ground truth.
2. Corrigir os contratos ainda incompletos de evidência de banca/ML; não aceitar
   predição automática sem calibração validada e não deixar o provider regex
   retornar sempre `null`.
3. Formatar os 30 arquivos restantes sinalizados pelo gate global, revisando
   cuidadosamente as alterações locais preexistentes antes de cada lote.
4. Executar novamente os gates Flutter completos e validar os fluxos em
   dispositivo/navegador.
5. Confirmar em teste que respostas persistem e retomam após falha, sem depender
   da sincronização remota.

### P1 — Tornar o corpus confiável e reprodutível

1. Decidir a fronteira do corpus: submódulo, subárvore versionada ou dependência
   externa documentada. Não criar commits nem incorporar o `.git` aninhado sem
   autorização do responsável.
2. Adicionar um conjunto de ground truth autorizado para layout real de duas
   colunas; os dois arquivos atuais são insuficientes para validar desempenho
   multibanca. Separar métricas de OCR, ordem, enunciado, alternativas e
   gabarito; não chamar contagem de questões de precisão.
3. Executar benchmark ponta a ponta com ground truth real autorizado depois de
   instalar dependências em ambiente reproduzível. Registrar versão do
   extrator, hash, status de revisão, origem e métricas por documento. A suíte
   sintética aprovada não substitui esse benchmark.
4. Endurecer falhas de ingestão: `normalize_all` não deve aparentar sucesso
   quando documentos falham; verificar assinatura/tipo real, hash informado,
   limites de PDF/ZIP e comportamento de retry. Adicionar testes para os casos
   de falha antes de alterar o pipeline.
5. Manter apenas manifests, schemas, código e fixtures permitidas no Git; manter
   PDFs completos e normalizações locais fora do produto e fora da distribuição.

### P2 — Fechar lacunas de produto e operação

1. Revalidar sincronização offline, finalização/idempotência e conflitos com
   testes focados e de integração.
2. Executar testes locais de RLS e validar políticas contra o schema atual; o
   estado remoto permanece não verificável até haver ambiente autorizado.
3. Verificar login/deep links, acessibilidade, escala de fonte, redução de
   movimento e layouts mobile/desktop em navegador e aparelho.
4. Atualizar estado atual, roadmap e matriz de conformidade somente depois dos
   gates; as notas existentes têm baseline de 2026-11-11 e não representam este
   checkout.

## Critérios de saída

- `dart format --set-exit-if-changed` aprovado para o escopo.
- `flutter analyze` sem erros.
- Testes Flutter e teste Python do corpus aprovados em ambiente com dependências
  instaladas.
- Benchmark real permitido com ground truth revisado, métricas declaradas e
  evidência reproduzível.
- Nenhum PDF completo, segredo ou conteúdo sensível adicionado ao produto ou
  distribuído.
- Nenhum acesso remoto, commit, tag, release ou push sem autorização.

## Complemento UI/UX — 2026-11-30

### Correções executadas

- Removidos os módulos duplicados de quiz sem consumidores externos:
  `quiz.dart`, `quiz_actions.dart`, `quiz_advance_sheet.dart`, `quiz_common.dart`,
  `quiz_navigator.dart`, `quiz_status.dart`, `quiz_timer.dart` e `quiz_ui.dart`.
  A implementação ativa permanece em `quiz_page.dart`; a busca de referências
  em `lib/` e `test/` não encontrou imports ou exports desses módulos.
- Corrigidas ações sem destino real no perfil: “Sincronização” abre a
  Biblioteca, “Sobre o Prova Social” mostra informações da marca e a opção
  “Central de ajuda” foi removida enquanto não há uma central funcional.
- Removida da Biblioteca a promessa fixa “disponível offline”; a prova agora é
  identificada como “em andamento”. Em detalhes, a contagem de realizações
  aparece somente quando há pelo menos uma realização registrada.
- Removido `lib/features/publish/publish_page.dart.backup`. A auditoria
  anexada dizia que o arquivo não era versionado, mas `git ls-files` confirmou
  que era rastreado (histórico: `1251e56`); trata-se de snapshot antigo, sem
  consumidor, removido do checkout sem commit.

### Verificação da rodada

- Testes UX direcionados: 68 passaram, incluindo perfil, biblioteca, detalhes
  de prova e layout ampliado.
- `flutter analyze`: sem issues.
- `git diff --check`: passou.
- Busca de referências aos módulos de quiz removidos: sem resultados.
- Nenhum commit, push, tag ou publicação foi realizado.

### Escopo ainda pendente

Esta rodada não fecha a auditoria inteira. Permanecem para lotes próprios a
validação real de callbacks/deep links, os demais achados de importação e
discursivas, consistência de listas e comentários, e a verificação de login
contextual nos fluxos de compartilhamento/resultado. As pendências de ground
truth autorizado e de versionamento reproduzível do corpus, descritas acima,
continuam sem solução; as melhorias de UI não alteram essa avaliação.

## Complemento QA/UX — 2026-12-01

- Corrigida a ausência de fallback quando a foto de perfil remota falha.
  `ProfileAvatar` mantém o ícone de pessoa para visitante/sem foto e retorna a
  ele após erro de carregamento; é usado no cabeçalho e no perfil.
- Resultados da busca agora usam `ExamListTile` compacto em vez de uma versão
  paralela de `ListTile`, preservando abertura da prova e reduzindo duplicação
  de apresentação. Outras linhas de estados locais/downloads ainda têm ações
  próprias e não foram convertidas.
- Sete testes Dart preexistentes foram formatados para desbloquear o gate
  global, sem alteração intencional de comportamento.
- Verificações após as alterações: `bash qa/run_static.sh` passou; `flutter
  test` passou com 568 testes e 4 pulos; `flutter analyze` sem issues; testes
  focados de avatar, navegação e busca passaram. `git diff --check` e links da
  documentação também passaram.
- O diretório de corpus segue fora do controle de versão por conter PDFs
  completos; o validador executável achou zero vínculos verificáveis no corpus
  disponível ao repositório. Ground truth autorizado e estratégia de
  versionamento continuam bloqueios reais, não tratados por fixtures sintéticas.
- As alterações desta continuação foram registradas em commits locais; nenhum
  push foi feito.

## Complemento Autenticação — 2026-12-01

- Fechado localmente o fluxo de recuperação de senha: `AuthGate` observa
  `passwordRecovery`, `PasswordRecoveryPage` valida e confirma a nova senha e
  `AuthRepository` chama `updateUser`. Códigos conhecidos de link expirado ou
  inválido levam a uma tela com orientação para voltar à entrada.
- Quatro testes cobrem a abertura da tela pelo evento, callback expirado,
  confirmação da senha e sessão de recuperação expirada. `flutter analyze` e
  a suíte Flutter completa passaram.
- `bash qa/run_static.sh` passou nesta rodada. A validação atual do corpus
  encontrou zero vínculos verificáveis; isso não é métrica de qualidade da
  extração nem substitui ground truth autorizado. Os números na tabela acima
  permanecem o retrato histórico de 2026-11-30.
- A verificação global de `dart format` percorreu 172 arquivos sem alterações;
  o comando emitiu um aviso de resolução de `flutter_lints` ao ler o pacote
  `packages/paddleocr_android`, sem falhar.
- O redirect e o manifesto existentes não foram alterados. A entrega de e-mail,
  allowlist remota e abertura do callback com app fechado/aberto em Android ou
  navegador continuam não verificáveis neste ambiente.
- O reenvio de confirmação foi implementado via `OtpType.signup`, com feedback,
  cooldown local e tratamento de rate limit. Dois testes novos cobrem sucesso,
  cooldown e bloqueio após rate limit; `flutter test --reporter compact` passou
  com 574 testes e 4 ignorados. `flutter analyze` e `bash qa/run_static.sh`
  também passaram; `dart format` verificou 173 arquivos sem alterações.
- Entrega real de e-mail, allowlist e callback publicado permanecem sem
  validação. Os commits são locais; não houve push, tag ou publicação.
