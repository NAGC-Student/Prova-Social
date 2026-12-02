> **Fonte histórica consolidada (2026-12-01):** tarefas e requisitos aproveitados estão no [Plano Mestre](../../knowledge-base/00%20-%20Central/Plano%20Mestre.md), Lotes 1 e 5. Evidências de partida são antigas; sugestões não aprovadas e temas claros não substituem o `AGENTS.md`/ADRs. Não executar este plano em paralelo.

# Plano de Implementação — Princípios de UX e Animação (Prioridade P0)

**Base:** Análise do usuário + Auditoria existente (`.kilo/plans/1794442218636-auditoria-ui-ux.md`) + `AGENTS.md`
**Foco:** Usabilidade e Interação (P0) — Fitts's Law, Bigger Hit Areas, Doherty Threshold, Jakob's Law, Staging

---

## Mapeamento: Princípios P0 → Problemas Identificados

| Princípio P0 | Auditoria Relacionada | Arquivos Afetados | Cobertura |
|--------------|----------------------|-------------------|-----------|
| **Fitts's Law** | UI-16 (alvos de toque) | `app_theme.dart`, `quiz_page.dart`, `exam_list_tile.dart` | T4 |
| **Bigger Hit Areas** | UI-16, UI-08 | `_AlternativeTile`, `_NumberButton`, `_FocusActions` | T3, T4 |
| **Doherty Threshold** | UI-08 (feedback imediato), UI-03 (estados vazios) | `_QuestionContent`, `HomeFeed`, `SearchPage` | T3, T6 |
| **Jakob's Law** | UI-01 (navegação inferior), UI-02 (ícone padrão) | `home_page.dart`, `exam_list_tile.dart` | T1, T2 |
| **Staging** | UI-05 (cores Home), UI-06 (hierarquia resultado), UI-11 (estados só cor) | `home_page.dart`, `result_page.dart`, `exam_list_tile.dart` | T5, T6 |

**Classificação dos itens da auditoria:**

| Item | Status | Tarefa Responsável | Observação |
|------|--------|-------------------|------------|
| UI-01 Navegação inferior | Coberto integralmente | T1 | — |
| UI-02 Ícone padrão Flutter | Coberto integralmente | T2 | — |
| UI-03 Estados vazios | Parcialmente coberto | T6 (Home) + **T6b (SearchPage)** | SearchPage não endereçado |
| UI-04 ExamCard duplicado | Parcialmente coberto | T6 | Decidir após comparação real |
| UI-05 Cores Home fora do tema | Coberto integralmente | T6 | — |
| UI-06 Hierarquia resultado | **Não coberto** | **T6c (ResultPage)** | Tarefa explícita necessária |
| UI-07 Copiar JSON exposto | Fora do escopo P0 | — | Adiar para P1+ |
| UI-08 Feedback imediato | Parcialmente coberto | T3 (alternativas) | **Outros feedbacks identificados na auditoria devem ser inventariados; não marcar como resolvido até que todas ocorrências P0 sejam verificadas** |
| UI-09 Cronômetro não ocultável | Coberto integralmente | T7 | — |
| UI-10 Modal revisão contextual | Coberto integralmente | T8 | — |
| UI-11 Estados só por cor | Coberto integralmente | T5 | — |
| UI-12-14 Arquitetura | Fora do escopo P0 | — | Adiar para P1+ |
| UI-15-17 Acessibilidade | Parcialmente coberto | T5, T7, validação | Apenas critérios básicos P0 |

---

## Tarefas P0 — Ordem de Execução

### T1 — Navegação inferior (Jakob's Law) — **Bloqueante**
**Requisito:** `AGENTS.md` §4 Mobile — 5 destinos: Início, Explorar, Publicar, Biblioteca, Perfil

**Evidência atual:** `home_page.dart:36-43` usa `currentTab` int sem `BottomNavigationBar`; usa `IndexedStack` para preservar estado das abas.

**Ação:**
1. Inspecionar como `currentTab`, `HomeFeed`, `SearchPage`, `PublishPage`, `LibraryPage`, `ProfilePage` funcionam atualmente.
2. Preservar estados das telas ao alternar entre destinos — `IndexedStack` já faz isso; **manter**.
3. Substituir `BottomNavBar` customizado por `NavigationBar` nativo com 5 `NavigationDestination`.
4. **Usar uma única fonte de verdade para o destino selecionado** (ex: `currentTab` ou `PageController`).
5. **Manter Publicar como destino navegável**, preservando fluxo existente de publicação — não decidir depois da implementação.
6. **Estratégia responsiva explícita:**
   - Mobile: `NavigationBar`.
   - Desktop: `NavigationRail`, conforme o breakpoint já adotado no projeto.
   - Ambos devem controlar o mesmo estado canônico de destino.
   - `IndexedStack` deve continuar preservando as instâncias das telas.
   - Não introduzir `PageController` se a navegação atual não exigir páginas deslizáveis.
   - Verificar se `PublishPage` mantém estado durante alternância e se ações de publicação não são reiniciadas por reconstruções.
   - Verificar também se mudanças de breakpoint não recriam as telas.
7. Não introduzir sincronização paralela entre `currentTab`, `PageController` e estado de rota.
8. Não criar rotas/telas duplicadas.

**Restrições de preservação de estado entre breakpoints:**
- Manter o `IndexedStack` e suas cinco páginas em uma posição estável na árvore, fora das ramificações condicionais de `NavigationBar` e `NavigationRail`.
- O breakpoint deve alterar somente o componente de navegação e a disposição externa, não reconstruir a árvore das páginas.
- Manter chaves estáveis e evitar criar novas instâncias de páginas durante a troca de layout.
- Não duplicar `IndexedStack` em branches mobile e desktop.
- Se uma página depender de controllers ou subscriptions, verificar seu ciclo de vida durante a troca de breakpoint.
- Testar a preservação de estado após alternar mobile → desktop → mobile, incluindo consulta, filtros, scroll e publicação.
- **Não considerar a preservação comprovada apenas porque `currentTab` mantém seu valor.**

**Verificação de preservação real das instâncias:**
- Garantir que a troca entre `NavigationBar` e `NavigationRail` não recrie o `IndexedStack` nem suas páginas.
- Verificar se algum ancestral, chave ou branch condicional provoca desmontagem e remontagem das páginas.
- Não considerar a preservação de valores isolados como prova de preservação da instância.
- Quando possível, verificar identidade das instâncias e ciclo de vida de controllers, subscriptions e estados locais.
- Testar alternância repetida entre breakpoints enquanto cada página mantém estado próprio.

**Critério:** Alternar entre os 5 destinos não perde estado de telas já visitadas (pesquisa, filtros, scroll, progresso).

**Teste adicional de preservação real:**
- Alternar repetidamente entre os 5 destinos em sequência (ex: 1→2→3→4→5→1→3→5…).
- Verificar: estado de pesquisa e filtros permanece; posição de scroll permanece; estado de publicação permanece; navegação mobile e desktop seleciona o mesmo destino; não cria instâncias duplicadas nem reinicializa telas.
- **Testar mudança de breakpoint sem perda de estado.**
- Não considerar apenas a existência de `IndexedStack` como prova suficiente.

---

### T2 — Identidade visual e ícones (Jakob's Law + Staging) — **Bloqueante**
**Requisito:** `AGENTS.md` §3 — "Nunca voltar ao ícone padrão do Flutter no Android, PWA, favicon ou Flutter Web"

**Evidência atual:** `exam_list_tile.dart:201-212` e `home_page.dart:1337` usam `Icons.menu_book_outlined` como marca; `lib/core/widgets/brand.dart` já define `BrandIcon` e `BrandLockup`.

**Entrega 1 — Auditoria e correção dos usos de marca dentro do Flutter:**
1. Inspecionar `BrandIcon` em `lib/core/widgets/brand.dart` — confirmar API, tamanhos, cores e finalidade (marca vs ícone semântico).
2. Diferenciar ícones usados como **marca provisória** (violam identidade) de ícones **semânticos** (livro/prova/conteúdo — legítimos).
3. Substituir **apenas** ocorrências onde `Icons.menu_book_outlined` (ou genérico similar) é usado como identidade visual da marca.
4. Não substituir ícones semânticos legítimos (ex: ícone de "biblioteca" em tooltip).
5. **Não presumir que todo ícone de livro é uso indevido da marca.** A substituição deve ocorrer somente quando o elemento representa a identidade do produto, e não uma função semântica.

**Entrega 2 — Auditoria dos ativos de plataforma (separada da correção):**
6. Para cada ativo, registrar caminho, origem, mecanismo de geração, referência oficial e resultado da comparação. Não gerar ativos novos nem substituir arquivos sem verificar a origem e o mecanismo de geração:
   - `BrandIcon` / `BrandLockup` (Flutter)
   - Ícone Android (incluindo configuração adaptativa quando existente)
   - Favicon
   - `manifest.json` e ícones PWA
   - Ativos utilizados pelo Flutter Web
7. Se um ativo estiver incorreto, registrar a pendência e o procedimento necessário para corrigi-lo.
8. **Não declarar todos os ativos consistentes quando algum deles não puder ser verificado.**
9. **Não substituir arquivos por aproximações visuais ou por uma versão improvisada do símbolo.**
10. Todos devem usar símbolo da marca (livro aberto com traços verdes/neon).

**Critério:**
- Ausência de ícones genéricos usados indevidamente como identidade da marca; `BrandIcon` usado consistentemente para marca.
- Duas entregas separadas e documentadas:
  1. Usos de marca corrigidos no código Flutter.
  2. Ativos de plataforma verificados (com registro de caminho, origem, mecanismo de geração, referência e situação).
  3. Ativos inconsistentes ou cuja origem não pôde ser confirmada (pendências registradas).

---

### T3 — Feedback imediato na seleção de alternativa (Doherty Threshold + Bigger Hit Areas)
**Requisito:** `AGENTS.md` §8 — "Alternativas claras e com resposta instantânea ao toque"

**Evidência atual:** `_AlternativeTile` (quiz_page.dart:1062-1188) tem `AnimationController` de 120ms mas:
- `_scaleAnimation` só escala 1.0→0.97 (quase imperceptível)
- Sem mudança de cor/borda imediata no `onTap` — depende de `setState` no pai
- `setState` em `_QuestionContent` atualiza `selected` e reconstrói o tile

**Ação:**
1. Preservar mecanismo de estado atual (`setState` no pai) se for adequado — Flutter atualiza estado local sincronamente.
2. **A atualização do estado selecionado deve ocorrer no primeiro ciclo de atualização após o toque.**
3. No `_AlternativeTile`: usar `AnimatedContainer` para transições de fundo (`color`), borda (`border`) e escala (`transform`) com duração **80–120 ms**.
4. **Não definir a duração total da animação como requisito de latência da interação** — o feedback inicial precisa ser perceptível imediatamente, mesmo antes do término da animação.
5. **Especificação de comportamento (feedback vs latência):**
   - O estado selecionado deve ser atualizado sincronamente no callback de interação.
   - O primeiro frame renderizado após a atualização deve apresentar o estado selecionado.
   - A animação deve partir desse estado, sem aguardar operações assíncronas.
   - O ripple não pode ser considerado substituto do destaque persistente de seleção.
   - Com animações desabilitadas, remover a transição, mas preservar imediatamente fundo, borda e indicador de seleção.
   - Verificar se a composição com `Material`, `Ink` e `InkWell` realmente permite que o splash seja pintado acima do fundo animado.
   - Confirmar a API de `disableAnimations` disponível na versão Flutter do projeto antes de implementá-la.
6. **Estrutura da animação e ripple — composição dos widgets:**
- Definir a composição para evitar que o fundo opaco do `AnimatedContainer` esconda o efeito de tinta.
- Adotar uma única estrutura de interação, com um único responsável pelo gesto.
- **Antes de escolher a implementação definitiva:**
  - Avaliar uma composição baseada em `Material` com animação de cor e forma, mantendo `InkWell` como único responsável pelo gesto.
  - Verificar se o splash é efetivamente renderizado acima do fundo e dentro do clipping correto.
  - Não assumir que `AnimatedContainer` dentro da composição preserva automaticamente a visibilidade do ripple.
  - Se a composição escolhida não permitir o splash correto, alterar a estrutura em vez de aceitar feedback parcialmente funcional.
- Preferir composição baseada em `Material`/`Ink`/`InkWell` que mantenha o splash visível.
- A cor de fundo e a borda podem ser animadas, mas **não devem encobrir a camada de tinta**.
- Garantir `Material` e clipping compatíveis com o formato do tile (raio `AppRadius.md`).
- Usar um único responsável pelo gesto (um `InkWell`/`InkResponse`).
- Não combinar `InkWell`, `GestureDetector` e callbacks concorrentes para a mesma seleção.
- Usar cores de feedback derivadas do tema (`Theme.of(context).colorScheme.primary` com opacidade apropriada), respeitando opacidade e contraste.
- Verificar a animação com temas claro e escuro (app é dark-only, mas componentes devem suportar ambos).
- Verificar o estado selecionado e não selecionado com `disableAnimations`.
- **Validar visualmente o primeiro frame, a transição e o estado final.**
- **Confirmar que `disableAnimations` elimina somente a transição, não o feedback estático.**
7. Manter feedback visual perceptível sem depender exclusivamente da escala (cor de fundo + borda + ícone check).
8. Evitar sobreposição de gestos entre `InkWell` e outros detectores — usar um único `InkWell` wrapper.
9. Garantir efeito de tinta renderizado corretamente com estrutura de `Material` (ancestor `Material` ou `Ink`).
10. Respeitar `MediaQuery.disableAnimationsOf(context)` (ou `MediaQuery.maybeOf(context)?.disableAnimations`) — animações devem ser `Duration.zero` quando desabilitadas.
11. **Não** introduzir `ValueNotifier` ou `AnimatedSwitcher` sem necessidade comprovada.
12. Testar seleção, troca de alternativa e remoção da seleção, caso esse comportamento exista.
13. **Não impor uma cor de ripple fixa que prejudique contraste ou legibilidade.**
14. **Não introduzir mecanismos paralelos de estado para contornar uma atualização que o `setState` atual já resolve.**

**Critério:** Estado atualizado no primeiro frame após toque; destaque visual (cor, borda, escala, ripple) perceptível imediatamente; animação completa 80–120ms; comportamento correto com `disableAnimations`; ripple visível e acessível; sem conflito de gestos.

**Validação visual obrigatória:**
- Primeiro frame após seleção.
- Troca entre alternativas.
- Desseleção, se suportada.
- Ripple visível em toda a área clicável.
- `disableAnimations` respeitado sem eliminar o feedback visual estático.
- Nenhum callback duplicado ou disputa entre detectores de gesto.

---

### T4 — Alvos de toque ≥ 48×48 dp (Fitts's Law + Bigger Hit Areas)
**Requisito:** `AGENTS.md` §3 — "Alvos de toque: aproximadamente 48×48 px" (pixels lógicos/dp), §11

**Evidência atual:**
- `app_theme.dart:176-178` — `IconButtonThemeData(minimumSize: 48x48)` ✓
- `FilledButtonThemeData`/`OutlinedButtonThemeData: minimumSize: 48x48` ✓
- `_AlternativeTile`: `constraints: BoxConstraints(minHeight: 60)` mas largura total — área clicável = tile inteiro via `InkWell` wrapper
- `_NumberButton` (quiz_page.dart:1501-1568): 44px largura fixa, altura não definida explicitamente
- `_MobileQuestionStrip`: `SizedBox(width: 44)` → abaixo do mínimo
- `_FocusActions` botões: `OutlinedButton`/`FilledButton` usam tema ✓

**Ação:**
1. **Medir as regiões efetivamente interativas** (hit testing), não apenas propriedades declaradas.
2. Garantir mínimo de **48×48 dp para controles de toque**.
3. `_NumberButton`: garantir área clicável ≥ 48×48 dp via container `InkWell` com `constraints: BoxConstraints(minWidth: 48, minHeight: 48)`.
4. `_MobileQuestionStrip`: `SizedBox(width: 44)` → `48` mínimo; altura do `ListView` ≥ 48.
5. **No navegador numérico, preservar o tamanho visual compacto, ampliando a área interativa quando o layout permitir.**
6. Verificar restrições de layout, padding, clipping e hit testing — área clicável pode ser maior que conteúdo visual.
7. **Verificar que áreas ampliadas não se sobreponham às áreas de controles vizinhos.**
8. **O espaçamento de 8 dp é uma referência, não uma regra que justifique quebrar o layout.**
9. Verificar todos `IconButton`, `TextButton`, `InkWell` em `quiz_page.dart`, `home_page.dart`, `search_page.dart`.
10. Testar larguras reduzidas, scroll horizontal, clipping e limites do viewport.
11. Não aumentar indiscriminadamente elementos visuais: separar área clicável de apresentação visual.
12. **Se não for possível garantir 48×48 dp sem comprometer a densidade do navegador, preservar a área visual compacta e documentar a limitação real, sem declarar conformidade inexistente.**

**Critério — Testes de widget devem:**
- Obter a região efetivamente atingível pelo ponteiro.
- Simular toques nos limites da área interativa.
- Confirmar que o controle correto recebe o toque.
- Verificar ausência de colisão com controles vizinhos.
- Testar o navegador numérico com diferentes quantidades de questões e larguras de tela.
- **Validar dimensões e interação real (≥ 48×48 dp), não somente propriedades declaradas no widget.**
- Verificação manual em device.

**Distinguir nos relatórios:**
1. **Tamanho visual:** dimensões do conteúdo desenhado.
2. **Tamanho interativo:** dimensões do widget responsável pela interação.
3. **Área efetiva de hit testing:** região na qual o toque realmente alcança o controle.

**Comprovação do hit testing — separar explicitamente três medidas:**
- Dimensão visual do controle.
- Dimensão do widget interativo.
- Região efetivamente alcançável pelo hit testing.

**Nos testes:**
- Usar toques em coordenadas próximas às quatro bordas da região interativa.
- Confirmar que o callback do controle esperado é acionado.
- Testar coordenadas externas à região, quando aplicável.
- Verificar controles adjacentes para detectar sobreposição ou captura incorreta.
- Não considerar `getRect()`, `size` ou `minimumSize` isoladamente como comprovação de conformidade.

**Não assumir que um teste de widget que consulta apenas `size` comprova a área de hit testing.**

**Quando a geometria do layout impedir a expansão segura, documentar a limitação específica e não mascarar a não conformidade.**

---

### T5 — Estados identificáveis sem depender de cor (Staging + Acessibilidade)
**Requisito:** `AGENTS.md` §8 — "Estados respondida, não respondida e revisão não podem depender apenas de cor"

**Evidência atual:** `exam_list_tile.dart:317-325` usa cor para `inProgress`/`completed`/`saved` sem badge/ícone textual; `_NumberButton` já usa ícone `check` + borda amarela ✓; `_QuestionStatus`/`_Legend` têm ícones + texto ✓.

**Antes de implementar:**
- Documentar a semântica real de `ExamTileState` e todos os locais que constroem `ExamListTile`.
- Verificar a informação realmente exposta à árvore semântica.
- Examinar todos os locais que constroem `ExamListTile`.
- Confirmar se os estados são mutuamente exclusivos ou coexistentes no modelo real.
- Verificar a leitura do título, subtítulo e status em conjunto.
- Evitar anunciar duas vezes o mesmo estado por meio de ícone, texto e `Semantics`.
- Verificar também estados sem badge, estados nulos e combinações possíveis.
- **Não alterar o modelo de domínio para resolver somente uma necessidade visual.**

**Ação:**
1. **Não concluir que os estados são mutuamente exclusivos apenas pelo nome `ExamTileState`.**
2. Inspecionar a definição, os construtores e os pontos de criação do componente (`ExamListTile` e onde `ExamTileState` é atribuído).
3. A implementação deve refletir o modelo real:
   - **Enum mutuamente exclusivo**: apresentar o estado correspondente com badge único (ícone + label textual).
   - **Propriedades coexistentes**: apresentar todos os estados relevantes sem ocultar informação (ex: badges empilhados ou linha de status).
4. Se mutuamente exclusivos, badge por estado:
   - `inProgress`: ícone `schedule_rounded` + "Em andamento"
   - `completed`: ícone `check_circle_rounded` + "Concluída"
   - `saved`: ícone `bookmark_rounded` + "Salva"
5. **Cada estado deve ter uma representação acessível única.**
6. **Evitar anúncios duplicados de ícone, texto e label do `Semantics`.**
7. **Usar `MergeSemantics` ou `ExcludeSemantics` conforme a estrutura real do componente.**
8. **Não repetir no badge informação já anunciada de forma equivalente pelo título ou subtítulo.**
9. **Não adicionar estado derivado ou duplicar informação no modelo apenas para facilitar a apresentação visual.**
10. Testar a **árvore semântica**, não apenas a presença de um widget `Semantics`.

**Critério:** Cada estado distinguível por ícone + texto + semântica única, não só cor; leitor de tela anuncia estado sem duplicação; árvore semântica validada; implementação reflete modelo real (não assumido).

**Nos testes semânticos, verificar o resultado da árvore acessível e as informações efetivamente anunciadas. A simples existência de `Semantics`, `MergeSemantics` ou `ExcludeSemantics` não comprova ausência de duplicação.**

---

### T6 — Hierarquia visual na Home (Staging)
**Requisito:** `AGENTS.md` §6 Home — ordem definida: "saudação discreta; busca; continuar de onde parou; recomendações reais; assuntos seguidos; provas recentes; estado vazio quando não houver dados"

**Evidência atual:** `home_page.dart` usa `_HomeColors` próprios (UI-05), `ExamCard` duplicado em `HomeFeed` (UI-04); `ExamListTile` existe em `lib/core/widgets/`.

**Ação:**
1. **Ler seção completa do `AGENTS.md` §6** antes de reorganizar — seguir hierarquia documentada, não presumir prioridade.
2. **Não migrar `ExamCard` para `ExamListTile` apenas para eliminar duplicação nominal.**
3. **Primeiro comparar campos, ações, hierarquia, estados e comportamento dos dois componentes.**
4. Se forem semanticamente equivalentes, consolidar em um componente reutilizável.
5. Se tiverem responsabilidades distintas, **compartilhar apenas a estrutura visual ou os subcomponentes realmente comuns**.
6. **Não criar abstração genérica excessiva para resolver uma duplicação pequena.**
7. **Migrar `_HomeColors` para tokens existentes somente quando houver equivalência semântica.**
8. **Não substituir cores por tokens aproximados que alterem contraste ou significado.**
9. **Validar temas claro e escuro, caso ambos sejam suportados.**
10. Preservar `IndexedStack` para manter estado das abas.
11. **Estados vazios honestos quando não houver dados (usar `EmptyState` existente com CTA claro):**
    - Distinguir carregamento, ausência legítima de resultados, erro e ausência de conexão, quando esses estados existirem.
    - Não apresentar erro como se fosse ausência de conteúdo.
    - Cada estado vazio deve explicar o que está acontecendo e oferecer uma ação pertinente quando houver uma.
    - Não inventar recomendações ou resultados para preencher espaços.
    - Preservar filtros e consulta ao alternar abas.
    - Testar os estados com dados reais e dados vazios.
12. Recomendações baseadas em dados reais, não placeholders.
13. **Em `HomeFeed`, não considerar a duplicação de `ExamCard` resolvida apenas porque os componentes foram renomeados ou movidos. Registrar a decisão de consolidação ou separação de responsabilidades.**
14. **Identificar a origem real dos dados e os estados disponíveis nos respectivos controllers/providers.**
15. **Não criar estados artificiais apenas para satisfazer a apresentação.**
16. **Verificar se resultados antigos permanecem visíveis durante uma nova busca e qual mensagem deve prevalecer.**
17. **Verificar se uma resposta atrasada de uma busca anterior pode sobrescrever os resultados da consulta atual.**
18. **Concorrência entre buscas — definir estratégia explícita para impedir resultados obsoletos:**
    - Uma resposta só pode atualizar a interface se pertencer à consulta atualmente vigente.
    - Avaliar identificador incremental da requisição ou mecanismo equivalente compatível com a arquitetura existente.
    - Verificar o comportamento quando a segunda busca termina antes da primeira.
    - Verificar carregamento, erro e filtros durante a substituição dos resultados.
    - Não permitir que uma resposta atrasada restaure resultados ou mensagens de uma consulta anterior.
    - Preservar consulta e filtros quando ocorrer erro, conforme o comportamento existente.
    - Não introduzir uma arquitetura de busca nova se uma proteção local for suficiente.
19. Em caso de erro, preservar consulta e filtros quando o comportamento existente permitir.
20. **Testar transições entre estados, incluindo carregamento → resultado, carregamento → erro e resultado → filtros sem correspondência.**
21. **Se o projeto não possuir distinção entre algum dos estados previstos, documentar a lacuna em vez de simular uma distinção inexistente.**

**Critério:** Home usa componente de lista apropriado (consolidado ou compartilhado); cores do tema central com equivalência semântica; hierarquia segue `AGENTS.md` §6; estados vazios funcionais e distinguidos por tipo; ambos temas validados; decisão de `ExamCard` vs `ExamListTile` documentada; origem dos dados identificada; transições entre estados testadas; lacunas documentadas.

---

### T6b — Estados vazios no SearchPage (Staging + Doherty Threshold)
**Requisito:** `AGENTS.md` §16 Skeletons e estados; auditoria UI-03

**Evidência atual:** `search_page.dart` tem `_buildInitialSearchContent`, estados de `_loading`, `_error`, `_results.isEmpty`, `_filteredResults.isEmpty` mas usa `EmptyState` genérico ou mensagens simples.

**Ação:**
1. Definir uma **precedência explícita entre os estados** para evitar combinações contraditórias:
   1. Carregamento.
   2. Erro.
   3. Consulta inicial vazia/sugestões.
   4. Busca concluída sem resultados.
   5. Resultados disponíveis.
   6. Resultados existentes, mas todos removidos pelos filtros.
2. **Não classificar carregamento como estado vazio. Não exibir estado de ausência de resultados enquanto uma consulta estiver carregando ou tiver falhado.**
3. Auditar todos os estados vazios/erro/carregamento em `SearchPage`:
   - Carregamento inicial (`_loading` true)
   - Erro de rede (`_error != null`)
   - Consulta vazia (`_query.isEmpty`) — já tem sugestões
   - Busca sem resultados (`_results.isEmpty` + sem erro)
   - Filtros que eliminam todos resultados (`_filteredResults.isEmpty` + `_results.notEmpty`)
4. Para cada estado: distinguir visual e semanticamente; explicar o que está acontecendo; oferecer ação pertinente (ex: "Tentar novamente", "Limpar filtros", "Buscar outro termo").
5. Não apresentar erro como se fosse ausência de conteúdo.
6. Não inventar recomendações ou resultados para preencher espaços.
7. Preservar filtros e consulta ao alternar abas (já usa `IndexedStack`).
8. Testar os estados com dados reais e dados vazios.
9. **Testar também transições entre estados, não somente cada estado isoladamente.**
10. **Identificar a origem real dos dados e os estados disponíveis nos respectivos controllers/providers.**
11. **Não criar estados artificiais apenas para satisfazer a apresentação.**
12. **Verificar se resultados antigos permanecem visíveis durante uma nova busca e qual mensagem deve prevalecer.**
13. **Verificar se uma resposta atrasada de uma busca anterior pode sobrescrever os resultados da consulta atual.**
14. **Concorrência entre buscas — definir estratégia explícita para impedir resultados obsoletos:**
    - Uma resposta só pode atualizar a interface se pertencer à consulta atualmente vigente.
    - Avaliar identificador incremental da requisição ou mecanismo equivalente compatível com a arquitetura existente.
    - Verificar o comportamento quando a segunda busca termina antes da primeira.
    - Verificar carregamento, erro e filtros durante a substituição dos resultados.
    - Não permitir que uma resposta atrasada restaure resultados ou mensagens de uma consulta anterior.
    - Preservar consulta e filtros quando ocorrer erro, conforme o comportamento existente.
    - Não introduzir uma arquitetura de busca nova se uma proteção local for suficiente.
15. **Em caso de erro, preservar consulta e filtros quando o comportamento existente permitir.**
16. **Se o projeto não possuir distinção entre algum dos estados previstos, documentar a lacuna em vez de simular uma distinção inexistente.**

**Critério:** Cada estado vazio/erro/carregamento distinguido; precedência explícita respeitada; mensagem honesta + ação pertinente; sem placeholders falsos; navegação preserva estado; transições testadas; origem dos dados identificada; lacunas documentadas.

---

### T6c — Hierarquia do resultado (Staging)
**Requisito:** `AGENTS.md` §9 Resultado e revisão inteligente; auditoria UI-06

**Evidência atual:** `result_page.dart` — precisa inspecionar estrutura atual antes de presumir.

**Antes de implementar:**
- Mapear os campos realmente disponíveis no modelo de resultado.
- Mapear a origem e a fórmula de cada métrica exibida.
- Verificar se duração, percentual e desempenho por categoria estão disponíveis e são confiáveis.
- Não calcular ou apresentar categorias que o resultado não fornece.
- Não confundir questões erradas com questões não respondidas.
- Se uma métrica não existir, registrar a lacuna e manter a tela limitada aos dados reais.

**Ação:**
1. **Inspecionar `result_page.dart` e o item UI-06 da auditoria** antes de definir alterações.
2. Se estiver dentro do P0, implementar hierarquia contemplando:
   - **Resultado geral como informação principal** (acertos/total, percentual, duração) — destaque visual máximo.
   - **Desempenho por categoria como informação secundária** — cards ou seção colapsável.
   - **Acertos, erros e questões não respondidas claramente diferenciados** — ícones + labels + cores, não só cores.
   - **Ações posteriores com hierarquia coerente** (ex: "Revisar erros", "Refazer prova", "Voltar ao início") — primária/secundária/terciária.
   - **Informação compreensível sem depender exclusivamente de cores** — cada estado com ícone + texto.
3. Validar com `disableAnimations` e `textScaler`.
4. Testar leitor de tela na árvore semântica da tela.

**Critério:** Hierarquia visual segue importância da informação; estados distinguíveis sem cor; ações com hierarquia coerente; acessibilidade básica validada; dados reais do modelo (sem simulação); lacunas documentadas.

**Os testes devem verificar também a ordem de leitura semântica e a hierarquia das ações, não somente a presença de cards.**

---

### T7 — Toggle ocultar/revelar cronômetro (Doherty Threshold + Jakob's Law)
**Requisito:** `AGENTS.md` §8 Cronômetro — "Ao tocar no cronômetro visível: ocultar o valor; mostrar ícone de olho fechado/estado oculto; tocar novamente para revelar"

**Evidência atual:** `_ExamTimer` (quiz_page.dart:737-824) tem `hidden` boolean mas:
- Só alterna label "Oculto" ↔ tempo formatado
- Ícone fixo `timer_outlined` — não troca para `visibility_off_outlined` quando oculto
- Está no `AppBar` actions como `TextButton.icon` (já no local correto)

**Ação:**
1. `_ExamTimer.build`: quando `hidden=true` → ícone `visibility_off_outlined`, label "Revelar" (ou ícone apenas com tooltip).
2. Quando `hidden=false` → ícone `timer_outlined`, label tempo formatado (`_time(shown)`).
3. Garantir área de toque ≥ 48×48 dp (já é `TextButton.icon` com tema `minimumSize`).
4. **Expor o controle como botão com ação e estado compreensíveis** — a ação alterna dinamicamente entre ocultar e revelar.
5. **Não usar `liveRegion` automaticamente** — evitar anúncios desnecessários a cada mudança de estado.
6. **Quando oculto, o valor do cronômetro não pode continuar sendo exposto à árvore semântica.**
7. A contagem e os registros internos permanecem inalterados — `elapsed`/`questionElapsed` continuam rodando.
8. Não duplicar controles — manter no `AppBar` actions existente.
9. **Testar tanto a representação visual quanto a semântica nos dois estados:**
   - Quando oculto: valor numérico não disponível ao leitor de tela; botão anuncia ação de revelar; estado identificável sem depender apenas do ícone.
   - Quando revelado: valor acessível; botão anuncia ação de ocultar.
   - Não anunciar atualizações contínuas do cronômetro como live region.
10. **Verificar se o valor oculto continua presente em algum nó acessível da árvore semântica, inclusive em widgets descendentes.**
11. **Quando oculto, não construir o texto numérico em nenhum descendente acessível do botão.**
12. **O botão deve comunicar a ação disponível: revelar ou ocultar.**
13. **O valor deve voltar a ser exposto somente após a ação de revelar.**
14. **Verificar a árvore semântica depois de várias atualizações do cronômetro.**
15. **Confirmar que ocultar o valor não pausa, reinicia nem altera os registros internos.**

**Critério:** Toque no cronômetro → alterna valor/ícone; semântica acessível nos dois estados; valor oculto removido da árvore semântica (incluindo descendentes); contagem continua inalterada; sem `liveRegion` excessivo; árvore semântica validada nos dois estados.

---

### T8 — Modal de revisão contextual (Doherty Threshold + Staging)
**Requisito:** `AGENTS.md` §8 Revisão — "Ao tentar finalizar ou avançar de uma questão marcada/não respondida, abrir modal contextual com opções claras"

**Evidência atual:** `_advanceOrConfirm` (quiz_page.dart:518-553) abre `_AdvanceConfirmSheet` mas:
- Só aparece ao clicar "Próxima" na última questão OU quando `isUnanswered || isMarked`
- Não intercepta avanço de questão não respondida/marcada no meio da prova via botão "Próxima"
- `_openReview` só no final

**Ambiguidade resolvida — comportamento de `next` na última questão:**
A regra atual não define completamente o que acontece quando o usuário pressiona `next` na última questão. **Adotar a seguinte distinção antes da implementação:**

- `next` em questão intermediária: aplicar a regra de confirmação para não respondida ou marcada.
- `next` na última questão: **abrir `_DeliveryReview`**, sem abrir previamente `_AdvanceConfirmSheet`.
- `reviewDelivery`: abrir `_DeliveryReview` quando acionado pela ação explícita de revisar a entrega.
- `previous`: navegar sem confirmação.
- `directNavigation`: navegar sem confirmação.

Assim, `reviewDelivery` não deve ser confundido com o botão `next`. Se o produto já tiver uma ação explícita diferente para finalizar/revisar, preservar essa ação e documentar o fluxo real.

**Ação — Regra definitiva de avanço (função pura e testável com enums próprios):**
Centralizar a decisão em **função pura** (ex: `ShouldShowAdvanceConfirm(answers, review, current, total, action)`), evitando duplicação entre `_advanceOrConfirm`, `_selectQuestion` e fluxo de finalização.

**Ações (enum próprio):**
- `next` — botão Próxima na barra inferior
- `previous` — botão Anterior
- `directNavigation` — navegador numérico (desktop `_QuestionNavigator` / mobile `_MobileQuestionStrip`)
- `reviewDelivery` — ação de revisar entrega (última questão)

**Decisões (enum próprio):**
- `advance` — avançar diretamente
- `confirmAdvance` — solicitar confirmação via modal
- `navigate` — navegar livremente (sem modal)
- `openDeliveryReview` — abrir `_DeliveryReview` exclusivamente

**Regra de precedência (formalizar diferença entre avançar e finalizar):**
1. Se a ação for **`previous`** → **`navigate`** (nunca solicitar confirmação).
2. Se a ação for **`directNavigation`** → **`navigate`** (nunca solicitar confirmação).
3. Se estiver na **última questão** e a ação for **`reviewDelivery`** → **`openDeliveryReview`** (exclusivamente `_DeliveryReview`, sem modal de confirmação prévio).
4. Se estiver na **última questão** e a ação for **`next`** → **`openDeliveryReview`** (abrir `_DeliveryReview` diretamente, independentemente de ela estar respondida ou marcada).
5. Nas demais questões, ao usar **`next`**:
   - **Não respondida** (`answers[currentQuestionId] == null`) → **`confirmAdvance`**
   - **Marcada para revisão** (`review.contains(currentQuestionId)`) → **`confirmAdvance`**, mesmo se respondida.
   - **Respondida e não marcada** → **`advance`** (avançar diretamente).
6. **Avançar sem responder não apaga respostas nem remove marcações.**
7. **A confirmação não pode ser disparada duas vezes para a mesma interação.**

**Ação — `_DeliveryReview` (tela de finalização):**
- Precisa identificar questões não respondidas e marcadas para revisão.
- A decisão de finalizar a prova deve permanecer explícita nessa tela.
- Não permitir que a abertura de `_DeliveryReview` resulte em envio automático ou descarte de respostas.

**Ação — Modal `_AdvanceConfirmSheet` simplificado (duas ações inequívocas):**
**Eliminar a redundância entre "Voltar e responder" e "Escolher alternativa".**

Usar somente duas ações:
- **Continuar respondendo:** fecha o modal e mantém a questão atual.
- **Pular mesmo assim:** fecha o modal e avança, **preservando resposta e marcação existentes**.

**Não sugerir que uma alternativa será selecionada** quando o modal não conhece a escolha do usuário.

**Testes obrigatórios:**
- Não respondida + `next` → `confirmAdvance`
- Marcada e não respondida + `next` → `confirmAdvance`
- Respondida e marcada + `next` → `confirmAdvance`
- Respondida e não marcada + `next` → `advance`
- Última questão + `reviewDelivery` → **somente** `openDeliveryReview` (`_DeliveryReview`)
- Última questão + `next` → **somente** `openDeliveryReview` (`_DeliveryReview`)
- `previous` → `navigate` (livre)
- `directNavigation` → `navigate` (livre)
- `confirmAdvance` + "Pular mesmo assim" → preserva marcação e resposta
- `confirmAdvance` + "Continuar respondendo" → permanece na questão
- Interação repetida → não abre modais duplicados
- Função pura testada unitariamente para todas as combinações relevantes
- **Finalização explícita a partir da revisão da entrega.**
- **Fechar a revisão sem finalizar.**
- **Preservação integral das respostas e marcações ao abrir e fechar a revisão.**

**Proteção contra interações duplicadas (além dos testes já previstos):**
- Garantir que uma interação só possa produzir uma decisão de navegação.
- Impedir abertura duplicada de modal ou revisão por toques repetidos enquanto a primeira operação está em andamento.
- Verificar o comportamento de toque rápido e de chamadas concorrentes aos callbacks.
- Ao fechar a revisão sem finalizar, preservar respostas, marcações e posição atual.
- A ação de finalizar deve existir exclusivamente no fluxo explícito de entrega.
- A função de decisão deve permanecer pura; proteção contra interação duplicada deve ficar na camada de interação, sem contaminar a regra de domínio.

**Casos-limite da decisão de navegação (completar a especificação da função pura):**
- Prova com zero questões: nenhuma navegação ou revisão deve ser iniciada.
- Índice atual inválido: rejeitar a operação de forma segura.
- `reviewDelivery` fora da última questão: definir explicitamente se a ação é inválida ou se deve ser ignorada; não permitir comportamento implícito.
- Prova com uma única questão: tratar corretamente `next` como ação de revisão da entrega.
- Confirmar que `previous` e `directNavigation` continuam livres de confirmação.
- Garantir que o bloqueio de interações duplicadas seja liberado em todos os caminhos: confirmação, cancelamento, fechamento externo, navegação e erro.
- A função pura deve continuar independente desse bloqueio.

---

## Rastreabilidade Final (Critério de Conclusão)

Criar uma tabela de rastreabilidade onde **a unidade seja cada ocorrência identificada na auditoria**, não apenas cada identificador UI.

Adicionar:
- ID individual da ocorrência.
- Localização original (arquivo, linha ou componente).
- Componente ou comportamento afetado.
- Evidência anterior.
- Alteração realizada.
- Evidência posterior.
- Teste específico.
- Resultado observado.
- Limitação conhecida.
- Estado final.

Um mesmo item UI pode gerar várias linhas quando houver ocorrências distintas. Manter também a associação de cada ocorrência à tarefa responsável.

Usar somente os estados `resolvido`, `parcialmente resolvido`, `pendente` e `adiado`, sem misturar estados de implementação com estados de comprovação.

| ID Ocorrência | Item UI | Localização Original | Comportamento Afetado | Evidência Anterior | Alteração Realizada | Evidência Posterior | Teste Específico | Resultado Observado | Limitação Conhecida | Estado Final | Tarefa |
|---------------|---------|---------------------|----------------------|-------------------|---------------------|---------------------|------------------|---------------------|---------------------|--------------|--------|
| | UI-01 | | | | | | | | | | T1 |
| | UI-02 | | | | | | | | | | T2 |
| | UI-03 | | | | | | | | | | T6, T6b |
| | UI-04 | | | | | | | | | | T6 |
| | UI-05 | | | | | | | | | | T6 |
| | UI-06 | | | | | | | | | | T6c |
| | UI-07 | | | | | | | | | adiado | — |
| | UI-08 | | | | | | | | | | T3 |
| | UI-09 | | | | | | | | | | T7 |
| | UI-10 | | | | | | | | | | T8 |
| | UI-11 | | | | | | | | | | T5 |
| | UI-12-14 | | | | | | | | | adiado | — |
| | UI-15-17 | | | | | | | | | | T5, T7, validação |

**Não marcar um item como resolvido apenas porque houve alteração visual.** O teste comprobatório deve validar o comportamento, não apenas a presença visual.

**Um item só pode ser marcado como resolvido quando houver evidência comportamental correspondente.** Se o requisito não puder ser comprovado no ambiente disponível, registrar como parcialmente resolvido ou pendente.

**Estados permitidos:**
- `resolvido`: comportamento comprovado por teste adequado.
- `parcialmente resolvido`: correção parcial ou comprovação incompleta.
- `pendente`: não corrigido ou sem comprovação suficiente.
- `adiado`: explicitamente fora do escopo P0.

**Não converter ausência de falha em teste superficial em comprovação de correção.**

**A entrega deve conter uma linha por ocorrência relevante da auditoria, e não somente uma linha por tarefa.**

---

## Validação e Preservação

- Executar `dart format` **somente nos arquivos Dart modificados**, informando explicitamente seus caminhos.
- Executar testes específicos após cada tarefa e a suíte completa ao final.
- Registrar separadamente erros, warnings e infos do `flutter analyze`.
- **Comparar falhas finais com a situação anterior à implementação.**
- **Não atribuir falhas preexistentes às alterações P0.**
- Testar mobile abaixo de 600 px e desktop a partir de 900 px.
- Validar escalonamento de texto (`MediaQuery.textScaler`) e animações desabilitadas (`disableAnimations`).
- **Não declarar acessibilidade completa** com base nesses testes — esta fase cobre somente critérios básicos definidos.
- Preservar alterações existentes e trabalho de outros agentes.
- **Não fazer commits, push, publicação ou alterações remotas.**

**Critérios transversais de validação (adicionar aos testes):**
- Mudança de breakpoint sem perda de estado.
- Text scaling em valores ampliados, sem overflow ou controles inacessíveis.
- `disableAnimations` sem perda de feedback estático.
- Temas claro e escuro somente se ambos forem realmente suportados pelo produto.
- Testes de semântica que validem o conteúdo anunciado, não apenas a presença de widgets.
- Testes de interação nas bordas das áreas clicáveis.
- Comparação das falhas finais com a linha de base anterior à implementação.
- **Não usar screenshots isolados como comprovação de comportamento.**

**Separação das camadas de validação:**
Organizar os resultados em três camadas:
1. **Automatizada:** testes unitários, widget, integração e árvore semântica.
2. **Dispositivo real:** toque nas bordas, comportamento do ripple, responsividade, leitor de tela e transições.
3. **Auditoria documental:** rastreabilidade, limitações, comparação com a linha de base e ocorrências adiadas.

**Não utilizar resultado de uma camada como substituto da outra.**

**Execução e encerramento:**
- Registrar a linha de base dos testes antes das alterações.
- Executar testes específicos após cada tarefa.
- Executar a suíte completa ao final.
- Comparar falhas finais com a linha de base.
- Separar erros, warnings e infos do `flutter analyze`.
- Formatar somente os arquivos Dart modificados.
- Não alterar arquivos de ativos de plataforma sem autorização e confirmação de origem.
- Preservar alterações preexistentes e trabalho de outros agentes.
- Não fazer commits, push, publicação ou alterações remotas.

Na entrega final, apresentar:
- Arquivos alterados
- Decisões arquiteturais (com justificativa)
- Testes efetivamente executados e resultados
- Regressões identificadas
- Limitações conhecidas
- Pendências reais
- Decisões tomadas

**Não declarar conformidade de acessibilidade completa.**
