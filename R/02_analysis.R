library(tidyverse)
set.seed(2026)   # so the random resampling gives the same answer every run

films <- readRDS("data/films_clean.rds")

boot_median_ci <- function(x, B = 5000) {
  x <- x[!is.na(x)]
  medians <- replicate(B, median(sample(x, replace = TRUE)))
  tibble(n       = length(x),
         median  = median(x),
         ci_low  = quantile(medians, 0.025),
         ci_high = quantile(medians, 0.975))
}

reviewed <- films |> filter(status == "Released", !is.na(rotten_tomatoes))



era_reception <- reviewed |>
  group_by(era) |>
  summarise(boot_median_ci(rotten_tomatoes),
            share_fresh = mean(rotten_tomatoes >= 60))
era_reception

era_reception <- era_reception |>
  mutate(era_order = match(era, c("Before 2010", "2010–2018", "2019 onwards")))
write_csv(era_reception, "data/powerbi/era_reception.csv")


# Formal test: are 2019+ scores higher than pre-2010?
wilcox.test(rotten_tomatoes ~ era,
            data = reviewed |> filter(era %in% c("Before 2010", "2019 onwards")))

wilcox.test(rotten_tomatoes ~ era,
            data = reviewed |> filter(era %in% c("Before 2010", "2010–2018")))
wilcox.test(rotten_tomatoes ~ era,
            data = reviewed |> filter(era %in% c("2010–2018", "2019 onwards")))

dir.create("data/powerbi", recursive = TRUE, showWarnings = FALSE)
write_csv(era_reception, "data/powerbi/era_reception.csv")

# Part 6b: reviews predict box office?
bo <- films |>
  filter(status == "Released",
         box_office_scope == "Worldwide",     # drop the 14 Japan-only Pokémon grosses
         !is.na(rotten_tomatoes))
nrow(bo)   # expect 71

# plot before calculation
ggplot(bo, aes(rotten_tomatoes, box_office_2025usd, colour = era)) +
  geom_point(size = 2) +
  geom_smooth(method = "lm", se = FALSE, colour = "grey40", aes(group = 1)) +
  scale_y_continuous(labels = scales::label_dollar(scale = 1e-6, suffix = "M")) +
  labs(x = "Rotten Tomatoes score", y = "Worldwide box office (2025 US$)")

# Second version
scale_y_log10(labels = scales::label_dollar(scale = 1e-6, suffix = "M"))

# 1. Pearson on raw dollars
cor(bo$rotten_tomatoes, bo$box_office_2025usd)

# 2. Pearson on log dollars
cor(bo$rotten_tomatoes, log10(bo$box_office_2025usd))

# 3. Spearman (ranks): does a higher-reviewed film tend to rank higher at the box office?
cor.test(bo$rotten_tomatoes, bo$box_office_2025usd, method = "spearman", exact = FALSE)

bo |>
  arrange(box_office_2025usd) |>
  select(title, format, rotten_tomatoes, box_office_2025usd) |>
  head(8)

# Part 6c: Correlation
wide <- bo |> filter(box_office_2025usd >= 20e6)
nrow(wide)   # expect 55

# Model 1: reviews only
m1 <- lm(log(box_office_2025usd) ~ rotten_tomatoes, data = wide)
summary(m1)

# Model 2: add the other factors
m2 <- lm(log(box_office_2025usd) ~ rotten_tomatoes + is_follow_up + format + era, data = wide)
summary(m2)

wide <- wide |> mutate(era = factor(era, levels = c("Before 2010", "2010–2018", "2019 onwards")))


# 6d: critics vs audience
films <- films |> mutate(cinema_score = na_if(cinema_score, "N/A"))
films |> filter(status == "Released") |> count(cinema_score, sort = TRUE)

#cinema_scale <- tribble(
#  ~cinema_score, ~cinema_score_points,
#  "A+", 4.33, "A", 4.00, "A-", 3.67,
#  "B+", 3.33, "B", 3.00, "B-", 2.67,
#  "C+", 2.33, "C", 2.00, "C-", 1.67,
#  "D+", 1.33, "D", 1.00, "D-", 0.67,
#  "F",  0
#)

ca <- films |>
  filter(status == "Released", !is.na(rotten_tomatoes), !is.na(cinema_score_points))
nrow(ca)   # expect 51

# Critics' verdict vs audiences' verdict
table(critics_fresh   = ca$rotten_tomatoes >= 60,
      audiences_b_plus = ca$cinema_score_points >= 3)

ca |> summarise(
  audiences_b_or_better = mean(cinema_score_points >= 3),
  critics_fresh         = mean(rotten_tomatoes >= 60),
  rotten_but_liked      = mean(rotten_tomatoes < 60 & cinema_score_points >= 3)
)

cor.test(ca$rotten_tomatoes, ca$cinema_score_points, method = "spearman", exact = FALSE)
# 6e: return on budget/investment


roi <- films |>
  filter(status == "Released", box_office_scope == "Worldwide", !is.na(budget_mid_usd)) |>
  mutate(ratio = box_office_usd / budget_mid_usd,
         era   = factor(era, levels = c("Before 2010", "2010–2018", "2019 onwards")))

roi |>
  group_by(era) |>
  summarise(n = n(),
            median_ratio = median(ratio),
            share_above_2_5 = mean(ratio >= 2.5))

wilcox.test(ratio ~ era, data = roi |> filter(era %in% c("Before 2010", "2019 onwards")))