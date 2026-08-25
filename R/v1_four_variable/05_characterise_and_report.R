# 05_characterise_and_report.R -----------------------------------------------
# Class profiles, labelling, characterisation on excluded descriptors, and the
# population burden figure that the abstract actually needs.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel_clustered.gpkg"), quiet = TRUE)
meta  <- readRDS(file.path(P$interim, "cluster_meta.rds"))
K     <- meta$K

# --- 1. Class profiles, Table 2 --------------------------------------------

profile <- panel %>%
  st_drop_geometry() %>%
  group_by(class = skater_raw) %>%
  summarise(n_lga = n(),
            across(all_of(paste0("z_", VARS)), mean),
            .groups = "drop")

write_tab(profile, "table2_class_profiles")
print(profile)

# --- 2. Automatic labelling -------------------------------------------------
# Rule-based so that it is reproducible rather than narrated after the fact.
# High means class mean above +0.25 SD; low means below -0.25 SD.

lab <- function(x) ifelse(x > 0.25, "H", ifelse(x < -0.25, "L", "M"))

labels_tbl <- profile %>%
  mutate(
    f = lab(z_v1_ch_chronicity),
    n = lab(z_v2_amn),
    d = lab(z_v3_malaria),
    a = lab(z_v4_traveltime),
    burden_n = (f == "H") + (n == "H") + (d == "H"),
    type = case_when(
      burden_n >= 2 & a == "H" ~ "1. Convergent dual burden, access-deprived",
      burden_n >= 2            ~ "2. Convergent dual burden, access-adequate",
      f == "H" & d != "H"      ~ "3. Food-insecurity dominant",
      d == "H" & f != "H"      ~ "4. Disease dominant",
      burden_n == 0 & a != "H" ~ "5. Comparatively unburdened",
      TRUE                     ~ "6. Discordant"
    ),
    signature = paste0(f, n, d, a)
  )

write_tab(labels_tbl, "table2b_class_labels")
print(labels_tbl %>% select(class, n_lga, signature, type))

panel <- panel %>% left_join(labels_tbl %>% select(class, type),
                             by = c("skater_raw" = "class"))

# --- 3. Characterisation on descriptors excluded from the clustering --------
# Load only what exists. Each of these is a post-hoc descriptor, never an input.

desc_paths <- list(
  conflict = file.path(P$raw, "acled", "acled_nigeria.csv"),
  crop     = file.path(P$raw, "mapspam", "spam_cereal_harvested_area.tif"),
  rain     = file.path(P$raw, "chirps", "chirps_annual_mean.tif"),
  facility = file.path(P$raw, "grid3", "health_facilities.csv")
)

pop_all <- rast(file.path(P$raw, "worldpop", "nga_ppp_2025_100m.tif"))

if (file.exists(desc_paths$crop)) {
  panel$cereal_area <- pw_zonal_mean(rast(desc_paths$crop), panel, pop_all)
}
if (file.exists(desc_paths$rain)) {
  panel$rain_mm <- pw_zonal_mean(rast(desc_paths$rain), panel, pop_all)
}
if (file.exists(desc_paths$conflict)) {
  ac <- read_csv(desc_paths$conflict, show_col_types = FALSE) %>%
    clean_names() %>%
    filter(admin1 %in% NW_STATES, year >= 2019) %>%
    st_as_sf(coords = c("longitude", "latitude"), crs = CRS_GEO)
  hit <- st_join(ac, panel["lga_code"]) %>% st_drop_geometry() %>%
    group_by(lga_code) %>%
    summarise(events = n(), fatalities = sum(fatalities, na.rm = TRUE), .groups = "drop")
  panel <- panel %>% left_join(hit, by = "lga_code") %>%
    mutate(events = replace_na(events, 0),
           fatalities = replace_na(fatalities, 0),
           conflict_rate = 1e5 * fatalities / pmax(pop_total, 1))
}
if (file.exists(desc_paths$facility)) {
  fac <- read_csv(desc_paths$facility, show_col_types = FALSE) %>% clean_names() %>%
    st_as_sf(coords = c("longitude", "latitude"), crs = CRS_GEO)
  fhit <- st_join(fac, panel["lga_code"]) %>% st_drop_geometry() %>%
    count(lga_code, name = "n_facilities")
  panel <- panel %>% left_join(fhit, by = "lga_code") %>%
    mutate(fac_per_10k = 1e4 * replace_na(n_facilities, 0) / pmax(pop_total, 1))
}

desc_vars <- intersect(c("rurality", "pfpr210", "cereal_area", "rain_mm",
                         "conflict_rate", "fac_per_10k", "pop_density"),
                       names(panel))

tab3 <- panel %>% st_drop_geometry() %>%
  group_by(type) %>%
  summarise(n_lga = n(), across(all_of(desc_vars), ~median(.x, na.rm = TRUE)),
            .groups = "drop")
write_tab(tab3, "table3_class_characterisation")

# Kruskal-Wallis across classes, reported with effect size not p alone
kw <- purrr::map_dfr(desc_vars, function(v) {
  d <- st_drop_geometry(panel)
  k <- kruskal.test(d[[v]] ~ factor(d$type))
  tibble(descriptor = v, chi_sq = unname(k$statistic), df = k$parameter,
         p = k$p.value,
         eta_sq = (unname(k$statistic) - k$parameter + 1) /
                  (nrow(d) - k$parameter))
})
write_tab(kw, "table3b_kruskal")
print(kw)

# --- 4. Population burden, Table 5 -----------------------------------------
# This is the policy output and it belongs in the abstract.

tab5 <- panel %>% st_drop_geometry() %>%
  group_by(type) %>%
  summarise(n_lga = n(),
            pop_total = sum(pop_total, na.rm = TRUE),
            pop_u5    = sum(pop_u5, na.rm = TRUE),
            .groups = "drop") %>%
  mutate(share_u5 = pop_u5 / sum(pop_u5))
write_tab(tab5, "table5_population_burden")
print(tab5)

st_write(panel, file.path(P$processed, "panel_final.gpkg"),
         delete_dsn = TRUE, quiet = TRUE)
write_csv(st_drop_geometry(panel), file.path(P$processed, "lga_assignments.csv"))
message("05 complete. LGA-level assignments written for the supplement.")
