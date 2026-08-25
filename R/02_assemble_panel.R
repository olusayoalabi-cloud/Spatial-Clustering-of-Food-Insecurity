# 02_assemble_panel.R --------------------------------------------------------
# Merge, quality control, rurality index, standardisation, Table 1.
# Three variables. The AMN domain-homogeneity check from the four-variable
# version is gone with V2.

source(here::here("R", "00_setup.R"))

lga    <- st_read(file.path(P$interim, "lga_nw.gpkg"), quiet = TRUE)
layers <- read_csv(file.path(P$interim, "layers_raw.csv"), show_col_types = FALSE) |>
  # lga_code values (e.g. "20037", "803") are all-numeric-looking text, so
  # read_csv() infers the column as double, silently losing the type that
  # lga_nw.gpkg (a real schema, not a CSV round-trip) correctly keeps as
  # character -- the later join on lga_code fails on type mismatch otherwise.
  mutate(lga_code = as.character(lga_code))

# --- 1. Completeness gate ---------------------------------------------------

complete_n <- sum(complete.cases(layers[VARS]))
message("complete cases: ", complete_n, " of ", nrow(layers))
if (complete_n < 170) {
  stop("Fewer than 170 complete LGAs on three variables. Since all three derive ",
       "from complete national surfaces or a gated CH panel, this indicates a ",
       "join failure rather than a data gap. Debug the merge; do not impute.")
}

write_tab(
  layers |> summarise(across(all_of(VARS), ~sum(is.na(.x)))) |>
    pivot_longer(everything(), names_to = "variable", values_to = "n_missing"),
  "qc_missingness")

# --- 2. Quality control -----------------------------------------------------

qc <- list()

qc$pop_total <- sum(layers$pop_total, na.rm = TRUE)
message("NW population from summed v2.0 bands: ",
        format(round(qc$pop_total), big.mark = ","),
        "  [expect roughly 55 to 70 million]")

qc$map_check <- cor(layers$v3_malaria, layers$pfpr210, use = "complete.obs")
message("cor(incidence, PfPR) = ", round(qc$map_check, 3),
        "  [expect 0.6 to 0.9. Near 1.00 means the same raster was used twice; ",
        "below 0.4 means a units or projection problem]")
if (qc$map_check > 0.99) stop("V3 and its cross-check are effectively identical. ",
                              "Check MAP_MEAN_BAND and the file paths in 00_setup.")

qc$tt_violation <- sum(layers$v4_traveltime < layers$tt_motorised, na.rm = TRUE)
message("LGAs where walking time < motorised time: ", qc$tt_violation, " [expect 0]")

# V1 zero-inflation. Median 0.000 against mean 0.124 in the 19 Aug run means
# over half the LGAs never carried Phase 3+ population in any analysed cycle.
# Moran's I on such a variable is partly the zeros clustering, therefore the
# zero share must be reported alongside it.
v1_zero <- mean(layers$v1_ch_chronicity == 0, na.rm = TRUE)
message("V1 zero share: ", round(100 * v1_zero, 1), " per cent of LGAs")
if (v1_zero > 0.4) {
  message("  V1 is heavily zero-inflated. Report this in Table 1 and run ",
          "v1_freq_p3plus as a sensitivity specification, which 01 computes.")
}
qc$v1_zero_share <- v1_zero

cormat <- cor(layers[VARS], use = "complete.obs")
write_tab(as_tibble(cormat, rownames = "variable"), "table1b_correlation")
print(round(cormat, 3))

# The three variables come from three producing institutions. If any pairwise
# correlation exceeds about 0.85, the independence claim in the abstract needs
# softening, therefore check rather than assert it.
mx <- max(abs(cormat[upper.tri(cormat)]))
message("max absolute pairwise correlation: ", round(mx, 3))
if (mx > 0.85) {
  warning("Two variables are near-collinear. The multivariate statistic will be ",
          "dominated by that pair. Report the correlation matrix prominently.")
}

saveRDS(qc, file.path(P$interim, "qc.rds"))

# --- 3. Rurality index ------------------------------------------------------

rur_in <- layers |>
  transmute(lga_code,
            d_dens  = zstd(log1p(pop_density)),
            d_built = zstd(sqrt(built_share)),
            d_dist  = zstd(log1p(dist_urban)))

pca <- prcomp(rur_in |> select(-lga_code), center = TRUE, scale. = TRUE)
pc1 <- pca$x[, 1]
if (cor(pc1, rur_in$d_dens) > 0) pc1 <- -pc1     # higher = more rural

layers$rurality <- as.numeric(scale(pc1))
message("rurality index: PC1 explains ",
        round(100 * summary(pca)$importance[2, 1], 1), " per cent of variance")

# Sanity: Kano and Kaduna metropolitan LGAs should sit at the urban end. If they
# do not, the sign correction or the settlement filter is wrong.
urban_check <- layers |>
  filter(str_detect(str_to_lower(lga), "municipal|nassarawa|kaduna north|kaduna south")) |>
  select(lga, state, rurality)
print(urban_check)

# --- 4. Standardise and write ----------------------------------------------

panel <- layers |>
  mutate(across(all_of(VARS), zstd, .names = "z_{.col}")) |>
  filter(complete.cases(across(all_of(VARS))))

# lga and panel both carry state/lga columns (panel inherited them from
# layers_raw.csv, which is itself built from lga in 01_build_layers.R), so
# joining both in full silently suffixes them .x/.y instead of erroring --
# select only geometry + the join key from lga, leaving state/lga to come
# from panel alone. Confirmed this was masking panel$lga as NULL downstream.
panel_sf <- lga |> select(lga_code) |> inner_join(panel, by = "lga_code")
stopifnot(nrow(panel_sf) == nrow(panel))

st_write(panel_sf, file.path(P$processed, "panel.gpkg"), delete_dsn = TRUE, quiet = TRUE)
write_csv(panel, file.path(P$processed, "panel.csv"))

# --- 5. Table 1 -------------------------------------------------------------

tab1 <- panel |>
  select(all_of(VARS), rurality, pop_u5, n_cycles_analysed) |>
  pivot_longer(everything(), names_to = "variable") |>
  group_by(variable) |>
  summarise(n = sum(!is.na(value)), mean = mean(value, na.rm = TRUE),
            sd = sd(value, na.rm = TRUE), min = min(value, na.rm = TRUE),
            q25 = quantile(value, .25, na.rm = TRUE),
            median = median(value, na.rm = TRUE),
            q75 = quantile(value, .75, na.rm = TRUE),
            max = max(value, na.rm = TRUE), .groups = "drop") |>
  mutate(label = coalesce(VAR_LABELS[variable], variable))

tab1 <- tab1 |> mutate(zero_share = ifelse(variable == "v1_ch_chronicity",
                                           round(v1_zero, 3), NA_real_))
write_tab(tab1, "table1_descriptives")
message("panel assembled: ", nrow(panel), " LGAs, ", length(VARS), " variables")
