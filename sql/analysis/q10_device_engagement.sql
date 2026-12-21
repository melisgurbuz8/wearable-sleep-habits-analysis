-- Q10 Device engagement: who wears the tracker to bed, and do they keep wearing it?
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- One row per study week: how many users wore the device, and how many of those worn days had a tracked night
WITH days AS (
  SELECT
    id,
    activity_date,
    is_valid_day,
    logged_sleep_minutes >= 180 AS sleep_tracked,
    DIV(DATE_DIFF(activity_date, DATE '2016-03-12', DAY), 7) + 1 AS study_week
  FROM `YOUR_PROJECT_ID.athlete_health_data.fb_daily`
  WHERE NOT is_partial_day
    AND activity_date >= DATE '2016-03-12'
)
SELECT
  study_week,
  MIN(activity_date) AS week_start,
  COUNT(DISTINCT activity_date) AS days_in_week,
  COUNT(DISTINCT IF(is_valid_day, id, NULL)) AS active_users,
  ROUND(SAFE_DIVIDE(COUNTIF(is_valid_day),
                    COUNT(DISTINCT IF(is_valid_day, id, NULL))), 1) AS avg_wear_days_per_active_user,
  COUNT(DISTINCT IF(is_valid_day AND sleep_tracked, id, NULL)) AS users_tracking_sleep,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(is_valid_day AND sleep_tracked),
                          COUNTIF(is_valid_day)), 1) AS pct_worn_days_with_tracked_night
FROM days
GROUP BY study_week
ORDER BY study_week;

-- Q10.2 User segments by sleep-tracking habit
-- Segment users by how often they wear the device to bed, then compare engagement and activity
WITH study_days AS (
  SELECT COUNT(DISTINCT activity_date) AS total_study_days
  FROM `YOUR_PROJECT_ID.athlete_health_data.fb_daily`
  WHERE NOT is_partial_day
    AND activity_date >= DATE '2016-03-12'
),
user_days AS (
  SELECT
    id,
    COUNTIF(is_valid_day) AS wear_days,
    COUNTIF(is_valid_day AND logged_sleep_minutes >= 180) AS tracked_nights,
    AVG(IF(is_valid_day, total_steps, NULL)) AS avg_steps,
    AVG(IF(is_valid_day, very_active_minutes + fairly_active_minutes, NULL)) AS avg_active_minutes
  FROM `YOUR_PROJECT_ID.athlete_health_data.fb_daily`
  WHERE NOT is_partial_day
    AND activity_date >= DATE '2016-03-12'
  GROUP BY id
  HAVING COUNTIF(is_valid_day) > 0
),
segmented AS (
  SELECT
    u.*,
    SAFE_DIVIDE(u.wear_days, s.total_study_days) AS wear_rate,
    SAFE_DIVIDE(u.tracked_nights, u.wear_days) AS sleep_tracking_rate,
    CASE
      WHEN u.tracked_nights = 0 THEN 'Day-only wearers'
      WHEN SAFE_DIVIDE(u.tracked_nights, u.wear_days) < 0.5 THEN 'Occasional sleep trackers'
      ELSE 'Regular sleep trackers'
    END AS user_segment
  FROM user_days u
  CROSS JOIN study_days s
)
SELECT
  user_segment,
  COUNT(*) AS users,
  ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_users,
  ROUND(AVG(wear_days), 1) AS avg_wear_days,
  ROUND(100 * AVG(wear_rate), 1) AS avg_wear_rate_pct,
  ROUND(100 * AVG(sleep_tracking_rate), 1) AS avg_pct_nights_tracked,
  ROUND(AVG(avg_steps)) AS avg_daily_steps,
  ROUND(AVG(avg_active_minutes), 1) AS avg_daily_active_minutes
FROM segmented
GROUP BY user_segment
ORDER BY
  CASE user_segment
    WHEN 'Regular sleep trackers' THEN 1
    WHEN 'Occasional sleep trackers' THEN 2
    ELSE 3
  END;

-- Q10.3 Within-user change in sleep tracking over time
-- Compare each user's sleep-tracking rate in the first vs. second half of their own worn days
WITH ordered AS (
  SELECT
    id,
    activity_date,
    logged_sleep_minutes >= 180 AS sleep_tracked,
    NTILE(2) OVER (PARTITION BY id ORDER BY activity_date) AS half
  FROM `YOUR_PROJECT_ID.athlete_health_data.fb_daily`
  WHERE is_valid_day
    AND NOT is_partial_day
    AND activity_date >= DATE '2016-03-12'
),
per_user AS (
  SELECT
    id,
    COUNT(*) AS wear_days,
    AVG(IF(half = 1, IF(sleep_tracked, 1, 0), NULL)) AS first_half_rate,
    AVG(IF(half = 2, IF(sleep_tracked, 1, 0), NULL)) AS second_half_rate
  FROM ordered
  GROUP BY id
  HAVING COUNT(*) >= 10
     AND COUNTIF(sleep_tracked) > 0
)
SELECT
  COUNT(*) AS users_compared,
  ROUND(100 * AVG(first_half_rate), 1) AS avg_pct_tracked_first_half,
  ROUND(100 * AVG(second_half_rate), 1) AS avg_pct_tracked_second_half,
  ROUND(100 * AVG(second_half_rate - first_half_rate), 1) AS change_pct_points,
  COUNTIF(second_half_rate < first_half_rate) AS users_tracking_less,
  COUNTIF(second_half_rate > first_half_rate) AS users_tracking_more,
  COUNTIF(second_half_rate = first_half_rate) AS users_no_change
FROM per_user;
