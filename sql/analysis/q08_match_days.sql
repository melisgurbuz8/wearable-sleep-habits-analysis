-- Q8 Sleep around match days
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

--match-day labels and how many rows
SELECT
  COALESCE(NULLIF(LOWER(TRIM(matchday)), ''), '(blank or null)')
    AS matchday_value,
  COUNT(*) AS total_rows,
  COUNTIF(is_valid_night = TRUE) AS valid_nights,
  COUNTIF(
    is_valid_night = TRUE
    AND device_sleep_min > 0
  ) AS nights_with_sleep_duration,
  COUNTIF(
    is_valid_night = TRUE
    AND athlete_id IS NOT NULL
    AND device_sleep_min > 0
    AND SAFE_CAST(sleep_quality AS FLOAT64) IS NOT NULL
  ) AS nights_used_by_comparison
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
GROUP BY matchday_value
ORDER BY total_rows DESC;

-- Q8.2 Within-athlete comparison of MD and MD-1 sleep
--label record as match day or non-match day
WITH sleep_records AS (
  SELECT
    athlete_id,
    LOWER(TRIM(matchday)) AS day_type,
    device_sleep_min AS sleep_minutes,
    SAFE_CAST(sleep_quality AS FLOAT64) AS sleep_rating
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night = TRUE
    AND athlete_id IS NOT NULL
    AND device_sleep_min > 0
    AND LOWER(TRIM(matchday)) IN ('md', 'md-1')),

--calculate each athlete's average sleep
athlete_averages AS (
  SELECT
    athlete_id,
    COUNTIF(day_type = 'md') AS match_nights,
    COUNTIF(day_type = 'md-1') AS pre_match_nights,
    AVG(CASE WHEN day_type = 'md' THEN sleep_minutes END)
      AS match_sleep_minutes,
    AVG(CASE WHEN day_type = 'md-1' THEN sleep_minutes END)
      AS pre_match_sleep_minutes,
    AVG(CASE WHEN day_type = 'md' THEN sleep_rating END)
      AS match_sleep_rating,
    AVG(CASE WHEN day_type = 'md-1' THEN sleep_rating END)
      AS pre_match_sleep_rating
  FROM sleep_records
  WHERE sleep_rating IS NOT NULL
  GROUP BY athlete_id)

--keep athletes with both day types and average their differences
SELECT
  COUNT(*) AS athletes_compared,
  COALESCE(SUM(match_nights), 0) AS match_nights,
  COALESCE(SUM(pre_match_nights), 0) AS pre_match_nights,
  ROUND(AVG(match_sleep_minutes), 2) AS avg_match_sleep_minutes,
  ROUND(AVG(pre_match_sleep_minutes), 2) AS avg_pre_match_sleep_minutes,
  ROUND(AVG(match_sleep_minutes - pre_match_sleep_minutes), 2)
    AS sleep_minutes_difference,
  ROUND(AVG(match_sleep_rating), 2) AS avg_match_sleep_rating,
  ROUND(AVG(pre_match_sleep_rating), 2) AS avg_pre_match_sleep_rating,
  ROUND(AVG(match_sleep_rating - pre_match_sleep_rating), 2)
    AS sleep_rating_difference
FROM athlete_averages
WHERE match_nights > 0
  AND pre_match_nights > 0;
