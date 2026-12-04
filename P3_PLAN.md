# P3 — Rede social útil: Plano de Implementação

> Estado em 2026-12-04: neste checkout, URLs estáveis e busca inicial estão
> implementadas em `202612040003_question_urls.sql` e
> `202612040004_search.sql`. As comunidades têm schema/RPCs e telas iniciais,
> mas ainda não têm o cron/Edge Function que agrupa sinais e promove sugestões.
> Por isso, P3.4 continua parcial. Os números de migrations abaixo são uma
> proposta histórica; novas migrations devem seguir a sequência já existente.

## Visão Geral
Transformar questões/provas em objetos sociais com URLs estáveis, discussões, seguimento e comunidades auto-organizadas.

---

## 1. URLs Canônicas de Questões (Pré-requisito)

### Schema
```sql
-- Adicionar em migration 202612040003_question_urls.sql
ALTER TABLE questions ADD COLUMN IF NOT EXISTS stable_id TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS questions_stable_id_exam_id_key ON questions (stable_id, exam_id);
-- stable_id = slug(question.id) ou hash estável do enunciado
```

### Código
| Arquivo | Mudança |
|---------|---------|
| `lib/core/share/share_link_service.dart` | `questionUrl(examId, questionStableId)` → `/exam/{examId}/question/{stableId}` |
| `lib/features/quiz/quiz_page.dart` | "Copiar link desta questão" usa novo serviço |
| `lib/features/result/review_page.dart` | Botão compartilhar por questão |
| `lib/features/exam/exam_page.dart` | Deep link abre `ReviewPage` ancorado na questão |

### Testes
- `test/share_link_service_test.dart`: URLs parse/round-trip
- `test/question_deep_link_test.dart`: Navegação direta para questão específica

---

## 2. Discussões por Questão

### Schema
```sql
-- Migration 202612040004_discussions.sql
CREATE TABLE posts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  question_stable_id TEXT NOT NULL REFERENCES questions(stable_id),
  exam_id UUID NOT NULL REFERENCES exams(id),
  author_id UUID NOT NULL REFERENCES profiles(id),
  body TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);
CREATE INDEX posts_question_idx ON posts (question_stable_id, exam_id);

CREATE TABLE comments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
  author_id UUID NOT NULL REFERENCES profiles(id),
  body TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT now()
);
CREATE INDEX comments_post_idx ON comments (post_id);

-- RLS: SELECT público para posts/comments de provas públicas; INSERT/UPDATE/DELETE só autor
ALTER TABLE posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE comments ENABLE ROW LEVEL SECURITY;
```

### Código
| Arquivo | Responsabilidade |
|---------|------------------|
| `lib/core/social/discussion_repository.dart` | Interface + `SupabaseDiscussionRepository` |
| `lib/core/social/discussion_store.dart` | Cache local + sincronização |
| `lib/features/quiz/quiz_page.dart` | Botão "Discutir" → abre `DiscussionSheet` |
| `lib/features/result/review_page.dart` | Aba "Discussão" por questão |
| `lib/features/discussion/discussion_sheet.dart` | Bottom sheet: lista posts + novo post + comentários |
| `lib/features/discussion/post_card.dart` | Card: autor, tempo, corpo, ações (responder, reportar) |

### Testes
- `test/discussion_repository_test.dart`: CRUD posts/comentários
- `test/discussion_sheet_test.dart`: UI abre, posta, responde

---

## 3. Seguir Assuntos/Bancas/Concursos

### Schema
```sql
-- Migration 202612040005_follows.sql
CREATE TABLE follows (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES profiles(id),
  target_type TEXT NOT NULL CHECK (target_type IN ('topic','banca','contest','discipline')),
  target_id TEXT NOT NULL,  -- slug do tópico / nome banca / ID concurso
  created_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE (user_id, target_type, target_id)
);
CREATE INDEX follows_user_idx ON follows (user_id);

-- RLS: usuário vê só seus follows; INSERT/DELETE próprio
ALTER TABLE follows ENABLE ROW LEVEL SECURITY;
```

### Código
| Arquivo | Responsabilidade |
|---------|------------------|
| `lib/core/social/follow_repository.dart` | Interface + `SupabaseFollowRepository` |
| `lib/core/social/follow_store.dart` | Cache local (Set<String>) + sync |
| `lib/features/explore/explore_page.dart` | Chips "Seguir" em filtros + aba "Seguindo" |
| `lib/features/exam/exam_list_tile.dart` | Botão seguir banca/concurso na tile |
| `lib/features/profile/profile_page.dart` | Seção "Seguindo" com contadores |

### Testes
- `test/follow_repository_test.dart`: follow/unfollow, listagem
- `test/explore_follow_test.dart`: UI chips atualizam estado

---

## 4. Comunidades Sugeridas (Ciclo de Vida)

### Schema (já existe em `202612040001_communities.sql`)
```sql
-- communities, community_members, community_candidates
-- Estados: suggested → active → dormant → archived → reopened
```

### Código
| Arquivo | Responsabilidade |
|---------|------------------|
| `lib/core/social/community_repository.dart` | Já existe `SupabaseCommunityRepository` |
| `lib/core/social/community_store.dart` | Já existe, adicionar listener real-time |
| `lib/features/community/communities_page.dart` | Já existe, adicionar aba "Sugeridas" |
| `lib/features/community/community_card.dart` | Badge de estado (sugerida/ativa/dormant) |
| `lib/core/social/community_suggestion_engine.dart` | **NOVO**: detecta 2+ intenções iguais → cria candidate |

#### `CommunitySuggestionEngine`
```dart
// Roda em background (Supabase Edge Function cron 1h)
// Agrupa por: exam_id, question_stable_id, banca, disciplina+tópico, intenção normalizada
// Cria linha em community_candidates quando count >= 2
// Promove candidate → community quando activity_threshold atingido
```

### Testes
- `test/community_suggestion_test.dart`: engine agrupa corretamente, evita duplicatas
- `test/communities_page_test.dart`: abas filtram por estado

---

## 5. Busca/Descoberta Real

### Schema
```sql
-- Adicionar em migration 202612040006_search.sql
ALTER TABLE exams ADD COLUMN IF NOT EXISTS search_vector tsvector
  GENERATED ALWAYS AS (
    to_tsvector('portuguese', coalesce(title,'') || ' ' || coalesce(description,''))
  ) STORED;
CREATE INDEX exams_search_idx ON exams USING GIN (search_vector);

-- View para busca unificada
CREATE VIEW search_exams AS
SELECT id, title, year, banca, discipline, source_type,
       ts_rank_cd(search_vector, plainto_tsquery('portuguese', $1)) AS rank
FROM exams
WHERE search_vector @@ plainto_tsquery('portuguese', $1)
ORDER BY rank DESC;
```

### Código
| Arquivo | Responsabilidade |
|---------|------------------|
| `lib/core/search/search_repository.dart` | Interface + `SupabaseSearchRepository` |
| `lib/features/explore/explore_page.dart` | Substituir mock por `SearchRepository.search()` |
| `lib/features/explore/search_filters_sheet.dart` | Filtros: banca, concurso, disciplina, ano, tipo |
| `lib/features/explore/exam_list_tile.dart` | Já compatível, usa dados reais |

### Testes
- `test/search_repository_test.dart`: full-text + filtros combinados
- `test/explore_search_test.dart`: UI mostra resultados, paginação

---

## Ordem de Execução Recomendada

| Etapa | Descrição | Dependências | Estimativa |
|-------|-----------|--------------|------------|
| **P3.1** | URLs canônicas + deep link | — | 1-2 dias |
| **P3.2** | Discussões por questão | P3.1 (stable_id) | 2-3 dias |
| **P3.3** | Seguir assuntos/bancas | — | 1-2 dias |
| **P3.4** | Comunidades sugeridas | P3.3 (follows → intenção) | 2-3 dias |
| **P3.5** | Busca real | P3.1 (exams indexados) | 2 dias |

**Total estimado: 8-12 dias**

---

## Critérios de Pronto (Definition of Done)

1. `dart format` sem alterações
2. `flutter analyze` sem erros/warnings novos
3. `flutter test` passa (incluindo novos testes de integração)
4. QA estático (`./qa/run_static.sh`) verde
5. Migrações aplicadas em branch Supabase de validação + `scripts/local_db_test.sh` passa
6. Documentação em `knowledge-base/` atualizada (ADR para decisões de schema social)

---

## Riscos e Mitigações

| Risco | Mitigação |
|-------|-----------|
| RLS complexo em posts/comments | Testes de integração com usuários diferentes; `supabase db diff` antes de merge |
| Comunidades duplicadas por normalização frágil | `CommunitySuggestionEngine` usa entidades canônicas (exam_id, question_stable_id) não texto livre |
| Busca lenta em produção | Índice GIN + `ts_rank_cd`; paginação server-side (limit 20); cache local 5min |
| Deep links Android/Web quebrados | Testes `test_supabase_build_config.py` validam `assetlinks.json` + `vercel.json` rewrites |
