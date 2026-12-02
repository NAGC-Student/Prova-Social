---
tipo: area
area: publicação, pacotes, mídia e Storage
status: PARCIAL
classificacao: EVOLUIR
nivel: {correcao: 3, testes: 2, acoplamento: 3, clareza: 4, seguranca: 4, robustez: 3, aderencia: 2, portabilidade: 4}
fonte_codigo: [lib/features/publish/publish_page.dart, lib/core/backend/exam_publication_service.dart, lib/core/backend/digital_exam_service.dart, lib/core/backend/exam_media_repository.dart, lib/core/backend/content_delivery_repository.dart, lib/core/backend/content_package_service.dart, supabase/migrations/20261101002428_exam_media_publication.sql, supabase/migrations/202611070002_content_delivery.sql]
sha: 1a2b3c4d5e6f7890abcdef1234567890abcdef12
confianca: alta
atualizado: 2026-12-01
---

> **Atualização 2026-11-08.** `content_files`, o bucket `exam-content` e suas
> políticas foram promovidos de SQL solto para
> `supabase/migrations/202611070002_content_delivery.sql`, aplicado e testado
> por `scripts/local_db_test.sh`. O arquivo original está congelado em
> `docs/historico/sql/`. **Nenhuma migration foi aplicada no Supabase remoto.**
> O texto de auditoria abaixo descreve o estado em `05a8fc1`.

# Publicação, pacotes, mídia e Storage

## Resumo

A publicação funciona de ponta a ponta: o editor valida metadados e gabarito, salva
a cópia local, exige login, confirma a visibilidade pública, publica via RPC e
tenta montar um pacote offline com questões e imagens. O desenho de segurança é
bom: o servidor valida autoria, posição da questão, propriedade do asset e limites
de tamanho; o cliente verifica SHA-256 ao baixar; e o download tem limites de
pacote e de bytes de imagem. As lacunas são de **produto e operação**: a "imagem
da questão" publicada é a **página inteira** do documento, não a figura recortada;
não existem banco de imagens licenciadas, autoria, licença ou recorte; toda prova é
publicada como `community`, mesmo com fonte oficial; o assunto de todas as
questões vira `Geral`; falhas do pacote compacto agora são informadas sem sugerir
republicar; quotas e reserva idempotente foram adicionadas apenas localmente e
ainda não estão implantadas no Supabase remoto.
**Discursivas já são suportadas na publicação** (`allowOpenEnded: true`),
publicando sem `correctIndex`; objetivas continuam exigindo gabarito.
Classificação: **EVOLUIR**.

## Escopo e método

- Leitura integral de `lib/core/backend/exam_publication_service.dart` (233
  linhas), `digital_exam_service.dart` (314), `exam_media_repository.dart` (256),
  `content_delivery_repository.dart` (143) e `content_package_service.dart` (48).
- Leitura dirigida de `lib/features/publish/publish_page.dart` (2.379 linhas):
  escolha de publicação (`171-247`), importação PDF/JSON (`248-428`), etapas de
  processamento (`428-915`), revisão e edição (`997-2301`), validação
  (`1317-1344`), exportação (`1273-1308`) e `_publish` (`1451-1572`).
- Leitura da migration `20261101002428_exam_media_publication.sql` (209 linhas) e
  de `docs/historico/sql/content_delivery_v1.sql` (140).
- Leitura dos testes `test/content_package_test.dart`,
  `test/digital_exam_service_test.dart`, `test/exam_media_cache_test.dart` e
  `test/question_media_gallery_test.dart`.
- Não foi feito upload real ao Storage, nem publicação contra o Supabase ativo,
  nem teste de RLS com duas contas. A análise é estática.

## O que faz de fato

| Comportamento | Estado | Evidência |
|---|---|---|
| Escolha entre PDF, JSON e criação manual | Funcional | `publish_page.dart:171-247` |
| Importação de JSON com limite de 4 MB | Funcional | `publish_page.dart:140-170` |
| Processamento com etapas reais | Funcional | `publish_page.dart:428-915` |
| Revisão humana antes de publicar | Funcional | `publish_page.dart:997-2301` |
| Exigência de revisão e gabarito | Funcional (objetivas) | `publish_page.dart:1317-1344` |
| Publicação de discursivas | Implementado (`allowOpenEnded: true`) | `exam_publication_service.dart:50-56`, `publish_page.dart:1461` |
| Salvar rascunho local antes de publicar | Funcional | `publish_page.dart:1465`; `1122-1127` |
| Login contextual na publicação | Funcional | `publish_page.dart:1466-1475` |
| Confirmação explícita de visibilidade | Funcional | `publish_page.dart:1476-1498` |
| Publicação relacional via RPC | Funcional | `exam_publication_service.dart:99-137` |
| RPC transacional com mídia | Funcional | `20261101002428...sql:98-168` |
| Validação de autoria e posição da mídia | Funcional | `20261101002428...sql:128-151` |
| Deduplicação de imagem por SHA-256 | Funcional | `exam_media_repository.dart:93-169` |
| Limite de 5 MB por imagem | Funcional | `exam_media_repository.dart:89-91`; `202611...sql:9` |
| Cache LRU de imagens | Funcional | `exam_media_repository.dart:226-255` |
| Download com verificação de hash | Funcional | `exam_media_repository.dart:207-223` |
| Pacote gzip de questões e manifesto | Funcional | `digital_exam_service.dart:65-93` |
| Limites de pacote e descompressão | Funcional | `content_delivery_repository.dart:14-16, 106-132` |
| Fallback para catálogo relacional | Funcional | `digital_exam_service.dart:148-168` |
| Imagem da figura recortada | Ausente | sobe `page.previewBytes` inteiro, `publish_page.dart:1516-1527` |
| Banco de imagens licenciadas | Ausente | nenhuma referência a licença/autoria/crédito em `lib/` |
| Recorte e confirmação da imagem | Ausente | nenhuma UI de crop |
| Publicação como fonte oficial | Quebrado | `p_source_type: 'community'` fixo, `exam_publication_service.dart:80` |
| Preservação do assunto da questão | Quebrado | `'topic': 'Geral'` fixo, `exam_publication_service.dart:64` |
| Falha de pacote visível ao usuário | Parcial | `PublishedExamPackageException` preserva o ID já publicado e a tela orienta não republicar; ainda sem retry |
| Coleta de mídia órfã | Parcial | só assets criados na tentativa, `exam_media_repository.dart:173-188` |
| Tabelas de pacote em migration | Funcional | `content_files`, bucket e políticas em `202611070002_content_delivery.sql`; provedores versionados nas migrations seguintes |

## O que funciona

1. **Publicação com validação em duas camadas.** O cliente exige título,
   categoria, fonte, duração, questões revisadas e gabarito completo
   (`publish_page.dart:1317-1344`); o servidor repete as validações e ainda
   limita a 300 questões, 8 MB de questões e 900 imagens
   (`exam_publication_service.dart:32-94`). Não é possível publicar prova
   objetiva sem gabarito.
2. **RPC transacional para mídia.** `publish_exam_with_media` valida cada
   referência, confere que o asset pertence ao usuário e que a posição existe
   antes de chamar `publish_exam`; depois associa as imagens e verifica se todas
   foram inseridas (`20261101002428...sql:128-166`). Se a associação falhar, a
   transação inteira desfaz. Isso evita prova publicada pela metade.
3. **Segurança de Storage coerente.** O bucket `exam-content` é privado, limita
   cada objeto a 25 MB e aceita apenas gzip, binário e imagens webp/svg/png/jpeg
   (`202611...sql:202-207`). As políticas de insert exigem que o caminho comece
   pelo UID e contenha `media` ou `exams/<examId>` de prova do próprio autor
   (`docs/historico/sql/content_delivery_v1.sql:100-116`). Leitura pública só para prova publicada.
4. **Deduplicação por conteúdo.** O asset é endereçado por
   `${user.id}/media/${sha256}.${ext}` e a tabela tem `unique (owner_id, sha256)`
   (`exam_media_repository.dart:106`; `202611...sql:13`). Duas questões que usam
   a mesma página não gastam dois objetos.
5. **Concorrência tratada.** Se duas sessões subirem o mesmo arquivo, o código
   tenta novamente a linha existente por três vezes antes de desistir e remover o
   objeto (`exam_media_repository.dart:118-168`). O asset criado em uma
   publicação que falhou é removido se ainda não estiver associado
   (`exam_media_repository.dart:173-188`).
6. **Integridade no download.** A imagem só entra no cache se o SHA-256 bater
   (`exam_media_repository.dart:211-220`); o pacote só é aberto se o tamanho
   comprimido e o hash baterem (`content_delivery_repository.dart:124-132`). O
   `ContentPackageService.open` valida o tamanho declarado no trailer do gzip e
   o tamanho real depois de descompactar (`content_package_service.dart:30-47`).
7. **Limites no download offline.** Manifesto e questões têm teto de 16 MiB
   descompactados (`digital_exam_service.dart:111-130`), a prova aceita no máximo
   300 questões e 900 imagens, e o total de imagens não pode passar de 12 MiB
   (`digital_exam_service.dart:141-145, 228-230, 269-272`).
8. **Fallback explícito.** Se o pacote não existir ou estiver inválido, o
   download usa o catálogo relacional, que já traz `exam_media` e
   `media_assets` (`digital_exam_service.dart:148-168, 210-227`;
   `exam_repository.dart:35-36`). Prova antiga continua baixável.
9. **Cache com orçamento.** Tanto imagens quanto pacotes usam cache de bytes com
   limite (24 MiB e 16 MiB) e deduplicação de download em andamento
   (`exam_media_repository.dart:44-48, 190-205`;
   `content_delivery_repository.dart:18-20, 75-92`). Um asset maior que o
   orçamento é devolvido mas não retido.
10. **Download offline autocontido.** O `LocalExam` baixado guarda páginas com
    bytes, MIME, hash e alt text, permitindo exibir a prova sem rede
    (`digital_exam_service.dart:273-312`).

## O que está parcial

### A "imagem da questão" é a página inteira

O `AGENTS.md` §11 pede uma aba para enviar imagem do aparelho, escolher imagem já
enviada, pesquisar imagem pública licenciada, informar autoria, licença e URL de
origem, recortar e confirmar antes de salvar.

O que existe é diferente: ao publicar, o app percorre as páginas de origem de cada
questão e envia `previewBytes` da **página inteira** como JPEG
(`publish_page.dart:1500-1529`). Consequências:

- quem abrir a questão vê a página do PDF, não a figura;
- duas questões da mesma página referenciam o mesmo asset (bom para espaço), mas
  ambas mostram a página toda;
- o alt text é genérico (“Página N da questão M”), não descreve a figura;
- não há como enviar uma imagem avulsa, escolher uma imagem já enviada, pesquisar
  banco licenciado, recortar ou confirmar o enquadramento;
- não há autoria, licença, URL de origem nem crédito na tabela `media_assets`
  (`202611...sql:3-14`).

O pipeline de importação até preserva páginas e materiais de apoio
(`imported_document.dart:127-155`), mas a publicação achata isso em páginas
inteiras. A funcionalidade de imagem descrita no produto não foi construída; foi
feita uma aproximação que serve para “não perder a figura”, não para publicar
figuras.

### Toda prova é da comunidade, mesmo com fonte oficial

`ExamPublicationService` envia `p_source_type: 'community'` fixo
(`exam_publication_service.dart:80`) e repete `'community'` no manifesto
(`exam_publication_service.dart:187`). O editor não pergunta se a prova é oficial,
enviada pela comunidade ou não verificada. Com isso:

- uma prova baixada do site oficial da banca continua marcada como
  “Enviado pela comunidade”;
- o `SourceBadge` nunca mostra “Fonte oficial” para conteúdo publicado pelo app;
- o manifesto offline repete a classificação errada.

A tabela `exams` provavelmente aceita `official`, mas o cliente não oferece a
escolha e o servidor não infere pela URL. É uma divergência direta do princípio
“a procedência deve estar sempre visível e correta”.

### Assunto perdido na publicação

Todas as questões são enviadas com `'topic': 'Geral'`
(`exam_publication_service.dart:64`). O editor tem campo de assunto por questão
na revisão, e a importação tenta detectá-lo, mas a publicação descarta. Isso
quebra busca por tópico (área 4), agrupamento por disciplina, recomendações e
estatísticas por assunto. O pacote offline também herda `Geral`.

### Falha do pacote compacto após publicação relacional

Depois de publicar, o serviço tenta criar o pacote gzip e sobe questões e
manifesto. Se essa etapa falha, `PublishedExamPackageException` carrega o ID da
prova já publicada e a tela avisa que a publicação relacional continua disponível
e que o usuário não deve republicar. O catálogo relacional continua sendo o
fallback, mas:

- o objetivo de distribuir JSON compacto em vez de linhas relacionais não é
  cumprido;
- não há métrica nem aviso de quantas provas estão sem pacote;
- ainda não existe retry de pacote na tela;
- uma quota ou falha de serviço é apresentada como falha do pacote, sem detalhes
  operacionais nem ação de recuperação.

Além disso, `DigitalExamService.upload` sobe primeiro `questions.json.gz` e
depois `manifest.json.gz`. O novo fluxo reserva cada slot imutável como `pending`
antes da escrita Turso e só o torna `ready` depois; se a escrita/finalização
falhar, a mesma carga pode ser repetida sem criar uma segunda linha. Um pacote de
questões já concluído pode continuar sem o manifesto; não há limpeza automática
ou retry de ambos como operação única.

### Tabelas de pacote fora das migrations (histórico)

Em `05a8fc1`, `content_files`, o bucket e as políticas de `exam-content` estavam
em `content_delivery_v1.sql`, um arquivo solto na raiz de `supabase/`, enquanto
as migrations versionadas só criavam `media_assets` e `exam_media`. Um ambiente
novo provisionado por migrations não tinha:

- a tabela `content_files`;
- as políticas de leitura/escrita de pacote;
- o bucket e a política de `exams/...` no Storage.

**Resolvido em 2026-11-08** pela migration
`202611070002_content_delivery.sql`, que cria a tabela, insere o bucket e
recria as políticas de forma idempotente. Continua válido o limite do código:
ele trata `PGRST202` para RPC ausente, mas não trata tabela ausente no upload do
pacote. `docs/historico/sql/digitalization_v1.sql` permanece como evidência
histórica e não é aplicado.

### Sem coleta de órfãos e sem métrica de mídia

`discardIfUnattached` só remove assets criados na tentativa atual. Um asset que
já existia (mesmo hash de uma publicação anterior) e não foi associado continua
no bucket e na tabela para sempre. Também não há rotina para:

- remover assets sem `exam_media`;
- remover pacotes antigos da mesma prova;
- recalcular uso por usuário;
- avisar sobre approaching quota do bucket.

O `unique (owner_id, sha256)` evita duplicata, mas não impede acúmulo.

### Pacote escolhe “mais recente” por nome, não por versão

`readyPackagesForExam` ordena por `created_at` e o download pega o primeiro
`manifest.json.gz` e o primeiro `questions.json.gz`
(`digital_exam_service.dart:103-120`). O manifesto aponta para o
`questionsFileId` correto, então o pareamento é seguro. Mas não há campo de
versão do pacote, nem garantia de que o manifesto mais recente corresponde à
versão publicada atual. Republicar a mesma prova com conteúdo alterado gera um
novo par; o mais recente vence por data. Se dois uploads acontecerem no mesmo
segundo, a ordem é indefinida. Falta `exam_version` explícito no manifesto e na
consulta.

### `content_files` pode ser alterado pelo dono sem validação de consistência

A política de update permite ao dono alterar qualquer coluna, incluindo
`object_key`, `sha256`, `compressed_bytes` e `status`, desde que continue sendo o
dono (`docs/historico/sql/content_delivery_v1.sql:62-65`). Não há validação de que o novo objeto
existe, tem o tamanho declarado ou pertence ao mesmo exame. O download confia nos
metadados para autorizar e limitar; um cliente malicioso com a própria conta pode
criar metadados incoerentes. O impacto é limitado à própria prova, mas enfraquece
a ideia de que o servidor é a fonte de verdade do pacote.

### Publicação legada com associação parcial

Se a RPC transacional não existir, o serviço cai no caminho antigo: publica a
prova e depois associa imagens uma a uma (`exam_publication_service.dart:127-144`).
Se uma associação falhar, lança `PublishedMediaAttachmentException` e a UI avisa
“não publique novamente” (`publish_page.dart:1551-1560`). É uma boa mensagem,
mas não há:

- retry automático das imagens faltantes;
- lista de quais falharam;
- ferramenta para anexar depois;
- reconciliação entre manifesto e banco.

O usuário fica com uma prova pública incompleta e sem caminho de correção.

## O que está ausente ou quebrado

- Envio de imagem avulsa, escolha de imagem existente e busca em banco licenciado.
- Recorte, confirmação de enquadramento e alt text descritivo.
- Autoria, licença, crédito e URL de origem da imagem.
- Classificação correta de procedência (`official`, `community`, `unverified`).
- Preservação do assunto por questão.
- Aviso e retry de falha do pacote offline.
- Coleta de assets e pacotes órfãos.
- `content_files` e políticas de pacote em migration versionada.
- Versão explícita do pacote e ordenação determinística.
- Validação de consistência no update de `content_files`.
- Retry/reconciliação de mídia no caminho legado.
- Teste de publicação real, RLS com duas contas, upload e falha de pacote.
- Teste de download com manifesto e questões de versões diferentes.

## Divergências documentação × código

| Afirmação | Realidade no SHA | Evidência |
|---|---|---|
| “Aba para enviar imagem, escolher imagem e pesquisar imagem licenciada” | Só envia páginas inteiras do PDF automaticamente | `publish_page.dart:1500-1529` |
| “Informar autoria, licença e URL de origem” | Nenhum campo; tabela não tem colunas | `202611...sql:3-14` |
| “Recortar e confirmar antes de salvar” | Não existe recorte nem confirmação | nenhuma referência a crop |
| “Fonte oficial / enviado pela comunidade / não verificada” | Toda publicação vira `community` | `exam_publication_service.dart:80, 187` |
| “Assunto por questão” | Publicação força `Geral` | `exam_publication_service.dart:64` |
| “Distribuir JSON e imagens otimizadas” | Pacote gzip é versionado; falha é visível como sucesso relacional parcial, sem retry | `digital_exam_service.dart:65-93`; `exam_publication_service.dart` |
| “Pacotes com hash e integridade” | Sim, no download | `exam_media_repository.dart:214-220`; `content_delivery_repository.dart:127-131` |
| “Bucket configurado por migration” | `content_files`, bucket e políticas migrados em 2026-11-08 e presentes no remoto; versão dos pacotes adicionada no remoto em 2026-12-01 | `202611070002_content_delivery.sql`; `20261201131720_content_package_versioning.sql` |

## Evidência de testes

- `test/content_package_test.dart` cobre apenas compressão e restauração de JSON
  sem perda.
- `test/digital_exam_service_test.dart:13-...` cobre download de manifesto,
  questões, imagem, verificação de hash e gravação offline com `MockClient`.
- `test/exam_media_cache_test.dart` cobre LRU e orçamento de bytes.
- `test/question_media_gallery_test.dart` cobre descrição acessível da imagem
  original.
- Não existe `test/exam_publication_service_test.dart`.
- Não há teste de upload, deduplicação entre sessões, órfão, falha de pacote,
  RLS de `media_assets`/`exam_media`, Storage, `content_files`, recorte, licença,
  procedência ou assunto.
- O teste de download não cobre pacote com manifesto de uma versão e questões de
  outra, nem imagem acima do limite.

## Riscos

1. **Figura errada.** O usuário vê a página inteira em vez da figura e precisa
   procurá-la no meio do texto.
2. **Procedência mentida.** Prova oficial aparece como comunitária, minando a
   confiança no selo.
3. **Busca degradada.** Todo assunto vira `Geral`, então filtro e recomendação
   por tema não funcionam.
4. **Offline silenciosamente quebrado.** Publicação “bem-sucedida” sem pacote
   reduz a distribuição ao caminho relacional.
5. **Ambiente novo incompleto.** `content_files` ausente quebra o pacote sem
   mensagem clara.
6. **Storage crescendo sem controle.** Órfãos e versões antigas não são
   coletados.
7. **Publicação parcial no caminho legado.** Prova pública sem algumas imagens e
   sem forma de corrigir.
8. **Licenciamento.** Imagem de página de PDF pode violar direito autoral e não
   há metadado para auditar.

## Plano de refatoração da área

### Lote 1 — Procedência e assunto corretos

- Adicionar seletor obrigatório de procedência no editor (`official`,
  `community`, `unverified`) com texto explicativo e URL de fonte quando
  `official`.
- Enviar o assunto real de cada questão; usar `Geral` apenas como fallback
  explícito.
- Persistir a procedência no manifesto e no pacote.
- Critério de aceite: prova oficial publicada exibe “Fonte oficial”; busca por
  assunto encontra a questão; teste de publicação cobre os três valores.

### Lote 2 — Mídia como figura, não página

- Criar uma etapa de mídia na revisão: extrair regiões de figura da página,
  permitir enviar imagem, escolher uma já enviada, recortar, definir alt text e
  confirmar.
- Modelar autoria, licença e URL de origem em `media_assets` (ou tabela
  associativa) e exibir crédito na questão.
- Se não houver banco licenciado na primeira versão, limitar a imagens do próprio
  usuário e deixar o estado “pesquisar imagem pública” explicitamente indisponível.
- Critério de aceite: questão com figura mostra só a figura; alt text descreve;
  licença e autoria ficam visíveis; teste de widget cobre imagem sem licença
  (bloqueada) e com licença.

### Lote 3 — Pacote observável e versionado

- Propagar falha de pacote para a UI com estado “publicada, pacote pendente” e
  botão “Tentar gerar pacote novamente”.
- Incluir `examVersion`/`packageVersion` no manifesto e ordenar por versão, não
  por data.
- Limpar pacotes antigos e questões órfãs após sucesso.
- Critério de aceite: falha de Storage não mostra sucesso silencioso; download
  sempre pega o pacote da versão publicada; pacote antigo é removido.

### Lote 4 — Schema versionado e consistência

- ~~Mover `content_delivery_v1.sql` para migration idempotente.~~ **Feito em
  2026-11-08** em `202611070002_content_delivery.sql`; `digitalization_v1.sql`
  já está coberto pela migration de mídia e ficou congelado como evidência.
- Restringir o update de `content_files` ou validar no servidor que objeto,
  tamanho e hash conferem.
- Criar rotina de coleta de assets/pacotes órfãos e métrica de uso.
- Critério de aceite: ambiente criado só com migrations tem bucket, tabelas e
  políticas; teste de RLS cobre update malicioso; rotina remove órfão de teste.

### Lote 5 — Caminho legado e reconciliação

- No fallback sem RPC transacional, registrar quais imagens falharam e oferecer
  “Anexar imagens pendentes”.
- Criar reconciliação entre manifesto e `exam_media` para detectar prova pública
  incompleta.
- Critério de aceite: falha parcial pode ser corrigida sem republicar; painel
  lista provas com mídia faltante.

## Classificação por critério

| Critério | Nota | Justificativa |
|---|---:|---|
| Correção | 3 | Publicação e download funcionam; procedência, assunto e figura estão errados. |
| Testes | 2 | Só pacote, download mockado, cache e galeria; publicação e RLS sem teste. |
| Acoplamento | 3 | Serviços separados, mas editor de 2.379 linhas e Storage/DB misturados na UI. |
| Clareza | 4 | Nomes, comentários e mensagens de erro bons; falha de pacote invisível. |
| Segurança | 4 | RLS forte, hash e limites; update de `content_files` frouxo e SQL fora de migration. |
| Robustez | 3 | Transação boa; pacote silencioso, órfãos e versão indefinida. |
| Aderência | 2 | Falta banco de imagens, licença, recorte e procedência correta. |
| Portabilidade | 4 | Funciona em mobile/web; depende de `FilePicker` e Storage. |

Classificação resultante: **EVOLUIR** — a infraestrutura de publicação é segura e
transacional, mas o conteúdo publicado ainda não representa a figura nem a
procedência que o produto promete.

## Dependências

- Área 2 para `sourceType`, `topic` e modelo de mídia.
- Área 6 para versão da prova usada na correção.
- Área 8 para conflito de versão e reenvio.
- Área 9 para extração de figuras e revisão humana.
- Área 12 para migrations, RLS e RPC.
- Área 16 para o componente de crédito/licença e estados de mídia.
- Decisão de produto sobre banco de imagens licenciadas e política de direitos.

## O que não foi verificado

- Upload e download reais no Supabase Storage.
- RLS com duas contas tentando ler/alterar asset alheio.
- Comportamento quando `content_files` não existe no ambiente.
- Tamanho real de um pacote de 80 questões com imagens.
- Publicação de prova com 300 questões e 900 imagens.
- Falha de quota do bucket.
- Recuperação de publicação parcial no caminho legado.
- Compatibilidade de `FilePicker.saveFile` em Android/iOS/Web.

## Links

- [[02 - Domínio, modelos e regras|Área 2 — Domínio]]
- [[04 - Catálogo, busca, feed, biblioteca e perfil|Área 4 — Catálogo]]
- [[06 - Tentativas, resultados e pontuação|Área 6 — Resultados]]
- [[07 - Persistência local, backups e provas locais|Área 7 — Persistência]]
- [[08 - Sincronização, offline, idempotência e conflitos|Área 8 — Sincronização]]
- [[09 - Importação, OCR, parser e quality gate|Área 9 — Importação]]
- [[12 - Supabase, schema, RLS e RPCs|Área 12 — Backend]]
- [[../../01 - Produto/Importação e OCR|Importação e OCR]]
- [[Mapa das Áreas|Mapa das Áreas]]

## Atualização 2026-12-01 — pacotes estruturados pelo Turso

Novos pacotes `questions.json.gz` e `manifest.json.gz` passam pela Supabase
Edge Function `turso-packages`; o app não conhece nem recebe o token Turso.
A função exige sessão Supabase para upload, confere autoria e versão usando o
JWT do chamador, valida JSON/gzip, SHA-256 e limites (4 MiB comprimidos,
16 MiB descompactados), grava o BLOB no Turso e só então registra metadados
imutáveis em `content_files` com a chave service-role somente no servidor. A
migration revoga INSERT direto de clientes para evitar metadados Turso falsos.
No download, a função consulta os metadados com o JWT do chamador (ou chave
pública para visitantes); a RLS do Supabase decide se a linha é visível antes
de qualquer leitura Turso. PDF original não entra nesse fluxo.

Pacotes já guardados em Supabase Storage continuam legíveis. Novos uploads não
recaem silenciosamente para esse Storage se Turso estiver indisponível. A
prova relacional permanece como fonte de conteúdo e compatibilidade; a falha
do pacote é registrada pela publicação.

`20261201160000_turso_package_provider.sql` substitui a constraint e a policy
de `content_files`: aceita `supabase_storage` legado ou `turso` com chave exata
por dono/prova/versão/hash. A migration aborta se encontrar metadados do
provedor removido, sem reclassificar ou apagar objetos. O esquema independente
do banco Turso está em `turso/migrations/0001_content_packages.sql` e já foi
aplicado ao banco remoto; alterações futuras nesse schema são versionadas
separadamente das migrations Postgres.

Os sete testes locais da função cobrem upload autorizado, rejeição de prova
alheia, sessão ausente, hash incorreto, leitura respeitando RLS e limite de
request; a suíte PostgreSQL local testa aceitação do provedor Turso e rejeição
do provedor removido. O banco `prova-social-content` foi criado em
`aws-sa-east-1`, o schema `content_packages` foi aplicado, e um teste real
HTTPS de escrita/leitura de BLOB passou; a linha temporária foi removida. O
token está limitado a leitura/inclusão de linhas e tem expiração de 90 dias.
`TURSO_DATABASE_URL` e `TURSO_AUTH_TOKEN` foram configurados como secrets no
Supabase e guardados no `.env` local ignorado pelo Git.
Um teste temporário de armazenamento no Turso aceitou 32 BLOBs no limite de
4 MiB (128 MiB no total); leitura e gravação foram medidas e todas as linhas
foram removidas. Os bytes eram `zeroblob`: não validam gzip nem o handler.

As cinco migrations já aplicadas no Supabase foram recuperadas e alinhadas
com o histórico remoto; o SQL da versão `20261201131729` foi comparado byte a
byte. `20261201160000_turso_package_provider.sql` continua pendente: o
`db push --dry-run` exige `SUPABASE_DB_PASSWORD`, e a tentativa de aplicação
via Management API foi cancelada na confirmação do cliente, sem executar SQL.
A Edge Function ainda não foi publicada, portanto o app não pode usar novos
uploads Turso. A migration precisa ser aplicada e o handler publicado antes
de qualquer teste de fluxo completo. Ver
[[../../06 - Decisões/ADR/ADR-0018 - Entrega de pacotes estruturados pelo Turso|ADR-0018]].

O rollout usa libSQL estável, não o novo motor Turso em beta opt-in, e não
assume que uso além das cotas publicadas seja gratuito. Também falta uma
rotina confiável de limpeza de BLOBs quando metadados são removidos por
cascata de conta; não habilitar exclusão de contas antes dessa limpeza.

## Atualização 2026-12-01 — privilégios de cliente

A migration remota `20261201131729_restrict_client_database_permissions.sql`
limita grants por ação/coluna e remove update/delete de clientes em
`content_files`; a policy anterior ainda permite INSERT do autor da prova e da
versão. A validação estrita do pacote pronto, MIME, gzip, tamanho e caminho
canônico para `supabase_storage`/Turso pertence à migration pendente
`20261201160000_turso_package_provider.sql`, que também revoga INSERT direto e
deixa o registro para a Edge Function. Até aplicá-la, não habilitar uploads
Turso no app.
A exclusão de objetos Supabase agora exige que não haja linha de pacote ou
mídia apontando para o objeto. O banco/schema Turso e seus secrets estão
configurados; a migration Postgres `20261201160000_turso_package_provider`
segue pendente e a Edge Function ainda não foi deployada.

## Atualização 2026-12-01 — orçamento de crescimento antes do público

### Evidência medida localmente

- O perfil local do corpus tem 45 provas e 1.613 questões. Serializando o
  formato de questões do app, uma estimativa com gzip nível 6 caiu de 3.617.468
  bytes para 1.062.713 bytes (70,6% menor); o maior pacote textual foi 55.275
  bytes para 95 questões, 1,32% do teto atual de 4 MiB. Não havia imagens e a
  medição usou gzip Python, portanto não é uma medida byte a byte do encoder
  Dart nem representa a prova máxima de 300 questões.
- A compressão de texto já entrega bom resultado. Não há evidência para trocar
  gzip ou para remover campos de domínio agora; manter catálogo relacional para
  pesquisa e pacote gzip imutável para offline é uma duplicação intencional.
- Após a carga de teste, índices da tabela vazia `question_reports` retinham
  4.464 kB. Um `VACUUM FULL` apenas local reduziu a tabela/índices para 56 kB e
  o banco local de 22 MB para 17 MB. O script de limpeza foi corrigido para
  incluir essa tabela. `VACUUM FULL` bloqueia a tabela e não deve virar rotina
  de produção.

### Riscos que ainda podem gerar crescimento ou custo sem controle

- No baseline da auditoria de 2026-11-30, os limites eram somente por operação:
  publicação aceitava até 300 questões e 8 MB de payload; mídia até 5 MiB por
  arquivo e 12 MiB por prova; pacote até 4 MiB comprimido/16 MiB descompactado
  e request de 6 MiB. A migration local desta rodada adiciona quotas para
  pacotes Turso, mas ainda não foi aplicada no remoto. Publicações relacionais,
  tentativas, mídia e escrita social continuam sem quota de produto por usuário.
- Cada publicação nova envia dois arquivos gzip (`questions` e `manifest`).
  No fluxo atual local, cada arquivo envolve autenticação, rate limit, reserva
  e finalização no Supabase, além de uma escrita Turso. Isso não é telemetria de
  tráfego real, e a Edge Function ainda não foi publicada.
- No download frio, a tela lista metadados; cada um dos dois arquivos busca
  metadados no app e novamente na função, depois lê uma linha Turso. São até
  cinco leituras Supabase, duas invocações Edge e duas leituras Turso por prova.
  A resposta Edge está marcada `private, no-store`; o cache Flutter é apenas
  em memória e limitado a 16 MiB. Isso protege privacidade, mas não reduz
  leituras repetidas após reinício ou em dispositivos diferentes.
- A reserva serializa o slot e aplica limites de frequência, bytes e pacotes
  para uploads Turso no código local; ela não limita concorrência global de
  leitura, downloads, versões relacionais, tentativas ou escrita social. A
  limpeza de blobs órfãos e a reconciliação de reservas/contadores ainda não
  estão implementadas; o token atual não tem permissão de exclusão.
- A documentação Supabase consultada em 2026-12-01 informa que projetos Free
  entram em read-only acima de 500 MB de banco e que Edge Functions hospedadas
  têm 256 MB de memória e 2 s de CPU por request. O perfil sintético `full`
  anterior chegou a 856 MB, mas mistura centenas de milhares de tentativas,
  respostas e interações; é um alerta de escala, não uma previsão de uso real.
  Na data desta auditoria, os planos ainda não haviam sido conferidos; a
  verificação da conta em 2026-12-01 está registrada abaixo. Fontes:
  [Database and Disk Size](https://supabase.com/docs/guides/platform/database-size)
  e [Edge Function limits](https://supabase.com/docs/guides/functions/limits).

### Plano recomendado antes de abrir publicação

Plano original da auditoria de 2026-11-30; o estado atual das ações está
registrado na atualização de 2026-12-01.

**P0 — bloqueios de lançamento**

1. **Pacotes Turso: feito no checkout local, rollout pendente.** A migration
   define quotas por usuário/globais e rate limit atômico, com `429` e
   `Retry-After`. A conta observada tem overages desabilitados e a quota do
   provedor foi consultada; conferir a nomenclatura/preço no painel antes do
   rollout. Ainda definir limites confiáveis para publicações relacionais,
   mídia, tentativas sincronizadas e frequência de escrita social; o cliente
   não é controle de quota.
2. Medir bytes e operações por serviço: Postgres e tabelas de maior crescimento,
   Storage/mídia, bytes e rows read/written do Turso, invocações Edge, tamanho
   dos pacotes, falhas e bloqueios por quota. Configurar alertas antes da cota
   contratada e um interruptor que bloqueie novos uploads sem bloquear leitura
   ou respostas locais.
3. **Reserva idempotente: feita localmente; compensação pendente.** A reserva
    impede duplicação de metadados para o mesmo slot e permite retry do mesmo
    hash. Implementar limpeza/reconciliação comprovável de BLOBs e reservas
    parciais. Projetar também exclusão segura de versões/contas; não ampliar o
    token de upload para permitir delete.
4. Antes de liberar o fluxo, conferir a fatura e proteção contra exclusão,
    aplicar migrations e publicar a função somente com autorização. Depois
    testar upload/download, duplicata, erro de cota, interrupção entre os dois
    bancos e carga concorrente em staging.
5. Reduzir round trips de download/upload e testar cache apenas para bytes
   imutáveis e públicos. Conteúdo privado continua sem cache público; o TTL e
   revogação devem ser definidos antes de mudar `no-store`.

**P1 — depois das métricas iniciais**

- Considerar um pacote por versão contendo questões e manifesto, para reduzir
  chamadas e linhas lidas; exigir versão de schema e compatibilidade com os
  pacotes atuais antes de migrar.
- Definir política de retenção/exportação para tentativas e respostas. Não
  apagar atividade de estudo automaticamente nem particionar tabelas antes de
  medir volume, custo e necessidade de histórico.
- Testar no staging o limite real de 300 questões, payload de 8 MB, imagens no
  limite, decompression bomb rejeitada e vários uploads/downloads simultâneos.
  O benchmark atual do corpus não cobre imagens, Edge real nem plano pago.
- Preservar PDF fora do backend e publicar mídia apenas com procedência/licença
  resolvida. Otimizar imagens licenciadas separadamente; não há ganho útil em
  trocar gzip de texto até que medições de tráfego mostrem o contrário.

Não recomendo particionamento, remoção de índices ou redução dos limites de
conteúdo nesta rodada: os dados locais são pequenos e o gargalo de produção
ainda não foi medido. O primeiro ganho verificável é controle de escrita,
telemetria e redução de round trips — não comprimir mais o texto.

## Atualização 2026-12-01 — limites e reserva idempotente Turso

A migration `20261202002736_turso_package_write_limits.sql` implementa, somente
no checkout local:

- no máximo 10 pedidos autenticados de upload por usuário/minuto, limitados
  antes da descompressão;
- no máximo 40 pacotes novos e 64 MiB comprimidos por usuário/mês-calendário
  UTC;
- teto global inicial de 100.000 pacotes e 1 GiB comprimido;
- um slot imutável por dono/prova/versão/nome, mais validação dos limites no
  banco.

Como a publicação completa envia `questions.json.gz` e `manifest.json.gz` em
separado, a cota de 40 arquivos permite no máximo 20 versões completas por
usuário/mês; retries idempotentes não consomem novos slots, mas continuam
sujeitos ao rate limit. Rever esse teto contra a frequência real de publicação
antes de abrir o fluxo.

Os contadores e a linha `pending` são reservados na mesma transação PostgreSQL.
O handler valida a sessão, solicita a reserva, grava o BLOB em Turso e só então
marca a linha `ready`. Repetir a mesma carga é idempotente; outro hash para o
mesmo slot retorna conflito. Limites por usuário retornam `429` com
`Retry-After`; capacidade global esgotada retorna `503`. Falhas intermediárias
preservam uma reserva `pending`, que pode ser retomada com o mesmo pacote e não
fica publicamente visível.

Os valores são guardrails conservadores e provisórios, não foram derivados do
plano efetivo da conta Turso/Supabase. O contador global é deliberadamente
persistente e não diminui automaticamente: liberar capacidade exige comprovar
remoção do BLOB e reconciliar os contadores. Limpeza automática de BLOBs e
Reservas `pending`, alertas operacionais, quota de leitura/download, limites
para tentativas e escrita social, e teste em staging continuam pendentes. Antes
do rollout, conferir a fatura, habilitar proteção contra exclusão e definir
procedimento de reconciliação.

A publicação agora informa quando a prova relacional foi publicada mas o pacote
compacto falhou, e orienta não republicar; ainda não oferece retry. Validação
local nesta rodada: 10 testes Node da função, suíte SQL isolada incluindo
quota/RLS/reserva concorrente, e 9 testes de caracterização da publicação
passaram. Nenhuma migration, função ou carga foi enviada ao Supabase/Turso
remotos.

### Verificação de plano e limites reais — 2026-12-01

Consultas somente de leitura à conta confirmaram a diferença entre guardrails
locais e cotas do provedor:

- Turso CLI `v1.0.34`: organização `personal`, plano `starter`, overages
  desabilitados; 5,0 GB de storage, 500M rows read, 10M rows written e 3,0 GB
  de embedded syncs. Uso indicado: 16 kB de storage, menos de 0,1M leituras e
  escritas. O banco `prova-social-content` tem 16 kB; consulta SQL confirmou
  zero pacotes e zero bytes BLOB. A documentação diz que consultas acima das
  cotas com overages desabilitados retornam `BLOCKED`, então o risco observado
  é indisponibilidade, não cobrança automática. O site de preços usa o nome
  `Free`, enquanto CLI/documentação de uso dizem `Starter`; a fatura do painel
  permanece a fonte final para preço nominal.
- Supabase: organização no plano `free`, projeto `Prova Social` ativo em
  `sa-east-1`; banco com 13 MB de 500 MB permitidos (cerca de 2,6%), zero linhas
  `content_files` para Turso e zero linhas `pending`. O projeto tem zero Edge
  Functions implantadas. A organização já lista dois projetos ativos, que
  esgotam a cota padrão de dois projetos Free; um terceiro projeto ativo exige
  pausar/remover um dos atuais ou mudar de plano.
- `turso db show` relata proteção contra exclusão desativada. A conta também
  mostra 2/3 locations usadas, embora a única base listada tenha uma instância
  em `aws-sa-east-1`. O significado desse contador não ficou explicado pela
  documentação consultada; não criar réplicas antes de conferi-lo.
- O CLI `supabase migration list --linked` mostrou
  `20261201160000_turso_package_provider.sql` e
  `20261202002736_turso_package_write_limits.sql` sem versão remota. Nenhuma
  migration nem função foi publicada.

A quota local de 1 GiB é um limite cumulativo de bytes comprimidos, não uma
garantia de que o tamanho físico do banco Turso ficará abaixo de 1 GiB. Também
não limita rows read, egress Supabase ou chamadas da Edge Function. Pela
documentação de cobrança, Supabase Free inclui 500 mil invocações de Edge
Functions por mês; cada invocação conta mesmo com resposta de erro (OPTIONS é
excluído). Como o handler usa `verify_jwt=false` para permitir download público,
o rate limit por usuário não limita invocações inválidas/sem sessão. A função
também lê e interpreta o corpo JSON (até 6 MiB) antes de validar Auth. Não há
invocações atuais desta função porque ela não está implantada, mas precisa de
proteção upstream ou separação entre upload autenticado e download público
antes do rollout.

Fontes oficiais consultadas: [preços Turso](https://turso.tech/pricing),
[uso e cobrança Turso](https://docs.turso.tech/help/usage-and-billing),
[status do Turso Cloud](https://docs.turso.tech/feature-status),
[cotas Supabase](https://supabase.com/docs/guides/platform/billing-on-supabase),
[preço de invocações Edge](https://supabase.com/docs/guides/functions/pricing),
[controle de custos Supabase](https://supabase.com/docs/guides/platform/cost-control)
e [FAQ de cobrança Supabase](https://supabase.com/docs/guides/platform/billing-faq).
