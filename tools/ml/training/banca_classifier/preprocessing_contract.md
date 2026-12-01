# Contrato de Pré-processamento TF-IDF — Classificador de Bancas

**Versão:** 1.0
**Propósito:** Garantir equivalência numérica entre a implementação Python (treino) e Dart (inferência) da transformação TF-IDF + classificador linear.

Este contrato deve ser respeitado por ambas as implementações. Qualquer mudança requer atualização da versão e revalidação dos golden tests.

## 1. Pipeline de transformação

A transformação de texto para vetor de features segue estas etapas, nesta ordem:

1. **Normalização de texto** — `BancaTextNormalizer.normalize()` (NFC, ligaduras, aspas, travessões, espaços, controle). Mesma implementação lógica Python/Dart (golden cases compartilhados).
2. **Janela de entrada** — `BancaInputWindowBuilder.build()` (até 5 páginas não vazias ou N chars, separador condicional '\n\n', truncamento por code points).
3. **Tokenização de palavras** — split por whitespace (`\s+`), tokens vazios descartados.
4. **Word n-grams** — n = 1 e 2, join com espaço. Ex: tokens ["a", "b", "c"] → unigrams "a","b","c"; bigrams "a b","b c".
5. **Char n-grams** — texto com espaços removidos, n = 3, 4, 5. Ex: "abcde" → trigrams "abc","bcd","cde".
6. **Prefixo de feature** — word n-grams prefixados com `w:`, char n-grams prefixados com `c:`.
7. **Contagem (TF)** — contagem bruta de ocorrências de cada feature no vetor.
8. **Ponderação IDF** — multiplicar contagem por `idf[feature]` = log((N_docs + 1) / (df[feature] + 1)) + 1 (smoothing sklearn).
9. **Normalização vetorial** — L2 norm do vetor resultante; se norm == 0, vetor de zeros.
10. **Scores** — produto matriz-vetor: `scores[c] = bias[c] + sum(features[f] * weights[c * n_features + f])`.
11. **Softmax** — `prob[c] = exp(scores[c] - max(scores)) / sum(exp(scores[i] - max(scores)))`.

## 2. Vocabulário e features

- Vocabulário fixo aprendido no treino (scikit-learn), serializado no JSON do modelo.
- Ordem das features: ordem de inserção no vocabulário (determinística).
- `numFeatures` = tamanho do vocabulário.
- Termos desconhecidos (não no vocabulário) são ignorados (contagem 0).
- Não há hashing (não HashingVectorizer) na implementação P0.

## 3. Parâmetros congelados

| Parâmetro | Valor |
|-----------|-------|
| word n-gram min | 1 |
| word n-gram max | 2 |
| char n-gram min | 3 |
| char n-gram max | 5 |
| Normalização | L2 |
| IDF smoothing | sklearn (log((N+1)/(df+1)) + 1) |
| Prefixo word | `w:` |
| Prefixo char | `c:` |
| Separador janela | `'\n\n'` |
| Máx páginas | 5 |
| Máx chars (N) | P95 do corpus de treino, teto 5000 |

## 4. Classes e scores

- `labels`: lista ordenada de banca_id (determinística, ordenada no treinamento).
- `weights`: matriz `[numClasses x numFeatures]` (linear, row-major).
- `bias`: vetor `[numClasses]`.
- Regra de desempate: primeira classe com score máximo (ordem do rótulo no vetor labels).
- `rawScores`: scores brutos (antes do softmax), escala documentada.
- `calibratedProbability`: probabilidade após calibração (Platt ou isotonic), quando disponível.

## 5. Margem de decisão

A margem é calculada sobre a escala declarada em `MarginBasis`:
- `multiclassProbability`: diferença entre as duas maiores probabilidades (softmax ou calibradas).
- `rawDecisionScore`: diferença entre os dois maiores scores brutos (para SVM one-vs-rest ou quando probabilidades não comparáveis).
- `unavailable`: margem nula (não há duas classes comparáveis).

Nunca subtrair probabilidades calibradas por classe independente como se fossem multiclasses comparáveis.

## 6. Versões

- `modelVersion`: versão do artefato do modelo (pesos + vocabulário).
- `preprocessingVersion`: versão deste contrato (1.0).
- `registryVersion`: versão do registry de classes/thresholds.

Incompatibilidade entre as três versões impede aceitação automática.

## 7. Golden tests (Python ↔ Dart)

Um conjunto compartilhado de casos deve conter:

- Texto de entrada
- Tokens esperados (word 1-2gram + char 3-5gram)
- Features produzidas (com prefixo)
- Vetor TF-IDF esperado (após IDF + L2)
- Scores por classe esperados
- Classe candidata esperada
- Margem esperada
- Resultado de calibração

Python e Dart devem ser comparados numericamente com tolerância explícita para ponto flutuante (ex: 1e-6).

Se ONNX for escolhido, comparar também: saída Python original, saída ONNX, saída consumida pelo app.

## 8. Invariantes obrigatórias

- Mesmo texto de entrada → mesmo vetor de features (Python e Dart).
- Mesmos pesos + mesmo vetor → mesmo score.
- Vocabulário do modelo deve ser o mesmo usado no treino.
- `preprocessingVersion` do modelo deve bater com o contrato usado na inferência.
- Não usar `rawScore` como sinônimo de probabilidade.
