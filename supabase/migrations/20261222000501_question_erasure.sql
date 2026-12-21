-- Closing a profile hides its public questions, then replaces each private
-- original with the same placeholder. Those rows carry no question to compare.
-- Retained original evidence still participates in duplicate detection.
create unique index duplicate_question_content on private.task_questions(
  job_id,terms_key,author_id,private.service_key(question)
) where not (hidden and question='…');
drop index private.duplicate_question;
alter index private.duplicate_question_content rename to duplicate_question;
