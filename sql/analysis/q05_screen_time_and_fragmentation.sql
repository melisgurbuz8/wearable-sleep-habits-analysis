-- Q5 Screen time and sleep fragmentation
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

SELECT screentime_cleaned AS screen_time_category,

  COUNT(*) AS total_records,
  COUNT(DISTINCT athlete_id) AS athletes,
  COUNTIF(is_valid_night) AS valid_nights,
  COUNTIF(is_valid_night AND sleep_intervals IS NOT NULL) AS nights_with_sleep_intervals,
  COUNTIF(is_valid_night AND longest_interval_min IS NOT NULL) AS nights_with_longest_interval,
  ROUND(
    AVG(IF(is_valid_night, sleep_intervals, NULL)), 2) AS avg_sleep_intervals,
  ROUND(
    AVG(IF(is_valid_night, longest_interval_min, NULL)), 2) AS avg_longest_interval_min
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily` AS d
  JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily_screentime_cleaned` AS s USING (athlete_id, night_index)
GROUP BY screentime_cleaned
ORDER BY total_records DESC;

-- Q5.2 Within-athlete comparison of screen time and sleep fragmentation
WITH athlete_comparison AS (SELECT athlete_id,
    AVG(IF(screentime_cleaned = 'Medium', sleep_intervals, NULL)) AS medium_intervals,
    AVG(IF(screentime_cleaned = 'Long', sleep_intervals, NULL)) AS long_intervals,
    AVG(IF(screentime_cleaned = 'Medium', longest_interval_min, NULL)) AS medium_longest_min,
    AVG(IF(screentime_cleaned = 'Long', longest_interval_min, NULL)) AS long_longest_min
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily` AS d
  JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily_screentime_cleaned` AS s USING (athlete_id, night_index)
  WHERE is_valid_night AND screentime_cleaned IN ('Medium', 'Long')
  GROUP BY athlete_id
  HAVING COUNTIF(screentime_cleaned = 'Medium') > 0
     AND COUNTIF(screentime_cleaned = 'Long') > 0)
SELECT
  COUNT(*) AS athletes_with_both_categories,
  ROUND(AVG(medium_intervals), 2) AS avg_medium_sleep_intervals,
  ROUND(AVG(long_intervals), 2) AS avg_long_sleep_intervals,
  ROUND(AVG(long_intervals - medium_intervals), 2) AS change_in_sleep_intervals,
  ROUND(AVG(medium_longest_min), 2) AS avg_medium_longest_min,
  ROUND(AVG(long_longest_min), 2) AS avg_long_longest_min,
  ROUND(AVG(long_longest_min - medium_longest_min), 2) AS change_in_longest_interval_min
FROM athlete_comparison;

-- Q5.3 Consistency of within-athlete differences
WITH athlete_comparison AS (
  SELECT athlete_id,
    AVG(IF(screentime_cleaned = 'Medium', sleep_intervals, NULL)) AS medium_intervals,
    AVG(IF(screentime_cleaned = 'Long', sleep_intervals, NULL)) AS long_intervals,
    AVG(IF(screentime_cleaned = 'Medium', longest_interval_min, NULL)) AS medium_longest_min,
    AVG(IF(screentime_cleaned = 'Long', longest_interval_min, NULL)) AS long_longest_min
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily` AS d
  JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_daily_screentime_cleaned` AS s USING (athlete_id, night_index)
  WHERE is_valid_night AND screentime_cleaned IN ('Medium', 'Long')
  GROUP BY athlete_id
  HAVING COUNTIF(screentime_cleaned = 'Medium') > 0 AND COUNTIF(screentime_cleaned = 'Long') > 0)
SELECT
  COUNT(*) AS total_athletes,
  COUNTIF(long_intervals > medium_intervals) AS athletes_more_fragmentation,
  COUNTIF(long_intervals < medium_intervals) AS athletes_less_fragmentation,
  COUNTIF(long_intervals = medium_intervals) AS athletes_same_fragmentation,
  COUNTIF(long_longest_min < medium_longest_min) AS athletes_shorter_uninterrupted_sleep,
  COUNTIF(long_longest_min > medium_longest_min) AS athletes_longer_uninterrupted_sleep
FROM athlete_comparison;
