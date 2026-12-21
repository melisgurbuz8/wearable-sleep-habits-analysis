-- Q1 Athlete bedtime and wake time
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

WITH nights AS (
  SELECT athlete_id,
         bedtime_hr,
         bedtime_hr + time_in_bed_min / 60 AS waketime_hr,
         time_in_bed_min,
         device_sleep_min,
         SAFE_DIVIDE(device_sleep_min, time_in_bed_min) AS sleep_efficiency
  FROM athlete_health_data.rest_daily
  WHERE is_valid_night
)
SELECT COUNT(DISTINCT athlete_id) AS athletes,
       COUNT(*) AS nights,
       ROUND(AVG(bedtime_hr), 2) AS avg_bedtime_hr,
       FORMAT_TIME('%H:%M', TIME_ADD(TIME '00:00:00',
         INTERVAL MOD(CAST(ROUND(AVG(bedtime_hr) * 60) AS INT64), 1440) MINUTE)) AS avg_bedtime_clock,
       ROUND(AVG(waketime_hr), 2) AS avg_waketime_hr,
       FORMAT_TIME('%H:%M', TIME_ADD(TIME '00:00:00',
         INTERVAL MOD(CAST(ROUND(AVG(waketime_hr) * 60) AS INT64), 1440) MINUTE)) AS avg_waketime_clock,
       ROUND(AVG(time_in_bed_min)) AS avg_time_in_bed_min,
       ROUND(AVG(device_sleep_min)) AS avg_sleep_min,
       ROUND(100 * AVG(sleep_efficiency), 1) AS sleep_efficiency_pct,
       ROUND(100 * COUNTIF(bedtime_hr >= 24) / COUNT(*), 1) AS pct_bedtime_after_midnight,
       ROUND(100 * COUNTIF(waketime_hr >= 32) / COUNT(*), 1) AS pct_wake_after_8am
FROM nights;
