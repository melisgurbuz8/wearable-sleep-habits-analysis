-- 4.6 Combining Fitbit and REST
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- Side-by-side nightly sleep for both studies, built only from cleaned tables (never pooled into one average)
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.combined_sleep_analysis` AS
WITH fitbit AS (
  SELECT 'Fitbit' AS study_name,
         CAST(Id AS STRING) AS participant_id,
         sleep_date AS wake_up_date,
         CAST(NULL AS INT64) AS night_index,
         CAST(TotalMinutesAsleep AS FLOAT64) AS sleep_minutes
  FROM `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned`
  WHERE TotalMinutesAsleep > 0
),
rest AS (
  SELECT 'REST', athlete_id, CAST(NULL AS DATE), night_index, device_sleep_min
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
),
both_studies AS (
  SELECT * FROM fitbit
  UNION ALL
  SELECT * FROM rest
)
SELECT *,
       AVG(sleep_minutes) OVER (PARTITION BY study_name) AS study_avg_sleep,
       (sleep_minutes - AVG(sleep_minutes) OVER (PARTITION BY study_name))
         / NULLIF(STDDEV(sleep_minutes) OVER (PARTITION BY study_name), 0) AS study_z_score
FROM both_studies;

SELECT study_name,
       COUNT(DISTINCT participant_id) AS participants,
       COUNT(*) AS nights,
       ROUND(AVG(sleep_minutes)) AS avg_sleep_min,
       ROUND(MIN(study_z_score), 2) AS min_z,
       ROUND(MAX(study_z_score), 2) AS max_z
FROM `YOUR_PROJECT_ID.athlete_health_data.combined_sleep_analysis`
GROUP BY study_name
ORDER BY study_name;
