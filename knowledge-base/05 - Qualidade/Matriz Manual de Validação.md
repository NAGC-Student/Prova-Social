---
tipo: area
area: qualidade e validação manual
status: NÃO VERIFICÁVEL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [test/ux/profile_responsive_test.dart, test/ux/exam_details_responsive_test.dart, test/ux/sync_sheet_local_test.dart, test/ux/publish_choice_test.dart]
sha: 2fe2719 (worktree com alterações não commitadas)
confianca: média
atualizado: 2026-12-04
---

# Matriz Manual de Validação

Esta matriz reúne os cenários que **não podem ser verificados por teste
automatizado** neste ambiente e dependem de aparelho físico, leitor de tela,
conexão real e backend publicado. Cada linha começa como `NÃO VERIFICADO` e só
deve mudar para `VERIFICADO` com evidência datada (modelo do aparelho, versão do
app, print/relatório). Enquanto pendente, o comportamento correspondente não pode
ser apresentado como concluído (AGENTS.md §21, §23).

Aproximações automatizadas já executadas (não substituem a validação manual):

- Perfil a 800×1280 com texto 2×: `test/ux/profile_responsive_test.dart`.
- Detalhe a 800×1280 com texto 2×: `test/ux/exam_details_responsive_test.dart`.
- Folha de sincronização a partir do store local: `test/ux/sync_sheet_local_test.dart`.
- Card de Publicar com raio do token: `test/ux/publish_choice_test.dart`.

## Cenários

| # | Cenário | Passos | Esperado | Evidência | Status |
|---|---------|--------|----------|-----------|--------|
| M1 | Tablet 800×1280 | Abrir o app em tablet 800×1280; navegar por Início, Explorar, Publicar, Biblioteca e Perfil | Layout sem overflow, alvos de toque ≥ 48 px, leitura confortável | Modelo do aparelho + versão + capturas | NÃO VERIFICADO |
| M2 | Leitor de tela (TalkBack/VoiceOver) | Ativar TalkBack/VoiceOver; percorrer Perfil e Detalhe; acionar “Salvar”, “Começar prova”, “Sincronização” | Ordem de foco lógica, rótulos úteis, ações executáveis, estados não dependem só de cor | Gravação/relatório manual | NÃO VERIFICADO |
| M3 | Texto 2× em Perfil | Ajustar fonte do sistema para 2×; abrir Perfil (visitante e autenticado) | Sem corte/overflow; ações permanecem acessíveis por rolagem | Capturas com fonte 2× | NÃO VERIFICADO |
| M4 | Texto 2× em Detalhe | Fonte 2×; abrir Detalhe da prova | Título, metadados, botões e origem legíveis e alcançáveis | Capturas com fonte 2× | NÃO VERIFICADO |
| M5 | Offline real | Ativar modo avião; iniciar prova baixada; responder; sair e reabrir | Respostas persistidas no aparelho; retomada exata; sem perda de dados | Relatório do fluxo offline | NÃO VERIFICADO |
| M6 | Fluxo real de atualização | Com release publicada, abrir o app e tocar “Baixar” no banner | Download do APK correto; instalação; versão atualizada; banner some | Evidência da release + aparelho | NÃO VERIFICADO |
| M7 | Redução de movimento real | Ativar “reduzir movimento” no sistema; repetir M1–M4 | Animações mínimas/ausentes; feedback por estado, não por movimento | Observação manual | NÃO VERIFICADO |

## Como preencher

1. Execute o cenário no aparelho indicado (M1–M7).
2. Registre data, modelo, versão do app (`ajuda / sobre`) e evidência.
3. Troque `NÃO VERIFICADO` por `VERIFICADO` com link/arquivo de evidência.
4. Se falhar, registre o comportamento observado e abra correção; não marque
   como verificado.

## Relacionados

- [[Validação Atual]]
- [[../00 - Central/Estado Atual|Estado Atual]]
- [[../06 - Decisões/ADR/ADR-0019 - Onboarding híbrido com mini-demo interativo|ADR-0019]]
- `AGENTS.md` §21 (definição de pronto) e §23 (forma de trabalho).