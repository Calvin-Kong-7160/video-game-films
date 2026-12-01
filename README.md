# Do critics matter for video game movies?

An R + Power BI analysis of 174 theatrical films based on video games (1986–2026),
from *Super Mario Bros.* (1993) to *The Super Mario Galaxy Movie* (2026).

![Overview page](images/overview.png)

**[View the interactive report](LINK-HERE)**

## Questions

1. Are video game films really getting better reviews?
2. Do better reviews mean more money at the box office?
3. Do audiences agree with critics?
4. Do these films earn back their budgets more often now?

## Findings

| Question | Finding |
|---|---|
| Better reviews? | **Yes.** Median Rotten Tomatoes score rose from **17.5 before 2010 to 55 since 2019** (Mann–Whitney p < 0.001). The 2010s sit in between; with ~20 reviewed films per era, exactly when the change happened is uncertain. |
| Reviews → box office? | **Only weakly.** Among 55 wide releases, each extra 10 points goes with about **11% more box office** (95% CI −2% to +27%), and reviews explain about **5%** of the differences between films. Rank correlation 0.32 (wide releases), 0.23 (all 71 films). |
| Audiences vs critics? | **Audiences are kinder.** Of 51 films with both scores, **65%** got a CinemaScore of B or better, but only **14%** were Fresh with critics. No film was liked by critics and disliked by audiences. The two still rank films similarly (Spearman ρ = 0.62). |
| Return on budget? | **Much better.** Median worldwide gross ÷ budget rose from **1.4× before 2010 to 3.4× since 2019** (p = 0.008), above the rough 2.5× break-even. |

These are associations in a small, incomplete dataset, not causal effects. See [Limitations](#limitations).

## Data problems found and fixed

| Problem | Fix |
|---|---|
| 14 Pokémon films report box office in **yen**, in a column otherwise in dollars. Read as dollars, they appear to be the biggest video game films ever (~US$5 billion each). | Converted with Federal Reserve annual USD/JPY rates; flagged as Japan-only grosses and excluded from worldwide comparisons. |
| Wikipedia table **headings** ("Undated", "In development") scraped as if they were films. | Removed. |
| Two films **listed twice** (in the English and Japanese tables). | De-duplicated on title + director. Remakes with the same title (*Mortal Kombat* 1995/2021) kept, so a separate `film_id` is the key, not the title. |
| 40 years of **inflation**. | Adjusted to 2025 US dollars with BLS CPI-U, averaged from monthly data in code (2025 has 11 months: October 2025 was not collected during the federal shutdown, matching BLS's own method). |
| Missing values written as the text **"N/A"** in CinemaScore. | Converted to real missing values. |
| Four **budgets with no currency** (three are Chinese-language films). | Set to unknown rather than assumed to be US dollars. One budget in **pounds** converted with FRED USD/GBP. |
| The **live-action / animated** label was lost when the Wikipedia tables were flattened. | Recovered from the row order: each new table restarts the date sequence (a drop of more than 5 years). Checked against known titles. |
| No **franchise** field. | Matched titles with a reviewable lookup table (`data-raw/franchise_patterns.csv`, 30 franchises), plus an automatic check that lists unmatched titles sharing a first word. |

Every join is guarded with `stopifnot()` so that a duplicated lookup row stops the script instead of silently multiplying films.

## How it's built

```
data-raw/                 raw inputs, never edited by hand
  game_films.csv            TidyTuesday 2026-06-09 (from Wikipedia)
  fx_jpy_usd.csv            FRED AEXJPUS
  fx_usd_gbp.csv            FRED AEXUSUK
  cpi_us.csv                FRED CPIAUCSL (monthly)
  franchise_patterns.csv    title pattern -> franchise lookup
R/01_clean.R              cleaning, checks, export to data/powerbi/
R/02_analysis.R           statistics behind each page's headline
data/powerbi/             star schema for Power BI
  films.csv                 fact table, one row per film
  franchises.csv            dimension
  cinema_score_scale.csv    dimension (letter grade -> points, sort order)
  era_reception.csv         per-era medians with bootstrap 95% intervals
powerbi/
  Video_game_film_analysis.pbix
  measures.dax              all DAX measures as text
  vgfilms-theme.json        report theme
images/                   screenshots used in this README
```

To reproduce: run `R/01_clean.R`, then `R/02_analysis.R` (needs the tidyverse), then open the .pbix and click **Refresh**.

**Power BI model:** `films` is the fact table, linked many-to-one to `franchises`, `cinema_score_scale` and `era_reception`, with single-direction filtering. Measures handle empty selections (blank rather than a misleading 0 or negative change) and distinguish "0%" from "no data".

## Report pages

1. **Overview**: releases per year, review scores by era with confidence intervals
2. **Critics vs box office**: one dot per film on a log scale, top 10 hits
3. **Critics vs audiences**: Rotten Tomatoes against CinemaScore
4. **Franchises and returns**: top franchises, return on budget by era

## Limitations

- Only 73 of 174 released films have a Rotten Tomatoes score and 51 have a CinemaScore. Older and non-English films are under-represented.
- "Wide release" is defined by gross (≥ US$20M), which selects on the outcome; results for all films are reported alongside.
- Budgets are studio estimates (midpoint of the reported range); marketing costs are not included. 2.5× is a rule of thumb, not an accounting break-even.
- Exchange rates and CPI are annual averages for the release year.
- The era chart's intervals are pre-computed in R, so that chart does not respond to the report's slicers.
- Not in the data, but likely to matter for box office: how famous the game is, marketing spend, number of cinemas, release date and competition.

## Sources

- Films: [TidyTuesday 2026-06-09](https://github.com/rfordatascience/tidytuesday), from Wikipedia, *List of films based on video games*
- Inflation: U.S. Bureau of Labor Statistics CPI-U, via FRED (CPIAUCSL)
- Exchange rates: Board of Governors of the Federal Reserve System, via FRED (AEXJPUS, AEXUSUK)

---
Chun Hung (Calvin) Kong · Master of Data Science, Macquarie University
