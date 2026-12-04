---
tipo: area
area: navegação
status: PARCIAL
classificacao: NÃO VERIFICÁVEL
nivel: {correcao: 0, testes: 0, acoplamento: 0, clareza: 0, seguranca: 0, robustez: 0, aderencia: 0, portabilidade: 0}
fonte_codigo: [lib/app.dart, lib/features/auth/auth_gate.dart, lib/features/home/home_page.dart]
sha: ebe0900a2a9e8ac2bd32bea071a48a4a14f6b4ba
confianca: media
atualizado: 2026-12-04
---

# Navegação e visitante

## Estado atual — 2026-12-03

- `HomePage` mantém `NavigationBar` no mobile e `NavigationRail` no desktop
  (`lib/features/home/home_page.dart:490-555`), com os cinco destinos
  `Início, Explorar, Publicar, Biblioteca, Perfil`
  (`lib/features/home/home_common.dart:16-32`). Alternar destinos preserva as
  páginas já montadas.
- **Login contextual com retomada:** salvar sem sessão abre `AuthPage` como
  modal em `lib/features/home/home_page.dart:376-379` (apenas empilha o login);
  a retomada fica em `_ensureSignedIn`/`_toggleSave`
  (`lib/features/home/home_page.dart:267-345`). O estado otimista só é aplicado
  depois de `_ensureSignedIn()`; fechar o login não persiste nem deixa ícone
  preenchido. Ao autenticar, a ação original é retomada e o teste cobre
  visitante → login → POST → recarga (`test/ux/save_exam_test.dart:201`).
- **Login fechável:** a página empilhada mostra “Fechar” e se fecha sozinha
  quando a sessão chega; a rota inicial (`canPop == false`) não muda de
  comportamento (`lib/features/auth/auth_page.dart:38-47`, `:250-255`;
  `test/ux/auth_page_test.dart:82`, `:98`).
- **Destinos reais do Perfil:** “Provas salvas” e “Provas baixadas” selecionam
  a Biblioteca e rolam até a seção correspondente
  (`lib/features/home/profile_page.dart:84-91`;
  `lib/features/home/library_page.dart:12`, `:72`);
  “Atualizar meus dados” abre a folha de progresso com contadores reais e
  “Atualizar agora”, e não aparece para visitante
  (`lib/features/home/profile_page.dart:94-98`;
  `lib/features/home/sync_status_sheet.dart:21-60`;
  `test/ux/navigation_consistency_test.dart:212-275`). “Ajuda / sobre” abre
  diálogo com versão real (`lib/features/home/about_dialog.dart:7-21`).
- **Linguagem da interface — 2026-12-04:** textos do onboarding, importação,
  Focus Mode, biblioteca e envio foram simplificados para explicar ações e
  resultados com linguagem direta. A questão fictícia interativa foi removida;
  o slide de resolução usa ilustração estática sem enunciado ou alternativas.
- **Visitante:** pode abrir Importar/Criar pela navegação e pela Biblioteca. O
  editor salva o rascunho localmente; só a ação “Publicar para todos?” exige
  sessão e confirmação antes de enviar (`lib/features/home/home_page.dart`,
  `lib/features/home/library_page.dart`, `lib/features/publish/publish_page.dart`).
  Explorar continua disponível sem conta. A ação de publicação ainda não foi
  validada ponta a ponta com uma sessão real.
- **Ainda não validado:** entrega real de e-mail, allowlist, redirecionamento
  publicado, callback Android/Web e retomada após OAuth externo. O teste de
  retomada usa sessão simulada, não o provedor real. Não declarar o circuito
  externo validado.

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
