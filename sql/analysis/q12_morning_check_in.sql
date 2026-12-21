-- Q12 What should a morning recovery check-in ask?
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- Coverage, range and pooled correlation with device sleep for each morning signal (valid nights only)
WITH nights AS (
  SELECT
    d.athlete_id,
    d.device_sleep_min,
    SAFE_CAST(d.fatigue AS FLOAT64) AS fatigue,
    SAFE_CAST(d.soreness AS FLOAT64) AS soreness,
    SAFE_CAST(d.readiness AS FLOAT64) AS readiness,
    d.sleep_quality,
    h.handgrip_kg_num AS handgrip_kg
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily` d
  LEFT JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily_handgrip_cleaned` h
    ON d.athlete_id = h.athlete_id
   AND d.night_index = h.night_index
  WHERE d.is_valid_night
),
long_format AS (
  SELECT athlete_id, device_sleep_min, 'Fatigue' AS signal, fatigue AS value FROM nights
  UNION ALL SELECT athlete_id, device_sleep_min, 'Soreness', soreness FROM nights
  UNION ALL SELECT athlete_id, device_sleep_min, 'Readiness', readiness FROM nights
  UNION ALL SELECT athlete_id, device_sleep_min, 'Sleep quality', sleep_quality FROM nights
  UNION ALL SELECT athlete_id, device_sleep_min, 'Handgrip (kg)', handgrip_kg FROM nights
)
SELECT
  signal,
  COUNT(value) AS nights_with_value,
  COUNT(DISTINCT IF(value IS NOT NULL, athlete_id, NULL)) AS athletes,
  ROUND(MIN(value), 1) AS min_value,
  ROUND(MAX(value), 1) AS max_value,
  ROUND(AVG(value), 2) AS avg_value,
  ROUND(CORR(value, device_sleep_min), 2) AS pooled_r_with_sleep_min
FROM long_format
GROUP BY signal
ORDER BY
  CASE signal
    WHEN 'Fatigue' THEN 1 WHEN 'Soreness' THEN 2 WHEN 'Readiness' THEN 3
    WHEN 'Sleep quality' THEN 4 ELSE 5
  END;

-- Q12.2 Within-athlete comparison after shorter vs. longer nights
-- For each athlete and signal: average after her shorter-than-usual nights vs. her longer nights
WITH nights AS (
  SELECT
    d.athlete_id,
    d.device_sleep_min,
    SAFE_CAST(d.fatigue AS FLOAT64) AS fatigue,
    SAFE_CAST(d.soreness AS FLOAT64) AS soreness,
    SAFE_CAST(d.readiness AS FLOAT64) AS readiness,
    d.sleep_quality,
    h.handgrip_kg_num AS handgrip_kg
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily` d
  LEFT JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily_handgrip_cleaned` h
    ON d.athlete_id = h.athlete_id
   AND d.night_index = h.night_index
  WHERE d.is_valid_night
),
labeled AS (
  SELECT
    *,
    IF(device_sleep_min < AVG(device_sleep_min) OVER (PARTITION BY athlete_id),
       'Shorter', 'Longer') AS night_type
  FROM nights
),
long_format AS (
  SELECT athlete_id, night_type, 'Fatigue' AS signal, fatigue AS value FROM labeled
  UNION ALL SELECT athlete_id, night_type, 'Soreness', soreness FROM labeled
  UNION ALL SELECT athlete_id, night_type, 'Readiness', readiness FROM labeled
  UNION ALL SELECT athlete_id, night_type, 'Sleep quality', sleep_quality FROM labeled
  UNION ALL SELECT athlete_id, night_type, 'Handgrip (kg)', handgrip_kg FROM labeled
),
per_athlete AS (
  SELECT
    signal,
    athlete_id,
    AVG(IF(night_type = 'Shorter', value, NULL)) AS after_shorter,
    AVG(IF(night_type = 'Longer', value, NULL)) AS after_longer
  FROM long_format
  WHERE value IS NOT NULL
  GROUP BY signal, athlete_id
  HAVING COUNTIF(night_type = 'Shorter') > 0
     AND COUNTIF(night_type = 'Longer') > 0
)
SELECT
  signal,
  COUNT(*) AS athletes_compared,
  ROUND(AVG(after_shorter), 2) AS avg_after_shorter_night,
  ROUND(AVG(after_longer), 2) AS avg_after_longer_night,
  ROUND(AVG(after_shorter - after_longer), 2) AS difference,
  ROUND(100 * AVG(SAFE_DIVIDE(after_shorter - after_longer, after_longer)), 1) AS pct_difference,
  COUNTIF(after_shorter < after_longer) AS athletes_lower_after_shorter,
  COUNTIF(after_shorter > after_longer) AS athletes_higher_after_shorter,
  COUNTIF(after_shorter = after_longer) AS athletes_no_change
FROM per_athlete
GROUP BY signal
ORDER BY ABS(AVG(SAFE_DIVIDE(after_shorter - after_longer, after_longer))) DESC;
