---
tipo: adr
area: onboarding e primeiro contato
status: ACEITO
classificacao: PARCIAL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo:
  - lib/features/onboarding/onboarding_page.dart
  - lib/features/onboarding/onboarding_illustrations.dart
  - lib/features/onboarding/onboarding_illustrations.dart
  - test/onboarding_flow_test.dart
  - test/onboarding_responsive_test.dart
  - knowledge-base/05 - Qualidade/Matriz Manual de Validação.md
sha: 2fe2719 (worktree com alterações não commitadas)
confianca: média
atualizado: 2026-12-04
---

# ADR-0019 — Onboarding visual sem questão fictícia interativa

- **Status:** aceito
- **Data:** 2026-12-03
- **Responsáveis:** a confirmar pelo responsável do projeto
- **Áreas:** produto, UI/UX, acessibilidade
- **Urgência:** Média

> **Decisão aceita em 2026-12-04:** remover a questão fictícia interativa do
> onboarding, conforme orientação explícita do responsável. Nada aqui autoriza
> commit, push, release ou publicação.

## Contexto

O onboarding anterior simulava controles que não funcionavam: desenhava
`TextField` e rádios falsos, indicadores que pareciam navegação sem toque e usava
altura fixa de 230 px. Isso contradizia o `AGENTS.md` §5 (apresentação curta,
visual e interativa, sem obrigar login) e §2 (não usar conteúdo falso como se
fosse real).

O plano de UX primeiro contato registrou três alternativas. A proposta inicial
era híbrida, com uma questão interativa fictícia. O responsável pediu para
remover esse exemplo e seu texto. A interface mantém quatro slides e usa uma
ilustração estática do Modo Foco, sem enunciado ou alternativas inventadas.

Evidências do estado implementado:

- Quatro slides na ordem descobrir/importar → resolver → revisar → refazer erros
  (`lib/features/onboarding/onboarding_page.dart:24-55`).
- Ilustração estática do Modo Foco, sem questão, alternativa ou resposta de
  demonstração (`lib/features/onboarding/onboarding_illustrations.dart`).
- Ilustrações estáticas envolvidas por `IgnorePointer`/`ExcludeSemantics`
  (`lib/features/onboarding/onboarding_illustrations.dart:55-58`) e selo
  “Exemplo” (`:80-94`).
- Barra inferior com “Pular introdução”, “Continuar”, “Voltar” e CTAs finais
  (`lib/features/onboarding/onboarding_page.dart:183`, `:239-263`).
- Layout sem altura fixa; todas as ilustrações usam `AspectRatio(16/10)`
  (`lib/features/onboarding/onboarding_page.dart`).

## Decisão proposta

Adotar o onboarding **estático ilustrativo (alternativa A)**:

1. O slide “Resolva sem distrações” apresenta somente uma ilustração neutra do
   Modo Foco, sem texto de questão ou respostas fictícias.
2. Os slides são ilustrativos, rotulados “Exemplo”, sem controles falsos,
   com `IgnorePointer`/`ExcludeSemantics`.
3. Navegação real e acessível: “Pular introdução”, indicadores tocáveis com
   rótulo “Ir para a etapa N de 4”, “Continuar”, “Voltar” e escolha final entre
   explorar sem conta e entrar na conta.
4. Nenhuma estatística de usuário ou conteúdo real é inventada; o mini-demo se
   identifica como exemplo.

## Alternativas

- **A — Tudo estático.** Mais simples e barato, porém não demonstra o gesto de
  resolver uma questão e perde a oportunidade de explicar o Focus Mode. Não foi
  escolhida porque o `AGENTS.md` §5 pede apresentação preferencialmente
  interativa.
- **B — Híbrido (proposta).** Equilibra interação real e custo: um demo
  respondível, o restante ilustrativo. Risco principal é o usuário confundir o
  exemplo com conteúdo real; mitigado por selos, rótulo “Questão de exemplo” e
  ausência de estatísticas.
- **C — Simulador completo de 4 etapas.** Alta fidelidade, mas aumenta
  superfície de teste, estado e tempo de primeira execução; pode parecer um
  tutorial longo antes de o usuário explorar. Rejeitada para esta fase.

## Consequências

- **Positivas:** onboarding honesto e curto; não apresenta questão inventada;
  sem estado ou controles interativos fora da prova real; layout responsivo.
- **Negativas/custos:** o onboarding não ensina a responder por interação; o
  estudante aprende essa parte quando iniciar uma prova real.
- **Reversão:** uma futura demonstração poderá voltar somente com conteúdo
  autorizado e decisão explícita do responsável. Não alterar backend.

## Validação

- `test/onboarding_flow_test.dart`: atualizado para conferir que o slide não
  apresenta questão fictícia. Os testes não foram executados nesta revisão.
- `test/onboarding_responsive_test.dart` (4 testes): desktop 1600×1000,
  paisagem, 360×640 e 320×568 com texto 2×.
- Suíte completa nesta rodada: 639 aprovados, 4 ignorados.
- **Pendente:** validação manual em aparelho físico com TalkBack/VoiceOver,
  ordem de foco real e tela pequena.

## Validação manual (pendente)

O fechamento não pode ser declarado por teste automatizado. Os cenários abaixo
estão registrados em [[../../05 - Qualidade/Matriz Manual de Validação|Matriz Manual de Validação]]
e permanecem `NÃO VERIFICADO` até execução em aparelho:

- TalkBack/VoiceOver no fluxo de onboarding e rótulos das ilustrações (M2).
- Ordem de foco real e rótulos dos indicadores “Ir para a etapa N de 4” (M2).
- Confirmação visual de que as ilustrações ficam claramente identificadas como
  exemplos (M2).
- Texto 2× em tela pequena sem overflow (M3/M4, aproximação automatizada já
  cobre 320×568 e 800×1280; falta o aparelho).

## Decisão do responsável

- [x] Aceitar — orientação explícita do responsável: remover a questão
  interativa fictícia — data: 04/12/2026
- [ ] Rejeitar — motivo: ______________________________________________

Nada aqui autoriza commit, push, release ou publicação (AGENTS.md §2.14, §23).

## Relacionados

- [[ADR-0001 - Paleta e tema|ADR-0001]]
- [[../../01 - Produto/Navegação e Visitante|Navegação e Visitante]]
- [[../../01 - Produto/Study Surface|Study Surface]]
- [[../../00 - Central/Estado Atual|Estado Atual]]
