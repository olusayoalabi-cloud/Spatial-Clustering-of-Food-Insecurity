# 00_setup.R -----------------------------------------------------------------
# THREE-VARIABLE SPECIFICATION, revised 18 August 2026.
# V2 (nutrition) removed: IPC AMN excludes Kaduna and Kano, being 67 of the 186
# LGAs. Retaining V2 would have required dropping to 119 largely rural LGAs,
# which destroys the rurality test the paper rests on.
# The four-variable scripts are archived under R/v1_four_variable/.
#
# Sourced by every other script. Do not run standalone.

suppressPackageStartupMessages({
  library(sf); library(terra); library(exactextractr)
  library(dplyr); library(tidyr); library(readr); library(readxl); library(stringr)
  library(stringdist); library(janitor); library(here); library(purrr)
  library(spdep); library(rgeoda); library(ClustGeo); library(mclust)
  library(ggplot2); library(tmap); library(patchwork); library(clue)
})

SEED <- 20260901
set.seed(SEED)
sf_use_s2(FALSE)

P <- list(
  raw       = here("data", "raw"),
  interim   = here("data", "interim"),
  processed = here("data", "processed"),
  fig       = here("outputs", "figures"),
  tab       = here("outputs", "tables")
)
invisible(lapply(P, dir.create, recursive = TRUE, showWarnings = FALSE))

# Study frame ----------------------------------------------------------------
NW_STATES <- c("Jigawa", "Kaduna", "Kano", "Katsina", "Kebbi", "Sokoto", "Zamfara")
EXPECTED_N_LGA <- 186
CRS_GEO  <- 4326
CRS_PROJ <- 26392

# statecode -> full name, for the boundary source below. Confirmed against
# the full statecode list in the file (37 codes, one per state plus FCT).
STATE_CODE_MAP <- c(JI = "Jigawa", KD = "Kaduna", KN = "Kano", KT = "Katsina",
                     KB = "Kebbi", SO = "Sokoto", ZA = "Zamfara")

# Cadre Harmonise window -----------------------------------------------------
# Coverage for the seven states ran at 5 to 7 LGAs per cycle before 2019,
# reaching 186 only from the 2019 September to December "current" cycle.
# Everything earlier is excluded. Only chtype "current" is used; the 2026
# exercise present in the file is "projected" only.
CH_START_YEAR <- 2019
CH_TYPE_KEEP  <- "current"

# Clustering variables -------------------------------------------------------
VARS <- c("v1_ch_chronicity", "v3_malaria", "v4_traveltime")
VAR_LABELS <- c(
  v1_ch_chronicity = "Food insecurity chronicity",
  v3_malaria       = "Malaria incidence",
  v4_traveltime    = "Walking travel time to PHC"
)

# Raw data paths -------------------------------------------------------------
# Set to match the folder as verified on 18 August 2026. Adjust here rather
# than editing individual scripts.
F <- list(
  ch_xlsx    = file.path(P$raw, "ch", "cadre_harmonise_caf_ipc_mars26.xlsx"),
  # NOTE (18 Aug, staging pass): the actual downloads are ".geodatabase" --
  # Esri's newer SQLite-based mobile geodatabase format, not the older
  # folder-based ".gdb" File Geodatabase. Kept as the real extension rather
  # than renamed, since GDAL's driver selection keys off it and a renamed
  # single-file ".gdb" would likely fail OpenFileGDB's folder expectation.
  #
  # NOTE (19 Aug, first pipeline run): NGA_LGA_Boundaries_2.geodatabase's
  # attributes are fine (774 rows, confirmed by direct sqlite3 query), but
  # its geometry is NOT readable by GDAL -- confirmed on two independent
  # GDAL builds (R/sf 3.12.1, Python/fiona 3.9.1) that both report the SHAPE
  # column's schema geometry as NULL, not a parse error. This is Esri's
  # ST_Geometry mobile-geodatabase encoding, which open-source GDAL does not
  # decode. lga_boundary below is the actual spatial source now; lga_gdb is
  # kept only as the attribute source for a future name/code crosswalk.
  lga_gdb      = file.path(P$raw, "boundaries", "NGA_LGA_Boundaries_2.geodatabase"),
  lga_boundary = file.path(P$raw, "boundaries", "admin_boundary_checkout_30012026.sqlite"),
  ward_gdb   = file.path(P$raw, "boundaries", "GRID3_NGA_operational_wards_v3_0.geodatabase"),
  map_inc    = file.path(P$raw, "map", "incidence"),
  map_pfpr   = file.path(P$raw, "map", "pfpr"),
  tt_walk    = file.path(P$raw, "accessibility", "2020_walking_only_travel_time_to_healthcare.tif"),
  tt_moto    = file.path(P$raw, "accessibility", "2020_motorized_travel_time_to_healthcare.tif"),
  wp_dir     = file.path(P$raw, "worldpop", "v2.0"),
  settle     = file.path(P$raw, "grid3", "GRID3_NGA_settlement_extents_v3_1.sqlite"),
  settle_v41 = file.path(P$raw, "grid3", "settlement_extents_v4_1.csv"),
  facilities = file.path(P$raw, "grid3", "GRID3_NGA_health_facilities_v2_0.csv"),
  acled_a    = file.path(P$raw, "acled", "acled_2019-01-01_to_2024-12-01.csv"),
  acled_b    = file.path(P$raw, "acled", "acled_2024-12-01_to_2025-08-01.csv"),
  spam       = file.path(P$raw, "mapspam", "spam2020V2r2_global_physical_area"),
  chirps     = file.path(P$raw, "chirps")
)

# MAP band selection ---------------------------------------------------------
# RESOLVED 19 Aug 2026 by R/00b_map_band_diagnostic.R, empirically rather than
# from documentation (the 202508 release carries no embedded band descriptions
# and MAP's band conventions have varied across releases). Evidence, on both
# the incidence and PfPR rasters identically:
#   - Band 2 is entirely empty (0 of 66,816 pixels valid) -- an unused slot,
#     not a candidate.
#   - Ordering test: band 3 < band 1 < band 4 at essentially every pixel
#     (frac_a_lt_b = 1.00 both legs), the lower/mean/upper chain signature.
#     Band 1 is the middle member.
#   - Band 1's LGA-level mean (0.322) sits in a plausible incidence range;
#     band 4's (0.624) does not.
#   - Band 1 ties band 3 for the strongest correlation with a PfPR band
#     (r = 0.976 vs PfPR band 1), against band 4's weaker 0.769.
#   - Test 4 (rank sensitivity): Spearman rank correlation of the LGA
#     ordering across bands 1/3/4 is 0.89/0.84/0.71 -- all below the 0.95
#     "immaterial" threshold, so the choice is load-bearing, not moot.
# Band 1 is the mean on the combined weight of the ordering chain, magnitude
# plausibility and the tied-strongest PfPR correlation; its weak correlation
# with latitude (0.058, vs band 4's 0.288) is the one criterion against it,
# but latitude is a crude single-axis proxy for a transmission gradient that
# in this region is not purely north-south, so it does not outweigh the
# structural evidence. Record this basis in the methods.
MAP_MEAN_BAND      <- 1L
MAP_BAND_CONFIRMED <- TRUE

# Analysis year for V3. Latest complete MAP year.
MAP_YEAR <- 2024

# Helpers --------------------------------------------------------------------

zstd <- function(x) as.numeric(scale(x))

norm_name <- function(x) {
  x |>
    str_to_lower() |>
    str_replace_all("[^a-z ]", " ") |>
    str_squish()
}

pw_zonal_mean <- function(r, polys, popr) {
  stopifnot(inherits(polys, "sf"))
  # NOTE (19 Aug, first pipeline run): population rasters carry NA, not 0,
  # for pixels with no population estimate -- confirmed on inspection, over
  # 95 per cent of native ~100m WorldPop cells (non-residential land: roads,
  # fields, bush). terra::resample(..., method = "sum") does not skip NA
  # inputs -- a single NA source cell poisons its whole target cell -- so
  # with this much native NA that means almost every resampled cell comes
  # back NA, and downstream weighted_mean() returns NA for almost every
  # polygon (confirmed: 177 of 186 LGAs before this fix, 0 after). NA means
  # "no one lives here", i.e. zero weight, not "unknown" -- convert before
  # resampling, not after.
  #
  # Crop popr to r's extent BEFORE classify(): popr is typically pop_all at
  # national extent (166M cells), while r is already cropped to the study
  # area. Classifying the full national raster when only the NW subset is
  # needed turned a several-minute step into a much longer one -- crop first,
  # a cheap windowed read, then only reclassify what's actually used.
  popr <- terra::crop(popr, terra::ext(r))
  popr <- terra::classify(popr, cbind(NA, 0))
  if (!terra::compareGeom(r, popr, stopOnError = FALSE)) {
    popr <- terra::resample(popr, r, method = "sum")
  }
  exact_extract(r, polys, "weighted_mean", weights = popr, progress = FALSE)
}

write_tab <- function(x, name) {
  f <- file.path(P$tab, paste0(name, ".csv"))
  write_csv(x, f); message("wrote ", f); invisible(f)
}

# Summing the 36 atomic WorldPop bands is expensive (minutes) and both
# 01_build_layers.R and 05_characterise_and_report.R need the result. Cache
# to disk once rather than recompute it in every script and every rerun.
cached_pop_all <- function() {
  cache <- file.path(P$interim, "pop_all.tif")
  if (file.exists(cache)) {
    message("pop_all: loading cached raster from ", cache)
    return(rast(cache))
  }
  atomic <- list.files(F$wp_dir, pattern = "^NGA_population_v2_0_agesex_[fm][0-9]+\\.tif$",
                       full.names = TRUE)
  message("pop_all: no cache found, summing ", length(atomic), " atomic bands (expect 36)")
  stopifnot(length(atomic) == 36)
  pop_all <- terra::app(rast(atomic), sum, na.rm = TRUE)
  writeRaster(pop_all, cache, overwrite = TRUE)
  message("pop_all: cached to ", cache)
  pop_all
}

save_fig <- function(plot, name, w = 9, h = 7) {
  f <- file.path(P$fig, paste0(name, ".png"))
  # tmap_arrange() output is class c("tmap_arrange", "list"), not "tmap" --
  # inherits(plot, "tmap") alone misses it and falls through to ggsave(),
  # which has no method for either tmap class ("no applicable method for
  # 'grid.draw'"). Both save via tmap_save(); only a plain ggplot needs ggsave().
  if (inherits(plot, "tmap") || inherits(plot, "tmap_arrange")) {
    tmap_save(plot, f, width = w, height = h, dpi = 300)
  } else {
    ggsave(f, plot, width = w, height = h, dpi = 300)
  }
  message("wrote ", f); invisible(f)
}

message("setup complete. ", length(VARS), " clustering variables. seed = ", SEED)
if (!MAP_BAND_CONFIRMED) {
  warning("MAP_BAND_CONFIRMED is FALSE. Confirm which raster band carries the ",
          "mean before trusting any V3 output.")
}
