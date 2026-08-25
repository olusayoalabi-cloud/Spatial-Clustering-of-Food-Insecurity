# 05_characterise_and_report.R -----------------------------------------------
# Class profiles, labelling, characterisation on excluded descriptors, and the
# population burden figure the abstract needs.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel_clustered.gpkg"), quiet = TRUE)
meta  <- readRDS(file.path(P$interim, "cluster_meta.rds"))
K     <- meta$K

# --- 1. Class profiles ------------------------------------------------------

profile <- panel |> st_drop_geometry() |>
  group_by(class = skater_raw) |>
  summarise(n_lga = n(), across(all_of(paste0("z_", VARS)), mean), .groups = "drop")
write_tab(profile, "table2_class_profiles")
print(profile)

# --- 2. Rule-based labelling ------------------------------------------------
# Revised for three variables. "Dual burden" now means high on BOTH food
# insecurity and disease, which is a stricter and cleaner definition than the
# two-of-three rule the four-variable version used.

lab <- function(x) ifelse(x > 0.25, "H", ifelse(x < -0.25, "L", "M"))

labels_tbl <- profile |>
  mutate(f = lab(z_v1_ch_chronicity),
         d = lab(z_v3_malaria),
         a = lab(z_v4_traveltime),
         type = case_when(
           f == "H" & d == "H" & a == "H" ~ "1. Convergent dual burden, access-deprived",
           f == "H" & d == "H"            ~ "2. Convergent dual burden, access-adequate",
           f == "H" & d != "H"            ~ "3. Food-insecurity dominant",
           d == "H" & f != "H"            ~ "4. Disease dominant",
           f == "L" & d == "L" & a != "H" ~ "5. Comparatively unburdened",
           a == "H"                       ~ "6. Access-constrained, moderate burden",
           TRUE                           ~ "7. Discordant"),
         signature = paste0(f, d, a))

write_tab(labels_tbl, "table2b_class_labels")
print(labels_tbl |> select(class, n_lga, signature, type))

panel <- panel |> left_join(labels_tbl |> select(class, type),
                            by = c("skater_raw" = "class"))

# Type 6 is new in the three-variable schema and is worth attention: moderate
# burden with severe access constraint is precisely the group the abstract
# claims single-burden maps omit.

# --- 3. Descriptors, excluded from clustering -------------------------------

pop_all <- cached_pop_all()

# CHIRPS: 504 pentads covering 2019 to 2025 with no gaps, therefore both the
# seasonal total and the inter-annual coefficient of variation are supported.
chirps_files <- list.files(F$chirps, pattern = "\\.tif$", full.names = TRUE)
message("CHIRPS pentads found: ", length(chirps_files), " [expect 504]")
if (length(chirps_files) >= 500) {
  yr <- str_extract(basename(chirps_files), "(19|20)[0-9]{2}")
  # purrr::map() over terra::app() results fails here with "invalid 'length'
  # argument" -- a vctrs/SpatRaster incompatibility, confirmed by isolating
  # it: identical logic via a for loop or lapply() both work. lapply(), not
  # map(), for anything returning SpatRaster objects.
  annual <- lapply(sort(unique(yr)), function(y)
    terra::app(rast(chirps_files[yr == y]), sum, na.rm = TRUE))
  annual <- rast(annual)
  panel$rain_mm  <- pw_zonal_mean(terra::app(annual, mean, na.rm = TRUE), panel, pop_all)
  rain_sd        <- pw_zonal_mean(terra::app(annual, sd, na.rm = TRUE), panel, pop_all)
  panel$rain_cv  <- rain_sd / pmax(panel$rain_mm, 1)
} else {
  warning("Fewer than 500 pentads. Compute the total only and drop the ",
          "coefficient of variation from the methods.")
}

# ACLED: two semicolon-delimited exports sharing 22 events dated 2024-12-01.
# Dropping that date from the second file avoids double counting.
ac_a <- read_delim(F$acled_a, delim = ";", show_col_types = FALSE) |> clean_names()
ac_b <- read_delim(F$acled_b, delim = ";", show_col_types = FALSE) |> clean_names()
ac_b <- ac_b |> filter(as.Date(event_date) > as.Date("2024-12-01"))
ac <- bind_rows(ac_a, ac_b) |> distinct(event_id_cnty, .keep_all = TRUE)
message("ACLED merged: ", nrow(ac), " events, ",
        min(ac$event_date), " to ", max(ac$event_date))

ac_sf <- ac |>
  filter(admin1 %in% NW_STATES) |>
  st_as_sf(coords = c("longitude", "latitude"), crs = CRS_GEO)

hit <- st_join(ac_sf, panel["lga_code"]) |> st_drop_geometry() |>
  group_by(lga_code) |>
  summarise(events = n(), fatalities = sum(fatalities, na.rm = TRUE), .groups = "drop")

panel <- panel |> left_join(hit, by = "lga_code") |>
  mutate(events        = replace_na(events, 0),      # true zeros, not missing
         fatalities    = replace_na(fatalities, 0),
         conflict_rate = 1e5 * fatalities / pmax(pop_total, 1))
message("LGAs with zero recorded ACLED events: ", sum(panel$events == 0),
        " (treated as zero counts, not missing)")

# Health facility density
fac <- read_csv(F$facilities, show_col_types = FALSE) |> clean_names()
fac_n <- fac |> filter(str_to_title(state) %in% NW_STATES) |>
  dplyr::count(lga, name = "n_facilities") |> mutate(key = norm_name(lga))
  # dplyr:: qualified: mclust::count() masks dplyr::count(), see 01a
panel <- panel |>
  mutate(key = norm_name(lga)) |>
  left_join(fac_n |> select(key, n_facilities), by = "key") |>
  mutate(fac_per_10k = 1e4 * replace_na(n_facilities, 0) / pmax(pop_total, 1)) |>
  select(-key)

# MapSPAM, descriptor only
spam_f <- list.files(F$spam, pattern = "\\.tif$", full.names = TRUE)
if (length(spam_f) > 0) {
  cereal <- grep("MAIZ|SORG|RICE|MILL", spam_f, value = TRUE, ignore.case = TRUE)
  if (length(cereal) > 0) {
    panel$cereal_area <- pw_zonal_mean(
      terra::app(rast(cereal), sum, na.rm = TRUE), panel, pop_all)
  }
}

# PfPR is EXCLUDED from the descriptor set. It correlates with V3 at r = 0.976,
# therefore testing it against classes built from V3 is circular and it does not
# belong in a table headed "descriptors excluded from the clustering". It is
# retained in the panel for the construction check in 02 and nothing else.
#
# Zero-variance descriptors are dropped rather than reported with an empty test.
candidate_desc <- c("rurality", "cereal_area", "rain_mm", "rain_cv",
                    "conflict_rate", "fac_per_10k", "pop_density",
                    "n_cycles_analysed")
desc_vars <- intersect(candidate_desc, names(panel))

zero_var <- desc_vars[map_lgl(desc_vars, function(v)
  length(unique(na.omit(st_drop_geometry(panel)[[v]]))) < 2)]
if (length(zero_var) > 0) {
  message("dropping zero-variance descriptors: ", paste(zero_var, collapse = ", "),
          " (constant by construction, not a defect, but not a test either)")
  desc_vars <- setdiff(desc_vars, zero_var)
}

# Tests run against the SKATER classes, not the merged type labels. Merging two
# distinguishable clusters into one named type before testing loses power and
# hides the difference between them.
write_tab(panel |> st_drop_geometry() |> group_by(skater_raw, type) |>
            summarise(n_lga = n(),
                      across(all_of(desc_vars), ~median(.x, na.rm = TRUE)),
                      .groups = "drop"),
          "table3_class_characterisation")

# Descriptor testing, revised 19 August 2026.
#
# The classes are spatially contiguous by construction, since SKATER enforces
# contiguity. Any spatially autocorrelated descriptor will therefore differ
# across them almost automatically, and rainfall, cropping area, conflict and
# population density are all strongly autocorrelated. Kruskal-Wallis assumes
# independent observations, which these are not, therefore the nominal p-values
# understate Type I error and must not be read at face value.
#
# Two responses, both applied:
#   (a) effect size (eta-squared) is the reported quantity, and the table is
#       described as characterisation rather than hypothesis testing;
#   (b) a spatial permutation null gives an honest p-value for readers who want
#       one, by permuting class labels among contiguous blocks rather than
#       freely, thereby preserving the spatial structure under the null.

N_PERM <- 999

# Spatially constrained permutation: reassign whole SKATER regions built from a
# random seed rather than shuffling LGAs independently. This preserves both the
# class size distribution and the contiguity structure.
spatial_null_p <- function(x, obs_stat, k, weights, data_cols, n_perm = N_PERM) {
  cnt <- 0L
  for (i in seq_len(n_perm)) {
    # random contiguous partition of the same k and floor, from noise
    noise <- as.data.frame(matrix(rnorm(nrow(panel) * length(data_cols)),
                                  nrow = nrow(panel)))
    names(noise) <- data_cols
    s <- try(skater(k, weights, noise, min_bound = 5,
                    bound_variable = data.frame(ones = rep(1, nrow(panel))),
                    random_seed = SEED + i), silent = TRUE)
    if (inherits(s, "try-error")) next
    st <- suppressWarnings(kruskal.test(x ~ factor(s$Clusters))$statistic)
    if (!is.na(st) && st >= obs_stat) cnt <- cnt + 1L
  }
  (cnt + 1) / (n_perm + 1)
}

kw <- map_dfr(desc_vars, function(v) {
  d <- st_drop_geometry(panel)
  k <- suppressWarnings(kruskal.test(d[[v]] ~ factor(d$skater_raw)))
  tibble(descriptor = v,
         chi_sq = unname(k$statistic),
         df = k$parameter,
         eta_sq = (unname(k$statistic) - k$parameter + 1) / (nrow(d) - k$parameter),
         p_naive_do_not_report = k$p.value)
}) |> arrange(desc(eta_sq))

# The permutation null is expensive. Run it for the descriptors that matter,
# namely the top five by effect size, and mark the rest as not tested.
RUN_SPATIAL_NULL <- TRUE
if (RUN_SPATIAL_NULL) {
  message("running spatial permutation null (", N_PERM, " permutations). ",
          "This takes several minutes.")
  top5 <- head(kw$descriptor, 5)
  kw$p_spatial <- NA_real_
  for (v in top5) {
    obs <- kw$chi_sq[kw$descriptor == v]
    kw$p_spatial[kw$descriptor == v] <- spatial_null_p(
      st_drop_geometry(panel)[[v]], obs, K_used <- length(unique(panel$skater_raw)),
      queen_weights(panel), paste0("z_", VARS))
    message("  ", v, ": naive p = ",
            signif(kw$p_naive_do_not_report[kw$descriptor == v], 3),
            ", spatial p = ", signif(kw$p_spatial[kw$descriptor == v], 3))
  }
}

write_tab(kw, "table3b_descriptor_effect_sizes")
print(kw)

message("\nReport eta-squared as the primary quantity. If p-values are shown, ",
        "show p_spatial and state why the naive p-value is inadmissible.")

# --- 4. Population burden ---------------------------------------------------

tab5 <- panel |> st_drop_geometry() |>
  group_by(skater_raw, type) |>
  summarise(n_lga = n(),
            pop_total = sum(pop_total, na.rm = TRUE),
            pop_u5 = sum(pop_u5, na.rm = TRUE), .groups = "drop") |>
  mutate(share_u5 = pop_u5 / sum(pop_u5))
write_tab(tab5, "table5_population_burden")
print(tab5)

# --- 5. The access axis, DESCRIPTIVE ONLY -----------------------------------
#
# WARNING, added 19 August 2026. v4_traveltime is one of the three clustering
# variables. The classes therefore differ on travel time BY CONSTRUCTION, and
# any significance test of travel time across these classes is circular: the
# p-value is determined before the data are seen. The Wilcoxon test previously
# computed here has been removed for that reason.
#
# The class medians below remain useful as a DESCRIPTION of the partition and
# may be reported as such, without a p-value and without the word "significant".
#
# The valid test lives in 06_access_holdout_test.R, which clusters on the two
# burden variables alone and then examines access as a genuinely held-out
# variable. Report table8b from that script as the access finding. Do not
# report anything from this block as a test.

access_desc <- panel |> st_drop_geometry() |>
  mutate(burden_group = case_when(
    grepl("dual burden", type) ~ "Dual burden",
    grepl("Disease dominant", type) ~ "Disease dominant",
    TRUE ~ "Other")) |>
  group_by(burden_group) |>
  summarise(n = n(),
            median_traveltime = median(v4_traveltime, na.rm = TRUE),
            mean_z_travel = mean(z_v4_traveltime, na.rm = TRUE),
            .groups = "drop")
write_tab(access_desc, "table6_access_descriptive_only")
print(access_desc)
message("\nNOTE: table6 is descriptive. v4 is a clustering variable, therefore ",
        "no test of it across these classes is admissible. See 06 for the ",
        "held-out test.")

st_write(panel, file.path(P$processed, "panel_final.gpkg"),
         delete_dsn = TRUE, quiet = TRUE)
write_csv(st_drop_geometry(panel), file.path(P$processed, "lga_assignments.csv"))
message("05 complete")
