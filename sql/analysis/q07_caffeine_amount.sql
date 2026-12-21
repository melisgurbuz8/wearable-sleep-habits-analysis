-- Q7 Caffeine amount, timing and athlete sleep
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

SELECT
  NULLIF(TRIM(caffeine_time), '') AS caffeine_timing,
  COUNT(*) AS total_records,
  COUNT(DISTINCT athlete_id) AS athletes,
  COUNTIF(is_valid_night) AS valid_nights,
  COUNTIF(is_valid_night AND SAFE_CAST(caffeine_mg AS FLOAT64) IS NOT NULL) AS nights_with_caffeine_data,
  ROUND(AVG(IF(is_valid_night, SAFE_CAST(caffeine_mg AS FLOAT64), NULL)), 2) AS avg_caffeine_mg,
  ROUND(AVG(IF(is_valid_night, device_sleep_min / 60.0, NULL)), 2) AS avg_sleep_hours,
  ROUND(AVG(IF(is_valid_night, sleep_quality, NULL)), 2) AS avg_sleep_quality
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
GROUP BY caffeine_timing
ORDER BY total_records DESC;

-- Q7.2 Higher vs. lower caffeine than each athlete's usual intake
WITH caffeine_data AS (
  SELECT
    athlete_id,
    night_index,
    SAFE_CAST(caffeine_mg AS FLOAT64) AS caffeine_mg,
    device_sleep_min,
    sleep_quality
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
    AND SAFE_CAST(caffeine_mg AS FLOAT64) > 0
    AND device_sleep_min IS NOT NULL
    AND sleep_quality IS NOT NULL
),
athlete_baseline AS (
  SELECT
    athlete_id,
    AVG(caffeine_mg) AS personal_avg_caffeine_mg
  FROM caffeine_data
  GROUP BY athlete_id
),
categorized_nights AS (
  SELECT
    c.*,
    CASE
      WHEN c.caffeine_mg > b.personal_avg_caffeine_mg
        THEN 'Higher-than-usual'
      WHEN c.caffeine_mg < b.personal_avg_caffeine_mg
        THEN 'Lower-than-usual'
      ELSE 'At personal average'
    END AS caffeine_category
  FROM caffeine_data c
  JOIN athlete_baseline b
    ON c.athlete_id = b.athlete_id
)
SELECT
  caffeine_category,
  COUNT(*) AS valid_nights,
  COUNT(DISTINCT athlete_id) AS athletes,
  ROUND(AVG(caffeine_mg), 2) AS avg_caffeine_mg,
  ROUND(AVG(device_sleep_min / 60.0), 2) AS avg_sleep_hours,
  ROUND(AVG(sleep_quality), 2) AS avg_sleep_quality
FROM categorized_nights
GROUP BY caffeine_category
ORDER BY
  CASE caffeine_category
    WHEN 'Lower-than-usual' THEN 1
    WHEN 'At personal average' THEN 2
    WHEN 'Higher-than-usual' THEN 3
  END;

-- Q7.3 Within-athlete comparison of caffeine and sleep
WITH caffeine_data AS (
  SELECT
    athlete_id,
    SAFE_CAST(caffeine_mg AS FLOAT64) AS caffeine_mg,
    device_sleep_min,
    sleep_quality
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
    AND SAFE_CAST(caffeine_mg AS FLOAT64) > 0
    AND device_sleep_min IS NOT NULL
    AND sleep_quality IS NOT NULL),
athlete_baseline AS (
  SELECT
    athlete_id,
    AVG(caffeine_mg) AS personal_avg_caffeine_mg
  FROM caffeine_data
  GROUP BY athlete_id),
categorized_nights AS (
  SELECT
    c.athlete_id,
    c.caffeine_mg,
    c.device_sleep_min,
    c.sleep_quality,
    CASE
      WHEN c.caffeine_mg > b.personal_avg_caffeine_mg
        THEN 'Higher'
      WHEN c.caffeine_mg < b.personal_avg_caffeine_mg
        THEN 'Lower'
      ELSE 'Average'
    END AS caffeine_category
  FROM caffeine_data c
  JOIN athlete_baseline b
    ON c.athlete_id = b.athlete_id),
athlete_comparison AS (
  SELECT
    athlete_id,
    COUNTIF(caffeine_category = 'Higher') AS higher_nights,
    COUNTIF(caffeine_category = 'Lower') AS lower_nights,
    AVG(IF(caffeine_category = 'Higher', device_sleep_min, NULL)) AS higher_sleep_min,
    AVG(IF(caffeine_category = 'Lower', device_sleep_min, NULL)) AS lower_sleep_min,
    AVG(IF(caffeine_category = 'Higher', sleep_quality, NULL)) AS higher_quality,
    AVG(IF(caffeine_category = 'Lower', sleep_quality, NULL)) AS lower_quality
  FROM categorized_nights
  GROUP BY athlete_id
  HAVING COUNTIF(caffeine_category = 'Higher') > 0
     AND COUNTIF(caffeine_category = 'Lower') > 0)
SELECT
  COUNT(*) AS athletes_with_both_categories,
  ROUND(AVG(higher_sleep_min / 60.0), 2) AS avg_higher_sleep_hours,
  ROUND(AVG(lower_sleep_min / 60.0), 2) AS avg_lower_sleep_hours,
  ROUND(AVG(higher_sleep_min - lower_sleep_min), 2) AS sleep_difference_minutes,
  ROUND(AVG(higher_quality), 2) AS avg_higher_sleep_quality,
  ROUND(AVG(lower_quality), 2) AS avg_lower_sleep_quality,
  ROUND(AVG(higher_quality - lower_quality), 2) AS sleep_quality_difference,
  COUNTIF(higher_sleep_min < lower_sleep_min) AS athletes_shorter_sleep,
  COUNTIF(higher_sleep_min > lower_sleep_min) AS athletes_longer_sleep,
  COUNTIF(higher_quality < lower_quality) AS athletes_lower_quality,
  COUNTIF(higher_quality > lower_quality) AS athletes_higher_quality
FROM athlete_comparison;

-- Q7.4 Caffeine timing within similar caffeine doses
WITH caffeine_nights AS (
  SELECT
    athlete_id,
    caffeine_time,
    SAFE_CAST(caffeine_mg AS FLOAT64) AS caffeine_mg,
    device_sleep_min / 60.0 AS sleep_hours,
    sleep_quality
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
    AND caffeine_time IN ('Morning', 'Afternoon', 'Evening')
    AND SAFE_CAST(caffeine_mg AS FLOAT64) > 0
    AND device_sleep_min IS NOT NULL
    AND sleep_quality IS NOT NULL),
categorized AS (
  SELECT
    *,
    CASE
      WHEN caffeine_mg < 100 THEN 'Under 100 mg'
      WHEN caffeine_mg < 200 THEN '100-199 mg'
      ELSE '200+ mg'
    END AS caffeine_dose_group
  FROM caffeine_nights)
SELECT caffeine_dose_group, caffeine_time,
  COUNT(*) AS valid_nights,
  COUNT(DISTINCT athlete_id) AS athletes,
  ROUND(AVG(caffeine_mg), 2) AS avg_caffeine_mg,
  ROUND(AVG(sleep_hours), 2) AS avg_sleep_hours,
  ROUND(AVG(sleep_quality), 2) AS avg_sleep_quality
FROM categorized
GROUP BY caffeine_dose_group, caffeine_time
ORDER BY
  CASE caffeine_dose_group
    WHEN 'Under 100 mg' THEN 1
    WHEN '100-199 mg' THEN 2
    ELSE 3
  END,
  CASE caffeine_time
    WHEN 'Morning' THEN 1
    WHEN 'Afternoon' THEN 2
    WHEN 'Evening' THEN 3
  END;
