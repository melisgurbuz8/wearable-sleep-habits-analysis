-- Q2 Caffeine timing and athlete sleep
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- Q2.1: check caffeine_time against caffeine_mg, the drink counts, and whether the form was answered
WITH caf AS (
  SELECT caffeine_time,
         sleep_quality,
         SAFE_CAST(caffeine_mg AS FLOAT64) AS caffeine_mg,
         50  * COALESCE(SAFE_CAST(cola AS FLOAT64), 0)
       + 80  * COALESCE(SAFE_CAST(REPLACE(coffee, '4 or more', '4') AS FLOAT64), 0)
       + 44  * COALESCE(SAFE_CAST(tea AS FLOAT64), 0)
       + 125 * COALESCE(SAFE_CAST(espresso AS FLOAT64), 0)
       + 160 * COALESCE(SAFE_CAST(energy AS FLOAT64), 0) AS drinks_mg
  FROM athlete_health_data.rest_daily
)
SELECT COALESCE(caffeine_time, '(blank)') AS caffeine_time,
       COUNT(*) AS nights,
       COUNTIF(caffeine_mg > 0) AS nights_with_caffeine_mg,
       COUNTIF(COALESCE(caffeine_mg, 0) != drinks_mg) AS mg_not_matching_drinks,   -- expected 0
       COUNTIF(sleep_quality IS NULL) AS form_not_answered,
       ROUND(AVG(NULLIF(caffeine_mg, 0))) AS avg_mg_when_caffeine
FROM caf
GROUP BY caffeine_time
ORDER BY CASE caffeine_time WHEN 'Morning' THEN 1 WHEN 'Afternoon' THEN 2 WHEN 'Evening' THEN 3 ELSE 4 END;
-- Expected: Morning 108 nights (all > 0 mg, ~143 mg), Afternoon 54 (~195 mg), Evening 35 (~145 mg),
-- (blank) 160 nights with 0 mg, of which 97 did not answer this part of the form

-- Q2.2 Sleep by caffeine timing
-- Q2.2: sleep on valid nights, grouped by when caffeine was taken
SELECT CASE WHEN caffeine_time IS NOT NULL THEN caffeine_time
            WHEN sleep_quality IS NOT NULL THEN 'None'         -- answered the form, no caffeine
            ELSE 'Not answered' END AS caffeine_group,          -- skipped this part of the form
       COUNT(*) AS nights,
       COUNT(DISTINCT athlete_id) AS athletes,
       ROUND(AVG(SAFE_CAST(caffeine_mg AS FLOAT64))) AS avg_caffeine_mg,
       ROUND(AVG(device_sleep_min)) AS avg_sleep_min,
       ROUND(AVG(bedtime_hr), 2) AS avg_bedtime_hr,
       ROUND(100 * AVG(SAFE_DIVIDE(device_sleep_min, time_in_bed_min)), 1) AS sleep_efficiency_pct,
       ROUND(AVG(sleep_quality), 2) AS avg_sleep_quality
FROM athlete_health_data.rest_daily
WHERE is_valid_night
GROUP BY caffeine_group
ORDER BY CASE caffeine_group WHEN 'Morning' THEN 1 WHEN 'Afternoon' THEN 2 WHEN 'Evening' THEN 3
                             WHEN 'None' THEN 4 ELSE 5 END;

-- Q2.3 Within-athlete comparison of evening and morning caffeine
-- Q2.3: within-athlete comparison, only athletes who have both morning and evening caffeine nights
WITH per_athlete AS (
  SELECT athlete_id,
         AVG(IF(caffeine_time = 'Morning', device_sleep_min, NULL)) AS morning_sleep_min,
         AVG(IF(caffeine_time = 'Evening', device_sleep_min, NULL)) AS evening_sleep_min,
         AVG(IF(caffeine_time = 'Morning', sleep_quality, NULL))    AS morning_quality,
         AVG(IF(caffeine_time = 'Evening', sleep_quality, NULL))    AS evening_quality,
         AVG(IF(caffeine_time = 'Morning', bedtime_hr, NULL))       AS morning_bedtime_hr,
         AVG(IF(caffeine_time = 'Evening', bedtime_hr, NULL))       AS evening_bedtime_hr
  FROM athlete_health_data.rest_daily
  WHERE is_valid_night
  GROUP BY athlete_id
  HAVING COUNTIF(caffeine_time = 'Morning') > 0 AND COUNTIF(caffeine_time = 'Evening') > 0
)
SELECT COUNT(*) AS athletes,                                                         -- 11
       ROUND(AVG(evening_sleep_min - morning_sleep_min)) AS avg_sleep_diff_min,      -- evening minus morning
       ROUND(APPROX_QUANTILES(evening_sleep_min - morning_sleep_min, 2)[OFFSET(1)]) AS median_sleep_diff_min,
       COUNTIF(evening_sleep_min < morning_sleep_min) AS athletes_sleeping_less_after_evening,
       ROUND(AVG(evening_quality - morning_quality), 2) AS avg_quality_diff,
       ROUND(60 * AVG(evening_bedtime_hr - morning_bedtime_hr)) AS avg_bedtime_diff_min
FROM per_athlete;
