# 01_build_layers.R ----------------------------------------------------------
# Boundaries, name crosswalk, V1, V3, V4, population, rurality inputs.
# Requires 01a_ch_diagnostic.R to have passed its gates first.

source(here::here("R", "00_setup.R"))

diag <- readRDS(file.path(P$interim, "ch_diagnostic.rds"))
KEPT_CYCLES <- diag$kept_cycles
message("building V1 from ", length(KEPT_CYCLES), " current-period cycles")

# --- 1. Boundaries ----------------------------------------------------------
# NGA_LGA_Boundaries_2.geodatabase (774 rows, no revision clutter) is the
# clean *attribute* source, but its geometry is not GDAL-readable (Esri's
# ST_Geometry mobile-geodatabase encoding; confirmed on two GDAL builds, see
# 00_setup.R). Spatial source is the superseded SpatiaLite checkout instead,
# which reads geometry correctly, filtered to current (non-historical)
# revisions. Its lgacode values were confirmed identical to the clean
# geodatabase's by direct comparison, so nothing about LGA identity changes.

message("layers in boundary source:")
print(st_layers(F$lga_boundary)$name)

lga_raw <- st_read(F$lga_boundary, layer = "boundary_vacclgas", quiet = TRUE) |>
  clean_names()

message("rows before revision filter: ", nrow(lga_raw))
lga <- lga_raw |>
  filter(is.na(trunk_rev_end)) |>
  mutate(state = unname(STATE_CODE_MAP[statecode])) |>
  filter(state %in% NW_STATES) |>
  st_make_valid() |>
  transmute(state, lga = lganame, lga_code = lgacode)

message("LGAs in frame: ", nrow(lga), " (expected ", EXPECTED_N_LGA, ")")
stopifnot(nrow(lga) == EXPECTED_N_LGA)

nb_check <- poly2nb(lga, queen = TRUE)
if (any(card(nb_check) == 0)) {
  warning("Islands under queen contiguity: ",
          paste(lga$lga[card(nb_check) == 0], collapse = ", "),
          ". Handle explicitly in 04.")
}
st_write(lga, file.path(P$interim, "lga_nw.gpkg"), delete_dsn = TRUE, quiet = TRUE)

# --- 2. Name crosswalk ------------------------------------------------------
# The operational wards geodatabase carries lga_alt_names. Use it before
# resorting to fuzzy matching, since alternate names are authoritative and
# Jaro-Winkler distance is not.

alt_lookup <- tryCatch({
  w <- st_read(F$ward_gdb, quiet = TRUE) |> clean_names() |> st_drop_geometry()
  ac <- intersect(c("lga_alt_names", "lga_alt_name"), names(w))[1]
  lc <- intersect(c("lga_code", "lgacode", "adm2_pcode"), names(w))[1]
  if (is.na(ac) || is.na(lc)) {
    message("alt-name columns not found in ward geodatabase; skipping")
    NULL
  } else {
    w |>
      distinct(lga_code = .data[[lc]], alts = .data[[ac]]) |>
      filter(!is.na(alts), alts != "") |>
      separate_rows(alts, sep = "[|,;]") |>
      mutate(key = norm_name(alts)) |>
      filter(key != "") |>
      distinct(lga_code, key)
  }
}, error = function(e) { message("ward gdb read failed: ", e$message); NULL })

if (!is.null(alt_lookup)) message("alternate-name keys available: ", nrow(alt_lookup))

# --- 3. Cadre Harmonise, V1 -------------------------------------------------

ch <- read_excel(F$ch_xlsx) |>
  clean_names() |>
  filter(adm0_name %in% c("Nigeria", "NIGERIA", "nigeria"),
         adm1_name %in% NW_STATES) |>
  filter(!is.na(adm2_name)) |>   # blank-row artefacts, see 01a_ch_diagnostic.R
  mutate(cycle_id = paste0(exercise_year, "_", reference_label),
         chtype   = str_to_lower(chtype)) |>
  filter(cycle_id %in% KEPT_CYCLES)

ch_cycle <- ch |>
  group_by(adm1_name, adm2_name, adm2_pcod2, cycle_id) |>
  summarise(
    pop_total    = sum(population, na.rm = TRUE),
    pop_p3plus   = sum(population[phase_class >= 3], na.rm = TRUE),
    phase_class  = suppressWarnings(max(phase_class, na.rm = TRUE)),
    .groups = "drop"
  ) |>
  mutate(share_p3plus = pop_p3plus / pmax(pop_total, 1))

# Matching, three passes: pcode, then exact normalised name, then alt names.
grid_names <- lga |> st_drop_geometry() |> mutate(key = norm_name(lga))

m1 <- ch_cycle |>
  inner_join(grid_names |> select(lga_code), by = c("adm2_pcod2" = "lga_code")) |>
  mutate(lga_code = adm2_pcod2, match_route = "pcode")

rest <- anti_join(ch_cycle, m1, by = c("adm2_pcod2", "cycle_id"))

m2 <- rest |>
  mutate(key = norm_name(adm2_name)) |>
  inner_join(grid_names |> select(state, key, lga_code),
             by = c("adm1_name" = "state", "key")) |>
  mutate(match_route = "name") |>
  select(-key)

rest2 <- anti_join(rest, m2, by = c("adm2_name", "cycle_id"))

m3 <- if (!is.null(alt_lookup) && nrow(rest2) > 0) {
  rest2 |>
    mutate(key = norm_name(adm2_name)) |>
    inner_join(alt_lookup, by = "key") |>
    mutate(match_route = "alt_name") |>
    select(-key)
} else rest2[0, ] |> mutate(lga_code = character(0), match_route = character(0))

rest3 <- anti_join(rest2, m3, by = c("adm2_name", "cycle_id"))

# Manual crosswalk, hand-resolved from a previous run's name_mismatches.csv.
# Exact (adm1_name, adm2_name) match -- case-sensitive, since the workbook
# itself is inconsistent on case for at least one LGA across cycles.
crosswalk_path <- file.path(P$raw, "crosswalk_ch_grid3.csv")
m4 <- if (file.exists(crosswalk_path) && nrow(rest3) > 0) {
  cw <- read_csv(crosswalk_path, show_col_types = FALSE) |>
    mutate(lga_code = as.character(lga_code))
  rest3 |>
    inner_join(cw, by = c("adm1_name", "adm2_name")) |>
    mutate(match_route = "manual_crosswalk")
} else rest3[0, ] |> mutate(lga_code = character(0), match_route = character(0))

matched <- bind_rows(m1, m2, m3, m4)
unmatched <- anti_join(ch_cycle, matched, by = c("adm2_name", "cycle_id")) |>
  distinct(adm1_name, adm2_name, adm2_pcod2)

message("match routes: ", paste(names(table(matched$match_route)),
                                table(matched$match_route),
                                sep = "=", collapse = ", "))

if (nrow(unmatched) > 0) {
  suggest <- unmatched |>
    mutate(key = norm_name(adm2_name)) |>
    rowwise() |>
    mutate(
      cand = { pool <- grid_names |> filter(state == adm1_name)
               if (nrow(pool) == 0) NA_character_
               else pool$lga[which.min(stringdist(key, pool$key, method = "jw"))] },
      dist = { pool <- grid_names |> filter(state == adm1_name)
               if (nrow(pool) == 0) NA_real_
               else min(stringdist(key, pool$key, method = "jw")) }
    ) |> ungroup()
  write_csv(suggest, file.path(P$interim, "name_mismatches.csv"))
  stop(nrow(unmatched), " unmatched CH names. Fuzzy suggestions written to ",
       "data/interim/name_mismatches.csv. Resolve into ",
       "data/raw/crosswalk_ch_grid3.csv (columns: adm1_name, adm2_name, ",
       "lga_code) and rerun.")
}

# V1: per-LGA denominator, being cycles in which that LGA was actually analysed.
v1 <- matched |>
  group_by(lga_code) |>
  summarise(
    n_cycles_analysed = n_distinct(cycle_id),
    v1_ch_chronicity  = mean(share_p3plus, na.rm = TRUE),
    v1_freq_p3plus    = mean(phase_class >= 3, na.rm = TRUE),
    .groups = "drop"
  )

message("V1 built. cycles per LGA: min ", min(v1$n_cycles_analysed),
        ", median ", median(v1$n_cycles_analysed),
        ", max ", max(v1$n_cycles_analysed))

# --- 4. Population, WorldPop v2.0 ------------------------------------------
# No single total raster exists in v2.0. Derive it by summing the 36 atomic
# age-sex bands. Tested total: 216,678,337 nationally.

pop_all <- cached_pop_all()
nat_total <- unname(global(pop_all, "sum", na.rm = TRUE)[1, 1])
message("derived national total: ", format(round(nat_total), big.mark = ","),
        "  [expect ~216,678,337]")
if (abs(nat_total - 216678337) / 216678337 > 0.02) {
  warning("Derived total differs from the tested figure by more than 2 per cent. ",
          "Check that exactly the 36 atomic bands were summed and no aggregate ",
          "was included, which would double-count.")
}

# Under-five: the four atomic bands f0, f1, m0, m1 in WorldPop's scheme cover
# 0 and 1-4. Confirm against the v2.0 README before relying on this.
atomic <- list.files(F$wp_dir, pattern = "^NGA_population_v2_0_agesex_[fm][0-9]+\\.tif$",
                     full.names = TRUE)
u5_files <- grep("_(f0|f1|m0|m1)\\.tif$", atomic, value = TRUE)
message("under-five bands used: ", paste(basename(u5_files), collapse = ", "))
stopifnot(length(u5_files) == 4)
pop_u5 <- terra::app(rast(u5_files), sum, na.rm = TRUE)

pop_tab <- tibble(
  lga_code  = lga$lga_code,
  pop_total = exact_extract(pop_all, lga, "sum", progress = FALSE),
  pop_u5    = exact_extract(pop_u5,  lga, "sum", progress = FALSE)
)

# --- 5. Malaria, V3 ---------------------------------------------------------
# Incidence is V3. Parasite rate is the independent cross-check and must not
# substitute for it.

inc_file <- list.files(F$map_inc, pattern = paste0(MAP_YEAR, "\\.tiff?$"),
                       full.names = TRUE)
pfpr_file <- list.files(F$map_pfpr, pattern = paste0(MAP_YEAR, "\\.tiff?$"),
                        full.names = TRUE)
stopifnot(length(inc_file) == 1, length(pfpr_file) == 1)

inc_r  <- rast(inc_file)[[MAP_MEAN_BAND]]
pfpr_r <- rast(pfpr_file)[[MAP_MEAN_BAND]]

# Guard against the two surfaces being the same file by mistake.
diff_check <- global(abs(inc_r - pfpr_r), "mean", na.rm = TRUE)[1, 1]
message("mean |incidence - pfpr| = ", signif(diff_check, 3),
        "  [expect ~0.047; zero means the same raster was loaded twice]")
stopifnot(diff_check > 1e-6)

v3 <- tibble(
  lga_code   = lga$lga_code,
  v3_malaria = pw_zonal_mean(inc_r,  lga, pop_all),
  pfpr210    = pw_zonal_mean(pfpr_r, lga, pop_all)
)

# --- 6. Accessibility, V4 ---------------------------------------------------
# Global rasters, clip before extracting or the zonal step is needlessly slow.

bb <- st_bbox(st_transform(lga, CRS_GEO))
tt_walk <- crop(rast(F$tt_walk), ext(bb[1], bb[3], bb[2], bb[4]))
tt_moto <- crop(rast(F$tt_moto), ext(bb[1], bb[3], bb[2], bb[4]))

v4 <- tibble(
  lga_code      = lga$lga_code,
  v4_traveltime = pw_zonal_mean(tt_walk, lga, pop_all),
  tt_motorised  = pw_zonal_mean(tt_moto, lga, pop_all)
)

# --- 7. Rurality inputs -----------------------------------------------------
# Settlement extents v3.1 retains the Built-up Area / Small Settlement Area /
# Hamlet typology. An earlier claim that v4.1 replaced this with a degree-of-
# urbanisation scheme was checked against the files and does not hold.
# Travel time is excluded here: it is a clustering variable, and including it
# would make the residualisation test circular.

# Read raw first, no validity fix yet: settlement extents is a national file
# (745,191 features), and st_make_valid() on all of them before filtering
# down to the small "Built-up Area" subset within just the 186-LGA study
# area -- the only part this section actually uses -- wastes a large amount
# of time repairing geometries that get discarded immediately after. Filter
# by type, then spatially to the study area (both cheap, no topology fixing
# needed for either), and only then validate what actually survives.
settle_raw <- st_read(F$settle, quiet = TRUE) |> clean_names()
type_col <- intersect(c("type", "extent_type", "classification"), names(settle_raw))[1]
stopifnot(!is.na(type_col))
message("settlement types present: ",
        paste(unique(settle_raw[[type_col]]), collapse = ", "))

# st_area(geometry) by literal column name fails: the boundary source's
# active geometry column is "geom" (from SpatiaLite), not "geometry", and
# st_intersection() below produces yet another sf object whose column name
# isn't guaranteed either way. st_area() dispatches on the sf object itself
# and finds the active geometry column regardless of its name, so compute
# outside mutate() rather than reference a column name that may not exist.
lga_proj <- st_transform(lga, CRS_PROJ)
lga_proj$area_km2 <- as.numeric(st_area(lga_proj)) / 1e6
study_bbox <- st_as_sfc(st_bbox(lga_proj))

built <- settle_raw |>
  filter(str_detect(str_to_lower(.data[[type_col]]), "built")) |>
  st_transform(CRS_PROJ) |>
  st_filter(study_bbox, .predicate = st_intersects) |>
  st_make_valid()

built_x_lga <- st_intersection(built, lga_proj)
built_x_lga$a <- as.numeric(st_area(built_x_lga))
built_share <- built_x_lga |>
  st_drop_geometry() |>
  group_by(lga_code) |>
  summarise(built_km2 = sum(a) / 1e6, .groups = "drop")

built$a <- as.numeric(st_area(built))
urban_centres <- built |>
  filter(a > 5e6) |>
  st_centroid()

cent <- st_centroid(lga_proj)
dist_urban <- as.numeric(apply(st_distance(cent, urban_centres), 1, min)) / 1000

rurality_inputs <- lga_proj |>
  st_drop_geometry() |>
  select(lga_code, area_km2) |>
  mutate(dist_urban = dist_urban) |>
  left_join(pop_tab, by = "lga_code") |>
  left_join(built_share, by = "lga_code") |>
  mutate(built_km2   = replace_na(built_km2, 0),
         pop_density = pop_total / area_km2,
         built_share = built_km2 / area_km2)

# --- 8. Write ---------------------------------------------------------------

layers <- lga |>
  st_drop_geometry() |>
  left_join(v1, by = "lga_code") |>
  left_join(v3, by = "lga_code") |>
  left_join(v4, by = "lga_code") |>
  left_join(pop_tab, by = "lga_code") |>
  left_join(rurality_inputs |> select(lga_code, area_km2, pop_density,
                                      built_share, dist_urban),
            by = "lga_code")

write_csv(layers, file.path(P$interim, "layers_raw.csv"))
message("layers written: ", nrow(layers), " rows, ",
        sum(complete.cases(layers[VARS])), " complete on all three variables")
