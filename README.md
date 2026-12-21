# Wearable Data and Sleep

> **The problem:** Fitbit tracks every night in detail but gives everyone the same generic sleep tips, so users stop opening the sleep tab. We set out to find which daily habits really change sleep, and which are worth building a product feature around.

**Tech:** SQL (BigQuery) · Google Cloud Storage · Tableau Public · Python (Google Colab) · Vercel

This is a team project I completed with four teammates for BA777 (Business Analytics Toolbox) at Boston University Questrom. My teammates and I cleaned and analyzed two public datasets in BigQuery, answered 12 questions in SQL, and presented the results through Tableau dashboards and a project website.

## Explore the Project

**[Visit the project website →](https://wearables-sleep.vercel.app/)**

The website walks through our five main findings with interactive Tableau dashboards and a sleep simulator. The slides are also available [as a PDF](presentation/BA777_Team10_Wearable_Data_and_Sleep.pdf). All 12 dashboards are on [Tableau Public](https://public.tableau.com/app/profile/melis.gurbuz/viz/BA777_Team10_12_Dashboards/Q1SleepTiming), and the full analysis is in [`A10-Wearable-Data-And-Sleep.ipynb`](A10-Wearable-Data-And-Sleep.ipynb).

### Featured dashboards

**Is higher-than-usual caffeine linked to shorter sleep?** This was the only habit that passed our rule for building a product feature. Click the image to open the interactive version.

[![Q7 caffeine amount dashboard](https://public.tableau.com/static/images/BA/BA777_Team10_12_Dashboards/Q7CaffeineAmount/1.png)](https://public.tableau.com/app/profile/melis.gurbuz/viz/BA777_Team10_12_Dashboards/Q7CaffeineAmount)

**When do elite athletes go to bed and wake up?** Athletes get plenty of sleep, but 37% of their nights start after midnight.

[![Q1 sleep timing dashboard](https://public.tableau.com/static/images/BA/BA777_Team10_12_Dashboards/Q1SleepTiming/1.png)](https://public.tableau.com/app/profile/melis.gurbuz/viz/BA777_Team10_12_Dashboards/Q1SleepTiming)

## Data

| | Everyday Fitbit users | Elite athletes |
| :--- | :--- | :--- |
| Participants | 35 crowd-sourced volunteers | 21 elite female football players |
| Period | 2 months in 2016 | 17 nights each |
| Valid data | 1,687 user-days, 410 sleep nights | 302 nights |
| Device | Fitbit | REST research wrist sensor |
| Average sleep | 434 min | 496 min |

Both datasets are public on Zenodo under CC BY 4.0 (52 CSV files in total). See [Data Sources](#data-sources) below.

## Approach

Because the two groups used different devices that define a night differently, we compared sleep length across groups but not sleep efficiency. For most questions, we compared each person with their own usual nights instead of with the group average.

We set a rule in advance for when a habit is strong enough to build a product feature on. Sleep had to change by at least 30 minutes on average, and at least two-thirds of people had to move in the same direction.

**Pipeline:** Zenodo CSVs → Google Cloud Storage → BigQuery (cleaning and analysis) → Tableau Public (12 dashboards) → Vercel (website)

**SQL:** every query from the notebook is also saved as a `.sql` file. The [cleaning scripts](sql/cleaning/) build the cleaned tables in order, and each [analysis file](sql/analysis/) answers one of the 12 questions. For example, [`q07_caffeine_amount.sql`](sql/analysis/q07_caffeine_amount.sql) produces the caffeine finding below.

Cleaning steps included:
- Combining two Fitbit exports and removing the overlapping day
- Rebuilding missing days from hourly and minute-level records
- Flagging non-wear days, which made up 14% of Fitbit days
- Rescaling METs, which the raw data stores multiplied by 10
- Converting comma-decimal text such as `"32,5"` to numbers, and turning Norwegian, Swedish and Danish free-text comments into flags
- Matching about 1.02 million 30-second actigraphy readings to the correct athlete and night

## Key Findings

- **Caffeine amount mattered more than timing.** On days with higher-than-usual caffeine, athletes slept about 52 minutes less, and 13 of 17 slept less. Evening caffeine mostly pushed bedtime about 23 minutes later.
- **Match days cost sleep.** Athletes slept about 72 minutes less on match days than on the day before.
- **Enough sleep is not the same as good timing.** Athletes slept a lot, but their average bedtime was 23:17 and 37% of nights started after midnight.
- **Exercise had little effect.** Higher-intensity days added only about 9 minutes of sleep for Fitbit users, and individuals responded in opposite directions.
- **One check-in question was enough.** After a shorter night, only the self-rated sleep quality question changed noticeably (−13%, 16 of 21 athletes). Fatigue, soreness, readiness and grip strength barely moved.
- **Reach is a constraint.** 13 of the 35 Fitbit users never wore the tracker to bed.

## Recommendations

| Feature | Decision |
| :--- | :--- |
| Personal caffeine alert based on each user's own usual intake | Build |
| One-question morning check-in | Build |
| Bedtime plan that adjusts around scheduled events | Test |
| First-night reminder to wear the device to bed | Test |
| Fixed "no coffee after 2 p.m." rule | Don't build |
| "More exercise, more sleep" messaging | Don't build |
| Screen-time sleep alerts | Don't build |
| Long onboarding sleep questionnaire | Don't build |

## Limitations

- Both samples are small, so the results are patterns to test rather than firm conclusions.
- The data is observational and shows association, not causation.
- The two populations are very different: Fitbit volunteers from 2016 and elite female athletes.

## Repository Structure

```
├── A10-Wearable-Data-And-Sleep.ipynb   # Cleaning, Q1–Q12 analysis and conclusions
├── sql/
│   ├── cleaning/                        # 6 scripts that build the cleaned BigQuery tables
│   └── analysis/                        # One file per question (q01–q12)
├── presentation/
│   ├── BA777_Team10_Wearable_Data_and_Sleep.pdf
│   └── BA777_Team10_Wearable_Data_and_Sleep.pptx
└── README.md
```

## Reproducing the Analysis

1. Download both datasets from Zenodo.
2. Upload the CSV files to a Google Cloud Storage bucket.
3. Load them into a BigQuery dataset named `athlete_health_data`, adding a `p1_` prefix to the Fitbit export 1 files.
4. Open the notebook in Google Colab, replace the project ID in the `%%bigquery` cells with your own, and run all cells. You can also run the files in `sql/cleaning/` in order, then any file in `sql/analysis/`, directly in the BigQuery console.


## Data Sources

- Furberg, R., Brinton, J., Keating, M., & Ortiz, A. (2016). *Crowd-sourced Fitbit datasets 03.12.2016–05.12.2016*. Zenodo. [doi.org/10.5281/zenodo.53894](https://doi.org/10.5281/zenodo.53894)
- Boeker, M., Thambawita, V., Riegler, M., & Midoglu, C. (2025). *Exploring sleep patterns and influencing factors in elite female football athletes (REST)*. Zenodo. [doi.org/10.5281/zenodo.16937033](https://doi.org/10.5281/zenodo.16937033)

This is a student project using public data. It is not affiliated with Fitbit or Google.
