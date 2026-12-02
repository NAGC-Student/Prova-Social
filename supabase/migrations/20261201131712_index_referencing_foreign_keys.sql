set lock_timeout = '5s';
set statement_timeout = '30min';

-- Index referencing columns used by large cascades and common ownership joins.
create index if not exists attempt_answers_question_id_idx
  on public.attempt_answers (question_id);
create index if not exists exams_author_id_idx
  on public.exams (author_id);
create index if not exists favorites_exam_id_idx
  on public.favorites (exam_id);
