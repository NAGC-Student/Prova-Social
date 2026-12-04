---
tipo: plano
area: produto e engenharia
status: PLANEJAMENTO
atualizado: 2026-12-04
fonte_normativa: ../../AGENTS.md
---

# Plano Mestre — execução consolidada

Este é o **único plano vigente de execução** do Prova Social. O `AGENTS.md`
define os requisitos; este documento organiza o trabalho por dependências e
evidências. Auditorias, ADRs e planos antigos são fontes de contexto, não filas
paralelas de tarefas. Uma fase só muda para concluída quando seu gate tiver
evidência atual registrada em [[Estado Atual]] ou na nota de auditoria
correspondente.

## Como usar este plano

- Executar um lote pequeno e reversível por vez, respeitando as dependências.
- Antes de cada lote, conferir `git status`, o código e os documentos citados;
  não sobrescrever mudanças locais.
- Distinguir capacidade existente, correção implementada, teste automatizado,
  validação em dispositivo e validação remota. Uma não substitui a outra.
- Não introduzir requisitos dos rascunhos antigos como decisões. `AGENTS.md` e
  ADRs aceitos prevalecem; lacuna de produto ou arquitetura deve ser registrada
  antes de escolher uma solução.
- Não usar PDFs, saídas de OCR ou respostas sem autorização no produto ou no
  repositório. Nunca armazenar/redistribuir a prova completa.
- Não fazer commit, push, tag, release, publicação ou alteração remota sem
  autorização explícita do responsável.
- Não declarar qualidade de parser/ML com corpus sintético. Amostra ou
  ground truth insuficiente significa **inconclusivo**.

## Fotografia inicial desta consolidação

Checkout observado em 2026-12-01: branch `feat/adrs-2026-11`, HEAD `ebe0900`,
quatro commits locais à frente de `origin/feat/adrs-2026-11`. O worktree não
tem alterações rastreadas; há arquivos e diretórios não rastreados em
`.agents/skills/`, `knowledge-base/Corpus/` e `skills-lock.json`. Eles foram
preservados e não fazem parte deste plano documental.

Os quatro commits mais recentes implementam recuperação de senha e reenvio de
confirmação, avatar com fallback, busca compacta com `ExamListTile`, formatação
de testes e atualização da auditoria. A
[nota de auditoria geral](../09%20-%20Auditoria/Auditoria%20Geral%202026-11-30.md)
registra os limites e os resultados
relatados. A fotografia inicial não repetiu testes nem validou backend,
dispositivo, navegador ou publicação; o complemento de 2026-12-01/02 adiciona
testes direcionados, build Android e benchmark sintético em AVD, sem validar
backend remoto, aparelho físico, navegador ou publicação.

### Estado conhecido e limites

| Área | Estado inicial para o plano | Evidência/limite |
|---|---|---|
| Auth | Implementada em parte; validação externa pendente | Recuperação, reenvio e callbacks de erro estão no código e têm testes. Entrega real de e-mail, allowlist, redirect e callback Android/Web continuam não verificados. |
| Navegação e interface de prova | Componentes e fluxos existem; cobertura de ponta a ponta incompleta | `NavigationBar`/`NavigationRail`, timer ocultável, revisão da entrega e estados de tentativa estão no código. Não inferir validação manual em aparelho. |
| Tentativas/offline | Parcial | Persistência local e retomada têm implementação/testes; conflito, crash e entrega real com falha de rede ainda precisam de validação integrada. |
| Importação visual | Parcial | Visual Document Engine, assembler e testes sintéticos existem. Benchmark Android no AVD: PaddleOCR 80/80 questões e 400/400 alternativas; ML Kit 80/80 e 371/400. Não equivale ao critério de 80 questões em prova real autorizada com ordem, alternativas, imagens e revisão humana. |
| Evidência de banca/ML | Contratos e componentes locais presentes; sistema não comprovado | Classificador linear, janela de entrada, contratos de fusão e testes estão no código. Provider regex ainda tem caminho sem evidência; corpus/labels autorizados, calibração e benchmark conclusivo faltam. |
| Corpus | Bloqueio de reprodutibilidade e licença | `knowledge-base/Corpus/` está não rastreado e contém material local; não presumir autorização. Não mover, versionar ou publicar documentos como parte de uma tarefa técnica comum. |
| Backend/RLS | Parcial/não verificável remotamente | Migrations e testes locais existem; estado remoto e políticas aplicadas não foram confirmados nesta rodada documental. |
| Acessibilidade/UI | Parcial | Testes de contraste cobrem tokens declarados; leitor de tela, ordem de foco, composição de alpha e verificação física de hit targets permanecem limites. App dark-only pelo ADR-0001. |
| CI e qualidade | Resultados recentes favoráveis com pendências de escopo | Auditoria relata analyzer, QA estático e suíte Flutter recentes aprovados, com pulos e limites descritos. Revalidar antes de declarar um gate concluído para uma mudança futura. |
| Web, APK e release | Não verificado em produção | Sem validação atual de build publicado, instalação, callback real ou deploy. Nenhuma release foi criada. |

## Sequência única de execução

### Lote 0 — Baseline confiável e rastreabilidade

**Objetivo:** partir de uma fotografia reproduzível, sem confundir commits
recentes, documentos antigos e estado remoto.

1. Confirmar branch, HEAD, estado do worktree e arquivos não rastreados antes de
   cada mudança; preservar o corpus e a skill local.
2. Reconciliar números e datas divergentes nas notas antigas usando o estado
   atual do checkout. Registrar comandos, contagens, pulos e limitações na
   auditoria, sem reescrever `docs/historico/`.
3. Manter uma tabela por requisito com estado separado: código, teste
   automatizado, dispositivo/navegador e backend remoto.
4. Confirmar que os gates usados pelo CI cobrem formatação, análise, testes
   Flutter, SQL permitido e testes do site; resolver divergência entre a
   verificação global e o gate estático antes de usar “verde” como critério.

**Saída:** baseline datada, reproduzível e sem afirmação de validação que não
tenha sido executada. Não requer alterar código de produto.

### Lote 1 — Tentativa, retomada, entrega e Focus Mode

**Dependências:** contratos atuais de tentativa e decisões aceitas nos ADRs.

1. Caracterizar respostas locais por `questionId`, persistência imediata,
   retomada do ponto salvo, versões de conteúdo e preservação ao fechar/retomar.
   Manter o port e a persistência aprovados no ADR-0004; não introduzir SQLite
   sem nova decisão.
2. Cobrir falha de processo/rede, fila de sincronização, repetição idempotente,
   troca de sessão e conflito. Não descartar tentativa pendente nem duplicar
   entrega.
3. Completar testes comportamentais de seleção de alternativa, navegação
   anterior/próxima/direta, marcação para revisão, timer total e por questão,
   ocultar/revelar, modal contextual e confirmação explícita de finalização.
4. Manter feedback de seleção no primeiro frame; respeitar redução de
   movimento sem remover o estado visual; estados não dependem só de cor.
5. Criar cobertura de integração do caminho crítico
   **importar → revisar → publicar → resolver → finalizar → retomar** com
   conteúdo sintético criado pelo projeto.
6. Manter a lacuna discursiva explícita: hoje o app não captura nem persiste
   resposta textual. Definir o modelo local/remoto e a revisão humana antes de
   declarar suporte a resolução discursiva; não pontuar automaticamente.

**Gate:** respostas sobrevivem a retomada e falha temporária; entrega é
idempotente; nenhum fluxo finaliza ou apaga dados sem ação explícita; testes
nomeados cobrem os contratos críticos. Falhas de rede e lifecycle nativo que
dependem de dispositivo ficam identificadas como validação separada.

### Lote 2 — Importação fiel, revisão humana e proveniência

**Dependências:** corpus permitido e referência estrutural verificável. ADR-0006
mantém câmera/imagem fora do escopo atual; ADR-0007 regula licença e fixtures.

1. Preservar extração por página, coordenadas/blocos quando disponíveis,
   ordem, continuidade, fórmulas e imagens; usar caminho visual quando a
   evidência estrutural exigir, sem substituir indiscriminadamente o parser
   textual.
2. Revisar a integração do Visual Document Engine ao fluxo real: roteamento,
   limites de memória/isolates, referências a assets, estados de incerteza e
   revisão humana. Não armazenar nem redistribuir PDF original.
3. Tornar falhas de ingestão explícitas: tipo real, tamanho/páginas, corrupção,
   cancelamento, timeout, limpeza de temporários e retry. Medir a disponibilidade
   e o lifecycle do OCR por plataforma antes de otimizar ou remover um motor.
4. Validar estrutura, não apenas contagem: quantidade, ordem, enunciado,
   alternativas, questões discursivas, gabarito oficial/ausente, imagens,
   continuidade e instruções que não podem virar questão.
5. Sinalizar incerteza por campo e exigir confirmação humana antes da
   publicação. Nunca inferir gabarito nem apresentar confiança numérica sem
   calibração comprovada.
6. Obter autorização e congelar um conjunto real de avaliação de 80 questões
   com gabarito estrutural adjudicado. Até isso ocorrer, resultados sintéticos
   demonstram somente comportamento de teste, não acurácia real.
7. Resolver a fronteira reproduzível do corpus sem incluir provas completas:
   código, schema, manifest com ID/hash/proveniência/licença e fixtures
   sintéticas podem ser rastreados; PDFs ficam em armazenamento local
   autorizado. Não incorporar o `.git` aninhado nem publicar sem aprovação.

**Gate:** importação reproduzível e revisável no corpus permitido; critérios de
fidelidade medidos com numerador/denominador; conteúdo de origem rastreável;
nenhuma redistribuição de PDF. Sem ground truth real autorizado, declarar
explicitamente “inconclusivo”.

### Lote 3 — Metadados de banca: evidência, ML local e recursos

**Dependência:** Lote 2 para proveniência, split de avaliação e baseline de
importação. O classificador nunca pode alterar a reconstrução de questões.

1. Fechar o caminho regex/provider atualmente incompleto e integrar
   `RegexEvidence`, `MLEvidence` e `BancaDecision` pelas regras puras de fusão
   existentes. Evidência fraca ou conflito conduz a revisão; falha de ML não
   interrompe a importação.
2. Permitir aceitação automática por ML somente com modelo/registry compatíveis,
   classe calibrada e limites/margens selecionados em validação independente.
   Sem evidência suficiente, abster-se; não criar classe `unknown` artificial.
3. Usar fonte canônica declarada, labels confirmados, identificação por
   `source_group_id` e split por prova/grupo. Derivados da mesma prova não podem
   vazar entre treino, calibração, validação, teste e OOD.
4. Congelar normalização Unicode e janela de entrada compartilhando golden
   cases Python/Dart. Ajustar N e thresholds só com treino/validação; nunca com
   teste final.
5. Reportar separadamente classificador, política de decisão e fidelidade do
   importador. Informar numeradores, denominadores e intervalos; corpus
   insuficiente resulta em `inconclusive`, sem relaxar gates.
6. Antes de otimizar, medir baseline de recursos no dispositivo e workloads
   representativos. Comparar cold/warm e ML/regex no mesmo workload. PSS,
   throughput, latência e tamanho são medições distintas; fidelidade não pode
   ser sacrificada por desempenho.
7. Escolher Dart/ONNX e lifecycle nativo com base em evidência, sem criar pool
   preventivo. Definir lazy-load único, timeout, cancelamento por requisição,
   fallback regex e descarte seguro de buffers.

**Gate:** decisão reproduzível e auditável; nenhum falso senso de probabilidade;
importação continua via regex quando ML falha; paridade e métricas suficientes
demonstradas antes de qualquer aceitação automática em produção.

### Lote 4 — Auth, visitante e rotas externas

**Estado inicial:** recuperação e reenvio já foram implementados localmente;
redirect/callback e comportamento publicado permanecem sem validação externa.

1. Preservar navegação visitante e retorno à intenção após login em ação
   persistente/social.
2. Exercitar e-mail/senha, confirmação, recuperação e OAuth com app aberto e
   fechado; cobrir links inválidos/expirados, troca de conta e sessão existente.
3. Confirmar configuração Supabase, allowlist, Android URI e domínio oficial
   Web. Nunca aceitar `localhost` como destino de produção.
4. Separar teste de código de confirmação de entrega de e-mail e configuração
   remota; não declarar o circuito externo validado sem execução autorizada.

**Gate:** cada callback retoma no destino correto em plataforma suportada, erros
são compreensíveis e nenhum segredo privilegiado entra no cliente. Caso falte
ambiente remoto/dispositivo, deixar pendência explícita e evidência necessária.

### Lote 5 — Catálogo, busca, biblioteca, perfil e acessibilidade

**Dependências:** dados reais e estados de carregamento/erro definidos.

1. Verificar cada lista contra `ExamListTile`, mantendo componentes diferentes
   quando ações ou semântica realmente diferirem; não converter por semelhança
   visual apenas.
2. Confirmar cinco destinos no mobile (Início, Explorar, Publicar, Biblioteca,
   Perfil) e o modelo equivalente com `NavigationRail` no desktop. Preservar
   instâncias/estado das telas ao alternar destinos e breakpoints.
3. Conferir hierarquia da Home conforme `AGENTS.md`: busca, continuar,
   recomendações reais, assuntos seguidos, recentes e estado vazio. Distinguir
   carregamento, erro, desconexão, sem resultados e filtros sem correspondência.
4. Cobrir busca concorrente: resposta antiga não pode substituir o resultado
   da consulta atual; consulta e filtros permanecem após erro quando possível.
5. Conferir avatar com fallback, perfil visitante, estados locais e ações que
   têm destino real. Preservar o que já foi corrigido nos commits recentes.
6. Conferir hierarquia do resultado usando somente métricas reais, separar
   erradas de brancas e revisar/hierarquizar ações posteriores. Remover da tela
   pública qualquer ação de depuração como “Copiar resultado JSON”.
7. Conferir áreas interativas efetivas (alvo aproximado de 48×48 dp), ordem e
   rótulos semânticos, text scaling, overflow e redução de movimento. Não usar
   só dimensões declaradas como prova de hit testing.
8. Verificar seleção imediata e animação no primeiro frame; com movimento
   reduzido, retirar a transição mas manter o feedback estático. Validar estados
   do timer na árvore semântica sem expor o valor oculto.
9. Medir contraste dos pares de tokens declarados conforme o teste existente;
   manter registrado que alpha, imagens, gradientes e pixels renderizados não
   estão cobertos. App é dark-only (ADR-0001); site claro é validado
   separadamente.
10. Fazer revisão mobile pequeno e desktop, com TalkBack/VoiceOver e leitor de
   tela quando houver dispositivo disponível. A validação automatizada não
   substitui essa camada manual.
11. Depois dos fluxos e testes caracterizados, considerar extrações pequenas de
    componentes grandes (Home, publicação, Focus Mode e resultado), um fluxo
    por vez. Aplicar o critério de prontidão para refatoração global; não fazer
    reescrita big-bang nem extrair só para reduzir contagem de linhas.

**Gate:** conteúdo real e estados honestos; navegação não perde estado; controles
e mensagens acessíveis comprovados por testes apropriados e limites manuais
registrados. Não afirmar conformidade WCAG integral pelo teste de tokens.

### Lote 6 — Backend, RLS, dados sociais e moderação

**Dependências:** schema atual inspecionado e intenção de produto/privacidade
registrada. Não criar todas as entidades mínimas do `AGENTS.md` cegamente.

1. Executar testes locais de schema/RLS para leitura e escrita entre usuários,
   gabaritos privados, tentativas, bookmarks, comentários, denúncias e Storage
   que existam no schema atual.
2. Confirmar migrations, grants, RPCs e idempotência contra o estado local; não
   reaplicar migration remota indiscriminadamente.
3. Fazer smoke remoto somente em projeto/ambiente autorizado, após inspeção,
   com rollback e registro do resultado. Dados privados não entram em logs.
4. Só então avançar discussão por questão, comunidades sugeridas, ciclo de vida,
   denúncia, moderação e rate limiting conforme ADR-0010. Comunidades inativas
   ficam pesquisáveis/somente leitura e podem reabrir; não apagar
   automaticamente.
5. Antes de permitir edição/revisão de provas publicadas, definir os campos
   semânticos cobertos pelo hash SQL e pelo identificador local; adicionar
   testes de mudança em `topic`, `explanation`, `expected_answer` e `rubric`.
   Não presumir que os hashes precisam ser byte a byte iguais.

**Gate:** políticas testadas localmente; diferença entre estado local e remoto
conhecida; ações sociais não expõem dados privados; comunidades não precedem
contrato de moderação e identidade.

### Lote 7 — Distribuição, manutenção e observabilidade

**Dependências:** gates de produto acima e configuração real do provedor.

1. Alinhar CI/CD exclusivamente ao GitHub Actions; manter build Web e APKs
   reproduzíveis sem publicar automaticamente site ou release fora de condição
   prevista.
2. Auditar marca Flutter, ícone Android, manifest/PWA, favicon e ativos Flutter
   Web: registrar caminho, origem, gerador e resultado. Corrigir apenas após
   identificar fonte oficial; não substituir ativos por aproximação visual.
3. Validar APK universal e por ABI, checksums, SemVer, changelog e tamanho por
   artefato. Decisão de OCR/tamanho depende do benchmark, não de estimativa.
4. Testar instalação e atualização com release candidata; publicação exige
   autorização explícita.
5. Adicionar observabilidade apenas com decisão de privacidade: agregados sem
   texto de prova, resposta, token ou conteúdo pessoal; consentimento e retenção
   definidos antes de telemetria remota.

**Gate:** artefatos verificáveis, procedimento de rollback e publicação
autorizada; nenhuma telemetria captura conteúdo sensível.

## Itens explicitamente fora do plano atual

- Entrada por câmera/imagem: adiada pelo ADR-0006. Reabrir somente com decisão
  de produto, fluxo de extração próprio e revisão de licença.
- Aba para enviar/pesquisar imagens públicas: depende de autoria, licença e URL
  de origem (ADR-0007); galeria atual é somente leitura.
- Reescrita integral do app, adoção de React/Astryx ou abstração de ML genérica:
  sem decisão aprovada; não faz parte deste roadmap.
- IA paga para função estrutural, inferência automática de gabarito, conteúdo
  demonstrativo confundido com real e publicação automática: incompatíveis com
  os princípios do produto.
- Rebaixar gates de fidelidade/acessibilidade para atingir tamanho ou velocidade.

## Fontes consolidadas e destino

| Fonte | Destino nesta versão |
|---|---|
| `.kilo/plans/1794430768755-visual-document-engine-plan.md` | Incorporado ao Lote 2; decisões de preservação visual e revisão mantidas como critérios, implementação existente precisa ser revalidada. |
| `.kilo/plans/1794442218636-auditoria-ui-ux.md` | Achados convertidos em verificações do Lote 5; observações de código e linhas são históricas e não são status atual. |
| `.kilo/plans/1794499128782-local-ml-implementation-plan.md` | Contratos de proveniência, calibração, fusão, paridade, fallback, avaliação e recursos incorporados ao Lote 3; repetições e placeholders foram descartados. |
| `.kilo/plans/1794585514304-ux-animation-principles-plan.md` | Requisitos de navegação, feedback, hit testing, estados, timer, revisão e rastreabilidade distribuídos nos Lotes 1 e 5. Sugestões não aprovadas não viram decisão. |
| `.kilo/plans/1794601000000-plano-autoquestionante-uiux.md` | Método de evidência, gates, superfícies, acessibilidade, web e documentação incorporado aos Lotes 0, 5 e 7; perguntas ao responsável não são bloqueios automáticos quando o `AGENTS.md`/ADR já decide. |
| `knowledge-base/00 - Central/Fontes/Plano de Ação Mestre - fonte original.md` | Preservado como fonte original histórica; seus fatos e números não são atuais sem revalidação. |
| `AUDITORIA_PLANO_CORRECAO.md`, `docs/ROADMAP_EXECUCAO.md` e notas centrais antigas | Conteúdo e pendências úteis absorvidos; datas, estados e diretivas conflitantes ficam superados por esta sequência e pela auditoria atual. |

As fontes antigas são mantidas como histórico e rastreabilidade; não são filas
de execução independentes. O [Roadmap](Roadmap.md) aponta somente para este
plano. As notas de [auditoria geral](../09%20-%20Auditoria/Auditoria%20Geral%202026-11-30.md) e
[[../05 - Qualidade/Validação Atual|validação]] continuam sendo registro de
evidências, não planos alternativos.

## Registro de execução

Atualizar uma fase somente após trabalho efetivo. Registrar data, escopo,
arquivos, comandos executados, resultados, pulos, limites e pendências reais.
Não marcar um gate concluído com base na existência de código, em teste não
executado ou em relatório histórico.

### Triagem de itens simples — 2026-12-01

- Corrigido o README: o simulador do site agora é identificado como demonstração;
  a seção de escopo não afirma mais que discursivas são impossíveis, e informa
  que o estado remoto da migration não foi verificado.
- Atualizada a nota de importação para refletir o suporte local a discursivas,
  fila de feedback apenas local, valores `fieldConfidence` implementados,
  ausência de OCR por foto por decisão e falta de ground truth real autorizado.
- Marcada a seção de estado do scanner em `Fluxo de Entrada e Criação.md` como
  fotografia histórica de 2026-11-04.
- Atualizadas as notas centrais de visão geral, navegação/visitante e inventário
  de telas: snapshots antigos agora apontam para evidências recentes; a nota de
  navegação registra o que existe e separa callbacks externos não validados.
- Reconfirmado no código que já existem fallback de avatar, lista compacta de
  busca, recuperação/reenvio de auth, navegação mobile/desktop, timer ocultável
  e revisão contextual; não foram reimplementados.
- Não encontrei outra correção de código que seja ao mesmo tempo pequena,
  independente de decisão e segura de encerrar sem validação de backend ou
  dispositivo. Provider regex/ML, ground truth, fluxo offline ponta a ponta,
  RLS e callbacks publicados permanecem nos lotes maiores.
- Esta triagem alterou apenas Markdown. Nenhum teste de código foi executado;
  os resultados antigos permanecem datados na auditoria correspondente.

### Execução de fluxo discursivo — 2026-12-02

- Corrigidos o catálogo/download de questões discursivas, a filtragem de
  metadados de correção em pacotes públicos e a revisão idempotente após
  entrega. A UI informa que resposta textual não pode ser registrada nesta
  versão e não apresenta score automático para essas questões.
- A migration `20261202012326_discursive_attempt_review_and_question_kind.sql`
  foi testada no banco local, mas não aplicada remotamente.
- Evidências: Flutter 583 aprovados/4 ignorados; 28 testes direcionados;
  `flutter analyze`; `bash qa/run_static.sh` (formatação 173/0 alterações,
  analyzer, testes de configuração, documentação, validador e site); `pytest`
  do pacote corpus 55/55; `git diff --check`.
- Corpus: o validador encontrou 0 vínculos verificáveis. A suíte sintética
  aprovada não substitui ground truth autorizado. PDFs e saídas locais foram
  preservados.
- Pendências: persistência de resposta textual, alinhamento do escopo de hashes
  antes de editar provas versionadas, validação remota/dispositivo e fronteira
  reproduzível/licenciada do sub-repositório do corpus.
- Nenhum commit, push, tag, release ou publicação foi feito.

### Lotes A–C do plano UX primeiro contato — 2026-12-03

- **Lote A (onboarding):** quatro slides do ciclo, mini-demo real rotulado,
  ilustrações estáticas com `IgnorePointer`/`ExcludeSemantics`, barra inferior
  empilhada, rolagem e sem altura fixa
  (`lib/features/onboarding/onboarding_page.dart:24-55`, `:106-111`, `:410-414`;
  `lib/features/onboarding/onboarding_illustrations.dart:55-94`).
  Testes: `test/onboarding_flow_test.dart` (9) e
  `test/onboarding_responsive_test.dart` (4), incluindo 320×568 com texto 2×.
- **Lote B (confiança/visitante):** salvar persistente com login contextual e
  retomada, detalhe honesto, estados vazios do visitante, Perfil com destinos
  reais, “Ajuda / sobre” com versão real e login desktop fechável
  (`lib/features/home/home_page.dart:267-345` retomada; `:376-379` abre o login;
  `lib/features/home/exam_details.dart:219-261`;
  `lib/features/home/profile_page.dart:84-98`;
  `lib/features/home/sync_status_sheet.dart:21-60`;
  `lib/features/home/about_dialog.dart:7-21`;
  `lib/features/auth/auth_page.dart:38-47` fecha ao receber sessão e `:250-255`
  botão “Fechar”).
  Testes: `test/ux/save_exam_test.dart`, `test/ux/auth_page_test.dart`,
  `test/ux/navigation_consistency_test.dart`.
- **Lote C (primeiro contato/hierarquia):** `BrandLoading` no `AuthGate`, banner
  de atualização não bloqueante após onboarding, Home com largura máxima e sem
  card externo, Explorar sem título duplicado, remoção de navegação morta,
  glossário do fluxo, privacidade antes da escolha em Publicar e raio 12 em
  `StudySurface`
  (`lib/features/auth/auth_gate.dart:108-109`;
  `lib/core/update/update_gate.dart:41-101`;
  `lib/features/home/home_feed.dart:57-58`;
  `lib/features/search/search_page.dart:661`, `:672`;
  `lib/core/widgets/emerald_backdrop.dart:44`, `:77`).
  Testes: `test/ux/brand_loading_test.dart`, `test/ux/update_banner_test.dart`,
  `test/ux/home_layout_test.dart` e ajustes em busca/filtros/navegação.
- **Lote D (verificação):** suíte completa com 639 aprovados/4 ignorados,
  `dart format` 185/0, `flutter analyze` sem issues e `bash qa/run_static.sh`
  exit 0. Nenhum regressão de produto foi necessária. A matriz manual completa
  (tablet 800×1280, leitor de tela, aparelho físico, offline real e atualização
  real) permanece não verificada por falta de dispositivo/navegador.
- Grafo documental: [[Estado Atual]] foi atualizado com evidência; o onboarding
  híbrido ganhou [[../06 - Decisões/ADR/ADR-0019 - Onboarding híbrido com mini-demo interativo|ADR-0019]]
  com status **proposto**.
- Nenhum commit, `git add`, stash, push, tag, release ou publicação foi feito.

### Ajustes após feedback do responsável — 2026-12-04

- A questão fictícia interativa do slide de resolução foi removida; a ilustração
  do Modo Foco agora não contém enunciado nem alternativas. A decisão atualizada
  está em [[../06 - Decisões/ADR/ADR-0019 - Onboarding híbrido com mini-demo interativo|ADR-0019]].
- O visitante pode abrir Importar/Criar e manter rascunhos privados. Login é
  solicitado ao publicar para todos ou sincronizar entre dispositivos.
- Análise Flutter e build web passaram. Testes automatizados não foram
  executados nesta atualização.
- A busca/catálogo remoto falhou durante a prévia; Focus Mode e revisão com uma
  prova real continuam pendentes de inspeção.

### Pendências explícitas após os lotes A–D — 2026-12-03

Itens do plano que **não** foram resolvidos e não podem ser apresentados como
concluídos:

1. Pré-configuração de cronômetro antes de iniciar a prova (AGENTS §8); hoje os
   controles ficam dentro do Focus Mode.
2. Perfil completo com temas seguidos, atividade, publicados, coleções e
   estatísticas reais (AGENTS §6).
3. Aba de imagens de provas (ADR-0006/ADR-0007); a galeria existente é somente
   leitura e limitada a figuras extraídas do PDF.
4. Comunidades dinâmicas, moderação e busca social (ADR-0010).
5. Reescrita do parser/OCR e validação contra prova real autorizada de 80
   questões.
6. Revisão do site/PWA além de manter os testes existentes verdes.
7. Validação manual em tablet, leitor de tela, redução de movimento real,
   offline real e atualização real; não houve aparelho/navegador nesta rodada.

### Closeout verificável — 2026-12-04

Resolução parcial e verificável dos resíduos acima, sem implementar os recursos
de #5:

- **#3 raios do card de Publicar:** `_PublishChoice` usa `AppRadius.card`/`md`
  (`lib/features/publish/publish_page.dart:143,155,167`), com regressão em
  `test/ux/publish_choice_test.dart`.
- **#1 aproximação tablet/texto 2×:** `test/ux/profile_responsive_test.dart` e
  `test/ux/exam_details_responsive_test.dart` a 800×1280/texto 2×.
- **#2 sincronização local:** `test/ux/sync_sheet_local_test.dart` exercita a
  folha a partir do store local (contadores + “Sincronizar agora”), sem backend.
- **#4 ADR-0019:** mantido **proposto**; seções “Validação manual (pendente)” e
  “Decisão do responsável” adicionados.
- **Matriz manual:** [[../05 - Qualidade/Matriz Manual de Validação]] (M1–M7,
  todas `NÃO VERIFICADO`).
- **#5 fora de escopo:** cronômetro pré-prova, Perfil completo, aba de imagens,
  comunidades, parser/OCR e site/PWA não foram tocados; permanecem pendentes e
  dependem de ADR/ground truth/aparelho.

### Lote 1 — Cronômetro pré-prova — 2026-12-04

Primeiro lote do plano #5 (`.kilo/plans/1796350044196-plano-completo-item-5.md`):

- `FocusSetupPage` (`lib/features/quiz/focus_setup_page.dart`) configurada antes
  do Focus Mode, acionada por “Começar prova” no Detalhe.
- Editor reutilizável extraído (`lib/features/quiz/focus_timer_editor.dart`).
- Escolha salva com `FocusTimerSettings.save()`; “Começar sem cronômetro”
  disponível.
- Testes: `test/focus_timer_setup_test.dart`; suíte 648 aprovados/4 ignorados;
  analyze e `qa/run_static.sh` verdes.
- Próximo: Lote 6 (site/PWA).

### Lote 6 — Site/PWA e release — 2026-12-04

- Site/PWA já conformes (simulador/CTAs, manifest/ícones da marca, 12 testes).
- Release passa a gerar **APK universal** + ABIs + Web zip; gate de tamanho
  universal ≤ 90 MiB; `tool/test_supabase_build_config.py` exige os dois builds.
- `qa/run_static.sh` exit 0. Build real só no runner.
- Próximo: Lote 2 (Perfil completo) — requer backend/RLS; fatias locais primeiro.

### Lote 2 — Perfil completo (fatia local) — 2026-12-04

- `ProfileStats` + “Resumo neste aparelho” com contagens locais reais em
  `ProfilePage`; `HomePage` alimenta os números.
- Teste `profile shows real local counts` em
  `test/ux/profile_responsive_test.dart`; suíte 649/4; gates verdes.
- Pendente: temas seguidos, publicados e coleções (backend/RLS).
- Lotes 4/3/5 **bloqueados** por portões: ADR-0010 (moderação/produto),
  ADR-0006/0007 (licença) e ground truth autorizado de 80q.

### Banco — leva backend — 2026-12-04

- Lote 2 (temas/follows/coleções) já tinha schema+RLS; sem migration nova.
- Novas: `202612040001_communities.sql` (comunidades/membros/candidatos, RLS,
  `private.is_moderator()`) e `202612040002_media_rights.sql`
  (autoria/licença/URL em `media_assets`).
- `supabase/tests/social_schema.sql` cobre estrutura, políticas e RLS funcional.
- `bash scripts/local_db_test.sh` passa. Portões dos lotes 3/4/5 seguem exigindo
  decisão de produto/licença/ground truth antes do app.

### Lote 4 — Comunidades (app) — 2026-12-04

- `CommunityStore`/`SupabaseCommunityRepository` + `CommunitiesPage`
  (listar/criar/entrar/sair, status e membros, estados vazio/erro).
- Entrada “Comunidades” no AppBar da busca; `onSignIn` do `HomePage`.
- Testes `test/community_repository_test.dart`; suíte 652/4; gates verdes.
- Próximo: Lote 3 (aba de imagens) e Lote 5 (parser/OCR).
