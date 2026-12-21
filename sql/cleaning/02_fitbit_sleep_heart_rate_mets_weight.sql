-- 4.2 Fitbit: Sleep, Heart Rate, METs and Weight
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.sleepday_dedup` AS
SELECT DISTINCT Id, SleepDay, TotalSleepRecords, TotalMinutesAsleep, TotalTimeInBed
FROM `YOUR_PROJECT_ID.athlete_health_data.sleepDay_merged`;

SELECT
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.sleepDay_merged`) AS rows_before,
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.sleepday_dedup`) AS rows_after;

-- 4.2.2 Parse sleep dates and flag days with more than one sleep session
-- The source's TotalSleepRecords gives the number of sessions for that participant-day.
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned` AS
SELECT Id, SAFE.PARSE_DATE('%m/%d/%Y', SPLIT(SleepDay,' ')[OFFSET(0)]) AS sleep_date,
       TotalSleepRecords, TotalMinutesAsleep, TotalTimeInBed,
       ROUND(TotalMinutesAsleep/60.0,2) AS sleep_hours,
       ROUND(SAFE_DIVIDE(TotalMinutesAsleep,TotalTimeInBed)*100,2) AS sleep_efficiency,
       CASE WHEN TotalSleepRecords>1 THEN 'Additional sessions recorded' ELSE 'One session' END AS sleep_flag
FROM `YOUR_PROJECT_ID.athlete_health_data.sleepday_dedup`;

SELECT COUNT(*) AS rows_cleaned, COUNT(DISTINCT Id) AS participants
FROM `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned`;

-- 4.2.2 Parse sleep dates and flag days with more than one sleep session
SELECT TotalSleepRecords, COUNT(*) AS participant_days, COUNT(DISTINCT Id) AS participants,
SUM(GREATEST(TotalSleepRecords-1,0)) AS additional_sessions
FROM `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned`
GROUP BY TotalSleepRecords ORDER BY TotalSleepRecords;

-- 4.2.3 Inspect raw minuteSleep codes and timestamps
SELECT value AS sleep_code, COUNT(*) AS records, COUNT(DISTINCT Id) AS participants
FROM `YOUR_PROJECT_ID.athlete_health_data.minuteSleep_merged` GROUP BY value ORDER BY value;

-- 4.2.4 Clean and decode minuteSleep
## Clean and decode minuteSleep
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.minutesleep_cleaned` AS
WITH parsed AS (
 SELECT Id, logId,
 TIMESTAMP_TRUNC(SAFE.PARSE_TIMESTAMP('%m/%d/%Y %I:%M:%S %p',date), MINUTE) AS sleep_minute,
 value AS sleep_code
 FROM `YOUR_PROJECT_ID.athlete_health_data.minuteSleep_merged`
)
SELECT Id, logId, sleep_minute, sleep_code,
CASE sleep_code WHEN 1 THEN 'asleep' WHEN 2 THEN 'restless'
WHEN 3 THEN 'awake' ELSE 'unknown' END AS sleep_state
FROM parsed WHERE sleep_minute IS NOT NULL
QUALIFY ROW_NUMBER() OVER(PARTITION BY Id,logId,sleep_minute ORDER BY sleep_code)=1;

-- 4.2.4 Clean and decode minuteSleep
## Validate cleaned minuteSleep
SELECT COUNT(*) AS cleaned_records, COUNT(DISTINCT Id) AS participants,
COUNTIF(sleep_minute IS NULL) AS missing_timestamps,
COUNTIF(sleep_code NOT IN (1,2,3)) AS invalid_sleep_codes,
COUNT(*)-COUNT(DISTINCT TO_JSON_STRING(STRUCT(Id,logId,sleep_minute))) AS duplicate_minutes
FROM `YOUR_PROJECT_ID.athlete_health_data.minutesleep_cleaned`;

-- 4.2.5 Rebuild sleep duration by sleep log
##Rebuild sleep duration by sleep log
CREATE OR REPLACE TABLE
  `YOUR_PROJECT_ID.athlete_health_data.nightly_sleep_rebuilt` AS

SELECT
  Id,
  logId,
  DATE(MIN(sleep_minute)) AS sleep_start_date,
  DATE(MAX(sleep_minute)) AS sleep_end_date,
  DATE(MAX(sleep_minute)) AS sleep_date,
  COUNTIF(sleep_code = 1) AS minutes_asleep,
  COUNTIF(sleep_code = 2) AS minutes_restless,
  COUNTIF(sleep_code = 3) AS minutes_awake,
  COUNT(*) AS recorded_minutes

FROM `YOUR_PROJECT_ID.athlete_health_data.minutesleep_cleaned`

GROUP BY Id, logId;

-- 4.2.6 Rank sleep sessions to identify main sleep vs. additional sessions
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.sleep_sessions_ranked` AS
WITH ranked AS (
  SELECT
    Id,
    logId,
    sleep_start_date,
    sleep_end_date,
    minutes_asleep,
    recorded_minutes,
    ROW_NUMBER() OVER (
      PARTITION BY Id, sleep_end_date
      ORDER BY minutes_asleep DESC, recorded_minutes DESC, logId
    ) AS session_rank
  FROM `YOUR_PROJECT_ID.athlete_health_data.nightly_sleep_rebuilt`
)
SELECT
  *,
  CASE
    WHEN session_rank = 1 THEN 'Main Sleep'
    ELSE 'Additional Session'
  END AS sleep_type
FROM ranked;

SELECT COUNT(*) AS total_ranked_sessions, COUNT(DISTINCT Id) AS participants
FROM `YOUR_PROJECT_ID.athlete_health_data.sleep_sessions_ranked`;

-- 4.2.6 Rank sleep sessions to identify main sleep vs. additional sessions
SELECT
  sleep_type,
  COUNT(*) AS total_sessions,
  COUNT(DISTINCT Id) AS participants
FROM `YOUR_PROJECT_ID.athlete_health_data.sleep_sessions_ranked`
GROUP BY sleep_type
ORDER BY sleep_type;

-- 4.2.7 Compare rebuilt sleep with sleepDay
##Compare rebuilt sleep with sleepDay
WITH rebuilt AS (
  SELECT
    Id,
    sleep_start_date,
    sleep_end_date,
    minutes_asleep
  FROM `YOUR_PROJECT_ID.athlete_health_data.nightly_sleep_rebuilt`
),

aligned AS (
  SELECT
    'Start Date' AS date_method,
    Id,
    sleep_start_date AS sleep_date,
    SUM(minutes_asleep) AS rebuilt_minutes_asleep
  FROM rebuilt
  GROUP BY Id, sleep_date

  UNION ALL

  SELECT
    'End Date' AS date_method,
    Id,
    sleep_end_date AS sleep_date,
    SUM(minutes_asleep) AS rebuilt_minutes_asleep
  FROM rebuilt
  GROUP BY Id, sleep_date
)

SELECT
  a.date_method,
  COUNT(*) AS matched_days,
  COUNT(DISTINCT s.Id) AS participants,
  COUNTIF(
    a.rebuilt_minutes_asleep = s.TotalMinutesAsleep
  ) AS exact_matches,
  COUNTIF(
    a.rebuilt_minutes_asleep != s.TotalMinutesAsleep
  ) AS mismatched_days,
  ROUND(
    AVG(ABS(a.rebuilt_minutes_asleep - s.TotalMinutesAsleep)), 2
  ) AS avg_absolute_difference

FROM `YOUR_PROJECT_ID.athlete_health_data.sleepday_cleaned` s
JOIN aligned a
  USING (Id, sleep_date)

GROUP BY a.date_method
ORDER BY exact_matches DESC;

-- 4.2.8 Clean heart rate readings to minute granularity
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.heartrate_cleaned` AS
WITH p AS (
  SELECT Id, SAFE.PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', Time) AS heart_datetime,
    Value AS heart_rate_bpm
  FROM `YOUR_PROJECT_ID.athlete_health_data.heartrate_seconds_merged`
)
SELECT Id, DATETIME_TRUNC(heart_datetime, MINUTE) AS heart_minute,
  ROUND(AVG(heart_rate_bpm), 2) AS avg_heart_rate_bpm,
  COUNTIF(heart_rate_bpm < 40 OR heart_rate_bpm > 200) AS flagged_readings,
  COUNTIF(heart_rate_bpm < 40 OR heart_rate_bpm > 200) > 0 AS has_implausible_reading
FROM p WHERE heart_datetime IS NOT NULL
GROUP BY Id, heart_minute;

SELECT
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.heartrate_seconds_merged`) AS rows_before_seconds,
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.heartrate_cleaned`) AS rows_after_minutes;

-- 4.2.8 Clean heart rate readings to minute granularity
## Validate heart rate coverage and flagged readings
SELECT COUNT(*) AS cleaned_minutes, COUNT(DISTINCT Id) AS participants,
COUNTIF(heart_minute IS NULL) AS missing_timestamps,
COUNTIF(has_implausible_reading) AS flagged_minutes,
SUM(flagged_readings) AS flagged_readings,
ROUND(AVG(avg_heart_rate_bpm),2) AS avg_heart_rate_bpm
FROM `YOUR_PROJECT_ID.athlete_health_data.heartrate_cleaned`;

-- 4.2.9 Clean METs (divide by 10 and convert zero to NULL)
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.minutemets_cleaned` AS
SELECT Id, SAFE.PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', ActivityMinute) AS activity_minute,
  NULLIF(METs / 10.0, 0) AS mets
FROM `YOUR_PROJECT_ID.athlete_health_data.minuteMETsNarrow_merged`;

SELECT
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.minuteMETsNarrow_merged`) AS rows_before,
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.minutemets_cleaned`) AS rows_after;

-- 4.2.9 Clean METs (divide by 10 and convert zero to NULL)
## Validate METs
SELECT COUNT(*) AS cleaned_records, COUNT(DISTINCT Id) AS participants,
COUNTIF(activity_minute IS NULL) AS missing_timestamps,
COUNTIF(mets IS NULL) AS missing_mets,
ROUND(MIN(mets),2) AS min_mets, ROUND(MAX(mets),2) AS max_mets,
ROUND(AVG(mets),2) AS avg_mets
FROM `YOUR_PROJECT_ID.athlete_health_data.minutemets_cleaned`;

-- 4.2.10 Clean weightLogInfo for descriptive use
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.weightlog_cleaned` AS
SELECT Id, SAFE.PARSE_DATETIME('%m/%d/%Y %I:%M:%S %p', Date) AS weight_datetime,
  WeightKg, BMI, IsManualReport, LogId
FROM `YOUR_PROJECT_ID.athlete_health_data.weightLogInfo_merged`;

SELECT
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.weightLogInfo_merged`) AS rows_before,
  (SELECT COUNT(*) FROM `YOUR_PROJECT_ID.athlete_health_data.weightlog_cleaned`) AS rows_after;

-- 4.2.10 Clean weightLogInfo for descriptive use
## Summarize weightLogInfo coverage
SELECT COUNT(*) AS total_weight_records,COUNT(DISTINCT Id) AS participants,
COUNTIF(WeightKg IS NULL) AS missing_weight,
ROUND(AVG(WeightKg),2) AS avg_weight_kg,
ROUND(MIN(WeightKg),2) AS min_weight_kg,
ROUND(MAX(WeightKg),2) AS max_weight_kg,
ROUND(AVG(BMI),2) AS avg_bmi
FROM `YOUR_PROJECT_ID.athlete_health_data.weightlog_cleaned`;
