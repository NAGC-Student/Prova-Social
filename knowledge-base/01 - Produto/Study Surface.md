---
tipo: area
area: design system
status: INTENÇÃO
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [lib/core/theme/app_theme.dart]
sha: 05a8fc1aab92d43f58ad7da8b24e710f9874d281
confianca: media
atualizado: 2026-12-04
---

# Study Surface

## Intenção visual

Marca Prova Social, com símbolo de livro aberto; superfícies escuras com
contraste; verde reservado para ações/estados de marca; listas compactas em vez
de cards gigantes; tipografia legível; conteúdo central limitado em desktop;
alvos de toque adequados; redução de movimento respeitada.

O desenho aprovado é o arquivo completo `assets/branding/app_icon.png`: livro
aberto com páginas em camadas e dois traços sob a base, dentro de uma única
moldura verde arredondada sobre fundo escuro. `BrandMark` e `BrandIcon` exibem
essa arte como está; não devem acrescentar outra borda, caixa ou fundo ao redor.

O app é **dark-only** por decisão do ADR-0001 e usa `EmeraldColors`
(`lib/core/theme/app_theme.dart`): fundo `#050907`, superfície `#101A15`,
superfície elevada `#14231B`, primário `#20D99A`, texto `#F5F7F6`, secundário
`#AAB7B0`, borda `#23382E` e erro `#FF6464` (`AGENTS.md` §3). O site mantém a
paleta clara; os dois conjuntos não se misturam.

## Hierarquia página → seção → card → linha (2026-12-03)

- **Página:** a Home é uma página com `PageScroll(maxWidth: 1200)`, não um card
  externo (`lib/features/home/home_feed.dart:57-58`;
  `lib/features/home/home_common.dart:88-116`).
- **Seção:** títulos usam `SectionTitle`; exemplo real em “Continuar de onde
  parou” (`lib/features/home/home_feed.dart:64-89`).
- **Card:** só recebe card o que é um bloco coeso. Na Home restaram o bloco
  “Continuar de onde parou” e o card de erro recuperável
  (`home_feed.dart:64`, `:144`); a lista de provas fica solta na página.
- **Linha:** `ExamListTile` é a linha compacta da lista
  (`lib/core/widgets/exam_list_tile.dart:12`;
  `lib/features/home/home_feed.dart:291`).

Regra visual resultante: **se tudo é card, nada é card**. A remoção do
`StudySurface` externo da Home foi verificada por teste
(`test/ux/home_layout_test.dart:72-88`).

## Superfícies e raios

- `StudySurface` usa `AppRadius.card` (12 px), não 18/24
  (`lib/core/widgets/emerald_backdrop.dart:44`, `:77`;
  `test/ux/home_layout_test.dart:139-150`).
- Cards: 12 px; botões: 8–10 px; modais: 16 px
  (`lib/core/theme/app_theme.dart:51-62`).
- Espaçamento e movimento vêm de `AppSpacing` e `AppMotion`; o app respeita
  `MediaQuery.disableAnimations` (`lib/core/widgets/brand_loading.dart:21`;
  `test/ux/startup_test.dart:128-155`).

## Ajuste de busca em celular — 2026-12-04

- Na inspeção visual do Flutter Web a 390 px, os cartões de tema em duas colunas
  quebravam nomes longos no meio da palavra.
- `SearchPage` agora usa uma coluna até 439 px e duas a partir de 440 px, dando
  largura para ler “Direito Constitucional” sem alterar sugestões nem busca.
- O contador da busca fica oculto enquanto há mais de 15 caracteres disponíveis;
  perto do limite, informa em linguagem simples quantos caracteres restam.
- No perfil sem atividade, o resumo não exibe quatro contadores zerados; mostra
  um convite para encontrar uma prova. Com atividade, os números reais seguem
  visíveis. O resumo também aparece antes da seção “Ajuda / sobre”.
- A inspeção foi feita no navegador local; a mesma tela em aparelho Android e
  iOS continua pendente de validação manual.

## Limites

A verificação é de widget/layout e tokens declarados. Não houve inspeção visual
em aparelho físico, medição de alpha/imagens/gradientes nem validação de leitor
de tela nesta rodada.

## Fonte

[AGENTS.md — identidade visual](../../AGENTS.md),
[[../06 - Decisões/ADR/ADR-0001 - Paleta e tema|ADR-0001]] e
[DESIGN_SYSTEM.md](../../docs/historico/DESIGN_SYSTEM.md).
