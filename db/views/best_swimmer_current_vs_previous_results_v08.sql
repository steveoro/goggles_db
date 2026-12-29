-- Best result of each swimmer/event/pool in the base championship year, next to the best one of the 3 championship
-- years before it (the "old" columns, NULL when there is none).
--
-- v08: same columns as v07 and the same rows (but for results equal in time, date and meeting, where v07 took any of
-- them and v08 takes the lowest result id), read in a single pass. v07 joined the view goggles_cup_3y_base_timings, and a
-- filter on swimmer_id could not reach that join: every query ranked 3 years of results of all swimmers. Here both
-- periods are ranked together and folded by a GROUP BY on (swimmer_id, event_type_id, pool_type_id), so that a filter
-- on swimmer_id is applied to the results before anything is ranked.
--
-- Championship year of a season, based on begin_date/end_date:
-- Sep-Dec start: championship_year = YEAR(begin_date)
-- Jun-Aug start: championship_year = YEAR(end_date)
-- Jan-May start: championship_year = YEAR(begin_date) - 1
WITH SeasonWithChampionship AS (
  SELECT s.id,
    CASE
      WHEN MONTH(s.begin_date) >= 9 THEN YEAR(s.begin_date)
      WHEN MONTH(s.begin_date) <= 5 THEN YEAR(s.begin_date) - 1
      ELSE YEAR(s.end_date)
    END AS championship_year
  FROM seasons s
),
-- The base year can be overridden by the consuming application by setting the @base_year session variable
-- (e.g. SET @base_year = 2025;) before querying the view.
-- When no override is set, the latest ongoing championship year is used.
BaseYear AS (
  SELECT goggles_db_base_year() AS base_year
),
-- The seasons of the base championship year (is_current = 1) and of the 3 years before it (is_current = 0)
WindowSeasons AS (
  SELECT swc.id,
    CASE WHEN swc.championship_year = byr.base_year THEN 1 ELSE 0 END AS is_current
  FROM SeasonWithChampionship swc
  JOIN BaseYear byr ON swc.championship_year BETWEEN byr.base_year - 3 AND byr.base_year
),
-- All valid MIRs of those seasons for the eligible event/pool domains
ValidResults AS (
  SELECT
    mir.swimmer_id,
    s.complete_name AS swimmer_name,
    s.year_of_birth AS swimmer_year_of_birth,
    s.gender_type_id,
    me.event_type_id,
    et.code AS event_type_code,
    mp.pool_type_id,
    pt.code AS pool_type_code,
    m.season_id,
    se.header_year AS season_header_year,
    mir.id AS meeting_individual_result_id,
    mir.minutes,
    mir.seconds,
    mir.hundredths,
    (mir.minutes * 6000 + mir.seconds * 100 + mir.hundredths) AS total_hundredths,
    m.id AS meeting_id,
    m.header_date AS meeting_date,
    m.description AS meeting_name,
    t.id AS team_id,
    t.name AS team_name,
    ws.is_current
  FROM meeting_individual_results mir
  JOIN meeting_programs mp ON mp.id = mir.meeting_program_id
  JOIN meeting_events me ON me.id = mp.meeting_event_id
  JOIN meeting_sessions ms ON ms.id = me.meeting_session_id
  JOIN meetings m ON m.id = ms.meeting_id
  JOIN WindowSeasons ws ON ws.id = m.season_id
  JOIN seasons se ON se.id = m.season_id
  JOIN event_types et ON et.id = me.event_type_id
  JOIN pool_types pt ON pt.id = mp.pool_type_id
  JOIN swimmers s ON s.id = mir.swimmer_id
  JOIN teams t ON t.id = mir.team_id
  WHERE
    mir.disqualified = false
    AND (mir.minutes * 6000 + mir.seconds * 100 + mir.hundredths) > 0
    AND me.event_type_id IN (2, 3, 4, 5, 6, 7, 11, 12, 13, 15, 16, 17, 19, 20, 21, 22, 23, 24)
    AND mp.pool_type_id IN (1, 2)
),
-- Rank the results of each swimmer/event/pool, the base year apart from the 3 years before it.
-- The result id is the last sort key: results equal in time, date and meeting (the same swim stored twice) would
-- otherwise be taken in any order, which could change with the filter of the query.
RankedResults AS (
  SELECT
    vr.*,
    ROW_NUMBER() OVER (
      PARTITION BY vr.swimmer_id, vr.event_type_id, vr.pool_type_id, vr.is_current
      ORDER BY vr.total_hundredths ASC, vr.meeting_date DESC, vr.meeting_id DESC, vr.meeting_individual_result_id ASC
    ) AS rn
  FROM ValidResults vr
)
-- At most two best rows are left for each swimmer/event/pool (base year, years before): fold them into one,
-- kept only when the base year has a result.
SELECT
  swimmer_id,
  MAX(CASE WHEN is_current = 1 THEN swimmer_name END) AS swimmer_name,
  MAX(CASE WHEN is_current = 1 THEN swimmer_year_of_birth END) AS swimmer_year_of_birth,
  MAX(CASE WHEN is_current = 1 THEN gender_type_id END) AS gender_type_id,
  event_type_id,
  MAX(CASE WHEN is_current = 1 THEN event_type_code END) AS event_type_code,
  pool_type_id,
  MAX(CASE WHEN is_current = 1 THEN pool_type_code END) AS pool_type_code,
  MAX(CASE WHEN is_current = 1 THEN season_id END) AS season_id,
  MAX(CASE WHEN is_current = 1 THEN season_header_year END) AS season_header_year,
  MAX(CASE WHEN is_current = 1 THEN meeting_individual_result_id END) AS meeting_individual_result_id,
  MAX(CASE WHEN is_current = 1 THEN minutes END) AS minutes,
  MAX(CASE WHEN is_current = 1 THEN seconds END) AS seconds,
  MAX(CASE WHEN is_current = 1 THEN hundredths END) AS hundredths,
  MAX(CASE WHEN is_current = 1 THEN total_hundredths END) AS total_hundredths,
  MAX(CASE WHEN is_current = 1 THEN meeting_id END) AS meeting_id,
  MAX(CASE WHEN is_current = 1 THEN meeting_date END) AS meeting_date,
  MAX(CASE WHEN is_current = 1 THEN meeting_name END) AS meeting_name,
  MAX(CASE WHEN is_current = 1 THEN team_id END) AS team_id,
  MAX(CASE WHEN is_current = 1 THEN team_name END) AS team_name,
  MAX(CASE WHEN is_current = 0 THEN meeting_individual_result_id END) AS old_meeting_individual_result_id,
  MAX(CASE WHEN is_current = 0 THEN meeting_id END) AS old_meeting_id,
  MAX(CASE WHEN is_current = 0 THEN meeting_date END) AS old_meeting_date,
  MAX(CASE WHEN is_current = 0 THEN meeting_name END) AS old_meeting_name,
  MAX(CASE WHEN is_current = 0 THEN total_hundredths END) AS old_total_hundredths,
  MAX(CASE WHEN is_current = 0 THEN minutes END) AS old_minutes,
  MAX(CASE WHEN is_current = 0 THEN seconds END) AS old_seconds,
  MAX(CASE WHEN is_current = 0 THEN hundredths END) AS old_hundredths
FROM RankedResults
WHERE rn = 1
GROUP BY swimmer_id, event_type_id, pool_type_id
HAVING MAX(is_current) = 1;
