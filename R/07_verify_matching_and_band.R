# 07_verify_matching_and_band.R ----------------------------------------------
# Four verifications.
#
# (a) Is the label matching in 04 actually optimal? A class showing 0 per cent
#     retention after maximum-overlap matching is unusual and may indicate the
#     assignment did not find the best permutation.
# (b) Does the chosen MAP band reproduce a published national figure? The band
#     diagnostic settled on band 1 from structural evidence, with the decisive
#     external test returning a near-tie (0.976 against 0.973). A national
#     aggregate compared to a published number is a sharper test.
# (c) The ARI restricted to the burdened subset -- the number that
#     distinguishes "the typology is independent of rurality" from "the
#     unburdened class is independent of rurality."
# (d) Does facility density (the one descriptor surviving the spatial null)
#     substantially overlap v4_traveltime, the way PfPR overlapped v3?

source(here::here("R", "00_setup.R"))

# panel_clustered.gpkg (04's output) lacks fac_per_10k, added later in 05.
# panel_final.gpkg is the superset -- carries the clustering columns (a)/(b)
# need alongside the descriptors (c)/(d) need -- so all four parts read from
# the one file rather than juggling two.
panel <- st_read(file.path(P$processed, "panel_final.gpkg"), quiet = TRUE)

# ============================================================================
# (a) Is the matching optimal?
# ============================================================================

ct <- table(raw = panel$skater_raw, res = panel$skater_res_matched)
message("transition matrix, raw against matched residualised:")
print(ct)

trace_now <- sum(diag(as.matrix(ct)))
message("\ncurrent trace (LGAs retaining their class): ", trace_now)

# Exhaustive check over all permutations of the residualised labels. With k of
# 4 there are only 24, therefore brute force is exact and instant.
k <- nrow(ct)
if (k <= 7) {
  perms <- function(v) {
    if (length(v) == 1) return(list(v))
    out <- list()
    for (i in seq_along(v))
      for (p in perms(v[-i])) out[[length(out) + 1]] <- c(v[i], p)
    out
  }
  all_p <- perms(seq_len(k))
  m <- as.matrix(ct)
  traces <- vapply(all_p, function(p) sum(m[cbind(seq_len(k), p)]), numeric(1))
  best <- max(traces)
  message("best achievable trace over all ", length(all_p),
          " permutations: ", best)

  if (best > trace_now) {
    bp <- all_p[[which.max(traces)]]
    message("\n*** MATCHING IS NOT OPTIMAL ***")
    message("A better permutation exists: residualised classes should map as ",
            paste(seq_len(k), "->", bp, collapse = ", "))
    message("Retention would rise from ", trace_now, " to ", best,
            ", and the mover count would fall from ",
            nrow(panel) - trace_now, " to ", nrow(panel) - best, ".")
    message("Fix match_labels() in 04 before reporting any mover figure or ",
            "regenerating Figure 6.")
  } else {
    message("\nMatching is optimal. The reported retention pattern stands, ",
            "including any class showing zero retention, which is then a ",
            "genuine dissolution rather than a labelling artefact.")
  }
} else {
  message("k > 7; skipping exhaustive check. Trust solve_LSAP or verify by ",
          "another route.")
}

# If a class genuinely dissolves entirely, where do its members go? This is the
# substantive question and it deserves an answer in the paper.
dissolved <- which(diag(as.matrix(ct)) == 0)
if (length(dissolved) > 0) {
  for (cl in dissolved) {
    dest <- ct[cl, ]
    message("\nraw class ", rownames(ct)[cl], " (n = ", sum(dest),
            ") dissolves entirely. Destinations: ",
            paste(names(dest)[dest > 0], dest[dest > 0], sep = "=",
                  collapse = ", "))
  }
  message("\nThis warrants explanation in the paper rather than a footnote. ",
          "A class defined by extreme values on a variable that residualises ",
          "at R-squared 0.030 should not dissolve on rurality adjustment ",
          "unless the reorganisation is driven by the other variables.")
}

# ============================================================================
# (b) National sanity check on the MAP band
# ============================================================================

inc_file <- list.files(F$map_inc, pattern = paste0(MAP_YEAR, "\\.tiff?$"),
                       full.names = TRUE)
r <- rast(inc_file)

pop_all <- if (file.exists(file.path(P$interim, "pop_all.tif"))) {
  rast(file.path(P$interim, "pop_all.tif"))
} else {
  terra::app(rast(list.files(F$wp_dir,
    pattern = "^NGA_population_v2_0_agesex_[fm][0-9]+\\.tif$",
    full.names = TRUE)), sum, na.rm = TRUE)
}
pop_all <- classify(pop_all, cbind(NA, 0))

message("\n\n=== NATIONAL AGGREGATE BY BAND ===")
message("MAP incidence rasters are normally expressed as cases per person per ",
        "year. A population-weighted national mean therefore multiplies out to ",
        "an approximate national case count.\n")

for (i in seq_len(nlyr(r))) {
  v <- values(r[[i]], na.rm = TRUE)
  if (length(v) == 0) {
    message("band ", i, ": EMPTY, skipped")
    next
  }
  # population-weighted mean across the raster extent
  rr <- r[[i]]
  pp <- if (!terra::compareGeom(rr, pop_all, stopOnError = FALSE)) {
    terra::resample(pop_all, rr, method = "sum")
  } else pop_all
  wsum <- global(rr * pp, "sum", na.rm = TRUE)[1, 1]
  psum <- global(pp, "sum", na.rm = TRUE)[1, 1]
  message("band ", i, ": pop-weighted mean = ", signif(wsum / psum, 4),
          " | implied cases over raster extent = ",
          format(round(wsum), big.mark = ","))
}

message("\nCompare against the published figure for the same year and extent.")
message("The World Malaria Report gives Nigeria's estimated annual cases; MAP")
message("publishes its own national estimates at data.malariaatlas.org.")
message("The band whose implied count matches is the mean. A band implying a")
message("count far below the published figure is an uncertainty or interval")
message("layer, whatever the ordering test suggested.")
message("\nNOTE: the raster extent here may exceed Nigeria's borders. Clip to")
message("the national boundary before comparing, or treat the comparison as")
message("indicative of magnitude only.")

# Additional check: are the files themselves sound? A wholly empty band is more
# likely a damaged download than a band convention.
message("\n=== FILE INTEGRITY ===")
empty_bands <- which(vapply(seq_len(nlyr(r)),
                            function(i) length(values(r[[i]], na.rm = TRUE)) == 0,
                            logical(1)))
if (length(empty_bands) > 0) {
  message("bands with zero valid pixels: ", paste(empty_bands, collapse = ", "))
  message("An entirely empty band suggests a faulty download, clip or export ",
          "rather than a band convention. Before building on these files, ",
          "download one year fresh via malariaAtlas::getRaster(), which ",
          "returns named layers, and compare the band count and contents. ",
          "If the fresh file has three bands rather than four with one empty, ",
          "the current files are damaged and should be replaced.")
} else {
  message("all bands carry data")
}

# ============================================================================
# (c) The burdened-subset ARI, added 19 August 2026
# ============================================================================
# The headline ARI of 0.849 is carried substantially by the comparatively
# unburdened class, which is 94 of 186 LGAs and retains 100 per cent under
# residualisation. Together with class 4, also 100 per cent stable, that is 120
# of 186 units contributing perfect agreement.
#
# The paper claims the dual-burden typology is independent of the settlement
# gradient. The defensible version of that claim is narrower: the burdened and
# unburdened BOUNDARY is independent of rurality, whilst structure WITHIN the
# burdened group is not. This block computes the number that distinguishes the
# two readings. A reviewer who reads the stability table will do this
# arithmetic unaided, therefore it belongs in the paper.

unburdened_class <- panel |> st_drop_geometry() |>
  group_by(skater_raw) |>
  summarise(z = mean(z_v1_ch_chronicity) + mean(z_v3_malaria), .groups = "drop") |>
  slice_min(z, n = 1) |> pull(skater_raw)

message("\n\n=== BURDENED-SUBSET ARI ===")
message("class identified as comparatively unburdened: ", unburdened_class)

burdened <- panel |> filter(skater_raw != unburdened_class)
message("burdened subset: ", nrow(burdened), " LGAs")

ari_all      <- adjustedRandIndex(panel$skater_raw, panel$skater_res_matched)
ari_burdened <- adjustedRandIndex(burdened$skater_raw, burdened$skater_res_matched)

retention_all <- mean(panel$skater_raw == panel$skater_res_matched)
retention_brd <- mean(burdened$skater_raw == burdened$skater_res_matched)

message("ARI, all 186 LGAs ............. ", round(ari_all, 3))
message("ARI, burdened subset only ..... ", round(ari_burdened, 3))
message("retention, all ................ ", round(100 * retention_all, 1), " per cent")
message("retention, burdened subset .... ", round(100 * retention_brd, 1), " per cent")

write_tab(tibble(
  subset = c("all_lgas", "burdened_only"),
  n = c(nrow(panel), nrow(burdened)),
  ari = c(ari_all, ari_burdened),
  pct_retained = c(100 * retention_all, 100 * retention_brd)),
  "table4c_burdened_subset_ari")

message("\nInterpretation, against the pre-committed rule:")
if (ari_burdened > 0.6) {
  message("  Structure within the burdened group is ALSO independent of the")
  message("  settlement gradient. The unqualified claim stands.")
} else if (ari_burdened >= 0.3) {
  message("  Within the burdened group the typology is partially rurality-")
  message("  dependent. Report both figures and state the qualified claim:")
  message("  the burdened/unburdened boundary is independent, the internal")
  message("  structure is not.")
} else {
  message("  Within the burdened group the structure IS a rurality gradient.")
  message("  The paper must say so. The headline ARI reflects the unburdened")
  message("  class alone and should not be reported without this figure.")
}

# ============================================================================
# (d) Facility density circularity check
# ============================================================================
# Facility density is the only descriptor surviving the spatial null. It is also
# the descriptor conceptually closest to v4, since travel time to the nearest
# PHC and facilities per 10,000 both measure health service availability. If the
# two are strongly correlated, the same objection that retired PfPR and the
# access test applies here in weaker form.

if (all(c("fac_per_10k", "v4_traveltime") %in% names(panel))) {
  d <- st_drop_geometry(panel)
  r_fac <- cor(d$fac_per_10k, d$v4_traveltime, use = "complete.obs",
               method = "spearman")
  message("\n\n=== FACILITY DENSITY CHECK ===")
  message("Spearman cor(facility density, travel time) = ", round(r_fac, 3))
  write_tab(tibble(pair = "fac_per_10k_vs_v4_traveltime",
                   spearman = r_fac), "table3c_facility_circularity")

  if (abs(r_fac) > 0.6) {
    message("  ABOVE 0.6. Facility density substantially overlaps a clustering")
    message("  variable. Qualify the finding in the same sentence that reports")
    message("  it, or drop it from the descriptor set as PfPR was dropped.")
  } else {
    message("  Below 0.6. Facility density is sufficiently distinct from v4 to")
    message("  stand as an independent descriptor. Report it without caveat.")
  }
} else {
  message("\nfacility density or travel time not present; skipping check")
}
