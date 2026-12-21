-- Q11 Can a one-time onboarding questionnaire predict sleep problems?
-- Copied from A10-Wearable-Data-And-Sleep.ipynb (BigQuery Standard SQL).
-- Replace YOUR_PROJECT_ID with your Google Cloud project ID before running.

-- Per-athlete sleep profile from rest_daily, joined to her questionnaire, then split into thirds by ASBQ total
WITH nights AS (
  SELECT
    athlete_id,
    device_sleep_min,
    sleep_quality,
    bedtime_hr,
    bedtime_hr + time_in_bed_min / 60 AS waketime_hr
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
),
per_athlete AS (
  SELECT
    athlete_id,
    COUNT(*) AS nights,
    AVG(device_sleep_min) AS avg_sleep_min,
    STDDEV(bedtime_hr) * 60 AS bedtime_sd_min,
    STDDEV(waketime_hr) * 60 AS waketime_sd_min,
    SAFE_DIVIDE(COUNTIF(bedtime_hr >= 24), COUNT(*)) AS share_after_midnight,
    AVG(sleep_quality) AS avg_sleep_quality
  FROM nights
  GROUP BY athlete_id
  HAVING COUNT(*) >= 5
),
profiled AS (
  SELECT
    p.*,
    q.asbq_total,
    NTILE(3) OVER (ORDER BY q.asbq_total) AS asbq_third
  FROM per_athlete p
  JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_questionnaire` q
    ON p.athlete_id = q.athlete_id
)
SELECT
  CASE asbq_third
    WHEN 1 THEN '1. Best habits (lowest ASBQ)'
    WHEN 2 THEN '2. Middle'
    ELSE '3. Worst habits (highest ASBQ)'
  END AS asbq_group,
  COUNT(*) AS athletes,
  MIN(asbq_total) AS min_asbq,
  MAX(asbq_total) AS max_asbq,
  SUM(nights) AS nights,
  ROUND(AVG(avg_sleep_min)) AS avg_sleep_min,
  ROUND(AVG(bedtime_sd_min)) AS avg_bedtime_sd_min,
  ROUND(100 * AVG(share_after_midnight), 1) AS pct_nights_after_midnight,
  ROUND(AVG(avg_sleep_quality), 2) AS avg_sleep_quality
FROM profiled
GROUP BY asbq_group
ORDER BY asbq_group;

-- Q11.2 Self-reported vs. measured bedtime variability
-- Does the answer to "I go to bed at different times each night" match how much her bedtime actually varies?
WITH nights AS (
  SELECT
    athlete_id,
    device_sleep_min,
    sleep_quality,
    bedtime_hr,
    bedtime_hr + time_in_bed_min / 60 AS waketime_hr
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
),
per_athlete AS (
  SELECT
    athlete_id,
    COUNT(*) AS nights,
    AVG(device_sleep_min) AS avg_sleep_min,
    STDDEV(bedtime_hr) * 60 AS bedtime_sd_min,
    STDDEV(waketime_hr) * 60 AS waketime_sd_min,
    SAFE_DIVIDE(COUNTIF(bedtime_hr >= 24), COUNT(*)) AS share_after_midnight,
    AVG(sleep_quality) AS avg_sleep_quality
  FROM nights
  GROUP BY athlete_id
  HAVING COUNT(*) >= 5
)
SELECT
  q.asbq_bedtime_varies AS answer_score,
  CASE q.asbq_bedtime_varies
    WHEN 1 THEN 'Never' WHEN 2 THEN 'Rarely' WHEN 3 THEN 'Sometimes'
    WHEN 4 THEN 'Frequently' WHEN 5 THEN 'Always'
  END AS answer,
  COUNT(*) AS athletes,
  ROUND(AVG(p.bedtime_sd_min)) AS avg_measured_bedtime_sd_min,
  ROUND(MIN(p.bedtime_sd_min)) AS min_bedtime_sd_min,
  ROUND(MAX(p.bedtime_sd_min)) AS max_bedtime_sd_min,
  ROUND(100 * AVG(p.share_after_midnight), 1) AS pct_nights_after_midnight
FROM per_athlete p
JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_questionnaire` q
  ON p.athlete_id = q.athlete_id
GROUP BY answer_score, answer
ORDER BY answer_score;

-- Q11.3 Correlation summary across athletes
-- One correlation per pair: questionnaire answers (rows = athletes) vs. what the watch measured
WITH nights AS (
  SELECT
    athlete_id,
    device_sleep_min,
    sleep_quality,
    bedtime_hr,
    bedtime_hr + time_in_bed_min / 60 AS waketime_hr
  FROM `YOUR_PROJECT_ID.athlete_health_data.rest_daily`
  WHERE is_valid_night
),
per_athlete AS (
  SELECT
    athlete_id,
    COUNT(*) AS nights,
    AVG(device_sleep_min) AS avg_sleep_min,
    STDDEV(bedtime_hr) * 60 AS bedtime_sd_min,
    STDDEV(waketime_hr) * 60 AS waketime_sd_min,
    SAFE_DIVIDE(COUNTIF(bedtime_hr >= 24), COUNT(*)) AS share_after_midnight,
    AVG(sleep_quality) AS avg_sleep_quality
  FROM nights
  GROUP BY athlete_id
  HAVING COUNT(*) >= 5
)
SELECT
  COUNT(*) AS athletes,
  ROUND(CORR(q.asbq_total, p.avg_sleep_min), 2) AS r_asbq_total_vs_sleep_min,
  ROUND(CORR(q.asbq_total, p.bedtime_sd_min), 2) AS r_asbq_total_vs_bedtime_sd,
  ROUND(CORR(q.asbq_total, p.share_after_midnight), 2) AS r_asbq_total_vs_after_midnight,
  ROUND(CORR(q.asbq_total, p.avg_sleep_quality), 2) AS r_asbq_total_vs_sleep_quality,
  ROUND(CORR(q.asbq_bedtime_varies, p.bedtime_sd_min), 2) AS r_bedtime_item_vs_bedtime_sd,
  ROUND(CORR(q.asbq_waketime_varies, p.waketime_sd_min), 2) AS r_waketime_item_vs_waketime_sd
FROM per_athlete p
JOIN `YOUR_PROJECT_ID.athlete_health_data.rest_questionnaire` q
  ON p.athlete_id = q.athlete_id;
