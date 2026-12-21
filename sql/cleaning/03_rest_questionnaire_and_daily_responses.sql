-- 4.3 REST: Questionnaire and Daily Responses
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- Load the questionnaire: fields are separated by ';', every column comes in as STRING
LOAD DATA OVERWRITE athlete_health_data.rest_questionnaire_raw (
  age STRING,
  height_cm STRING,
  weight_kg STRING,
  sensor_placement STRING,
  uses_nicotine STRING,
  uses_contraceptives STRING,
  asbq_long_naps STRING,          -- I take afternoon naps lasting two or more hours
  asbq_stimulants STRING,         -- I use stimulants when I train/compete
  asbq_late_exercise STRING,      -- I exercise late at night (after 7pm)
  asbq_alcohol STRING,            -- I consume alcohol within 4 hours of going to bed
  asbq_bedtime_varies STRING,     -- I go to bed at different times each night
  asbq_thirsty STRING,            -- I go to bed feeling thirsty
  asbq_sore_muscles STRING,       -- I go to bed with sore muscles
  asbq_screens STRING,            -- I use light-emitting technology in the hour before bed
  asbq_worry_sport STRING,        -- I worry about my sporting performance in bed
  asbq_worry_other STRING,        -- I worry about issues not related to my sport in bed
  asbq_sleeping_pills STRING,     -- I use sleeping pills/tablets
  asbq_bathroom STRING,           -- I wake to go to the bathroom more than once per night
  asbq_snoring STRING,            -- I wake myself/my partner with my snoring
  asbq_twitching STRING,          -- I wake myself/my partner with muscle twitching
  asbq_waketime_varies STRING,    -- I get up at different times each morning
  asbq_home_environment STRING,   -- At home, I sleep in a less than ideal environment
  asbq_foreign_env STRING,        -- I sleep in foreign environments (e.g. hotel rooms)
  asbq_travel STRING,             -- Travel gets in the way of a consistent sleep routine
  uses_sleep_medication STRING,
  comments STRING,
  athlete_id STRING
)
FROM FILES (
  format = 'CSV',
  uris = ['gs://ba777_health_data/REST/initial_questionnaire.csv'],
  field_delimiter = ';',
  skip_leading_rows = 1
);

-- Check:
SELECT COUNT(*) AS rows_loaded,
       COUNTIF(athlete_id IS NULL OR athlete_id = '') AS rows_without_id
FROM athlete_health_data.rest_questionnaire_raw;

-- 4.3.2 Load `daily_responses` and number the rows in file order
-- Load daily responses: every column as STRING, normal ',' delimiter
LOAD DATA OVERWRITE athlete_health_data.rest_daily_load (
  sleep_onset STRING,
  sleep_offset STRING,
  total_sleep_time STRING,
  sleep_intervals STRING,
  longest_interval_start STRING,
  longest_interval_end STRING,
  longest_interval_duration STRING,
  sleep_period_mean STRING,
  sleep_period_sd STRING,
  sleep_period_msd STRING,
  id STRING,
  screentime STRING,
  comments STRING,
  energy STRING,
  cola STRING,
  coffee STRING,
  tea STRING,
  espresso STRING,
  caffeine_time STRING,
  sleepquality STRING,
  handgrip_kg STRING,
  matchday STRING,
  fatigue STRING,
  soreness STRING,
  soreness_location_1 STRING,
  soreness_location_2 STRING,
  readiness STRING,
  sleepdura_sr STRING,
  caffeine_mg STRING,
  weekday STRING
)
FROM FILES (
  format = 'CSV',
  uris = ['gs://ba777_health_data/REST/daily_responses.csv'],
  skip_leading_rows = 1
);

-- Number the rows in the order they were loaded (= line order in the file)
CREATE OR REPLACE TABLE athlete_health_data.rest_daily_raw AS
SELECT ROW_NUMBER() OVER () AS file_row, *
FROM athlete_health_data.rest_daily_load;

-- Check that file_row follows the file: if the order were mixed up, these would not be 0
WITH days AS (
  SELECT file_row, id, weekday,
         CASE weekday WHEN 'Friday' THEN 0 WHEN 'Saturday' THEN 1 WHEN 'Sunday' THEN 2
                      WHEN 'Monday' THEN 3 WHEN 'Tuesday' THEN 4 WHEN 'Wednesday' THEN 5
                      WHEN 'Thursday' THEN 6 END AS day_num
  FROM athlete_health_data.rest_daily_raw
)
SELECT
  (SELECT COUNT(*) FROM days) AS rows_loaded,
  (SELECT COUNT(DISTINCT id) FROM days) AS athletes,
  (SELECT COUNT(*) FROM (SELECT id FROM days GROUP BY id
                         HAVING MAX(file_row) - MIN(file_row) + 1 != COUNT(*))) AS athletes_not_together,
  (SELECT COUNT(*) FROM days a
   LEFT JOIN days b ON b.id = a.id AND b.file_row = a.file_row - 1
   WHERE b.file_row IS NULL AND a.day_num != 0) AS athletes_not_starting_friday,
  (SELECT COUNT(*) FROM days a
   JOIN days b ON b.id = a.id AND b.file_row = a.file_row + 1
   WHERE MOD(b.day_num - a.day_num + 7, 7) NOT IN (0, 1)) AS weekday_jumps;

-- 4.3.3 Questionnaire: check the row with no id
-- Anti-join: athletes in the daily data who have NO questionnaire with an id (expected: no rows)
SELECT d.id AS athlete_missing_questionnaire
FROM (SELECT DISTINCT id FROM athlete_health_data.rest_daily_raw) d
LEFT JOIN athlete_health_data.rest_questionnaire_raw q
ON q.athlete_id = d.id
WHERE q.athlete_id IS NULL;

-- 4.3.4 Questionnaire: Yes/No to TRUE/FALSE, ASBQ to 1-5 plus a total, split sensor placement
-- Clean questionnaire: one row per athlete, real types, ASBQ scored 1-5 with a total
CREATE OR REPLACE TABLE athlete_health_data.rest_questionnaire AS
WITH scored AS (
  SELECT
    athlete_id,
    CAST(age AS INT64) AS age,
    CAST(height_cm AS INT64) AS height_cm,
    CAST(weight_kg AS INT64) AS weight_kg,
    IF(sensor_placement LIKE 'Left%', 'Left', 'Right') AS sensor_side,
    sensor_placement NOT LIKE '%NOT dominant%' AS sensor_on_dominant_hand,
    uses_nicotine = 'Yes' AS uses_nicotine,
    uses_contraceptives = 'Yes' AS uses_contraceptives,
    uses_sleep_medication = 'Yes' AS uses_sleep_medication,
    comments AS sleep_medication_note,
    CASE asbq_long_naps WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_long_naps,
    CASE asbq_stimulants WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_stimulants,
    CASE asbq_late_exercise WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_late_exercise,
    CASE asbq_alcohol WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_alcohol,
    CASE asbq_bedtime_varies WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_bedtime_varies,
    CASE asbq_thirsty WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_thirsty,
    CASE asbq_sore_muscles WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_sore_muscles,
    CASE asbq_screens WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_screens,
    CASE asbq_worry_sport WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_worry_sport,
    CASE asbq_worry_other WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_worry_other,
    CASE asbq_sleeping_pills WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_sleeping_pills,
    CASE asbq_bathroom WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_bathroom,
    CASE asbq_snoring WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_snoring,
    CASE asbq_twitching WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_twitching,
    CASE asbq_waketime_varies WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_waketime_varies,
    CASE asbq_home_environment WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_home_environment,
    CASE asbq_foreign_env WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_foreign_env,
    CASE asbq_travel WHEN 'Never' THEN 1 WHEN 'Rarely' THEN 2 WHEN 'Sometimes' THEN 3 WHEN 'Frequently' THEN 4 WHEN 'Always' THEN 5 END AS asbq_travel
  FROM athlete_health_data.rest_questionnaire_raw
  WHERE athlete_id IS NOT NULL AND athlete_id != ''   -- drop the row with no id (checked in 4.3.3)
)
SELECT *,
       asbq_long_naps + asbq_stimulants + asbq_late_exercise
       + asbq_alcohol + asbq_bedtime_varies + asbq_thirsty
       + asbq_sore_muscles + asbq_screens + asbq_worry_sport
       + asbq_worry_other + asbq_sleeping_pills + asbq_bathroom
       + asbq_snoring + asbq_twitching + asbq_waketime_varies
       + asbq_home_environment + asbq_foreign_env + asbq_travel AS asbq_total   -- 18 (best) to 90 (worst)
FROM scored;

-- Check: 21 athletes, no ASBQ answer left unscored (a NULL total would mean an unexpected answer)
SELECT COUNT(*) AS athletes,                          -- expected 21
       COUNTIF(asbq_total IS NULL) AS unscored_rows,       -- expected 0
       MIN(asbq_total) AS min_total,
       MAX(asbq_total) AS max_total,
       COUNTIF(sensor_on_dominant_hand) AS sensor_on_dominant_hand   -- expected 6
FROM athlete_health_data.rest_questionnaire;

-- 4.3.5 Daily responses: remove the duplicate row and the repeated / mis-dated forms
-- Keep a row only if the NEXT line for the same athlete is not the same weekday
CREATE OR REPLACE TABLE athlete_health_data.rest_daily_dedup AS
SELECT r.*
FROM athlete_health_data.rest_daily_raw r
LEFT JOIN athlete_health_data.rest_daily_raw nxt
ON  nxt.id = r.id
AND nxt.file_row = r.file_row + 1
AND nxt.weekday = r.weekday
WHERE nxt.file_row IS NULL;

-- Check: rows before/after, and the exact duplicate (DISTINCT ignores file_row, so it merges the 2 identical rows)
SELECT
  (SELECT COUNT(*) FROM athlete_health_data.rest_daily_raw) AS rows_before,                 -- expected 370
  (SELECT COUNT(*) FROM (SELECT DISTINCT * EXCEPT (file_row)
                         FROM athlete_health_data.rest_daily_raw)) AS rows_without_exact_duplicate,   -- expected 369
  (SELECT COUNT(*) FROM athlete_health_data.rest_daily_dedup) AS rows_after;

-- 4.3.6 Daily responses: build `night_index`, fix types and rename columns
-- night_index = number of the athlete's forms at or before this one (in file order)
CREATE OR REPLACE TABLE athlete_health_data.rest_daily_indexed AS
WITH idx AS (
  SELECT a.file_row, COUNT(*) AS night_index
  FROM athlete_health_data.rest_daily_dedup a
  JOIN athlete_health_data.rest_daily_dedup b
  ON b.id = a.id AND b.file_row <= a.file_row
  GROUP BY a.file_row
)
SELECT
  d.id AS athlete_id,
  idx.night_index,
  d.weekday,
  d.file_row,
  SAFE_CAST(d.sleep_onset AS TIME) AS sleep_onset,
  SAFE_CAST(d.sleep_offset AS TIME) AS sleep_offset,
  SAFE_CAST(d.total_sleep_time AS FLOAT64) AS device_sleep_min,
  SAFE_CAST(d.sleep_intervals AS INT64) AS sleep_intervals,
  SAFE_CAST(d.longest_interval_duration AS FLOAT64) AS longest_interval_min,
  SAFE_CAST(d.sleepquality AS FLOAT64) AS sleep_quality,
  SAFE_CAST(d.sleepdura_sr AS FLOAT64) AS self_report_sleep_hr,
  d.* EXCEPT (id, weekday, file_row, sleep_onset, sleep_offset, total_sleep_time,
              sleep_intervals, longest_interval_duration, sleepquality, sleepdura_sr)
FROM athlete_health_data.rest_daily_dedup d
JOIN idx ON idx.file_row = d.file_row;

-- Check: every athlete has 17 nights, and night 1 = Friday, night 2 = Saturday ... for everyone
SELECT COUNT(DISTINCT athlete_id) AS athletes,   -- expected 21
       MAX(night_index) AS max_night,                -- expected 17
       COUNTIF(weekday != ['Friday','Saturday','Sunday','Monday','Tuesday','Wednesday','Thursday']
                          [OFFSET(MOD(night_index - 1, 7))]) AS weekday_mismatches   -- expected 0
FROM athlete_health_data.rest_daily_indexed;

-- 4.3.7 Daily responses: flag nights with no device data and likely non-wear nights
-- Flag nights with no watch data and nights where the watch was probably not worn
CREATE OR REPLACE TABLE athlete_health_data.rest_daily_flagged AS
SELECT *,
       device_sleep_min IS NULL AS flag_no_device_data,
       COALESCE(device_sleep_min < 180 AND self_report_sleep_hr BETWEEN 4 AND 10, FALSE) AS flag_likely_non_wear
FROM athlete_health_data.rest_daily_indexed;

-- Check: how many nights are flagged, and how the average changes without non-wear nights
SELECT COUNT(*) AS nights,                          -- expected 357
       COUNTIF(flag_no_device_data) AS no_device_nights,          -- expected 37
       COUNTIF(flag_likely_non_wear) AS likely_non_wear_nights,    -- expected 17
       ROUND(AVG(device_sleep_min)) AS avg_sleep_all,           -- about 474
       ROUND(AVG(IF(flag_likely_non_wear, NULL, device_sleep_min))) AS avg_sleep_without_non_wear   -- about 497
FROM athlete_health_data.rest_daily_flagged;

-- 4.3.8 Daily responses: sleep times across midnight, daytime sleep flag, hours to minutes
-- Final REST nightly table: durations across midnight, bedtime on a 24+ hour scale, self-report in minutes
CREATE OR REPLACE TABLE athlete_health_data.rest_daily AS
WITH timed AS (
  SELECT *,
         TIME_DIFF(sleep_offset, sleep_onset, MINUTE)
           + IF(sleep_offset < sleep_onset, 1440, 0) AS time_in_bed_min,      -- add 24 h if the night crosses midnight
         EXTRACT(HOUR FROM sleep_onset) + EXTRACT(MINUTE FROM sleep_onset) / 60
           + IF(EXTRACT(HOUR FROM sleep_onset) < 12, 24, 0) AS bedtime_hr,    -- 00:30 -> 24.5
         ROUND(self_report_sleep_hr * 60) AS self_report_sleep_min,
         COALESCE(EXTRACT(HOUR FROM sleep_onset) BETWEEN 6 AND 17, FALSE) AS flag_daytime_sleep
  FROM athlete_health_data.rest_daily_flagged
)
SELECT *,
       NOT flag_no_device_data AND NOT flag_likely_non_wear AND NOT flag_daytime_sleep AS is_valid_night
FROM timed;

-- Check: the midnight fix leaves no negative durations, and sleep is never longer than time in bed
SELECT COUNTIF(TIME_DIFF(sleep_offset, sleep_onset, MINUTE) < 0) AS negative_before_fix,
       COUNTIF(time_in_bed_min < 0) AS negative_after_fix,                -- expected 0
       COUNTIF(device_sleep_min > time_in_bed_min) AS sleep_longer_than_bed,   -- expected 0
       COUNTIF(flag_daytime_sleep) AS daytime_sleep_nights,                -- expected 3
       COUNTIF(is_valid_night) AS valid_nights,                          -- expected 302
       ROUND(AVG(IF(is_valid_night, bedtime_hr, NULL)), 2) AS avg_bedtime_hr,     -- about 23.28 = 23:17
       ROUND(AVG(IF(is_valid_night, device_sleep_min, NULL))) AS avg_device_sleep_min,
       ROUND(AVG(IF(is_valid_night, self_report_sleep_min, NULL))) AS avg_self_report_min
FROM athlete_health_data.rest_daily;
