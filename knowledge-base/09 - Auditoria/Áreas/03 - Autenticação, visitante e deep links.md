---
tipo: area
area: autenticação, visitante e deep links
status: PARCIAL
classificacao: EVOLUIR
nivel: {correcao: 3, testes: 2, acoplamento: 3, clareza: 4, seguranca: 3, robustez: 2, aderencia: 2, portabilidade: 3}
fonte_codigo: [lib/features/auth/, lib/features/onboarding/, lib/core/navigation/share_link_service.dart, lib/features/share/share_link_page.dart, lib/core/backend/auth_repository.dart]
sha: 05a8fc1aab92d43f58ad7da8b24e710f9874d281
confianca: alta
atualizado: 2026-12-01
---

# Autenticação, visitante e deep links

## Resumo

O caminho principal funciona: visitante explora e resolve sem conta, login por
e-mail/senha e Google usa o Supabase Auth, o onboarding é pulável, e os links
`/provas/{id}` e `/provas/{id}/questoes/{id}` são validados e abertos no app. Em
2026-12-01, a recuperação de senha ganhou o ciclo local completo: o evento
`passwordRecovery` abre a tela de nova senha, que chama `updateUser`, valida a
confirmação e informa falhas de link expirado. O cadastro agora permite
reenviar a confirmação, informa o resultado e limita novas tentativas com
cooldown local. Permanecem sem verificação o envio real de e-mail e o
recebimento do deep link em dispositivo/navegador, além do acoplamento da home
ao cliente Supabase.
Classificação: **EVOLUIR**.

## Escopo e método

- Leitura integral de `lib/features/auth/auth_page.dart` (364 linhas),
  `auth_gate.dart` (45), `lib/core/backend/auth_repository.dart` (47),
  `lib/core/navigation/share_link_service.dart` (36) e
  `lib/features/share/share_link_page.dart` (187).
- Leitura de `lib/features/onboarding/onboarding_page.dart` (494 linhas) e de
  `lib/app.dart` (rotas).
- Inspeção de `android/app/src/main/AndroidManifest.xml`, `web/index.html`,
  `site/_redirects` e `supabase_config.dart` para redirects.
- Leitura dos testes `onboarding_responsive_test.dart`,
  `share_link_service_test.dart` e `ux/startup_test.dart`.
- Não foi executado login real, OAuth Google, confirmação de e-mail nem
  recebimento de link no Android/Web.

## O que faz de fato

| Comportamento | Estado | Evidência |
|---|---|---|
| Onboarding com três passos e “Pular” | Funcional | `onboarding_page.dart:20-39, 85-89` |
| Entrar sem conta | Funcional | `onboarding_page.dart:143-152` |
| Login e-mail/senha | Funcional | `auth_page.dart:56-84`, `auth_repository.dart:29-33` |
| Cadastro com nome | Funcional | `auth_page.dart:60-68`, `auth_repository.dart:18-27` |
| Confirmação de e-mail | Parcial | `auth_page.dart` orienta a verificar entrada/spam e permite reenvio com feedback e cooldown |
| Google OAuth | Funcional | `auth_repository.dart:35-41` |
| Recuperar senha | Funcional local; callback real não verificado | `auth_repository.dart` envia e atualiza senha; `auth_gate.dart` trata o evento e testes cobrem o fluxo da tela |
| Sessão observada na home | Funcional | `home_page.dart:59-77` escuta `onAuthStateChange` |
| Ações autenticadas contextuais | Parcial | `home_page.dart:616-660`; cada chamador decide continuar |
| Deep link de prova/questão | Funcional | `share_link_service.dart:16-35`, `share_link_page.dart:21-63` |
| Redirect Web | Funcional | `supabase_config.dart:35-38` aponta para `/app/` |
| Redirect Android | Funcional | `auth_repository.dart:15-16` e `AndroidManifest.xml:34-41` |
| Recuperação de senha no app | Funcional local | `AuthGate` escuta `passwordRecovery`; a tela valida e chama `updateUser` |
| Reenvio de confirmação | Funcional local; entrega não verificada | `AuthRepository.resendSignupConfirmation`; testes de sucesso, cooldown e rate limit |
| Biografia/avatar de perfil | Ausente | perfil só mostra nome/e-mail (área 4) |

## O que funciona

1. **Visitante real.** A home carrega catálogo público e a biblioteca local sem
   sessão; `savedExamIds` e `savedExamModels` retornam vazio quando não há
   usuário (`exam_repository.dart:102-104, 253-255`).
2. **Login contextual com intenção.** `_requireAccount` explica por que a conta
   é necessária e oferece “Continuar explorando”
   (`home_page.dart:616-660`). Quem chama `_toggleSave` só executa a ação depois
   de `true`, então o salvamento é retomado após login
   (`home_page.dart:393-398`).
3. **Redirects sem localhost.** Web usa `WEB_AUTH_CALLBACK` com padrão
   `https://prova-social.pages.dev/app/`; Android usa
   `provasocial://login-callback` (`supabase_config.dart:35-38`,
   `auth_repository.dart:15-16`).
4. **Deep link validado.** Só aceita UUID v1–v8 e caminho `/provas/...`; rejeita
   traversal (`share_link_service.dart:16-35`, teste
   `share_link_service_test.dart:19-22`).
5. **Página pública sem sessão.** `ShareLinkPage` busca prova pública, mostra
   procedência, questão e discussão; o botão de resolver abre o quiz
   (`share_link_page.dart:27-160`).
6. **Onboarding responsivo.** Testes cobrem desktop e paisagem sem overflow
   (`onboarding_responsive_test.dart:8-70`).

## O que está parcial

### Recuperação de senha fecha localmente; callback real ainda não foi validado

`AuthGate` escuta `AuthChangeEvent.passwordRecovery`; quando o SDK processa o
callback inicial ou recebido com o app aberto, a tela de nova senha valida a
senha e sua confirmação e chama `AuthRepository.updatePassword`, que usa
`updateUser(UserAttributes(password: ...))`. Erros conhecidos de link expirado
ou inválido levam a uma orientação para entrar e solicitar outro link; a tela
também informa falhas ocorridas ao salvar a senha.

Os testes de widget cobrem o evento, os estados de link expirado e o envio da
nova senha. Isso não comprova entrega do e-mail, allowlist no Supabase, nem que
Android ou Flutter Web abram o callback publicado; esses caminhos ainda exigem
teste real.

### Reenvio de confirmação implementado; entrega ainda não validada

No cadastro, se `response.session == null`, a tela orienta a verificar a caixa
de entrada e spam e oferece “Reenviar confirmação”. O `AuthRepository` chama
`auth.resend` com `OtpType.signup` e o mesmo redirect usado pelo fluxo de login.
Após sucesso, a tela informa que outro e-mail será enviado se a conta ainda
precisar de confirmação e aplica cooldown de 60 segundos. Códigos de rate limit
mostram orientação e também desativam temporariamente o botão.

Os testes cobrem o reenvio bem-sucedido, o cooldown, o mapeamento de rate limit e
a desativação do botão após limite. Eles não comprovam entrega SMTP,
configuração da allowlist, comportamento do provedor nem callback real em
Android/Web; esses caminhos exigem validação manual/remota.

### Intenção preservada apenas onde o chamador implementa

O mecanismo funciona em salvar e em algumas ações, mas é manual. Não há um
objeto de “intenção pendente” compartilhado; cada tela precisa lembrar de
retomar. A discussão (`question_discussion.dart`) e o quiz têm callbacks
próprios. Uma nova ação autenticada pode facilmente esquecer o retorno.

### Deep link real não testado

`ShareLinkService.parse` é testado, mas não há teste de integração que abra o app
com `provasocial://` ou `https://prova-social.pages.dev/provas/...` e confirme a
tela. O Android declara o host e o prefixo (`AndroidManifest.xml:43-51`), mas o
`site/_redirects` só cobre `/provas/*` para `/app/index.html`; não há prova de
que o link com dois segmentos (`/provas/{id}/questoes/{id}`) chega intacto ao
Flutter Web.

### Acoplamento ao cliente Supabase

A home usa `Supabase.instance.client.auth` diretamente em vários pontos
(`home_page.dart:62, 166, 598, 617, 694, 1437, 1847, 2349`), enquanto o login usa
`AuthRepository`. Isso duplica regras de sessão e dificulta testar visitante,
expiração e logout sem inicializar o Supabase real.

### Gate de onboarding engole falha de armazenamento

Se `SharedPreferences.getInstance()` falhar, `AuthGate` define
`completed = true` (`auth_gate.dart:31-35`), pulando o onboarding em vez de
mostrar erro. É uma escolha de não bloquear, mas esconde a falha e pode levar o
usuário direto para a home sem contexto.

## O que está ausente ou quebrado

- Teste de integração de deep link Android/Web.
- Objeto único de intenção pós-login.
- Uso de `AuthRepository` em toda a UI.
- Tratamento de sessão expirada com mensagem clara.
- Exclusão de conta e privacidade (não exigida nesta fase, mas ausente).
- iOS: sem configuração de URL scheme no repositório.

## Divergências documentação × código

| Afirmação | Realidade no SHA | Evidência |
|---|---|---|
| “Corrigir login Google/e-mail e deep links” | Login e links principais existem; recuperação de senha não conclui | `auth_repository.dart:43-44`; sem tela de update |
| “Preservar a intenção anterior ao login” | Só onde o chamador retoma manualmente | `home_page.dart:616-660` |
| “Android retorna ao app por URI configurada” | Declarado no manifesto e no repositório | `AndroidManifest.xml:34-41` |
| “Web retorna ao domínio oficial” | Padrão `/app/`, mas depende da allowlist do Supabase | `supabase_config.dart:35-38` |
| “Login opcional para explorar” | Implementado; visitante tem biblioteca local e catálogo | `home_page.dart:1437-1552` |

## Evidência de testes

- `share_link_service_test.dart:8-22` cobre construção, parsing e rejeição de
  rota malformada.
- `onboarding_responsive_test.dart:8-70` cobre largura de desktop e paisagem.
- `password_recovery_test.dart` cobre o evento de recuperação, a tela, a
  confirmação da senha e erros conhecidos de link expirado. `startup_test.dart`
  não cobre autenticação.
- `auth_confirmation_test.dart` cobre reenvio, cooldown, rate limit e o estado
  desativado do botão. Não há teste de entrega real de e-mail.
- Não há cobertura completa de `AuthPage`, erro de credencial, OAuth, sessão
  expirada, logout ou deep link real.
- `home_page` não tem teste dedicado de visitante; a cobertura de navegação
  existe em `test/ux/navigation_editor_test.dart`, mas não substitui um teste de
  sessão.

## Riscos

1. **Entrega do callback não verificada.** O fluxo local está coberto, mas a
   entrega e o retorno do link no app publicado ainda não foram testados.
2. **Entrega dependente do provedor.** Reenvio e cooldown funcionam localmente,
   mas entrega do e-mail e callback publicado ainda não foram validados.
3. **Regressão de visitante.** Uso direto de `Supabase.instance` pode lançar em
   teste ou em modo local, quebrando a promessa de explorar sem conta.
4. **Deep link quebrado em produção.** Parsing correto não prova entrega pelo
   sistema operacional ou pela hospedagem.
5. **Intenção perdida.** Nova ação autenticada pode não retomar o fluxo.
6. **Mensagem técnica.** `AuthException` desconhecida retorna `error.message`
   cru, possivelmente em inglês.

## Plano de refatoração da área

### Lote 1 — Fechar recuperação e confirmação

- **Concluído localmente (2026-12-01):** escutar `passwordRecovery`, permitir
  definir e confirmar nova senha, apresentar recuperação para erros de link e
  reenviar confirmação com feedback, rate limit e cooldown.
- Critério de aceite local: testes de widget cobrem recuperação, confirmação,
  sucesso/erros de link, reenvio e cooldown. Entrega em Android/Web e allowlist
  permanecem validação manual/remota.

### Lote 2 — Sessão centralizada

- Substituir `Supabase.instance.client.auth` na UI por `AuthRepository` injetado
  ou por um `AuthState` observável.
- Definir um `PendingIntent` reutilizável para salvar, publicar, comentar e
  seguir.
- Critério de aceite: home, perfil, biblioteca e share link funcionam com um
  fake de auth; visitante não inicializa cliente real em teste.

### Lote 3 — Deep link verificável

- Adicionar teste de integração Android/Web para `/provas/{id}` e
  `/provas/{id}/questoes/{id}`.
- Confirmar `.well-known/assetlinks.json` e a allowlist de redirect do Supabase.
- Critério de aceite: link abre a prova correta com app fechado e aberto.

### Lote 4 — Mensagens e estados

- Mapear códigos de erro conhecidos e usar mensagem humana; manter detalhe
  técnico apenas em log.
- Tratar sessão expirada durante ação com reautenticação contextual.
- Critério de aceite: testes de erro de credencial, e-mail não confirmado,
  sessão expirada e rede indisponível.

## Classificação por critério

| Critério | Nota | Justificativa |
|---|---:|---|
| Correção | 3 | Login, visitante e links principais funcionam; recuperação/confirmação incompletas. |
| Testes | 3 | Testes de widget cobrem recuperação de senha e reenvio; deep links e serviço real seguem sem teste de integração. |
| Acoplamento | 3 | Repositório existe, mas a UI usa o cliente Supabase direto. |
| Clareza | 4 | Fluxos e telas legíveis. |
| Segurança | 3 | Redirects corretos e sem localhost; falta prova de allowlist e de deep link. |
| Robustez | 3 | Recuperação e reenvio têm feedback local; erro de prefs esconde onboarding e callbacks reais seguem sem verificação. |
| Aderência | 3 | Fluxos locais de recuperação e reenvio existem; persistem lacunas de sessão e deep links. |
| Portabilidade | 3 | Android e Web configurados; iOS ausente. |

Classificação resultante: **EVOLUIR** — a autenticação principal está de pé, mas
o ciclo de conta e a verificabilidade de deep links ainda não fecham.

## Dependências

- Configuração de redirect URLs no painel do Supabase (não versionada).
- `.well-known/assetlinks.json` no domínio publicado.
- Área 15 para deploy do site e do Web app.
- Área 4 para perfil e biblioteca.
- Área 11 para login contextual em discussões.

## O que não foi verificado

- Login real por e-mail e Google no app publicado.
- Entrega de e-mail de confirmação/recuperação.
- Allowlist de redirect do projeto Supabase ativo.
- Deep link com app fechado, aberto e em navegador.
- Sessão expirada e refresh token.
- iOS e desktop.

## Links

- [[01 - Núcleo, inicialização, backend e atualizações|Área 1 — Núcleo]]
- [[04 - Catálogo, busca, feed, biblioteca e perfil|Área 4 — Catálogo e perfil]]
- [[11 - Social, discussões, comunidades e denúncia|Área 11 — Social]]
- [[15 - CI-CD, releases, site, Web e PWA|Área 15 — Distribuição]]
- [[../../01 - Produto/Navegação e Visitante|Navegação e Visitante]]
- [[Mapa das Áreas|Mapa das Áreas]]
