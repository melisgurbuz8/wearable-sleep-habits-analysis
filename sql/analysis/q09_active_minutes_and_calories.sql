-- Q9 Active minutes, calories and sleep for Fitbit users
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- match activity day to the sleep ending next morning
WITH matched_days AS (
  SELECT a.id,
    a.fairly_active_minutes + a.very_active_minutes AS active_minutes,
    a.calories,
    s.TotalMinutesAsleep AS sleep_minutes,
    100 * SAFE_DIVIDE(s.TotalMinutesAsleep, s.TotalTimeInBed)
      AS sleep_efficiency
  FROM `YOUR_PROJECT_ID.athlete_health_data.fb_daily` AS a
  JOIN `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned` AS s
    ON a.id = s.Id
    AND DATE_ADD(a.activity_date, INTERVAL 1 DAY) = s.sleep_date
  WHERE a.fairly_active_minutes >= 0
    AND a.very_active_minutes >= 0
    AND a.calories > 0
    AND COALESCE(a.flag_low_calories, FALSE) = FALSE
    AND COALESCE(a.flag_implausible_activity, FALSE) = FALSE
    AND s.TotalMinutesAsleep > 0
    AND s.TotalTimeInBed >= s.TotalMinutesAsleep),

--user's usual values across matched days
user_averages AS (
  SELECT id,
    AVG(active_minutes) AS usual_active_minutes,
    AVG(calories) AS usual_calories,
    AVG(sleep_minutes) AS usual_sleep_minutes,
    AVG(sleep_efficiency) AS usual_sleep_efficiency
  FROM matched_days
  GROUP BY id
  HAVING COUNT(*) >= 2),

--group each day and calculate the sleep difference
labeled_days AS (
  SELECT d.id,
    CASE
      WHEN d.active_minutes > u.usual_active_minutes THEN 'Above usual'
      ELSE 'At or below usual'
    END AS activity_group,
    CASE
      WHEN d.calories > u.usual_calories THEN 'Above usual'
      ELSE 'At or below usual'
    END AS calorie_group,
    d.sleep_minutes - u.usual_sleep_minutes AS sleep_minutes_difference,
    d.sleep_efficiency - u.usual_sleep_efficiency AS efficiency_difference
  FROM matched_days AS d
  JOIN user_averages AS u
    ON d.id = u.id),

--average for each group.
user_results AS (
  SELECT id,
    activity_group,
    calorie_group,
    COUNT(*) AS nights,
    AVG(sleep_minutes_difference) AS avg_sleep_minutes_difference,
    AVG(efficiency_difference) AS avg_efficiency_difference
  FROM labeled_days
  GROUP BY id, activity_group, calorie_group)

SELECT activity_group,
  calorie_group,
  COUNT(*) AS users,
  SUM(nights) AS nights,
  ROUND(AVG(avg_sleep_minutes_difference), 2) AS sleep_minutes_vs_usual,
  ROUND(AVG(avg_efficiency_difference), 2) AS sleep_efficiency_vs_usual_pp
FROM user_results
GROUP BY activity_group, calorie_group
ORDER BY activity_group, calorie_group;
