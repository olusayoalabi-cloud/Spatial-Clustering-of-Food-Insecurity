# 01_build_layers.R ----------------------------------------------------------
# Boundaries, the CH-to-GRID3 name crosswalk, and V1 to V4.
# This is the script that will consume most of weeks 1 and 2.

source(here::here("R", "00_setup.R"))

# --- 1. Boundaries ----------------------------------------------------------

lga <- st_read(file.path(P$raw, "boundaries", "grid3_nga_lga.gpkg"), quiet = TRUE) %>%
  clean_names() %>%
  filter(statename %in% NW_STATES) %>%
  transmute(
    state    = statename,
    lga      = lganame,
    lga_code = lgacode,
    geom     = geom
  ) %>%
  st_make_valid()

message("LGAs in frame: ", nrow(lga), " (expected ", EXPECTED_N_LGA, ")")
if (nrow(lga) != EXPECTED_N_LGA) {
  warning("LGA count differs from expectation. Investigate before proceeding, ",
          "do not silently adjust EXPECTED_N_LGA.")
}

# Check contiguity is a single connected component. An island breaks SKATER.
nb_check <- poly2nb(lga, queen = TRUE)
if (any(card(nb_check) == 0)) {
  warning("Islands present: ", paste(lga$lga[card(nb_check) == 0], collapse = ", "),
          ". Handle explicitly in 04, do not let rgeoda decide for you.")
}

st_write(lga, file.path(P$interim, "lga_nw.gpkg"), delete_dsn = TRUE, quiet = TRUE)

# --- 2. Cadre Harmonise: V1, chronicity -------------------------------------
# The HDX 'cadre-harmonise' extract is long format, one row per admin2 x cycle
# x phase, with population counts. Column names have changed between releases;
# inspect before trusting the block below.

ch_raw <- read_csv(file.path(P$raw, "ch", "cadre_harmonise.csv"),
                   show_col_types = FALSE) %>%
  clean_names() %>%
  filter(adm0_name %in% c("Nigeria", "NIGERIA"),
         adm1_name %in% NW_STATES)

# Reduce to one row per LGA x cycle: the phase, and the share of population in
# phase 3 or above. Prefer the population share; the headline phase discards
# information and is more sensitive to the consensus process.
ch_cycle <- ch_raw %>%
  mutate(cycle_id = paste0(reference_year, "_", reference_label)) %>%
  group_by(adm1_name, adm2_name, cycle_id) %>%
  summarise(
    pop_total   = sum(population, na.rm = TRUE),
    pop_p3plus  = sum(population[phase_class >= 3], na.rm = TRUE),
    phase_class = max(phase_class, na.rm = TRUE),
    .groups = "drop"
  ) %>%
  mutate(share_p3plus = pop_p3plus / pmax(pop_total, 1))

# --- 3. Name reconciliation -------------------------------------------------
# Attempt exact match on normalised names, then fuzzy, then hand crosswalk.

xwalk_file <- file.path(P$raw, "crosswalk_ch_grid3.csv")

ch_names   <- ch_cycle %>% distinct(adm1_name, adm2_name) %>%
  mutate(key = norm_name(adm2_name))
grid_names <- lga %>% st_drop_geometry() %>%
  mutate(key = norm_name(lga))

matched <- inner_join(ch_names, grid_names, by = c("adm1_name" = "state", "key"))
unmatched <- anti_join(ch_names, matched, by = c("adm1_name", "adm2_name"))

if (nrow(unmatched) > 0) {
  # nearest fuzzy candidate within the same state, as a suggestion only
  suggest <- unmatched %>%
    rowwise() %>%
    mutate(
      cand = {
        pool <- grid_names %>% filter(state == adm1_name)
        d <- stringdist(key, pool$key, method = "jw")
        if (length(d) == 0) NA_character_ else pool$lga[which.min(d)]
      },
      dist = {
        pool <- grid_names %>% filter(state == adm1_name)
        d <- stringdist(key, pool$key, method = "jw")
        if (length(d) == 0) NA_real_ else min(d)
      }
    ) %>% ungroup()
  write_csv(suggest, file.path(P$interim, "name_mismatches.csv"))
  message(nrow(unmatched), " unmatched CH names written to data/interim/name_mismatches.csv. ",
          "Resolve by hand into data/raw/crosswalk_ch_grid3.csv with columns ",
          "adm1_name, adm2_name, lga_code, then rerun.")
}

if (file.exists(xwalk_file)) {
  xw <- read_csv(xwalk_file, show_col_types = FALSE)
  ch_cycle <- ch_cycle %>%
    left_join(xw, by = c("adm1_name", "adm2_name")) %>%
    left_join(matched %>% select(adm1_name, adm2_name, lga_code_auto = lga_code),
              by = c("adm1_name", "adm2_name")) %>%
    mutate(lga_code = coalesce(lga_code, lga_code_auto)) %>%
    select(-lga_code_auto)
} else {
  ch_cycle <- ch_cycle %>%
    left_join(matched %>% select(adm1_name, adm2_name, lga_code),
              by = c("adm1_name", "adm2_name"))
}

stopifnot(!any(is.na(ch_cycle$lga_code)))   # GATE: week 1 must clear this

# V1: proportion of analysed cycles in which the LGA was Phase 3 or above,
# and the mean population share in Phase 3 or above. Primary is the latter.
v1 <- ch_cycle %>%
  group_by(lga_code) %>%
  summarise(
    n_cycles          = n(),
    v1_freq_p3plus    = mean(phase_class >= 3),
    v1_ch_chronicity  = mean(share_p3plus, na.rm = TRUE),
    .groups = "drop"
  )

# --- 4. IPC Acute Malnutrition: V2 ------------------------------------------
# AMN domains are coarser than LGAs. Where a domain covers several LGAs, every
# LGA in it inherits the domain value. This induces artificial within-domain
# homogeneity and MUST be reported. Record the domain id so that the effect can
# be quantified later by comparing within- and between-domain variance.

amn <- read_csv(file.path(P$raw, "ipc_amn", "ipc_amn_nw.csv"), show_col_types = FALSE) %>%
  clean_names() %>%
  select(amn_domain, lga_code, amn_phase, gam_estimate)

v2 <- amn %>%
  group_by(lga_code) %>%
  summarise(
    amn_domain = first(amn_domain),
    v2_amn     = max(amn_phase, na.rm = TRUE),
    gam_pct    = mean(gam_estimate, na.rm = TRUE),
    .groups = "drop"
  )

# --- 5. Population, WorldPop ------------------------------------------------

pop_all <- rast(file.path(P$raw, "worldpop", "nga_ppp_2025_100m.tif"))
pop_u5  <- rast(file.path(P$raw, "worldpop", "nga_u5_2025_100m.tif"))

pop_tab <- tibble(
  lga_code = lga$lga_code,
  pop_total = exact_extract(pop_all, lga, "sum", progress = FALSE),
  pop_u5    = exact_extract(pop_u5,  lga, "sum", progress = FALSE)
)

# --- 6. Malaria: V3 ---------------------------------------------------------
# Primary is the MAP incidence surface, population weighted. If the DHIS2
# extract arrives, run 01b_dhis2_adjust.R and swap the column; the rest of the
# pipeline is agnostic to which source populates v3_malaria.

map_inc <- rast(file.path(P$raw, "map", "map_incidence_latest.tif"))
map_pfpr <- rast(file.path(P$raw, "map", "map_pfpr210_latest.tif"))

v3 <- tibble(
  lga_code    = lga$lga_code,
  v3_malaria  = pw_zonal_mean(map_inc,  lga, pop_all),
  pfpr210     = pw_zonal_mean(map_pfpr, lga, pop_all)   # kept as a cross-check
)

# --- 7. Accessibility: V4 ---------------------------------------------------
# Walking-only friction surface. The motorised surface understates the
# constraint on the households this study is about, therefore walking is
# primary and motorised is a sensitivity run only.

tt_walk <- rast(file.path(P$raw, "accessibility", "traveltime_walking.tif"))
tt_moto <- rast(file.path(P$raw, "accessibility", "traveltime_motorised.tif"))

v4 <- tibble(
  lga_code      = lga$lga_code,
  v4_traveltime = pw_zonal_mean(tt_walk, lga, pop_all),
  tt_motorised  = pw_zonal_mean(tt_moto, lga, pop_all)
)

# --- 8. Rurality inputs -----------------------------------------------------
# Deliberately excludes travel time, which is a clustering variable. Including
# it would make the residualisation test circular.

settle <- st_read(file.path(P$raw, "grid3", "settlement_extents.gpkg"), quiet = TRUE) %>%
  st_make_valid() %>% st_transform(CRS_PROJ)

lga_proj <- st_transform(lga, CRS_PROJ) %>% mutate(area_km2 = as.numeric(st_area(.)) / 1e6)

built_share <- st_intersection(settle %>% filter(type == "Built-up Area"), lga_proj) %>%
  mutate(a = as.numeric(st_area(.))) %>%
  st_drop_geometry() %>%
  group_by(lga_code) %>% summarise(built_km2 = sum(a) / 1e6, .groups = "drop")

urban_centres <- settle %>% filter(type == "Built-up Area") %>%
  mutate(a = as.numeric(st_area(.))) %>% filter(a > 5e6) %>% st_centroid()

rurality_inputs <- lga_proj %>%
  st_drop_geometry() %>%
  select(lga_code, area_km2) %>%
  left_join(pop_tab, by = "lga_code") %>%
  left_join(built_share, by = "lga_code") %>%
  mutate(
    built_km2   = replace_na(built_km2, 0),
    pop_density = pop_total / area_km2,
    built_share = built_km2 / area_km2,
    dist_urban  = as.numeric(st_distance(st_centroid(lga_proj),
                                         urban_centres) %>% apply(1, min)) / 1000
  )

# --- 9. Write ---------------------------------------------------------------

layers <- lga %>%
  st_drop_geometry() %>%
  left_join(v1, by = "lga_code") %>%
  left_join(v2, by = "lga_code") %>%
  left_join(v3, by = "lga_code") %>%
  left_join(v4, by = "lga_code") %>%
  left_join(pop_tab, by = "lga_code") %>%
  left_join(rurality_inputs %>% select(lga_code, area_km2, pop_density,
                                       built_share, dist_urban),
            by = "lga_code")

write_csv(layers, file.path(P$interim, "layers_raw.csv"))
message("layers written: ", nrow(layers), " rows, ",
        sum(complete.cases(layers[VARS])), " complete on all four variables")
