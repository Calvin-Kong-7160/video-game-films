library(tidyverse)
# Helper function
match_franchise <- function(title, patterns) {
  out <- rep(NA_character_, length(title))
  for (i in seq_len(nrow(patterns))) {
    hit <- is.na(out) & str_detect(title, regex(patterns$pattern[i], ignore_case = TRUE))
    out[hit] <- patterns$franchise[i]
  }
  out   # NA = no pattern matched
}

films_raw <- read_csv("data-raw/game_films.csv")

glimpse(films_raw)

# What kinds of films are in here?
films_raw |> count(category, sort = TRUE)

# How much of each column is actually filled in?
films_raw |>
  summarise(across(everything(), ~ sum(!is.na(.x)))) |>
  pivot_longer(everything(), names_to = "column", values_to = "non_missing") |>
  arrange(non_missing)

# What currencies is box office recorded in?
films_raw |> count(worldwide_box_office_currency)

# The 10 biggest box office numbers in the file
films_raw |>
  arrange(desc(worldwide_box_office)) |>
  select(title, release_date, worldwide_box_office_currency, worldwide_box_office) |>
  head(10)

## Section 2: Decsion
# Confirm box office lives in theatrical releases
films_raw |>
  count(category, has_box_office = !is.na(worldwide_box_office))

theatrical <- films_raw |>
  filter(category == "Theatrical releases")

# Why can't some dates be read?
theatrical |>
  filter(is.na(release_date)) |>
  count(release_date_raw, sort = TRUE)

# Does any title appear more than once?
theatrical |>
  count(title, sort = TRUE) |>
  filter(n > 1)

# label each film by release
analysis_date <- as.Date("2026-11-29")

theatrical <- theatrical |>
  mutate(status = case_when(
    is.na(release_date)          ~ "Announced (no date)",
    release_date > analysis_date ~ "Upcoming",
    TRUE                         ~ "Released"
  ))

theatrical |> count(status)

theatrical <- theatrical |>
  # Wikipedia table headings, not films
  filter(!title %in% c("Undated", "In development")) |>
  # Same title + same director = the same film listed twice.
  # The English table comes first in the file, so its copy is the one kept.
  distinct(title, director, .keep_all = TRUE) |>
  mutate(film_id = row_number())

theatrical |> count(status)

# Step 3: yen -> usd

fx <- read_csv("data-raw/fx_jpy_usd.csv")
glimpse(fx)   # check the column names first. FRED usually uses observation_date + AEXJPUS

fx <- fx |>
  transmute(release_year = year(observation_date),
            jpy_per_usd  = AEXJPUS)

theatrical <- theatrical |>
  mutate(release_year = year(release_date)) |>
  left_join(fx, by = "release_year") |>
  mutate(
    box_office_usd = if_else(
      worldwide_box_office_currency == "¥",
      worldwide_box_office / jpy_per_usd,
      worldwide_box_office
    )
  )

# Did it work?
theatrical |>
  filter(worldwide_box_office_currency == "¥") |>
  select(title, release_year, worldwide_box_office, jpy_per_usd, box_office_usd)

theatrical <- theatrical |>
  mutate(box_office_scope = case_when(
    is.na(worldwide_box_office)            ~ NA_character_,
    worldwide_box_office_currency == "¥"   ~ "Japan only",
    TRUE                                   ~ "Worldwide"
  ))

theatrical |> count(box_office_scope)   # expect 82 Worldwide, 14 Japan only
# ---- Step 4: inflation --------------------------------------------------
# cpi_us.csv: FRED CPIAUCSL, monthly, downloaded 2026-11-29
cpi <- read_csv("data-raw/cpi_us.csv", show_col_types = FALSE) |>
  mutate(release_year = year(observation_date)) |>
  group_by(release_year) |>
  summarise(
    cpi    = mean(CPIAUCSL, na.rm = TRUE),
    months = sum(!is.na(CPIAUCSL)),
    .groups = "drop"
  )
stopifnot(!anyDuplicated(cpi$release_year))   # one row per year, or stop

cpi_2025 <- cpi |> filter(release_year == 2025) |> pull(cpi)
stopifnot(length(cpi_2025) == 1)

n_before <- nrow(theatrical)
theatrical <- theatrical |>
  left_join(cpi |> select(release_year, cpi), by = "release_year") |>
  mutate(
    inflation_multiplier = cpi_2025 / cpi,
    box_office_2025usd   = box_office_usd * inflation_multiplier
  )
stopifnot(nrow(theatrical) == n_before)

theatrical |> filter(title == "Super Mario Bros.") |> select(title, box_office_2025usd)
theatrical |> count(status)

theatrical |> filter(budget_currency == "£") |> select(title, release_year, budget_low, budget_high)
#

# fx_usd_gbp.csv: FRED AEXUSUK (annual avg US dollars per 1 UK pound), downloaded 2026-11-29
fx_gbp <- read_csv("data-raw/fx_usd_gbp.csv", show_col_types = FALSE) |>
  transmute(release_year = year(observation_date),
            usd_per_gbp  = AEXUSUK)

n_before <- nrow(theatrical)
theatrical <- theatrical |>
  left_join(fx_gbp, by = "release_year") |>
  mutate(
    budget_low_usd = case_when(
      budget_currency %in% "£" ~ budget_low * usd_per_gbp,   # dollars per pound -> multiply
      budget_currency %in% "$" ~ budget_low,
      TRUE                     ~ NA_real_                     # no currency recorded -> unknown
    ),
    budget_high_usd = case_when(
      budget_currency %in% "£" ~ budget_high * usd_per_gbp,
      budget_currency %in% "$" ~ budget_high,
      TRUE                     ~ NA_real_
    ),
    budget_mid_usd      = (budget_low_usd + budget_high_usd) / 2,
    budget_mid_2025usd  = budget_mid_usd * inflation_multiplier
  )
stopifnot(nrow(theatrical) == n_before)

# Did it work?
theatrical |>
  filter(budget_currency == "£") |>
  select(title, release_year, budget_low, usd_per_gbp, budget_low_usd, budget_mid_2025usd)

# Did it break anything? The Pokémon films must still be in the tens of millions
theatrical |>
  filter(title == "Pokémon: The Rise of Darkrai") |>
  select(title, box_office_usd, box_office_scope)


# Part 5a
theatrical |>
  mutate(row = row_number()) |>
  filter(!is.na(release_date)) |>
  ggplot(aes(row, release_date, colour = subcategory)) +
  geom_point() +
  labs(x = "Row in file", y = "Release date",
       title = "Each time the dates restart, a new Wikipedia table begins")

theatrical |>
  mutate(row = row_number()) |>
  filter(title %in% c("Pokémon Detective Pikachu", "The Super Mario Bros. Movie",
                      "The Angry Birds Movie", "Sonic the Hedgehog",
                      "Final Fantasy: The Spirits Within")) |>
  select(row, title, subcategory, release_date)

# Number each row in its original file order, so we can put undated films back where they were
theatrical <- theatrical |> mutate(row = row_number())

tables <- theatrical |>
  filter(!is.na(release_date)) |>                 # dated films only
  group_by(subcategory) |>                         # each language separately
  arrange(row, .by_group = TRUE) |>
  mutate(
    drop_days = as.numeric(lag(release_date) - release_date),   # how far back the date jumped
    new_table = coalesce(drop_days > 5 * 365, FALSE),          # blank 1: threshold in years
    table_no  = 1 + cumsum(new_table)                            # 1, 2, 3...
  ) |>
  ungroup() |>
  select(row, table_no)

n_before <- nrow(theatrical)
theatrical <- theatrical |>
  left_join(tables, by = "row") |>
  arrange(row) |>
  group_by(subcategory) |>
  tidyr::fill(table_no, .direction = "down") |>     # blank 2: undated films inherit the table above them
  ungroup() |>
  mutate(format = if_else(table_no == 1, "Live-action", "Animated"))   # blank 3
stopifnot(nrow(theatrical) == n_before)

# Check
theatrical |> count(subcategory, format)
theatrical |>
  filter(title %in% c("Pokémon Detective Pikachu", "The Super Mario Bros. Movie",
                      "Exit 8", "Seer", "Detention")) |>
  select(title, format)

theatrical |> count(subcategory, format)
theatrical |>
  filter(title %in% c("Pokémon Detective Pikachu", "The Super Mario Bros. Movie",
                      "Exit 8", "Seer", "Detention")) |>
  select(title, format)

# ---- Step 5b: franchise, era, sequels ----------------------------------------
franchise_patterns <- read_csv("data-raw/franchise_patterns.csv", show_col_types = FALSE)

theatrical <- theatrical |>
  mutate(
    franchise_matched = match_franchise(title, franchise_patterns),
    franchise         = coalesce(franchise_matched, title)   # no match = a one-off film
  )

review <- theatrical |> filter(is.na(franchise_matched))

# Review 1: unmatched films sharing a first word -> candidates for new CSV rows
print(
  review |>
    mutate(first_word = word(title, 1)) |>
    add_count(first_word) |>
    filter(n > 1, !first_word %in% c("The", "A", "Untitled")) |>
    arrange(first_word) |>
    select(first_word, title)
)

# Review 2: patterns matching no film -> probably a typo in the CSV
print(
  franchise_patterns |>
    mutate(films = map_int(pattern, ~ sum(str_detect(theatrical$title, regex(.x, ignore_case = TRUE))))) |>
    filter(films == 0)
)

# Era
theatrical <- theatrical |>
  mutate(era = case_when(
    is.na(release_year)  ~ NA_character_,
    release_year <= 2009 ~ "Before 2010",
    release_year <= 2018 ~ "2010–2018",
    TRUE                 ~ "2019 onwards"
  ))

# Sequels: number each franchise's films by release date
theatrical <- theatrical |>
  group_by(franchise) |>
  arrange(release_date, .by_group = TRUE) |>        # NA dates sort last
  mutate(
    franchise_film_number = if_else(is.na(release_date), NA_integer_, row_number()),
    is_follow_up          = franchise_film_number > 1
  ) |>
  ungroup() |>
  arrange(film_id)                                   # back to the original order


theatrical |> count(franchise, sort = TRUE) |> head(15)

theatrical |> filter(franchise == "Mortal Kombat") |> select(title, release_year, franchise_film_number, is_follow_up)

dir.create("data", showWarnings = FALSE)
saveRDS(theatrical, "data/films_clean.rds")

# ---- Step 7: export for Power BI ----------------------------------------------
cinema_scale <- tribble(
  ~cinema_score, ~cinema_score_points, ~cinema_score_order,
  "A+", 4.33, 13, "A", 4.00, 12, "A-", 3.67, 11,
  "B+", 3.33, 10, "B", 3.00,  9, "B-", 2.67,  8,
  "C+", 2.33,  7, "C", 2.00,  6, "C-", 1.67,  5,
  "D+", 1.33,  4, "D", 1.00,  3, "D-", 0.67,  2,
  "F",  0,     1
)

n_before <- nrow(theatrical)
films_out <- theatrical |>
  mutate(cinema_score = na_if(cinema_score, "N/A")) |>
  left_join(cinema_scale |> select(cinema_score, cinema_score_points), by = "cinema_score") |>
  mutate(
    era_order = match(era, c("Before 2010", "2010–2018", "2019 onwards")),
    rt_band = case_when(
      is.na(rotten_tomatoes) ~ "No score",
      rotten_tomatoes >= 60  ~ "Fresh (60+)",
      TRUE                   ~ "Rotten (under 60)"
    ),
    in_box_office_analysis = status == "Released" & box_office_scope %in% "Worldwide",
    box_office_to_budget   = box_office_usd / budget_mid_usd
  ) |>
  transmute(
    film_id, title, franchise, franchise_film_number, is_follow_up,
    release_date, release_year, era, era_order, status,
    language = subcategory, format, publisher = original_game_publisher,
    rotten_tomatoes, metacritic, rt_band, cinema_score, cinema_score_points,
    box_office_scope, in_box_office_analysis,
    box_office_usd       = round(box_office_usd),
    box_office_2025usd   = round(box_office_2025usd),
    budget_mid_usd       = round(budget_mid_usd),
    budget_mid_2025usd   = round(budget_mid_2025usd),
    box_office_to_budget = round(box_office_to_budget, 2)
  )
stopifnot(nrow(films_out) == n_before, !anyDuplicated(films_out$film_id))

# Dimension: one row per franchise, built from ALL films so every film has a match
franchises <- films_out |>
  group_by(franchise) |>
  summarise(
    films_total    = n(),
    films_released = sum(status == "Released"),
    first_year     = suppressWarnings(min(release_year, na.rm = TRUE)),
    worldwide_box_office_2025usd = sum(box_office_2025usd[in_box_office_analysis], na.rm = TRUE),
    .groups = "drop"
  ) |>
  mutate(first_year = if_else(is.infinite(first_year), NA_real_, first_year)) |>
  arrange(desc(worldwide_box_office_2025usd)) |>
  mutate(franchise_id = row_number(), .before = 1)

films_out <- films_out |>
  left_join(franchises |> select(franchise, franchise_id), by = "franchise") |>
  relocate(franchise_id, .after = film_id)
stopifnot(!anyNA(films_out$franchise_id))   # no orphan films

dir.create("data/powerbi", recursive = TRUE, showWarnings = FALSE)
write_csv(films_out,    "data/powerbi/films.csv",              na = "")
write_csv(franchises,   "data/powerbi/franchises.csv",         na = "")
write_csv(cinema_scale, "data/powerbi/cinema_score_scale.csv", na = "")
saveRDS(films_out, "data/films_clean.rds")