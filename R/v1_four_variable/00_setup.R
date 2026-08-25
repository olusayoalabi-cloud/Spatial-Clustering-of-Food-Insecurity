# 00_setup.R -----------------------------------------------------------------
# Sourced by every other script. Do not run standalone.

suppressPackageStartupMessages({
  library(sf); library(terra); library(exactextractr)
  library(dplyr); library(tidyr); library(readr); library(stringr)
  library(stringdist); library(janitor); library(here)
  library(spdep); library(rgeoda); library(ClustGeo); library(mclust)
  library(ggplot2); library(tmap); library(patchwork)
})

SEED <- 20260901
set.seed(SEED)
sf_use_s2(FALSE)   # avoids spurious topology failures on GRID3 polygons

# Paths ----------------------------------------------------------------------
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
EXPECTED_N_LGA <- 186          # verify against the boundary file; do not assume
CRS_GEO  <- 4326
CRS_PROJ <- 26392              # Minna / Nigeria Mid Belt, for area and distance

# Cadre Harmonise cycles to include in the chronicity index -------------------
# Each entry is a (year, cycle) pair present in the HDX extract. Fix this list
# before running; changing it after seeing results is p-hacking by another name.
CH_CYCLES <- expand.grid(year = 2019:2025, cycle = c("Mar", "Oct")) %>%
  arrange(year, desc(cycle))

# Clustering variables -------------------------------------------------------
VARS <- c("v1_ch_chronicity", "v2_amn", "v3_malaria", "v4_traveltime")
VAR_LABELS <- c(
  v1_ch_chronicity = "Food insecurity chronicity",
  v2_amn           = "Acute malnutrition phase",
  v3_malaria       = "Malaria incidence",
  v4_traveltime    = "Walking travel time to PHC"
)

# Helpers --------------------------------------------------------------------

#' Standardise to zero mean, unit variance
zstd <- function(x) as.numeric(scale(x))

#' Normalise an administrative name for fuzzy matching
norm_name <- function(x) {
  x %>%
    str_to_lower() %>%
    str_replace_all("[^a-z ]", " ") %>%
    str_squish()
}

#' Population-weighted zonal mean of a raster over polygons
#' @param r terra SpatRaster, single layer
#' @param polys sf polygons
#' @param popr terra SpatRaster of population counts, aligned or resampled
pw_zonal_mean <- function(r, polys, popr) {
  stopifnot(inherits(polys, "sf"))
  if (!compareGeom(r, popr, stopOnError = FALSE)) {
    popr <- resample(popr, r, method = "sum")
  }
  exact_extract(r, polys, "weighted_mean", weights = popr, progress = FALSE)
}

#' Save a table to CSV and echo the path
write_tab <- function(x, name) {
  f <- file.path(P$tab, paste0(name, ".csv"))
  write_csv(x, f); message("wrote ", f); invisible(f)
}

#' Save a ggplot or tmap object
save_fig <- function(plot, name, w = 9, h = 7) {
  f <- file.path(P$fig, paste0(name, ".png"))
  if (inherits(plot, "tmap")) {
    tmap_save(plot, f, width = w, height = h, dpi = 300)
  } else {
    ggsave(f, plot, width = w, height = h, dpi = 300)
  }
  message("wrote ", f); invisible(f)
}

message("setup complete. seed = ", SEED)
