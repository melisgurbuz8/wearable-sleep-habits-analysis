-- 4.5 REST: Actigraphy
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- One row per 30-second epoch; athlete_id is the UUID in the file name (same IDs as the daily survey)
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.rest_actigraphy_cleaned` AS
SELECT
    REGEXP_EXTRACT(filename, r'^([0-9a-f\-]{36})') AS athlete_id,
    row_index,
    DIV(row_index, 2880) + 1 AS night_index,          -- 2,880 epochs = 24 h, counted 14:00 to 14:00
    TIMESTAMP_ADD(TIMESTAMP('2023-01-06 14:00:00'), INTERVAL row_index * 30 SECOND) AS epoch_timestamp,
    weekday,
    time AS clock_time,
    x, y, z,
    LOWER(Sadeh) AS sadeh, LOWER(Oakley) AS oakley, LOWER(LSTM) AS lstm,
    (IF(LOWER(Sadeh) = 's', 1, 0) + IF(LOWER(Oakley) = 's', 1, 0) + IF(LOWER(LSTM) = 's', 1, 0)) >= 2 AS is_sleep_majority,
    LOWER(Sadeh) = 'n' AS is_no_data,
    filename AS original_filename
FROM `YOUR_PROJECT_ID.athlete_health_data.actigraphy_merged`;

-- Check: every actigraphy athlete should match an athlete in the daily survey
SELECT
  COUNT(DISTINCT a.athlete_id) AS actigraphy_athletes,
  COUNT(DISTINCT d.athlete_id) AS matched_to_daily_survey,
  COUNT(*) AS epochs,
  MAX(a.night_index) AS max_night_index,
  ROUND(100 * COUNTIF(a.is_no_data) / COUNT(*), 1) AS pct_epochs_no_data
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_actigraphy_cleaned` AS a
LEFT JOIN (SELECT DISTINCT athlete_id FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`) AS d
  ON a.athlete_id = d.athlete_id;

-- 4.5.2 Summarize actigraphy to one row per athlete-night and compare with the survey
-- One row per athlete-night: actigraphy sleep next to the watch summary and self-reported sleep in rest_daily
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.rest_actigraphy_vs_survey` AS
WITH acti AS (
  SELECT athlete_id, night_index,
         SUM(IF(is_sleep_majority, 0.5, 0)) AS actigraphy_sleep_min,
         SUM(IF(is_no_data, 0.5, 0)) AS no_data_min
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_actigraphy_cleaned`
  GROUP BY athlete_id, night_index
)
SELECT a.athlete_id, a.night_index, a.actigraphy_sleep_min, a.no_data_min,
       d.device_sleep_min, d.self_report_sleep_min,
       a.actigraphy_sleep_min - d.device_sleep_min AS diff_vs_watch_min,
       d.is_valid_night
FROM acti AS a
JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily` AS d
  ON a.athlete_id = d.athlete_id
 AND a.night_index = d.night_index;

-- Alignment check: same night_index vs. one night earlier / later (valid nights with under 1 h of missing data)
WITH acti AS (
  SELECT athlete_id, night_index,
         SUM(IF(is_sleep_majority, 0.5, 0)) AS sleep_min,
         SUM(IF(is_no_data, 0.5, 0)) AS no_data_min
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_actigraphy_cleaned`
  GROUP BY athlete_id, night_index
)
SELECT shift AS actigraphy_night_offset,
       COUNT(*) AS nights,
       COUNT(DISTINCT a.athlete_id) AS athletes,
       ROUND(CORR(a.sleep_min, d.device_sleep_min), 2) AS r_with_watch_summary,
       ROUND(CORR(a.sleep_min, d.self_report_sleep_min), 2) AS r_with_self_report,
       ROUND(AVG(a.sleep_min - d.device_sleep_min), 1) AS avg_diff_vs_watch_min
FROM acti AS a
CROSS JOIN UNNEST([-1, 0, 1]) AS shift
JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily` AS d
  ON a.athlete_id = d.athlete_id
 AND a.night_index = d.night_index + shift
WHERE d.is_valid_night AND a.no_data_min < 60
GROUP BY shift
ORDER BY shift;
