-- 4.1 Fitbit: Daily Activity
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

# Stack export 1 (p1_ tables) and export 2 for daily/hourly/minute activity and sleep
# 4/12/2016 is in both exports; export 1 only has part of that day, so its 4/12 rows are dropped
# (Heart rate and METs are cleaned separately in Section 4.2 to avoid duplicate tables)

CREATE OR REPLACE TABLE athlete_health_data.stack_dailyActivity AS
SELECT 'P1' AS source_period, * FROM athlete_health_data.p1_dailyActivity_merged WHERE NOT STARTS_WITH(ActivityDate, '4/12/2016')
UNION ALL SELECT 'P2', * FROM athlete_health_data.dailyActivity_merged;

CREATE OR REPLACE TABLE athlete_health_data.stack_hourlySteps AS
SELECT 'P1' AS source_period, * FROM athlete_health_data.p1_hourlySteps_merged WHERE NOT STARTS_WITH(ActivityHour, '4/12/2016')
UNION ALL SELECT 'P2', * FROM athlete_health_data.hourlySteps_merged;

CREATE OR REPLACE TABLE athlete_health_data.stack_hourlyCalories AS
SELECT 'P1' AS source_period, * FROM athlete_health_data.p1_hourlyCalories_merged WHERE NOT STARTS_WITH(ActivityHour, '4/12/2016')
UNION ALL SELECT 'P2', * FROM athlete_health_data.hourlyCalories_merged;

CREATE OR REPLACE TABLE athlete_health_data.stack_minuteIntensities AS
SELECT 'P1' AS source_period, * FROM athlete_health_data.p1_minuteIntensitiesNarrow_merged WHERE NOT STARTS_WITH(ActivityMinute, '4/12/2016')
UNION ALL SELECT 'P2', * FROM athlete_health_data.minuteIntensitiesNarrow_merged;

CREATE OR REPLACE TABLE athlete_health_data.stack_minuteSleep AS
SELECT 'P1' AS source_period, * FROM athlete_health_data.p1_minuteSleep_merged WHERE NOT STARTS_WITH(`date`, '4/12/2016')
UNION ALL SELECT 'P2', * FROM athlete_health_data.minuteSleep_merged;

# Check: rows before (export 1 + export 2) vs after stacking
SELECT 'dailyActivity' AS table_name,
       (SELECT COUNT(*) FROM athlete_health_data.p1_dailyActivity_merged) + (SELECT COUNT(*) FROM athlete_health_data.dailyActivity_merged) AS rows_before,
       (SELECT COUNT(*) FROM athlete_health_data.stack_dailyActivity) AS rows_after
UNION ALL SELECT 'hourlySteps',
       (SELECT COUNT(*) FROM athlete_health_data.p1_hourlySteps_merged) + (SELECT COUNT(*) FROM athlete_health_data.hourlySteps_merged),
       (SELECT COUNT(*) FROM athlete_health_data.stack_hourlySteps)
UNION ALL SELECT 'minuteSleep',
       (SELECT COUNT(*) FROM athlete_health_data.p1_minuteSleep_merged) + (SELECT COUNT(*) FROM athlete_health_data.minuteSleep_merged),
       (SELECT COUNT(*) FROM athlete_health_data.stack_minuteSleep);

-- 4.1.2 Convert text dates to DATE/DATETIME and rename columns
# Convert 'M/D/YYYY h:mm:ss AM/PM' text into DATE/DATETIME, keep Id as INT64, and rename columns to snake_case

CREATE OR REPLACE TABLE athlete_health_data.fb_daily AS
SELECT source_period,
       CAST(Id AS INT64)                     AS id,
       PARSE_DATE('%m/%d/%Y', ActivityDate)  AS activity_date,
       TotalSteps                            AS total_steps,
       TotalDistance                         AS total_distance,
       TrackerDistance                       AS tracker_distance,
       VeryActiveMinutes                     AS very_active_minutes,
       FairlyActiveMinutes                   AS fairly_active_minutes,
       LightlyActiveMinutes                  AS lightly_active_minutes,
       SedentaryMinutes                      AS sedentary_minutes,
       Calories                              AS calories,
       FALSE                                 AS is_rebuilt
FROM athlete_health_data.stack_dailyActivity;

CREATE OR REPLACE TABLE athlete_health_data.fb_hourly_steps AS
SELECT source_period, CAST(Id AS INT64) AS id, PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', ActivityHour) AS activity_hour, StepTotal AS steps
FROM athlete_health_data.stack_hourlySteps;

CREATE OR REPLACE TABLE athlete_health_data.fb_hourly_calories AS
SELECT source_period, CAST(Id AS INT64) AS id, PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', ActivityHour) AS activity_hour, Calories AS calories
FROM athlete_health_data.stack_hourlyCalories;

CREATE OR REPLACE TABLE athlete_health_data.fb_minute_intensities AS
SELECT source_period, CAST(Id AS INT64) AS id, PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', ActivityMinute) AS activity_minute, Intensity AS intensity
FROM athlete_health_data.stack_minuteIntensities;

CREATE OR REPLACE TABLE athlete_health_data.fb_minute_sleep AS
SELECT source_period, CAST(Id AS INT64) AS id, PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', `date`) AS sleep_ts, value AS sleep_value, logId AS log_id
FROM athlete_health_data.stack_minuteSleep;

# Check: column names and types after conversion
SELECT column_name, data_type
FROM athlete_health_data.INFORMATION_SCHEMA.COLUMNS
WHERE table_name = 'fb_daily'
ORDER BY ordinal_position;

-- 4.1.3 Rebuild missing export 1 days from hourly and minute data
# Code for rebuilding export 1 daily rows that are missing (most users only have daily rows from 4/1)
# Steps and calories come from the hourly tables; activity minutes come from minute intensities
# Minutes inside a sleep log are left out of sedentary, matching how Fitbit counts it (see 4.1.6)
# Only full days (24 hours recorded) are rebuilt

INSERT INTO athlete_health_data.fb_daily
  (source_period, id, activity_date, total_steps, calories,
   very_active_minutes, fairly_active_minutes, lightly_active_minutes, sedentary_minutes, is_rebuilt)
WITH steps AS (
  SELECT id, DATE(activity_hour) AS activity_date, SUM(steps) AS total_steps, COUNT(*) AS hours
  FROM athlete_health_data.fb_hourly_steps GROUP BY id, activity_date
),
cals AS (
  SELECT id, DATE(activity_hour) AS activity_date, SUM(calories) AS calories
  FROM athlete_health_data.fb_hourly_calories GROUP BY id, activity_date
),
asleep AS (
  SELECT DISTINCT id, DATETIME_TRUNC(sleep_ts, MINUTE) AS minute_ts
  FROM athlete_health_data.fb_minute_sleep
),
mins AS (
  SELECT m.id, DATE(m.activity_minute) AS activity_date,
         COUNTIF(m.intensity = 3) AS very_active,
         COUNTIF(m.intensity = 2) AS fairly_active,
         COUNTIF(m.intensity = 1) AS lightly_active,
         COUNTIF(m.intensity = 0 AND s.minute_ts IS NULL) AS sedentary
  FROM athlete_health_data.fb_minute_intensities m
  LEFT JOIN asleep s ON s.id = m.id AND s.minute_ts = m.activity_minute
  GROUP BY m.id, activity_date
)
SELECT 'P1', st.id, st.activity_date, st.total_steps, c.calories,
       mi.very_active, mi.fairly_active, mi.lightly_active, mi.sedentary, TRUE
FROM steps st
JOIN cals c  ON c.id = st.id  AND c.activity_date = st.activity_date
JOIN mins mi ON mi.id = st.id AND mi.activity_date = st.activity_date
WHERE st.activity_date < '2016-04-12'
  AND st.hours = 24
  AND NOT EXISTS (SELECT 1 FROM athlete_health_data.fb_daily d
                  WHERE d.id = st.id AND d.activity_date = st.activity_date);

# Check: export 1 user-days that were original vs rebuilt
SELECT is_rebuilt, COUNT(*) AS user_days, COUNT(DISTINCT id) AS users
FROM athlete_health_data.fb_daily
WHERE source_period = 'P1'
GROUP BY is_rebuilt;

-- 4.1.4 Flag non-wear days
# Flag non-wear days (0 steps or 1,440 sedentary minutes) and partial export boundary days (4/12, 5/12)
# Days are flagged, not deleted; use WHERE is_valid_day for averages

ALTER TABLE athlete_health_data.fb_daily
  ADD COLUMN IF NOT EXISTS is_valid_day BOOL,
  ADD COLUMN IF NOT EXISTS is_partial_day BOOL;

UPDATE athlete_health_data.fb_daily
SET is_valid_day   = NOT (total_steps = 0 OR sedentary_minutes >= 1440),
    is_partial_day = activity_date IN (DATE '2016-04-12', DATE '2016-05-12')
WHERE TRUE;

# Check: non-wear days, partial days, and how averages change once non-wear days are excluded
SELECT COUNT(*)                                       AS total_days,
       COUNTIF(NOT is_valid_day)                      AS non_wear_days,
       COUNTIF(is_partial_day)                        AS partial_boundary_days,
       ROUND(AVG(total_steps))                        AS avg_steps_all_days,
       ROUND(AVG(IF(is_valid_day, total_steps, NULL))) AS avg_steps_valid_days
FROM athlete_health_data.fb_daily;

-- 4.1.5 Set Calories = 0 to NULL and flag implausible values
# Code for turning impossible 0-calorie days into NULL and flagging suspicious values
# Thresholds (1,000 kcal, 240 active minutes) are team decisions; change them if needed

ALTER TABLE athlete_health_data.fb_daily
  ADD COLUMN IF NOT EXISTS flag_low_calories BOOL,
  ADD COLUMN IF NOT EXISTS flag_implausible_activity BOOL;

UPDATE athlete_health_data.fb_daily SET calories = NULL WHERE calories = 0;

UPDATE athlete_health_data.fb_daily
SET flag_low_calories         = IFNULL(calories < 1000, FALSE),
    flag_implausible_activity = (fairly_active_minutes > 240 OR very_active_minutes > 240)
WHERE TRUE;

# Check: counts after cleaning
SELECT COUNTIF(calories IS NULL)       AS calories_set_to_null,
       COUNTIF(flag_low_calories)      AS low_calorie_days,
       COUNTIF(flag_implausible_activity) AS implausible_activity_days,
       MAX(fairly_active_minutes)      AS max_fairly_active_minutes
FROM athlete_health_data.fb_daily;

-- 4.1.6 Check how sleep is counted in sedentary minutes
# Code for adding logged sleep minutes and a sleep-aware sedentary column
# Finding: Fitbit already leaves logged sleep OUT of SedentaryMinutes, so we should NOT subtract it again
# Problem: on days with no sleep log, SedentaryMinutes still includes the night's sleep
# Fix: sedentary_awake_minutes is only filled on days with a sleep log; use it for sedentary-vs-sleep analysis

ALTER TABLE athlete_health_data.fb_daily
  ADD COLUMN IF NOT EXISTS logged_sleep_minutes INT64,
  ADD COLUMN IF NOT EXISTS sedentary_awake_minutes INT64;

UPDATE athlete_health_data.fb_daily d
SET logged_sleep_minutes = s.sleep_minutes
FROM (
  SELECT id, DATE(minute_ts) AS activity_date, COUNT(*) AS sleep_minutes
  FROM (SELECT DISTINCT id, DATETIME_TRUNC(sleep_ts, MINUTE) AS minute_ts
        FROM athlete_health_data.fb_minute_sleep)
  GROUP BY id, activity_date
) s
WHERE d.id = s.id AND d.activity_date = s.activity_date;

UPDATE athlete_health_data.fb_daily SET logged_sleep_minutes = 0 WHERE logged_sleep_minutes IS NULL;

UPDATE athlete_health_data.fb_daily
SET sedentary_awake_minutes = IF(logged_sleep_minutes > 0, sedentary_minutes, NULL)
WHERE TRUE;

# Check: on sleep-log days, the minutes missing from the 1,440-minute day ≈ logged sleep (proves it's already excluded)
SELECT IF(logged_sleep_minutes > 0, 'Has sleep log', 'No sleep log') AS day_type,
       COUNT(*) AS valid_days,
       ROUND(AVG(sedentary_minutes)) AS avg_sedentary_minutes,
       ROUND(AVG(1440 - (very_active_minutes + fairly_active_minutes + lightly_active_minutes + sedentary_minutes))) AS avg_minutes_missing_from_day,
       ROUND(AVG(logged_sleep_minutes)) AS avg_logged_sleep_minutes
FROM athlete_health_data.fb_daily
WHERE is_valid_day
GROUP BY day_type;

-- 4.1.7 Confirm dailyCalories, dailySteps and dailyIntensities duplicate dailyActivity
# Code for proving the three daily summary tables repeat dailyActivity exactly, so we don't use them

SELECT 'dailyCalories' AS table_name, COUNT(*) AS rows_compared,
       COUNTIF(c.Calories != a.Calories) AS mismatches
FROM athlete_health_data.dailyCalories_merged c
JOIN athlete_health_data.dailyActivity_merged a ON a.Id = c.Id AND a.ActivityDate = c.ActivityDay
UNION ALL
SELECT 'dailySteps', COUNT(*), COUNTIF(s.StepTotal != a.TotalSteps)
FROM athlete_health_data.dailySteps_merged s
JOIN athlete_health_data.dailyActivity_merged a ON a.Id = s.Id AND a.ActivityDate = s.ActivityDay
UNION ALL
SELECT 'dailyIntensities', COUNT(*),
       COUNTIF(i.SedentaryMinutes != a.SedentaryMinutes OR i.LightlyActiveMinutes != a.LightlyActiveMinutes
            OR i.FairlyActiveMinutes != a.FairlyActiveMinutes OR i.VeryActiveMinutes != a.VeryActiveMinutes)
FROM athlete_health_data.dailyIntensities_merged i
JOIN athlete_health_data.dailyActivity_merged a ON a.Id = i.Id AND a.ActivityDate = i.ActivityDay;
