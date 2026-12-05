-- WI-24 operator audit. Read only; no account IDs, operation IDs or provider text.
-- An absent usage row is not evidence that the provider did not charge.
WITH open_reservations AS (
  SELECT r.kind, r.created_at, r.max_cost_microusd,
         COALESCE(n.provider_dispatched, w.provider_dispatched,
                  q.provider_dispatched) AS recorded_dispatch
  FROM private.ai_test_reservations_v5 AS r
  LEFT JOIN private.ai_need_turn_commands AS n
    ON n.client_request_id = r.operation_id
  LEFT JOIN private.worker_ai_turns AS w
    ON w.client_request_id = r.operation_id
  LEFT JOIN private.qa_ai_commands AS q
    ON q.id = r.operation_id
  WHERE r.settled_microusd IS NULL
)
SELECT kind,
       count(*) AS open_count,
       count(*) FILTER (WHERE created_at < now() - interval '24 hours') AS older_than_24h,
       count(*) FILTER (WHERE recorded_dispatch IS TRUE) AS recorded_dispatched,
       count(*) FILTER (WHERE recorded_dispatch IS FALSE) AS recorded_not_dispatched,
       count(*) FILTER (WHERE recorded_dispatch IS NULL) AS no_dispatch_record,
       COALESCE(sum(max_cost_microusd), 0) AS open_hold_microusd
FROM open_reservations
GROUP BY kind
ORDER BY kind;
