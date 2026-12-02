---
tipo: area
area: navegação
status: PARCIAL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [lib/app.dart, lib/features/auth/auth_gate.dart, lib/features/home/home_page.dart]
sha: ebe0900a2a9e8ac2bd32bea071a48a4a14f6b4ba
confianca: media
atualizado: 2026-12-01
---

# Navegação e visitante

## Estado do código observado em 2026-12-01

- `HomePage` já apresenta `NavigationBar` no mobile e `NavigationRail` no
  desktop para os destinos principais; testes recentes cobrem navegação e
  perfil em viewports estreitos e largos.
- Visitante e login contextual têm telas/estados no código. Recuperação de
  senha e reenvio de confirmação foram implementados e têm testes locais.
- O fluxo externo não está fechado: entrega real de e-mail, allowlist,
  redirecionamento publicado e callbacks Android/Web continuam sem validação
  em ambiente/dispositivo real. A retomada da intenção após autenticação
  também precisa de cobertura ponta a ponta.

Esta nota registra intenção e limites de validação; o resumo acima não declara
o fluxo Auth completo.

## Intenção

Em celular, navegação compacta: Início, Explorar, Publicar, Biblioteca e Perfil.
Em desktop, sidebar com o mesmo modelo mental. Visitantes podem pesquisar e
experimentar conteúdo público; login contextual é necessário para ações
persistentes/sociais e deve preservar a intenção original.

## Verificação pendente

Arquivos de aplicação e rotas foram identificados, mas não foi concluída uma
auditoria fluxo a fluxo, nem teste E2E autenticado. Não declarar o ciclo de login
e retorno à ação validado.

## Fonte

[AGENTS.md — navegação e visitante](../../AGENTS.md).
