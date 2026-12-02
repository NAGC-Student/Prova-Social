> **Fonte histórica consolidada (2026-12-01):** método e verificações aplicáveis foram incorporados ao [Plano Mestre](../../knowledge-base/00%20-%20Central/Plano%20Mestre.md), Lotes 0, 5 e 7. As perguntas e decisões provisórias deste rascunho não são gates nem decisões do responsável. Não executar separadamente.

# Plano Auto-Questionante — Melhoria Integral de UI/UX (Flutter + Flutter Web + Site)

> Status: plano vivo. Data: 2026-12-01. Fonte normativa: `AGENTS.md`.
> Evidências de partida: auditoria UX/UI (código), review Apple HIG (skill `apple-design`),
> `test/accessibility/contrast_test.dart`, `test/ux/*`.
> Este plano **não** implementa nada; ele conduz a implementação por perguntas até convergir.

---

## 0. Como este plano pensa (regras do auto-questionamento)

Cada bloco segue o contrato:

| Campo | Regra |
|-------|-------|
| **Perguntas** | O que precisa ser respondido antes de agir. |
| **Evidência exigida** | Prova aceitável (arquivo:linha, teste, medição, decisão do dono). |
| **Decisão** | Resultado que trava o rumo. |
| **Gate** | Condição binária para sair do bloco. Sem gate verde, **não avança**. |

Regras de ouro:
1. **Nenhuma pergunta em aberto avança.** Sem evidência → vira *pendência explícita* com dono.
2. **Medição > adjetivo.** "Baixo contraste" só vale com razão numérica (ex.: 3.1:1 < 4.5:1).
3. **Uma decisão por vez, reversível.** Preferir o menor lote verificável.
4. **Não inventar requisito.** Se depende de decisão arquitetural não registrada, sinalizar antes.
5. **Duas superfícies, um sistema.** Flutter e Web compartilham tokens/identidade; divergências exigem justificativa.

---

## 1. Definição do alvo — o que "melhor" significa

**Perguntas:**
- Qual é o trabalho único de cada superfície?
  - App Flutter: resolver provas e refazer erros (Focus Mode é o coração).
  - Flutter Web (`/app/`): o mesmo app, no navegador.
  - Site (`site/`, vanilla): converter visitante em usuário (baixar APK / abrir web).
- "Melhor" = mais acessível, mais rápido de usar, mais coerente com a marca, ou mais conversão? (priorizar)
- Há métrica de sucesso observável (ex.: Lighthouse, conclusão de prova, tempo até primeira resposta)?

**Evidência exigida:** `AGENTS.md` §1–§3, §17; veredito do dono sobre prioridade.
**Gate:** frase de tese por superfície + 1 métrica por superfície, aceitas pelo dono.

---

## 2. Mapa de superfícies e componentes (inventário vivo)

**Perguntas:**
- Quais telas/componentes existem e quem os usa? (evitar duplicação e código morto)
- O que é compartilhado (tokens, `ExamListTile`, `EmptyState`, `Skeleton`, `SourceBadge`) vs. bespoke?
- Onde há degradação (god components, backups, widgets mortos)?

**Evidência (já levantada):**
- App: `lib/features/{home,quiz,publish,result,search,onboarding,auth,share}`; `lib/core/widgets/*`; `lib/core/theme/app_theme.dart`.
- Mortos: `quiz_actions/advance_sheet/navigator/status/timer/common/ui.dart` + barrel `quiz.dart` (não importados); `BottomNavBar`/`BottomNavItem` custom não usados (app usa `NavigationBar`); `publish_page.dart.backup`.
- God components: `publish_page.dart` (2539), `quiz_page.dart` (1781), `search_page.dart` (975), `result_page.dart` (989).
- Web: `site/index.html` (85), `styles.css` (7 min), `app.js` (118) — landing vanilla, sem build.

**Gate:** inventário com dono de cada item (manter / unificar / extrair / remover) e alvo de arquitetura por superfície.

---

## 3. Princípios e restrições (inegociáveis)

**Perguntas:**
- Quais regras do `AGENTS.md` limitam o design? (dark-only, 48 px, reduced motion, sem dado falso, procedência visível, offline)
- Quais princípios HIG entram como fundação (acessibilidade, cor, tipografia, layout) e quais são só direção (convenções iOS)?
- O que é decisão de produto já tomada (ADR-0001 dark-only; Astryx descartado; site vanilla mantido)?

**Evidência:** `AGENTS.md` §2, §3, §11, §21; ADRs; review HIG.
**Gate:** lista de restrições assinada; conflitos (ex.: dark-only × HIG "both appearances") marcados como *trade-off aceito* com dono.

---

## 4. Loop de melhoria (fases com auto-perguntas e gates)

```mermaid
flowchart TD
  A[Acessibilidade] --> B[Convenções/Navegação]
  B --> C[Craft/Identidade]
  C --> D[Consistência de componentes]
  D --> E[Web: site + Flutter Web]
  E --> F[Verificação/CI/Docs]
  F -->|gap| A
```

### Fase A — Acessibilidade (bloqueante; Critical primeiro)
**Perguntas:**
- O texto escala com `textScaler` até 200%?-layout sobrevive? (`app_theme` usa `fontSize` fixo; `maxLines` trunca)
- Todo alvo interativo ≥ 44/48 pt? (já há 48 em `app_theme`; checar custom)
- Nada só por cor? (estados têm ícone+texto; `SourceBadge` comunidade×não verificada mesma cor)
- Contraste real (com alpha) ≥ 4.5:1? (teste cobre só tokens)
- Reduced motion e Increase Contrast têm resposta?

**Evidência:** `accessibility.md`, `typography.md`, `color.md`, `contrast_test.dart`, `test/ux/*`.
**Gate:** textScaler 200% sem quebra; contraste medido dos pares reais; 0 Critical.

### Fase B — Convenções / Navegação
**Perguntas:**
- "Publicar" é aba-ação (gate de login) — mover para dentro da tela? (`home_page.dart:216-244`)
- AppBar do Focus Mode lota no mobile? mover overflow para `More`? (`quiz_page.dart:239-304`)
- Tab→Rail no desktop mantém função igual? (já adapta)
- Deep link mobile (OAuth/e-mail/reset) fecha o ciclo? (ausente — `auth_repository.dart`)

**Evidência:** `tab-bars.md`, `toolbars.md`, `layout.md`, `cross-platform.md`.
**Gate:** navegação é só navegação; toolbar sem lotação; fluxo de auth completo (ou pendência com dono).

### Fase C — Craft / Identidade
**Perguntas:**
- O verde é ação/status ou virou decoração? (glow em barras de seção/hero — `home_common.dart:130-143`)
- Qual é o **elemento-assinatura** único? (Focus Mode) — o resto pode ficar quieto?
- A paleta near-black + verde ácido é escolha da marca ou default de template? (HIG Lens 3)
- Tipografia tem personalidade onde importa (display/Focus), não em caps decorativos?

**Evidência:** `color.md`, `buttons.md`, `branding.md`, `SKILL.md › Lens 3`.
**Gate:** verde reservado a CTA/status; 1 assinatura; remoção de 1 acessório (glow de seção).

### Fase D — Consistência de componentes
**Perguntas:**
- `ExamListTile` é usado em todas as listas de prova? (Busca/Biblioteca usam `ListTile` cru)
- Estados (salvo/andamento/concluída) são ícone+texto+cor? (já em `exam_list_tile.dart`)
- Duplicação de quiz (mortos) removida sem mudar comportamento?
- `publish`/`quiz` god components extraídos por etapa?

**Evidência:** auditoria (A1/M1), `exam_list_tile.dart`, `empty_state.dart`.
**Gate:** 1 componente por conceito; 0 código morto; `flutter analyze` limpo.

### Fase E — Web (site vanilla + Flutter Web)
**Perguntas:**
- Site precisa reescrever em React/Astryx? (não — vanilla já conforme §17; manter)
- Flutter Web usa ícones/manifest/favicon da marca? (não pode cair no padrão Flutter)
- Landing: CLS (width/height em imagens), Lighthouse, contraste real, honestidade ("DEMONSTRAÇÃO")?
- Paridade visual app↔web (tokens, marca)?

**Evidência:** `site/*`, `web/manifest.json`, `AGENTS.md` §17.
**Gate:** Flutter Web com marca; site com CLS/Lighthouse/contraste verificados; paridade de tokens.

### Fase F — Verificação / CI / Docs
**Perguntas:**
- `dart format` sem diff? `flutter analyze` 0? `flutter test` verde?
- Testes de widget para Focus Mode, estados vazios, login contextual existem/passam?
- Contraste e `test/ux/*` cobrem o que mudou?
- Documentação (vault/`AGENTS.md`) atualizada com mudanças, limites e pendências?

**Evidência:** `AGENTS.md` §21, §23.
**Gate:** §21 inteiro verde + docs da rodada atualizadas.

---

## 5. Matriz de decisão (trade-offs a travar)

| Tema | Opções | Decisão provisória | Dono |
|------|--------|--------------------|------|
| Aparência | dark-only × claro/escuro | Manter dark-only (ADR-0001); garantir Increase Contrast | Dono |
| Stack web | React/Astryx × vanilla | Manter vanilla (landing já conforme §17) | Dono |
| Astryx | adotar × descartar | Descartado (React 19 + StyleX ≠ Flutter) | Dono |
| "Publicar" | aba-ação × tela com gate | Tela com gate interno | Dono |
| Escala de texto | `fontSize` fixo × `textTheme`+`textScaler` | `textTheme` escalável | Dono |
| Verde | decoração × CTA/status | CTA/status + 1 assinatura | Dono |

**Gate:** cada linha com decisão e responsável; sem "linha em branco".

---

## 6. Plano de verificação (§21) por rodada

1. `dart format` (exit 0, sem diff pendente).
2. `flutter analyze` (0 issues).
3. `flutter test` (verde; foco em `test/ux/*`, `test/accessibility/contrast_test.dart`).
4. Contraste medido dos pares **reais** (incl. alpha), não só tokens.
5. textScaler 200% + reduced motion + Increase Contrast (manual/verificado).
6. Web: Lighthouse/CLS/contraste do site; marca no Flutter Web.
7. Diff revisado (sem segredos, sem gerados indevidos).
8. Docs da rodada atualizadas (vault + `AGENTS.md` se aplicável).

---

## 7. Registro de decisões (candidatos a ADR) e pendências do dono

- **ADR-0001** dark-only — mantido; documentar exceção HIG.
- **ADR (novo)** "Web = vanilla; sem React" — formalizar.
- **Pendência:** deep link mobile (Android/iOS + painel Supabase) — fora do código.
- **Pendência:** reset de senha (tela de nova senha).
- **Pendência:** fonte de verdade do token `textMuted` (`#9FB1A6` código × `#718078` spec).

---

## 8. Critérios de convergência (quando o plano é "o melhor possível")

- 0 Critical; ≤ 2 High com trade-off aceito e assinado.
- Nenhuma pergunta das Fases A–F em aberto sem dono.
- §21 verde por rodada; docs atualizadas.
- Identidade íntegra: 1 assinatura (Focus Mode), verde = ação/status, marca no Flutter Web e no site.
- Código morto removido; 1 componente por conceito; god components reduzidos.

> Se qualquer gate ficar vermelho, o plano **não** declara vitória: volta ao bloco, registra a pergunta não respondida e o dono, e só então segue.
