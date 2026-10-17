-- 156: teach memory_is_log_series about the daily research correction journal
--
-- "Daily Research Agent - Correction Journal - YYYY-MM-DD" is an immutable
-- dated log, but its slug (daily_research_agent_correction_journal_2026_10_17)
-- matches none of the 087/135 patterns: '^(research|daily).*(triage|review|
-- closeout|synthesis)' misses because "correction journal" has none of those
-- words. Rows up to 2026-10-02 had been flagged by hand; every journal written
-- since 2026-10-03 landed is_point_in_time = false and verified_at NULL, so each
-- one would surface in stale_memories_review_queue at day 14 (the 10-03 entry
-- already had, found during the 2026-10-17 re-verification pass).
--
-- Same live-patch approach as 135: insert one alternative at the dreaming
-- anchor so later drift in the function is preserved. Then backfill.

DO $mig156$
DECLARE
  v_def    text;
  v_anchor text := $a$        OR slug ~ '^dreaming(_summary)?_'$a$;
  v_add    text := $a$        OR slug ~ '^daily_research_agent_correction_journal_20\d'
        OR slug ~ '^dreaming(_summary)?_'$a$;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_def
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE p.proname = 'memory_is_log_series' AND n.nspname = 'public';

  IF v_def IS NULL THEN
    RAISE EXCEPTION 'migration 156: memory_is_log_series not found';
  END IF;
  IF position('correction_journal' in v_def) > 0 THEN
    RAISE NOTICE 'migration 156: correction_journal pattern already present, skipping';
  ELSE
    IF position(v_anchor in v_def) = 0 THEN
      RAISE EXCEPTION 'migration 156: dreaming anchor not found -- memory_is_log_series drifted, patch by hand';
    END IF;
    EXECUTE replace(v_def, v_anchor, v_add);
    RAISE NOTICE 'migration 156: correction_journal pattern added to memory_is_log_series';
  END IF;
END
$mig156$;

DO $check156$
BEGIN
  IF NOT public.memory_is_log_series('Daily Research Agent - Correction Journal - 2026-10-17') THEN
    RAISE EXCEPTION 'migration 156: pattern does not match the live name format';
  END IF;
  IF public.memory_is_log_series('Daily Research Agent - Task Definition') THEN
    RAISE EXCEPTION 'migration 156: pattern over-matches the standing task definition';
  END IF;
END
$check156$;

UPDATE public.memories
   SET is_point_in_time = true
 WHERE NOT is_point_in_time
   AND public.memory_is_log_series(name);
