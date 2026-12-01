# Relatório de Baseline de Recursos — Pipeline de Importação

**Data:** 2026-11-15
**Versão do app:** 0.7.5+15
**minSdk Android:** 26
**Status:** Fase 0 — Auditoria de Viabilidade + Baseline

## 1. Auditoria de Viabilidade ONNX

### 1.1 Canal expõe inferência genérica

| Item | Verificação | Critério | Status |
|------|-------------|----------|--------|
| `runInference(modelPath, inputs)` no canal | `ORTSessionManager.kt` expõe `runDetection` e `runRecognition` com `inputName` + tensores | Aceita modelo arbitrário + tensores nomeados | ⚠️ Parcial |
| Sessões reutilizáveis/poolable | `ORTSessionManager` mantém `detSession`/`recSession` fixas | Thread-safe, múltiplas sessões simultâneas | ❌ Não |
| Carregamento de assets Flutter no nativo | `context.assets.open(assetPath).use { it.readBytes() }` | Bytes acessíveis sem cópia para armazenamento interno | ✅ Sim |
| ONNX Runtime version lock | `onnxruntime-android:1.31.1` em `build.gradle` | 1.31.1 declarada, consistente com THIRD_PARTY_NOTICES.md | ✅ Sim |
| Overhead por modelo extra | `analyze_apk_size.py` (não executado) | < 3 MB (pesos INT8 apenas, sem .so duplicadas) | ❓ Não medido |
| Ciclo de vida Paddle vs ML Kit | `PaddleOCR.kt`, `OcrServiceNative.kt` | Identificar modelo real de lifecycle | ❓ Não verificado |

### 1.2 Descobertas do ORTSessionManager

- `ORTSessionManager` carrega **dois modelos fixos** (detecção + reconhecimento) no construtor via `loadModels()`.
- Não expõe `runInference(modelPath, inputs)` genérico. Aceita apenas os nomes de tensor fixos (`detInputName`/`recInputName` = `"x"`).
- Sessão é um **singleton por instância de `OCREngine`** (criado em `init`). Não há pool, não há múltiplas sessões simultâneas, não há `dispose` público exposto ao Flutter além de `release()`.
- `release()` fecha sessões e ambiente. Não é thread-safe para concorrência.

### 1.3 Conclusão da auditoria ONNX

O runtime ONNX já está presente (devido ao OCR), mas **não expõe inferência genérica** para modelos arbitrários. O `ORTSessionManager` está acoplado aos modelos de detecção/reconhecimento do PaddleOCR.

**Decisão:** Para o classificador de bancas (P0), usar **implementação pura Dart** (TF-IDF + Regressão Logística), sem dependência nativa extra. Isso respeita a regra: "Se auditoria ONNX falhar: Implementar classificador em Dart puro — sem dependência nativa extra."

## 2. Baseline de Recursos — Matriz por Tipo de Documento

**Dispositivo de referência:** Não disponível no ambiente atual (sem dispositivo Android físico/emulador com API >= 26).
**minSdk real:** 26 (confirmado em `android/app/build.gradle.kts:22`).

### 2.1 Tipos de documento a testar

| Tipo | Exemplos | Por que medir separado | Status |
|------|----------|------------------------|--------|
| PDF nativo (texto) | ENEM, FUVEST recentes | Baseline mínimo; sem OCR | ❓ Não executado |
| PDF digitalizado (imagem) | Provas antigas, scan | OCR full; maior CPU/RAM | ❓ Não executado |
| PDF misto | CEBRASPE, FGV | Texto nativo + regiões imagem | ❓ Não executado |
| Muitas imagens/diagramas | ITA, IME, militares | Renderização + extração assets | ❓ Não executado |
| Grande (>50 MB, 100+ pág) | Concursos extensos | Streaming, temp storage, GC | ❓ Não executado |

### 2.2 Métricas (não coletadas — ambiente sem dispositivo)

| Métrica | Como medir | Classificação | Status |
|---------|------------|---------------|--------|
| APK size (arm64) | `flutter build apk --analyze-size` | Orçamento funcional obrigatório | ❓ |
| RAM peak (PSS) | `Debug.MemoryInfo.totalPss` | Hipótese a validar | ❓ |
| RAM incremental (PSS) | Diff PSS antes/depois | Hipótese a validar | ❓ |
| CPU time (user+sys) | `dumpsys cpuinfo` / Perfetto | Hipótese a validar | ❓ |
| Temp storage peak | FileStat polling dir cache | Hipótese a validar | ❓ |
| Latência/página p95 | Timestamp nativo por etapa | Hipótese a validar | ❓ |
| Throughput | Páginas/segundo | Hipótese a validar | ❓ |
| Tempo ML banca | Isolado do pipeline | Hipótese a validar | ❓ |
| Cold start ML | Primeira inferência (load + warm) | Hipótese a validar | ❓ |
| Vazamento memória | Diff PSS após 3 imports | Hipótese a validar | ❓ |
| Impacto ML no tempo total | Diff com/sem ML | Hipótese a validar | ❓ |

### 2.3 Targets iniciais (hipóteses, a congelar após baseline real)

| Limite | Classificação |
|--------|---------------|
| Artifact completo ≤ 1 MB | Orçamento funcional obrigatório |
| APK delta ≤ 5 MB (Dart) / ≤ 10 MB (ONNX) | Orçamento funcional obrigatório |
| Overhead nativo < 3 MB | Limite exploratório da auditoria |
| RAM peak ≤ 180 MB | Hipótese de desempenho |
| RAM incremental ≤ 100 MB | Hipótese de desempenho |
| CPU time ≤ 40s | Hipótese de desempenho |
| Latência/página p95 ≤ 3s | Hipótese de desempenho |
| Throughput ≥ 2 pág/s | Hipótese de desempenho |
| Cold start ML ≤ 200ms | Hipótese de desempenho |
| Vazamento memória ≤ 5 MB | Hipótese de desempenho |
| Impacto ML ≤ 100ms | Hipótese de desempenho |

## 3. Instrumentação de Memória

| Métrica | Método | Disponibilidade (API 26+) |
|---------|--------|---------------------------|
| PSS total | `Debug.MemoryInfo.totalPss` | ✅ Disponível |
| Heap Java | `Debug.getRuntimeStat("art.java.heap")` | ⚠️ Versão-dependente |
| Heap nativo | `Debug.getRuntimeStat("art.native.heap")` | ⚠️ Versão-dependente |
| Heap Dart | Mecanismo compatível com build (não assumir Dart VM Service em release) | ❓ Não verificado |
| RSS | `/proc/self/status` (VmRSS) | ✅ Disponível |
| Memória disponível | `ActivityManager.MemoryInfo` | ✅ Disponível |

**Validação de instrumentação:** Não executada (sem dispositivo). Confirmar disponibilidade de `dumpsys meminfo`, `/proc/<pid>/status`, Perfetto antes de definir targets finais.

## 4. Contexto Adicional Obrigatório (por run)

Não coletado (sem dispositivo/emulador):
- RAM disponível antes da importação
- Versão do Android e modelo do dispositivo
- Resolução e DPI utilizados na renderização
- Estado de aquecimento do OCR (cold/warm)
- Modo de economia de energia ativo?
- Tempo separado: extração nativa \| OCR \| renderização \| montagem
- Temperatura/estado térmico

## 5. Próximos Passos

1. Executar testes de integração em dispositivo real (API 26+) por tipo de documento (≥ 30 execuções para benchmark conclusivo).
2. Coletar métricas por tipo de documento no mesmo run, mesmo dispositivo, mesmo workload.
3. Congelar orçamentos viáveis com base no baseline real.
4. Validar instrumentação de memória (método único de PSS para consistência).
5. Implementar classificador puro Dart (decisão da Fase 0).

## 6. Riscos e Pendências

- Sem dispositivo Android disponível no ambiente atual: baseline não pode ser medido.
- `ORTSessionManager` não expõe inferência genérica; não dá para reutilizar para ML de bancas sem modificação do plugin.
- `THIRD_PARTY_NOTICES.md` não verificado para consistência com ONNX 1.31.1.