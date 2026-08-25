# 00b_map_band_diagnostic.R --------------------------------------------------
# Resolves which of the four MAP raster bands carries the mean, WITHOUT relying
# on a documentation page. Run once, read the output, set MAP_MEAN_BAND and
# MAP_BAND_CONFIRMED in 00_setup.R accordingly.
#
# Why empirical rather than documentary: MAP band conventions have varied across
# releases and the 202508 files carry no embedded band descriptions. The tests
# below distinguish a mean surface from an uncertainty surface on properties
# that hold regardless of which convention the release used.

source(here::here("R", "00_setup.R"))

inc_file <- list.files(F$map_inc, pattern = paste0(MAP_YEAR, "\\.tiff?$"),
                       full.names = TRUE)
stopifnot(length(inc_file) == 1)
r <- rast(inc_file)
message("bands: ", nlyr(r))
message("band names as stored: ", paste(names(r), collapse = " | "))

# --- Test 1: distributional summary per band --------------------------------
# A mean incidence surface for Nigeria should sit in a plausible epidemiological
# range and be right-skewed. An uncertainty surface (SD, or interval width) is
# smaller in magnitude, non-negative, and typically increases where the mean is
# high or where data are sparse.

summ <- purrr::map_dfr(seq_len(nlyr(r)), function(i) {
  v <- values(r[[i]], na.rm = TRUE)
  tibble(band = i,
         n_valid = length(v),
         min = min(v), q05 = quantile(v, .05), median = median(v),
         mean = mean(v), q95 = quantile(v, .95), max = max(v),
         sd = sd(v), skew = mean((v - mean(v))^3) / sd(v)^3,
         frac_zero = mean(v == 0))
})
write_tab(summ, "diag_map_bands_summary")
print(as.data.frame(summ), digits = 3)

# --- Test 2: pairwise correlation and ratio structure -----------------------
# If band j is an uncertainty band paired with mean band i, then band j should
# correlate positively with band i AND have a substantially smaller magnitude.
# If bands are lower/upper credible bounds, band_lower < band_mean < band_upper
# should hold at essentially every pixel.

cm <- layerCor(r, "pearson", na.rm = TRUE)
cormat <- if (is.list(cm)) cm$correlation else cm
message("\nband correlation matrix:")
print(round(as.matrix(cormat), 3))
write_tab(as_tibble(as.matrix(cormat), rownames = "band"), "diag_map_bands_correlation")

# Ordering test: is any band everywhere below / above another?
ord <- expand.grid(a = seq_len(nlyr(r)), b = seq_len(nlyr(r))) |>
  filter(a != b) |>
  rowwise() |>
  mutate(frac_a_lt_b = {
    d <- values(r[[a]] < r[[b]], na.rm = TRUE)
    mean(d, na.rm = TRUE)
  }) |>
  ungroup()
write_tab(ord, "diag_map_bands_ordering")
message("\nordering test (frac of pixels where band a < band b):")
print(as.data.frame(ord), digits = 3)

message("\nInterpretation guide:")
message("  * A triple with frac_a_lt_b ~ 1.00 in a chain (e.g. 2<1<3) indicates")
message("    lower bound / mean / upper bound. The middle band is the mean.")
message("  * A band with much smaller magnitude, non-negative, correlating")
message("    positively with another, is an SD or interval-width band.")
message("  * Four bands with no ordering chain may be mean, SD, and two")
message("    exceedance or realisation layers. Test 3 then decides.")

# --- Test 3: external validation against an independent quantity ------------
# The decisive test. Whichever band is the mean should track an INDEPENDENT
# measure of malaria burden across LGAs. Two are available:
#   (a) the PfPR file's corresponding band, and
#   (b) a crude environmental proxy, since transmission in this zone follows a
#       rainfall and latitude gradient.
# An uncertainty band will correlate far more weakly, or with the wrong sign.

lga <- st_read(file.path(P$interim, "lga_nw.gpkg"), quiet = TRUE)
pop_all <- if (file.exists(file.path(P$interim, "pop_all.tif"))) {
  rast(file.path(P$interim, "pop_all.tif"))
} else {
  terra::app(rast(list.files(F$wp_dir,
    pattern = "^NGA_population_v2_0_agesex_[fm][0-9]+\\.tif$",
    full.names = TRUE)), sum, na.rm = TRUE)
}
pop_all <- classify(pop_all, cbind(NA, 0))

pfpr_file <- list.files(F$map_pfpr, pattern = paste0(MAP_YEAR, "\\.tiff?$"),
                        full.names = TRUE)
pf <- rast(pfpr_file)

# Latitude as the crude transmission-gradient proxy
cent <- st_centroid(st_transform(lga, CRS_GEO))
lat  <- st_coordinates(cent)[, 2]

# cor(..., use = "complete.obs") errors outright -- "no complete element
# pairs" -- rather than returning NA, when one side has zero overlapping
# non-NA values with the other. Confirmed on this release: band 2 of BOTH
# the incidence and PfPR rasters is entirely empty (0 of 66,816 pixels
# valid, checked directly), an unused band slot rather than an uncertainty
# layer. safe_cor() reports that as NA, the correct diagnostic answer,
# instead of halting the whole script on a degenerate band.
safe_cor <- function(x, y) {
  if (all(is.na(x)) || all(is.na(y))) return(NA_real_)
  suppressWarnings(cor(x, y, use = "complete.obs"))
}

ext_test <- purrr::map_dfr(seq_len(nlyr(r)), function(i) {
  v_inc <- pw_zonal_mean(r[[i]], lga, pop_all)
  cors <- purrr::map_dbl(seq_len(nlyr(pf)), function(j) {
    safe_cor(v_inc, pw_zonal_mean(pf[[j]], lga, pop_all))
  })
  tibble(inc_band = i,
         cor_with_lat = safe_cor(v_inc, lat),
         best_pfpr_band = if (all(is.na(cors))) NA_integer_ else which.max(abs(cors)),
         best_pfpr_cor = if (all(is.na(cors))) NA_real_ else max(abs(cors), na.rm = TRUE),
         lga_mean = if (all(is.na(v_inc))) NA_real_ else mean(v_inc, na.rm = TRUE),
         lga_sd = if (all(is.na(v_inc))) NA_real_ else sd(v_inc, na.rm = TRUE))
})
write_tab(ext_test, "diag_map_bands_external")
message("\nexternal validation per incidence band:")
print(as.data.frame(ext_test), digits = 3)

message("\n=== DECISION ===")
message("The mean band is the one that simultaneously:")
message("  1. sits in a plausible incidence range at LGA level,")
message("  2. shows the strongest absolute correlation with a PfPR band, and")
message("  3. shows a clear latitude gradient, since transmission in the North")
message("     West declines towards the Sahel edge.")
message("A band scoring high on magnitude but near zero on (2) and (3) is an")
message("uncertainty layer and must not be used as V3.")
message("\nSet MAP_MEAN_BAND in 00_setup.R, then set MAP_BAND_CONFIRMED <- TRUE.")
message("Record the evidence in the methods: which band, and on what basis.")

# --- Test 4: does the choice change the result? -----------------------------
# If every band produces the same LGA ranking, the question is moot and can be
# reported as such. If not, it is load-bearing and must be resolved.
#
# rank() does not propagate NA: rank(c(NA, NA, NA)) silently returns 1..n
# rather than all-NA, so an empty band (band 2, confirmed 0 of 66,816 pixels
# valid) would otherwise enter the comparison as a spurious, position-derived
# ordering with near-zero genuine correlation to the real bands, dragging
# min(rank_cor) down for a reason that has nothing to do with whether bands
# 1, 3 and 4 agree with each other. Exclude bands with no valid data first.

valid_bands <- seq_len(nlyr(r))[sapply(seq_len(nlyr(r)), function(i)
  !all(is.na(values(r[[i]]))))]
if (length(valid_bands) < nlyr(r)) {
  message("\nExcluding empty band(s) from the rank comparison: ",
          paste(setdiff(seq_len(nlyr(r)), valid_bands), collapse = ", "),
          " (confirmed 0 valid pixels, not a candidate for the mean)")
}

ranks <- purrr::map(valid_bands, function(i)
  rank(pw_zonal_mean(r[[i]], lga, pop_all)))
rank_cor <- outer(seq_along(ranks), seq_along(ranks),
                  Vectorize(function(a, b) cor(ranks[[a]], ranks[[b]],
                                               method = "spearman")))
dimnames(rank_cor) <- list(valid_bands, valid_bands)
message("\nSpearman rank correlation of LGA ordering across bands (valid bands only):")
print(round(rank_cor, 3))
if (min(rank_cor) > 0.95) {
  message("\nAll bands produce near-identical LGA orderings. The band choice is")
  message("immaterial to the clustering. Report this in the methods and move on.")
} else {
  message("\nBands produce materially different LGA orderings. The choice is")
  message("load-bearing. Resolve it before any result is written up.")
}
