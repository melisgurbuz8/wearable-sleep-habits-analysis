-- Q4 Sleep quality, measured sleep and morning readiness
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- Q4.1 Morning readiness after lower- and higher-rated nights, within athlete and sleep-duration range
--sleep and readiness records for athlete
WITH clean_nights AS (
  SELECT
    athlete_id,
    FLOOR(device_sleep_min / 30.0) * 30 AS sleep_range,
    SAFE_CAST(sleep_quality AS FLOAT64) AS sleep_rating,
    SAFE_CAST(readiness AS FLOAT64) AS morning_readiness
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night = TRUE
    AND athlete_id IS NOT NULL
    AND night_index IS NOT NULL
    AND device_sleep_min > 0),

-- athlete's average sleep rate
usual_ratings AS (
  SELECT
    athlete_id,
    AVG(sleep_rating) AS usual_rating
  FROM clean_nights
  GROUP BY athlete_id),

--lower and higher-rated nights in each sleep range.
readiness_by_range AS (
  SELECT
    n.athlete_id,
    n.sleep_range,
    COUNT(*) AS nights_used,
    AVG(CASE
      WHEN n.sleep_rating < u.usual_rating THEN n.morning_readiness
    END) AS readiness_after_lower_rating,
    AVG(CASE
      WHEN n.sleep_rating > u.usual_rating THEN n.morning_readiness
    END) AS readiness_after_higher_rating
  FROM clean_nights AS n
  JOIN usual_ratings AS u
    ON n.athlete_id = u.athlete_id
  WHERE n.morning_readiness IS NOT NULL
    AND n.sleep_rating <> u.usual_rating
  GROUP BY n.athlete_id, n.sleep_range),

--one average difference for each athlete.
athlete_results AS (
  SELECT
    athlete_id,
    SUM(nights_used) AS nights_used,
    AVG(readiness_after_lower_rating - readiness_after_higher_rating)
      AS readiness_difference
  FROM readiness_by_range
  WHERE readiness_after_lower_rating IS NOT NULL
    AND readiness_after_higher_rating IS NOT NULL
  GROUP BY athlete_id)

--results across athletes
SELECT
  COUNT(*) AS athletes_compared,
  COALESCE(SUM(nights_used), 0) AS nights_compared,
  ROUND(AVG(readiness_difference), 2) AS avg_readiness_difference
FROM athlete_results;
