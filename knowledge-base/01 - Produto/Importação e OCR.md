---
tipo: area
area: importação e OCR
status: PARCIAL
classificacao: EVOLUIR
nivel: {correcao: 3, testes: 3, acoplamento: 2, clareza: 3, seguranca: 3, robustez: 3, aderencia: 3, portabilidade: 4}
fonte_codigo: [lib/core/import/, lib/features/publish/publish_page.dart, test/, qa/]
sha: ebe0900a2a9e8ac2bd32bea071a48a4a14f6b4ba
confianca: alta
atualizado: 2026-12-01
---

# Importação e OCR

## Estado do código observado em 2026-12-01

> Esta nota ainda contém especificações e medições históricas. A tabela abaixo
> foi corrigida para refletir o checkout `ebe0900`; os resultados de testes e
> corpus descritos adiante permanecem vinculados às datas e ambientes em que
> foram executados. Consulte
> [[../09 - Auditoria/Auditoria Geral 2026-11-30|auditoria geral]] para os
> limites mais recentes.

A auditoria profunda da área 9 está em
[[../09 - Auditoria/Áreas/09 - Importação, OCR, parser e quality gate|Importação, OCR, parser e quality gate]].
Resumo:

| Capacidade | Estado | Evidência |
|---|---|---|
| PDF com texto nativo, colunas e páginas preservadas | Funcional | `pdf_text_extractor.dart`, teste VUNESP 80/32 |
| OCR seletivo (PaddleOCR/ML Kit) | Parcial; não validado em aparelho | `ocr_router.dart:30` |
| Remoção de cabeçalho, rodapé, marca d'água e código | Funcional | `page_furniture_filter.dart` |
| Parser de múltipla escolha, certo/errado, asserção, discursiva e desconhecido | Funcional | `question_parser.dart` |
| Gabarito impresso com preservação da correção manual | Funcional | `answer_key_parser.dart` |
| Quality gate `good`/`review`/`retry` | Funcional | `import_quality_gate.dart:6` |
| Revisão humana com página original e preview | **Implementado** — estados estruturais (fazível/corrigível/não fazível) | `publish_page.dart:732,1733,2057` |
| Publicação de discursivas | Implementada no código; o estado da migration no Supabase remoto não foi verificado | `exam_publication_service.dart`, `20261110220000_content_versioning_and_discursive.sql` |
| Câmera, galeria e imagens | Ausentes; escopo adiado pelo ADR-0006. Não são critério do scanner atual | `ocr_service_native.dart` recebe página PDF; ver [[Entrada por imagem e câmera]] |
| Fila de feedback | Eventos e fila local implementados; endpoint, exportação e retorno remoto não verificados/pendentes | `feedback_queue.dart`, `import_feedback_service.dart` |

A implementação estrutural está **parcial**. Não declarar o scanner validado em
campo: falta ground truth real autorizado e reproduzível; OCR e fluxo ponta a
ponta ainda têm limites de validação descritos na auditoria. Não abrir câmera
como pendência do escopo atual sem nova decisão de produto.

## Fluxo pretendido

Arquivo → extração → reconhecimento de layout → OCR apenas quando necessário →
parser → vínculo de figuras → revisão humana → gabarito explicitamente
confirmado → rascunho → publicação confirmada.

## Escopo fechado por fase

A entrada não precisa nascer com todas as mídias. O scanner é entregue em
fases, sem fingir capacidade que não existe:

1. **Escopo atual — PDF, JSON e criação manual.** Texto nativo, OCR seletivo,
   layout, parser, gabarito, quality gate e revisão estão no código. Questões
   discursivas são aceitas pelo serviço local de publicação; aplicação/estado
   remoto da migration não foi verificado.
2. **Fora do escopo — imagens e câmera.** ADR-0006 adiou essa entrada. Reabrir
   exige nova decisão, novo ponto de entrada para OCR e validação em aparelho.
3. **Feedback.** Fila e eventos locais existem; transporte remoto, consentimento,
   retenção e painel não devem ser tratados como concluídos sem uma decisão e
   validação próprias.
4. **Validação de campo.** Ground truth autorizado, OCR nativo medido e
   métricas por banca/layout continuam pendentes. Sem amostra autorizada, o
   resultado é inconclusivo.

**Decisão:** nenhuma fase pode publicar questão com fórmula/imagem necessária
ausente ou com estrutura incompleta. “Não fazível” é um estado de revisão, não
uma exclusão silenciosa. A prova pode começar com as questões válidas e deve
mostrar separadamente quantas ficaram fora.

## Guardrails

- Manter página e coordenadas quando disponíveis.
- Detectar colunas, cabeçalhos, continuação entre páginas, alternativas e
  conteúdo visual; mostrar incerteza de forma explicativa, sem porcentagem.
- Não inferir gabaritos.
- Validar com ground truth autorizado; não usar benchmark sem licença como
  conteúdo do app.

## O que o código atual faz

- `PdfTextExtractor` extrai texto por página e usa coordenadas/layout para
  ordenar blocos. O `OcrRouter` considera suficiente uma camada nativa com pelo
  menos 20 caracteres; sem texto usa PaddleOCR primeiro e, com texto curto, ML
  Kit primeiro, com fallback para o outro motor quando disponível.
- O resultado por página conserva texto nativo e final, origem, rota, motor,
  confiança retornada pelo OCR, regiões/coordenadas e avisos. O stub de OCR não
  oferece OCR no Web.
- `QuestionParser` detecta candidatos por marcadores explícitos, sequência e
  evidências de alternativas; preserva página/posição, alternativas, formato,
  avisos, versões alternativas e IDs de material visual. Os formatos incluem
  múltipla escolha, certo/errado, asserção, discursiva e desconhecido.
- Os scores do parser são valores escolhidos por heurísticas fixas no código
  (por exemplo, `.94`, `.78`, `.65`); não são probabilidades treinadas nem
  calibradas. Os limites atuais de `.99` e `.80` mudam estados de revisão, mas
  não provam uma taxa de acerto. O parser atribui `fieldConfidence` para
  enunciado e alternativas nos caminhos implementados; isso não equivale a
  calibração nem comprova fidelidade real.
- `ImportQualityGate` verifica quantidade esperada quando informada,
  numeração, duplicatas, estrutura mínima e páginas sem texto. Seu status é
  `retry` quando não há página/questão utilizável ou todas as páginas são
  ilegíveis; avisos e inconsistências levam a `review`.
- O quality gate não verifica semanticamente se uma fórmula ou imagem citada é
  essencial nem se o conteúdo visual foi compreendido. Há associação de
  materiais visuais às páginas/questões, mas isso não significa que fórmulas ou
  alternativas dentro da imagem foram extraídas.
- No caminho inspecionado não há um extrator matemático dedicado que reconheça
  ou valide fórmulas como estruturas; texto OCR legível não prova que a fórmula
  foi reconstruída corretamente.
- `ImportDiagnosticEvent` gera códigos estruturais e impressão digital de
  padrões sem texto da prova. Existe fila local de eventos em
  `ImportFeedbackService`; endpoint/retorno remoto e autorização de envio não
  foram verificados. Não assumir que eventos locais são telemetria enviada.
- `ImportedDocument` local pode guardar texto por página, regiões,
  `SupportingMaterial` e preview JPEG serializado em Base64. O pacote de
  feedback exportado não deve copiar o documento inteiro nem carregar a imagem
  dentro do JSON: deve selecionar só as páginas autorizadas e anexá-las como
  arquivos separados.

## Evidência e limites dos testes

- Em 2026-11-04, os 11 arquivos de teste do scanner passaram com **105 testes
  aprovados e 1 ignorado**. O ignorado é o caderno ENEM 2025, cujo PDF não está
  versionado nesta máquina; o teste de gabarito do ENEM executou.
- O fixture sintético testa 80 questões em duas colunas, ordem, alternativas,
  página de origem e quality gate. É evidência de funcionamento estrutural para
  esse layout fabricado, não uma medida de precisão em provas reais.
- O teste VUNESP 2024 encontra 80 questões e mantém quatro questões visuais com
  alternativas vazias e aviso, além de páginas/preview associados. O fixture
  está versionado em `test/fixtures/` com `licenseStatus: not-verified` e
  `allowedForProductContent: false`; serve para QA local, mas sua licença não
  autoriza conteúdo de produto e o arquivo no repositório é um risco de
  redistribuição a decidir.
- O teste ENEM 2025, quando o PDF está presente, exige 90 questões em 32
  páginas, pelo menos 85 com cinco alternativas e no máximo 12 para revisão.
  Ele cobre duas colunas, marcador partido (“Quest ão”), marca d'água e
  continuação de comando entre colunas.
- O teste VUNESP trava o SHA-256 do próprio `question_parser.dart`; qualquer
  mudança no parser exige atualizar o snapshot de forma intencional e revisar o
  resultado. Isso protege contra regressão silenciosa, mas não substitui ground
  truth.
- `bancas_import_test.dart` cobre formatos de texto de várias bancas; isso não
  valida PDFs reais dessas bancas. O inventário não tinha fixture EPCAR/AFA.
- O benchmark disponível conta candidatos (2.419 em 46 PDFs), mas não possui
  gabarito estrutural anotado suficiente para calcular precisão/recall. O runner
  também não mede OCR nativo, compreensão de fórmulas ou fidelidade visual.
- Portanto, não mostrar ao aluno porcentagens de confiança nem descartar questão
  somente pelos atuais `.99`/`.80`. Use checks explícitos para questão,
  enunciado e alternativas exigidas pelo formato; em imagem/fórmula incerta,
  peça revisão humana. A ausência inequívoca de elemento exigido a classifica
  como não fazível, até correção manual.

## Contrato JSON de feedback escolhido

Exportar um relatório por problema em JSON v1 com chaves `snake_case` (padrão
já usado em `ImportDiagnosticEvent.toJson`). Identificadores de upload são
aleatórios; não reutilizar `ImportedDocument.id`, que é derivado do texto e
identificável por conteúdo. Não incluir gabarito, nome do arquivo, PDF completo,
respostas da tentativa, identidade ou ID de conta. Incluir confiança somente
com a origem explícita; o score do parser deve ser marcado como heurístico e
nunca como porcentagem de probabilidade.

Exemplo de formato (valores fictícios):

```json
{
  "schema_version": 1,
  "feedback_id": "550e8400-e29b-41d4-a716-446655440000",
  "created_at": "2026-11-04T12:00:00Z",
  "app_version": "0.7.5+15",
  "parser_version": "pacer-v4",
  "failure": {
    "type": "required_image_missing",
    "question_number": 53,
    "source_pages": [19],
    "source_position": 120,
    "details": null
  },
  "pages": [
    {
      "page_number": 19,
      "extracted_text": "Texto extraído da página...",
      "ocr": {
        "route": "paddle_ocr",
        "engine": "paddle_ocr",
        "engine_confidence": null
      },
      "ocr_regions": [
        {
          "text": "Trecho reconhecido...",
          "confidence": null,
          "points": [[12, 24], [300, 24], [300, 60], [12, 60]]
        }
      ],
      "attachment_id": "page-19"
    }
  ],
  "question_extracted": {
    "format": "multiple_choice",
    "statement": "Enunciado reconhecido...",
    "options": ["", "", "", "", ""]
  },
  "manual_correction": {
    "attempted": false,
    "question": null
  },
  "parser_score": {
    "value": 0.65,
    "kind": "heuristic_not_probability"
  },
  "attachments": [
    {
      "id": "page-19",
      "kind": "full_source_page",
      "page_number": 19,
      "media_type": "image/jpeg",
      "sha256": "0000000000000000000000000000000000000000000000000000000000000000",
      "file": "attachments/page-19.jpg"
    }
  ],
  "consent": {
    "text_and_question": true,
    "text_confirmed_at": "2026-11-04T12:00:00Z",
    "page_image": true,
    "page_image_confirmed_at": "2026-11-04T12:00:05Z"
  }
}
```

`failure.type` usa códigos estáveis e extensíveis: `question_not_detected`,
`statement_unreadable`, `objective_options_missing`,
`required_formula_missing`, `required_image_missing`,
`question_structure_incomplete`, `duplicate_question`,
`question_numbering_issue`, `unreadable_page` e `other`. O exportador transforma
os códigos atuais do diagnostic event nesses códigos de produto; não altera nem
transmite automaticamente o diagnóstico estrutural atual. Imagem da página
inteira é anexo JPEG separado, enviada só com consentimento explícito. Se não
houver consentimento para imagem, exportar texto/metadados com confirmação
separada. `pages` permite uma questão que continue por várias páginas;
`ocr_regions` é opcional e só deve ser incluído quando disponível. Seus pontos
são coordenadas na imagem de OCR do motor indicado, não coordenadas
normalizadas comparáveis entre motores. O status para retorno ao aparelho e
qualquer token secreto de recibo são armazenados separadamente, nunca no JSON
anônimo exportado.

`source_position` segue a posição de linha zero-based que o parser já registra.
`question_extracted` e `manual_correction.question` contêm enunciado, formato e
alternativas, mas não gabarito; o gabarito não é necessário para corrigir OCR e
deve continuar privado.

## Depois que uma correção fica disponível

Manter no aparelho de origem um recibo aleatório associado ao feedback, sem
identidade de conta. Quando a correção for liberada, mostrar aviso nesse
aparelho para tentar digitalizar novamente. Se resolver, marcar feedback como
resolvido; se persistir, manter o caso aberto para investigação. Perder os
dados locais do aparelho pode impedir o retorno anônimo, o que deve ser
explicado antes do envio.

## Rotina de retreinamento e regressão

O feedback não treina um modelo automaticamente. Ele alimenta uma fila de
engenharia com reprodução e teste de regressão. A rotina fechada é:

1. **Captura local.** A pessoa marca **Inválida**; o app guarda tipo de falha,
   questão, texto, páginas, correção manual e diagnóstico estrutural. Nada sai
   do aparelho sem confirmação.
2. **Consentimento e exportação.** A pessoa autoriza texto/metadados e,
   separadamente, a imagem da página. O JSON anônimo e os anexos são gerados
   com identificador aleatório.
3. **Triagem.** O painel do dono recebe o caso e o classifica como `new`,
   `triaged`, `duplicate`, `reproduced`, `fixed`, `verified` ou `wont_fix`.
   Duplicatas usam o fingerprint estrutural, não o texto literal.
4. **Reprodução.** A equipe tenta reproduzir com uma fixture minimizada. Não
   copiar a prova inteira para o repositório; guardar apenas o recorte necessário
   e autorizado.
5. **Correção e teste.** A correção entra com teste de regressão que falha antes
  e passa depois. O parser/OCR ganha versão (`pacer-v4` → próxima) e o caso é
   ligado à versão.
6. **Liberação e retorno.** O aparelho de origem é avisado para tentar de novo.
   Se funcionar, `verified`; se não, volta para investigação. A retenção é de
   até 90 dias após a resolução, com exclusão verificável.
7. **Métricas.** Medir tempo de triagem, taxa de reprodução, recorrência,
   falsos “não fazível” e cobertura por banca/layout. Não usar “curtidas” ou
   “Isso me ajudou” como rótulo de qualidade do parser.

**Política pretendida de dados:** por padrão, feedback serve para regressão e
melhoria de regras, não para treinar modelo. Uso para treinamento exige
consentimento específico, base legal e licença compatível. Conteúdo de terceiros
sem licença não entra em corpus de produto. No código atual, os eventos ficam em
fila local; `requestConsentAndExport()` ainda retorna `false` e não abre UI, e
não há envio remoto nem painel do dono verificados. O método de exportação monta
um JSON local apenas dos eventos previamente consentidos, sem provar que existe
um fluxo de consentimento/entrega funcional.

## Critérios de aceite do scanner

O fluxo atual de scanner cobre PDF, JSON e criação manual. A qualidade de campo
só pode ser declarada após os gates P1.0 e P1.3 abaixo com corpus autorizado.
Entrada por câmera/imagem está fora do escopo vigente pelo ADR-0006 e não é gate
de conclusão do fluxo atual. A especificação pode estar fechada antes da
implementação.

### P1.0 — PDF e revisão honesta

- Nenhuma questão esperada é perdida silenciosamente: ou é detectada, ou aparece
  na revisão com motivo.
- Instruções, sumário e número de página não viram questão no corpus autorizado.
- Ordem, página, alternativas e gabarito conferem no corpus autorizado.
- A UI não exibe porcentagem; exibe **fazível**, **corrigível** ou **não
  fazível** com justificativa estrutural.
- Fórmula/imagem necessária sem associação vai para revisão e não é publicada.
- Publicação aceita discursivas sem inventar correção; prova objetiva sem
  gabarito continua podendo ser salva/resolvida como rascunho, sem publicação.
- `good`/`review`/`retry` têm testes de regressão.

### Escopo futuro adiado — câmera e imagens (ADR-0006)

- Captura pela câmera e galeria, múltiplas páginas, recorte e perspectiva.
- Ordenação, associação à página e o mesmo pipeline de layout/parser.
- Teste em aparelho pequeno e médio, light/dark e fonte ampliada.
- Limites de tamanho, quantidade e tempo visíveis antes da captura.

### P1.2 — Feedback e aprendizado (parcial no código)

- Fila local, consentimento, JSON/anexos, painel do dono e triagem.
- Caso minimizado vira teste de regressão; parser/OCR é versionado.
- Retorno por recibo anônimo no mesmo aparelho.
- Retenção de 90 dias e exclusão verificáveis.

### P1.3 — Campo

- OCR nativo validado em Android real; iOS se houver suporte.
- Corpus autorizado com texto, duas colunas, imagem, fórmula e discursiva.
- Precisão/recall medidos por banca/layout, não apenas contagem de candidatos.
- Web declara a ausência de OCR antes da seleção do arquivo.

## Decisões de produto derivadas da auditoria

- Não exibir score de confiança numérico ao aluno. Exibir estados explicativos
  (**fazível**, **corrigível**, **não fazível**) baseados em evidência estrutural
  e revisão; score sozinho não exclui questão. Imagem/fórmula possivelmente
  necessária, mas sem associação verificável, vai para revisão humana.
- Não usar curtidas nem **“Isso me ajudou”** como rótulos de moderação. Medir
  falsos bloqueios pelas respostas rejeitadas que a revisão humana aprova;
  medir violações que passaram pelo classificador pelas respostas publicadas
  que uma revisão humana posterior confirma como violação. Reações de utilidade
  são uma métrica de qualidade separada.
- Cada tentativa de prova de revisão guarda um snapshot de suas questões. A
  lista pendente evolui entre tentativas; acertos saem dos erros pendentes e
  ficam no histórico, podendo ser incluídos à parte em **Revisar de novo**.
- Explicações não exibem confiança numérica na primeira versão. A origem fica
  explícita: oficial com fonte, escrita por uma pessoa ou gerada por IA. Se
  houver mistura de conteúdo humano e gerado, separar e rotular cada trecho.
- No Inspirion 15 e no C85, usar o mesmo conjunto representativo de questões e
  registrar modelo/configuração exatos, versão do modelo/runtime, tempo da
  primeira resposta e duração total, memória observada, falhas e avaliação
  humana de correção/clareza. O conjunto deve cobrir texto, matemática/fórmula,
  questão com imagem e enunciado longo. Não fixar um limite de desempenho antes
  de medir os aparelhos concretos; explicação é experimental, opcional e não
  pode bloquear a prova.

## Pendências de implementação

As seguintes capacidades foram **implementadas parcialmente** até 2026-11-10:

1. ✅ Remover a porcentagem de confiança da UI e introduzir estados estruturais
   (`fazível`, `corrigível`, `não fazível`) com motivo — `QuestionFeasibility` enum.
2. ✅ Ajustar a publicação para aceitar discursivas e manter o início de prova
   objetiva sem gabarito — `ExamPublicationService.allowOpenEnded: true`.
3. ✅ Criar fila local e serviço de registro — `DiagnosticQueue` +
   `ImportFeedbackService`. Isso não inclui UI de consentimento, painel do dono
   ou envio remoto.

Pendências restantes:

1. Obter ground truth autorizado e medir precisão/recall por banca/layout (P1.3).
2. Validar OCR nativo em aparelho (P1.3).
3. Resolver a proveniência/versionamento do corpus sem adicionar PDFs completos.
4. Implementar consentimento, painel do dono e transporte do feedback somente
   após decisão de privacidade/backend.
5. Câmera/galeria seguem adiadas pelo ADR-0006; não são pendência do lote atual.
6. Fixture EPCAR/AFA e outras bancas dependem de ground truth e licença
   compatíveis.

## Fonte

- [AGENTS.md — importação e digitalização](../../AGENTS.md)
- [[../09 - Auditoria/Áreas/09 - Importação, OCR, parser e quality gate|Auditoria profunda da área 9]]
- [[Fluxo de Entrada e Criação|Fluxo de Entrada e Criação]]
