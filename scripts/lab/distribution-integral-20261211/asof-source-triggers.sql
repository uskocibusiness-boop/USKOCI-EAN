CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.app_profiles
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.worker_match_preferences
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_ai_saves
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_ai_reviews
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.taxonomy_confirmed_worker_modes_v1
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.work_taxonomy_worker_capabilities
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.work_taxonomy_review_batches_v1
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.work_taxonomy_worker_bindings_v1
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_execution_mode_choices
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.worker_calendar_events
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.account_lineage_v5
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON private.account_blocks
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.marketplace_responses
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
CREATE TRIGGER dispatch_matching_fact_v1 AFTER INSERT OR UPDATE OR DELETE ON public.opportunity_deliveries
 FOR EACH ROW EXECUTE FUNCTION private.dispatch_match_fact_capture_v1();
