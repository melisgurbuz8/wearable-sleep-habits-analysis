-- 4.4 REST: Lifestyle and Survey Fields
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.rest_daily_caffeine_cleaned` AS
SELECT
    athlete_id,
    night_index,
    COALESCE(CAST(CAST(NULLIF(cola, '') AS FLOAT64) AS INT64), 0) AS cola_count,
    COALESCE(CAST(CAST(REPLACE(NULLIF(coffee, ''), '4 or more', '4') AS FLOAT64) AS INT64), 0) AS coffee_count,
    COALESCE(CAST(CAST(NULLIF(tea, '') AS FLOAT64) AS INT64), 0) AS tea_count,
    COALESCE(CAST(CAST(NULLIF(espresso, '') AS FLOAT64) AS INT64), 0) AS espresso_count,
    COALESCE(CAST(CAST(NULLIF(energy, '') AS FLOAT64) AS INT64), 0) AS energy_count,
    CAST(CAST(NULLIF(caffeine_mg, '') AS FLOAT64) AS INT64) AS reported_caffeine_mg,
    (
        50 * COALESCE(CAST(CAST(NULLIF(cola, '') AS FLOAT64) AS INT64), 0) +
        80 * COALESCE(CAST(CAST(REPLACE(NULLIF(coffee, ''), '4 or more', '4') AS FLOAT64) AS INT64), 0) +
        44 * COALESCE(CAST(CAST(NULLIF(tea, '') AS FLOAT64) AS INT64), 0) +
        125 * COALESCE(CAST(CAST(NULLIF(espresso, '') AS FLOAT64) AS INT64), 0) +
        160 * COALESCE(CAST(CAST(NULLIF(energy, '') AS FLOAT64) AS INT64), 0)
    ) AS calculated_caffeine_mg
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`;

SELECT
  COUNT(*) AS rows_cleaned,
  COUNTIF(calculated_caffeine_mg > 0) AS nights_with_caffeine,
  ROUND(AVG(calculated_caffeine_mg), 1) AS avg_caffeine_mg
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily_caffeine_cleaned`;

-- 4.4.2 Convert `handgrip_kg` from text with comma decimals to a number, and matchday labels (MD-3 … MD+1) to days from the match
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.rest_daily_handgrip_cleaned` AS
SELECT
    athlete_id,
    night_index,
    handgrip_kg AS raw_handgrip,
    SAFE_CAST(REPLACE(NULLIF(TRIM(handgrip_kg), ''), ',', '.') AS FLOAT64) AS handgrip_kg_num,
    matchday AS raw_matchday,
    CASE
        WHEN NULLIF(TRIM(matchday), '') IS NULL THEN NULL
        WHEN TRIM(matchday) = 'MD' THEN 0
        ELSE SAFE_CAST(REGEXP_EXTRACT(matchday, r'-?\d+') AS INT64)
    END AS days_from_match
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`;

SELECT
  COUNT(*) AS rows_cleaned,
  COUNTIF(handgrip_kg_num IS NOT NULL) AS valid_handgrip_rows,
  COUNTIF(days_from_match IS NOT NULL) AS valid_matchday_rows
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily_handgrip_cleaned`;

-- 4.4.3 Clean screen time and keep soreness location codes
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.rest_daily_screentime_cleaned` AS
SELECT
    athlete_id,
    night_index,
    screentime AS raw_screentime,
    COALESCE(NULLIF(TRIM(screentime), ''), 'None') AS screentime_cleaned,
    soreness_location_1,
    soreness_location_2
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`;

SELECT screentime_cleaned, COUNT(*) AS nights
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily_screentime_cleaned`
GROUP BY screentime_cleaned
ORDER BY nights DESC;

-- 4.4.4 Turn free-text comments into flags
CREATE OR REPLACE TABLE `YOUR_PROJECT_ID.athlete_health_data.rest_daily_flags_cleaned` AS
SELECT
    * EXCEPT(comments),
    COALESCE(REGEXP_CONTAINS(LOWER(comments), r'ikke brukt|glemte|not worn|watch'), FALSE) AS flag_watch_not_worn,
    COALESCE(REGEXP_CONTAINS(LOWER(comments), r'syk|sjuk|ill|sick|fever'), FALSE) AS flag_ill,
    COALESCE(REGEXP_CONTAINS(LOWER(comments), r'skade|vondt|injur'), FALSE) AS flag_injured,
    COALESCE(REGEXP_CONTAINS(LOWER(comments), r'reise|hotell|hotel|travel'), FALSE) AS flag_travel,
    COALESCE(REGEXP_CONTAINS(LOWER(comments), r'kamp|match|game'), FALSE) AS flag_match_day
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`;

SELECT
  COUNT(*) AS rows_cleaned,
  COUNTIF(flag_watch_not_worn) AS watch_not_worn_flags,
  COUNTIF(flag_ill) AS ill_flags,
  COUNTIF(flag_injured) AS injured_flags,
  COUNTIF(flag_travel) AS travel_flags,
  COUNTIF(flag_match_day) AS match_day_flags
FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily_flags_cleaned`;
