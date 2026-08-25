# 02_assemble_panel.R --------------------------------------------------------
# Merge, quality control, rurality index, standardisation, Table 1.
# The QC block below is not decoration. Run it and read the output.

source(here::here("R", "00_setup.R"))

lga    <- st_read(file.path(P$interim, "lga_nw.gpkg"), quiet = TRUE)
layers <- read_csv(file.path(P$interim, "layers_raw.csv"), show_col_types = FALSE)

# --- 1. Completeness gate ---------------------------------------------------

complete_n <- sum(complete.cases(layers[VARS]))
message("complete cases: ", complete_n, " of ", nrow(layers))
if (complete_n < 170) {
  stop("Fewer than 170 complete LGAs. Per the README gate, drop to a three-",
       "variable analysis rather than imputing. Do not proceed past this line.")
}

miss_report <- layers %>%
  summarise(across(all_of(VARS), ~sum(is.na(.x)))) %>%
  pivot_longer(everything(), names_to = "variable", values_to = "n_missing")
write_tab(miss_report, "qc_missingness")

# --- 2. Quality control checks ----------------------------------------------
# Each of these has caught a real error in comparable pipelines. Do not skip.

qc <- list()

# a. Population totals should be within a plausible range of published figures
qc$pop_total <- sum(layers$pop_total, na.rm = TRUE)
message("total NW population from WorldPop: ", format(round(qc$pop_total), big.mark = ","))
message("  sanity: expect roughly 55 to 70 million. If far outside, the raster ",
        "is probably a density layer rather than counts.")

# b. Malaria should correlate with the independent PfPR surface
qc$map_check <- cor(layers$v3_malaria, layers$pfpr210, use = "complete.obs")
message("cor(incidence, PfPR2-10) = ", round(qc$map_check, 3),
        "  [expect > 0.7; if not, check units and projection]")

# c. Travel time: walking must exceed motorised everywhere
qc$tt_violation <- sum(layers$v4_traveltime < layers$tt_motorised, na.rm = TRUE)
message("LGAs where walking time < motorised time: ", qc$tt_violation, " [expect 0]")

# d. AMN domain homogeneity: how much of V2's variance is between domains?
#    If this is near 1, V2 carries almost no within-domain information and the
#    limitation must be stated prominently.
if ("amn_domain" %in% names(layers)) {
  aovm <- aov(v2_amn ~ factor(amn_domain), data = layers)
  ss   <- summary(aovm)[[1]][["Sum Sq"]]
  qc$amn_between_share <- ss[1] / sum(ss)
  message("share of V2 variance between AMN domains: ",
          round(qc$amn_between_share, 3),
          "  [above 0.9 means V2 is effectively a domain indicator]")
}

# e. Correlation matrix. The multivariate local Geary is interpreted against
#    this, therefore it belongs in the paper, not in a drawer.
cormat <- cor(layers[VARS], use = "complete.obs")
write_tab(as_tibble(cormat, rownames = "variable"), "table1b_correlation")
print(round(cormat, 3))

saveRDS(qc, file.path(P$interim, "qc.rds"))

# --- 3. Rurality index ------------------------------------------------------
# First principal component of density, built share and distance to an urban
# centre. Sign-corrected so that higher means more rural.

rur_in <- layers %>%
  transmute(
    lga_code,
    d_dens  = zstd(log1p(pop_density)),
    d_built = zstd(sqrt(built_share)),
    d_dist  = zstd(log1p(dist_urban))
  )

pca <- prcomp(rur_in %>% select(-lga_code), center = TRUE, scale. = TRUE)
pc1 <- pca$x[, 1]
if (cor(pc1, rur_in$d_dens) > 0) pc1 <- -pc1     # force: higher = more rural

layers$rurality <- as.numeric(scale(pc1))
message("rurality index: PC1 explains ",
        round(100 * summary(pca)$importance[2, 1], 1), " per cent of variance")

# --- 4. Standardise and write ----------------------------------------------

panel <- layers %>%
  mutate(across(all_of(VARS), zstd, .names = "z_{.col}")) %>%
  filter(complete.cases(across(all_of(VARS))))

panel_sf <- lga %>% inner_join(panel, by = "lga_code")
stopifnot(nrow(panel_sf) == nrow(panel))

st_write(panel_sf, file.path(P$processed, "panel.gpkg"), delete_dsn = TRUE, quiet = TRUE)
write_csv(panel, file.path(P$processed, "panel.csv"))

# --- 5. Table 1 -------------------------------------------------------------

tab1 <- panel %>%
  select(all_of(VARS), rurality, pop_u5) %>%
  pivot_longer(everything(), names_to = "variable") %>%
  group_by(variable) %>%
  summarise(
    n      = sum(!is.na(value)),
    mean   = mean(value, na.rm = TRUE),
    sd     = sd(value, na.rm = TRUE),
    min    = min(value, na.rm = TRUE),
    q25    = quantile(value, .25, na.rm = TRUE),
    median = median(value, na.rm = TRUE),
    q75    = quantile(value, .75, na.rm = TRUE),
    max    = max(value, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  mutate(label = coalesce(VAR_LABELS[variable], variable))

write_tab(tab1, "table1_descriptives")
message("panel assembled: ", nrow(panel), " LGAs")
