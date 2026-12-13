ALTER TABLE public.needs ADD COLUMN retention_terminal_at timestamptz;
ALTER TABLE private.retention_jobs
 ALTER COLUMN conversation_id DROP NOT NULL,
 ADD COLUMN need_id uuid UNIQUE,
 ADD COLUMN execution_backend_pid integer,
 ADD COLUMN execution_transaction_id bigint,
 DROP CONSTRAINT retention_jobs_dataset_check,
 ADD CONSTRAINT retention_jobs_dataset_check CHECK(
  (dataset='AI_ABANDONED_UNBOUND' AND conversation_id IS NOT NULL AND need_id IS NULL)
  OR(dataset='NEED_TERMINAL_NO_AGREEMENT' AND conversation_id IS NULL AND need_id IS NOT NULL)),
 ADD CONSTRAINT retention_jobs_execution_check CHECK((execution_backend_pid IS NULL)=(execution_transaction_id IS NULL)
  AND (execution_backend_pid IS NULL OR(dataset='NEED_TERMINAL_NO_AGREEMENT' AND status='CLAIMED')));
ALTER TABLE private.retention_scan_cursors
 ADD COLUMN terminal_at timestamptz,
 ADD COLUMN need_id uuid,
 ADD COLUMN last_dataset text NOT NULL DEFAULT 'AI_ABANDONED_UNBOUND',
 ADD CONSTRAINT retention_scan_task_check CHECK((terminal_at IS NULL)=(need_id IS NULL)),
 ADD CONSTRAINT retention_scan_dataset_check CHECK(last_dataset IN('AI_ABANDONED_UNBOUND','NEED_TERMINAL_NO_AGREEMENT'));
CREATE INDEX needs_retention_terminal_idx ON public.needs(retention_terminal_at,id)
 WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
CREATE INDEX needs_retention_owner_terminal_idx ON public.needs(requester_account_id,retention_terminal_at,id)
 WHERE status IN('CANCELLED','EXPIRED') AND retention_terminal_at IS NOT NULL;
