> **Fonte histórica consolidada (2026-12-01):** contratos e trabalho restante foram resumidos no [Plano Mestre](../../knowledge-base/00%20-%20Central/Plano%20Mestre.md), Lote 3. Esta fonte contém duplicações e placeholders; não é uma fila vigente. A implementação parcial no checkout não valida o corpus nem os gates experimentais.

# Plano de Implementação: ML Local — Classificador de Bancas + Eficiência de Recursos

## Contexto

O app já possui OCR local via:
- **PaddleOCR** (ONNX Runtime) — engine principal no Android (`paddleocr_android` package)
- **Google ML Kit** — fallback e engine do iOS

Pipeline de importação atual (`lib/core/import/`):
1. Extrai texto nativo do PDF (`PdfTextExtractor`)
2. Roteia para OCR se texto insuficiente (`OcrRouter`)
3. `VisualLayoutDetector` detecta colunas e classifica regiões via regras heurísticas
4. `VisualQuestionAssembler` reconstrói questões a partir dos blocos visuais
5. `ExamMetadataSuggester` sugere metadados via regex (banca, instituição, ano, etc.)

---

## Objetivos (P0)

1. **Classificador de bancas** via ML local, integrado ao `ExamMetadataSuggester`, usando **evidence fusion** (ML + regex) com fallback preservado.
2. **Auditoria e otimização de recursos** do pipeline de importação (APK size, RAM, CPU, armazenamento, latência) — transversal a toda a importação.

Não criar modelos de região/anomalia neste momento.

---

## Decisões Arquiteturais Fixas

| Decisão | Valor |
|---------|-------|
| **Modelo inicial** | TF-IDF (word + char n-grams) + classificador linear (Logistic Regression / Linear SVM) |
| **Export** | ONNX se infraestrutura nativa suportar; caso contrário, implementação pura Dart |
| **Plataforma P0** | Android only (iOS/Web/Desktop usam regex) |
| **Integração** | `ExamMetadataSuggester` mantém autoridade final; ML fornece evidência via `BancaEvidenceProvider` |
| **Unknown/OOD** | Threshold calibrado por classe + validação cruzada com regex; **não usar 0.7 como default para classes sem calibração** |
| **Dados de treino** | Corpus de provas reais (fixtures permitidas) + sintéticas; split por prova |
| **Eficiência** | Carregamento sob demanda, liberação de referências, processamento por páginas, deduplicação por SHA-256, limites de cache |
| **Regra de fidelidade** | **Nenhuma otimização pode reduzir a fidelidade da reconstrução das provas**. Questões, alternativas, ordem, elementos visuais e continuidade entre páginas devem ser preservados integralmente. |
| **Fidelity regression gate** | Comparação semântica antes/depois: hash/normalização dos textos; quantidade e conteúdo das alternativas; integridade dos vínculos com assets; posição e ordem dos blocos visuais; associação de materiais compartilhados; continuidade cross-page. Rejeitar se houver perda de conteúdo. |
| **ML não é crítico** | Falha do classificador não interrompe a importação. Regex funciona sem modelo. ML melhora metadados quando disponível. Conflito gera revisão, não decisão forçada. |
| **Janela de entrada unificada** | **Mesma janela no treino e na inferência**: componente `BancaInputWindowBuilder` (compartilhado). Processar páginas sequencialmente até 5 páginas não vazias OU N chars úteis (o que ocorrer primeiro). Pular páginas vazias. N = percentil 95 do comprimento útil no corpus, teto 5000. Registrar `pages_used`, `chars_used`, `stop_reason` ("pages" | "chars" | "end_of_document"). Prioridade de parada: 1) `chars` (limite de chars atingido), 2) `pages` (5 páginas não vazias consumidas), 3) `end_of_document`. Não fixar 5000 antes da análise do corpus. |

---

## Fase 0: Auditoria de Viabilidade + Baseline de Recursos (obrigatória, primeira)

**Objetivo duplo:** (a) Verificar se `paddleocr_android` expõe inferência genérica; (b) Medir baseline de recursos do pipeline atual **por tipo de documento**.

### 0.1 Viabilidade ONNX

| Item | Como verificar | Critério |
|------|----------------|----------|
| Canal expõe `runInference(modelPath, inputs)` | `PaddleOCR.kt`, `ORTSessionManager.kt`, MethodChannel | Aceita modelo arbitrário + tensores nomeados |
| Sessões ONNX reutilizáveis/poolable | `ORTSessionManager.kt` | Thread-safe, múltiplas sessões simultâneas |
| Carregamento de assets Flutter no nativo | `assetManager` + `flutter_assets` | Bytes acessíveis sem cópia para armazenamento interno |
| ONNX Runtime version lock | `build.gradle.kts` | `1.31.1` declarada, consistente com `THIRD_PARTY_NOTICES.md` |
| Overhead por modelo extra | `analyze_apk_size.py` | < 3 MB (pesos INT8 apenas, sem `.so` duplicadas) — **limite exploratório da auditoria** |
| **Ciclo de vida Paddle vs ML Kit** | `PaddleOCR.kt`, `OcrServiceNative.kt` | **Não presumir pooling**: identificar modelo real de lifecycle (sessão compartilhada? singleton? thread-safe? dispose real? múltiplas sessões?) |

### 0.2 Baseline de Recursos — Matriz por Tipo de Documento

**Execução:** Testes de integração em dispositivos reais (versões suportadas pelo `minSdk` real) via `flutter drive` / `integration_test` + instrumentação nativa Android (adb shell, Perfetto, `dumpsys meminfo`).

**Tipos de documento a testar (mínimo 3 repetições exploratórias, ≥ 30 execuções para benchmark conclusivo):**

| Tipo | Exemplos | Por que medir separado |
|------|----------|------------------------|
| PDF nativo (texto) | ENEM, FUVEST recentes | Baseline mínimo; sem OCR |
| PDF digitalizado (imagem) | Provas antigas, scan | OCR full; maior CPU/RAM |
| PDF misto | CEBRASPE, FGV | Texto nativo + regiões imagem |
| Muitas imagens/diagramas | ITA, IME, militares | Renderização + extração assets |
| Grande (>50 MB, 100+ pág) | Concursos extensos | Streaming, temp storage, GC |

**Métricas por tipo (coletadas via instrumentação nativa validada):**

| Métrica | Como medir (nativo Android) | Classificação |
|---------|----------------------------|---------------|
| **APK size** (arm64) | `flutter build apk --analyze-size` | Orçamento funcional obrigatório |
| **RAM peak (PSS)** | `Debug.MemoryInfo.totalPss` / `dumpsys meminfo <pid>` / `cat /proc/<pid>/status` (VmRSS) / Perfetto | Hipótese de desempenho a validar |
| **RAM incremental (PSS)** | Diff PSS antes/depois da importação | Hipótese de desempenho a validar |
| **CPU time (user+sys)** | `adb shell dumpsys cpuinfo` / Perfetto trace | Hipótese de desempenho a validar |
| **Temp storage peak** | Monitorar dir cache via `FileStat` polling | Hipótese de desempenho a validar |
| **Latência/página p95** | Timestamp nativo por etapa (OCR/layout/assemble) | Hipótese de desempenho a validar |
| **Throughput** | Páginas processadas / segundo total | Hipótese de desempenho a validar |
| **Tempo ML banca** | Isolado do pipeline | Hipótese de desempenho a validar |
| **Cold start ML** | Primeira inferência (load + warm) | Hipótese de desempenho a validar |
| **Vazamento memória** | Diff PSS após 3 imports sequenciais | Hipótese de desempenho a validar |
| **Impacto ML no tempo total** | Diff tempo total com/sem ML | Hipótese de desempenho a validar |

**Contexto adicional obrigatório por run:**
- RAM disponível antes da importação
- Versão do Android e modelo do dispositivo
- Resolução e DPI utilizados na renderização
- Estado de aquecimento do OCR (cold/warm)
- Modo de economia de energia ativo?
- Tempo separado: extração nativa | OCR | renderização | montagem
- Temperatura/estado térmico quando disponível

**Regra de validação simultânea:** Todas as métricas de tempo (CPU time, latência/página p95, throughput) **devem ser medidas no mesmo run**, mesmo dispositivo, mesmo workload — não isoladamente.

**Hierarquia de medição de memória (obrigatória):**
- Métrica principal: `Debug.MemoryInfo.totalPss` (PSS total do processo)
- Complementar: `/proc/self/status` (VmRSS) quando acessível
- Perfetto: análise detalhada em versões compatíveis (API 28+)
- `dumpsys meminfo`: validação externa e diagnóstico
- Perfetto não é obrigatório para API 21; validar disponibilidade por versão
- Registrar separadamente: Heap Dart, Heap Java, Heap nativo, PSS total, RSS (quando disponível), memória disponível do dispositivo
- Target de pressão de memória não deve depender exclusivamente de RSS absoluto

**Instrumentação de memória (documentar método efetivo):**
- PSS total: `Debug.MemoryInfo.totalPss`
- Heap Java: `Debug.getRuntimeStat("art.java.heap")` ou equivalente
- Heap nativo: `Debug.getRuntimeStat("art.native.heap")` ou equivalente
- Heap Dart: medir por mecanismo compatível com configuração de build (não assumir Dart VM Service em release)
- RSS: `/proc/self/status` (VmRSS) quando acessível
- Memória disponível: `ActivityManager.MemoryInfo`
- Não somar métricas sobrepostas; registrar indisponibilidade em vez de estimar

**Validação de instrumentação (obrigatória antes de definir targets):**
- Confirmar disponibilidade de `dumpsys meminfo`, `/proc/<pid>/status`, Perfetto nas versões suportadas
- Estabelecer método único de medição de PSS para consistência (PSS + nativo se possível)
- **Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.**

**Definições operacionais:**
- CPU time: tempo de CPU efetivamente consumido, user + system
- Wall-clock: tempo transcorrido na operação
- Latência por página: tempo de serviço por página (não tempo total atribuído à página)
- Throughput: páginas concluídas divididas pelo wall-clock end-to-end
- Tempo total: início da importação até a conclusão/publicação

Os indicadores precisam ser medidos no mesmo workload, mas não podem ser tratados como unidades equivalentes. Para uma importação de 80 páginas, throughput de 2 páginas/s implica wall-clock de até 40 segundos. Isso não implica automaticamente CPU time de 40 segundos. Registrar os dois separadamente.

**Validação de instrumentação (obrigatória antes de definir targets):**
- Confirmar disponibilidade de `dumpsys meminfo`, `/proc/<pid>/status`, Perfetto nas versões suportadas
- Estabelecer método único de medição de PSS para consistência (PSS + nativo se possível)
- **Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.**

**Classificação dos limites de recursos:**

| Limite | Classificação |
|--------|---------------|
| Artifact completo ≤ 1 MB | Orçamento funcional obrigatório |
| APK delta ≤ 5 MB (Dart) / ≤ 10 MB (ONNX) | Orçamento funcional obrigatório |
| Overhead nativo < 3 MB | Limite exploratório da auditoria |
| RAM peak ≤ 180 MB | Hipótese de desempenho a validar |
| RAM incremental ≤ 100 MB | Hipótese de desempenho a validar |
| CPU time ≤ 40s | Hipótese de desempenho a validar |
| Latência/página p95 ≤ 3s | Hipótese de desempenho a validar |
| Throughput ≥ 2 pág/s | Hipótese de desempenho a validar |
| Cold start ML ≤ 200ms | Hipótese de desempenho a validar |
| Vazamento memória ≤ 5 MB | Hipótese de desempenho a validar |
| Impacto ML ≤ 100ms | Hipótese de desempenho a validar |

Os targets de PSS, CPU, latência, throughput, cold start e armazenamento devem ser tratados inicialmente como hipóteses. Após o baseline, congelar os orçamentos viáveis antes da implementação da otimização. Não flexibilizar os requisitos de fidelidade para atingir um target de desempenho.

**Instrumentação de memória:**
- Confirmar os métodos disponíveis em cada API suportada. Não assumir que `Debug.getRuntimeStat` está disponível ou representa a decomposição desejada em todas as versões.
- Registrar método, versão, limitações e indisponibilidade.
- Não inferir heap Dart a partir de PSS ou RSS.
- Não somar métricas sobrepostas.
- Não comparar medições coletadas por mecanismos diferentes como se fossem equivalentes.
- Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.

**Entregável:** Relatório `knowledge-base/05 - Qualidade/Benchmark de Recursos do Pipeline de Importação.md` com números por device/API/tipo + contexto adicional.

**Se auditoria ONNX falhar:** Implementar classificador em Dart puro — sem dependência nativa extra.

---

## Fase 1: Preparação e Análise do Dataset (paralela à Fase 0)

### 1.1 Extração de Corpus — Fonte Canônica

Script: `tools/ml/training/banca_classifier/prepare_corpus.py`

- **Fonte canônica:** O script recebe um manifesto explícito de fontes permitidas (proveniência, licença/permissão, hash, `proof_id`, `source_group_id`). `test/fixtures/exams/` é apenas uma das fontes possíveis. Documentos fora do manifesto não entram automaticamente no treinamento ou avaliação. O relatório identifica documentos ignorados e o motivo.
- Output: JSONL `{banca_id: str?, label_status: str, label_source: str, year: int?, source: str, proof_id: str, pages_used: int, chars_used: int, stop_reason: "pages"|"chars"|"end_of_document", sha256: str, is_synthetic: bool, template_id: str?, source_group_id: str}`
- Normalização: contrato independente `BancaTextNormalizer` (não `_normalize()` do `ExamMetadataSuggester`)
- **Janela unificada via `BancaInputWindowBuilder` (compartilhado treino/inferência)**:
  - Processar páginas sequencialmente até 5 páginas não vazias OU N chars úteis (o que ocorrer primeiro)
  - Pular páginas vazias
  - N = percentil 95 do comprimento útil no corpus, teto 5000
  - Aplicar exatamente a mesma normalização do treino (`BancaTextNormalizer`)
  - Ignorar páginas vazias (não contam para limite de 5 páginas)
  - Parar no meio de uma página se atingir N chars (truncar página)
  - Registrar `pages_used` (páginas não vazias usadas), `chars_used` (code points após normalização), `stop_reason` ("pages" | "chars" | "end_of_document")
  - Mesmo código/logica no script de treino e na inferência Dart
- **SHA-256** de cada PDF no metadata (deduplicação futura)
- **Marcar explicitamente** sintéticas, templates, documentos derivados
- **Comprimento útil**: excluir páginas vazias, cabeçalhos repetidos, OCR ruidoso
- **Definir N final** = percentil 95 do comprimento útil no corpus, teto 5000
- **Cobertura de identificação por banca** em diferentes valores de N
- **Entregável**: N final da janela + dataset pronto para Fase 2 + componente `BancaInputWindowBuilder` (Python + Dart com testes de equivalência)

### 1.2 Análise Exploratória

- Distribuição de classes (amostras por banca)
- Overlap vocabular entre bancas
- Comprimento médio de texto por prova
- Anos cobertos por banca
- **Tamanho do vocab TF-IDF** estimado vs target (< 50k features)
- **Identificar bancas com < 10 amostras reais** para estratégia de augmentação
- **Agrupar documentos derivados** por `source_group_id` antes do split
- **Cobertura de identificação por banca** em diferentes valores de N
- **Entregável**: N final da janela + dataset pronto para Fase 2

### 1.3 Split Estratificado (Isolamento Rigoroso)

- **Por prova** (nunca por página)
- **Holdout de bancas inteiras**: 2-3 bancas mantidas **exclusivamente** para teste OOD — **não participam** do split 70/15/15 das bancas conhecidas
- **Isolamento adicional**: provas sintéticas, templates, versões digitalizadas e documentos derivados das mesmas provas NUNCA no mesmo split que o original (mesmo `source_group_id` → mesmo grupo)
- **source_group_id**: identificador de grupo representando a origem documental real, agrupando PDF original, versões digitalizadas, comprimidas, reorganizadas, cópias com metadados alterados, versões com OCR, provas sintéticas derivadas, documentos com conteúdo substancialmente compartilhado. Não depender exclusivamente de SHA-256.
- **source_group_id com múltiplas origens**: se um mesmo grupo contém documentos com rótulos diferentes, não separar documentos do mesmo grupo entre treino/validação/teste/OOD; não resolver divergência por maioria automática; encaminhar para adjudicação; se origem não puder ser determinada, excluir o grupo das métricas conclusivas e registrar motivo.
- **Criar relatório de possíveis duplicatas** por similaridade textual e estrutural. Casos suspeitos revisados antes do split.
- **Viabilidade estatística do split**: se uma classe não possuir ≥ 30 provas independentes no teste, marcar como `insufficient_data`. Não fabricar amostras para cumprir mínimos.
- Split das bancas conhecidas: 70% treino / 15% val / 15% teste (estratificado por banca)
- Registrar `proof_id`, `sha256`, `template_id`, `source_group_id` em cada split para rastreabilidade e auditoria de vazamento
- Registrar quantidade real de provas independentes por classe em cada split
- **Entregável**: N final da janela + dataset pronto para Fase 2

### 1.4 Avaliação Separada por Grupo

Não misturar provas sintéticas com reais na métrica principal. Separar resultados em três grupos:

| Grupo | Uso | Métrica principal |
|-------|-----|-------------------|
| **Real** | Avaliação de generalização | Gates de qualidade (cobertura, precisão aceita, etc.) |
| **Sintético** | Robustez e cobertura de cenários | Complementar; não afeta gates |
| **OOD** | Detecção de desconhecidos | OOD FPR, abstenção, conflict rate |

O treinamento pode usar reais + sintéticos. Os gates P0 são calculados **apenas sobre provas reais não utilizadas no treino**.

### 1.5 Componente `BancaInputWindowBuilder` (Contrato)

```python
# Python (treino) e Dart (inferência) — mesma lógica, testes de equivalência
class BancaInputWindowBuilder:
    def __init__(self, max_pages: int = 5, max_chars: int = N_FINAL):
        self.max_pages = max_pages
        self.max_chars = max_chars

    def build(self, pages: List[str]) -> BancaInputWindow:
        """
        pages: lista de strings brutas de cada página do PDF
        Retorna BancaInputWindow com:
        - text: texto normalizado concatenado (prefixo até N chars)
        - pages_used: int (páginas não vazias efetivamente usadas)
        - chars_used: int (code points Unicode úteis após normalização)
        - stop_reason: "pages" | "chars" | "end_of_document"
        """
        # 1. Iterar páginas sequencialmente
        # 2. Para cada página: normalizar (BancaTextNormalizer), pular se vazio
        # 3. Contar páginas não vazias
        # 4. Acumular texto normalizado até max_chars
        # 5. Adicionar separador determinístico entre páginas não vazias (ex: "\n\n") SOMENTE se a próxima página contribuir com conteúdo
        # 6. Se max_chars atingido no meio da página: truncar por code points e stop_reason="chars"
        # 7. Se max_pages atingido: stop_reason="pages"
        # 8. Se documento acabou: stop_reason="end_of_document"
        # 9. Prioridade: chars > pages > end_of_document
        pass

@dataclass
class BancaInputWindow:
    text: str
    pages_used: int
    chars_used: int  # code points Unicode
    stop_reason: Literal["pages", "chars", "end_of_document"]
```

**Semântica dos limites (obrigatória):**

- `chars_used`: quantidade de code points Unicode do texto final, incluindo os separadores efetivamente inseridos
- `max_chars`: limite do texto final, também incluindo separadores
- Uma página só conta em `pages_used` se contribuir com pelo menos um code point para o texto final
- Página vazia após normalização não conta e não recebe separador
- Se uma página for parcialmente utilizada, ela conta como uma página utilizada
- Ao atingir exatamente `max_chars`, encerrar imediatamente com `stop_reason = chars`, sem aguardar a próxima página
- Ao atingir `max_pages` antes de `max_chars`, encerrar imediatamente com `stop_reason = pages`
- Se os dois limites forem atingidos na mesma operação, `chars` tem precedência
- Se o documento terminar antes de qualquer limite, usar `end_of_document`

**Caso-limite do separador:**
- A página anterior ocupa quase todo o limite de caracteres. O separador entre páginas consome os últimos caracteres disponíveis, mas nenhum caractere da página seguinte consegue entrar.
- Nesse caso: não adicionar separador sem conteúdo posterior; não contar a página seguinte em `pages_used`; não deixar separador terminal no texto; encerrar com `stop_reason = chars` quando o limite já tiver sido atingido.
- Implementar a inserção do separador de forma condicional à contribuição efetiva da próxima página.

**Prioridade dos limites (formalizada):**
1. Se `max_chars` for atingido, `stop_reason = chars`
2. Caso contrário, se `max_pages` for atingido, `stop_reason = pages`
3. Caso contrário, se o documento terminar, `stop_reason = end_of_document`
- Se o documento terminar exatamente no limite de caracteres, prevalece `chars`.
- Se o documento terminar exatamente no limite de páginas, prevalece `pages`, exceto quando `max_chars` também tiver sido atingido.

**Testes obrigatórios para limites:**
1. Limite atingido exatamente no fim de uma página
2. Limite atingido no meio de uma página
3. Limite atingido simultaneamente com `max_pages`
4. Página vazia entre duas páginas válidas
5. Separador consumindo os últimos caracteres disponíveis
6. Documento terminando exatamente no limite

A implementação Python e Dart deve produzir resultados idênticos para todos esses casos.

**Contagem Unicode (code points):**
- Python: comprimento da string normalizada
- Dart: `runes.length`
- Truncamento Dart por code points, nunca por offsets UTF-16
- Não permitir que truncamentos separem caracteres Unicode ou sequências de surrogate

**Separador entre páginas:**
- Adicionar separador determinístico entre páginas não vazias (ex: "\n\n") SOMENTE se a próxima página contribuir com conteúdo
- `chars_used` deve incluir exatamente os caracteres que integram o texto final, inclusive separadores
- O separador deve ser contado em `chars_used` e considerado para o limite `max_chars`

**Testes de equivalência obrigatórios (Golden Cases):**
Criar arquivo de casos de teste compartilhado (consumido por Python e Dart) contendo:
- Texto bruto das páginas
- Texto final esperado
- `pages_used`, `chars_used` (code points), `stop_reason`

Incluir casos com:
- Caracteres acentuados (`ç`, `ã`, `é`, `ü`)
- Símbolos matemáticos (`∑`, `∫`, `≠`, `≤`, `≥`, `±`)
- Múltiplos espaços e tabs
- Quebras de linha (`\n`, `\r\n`, `\r`)
- Cabeçalhos repetidos
- Texto OCR corrompido (`l` vs `1`, `O` vs `0`)
- Páginas vazias ou só whitespace
- Unicode NFC vs NFD
- Emojis, caracteres suplementares, acentos compostos, símbolos matemáticos
- Limite exato de caracteres, truncamento no meio da página, página vazia, limite de páginas, limite simultâneo

A equivalência precisa ser verificada tanto no texto final quanto nos metadados (`pages_used`, `chars_used` em code points, `stop_reason`).

**Não compartilhar implementação literal entre Python e Dart.** Compartilhar contrato e golden cases.

### 1.6 Cálculo de N (Percentil 95) — Sem Vazamento de Dados

**Procedimento formal (sem vazamento):**
1. Extrair texto útil completo das provas reais do corpus, sem aplicar limite de N
2. Agrupar documentos por `source_group_id`
3. Realizar o split por grupos independentes (treino / val / teste / OOD)
4. Calcular N exclusivamente com provas reais do **conjunto de treino**
5. Aplicar normalização oficial (`BancaTextNormalizer`)
6. Aplicar política de remoção de cabeçalhos repetidos
7. Considerar no cálculo somente o prefixo permitido pelas cinco primeiras páginas não vazias
8. Calcular comprimento útil por prova (em code points Unicode)
9. Definir N = P95 desses comprimentos, limitado a 5000 code points
10. Aplicar o N congelado aos conjuntos de validação, teste e OOD
11. Registrar o valor, a distribuição, o conjunto utilizado e a versão do cálculo

Não utilizar textos do conjunto de teste para escolher N, normalização, vocabulário, features, thresholds ou parâmetros do modelo.

**Cálculo de N sem viés por duplicatas:**
- Calcular N sobre uma única representação canônica por `source_group_id` (não sobre todas as cópias)

### 1.7 Política de Cabeçalhos Antes de Calcular N

O contrato de normalização afirma que cabeçalhos repetidos devem ser marcados, não removidos cegamente. Definir uma política independente e determinística:

- O normalizador preserva o texto original normalizado
- Um detector separado identifica candidatos a cabeçalho repetido
- A identificação registra página, texto, posição e motivo
- A remoção para cálculo de comprimento útil ocorre somente quando a regra de repetição foi validada
- O texto usado na inferência segue exatamente o contrato congelado

Não permitir que a preparação do corpus utilize uma regra de remoção diferente daquela aplicada em Dart.

Registrar a versão do detector e da política no relatório de cálculo de N.

**O texto usado para calcular N deve ser exatamente a representação final produzida pelo `BancaInputWindowBuilder`, incluindo os separadores entre páginas.** Isso evita calcular N sobre uma representação e executar a inferência sobre outra.

### 1.8 Catálogo Canônico de Bancas

Antes do treinamento, criar um catálogo canônico de classes.

Cada banca deve possuir:
- `banca_id` imutável
- Nome canônico
- Aliases conhecidos
- Siglas
- Nomes históricos, quando aplicável
- Vigência dos nomes, quando conhecida
- Fonte documental que justifica cada alias
- Detecção de aliases duplicados ou ambíguos
- Política explícita para aliases compartilhados entre bancas

Não associar automaticamente uma instituição organizadora a uma banca apenas por semelhança textual.

Criar testes para aliases ambíguos, mudanças de nome e provas com mais de uma instituição mencionada.

Rótulos incertos devem passar por adjudicação documental ou permanecer sem rótulo.

Não transformar automaticamente qualquer menção institucional em rótulo de treinamento.

O script de preparação deve receber um manifesto explícito das fontes reais permitidas, com proveniência, licença/permissão, hash e `source_group_id`. Não depender exclusivamente de `test/fixtures/exams/` se o corpus real estiver em outra localização.

### 1.9 Formato JSONL do Dataset — Labels

O JSONL deve usar `label_status` normativo (obrigatório, não nulo):

- `confirmed`: banca documentalmente confirmada
- `uncertain`: identificação ambígua
- `unlabeled`: sem rótulo confiável
- `excluded`: documento inadequado para treinamento ou avaliação

Regras:
- Apenas `confirmed` participa do treinamento supervisionado e das métricas principais.
- `uncertain` e `unlabeled` permanecem rastreáveis, mas não entram como classes.
- `excluded` precisa registrar motivo de exclusão (`exclusion_reason`).
- `label_source` deve indicar a origem da confirmação.
- `banca_id` deve ser nulo quando não houver rótulo confirmado (`label_status != confirmed`).

Não converter automaticamente documentos sem rótulo em uma classe desconhecida. Documentos incertos não podem ser convertidos automaticamente em exemplos negativos. Documentos excluídos permanecem rastreáveis, mas fora das métricas principais. O split deve registrar a justificativa de inclusão ou exclusão. `year` deve ser nullable quando o ano não puder ser confirmado documentalmente.

O schema JSONL: `{banca_id: str?, label_status: str, label_source: str, year: int?, source: str, proof_id: str, pages_used: int, chars_used: int, stop_reason: "pages"|"chars"|"end_of_document", sha256: str, is_synthetic: bool, template_id: str?, source_group_id: str, exclusion_reason: str?}`

---

## Fase 2: Benchmark de Modelos Leves + Eficiência

**Objetivo:** Escolher a arquitetura mais simples que atinge qualidade alvo **e** cabe no orçamento de recursos.

### Candidatos (ordem de preferência)

| Modelo | Implementação | Tamanho estimado (artifact completo) | RAM inferência | Notas |
|--------|---------------|--------------------------------------|----------------|-------|
| TF-IDF (word 1-2gram + char 3-5gram) + Logistic Regression | scikit-learn → ONNX / Dart puro | < 500 KB (modelo + vocab) | < 5 MB | Baseline forte para texto curto |
| TF-IDF + Linear SVM (calibrado) | scikit-learn → ONNX / Dart puro | < 500 KB | < 5 MB | Margem maior que LR |
| HashingVectorizer + Logistic Regression | scikit-learn → ONNX / Dart puro | < 200 KB | < 3 MB | Sem vocab fixo, transformação sem vocabulário aprendido |
| **DistilBERT quantizado INT8** | PyTorch → ONNX | **Medir completo** (tokenizer + config + weights) | ~30 MB | **Exceção arquitetural** — só se linear falhar **E** houver aprovação explícita de custo/tamanho/memória |

**Nota sobre HashingVectorizer:** Permite transformação sem vocabulário aprendido, mas isso não torna automaticamente o classificador incremental. Se a intenção for treinamento incremental, selecionar explicitamente um estimador compatível (ex: SGDClassifier) e incluí-lo como candidato separado no benchmark.

### Protocolo de Benchmark

Para cada candidato:
1. Treino no split de treino
2. Calibração de threshold em val:
   - **Validação agrupada por `source_group_id` dividida em duas funções:**
     - `calibration_set`: ajuste do calibrador
     - `policy_validation_set`: escolha dos thresholds de classe, margem e política de rejeição
   - A divisão deve preservar a representação das classes e impedir que documentos derivados da mesma prova apareçam nos dois conjuntos.
   - Quando o volume não permitir essa divisão, utilizar validação cruzada agrupada (*grouped cross-fitting*), gerando previsões out-of-fold para calibrar e selecionar a política sem avaliar os mesmos exemplos sobre os quais o calibrador foi ajustado.
   - Registrar: grupos utilizados em cada etapa; quantidade de positivos e negativos por classe; método de calibração; threshold escolhido; critério de seleção; desempenho em dados não utilizados no ajuste correspondente.
   - **Platt scaling** (prioridade) — estável com poucas amostras
   - **Isotonic regression** — apenas se amostras ≥ 30 por classe
   - **Fallback**: **não usar 0.7 como default**; classes sem calibração confiável → abstenção obrigatória (revisão/abstenção)
   - **Platt não é garantia de confiabilidade**: não assumir que Platt é confiável apenas por ser a opção prioritária. Registrar quantidade de positivos e negativos por classe. Avaliar calibração no conjunto de validação. Se não houver evidência suficiente, marcar a classe como `uncalibrated`. Nunca aceitar automaticamente uma classe sem calibração válida.
3. Avaliação no teste: **Precision, Recall, F1 por classe + macro/micro avg**
4. Matriz de confusão
5. **Teste OOD expandido**: bancas no holdout + instituições ausentes + documentos não-provas + PDFs com texto insuficiente + provas com identificação removida + assinaturas múltiplas em referências → deve predizer "unknown" ou baixa confiança
6. Latência em device (versões suportadas pelo `minSdk` real) — **isolado e no pipeline completo** (janela N chars via `BancaInputWindowBuilder`)
7. **RAM peak** durante inferência (via instrumentação nativa validada na Fase 0)
8. Tamanho do **artifact completo exportado** (modelo + vocab + tokenizer + metadata)
9. **Tempo de carregamento** (cold start + warm)
10. **Impacto no tempo total de importação** (diff com/sem ML) — medir warm e cold

### OOD Validation vs OOD Test (Separados)

Criar dois conjuntos OOD independentes:
- `ood_validation`: usado exclusivamente para avaliar e selecionar a política de rejeição
- `ood_test`: usado somente na avaliação final

Nenhum exemplo de `ood_test` pode influenciar thresholds, calibração, hiperparâmetros ou decisões arquiteturais.

Definir formalmente:
`ood_fpr = documentos OOD aceitos como alguma banca conhecida / total de documentos OOD avaliados`

Registrar numerador, denominador e intervalo de confiança.

O relatório deve distinguir:
- Bancas desconhecidas
- Instituições ausentes do catálogo
- Documentos que não são provas
- PDFs sem texto suficiente
- Provas com identificação removida
- Documentos com assinaturas institucionais ambíguas

Se não houver amostra independente suficiente para OOD validation e OOD test, declarar a avaliação inconclusiva. Não reutilizar os mesmos documentos nos dois conjuntos.

### Critério de Seleção (hard gates)

#### Qualidade do Classificador (separado da qualidade do importador)

| Métrica | Definição | Alvo |
|---------|-----------|------|
| Macro F1 | média não ponderada por classe | ≥ 0.90 |
| F1 mínimo por classe | pior classe | ≥ 0.70 |
| ODD FPR | provas ODD aceitas como conhecidas / total provas ODD | ≤ 10% |
| ECE | Expected Calibration Error no val set | < 0.05 |
| **Cobertura** | decisões **aceitas sem revisão** / total provas teste (reais) | ≥ 90% |
| **Taxa revisão** | decisões **com revisão** / total provas teste (reais) | ≤ 15% |
| **Precisão aceita** | decisões aceitas corretas / total decisões aceitas (`source ≠ conflict ∧ banca ≠ null ∧ needsReview = false`) | ≥ 95% |
| **Abstenção** | decisões **sem banca identificada** / total provas teste (reais) | ≤ 10% |
| **Conflict rate** | decisões `source == conflict` / total provas teste (reais) | ≤ 15% (métrica independente) |

**Categorias mutuamente exclusivas (obrigatório para gates):**
- **Aceita**: `DecisionState == accepted`
- **Revisão**: `DecisionState == needsReview`
- **Abstenção**: `DecisionState == abstained`

**Cobertura + Revisão + Abstenção = 100%** (cada prova real em exatamente uma categoria)

**Métrica independente (relatório):** `conflict_rate = decisões source == conflict / total provas reais`

**Ambos os gates (cobertura ≥ 90% E precisão aceita ≥ 95%) devem ser atingidos simultaneamente.**

#### Separar Gates do Classificador e do Sistema de Decisão

**Classificador isolado:**
- Macro F1
- Micro F1
- F1 por classe
- Matriz de confusão
- Calibração: ECE e Brier Score
- ODD FPR
- Latência
- Tamanho
- Memória

**Sistema de decisão:**
- Precisão aceita
- Cobertura aceita
- Taxa de revisão
- Taxa de abstenção
- Conflict rate
- Precisão por origem
- Taxas de erro em discordâncias

Cobertura, revisão, abstenção e conflito não devem ser apresentados como métricas puras do classificador: dependem da política de fusão.

Manter:
```
coverage = accepted / total
review_rate = needsReview / total
abstention_rate = abstained / total
accepted_precision = accepted_correct / accepted_total
conflict_rate = conflict_total / total
```

Cobertura + revisão + abstenção deve somar 100%. O conflict rate é uma dimensão independente.

**OOD FPR por estrato:** apresentar resultado agregado e resultados separados para:
- Bancas desconhecidas
- Instituições ausentes
- Documentos que não são provas
- PDFs sem texto suficiente
- Provas sem identificação
- Assinaturas ambíguas

Não permitir que um resultado agregado esconda uma categoria com alta taxa de falsa aceitação.

#### Requisitos de Suficiência Estatística (Obrigatórios)

Os gates não são "aprovado/reprovado" se a amostra for insuficiente. Resultado será **`inconclusive`** se:
- Quantidade de provas independentes por classe no teste < 30
- Quantidade de casos ODD < 20
- Intervalos de confiança 95% das métricas principais forem maiores que ±5%

**Separação de níveis de validação:**
- **Viabilidade técnica:** o pipeline treina, exporta e executa corretamente.
- **Validação experimental:** métricas observadas em amostra limitada.
- **Validação conclusiva:** atende aos requisitos de suficiência e intervalos de confiança.

Não usar 30 amostras como garantia automática de intervalo de confiança de ±5%. A suficiência deve ser avaliada por métrica, distribuição e quantidade de grupos independentes.

**Relatório estatístico obrigatório:**
- Intervalo de confiança 95% para precisão aceita, cobertura, F1 macro
- Numerador e denominador explícitos de todas as métricas (ex: "95/100" não apenas "95%")
- ECE na validação e no teste real, sem reajustar a calibração com base no teste
- Quantidade de casos junto às taxas de erro em discordâncias
- Reportar quantidade de provas independentes por classe no teste e casos ODD
- Intervalos de confiança por bootstrap agrupado por `source_group_id`, não por página

#### Recursos

- Latência p95 < 50ms em device low-end (versões suportadas pelo `minSdk`) — **warm**
- Cold start (primeira inferência incluindo load) ≤ 200ms
- **RAM incremental < 10 MB** durante inferência (medido via diff PSS)
- **Tamanho artifact completo < 1 MB** (preferencialmente Dart puro)
- **Impacto no tempo total** ≤ 100ms (warm)

#### Orçamento de Tamanho e APK

O orçamento deve considerar o artefato completo, não somente os pesos.

Medir separadamente:
- Pesos do classificador
- Vocabulário
- Parâmetros TF-IDF
- Configuração do pré-processamento
- Calibração e thresholds
- Registry e metadados
- Bibliotecas nativas adicionais
- Aumento efetivo do APK release

Critérios definitivos:
- **Artifact completo do classificador: até 1 MB**
- **Dependências nativas: somente o incremento comprovadamente necessário**
- **APK release: comparar com baseline e registrar o incremento real**

O limite de 3 MB deve ser identificado exclusivamente como limite exploratório da auditoria de overhead nativo.

O limite de APK de 10 MB não autoriza exceder o orçamento de 1 MB do classificador.

Se o runtime ONNX já estiver presente por causa do OCR, medir o incremento real, sem contabilizar bibliotecas já existentes como novas dependências.

#### Validação de Desempenho

Três repetições são insuficientes para caracterizar p95 confiável.

Definir:
- Três repetições: exploração inicial
- Pelo menos 30 execuções por dispositivo e workload: estimativa inicial de p95
- Mais execuções quando a variabilidade ou os intervalos de confiança forem elevados

Separar:
- Cold start
- Warm inference
- Importação com ML
- Importação sem ML

Alternar execuções com e sem ML para reduzir viés de aquecimento e condições ambientais.

Registrar:
- Cold start separado de warm
- Estado térmico do dispositivo
- Disponibilidade de memória
- Versão do aplicativo
- Versão do Android
- Estado da economia de energia
- Configuração de renderização
- Ordem das execuções

Alternar execuções com e sem ML para reduzir viés de aquecimento e condições ambientais.

Não declarar um target de p95 atingido com amostra insuficiente.

#### Definições operacionais de tempo

- CPU time: tempo de CPU efetivamente consumido, user + system
- Wall-clock: tempo transcorrido na operação
- Latência por página: tempo de serviço por página (não tempo total atribuído à página)
- Throughput: páginas concluídas divididas pelo wall-clock end-to-end
- Tempo total: início da importação até a conclusão/publicação

Os indicadores precisam ser medidos no mesmo workload, mas não podem ser tratados como unidades equivalentes. Para uma importação de 80 páginas, throughput de 2 páginas/s implica wall-clock de até 40 segundos. Isso não implica automaticamente CPU time de 40 segundos. Registrar os dois separadamente.

#### Instrumentação de memória

Confirmar os métodos disponíveis em cada API suportada. Não assumir que `Debug.getRuntimeStat` está disponível ou representa a decomposição desejada em todas as versões. Registrar método, versão, limitações e indisponibilidade. Não somar métricas sobrepostas. Não comparar medições coletadas por mecanismos diferentes como se fossem equivalentes. Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.

---

## Fase 3: Classificador — Formalizar Saída e Rejeição

### 3.1 Não criar classe `unknown` artificial

Para P0, utilizar mecanismo de rejeição, não uma classe `unknown` treinada com conjunto heterogêneo de documentos.

O classificador deve produzir:

```dart
class MLEvidence {
  final String? predictedBancaId;          // candidato principal, nullable quando não houver saída válida
  final String? secondBancaId;             // candidato secundário, nullable
  final Map<String, double> rawScores;     // scores originais por classe, com ordenação e escala documentadas
  final double? calibratedProbability;     // probabilidade calibrada da classe candidata, nullable
  final CalibrationStatus calibrationStatus; // calibrated / uncalibrated
  final double? topClassMargin;            // diferença entre as duas primeiras classes na escala declarada
  final MarginBasis marginBasis;           // escala efetivamente usada
  final String modelVersion;
  final String preprocessingVersion;
  final String registryVersion;
}

enum CalibrationStatus { calibrated, uncalibrated }

enum MarginBasis {
  multiclassProbability,
  rawDecisionScore,
  unavailable,
}
```

### 3.2 Restrições de Consistência (MLEvidence)

- `predictedBancaId == null` implica ausência de candidato principal válido.
- `secondBancaId` deve ser diferente do candidato principal.
- `calibratedProbability` deve ser nula quando `calibrationStatus == uncalibrated`.
- `topClassMargin` deve ser nula quando não houver duas classes comparáveis.
- `MarginBasis.unavailable` implica margem nula.
- `rawScores` deve ter ordem de classes determinística e escala documentadas.
- A classe de cada score deve existir no registry utilizado pelo modelo.
- Scores e probabilidades devem ser finitos, sem NaN ou infinito.
- Incompatibilidade entre `modelVersion`, `preprocessingVersion` e `registryVersion` impede aceitação automática.

Não usar `rawScore` como sinônimo de probabilidade. Se `rawScores` já contém o score do primeiro candidato, não duplicar a informação.

### 3.3 Margem de decisão (separada do threshold)

Separar dois parâmetros definidos no conjunto de validação:
- `classThreshold`: mínimo de probabilidade calibrada para a classe candidata
- `topClassMarginThreshold`: diferença mínima entre primeira e segunda candidatas

A aceitação automática pelo ML exige: calibração válida + probabilidade ≥ classThreshold + margem ≥ topClassMarginThreshold.

Os dois parâmetros definidos no val set, sem consultar o teste.

### 3.3 Comparabilidade de margem (correção obrigatória)

A diferença entre probabilidades calibradas individualmente por classe não é necessariamente uma margem multiclasses confiável. Platt e isotonic aplicados separadamente podem produzir probabilidades que não são diretamente comparáveis entre classes.

**Regra obrigatória:** Não calcular margem subtraindo probabilidades independentes por classe como se fossem probabilidades multiclasses comparáveis.

Para resolver:
1. No Logistic Regression multinomial, avaliar a distribuição multiclasses e sua calibração.
2. No Linear SVM ou em modelos one-vs-rest, avaliar separadamente a calibração e a comparabilidade dos scores.
3. Se as probabilidades não forem comparáveis, calcular a margem usando os decision scores originais, com threshold de margem próprio validado no conjunto de validação.
4. Registrar no `registry.json` qual escala originou a margem (`MarginBasis`).
5. Nunca misturar margem de score bruto com threshold calibrado como se fossem a mesma unidade.

A aceitação automática continua exigindo:
- Calibração válida.
- Probabilidade calibrada acima do threshold da classe.
- Margem acima do threshold correspondente à escala utilizada.
- Modelo e configuração compatíveis com o registry.

Se qualquer requisito não puder ser comprovado, a evidência não pode produzir aceitação automática.

### 3.4 Calibração

Para cada classe:
- Registrar positivos e negativos
- Verificar se há dados suficientes
- Comparar métodos quando houver amostragem adequada
- Medir ECE e Brier Score
- Registrar estabilidade por seed e split, quando possível
- Marcar como `uncalibrated` quando a evidência for insuficiente

Uma classe não calibrada pode fornecer informação para auditoria, mas não pode participar de decisões automáticas baseadas em probabilidade.

Não reutilizar automaticamente thresholds de outras classes.

---

## Fase 4: Evidence Fusion — Política de Decisão Corrigida

### 4.1 Funções puras de elegibilidade (obrigatórias)

Criar funções puras e testáveis:
- `isRegexStrong(RegexEvidence)`
- `isMlEligibleForAcceptance(MLEvidence, ClassThresholds)`
- `resolveBancaDecision(RegexEvidence?, MLEvidence?)`

A função `isMlEligibleForAcceptance` deve retornar verdadeiro somente quando todos os requisitos de calibração, threshold e margem forem atendidos.

### 4.2 RegexEvidence — Contrato Completo

O plano utiliza `RegexEvidence`, mas ainda não formaliza integralmente seu schema. Definir um contrato versionado contendo:

- `bancaId` candidata
- Assinatura identificada
- Texto original correspondente
- Página e região de origem
- Posição relativa ao bloco ou à página
- Tipo de contexto identificado
- Qualidade ou força da evidência
- Indicadores de contexto identificador
- Motivo pelo qual a evidência é considerada exclusiva
- Versão do catálogo e das regras regex

Usar enums para tipos de contexto e motivos de classificação.

`isExclusiveContext` e `isStandalone` devem ser derivados de evidências verificáveis, não flags preenchidas arbitrariamente.

Criar testes negativos para ocorrências em questões, alternativas, referências bibliográficas e citações.

Não permitir que a mera presença do nome de uma banca transforme uma ocorrência em regex forte.

### 4.3 ML Evidence

O ML só pode vencer uma discordância quando:
1. A classe candidata está calibrada (`CalibrationStatus.calibrated`)
2. A probabilidade calibrada ≥ `classThreshold`
3. A margem entre primeira e segunda candidatas ≥ `topClassMarginThreshold`
4. A política passou pelos testes de validação

A margem é calculada entre classes (`topClassMargin`), não como diferença em relação ao threshold.

### 4.4 Regras Definitivas de Fusão (Tabela Exaustiva)

**Estados de entrada:**
- Regex: `ausente` | `fraca` | `forte` (`regexStrong = exact + exclusiveContext + standalone`)
- ML: `ausente` | `não calibrado` | `calibrado, abaixo do threshold` | `calibrado, margem insuficiente` | `elegível`

**Tabela de decisão completa:**

| Regex | ML | Relação | DecisionState | EvidenceSource | bancaId |
|-------|-----|----------|---------------|----------------|---------|
| Ausente | Ausente | — | abstained | none | null |
| Ausente | Não elegível | — | abstained | none | null |
| Ausente | Elegível | — | accepted | ml | ML |
| Fraca | Ausente | — | needsReview | regex | Regex |
| Fraca | Não elegível | Concordam | needsReview | regex | Regex |
| Fraca | Não elegível | Discordam | needsReview | conflict | null |
| Fraca | Elegível | Concordam | accepted | fused | ML |
| Fraca | Elegível | Discordam | needsReview | conflict | null |
| Forte | Ausente | — | accepted | regex | Regex |
| Forte | Não elegível | Concordam | accepted | regex | Regex |
| Forte | Não elegível | Discordam | accepted | regex | Regex |
| Forte | Elegível | Concordam | accepted | fused | ML |
| Forte | Elegível | Discordam | needsReview | conflict | null |

**Observações obrigatórias:**

- ML não elegível significa que sua evidência não pode vencer uma decisão automaticamente, mas seu candidato continua relevante para auditoria e detecção de discordância.
- Regex fraca nunca produz aceitação automática isoladamente.
- Regex forte pode vencer ML não elegível, inclusive quando discordam. A discordância deve ser registrada.
- Dois candidatos discordantes, sem evidência elegível para resolver o conflito, exigem revisão quando existe regex fraca.
- Ausência de evidência não é conflito.
- A decisão final não pode depender de `predictedBancaId` isoladamente.

### 4.5 Modelo de Decisão (Estados Independentes)

```dart
class BancaDecision {
  final String? bancaId;
  final DecisionState decisionState;
  final EvidenceSource source;
  final RegexEvidence? regexEvidence;
  final MLEvidence? mlEvidence;
  final String policyVersion;
  final ReviewReason? reviewReason;

  bool get needsReview => decisionState == DecisionState.needsReview;
}

enum DecisionState { accepted, needsReview, abstained }
enum EvidenceSource { ml, regex, fused, conflict, none }
enum ReviewReason { weakRegex, evidenceConflict, insufficientCalibration, ambiguousSignature }
```

**Invariantes:**
- `accepted`: bancaId obrigatoriamente não nulo.
- `needsReview`: bancaId pode ser nulo ou conter o candidato da regex fraca.
- `abstained`: bancaId obrigatoriamente nulo.
- `source == conflict`: obrigatoriamente `needsReview` e motivo `evidenceConflict`.
- `source == none`: `decisionState == abstained`.
- `source == fused`: evidências regex e ML concordantes e elegíveis.
- `source == ml`: decisão baseada em ML elegível e regex ausente.
- `source == regex`: decisão baseada em regex, preservando a distinção entre evidência forte e fraca.

Ajustar a tabela de fusão para garantir que cada linha produza uma combinação válida desse contrato.

Não permitir que `reviewReason` seja inferido posteriormente pela interface.

### 4.6 Métricas de Discordância (Denominadores Explícitos)

| Métrica | Numerador | Denominador |
|---------|-----------|-------------|
| `ml_wins_precision` | Vitórias corretas do ML / total de discordâncias vencidas pelo ML | Total de discordâncias vencidas pelo ML |
| `regex_wins_precision` | Vitórias corretas da regex / total de discordâncias vencidas pela regex | Total de discordâncias vencidas pela regex |
| `ml_error_rate` | Vitórias incorretas do ML | Total de discordâncias |
| `regex_error_rate` | Vitórias incorretas da regex | Total de discordâncias |

Uma discordância só pode ter um vencedor automático. Decisões encaminhadas para revisão não contam como vitória. Registrar também quantidade de discordâncias sem vencedor automático.

---

## Fase 5: Quality Gates — Separar Classificação, Decisão e Reconstrução

Separar três relatórios independentes:

### A. Classificador Isolado
Medir: Macro F1, Micro F1, F1 por classe, Matriz de confusão, OOD FPR, ECE, Brier Score, Latência, Tamanho do modelo, Memória.
Avaliar previsões do modelo independentemente da decisão final da regex.

### B. Sistema de Decisão
Medir: Precisão das decisões aceitas, Cobertura aceita sem revisão, Taxa de revisão, Taxa de abstenção, Conflict rate, Precisão por origem (ML, regex, fused), Taxas de erro em discordâncias.
Categorias mutuamente exclusivas: Aceita / Revisão / Abstenção = 100%.
`DecisionState` é a única fonte de verdade para categorias. `source = conflict` é dimensão independente.

Manter:
```
coverage = accepted / total
review_rate = needsReview / total
abstention_rate = abstained / total
accepted_precision = accepted_correct / accepted_total
conflict_rate = conflict_total / total
```

### C. Reconstrução do Documento (Fidelity Regression Gate)

Executar independentemente do classificador. Comparar a mesma versão do importador, com o mesmo PDF, corpus e configuração, alterando somente a infraestrutura avaliada.

Separar dois relatórios:

**A. Qualidade absoluta do importador**
- Questões detectadas ≥ 95%
- Alternativas ≥ 98%
- Continuidade ≥ 95%
- Ordem correta: 100%
- Instruções classificadas incorretamente como questões: 0%

**B. Regressão de infraestrutura**
Comparar a mesma versão do importador, com o mesmo PDF, corpus e configuração, alterando somente a infraestrutura avaliada.

Exigir:
- Nenhuma perda de questão já corretamente reconstruída
- Nenhuma alternativa removida ou alterada
- Nenhuma alteração indevida na ordem
- Nenhum vínculo de asset perdido
- Nenhuma associação de material compartilhado perdida
- Nenhuma quebra de continuidade entre páginas
- Nenhuma alteração semântica de texto

Para texto, usar comparação canônica com normalização exclusivamente destinada à comparação, preservando o texto original armazenado.

Para blocos visuais, comparar tipo, conteúdo, coordenadas canônicas, ordem e referências aos assets.

Não exigir igualdade binária de imagens renderizadas quando a alteração de resolução ou codificação for parte da otimização. Exigir equivalência de conteúdo visual e integridade dos recortes.

Qualquer perda semântica deve bloquear a otimização. Diferenças exclusivamente de representação devem ser registradas e justificadas.

### Suficiência Estatística
- Intervalos de confiança por bootstrap agrupado por `source_group_id`
- Para classes/métricas sem amostra suficiente: apresentar `inconclusive`
- Teste não pode ser usado para ajustar thresholds, calibração, margem ou hiperparâmetros

### Métricas — Definições Canônicas

Manter as categorias mutuamente exclusivas baseadas em `DecisionState`:
- Aceita
- Revisão
- Abstenção

Definir explicitamente:
- `coverage = accepted / total`
- `review_rate = needsReview / total`
- `abstention_rate = abstained / total`
- `accepted_precision = accepted_correct / accepted_total`
- `conflict_rate = conflict_total / total`

Assim, `coverage + review_rate + abstention_rate = 100%`.

Não confundir cobertura com quantidade de previsões que possuem algum candidato.

Para cada métrica, registrar numerador, denominador, valor, intervalo de confiança e quantidade de grupos independentes.

Os gates de suficiência estatística devem ser aplicados por métrica e classe relevante. Se uma métrica não tiver amostra suficiente, marcar como `inconclusive`, sem transformar ausência de evidência em aprovação.

---

## Fase 0 (Revisada): Auditoria de Viabilidade + Baseline de Recursos

### 0.1 Viabilidade ONNX

| Item | Como verificar | Critério |
|------|----------------|----------|
| Canal expõe `runInference(modelPath, inputs)` | `PaddleOCR.kt`, `ORTSessionManager.kt`, MethodChannel | Aceita modelo arbitrário + tensores nomeados |
| Sessões ONNX reutilizáveis/poolable | `ORTSessionManager.kt` | Thread-safe, múltiplas sessões simultâneas |
| Carregamento de assets Flutter no nativo | `assetManager` + `flutter_assets` | Bytes acessíveis sem cópia para armazenamento interno |
| ONNX Runtime version lock | `build.gradle.kts` | `1.31.1` declarada, consistente com `THIRD_PARTY_NOTICES.md` |
| Overhead por modelo extra | `analyze_apk_size.py` | < 3 MB (pesos INT8 apenas, sem `.so` duplicadas) — **limite exploratório da auditoria** |
| **Ciclo de vida Paddle vs ML Kit** | `PaddleOCR.kt`, `OcrServiceNative.kt` | **Não presumir pooling**: identificar modelo real de lifecycle (sessão compartilhada? singleton? thread-safe? dispose real? múltiplas sessões?) |

### 0.2 Baseline de Recursos — Matriz por Tipo de Documento

**Execução:** Testes de integração em dispositivos reais (versões suportadas pelo `minSdk` real) via `flutter drive` / `integration_test` + instrumentação nativa Android.

**Tipos de documento a testar (mínimo 3 repetições exploratórias, ≥ 30 execuções para benchmark conclusivo):**

| Tipo | Exemplos | Por que medir separado |
|------|----------|------------------------|
| PDF nativo (texto) | ENEM, FUVEST recentes | Baseline mínimo; sem OCR |
| PDF digitalizado (imagem) | Provas antigas, scan | OCR full; maior CPU/RAM |
| PDF misto | CEBRASPE, FGV | Texto nativo + regiões imagem |
| Muitas imagens/diagramas | ITA, IME, militares | Renderização + extração assets |
| Grande (>50 MB, 100+ pág) | Concursos extensos | Streaming, temp storage, GC |

**Métricas por tipo (coletadas via instrumentação nativa validada):**

| Métrica | Como medir (nativo Android) | Classificação |
|---------|----------------------------|---------------|
| **APK size** (arm64) | `flutter build apk --analyze-size` | Orçamento funcional obrigatório |
| **RAM peak (PSS)** | `Debug.MemoryInfo.totalPss` / `dumpsys meminfo <pid>` / `cat /proc/<pid>/status` (VmRSS) / Perfetto | Hipótese de desempenho a validar |
| **RAM incremental (PSS)** | Diff PSS antes/depois da importação | Hipótese de desempenho a validar |
| **CPU time (user+sys)** | `adb shell dumpsys cpuinfo` / Perfetto trace | Hipótese de desempenho a validar |
| **Temp storage peak** | Monitorar dir cache via `FileStat` polling | Hipótese de desempenho a validar |
| **Latência/página p95** | Timestamp nativo por etapa (OCR/layout/assemble) | Hipótese de desempenho a validar |
| **Throughput** | Páginas processadas / segundo total | Hipótese de desempenho a validar |
| **Tempo ML banca** | Isolado do pipeline | Hipótese de desempenho a validar |
| **Cold start ML** | Primeira inferência (load + warm) | Hipótese de desempenho a validar |
| **Vazamento memória** | Diff PSS após 3 imports sequenciais | Hipótese de desempenho a validar |
| **Impacto ML no tempo total** | Diff tempo total com/sem ML | Hipótese de desempenho a validar |

**Contexto adicional obrigatório por run:**
- RAM disponível antes da importação
- Versão do Android e modelo do dispositivo
- Resolução e DPI utilizados na renderização
- Estado de aquecimento do OCR (cold/warm)
- Modo de economia de energia ativo?
- Tempo separado: extração nativa | OCR | renderização | montagem
- Temperatura/estado térmico quando disponível

**Regra de validação simultânea:** Todas as métricas de tempo (CPU time, latência/página p95, throughput) **devem ser medidas no mesmo run**, mesmo dispositivo, mesmo workload — não isoladamente.

**Hierarquia de medição de memória (obrigatória):**
- Métrica principal: `Debug.MemoryInfo.totalPss` (PSS total do processo)
- Complementar: `/proc/self/status` (VmRSS) quando acessível
- Perfetto: análise detalhada em versões compatíveis (API 28+)
- `dumpsys meminfo`: validação externa e diagnóstico
- Perfetto não é obrigatório para API 21; validar disponibilidade por versão
- Registrar separadamente: Heap Dart, Heap Java, Heap nativo, PSS total, RSS (quando disponível), memória disponível do dispositivo
- Target de pressão de memória não deve depender exclusivamente de RSS absoluto

**Instrumentação de memória (documentar método efetivo):**
- PSS total: `Debug.MemoryInfo.totalPss`
- Heap Java: `Debug.getRuntimeStat("art.java.heap")` ou equivalente
- Heap nativo: `Debug.getRuntimeStat("art.native.heap")` ou equivalente
- Heap Dart: medir por mecanismo compatível com configuração de build (não assumir Dart VM Service em release)
- RSS: `/proc/self/status` (VmRSS) quando acessível
- Memória disponível: `ActivityManager.MemoryInfo`
- Não somar métricas sobrepostas; registrar indisponibilidade em vez de estimar

**Validação de instrumentação (obrigatória antes de definir targets):**
- Confirmar disponibilidade de `dumpsys meminfo`, `/proc/<pid>/status`, Perfetto nas versões suportadas
- Estabelecer método único de medição de PSS para consistência (PSS + nativo se possível)
- **Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.**

**Definições operacionais:**
- CPU time: tempo de CPU efetivamente consumido, user + system
- Wall-clock: tempo transcorrido na operação
- Latência por página: tempo de serviço por página (não tempo total atribuído à página)
- Throughput: páginas concluídas divididas pelo wall-clock end-to-end
- Tempo total: início da importação até a conclusão/publicação

Os indicadores precisam ser medidos no mesmo workload, mas não podem ser tratados como unidades equivalentes. Para uma importação de 80 páginas, throughput de 2 páginas/s implica wall-clock de até 40 segundos. Isso não implica automaticamente CPU time de 40 segundos. Registrar os dois separadamente.

**Validação de instrumentação (obrigatória antes de definir targets):**
- Confirmar disponibilidade de `dumpsys meminfo`, `/proc/<pid>/status`, Perfetto nas versões suportadas
- Estabelecer método único de medição de PSS para consistência (PSS + nativo se possível)
- **Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.**

**Classificação dos limites de recursos:**

| Limite | Classificação |
|--------|---------------|
| Artifact completo ≤ 1 MB | Orçamento funcional obrigatório |
| APK delta ≤ 5 MB (Dart) / ≤ 10 MB (ONNX) | Orçamento funcional obrigatório |
| Overhead nativo < 3 MB | Limite exploratório da auditoria |
| RAM peak ≤ 180 MB | Hipótese de desempenho a validar |
| RAM incremental ≤ 100 MB | Hipótese de desempenho a validar |
| CPU time ≤ 40s | Hipótese de desempenho a validar |
| Latência/página p95 ≤ 3s | Hipótese de desempenho a validar |
| Throughput ≥ 2 pág/s | Hipótese de desempenho a validar |
| Cold start ML ≤ 200ms | Hipótese de desempenho a validar |
| Vazamento memória ≤ 5 MB | Hipótese de desempenho a validar |
| Impacto ML ≤ 100ms | Hipótese de desempenho a validar |

Os targets de PSS, CPU, latência, throughput, cold start e armazenamento devem ser tratados inicialmente como hipóteses. Após o baseline, congelar os orçamentos viáveis antes da implementação da otimização. Não flexibilizar os requisitos de fidelidade para atingir um target de desempenho.

**Instrumentação de memória:**
- Confirmar os métodos disponíveis em cada API suportada. Não assumir que `Debug.getRuntimeStat` está disponível ou representa a decomposição desejada em todas as versões.
- Registrar método, versão, limitações e indisponibilidade.
- Não inferir heap Dart a partir de PSS ou RSS.
- Não somar métricas sobrepostas.
- Não comparar medições coletadas por mecanismos diferentes como se fossem equivalentes.
- Confirmar o `minSdk` real antes de definir a matriz de dispositivos. Não exigir API 21 se o aplicativo não oferecer suporte a ela.

**Entregável:** Relatório `knowledge-base/05 - Qualidade/Benchmark de Recursos do Pipeline de Importação.md` com números por device/API/tipo + contexto adicional.

**Se auditoria ONNX falhar:** Implementar classificador em Dart puro — sem dependência nativa extra.

---

## Fase 1: Preparação e Análise do Dataset (paralela à Fase 0)

[Incluir todo o conteúdo da Fase 1 já descrito acima (seções 1.1 a 1.9), com todas as correções aplicadas: fonte canônica via manifesto, label_status obrigatório com enum obrigatório, identidade dos grupos, cálculo de N sem vazamento, política de cabeçalhos, catálogo canônico, labels no JSONL, source_group_id com múltiplas origens, cálculo de N por grupo canônico, separador condicional, normalização Unicode NFC]

### 1.10 Normalização Unicode Determinística

O contrato exige equivalência Python/Dart e inclui casos NFC/NFD, mas ainda não determina o comportamento esperado.

Definir explicitamente:
- Forma de normalização Unicode utilizada, preferencialmente NFC.
- Tratamento de caracteres de compatibilidade, sem remover distinções semânticas indevidamente.
- Política para espaços, tabs, quebras de linha e caracteres invisíveis.
- Política para acentos e caracteres suplementares.
- Ordem das operações de normalização.

Python e Dart devem produzir exatamente o mesmo texto final e os mesmos metadados nos golden cases.

Não permitir que uma diferença de biblioteca ou versão produza janelas diferentes entre treinamento e inferência.

---

## Fase 2: Benchmark de Modelos Leves + Eficiência

[Incluir todo o conteúdo da Fase 2 já descrito acima, com validação cruzada agrupada, OOD validation/test separados, calibração em dois estágios, orçamento de artifact/APK, benchmark validity 30+ runs, contrato de pré-processamento congelado, separação de gates classificador vs decisão]

### 2.1 Contrato de Paridade do Classificador Python/Dart

O plano especifica equivalência do `BancaInputWindowBuilder`, mas não especifica equivalência da transformação TF-IDF. Isso é uma lacuna arquitetural importante caso a implementação final seja Dart puro.

Antes de exportar ou implementar o classificador, congelar:

- Tokenização de palavras
- Regras de fronteira de tokens
- Normalização de caracteres
- Word n-grams e char n-grams
- Intervalos de n-grams
- Vocabulário e ordenação das features
- Cálculo de TF
- Cálculo de IDF
- Normalização vetorial
- Tratamento de termos desconhecidos
- Tratamento de colisões, no caso de hashing
- Ordem das classes
- Coeficientes e interceptos
- Regra de desempate entre classes
- Escala e interpretação dos scores

Criar um contrato versionado de pré-processamento e inferência.

**Golden tests adicionais:** Um conjunto compartilhado deve conter:
- Texto de entrada
- Tokens esperados
- Features produzidas
- Vetor TF-IDF esperado
- Scores por classe esperados
- Classe candidata esperada
- Margem esperada
- Resultado de calibração

Python e Dart devem ser comparados numericamente, com tolerância explícita para operações de ponto flutuante.

Se ONNX for escolhido, comparar também:
- Saída Python original
- Saída ONNX
- Saída consumida pelo aplicativo

Não considerar a equivalência do texto de entrada suficiente para comprovar equivalência do classificador.

### 2.2 Congelar o Protocolo de Comparação dos Candidatos

Definir previamente:
- Seeds utilizadas
- Versões das bibliotecas
- Hiperparâmetros pesquisados
- Vocabulário máximo
- Política de seleção de features
- Estratégia de balanceamento, se houver
- Critério de desempate entre candidatos
- Métrica principal de seleção

Qualquer escolha baseada em validação deve ser registrada antes da avaliação final no teste.

Não escolher o melhor candidato observando resultados do teste e depois apresentar esse mesmo teste como avaliação independente.

Para cada candidato, guardar configuração, artefatos, versão do dataset, splits e relatório de avaliação.

---

## Fase 3: Classificador — Formalizar Saída e Rejeição

[Incluir todo o conteúdo da Fase 3 já descrito acima: MLEvidence com predictedBancaId nullable, rawScores, MarginBasis, invariantes, comparabilidade de margem, calibração com validação em dois estágios]

---

## Fase 4: Evidence Fusion — Política de Decisão Corrigida

[Incluir todo o conteúdo da Fase 4 já descrito acima: funções puras de elegibilidade, contrato completo de RegexEvidence, tabela exaustiva, modelo de decisão com DecisionState/EvidenceSource/ReviewReason, métricas de discordância com denominadores explícitos, regras invariáveis]

### 4.8 Resiliência e Carregamento Sob Demanda

O plano diz que o ML não é crítico, mas ainda precisa formalizar o comportamento da integração quando o modelo falha ou demora.

Definir:
- Inicialização lazy e única por serviço.
- Uma única operação de carregamento em andamento, compartilhada entre chamadas concorrentes.
- Resultado de carregamento bem-sucedido reutilizado.
- Falha de carregamento não repetida a cada página ou inferência.
- Política explícita de retry, com limite ou condição de recuperação.
- Timeout de carregamento e inferência.
- Fallback imediato para regex em falhas recuperáveis.
- Cancelamento do usuário não pode ser convertido silenciosamente em fallback como se fosse falha do modelo.

A importação não deve aguardar indefinidamente o carregamento do modelo.

Se a inferência exceder o limite de tempo, preservar a importação via regex e registrar a causa.

Não manter uma inicialização concorrente por documento ou por página.

---

## Fase 5: Validação e Critérios de Aceite

### 5.1 Testes Automatizados (Condicionais à Arquitetura)

| Teste | Cobertura |
|-------|-----------|
| `test/core/ml/linear_classifier_test.dart` | Predict, serialization, thresholds, dispose, memory pattern, CalibrationStatus, MarginBasis, comparabilidade de margem |
| `test/core/import/banca_evidence_fusion_test.dart` | Tabela completa exaustiva, DecisionState mutuamente exclusivo, métricas discordância denominadores explícitos, `calibratedProbability` nullable, funções puras elegibilidade, MarginBasis |
| `test/core/import/exam_metadata_suggester_test.dart` | Integração ML+regex → suggestion; DecisionState; needsReview derivado de DecisionState |
| `test/core/import/pdf_text_extractor_test.dart` | Streaming page-by-page, referências liberadas, truncamento por code points |
| `test/core/import/ocr_service_test.dart` | **Condicionais à arquitetura:**<br/>- Se pool: capacidade, FIFO, leases, waiters, timeout, cancelAll, double-release, shutdown, pressão, concorrência<br/>- Se coordenador exclusivo: exclusão mútua, ordem de espera, cancelamento seletivo, liberação após exceção, shutdown seguro, ausência de concorrência<br/>- Se lifecycle nativo: testar comportamento real da dependência |
| `test/features/publish/pdf_import_page_test.dart` | End-to-end + resource assertions (PSS diff, temp cleanup, cancelamento, _safeDispose, temp files por sessão) |
| `test/core/import/banca_evidence_provider_test.dart` | Desacoplamento: provider troca ML sem tocar `ExamMetadataSuggester` |
| `test/core/ml/banca_input_window_test.dart` | **Único teste canônico** para `BancaInputWindowBuilder`: code points, separador condicional, truncamento, stop_reason, prioridade de limites, caso-limite separador, golden cases compartilhados |
| `test/core/import/banca_input_window_test.dart` | **Removido** — consolidado no teste acima |

### 5.2 Benchmark em Device (Pipeline Completo)

| Métrica | Classificação | Target P0 |
|---------|---------------|-----------|
| **APK size** (arm64, release) | Orçamento funcional obrigatório | Atual + Δ ≤ 5 MB (Dart) / ≤ 10 MB (ONNX) |
| **RAM peak (PSS)** | Hipótese de desempenho a validar | ≤ 180 MB |
| **RAM incremental (PSS)** | Hipótese de desempenho a validar | ≤ 100 MB |
| **CPU time** | Hipótese de desempenho a validar | ≤ 40s |
| **Temp storage** peak | Hipótese de desempenho a validar | ≤ 80 MB |
| **Latência/página p95** | Hipótese de desempenho a validar | ≤ 3s |
| **Throughput** | Hipótese de desempenho a validar | ≥ 2 pág/s |
| **Tempo ML banca** | Hipótese de desempenho a validar | ≤ 50ms p95 |
| **Cold start ML** | Hipótese de desempenho a validar | ≤ 200ms |
| **Vazamento memória** | Hipótese de desempenho a validar | ≤ 5 MB crescimento PSS |
| **Impacto ML no tempo total** | Hipótese de desempenho a validar | ≤ 100ms |
| **Zero crashes** Android (versões suportadas) | Orçamento funcional obrigatório | Obrigatório |

**Validação simultânea obrigatória:** CPU time, latência p95, throughput no mesmo run.
**Contexto por run:** RAM disponível, device/modelo, resolução/DPI, estado OCR (cold/warm), economia de energia, temperatura/estado térmico, tempos separados (extração|OCR|render|montagem|classificação|publicação).

**Benchmark validity:** Mínimo 30 execuções por dispositivo/workload para p95. Separar cold/warm/import com ML/sem ML. Alternar ordem para reduzir viés.

### 5.3 Quality Gates — Três Relatórios Separados

#### A. Classificador Isolado
- Macro F1 ≥ 0.90, F1 min ≥ 0.70, ODD FPR ≤ 10%, ECE < 0.05
- Brier Score, latência, tamanho modelo, memória

#### B. Sistema de Decisão
- Precisão aceita ≥ 95%, Cobertura ≥ 90%, Taxa revisão ≤ 15%, Abstenção ≤ 10%, Conflict rate ≤ 15%
- Categorias mutuamente exclusivas: Aceita + Revisão + Abstenção = 100% (por `DecisionState`)
- Precisão por origem (ML, regex, fused), taxas de erro em discordâncias
- **Suficiência estatística:** `inconclusive` se provas/classe < 30, casos OOD < 20, IC 95% > ±5%
- Intervalos de confiança 95% (bootstrap por `source_group_id`)

#### C. Reconstrução (Fidelity Regression Gate)

**A. Qualidade absoluta do importador:**
- Questões detectadas ≥ 95%, Ordem 100%, Instruções→questões 0%
- Alternativas ≥ 98%, Continuidade ≥ 95%
- Métricas com numerador, denominador e método de adjudicação

**B. Regressão de infraestrutura:**
Comparar a mesma versão do importador, com o mesmo PDF, corpus e configuração, alterando somente a infraestrutura avaliada.

Exigir:
- Nenhuma perda de questão já corretamente reconstruída
- Nenhuma alternativa removida ou alterada
- Nenhuma alteração indevida na ordem
- Nenhum vínculo de asset perdido
- Nenhuma associação de material compartilhado perdida
- Nenhuma quebra de continuidade entre páginas
- Nenhuma alteração semântica de texto

Para texto, usar comparação canônica com normalização exclusivamente destinada à comparação, preservando o texto original armazenado.

Para blocos visuais, comparar tipo, conteúdo, coordenadas canônicas, ordem e referências aos assets.

Não exigir igualdade binária de imagens renderizadas quando a alteração de resolução ou codificação for parte da otimização. Exigir equivalência de conteúdo visual e integridade dos recortes.

Qualquer perda semântica deve bloquear a otimização. Diferenças exclusivamente de representação devem ser registradas e justificadas.

- Regressão vs regex-only: nenhuma piora em `ExamMetadataSuggestion`

### 5.4 Validação Manual
- 20 provas reais (não no treino): inspeção `ExamMetadataSuggestion`
- Edge cases: antigas, layouts atípicos, OCR ruidoso, PDFs >50MB, muitas imagens
- Regex não-exclusiva → `needsReview=true`
- UI: origem evidência + `calibratedProbability` + `regexQuality` + `regexContext` + `needsReview`
- **Apresentação da evidência na UI:**
  - Banca sugerida
  - Origem da evidência
  - Estado da decisão
  - Motivo da revisão (`weakRegex`, `evidenceConflict`, `insufficientCalibration`, `ambiguousSignature`)
  - Contexto da regex
  - Estado de calibração do ML
  - `calibratedProbability` só exibida quando `CalibrationStatus.calibrated`
  - Não apresentar `rawScore` como percentual de confiança
- Stress test: 3 imports sequenciais 80 pág sem reiniciar — sem vazamento, temp files limpos
- Cancelamento test: interromper no meio → sessões devolvidas, temp files limpos, estado consistente
- **CancellationToken** atinge: extração, OCR, renderização, montagem, associação, classificação, persistência, publicação
- Cancelamento por requisição: cada inferência recebe token próprio; cancelar importação cancela somente sua inferência

### 5.5 Separar Testes Automatizados de Instrumentação Real

`pdf_import_page_test.dart` não deve ser responsável por comprovar PSS, RSS ou comportamento real do Android apenas por meio de testes de widget.

Separar:

**Testes unitários e de widget**
- Contratos
- Fusion
- Fallback
- Estados de decisão
- Cancelamento lógico
- Persistência e limpeza observáveis
- Integração do importador

**Testes de integração Android**
- Importação real
- Comunicação Dart/Kotlin
- Carregamento ONNX, se selecionado
- Ciclo de vida de sessões e buffers
- Cancelamento nativo
- Falhas do runtime

**Benchmarks instrumentados em device**
- PSS
- RSS, quando disponível
- CPU
- Heap
- Temperatura
- Latência
- Throughput
- APK release
- Armazenamento temporário

Não usar mocks para declarar aprovados os requisitos de recursos reais.

### 5.6 Fidelidade Reproduzível — Fidelity Gate

Os limites de qualidade absoluta do importador precisam de uma referência verificável.

Formalizar:
- Corpus de avaliação congelado
- Gabarito estrutural adjudicado por documento
- Definição de questão corretamente detectada
- Definição de alternativa preservada
- Critério de continuidade entre páginas
- Critério de ordem correta
- Critério de integridade de assets e materiais compartilhados
- Numerador e denominador de cada métrica

Separar claramente:
1. Qualidade absoluta do importador contra o gabarito
2. Regressão relativa à versão de referência
3. Impacto específico da infraestrutura de ML

O classificador de bancas não pode alterar a reconstrução de questões, alternativas ou elementos visuais.

---

## Dataset — Formalizar Identidade das Classes

[Incluir todo o conteúdo já descrito em 1.8 + 1.9: catálogo canônico, labels no JSONL com `label_status` obrigatório, `banca_id` nullable, `exclusion_reason` para `excluded`, `year` nullable]

---

## ONNX — Lifecycle e Concorrência

A auditoria deve verificar se o runtime suporta inferência concorrente, mas não exigir múltiplas sessões simultâneas como critério de aprovação.

Avaliar, em ordem:
1. Sessão única reutilizável com chamadas serializadas, se suficiente.
2. Concorrência segura na mesma sessão, se comprovada.
3. Pool de sessões somente se houver necessidade mensurada e segurança comprovada.

Não criar pool preventivamente.

Documentar:
- Proprietário da sessão.
- Proprietário de cada inferência.
- Política de serialização ou concorrência.
- Liberação dos recursos.
- Comportamento durante cancelamento.
- Comportamento quando o modelo falha ou fica incompatível.

A falha do ML deve permitir continuar a importação com regex. Não confundir cancelamento solicitado pelo usuário com falha recuperável do classificador.

**Contrato de transferência de dados (obrigatório antes de implementar):**
- Como o modelo é carregado uma única vez
- Se o modelo é recebido como bytes ou caminho interno
- Como nomes, shapes, tipos e buffers dos tensores são representados (contrato tipado e versionado)
- Como resultados e erros são devolvidos
- Quem mantém a referência à sessão
- Quem libera os buffers e recursos nativos
- Como evitar cópias desnecessárias entre Dart e Kotlin

Preferir um contrato tipado e versionado para tensores. Não utilizar `Map<String, ByteArray>` sem metadados suficientes.

Se o modelo for enviado por `rootBundle`, medir o custo real da transferência e da cópia. Se houver carregamento direto de asset no nativo, validar que o mecanismo funciona com o empacotamento real do Flutter.

Não modificar o plugin antes de demonstrar que o ganho de integração ONNX justifica a complexidade.

---

## Falhas e Fallback — Testes Obrigatórios

Adicionar testes para:
- Modelo ausente
- Arquivo de modelo corrompido
- Registry incompatível
- Versão de pré-processamento incompatível
- Falha ao carregar a sessão
- Timeout de inferência
- Falha nativa durante inferência
- Pressão de memória
- Cancelamento de uma inferência sem cancelar outras
- Falha de ML com continuidade da importação via regex
- Execução em iOS, Web e Desktop sem tentativa de carregar o modelo Android

A importação não pode ficar bloqueada por uma falha de carregamento do classificador. A inicialização sob demanda não deve ocorrer novamente em toda página ou em toda inferência.

---

## Cancelamento do Classificador Compartilhado

Adotar cancelamento por requisição:
- Cada inferência recebe um identificador ou `CancellationToken`
- Cancelar uma importação cancela somente sua inferência
- Operações de outras importações permanecem ativas
- Dispose global ocorre somente quando o proprietário do classificador encerra o serviço
- Operações nativas sem interrupção segura são aguardadas antes da liberação

Não implementar `cancelAll()` como mecanismo de cancelamento individual.

A API deve deixar explícito quem é proprietário da sessão e quem é proprietário de cada requisição.

### 10.1 Cancelamento e Ciclo de Vida Nativo

Complementar os testes de cancelamento:
- Cancelamento Dart não implica necessariamente interrupção imediata de uma inferência nativa.
- Quando a operação nativa não puder ser interrompida com segurança, aguardar sua conclusão antes de liberar sessão e buffers.
- Descartar o resultado de uma requisição cancelada, sem afetar outras requisições.
- Não liberar buffers ainda utilizados pelo código nativo.
- Timeout, cancelamento e falha nativa devem ser estados distintos.
- O proprietário da sessão é responsável pelo dispose global.
- O proprietário da requisição é responsável pelo token individual.

Testar cancelamento durante carregamento, inferência, espera por sessão e encerramento do serviço.

---

## Comparação regex-only vs ML

Substituir o critério genérico "nenhuma piora em `ExamMetadataSuggestion`" por comparação controlada.

Executar sobre os mesmos documentos, com as mesmas versões de parser, regex, catálogo e configuração:
- Modo regex-only.
- Modo ML + regex.

Comparar:
- Precisão das decisões aceitas
- Cobertura
- Revisão
- Abstenção
- Conflitos
- Falsas identificações
- Resultados por origem de evidência

Uma revisão adicional não deve ser classificada automaticamente como regressão se evitar uma decisão incorreta. A comparação deve priorizar precisão e segurança das decisões, expondo explicitamente o custo em cobertura.

A reconstrução de questões deve permanecer independente da ativação do classificador.

---

## Testes — Consolidar e Remover Contradições

- **Teste único canônico para `BancaInputWindowBuilder`**: `test/core/ml/banca_input_window_test.dart` (contém golden cases). Remover `test/core/import/banca_input_window_test.dart`.
- **OCR tests**: remover referências a `cancelAll` como mecanismo de cancelamento individual (contradiz arquitetura de cancelamento por requisição). Testar somente mecanismos de lifecycle efetivamente escolhidos após a Fase 0. Não exigir testes de pool se não houver pool. Não exigir testes ONNX se a auditoria selecionar Dart puro.
- Adicionar testes de serialização/desserialização de `MLEvidence`, `BancaDecision`, registry e policy version, incluindo versões incompatíveis e dados inválidos.

---

## Consolidação Documental — Estrutura Final

1. Objetivos e decisões fixas
2. Fase 0 — Auditoria e baseline
3. Fase 1 — Dataset e contrato de entrada
4. Fase 2 — Benchmark e calibração
5. Fase 3 — Infraestrutura selecionada
6. Fase 4 — Evidence Providers e Fusion
7. Fase 5 — Validação e critérios de aceite
8. Restrições e encerramento

Referenciar seções anteriores em vez de copiar novamente seu conteúdo. Eliminar:
- Fases repetidas
- Placeholders como `[Incluir todo o conteúdo...]`
- Seções duplicadas (catálogo, métricas, tabelas)
- Referências a numerações antigas

Cada requisito deve aparecer uma única vez, na fase responsável por ele. As fases posteriores devem referenciar os contratos anteriores, não copiá-los.

---

## Critérios para Iniciar Implementação

Antes de implementar:

1. Schema JSONL sem contradição de nulabilidade (`label_status` obrigatório, `banca_id` nullable, `year` nullable, `exclusion_reason` para `excluded`).
2. Política de N exclusivamente baseada em treino (conjunto de treino, representação canônica por grupo).
3. Normalização Unicode congelada (NFC, golden cases Python/Dart).
4. Golden tests de pré-processamento TF-IDF Python/Dart (contrato versionado).
5. Contrato completo de RegexEvidence (enum context, motivos, derivados).
6. BancaDecision com reviewReason e invariantes (DecisionState, EvidenceSource, ReviewReason).
7. Estratégia de carregamento lazy, timeout e fallback definida (lazy, única operação de carregamento, timeout separado, fallback imediato).
8. Separação entre testes de widget, integração nativa e benchmark de device.
9. Corpus de fidelity com gabarito estrutural verificável (corpus congelado, gabarito adjudicado, definições de métricas).
10. `minSdk` real confirmado antes de definir matriz de dispositivos.

Se algum item depender de informação ainda não disponível, registrar como bloqueio da fase correspondente. Não preencher lacunas com pressupostos.

---

## Critérios para Iniciar Implementação

Antes de iniciar a implementação:

1. Schema JSONL sem contradição de nulabilidade (`label_status` obrigatório, `banca_id` nullable, `year` nullable, `exclusion_reason` para `excluded`).
2. Política de N exclusivamente baseada em treino (conjunto de treino, representação canônica por grupo).
3. Normalização Unicode congelada (NFC, golden cases Python/Dart).
4. Golden tests de pré-processamento TF-IDF Python/Dart (contrato versionado).
5. Contrato completo de RegexEvidence (enum context, motivos, derivados).
6. BancaDecision com reviewReason e invariantes (DecisionState, EvidenceSource, ReviewReason).
7. Estratégia de carregamento lazy, timeout e fallback definida (lazy, única operação de carregamento, timeout separado, fallback imediato).
8. Separação entre testes de widget, integração nativa e benchmark de device.
9. Corpus de fidelity com gabarito estrutural verificável (corpus congelado, gabarito adjudicado, definições de métricas).
11. `minSdk` real confirmado antes de definir matriz de dispositivos.

Se algum item depender de informação ainda não disponível, registrar como bloqueio da fase correspondente. Não preencher lacunas com pressupostos.

Implementar incrementalmente, preservar alterações existentes e apresentar evidências observadas. Não realizar commits, push, publicação ou alterações remotas sem autorização explícita.

O relatório final deve separar claramente:
1. O que foi implementado.
2. O que foi medido.
3. O que passou.
4. O que falhou.
5. O que ficou inconclusivo.
6. O que permanece bloqueado e por quê.
