-- Q3 Do elite athletes sleep longer and more efficiently than general Fitbit users?
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

WITH nights AS (
  SELECT 'REST athletes' AS study, athlete_id AS person_id,
         device_sleep_min AS sleep_min, time_in_bed_min AS window_min
  FROM athlete_health_data.rest_daily
  WHERE is_valid_night
  UNION ALL
  SELECT 'Fitbit users', CAST(Id AS STRING),
         TotalMinutesAsleep, TotalTimeInBed
  FROM athlete_health_data.sleepday_cleaned
  WHERE TotalMinutesAsleep >= 180
),
per_person AS (
  SELECT study, person_id,
         COUNT(*) AS nights,
         AVG(sleep_min) AS sleep_min,
         AVG(window_min) AS window_min,
         AVG(SAFE_DIVIDE(sleep_min, window_min)) AS efficiency
  FROM nights
  GROUP BY study, person_id
  HAVING COUNT(*) >= 5
)
SELECT study,
       COUNT(*) AS people,
       SUM(nights) AS nights,
       ROUND(AVG(sleep_min)) AS avg_sleep_min,
       ROUND(AVG(sleep_min) / 60, 2) AS avg_sleep_hr,
       ROUND(STDDEV(sleep_min)) AS sd_between_people_min,
       ROUND(AVG(window_min - sleep_min)) AS avg_awake_in_window_min,
       ROUND(100 * AVG(efficiency), 1) AS avg_efficiency_pct,
       ROUND(100 * COUNTIF(sleep_min >= 420) / COUNT(*)) AS pct_people_avg_7h_plus
FROM per_person
GROUP BY study
ORDER BY study DESC;
