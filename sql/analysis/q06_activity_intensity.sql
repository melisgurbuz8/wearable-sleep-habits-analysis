-- Q6 Activity intensity and sleep for Fitbit users
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

WITH daily_activity AS (
  SELECT Id,
    DATE(activity_minute) AS activity_date,
    COUNTIF(mets IS NOT NULL) AS recorded_minutes,
    ROUND(AVG(mets), 2) AS avg_daily_mets
  FROM `YOUR_PROJECT_ID.athlete_health_data.minutemets_cleaned`
  WHERE activity_minute IS NOT NULL AND mets IS NOT NULL
  GROUP BY Id, activity_date),activity_sleep AS (
  SELECT
    a.Id,
    a.activity_date,
    a.recorded_minutes,
    a.avg_daily_mets,
    s.sleep_hours,
    s.sleep_efficiency
  FROM daily_activity a
  LEFT JOIN `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned` s
    ON a.Id = s.Id
   AND DATE_ADD(a.activity_date, INTERVAL 1 DAY) = s.sleep_date
  WHERE a.activity_date BETWEEN DATE '2016-04-13' AND DATE '2016-05-11')
SELECT
  COUNT(*) AS activity_days,
  COUNT(DISTINCT Id) AS participants,
  COUNTIF(recorded_minutes >= 1200) AS days_with_1200plus_met_minutes,
  COUNTIF(sleep_hours IS NOT NULL) AS days_matched_to_sleep,
  COUNTIF(recorded_minutes >= 1200 AND sleep_hours IS NOT NULL) AS complete_days_matched_to_sleep,
  ROUND(AVG(recorded_minutes), 1) AS avg_recorded_minutes,
  ROUND(AVG(avg_daily_mets), 2) AS avg_daily_mets,
  ROUND(MIN(avg_daily_mets), 2) AS min_daily_mets,
  ROUND(MAX(avg_daily_mets), 2) AS max_daily_mets,
  ROUND(AVG(IF(recorded_minutes >= 1200, sleep_hours, NULL)), 2) AS avg_next_sleep_hours,
  ROUND(AVG(IF(recorded_minutes >= 1200, sleep_efficiency, NULL)), 2) AS avg_next_sleep_efficiency
FROM activity_sleep;

-- Q6.2 Higher- vs. lower-intensity days, relative to each participant's usual METs
WITH daily_activity AS (
  SELECT Id,
    DATE(activity_minute) AS activity_date,
    COUNT(*) AS recorded_minutes,
    AVG(mets) AS avg_daily_mets
  FROM `YOUR_PROJECT_ID.athlete_health_data.minutemets_cleaned`
  WHERE activity_minute IS NOT NULL AND mets IS NOT NULL
  GROUP BY Id, activity_date
  HAVING COUNT(*) >= 1200),
participant_baseline AS (SELECT Id, AVG(avg_daily_mets) AS personal_avg_mets
  FROM daily_activity
  WHERE activity_date BETWEEN DATE '2016-04-13' AND DATE '2016-05-11'
  GROUP BY Id),
activity_sleep AS (
  SELECT
    a.Id,
    a.activity_date,
    a.avg_daily_mets,
    b.personal_avg_mets,
    s.sleep_hours,
    s.sleep_efficiency,
    CASE
      WHEN a.avg_daily_mets > b.personal_avg_mets
        THEN 'Higher-than-usual'
      WHEN a.avg_daily_mets < b.personal_avg_mets
        THEN 'Lower-than-usual'
      ELSE 'At personal average'
    END AS intensity_category
  FROM daily_activity a
  JOIN participant_baseline b
    ON a.Id = b.Id
  JOIN `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned` s
    ON a.Id = s.Id
   AND DATE_ADD(a.activity_date, INTERVAL 1 DAY) = s.sleep_date
  WHERE a.activity_date BETWEEN
    DATE '2016-04-13' AND DATE '2016-05-11'
    AND s.sleep_hours IS NOT NULL
    AND s.sleep_efficiency IS NOT NULL)
SELECT
  intensity_category,
  COUNT(*) AS matched_nights,
  COUNT(DISTINCT Id) AS participants,
  ROUND(AVG(avg_daily_mets), 2) AS avg_daily_mets,
  ROUND(AVG(sleep_hours), 2) AS avg_sleep_hours,
  ROUND(AVG(sleep_efficiency), 2) AS avg_sleep_efficiency
FROM activity_sleep
GROUP BY intensity_category
ORDER BY
  CASE intensity_category
    WHEN 'Lower-than-usual' THEN 1
    WHEN 'At personal average' THEN 2
    WHEN 'Higher-than-usual' THEN 3
  END;

-- Q6.3 Within-participant differences in sleep duration and efficiency
WITH daily_activity AS (
  SELECT
    Id,
    DATE(activity_minute) AS activity_date,
    AVG(mets) AS avg_daily_mets
  FROM `YOUR_PROJECT_ID.athlete_health_data.minutemets_cleaned`
  WHERE activity_minute IS NOT NULL AND mets IS NOT NULL
  GROUP BY Id, activity_date
  HAVING COUNT(*) >= 1200
),
participant_baseline AS (
  SELECT
    Id,
    AVG(avg_daily_mets) AS personal_avg_mets
  FROM daily_activity
  WHERE activity_date BETWEEN DATE '2016-04-13' AND DATE '2016-05-11'
  GROUP BY Id
),
matched_sleep AS (
  SELECT
    a.Id,
    a.avg_daily_mets,
    s.sleep_hours,
    s.sleep_efficiency,
    CASE
      WHEN a.avg_daily_mets > b.personal_avg_mets
        THEN 'Higher'
      WHEN a.avg_daily_mets < b.personal_avg_mets
        THEN 'Lower'
      ELSE 'Average'
    END AS intensity_category
  FROM daily_activity a
  JOIN participant_baseline b
    ON a.Id = b.Id
  JOIN `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned` s
    ON a.Id = s.Id
   AND DATE_ADD(a.activity_date, INTERVAL 1 DAY) = s.sleep_date
  WHERE a.activity_date BETWEEN
    DATE '2016-04-13' AND DATE '2016-05-11'
    AND s.sleep_hours IS NOT NULL
    AND s.sleep_efficiency IS NOT NULL
),
participant_comparison AS (
  SELECT
    Id,
    COUNTIF(intensity_category = 'Higher') AS higher_nights,
    COUNTIF(intensity_category = 'Lower') AS lower_nights,
    AVG(IF(intensity_category = 'Higher', sleep_hours, NULL)) AS higher_sleep_hours,
    AVG(IF(intensity_category = 'Lower', sleep_hours, NULL)) AS lower_sleep_hours,
    AVG(IF(intensity_category = 'Higher', sleep_efficiency, NULL)) AS higher_efficiency,
    AVG(IF(intensity_category = 'Lower', sleep_efficiency, NULL)) AS lower_efficiency
  FROM matched_sleep
  GROUP BY Id
  HAVING COUNTIF(intensity_category = 'Higher') > 0 AND COUNTIF(intensity_category = 'Lower') > 0
)
SELECT
  COUNT(*) AS participants_with_both_categories,
  ROUND(AVG(higher_sleep_hours), 2) AS avg_higher_sleep_hours,
  ROUND(AVG(lower_sleep_hours), 2) AS avg_lower_sleep_hours,
  ROUND(AVG((higher_sleep_hours - lower_sleep_hours) * 60), 2) AS sleep_duration_difference_minutes,
  ROUND(AVG(higher_efficiency), 2) AS avg_higher_efficiency,
  ROUND(AVG(lower_efficiency), 2) AS avg_lower_efficiency,
  ROUND(AVG(higher_efficiency - lower_efficiency), 2) AS efficiency_difference_pp,
  COUNTIF(higher_sleep_hours > lower_sleep_hours) AS participants_longer_sleep,
  COUNTIF(higher_sleep_hours < lower_sleep_hours) AS participants_shorter_sleep,
  COUNTIF(higher_efficiency > lower_efficiency) AS participants_higher_efficiency,
  COUNTIF(higher_efficiency < lower_efficiency) AS participants_lower_efficiency
FROM participant_comparison;
