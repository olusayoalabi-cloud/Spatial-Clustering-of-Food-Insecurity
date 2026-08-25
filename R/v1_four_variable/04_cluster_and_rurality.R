# 04_cluster_and_rurality.R --------------------------------------------------
# The core of the paper. Multivariate local Geary, regionalisation, and the
# rurality residualisation test that determines what the abstract can claim.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel_lisa.gpkg"), quiet = TRUE)
zvars <- paste0("z_", VARS)
w     <- queen_weights(panel)

# ============================================================================
# PART A. Multivariate local Geary
# ============================================================================

run_multigeary <- function(sf_obj, cols, weights, tag) {
  d  <- st_drop_geometry(sf_obj)[cols]
  mg <- local_multigeary(weights, d, permutations = 99999, seed = SEED)
  cut  <- lisa_fdr(mg, 0.05)
  pval <- lisa_pvalues(mg)
  clus <- lisa_clusters(mg)
  lbl  <- lisa_labels(mg)
  out <- tibble(
    lga_code = sf_obj$lga_code,
    mg_p     = pval,
    mg_sig   = pval <= cut,
    mg_class = ifelse(pval <= cut, lbl[clus + 1], "Not significant")
  )
  names(out)[-1] <- paste0(names(out)[-1], "_", tag)
  attr(out, "fdr_cutoff") <- cut
  out
}

mg_raw <- run_multigeary(panel, zvars, w, "raw")
panel  <- left_join(panel, mg_raw, by = "lga_code")

message("multivariate local Geary, raw: ", sum(mg_raw$mg_sig_raw),
        " significant of ", nrow(mg_raw),
        " (FDR cutoff ", signif(attr(mg_raw, "fdr_cutoff"), 3), ")")

# Robustness: principal components variant, guards against the curse of
# dimensionality that Anselin flags for the multivariate statistic.
pc  <- prcomp(st_drop_geometry(panel)[zvars], center = TRUE, scale. = TRUE)
kpc <- which(cumsum(summary(pc)$importance[2, ]) >= 0.80)[1]
message("PCs retained for the 80 per cent variance variant: ", kpc)
pcdf <- as_tibble(pc$x[, seq_len(kpc), drop = FALSE])
names(pcdf) <- paste0("pc", seq_len(kpc))
panel_pc <- bind_cols(panel, pcdf)
mg_pc <- run_multigeary(panel_pc, names(pcdf), w, "pc")
panel <- left_join(panel, mg_pc, by = "lga_code")

# Weights sensitivity
for (wn in c("knn5", "knn6")) {
  wsens <- if (wn == "knn5") knn_weights(panel, 5) else knn_weights(panel, 6)
  panel <- left_join(panel, run_multigeary(panel, zvars, wsens, wn), by = "lga_code")
}
sens_tab <- panel %>% st_drop_geometry() %>%
  summarise(across(starts_with("mg_sig_"), sum)) %>%
  pivot_longer(everything(), names_to = "specification", values_to = "n_significant")
write_tab(sens_tab, "table_multigeary_sensitivity")
print(sens_tab)

# ============================================================================
# PART B. Regionalisation
# ============================================================================

#' Fit SKATER across a range of k and return the between/total SSD ratio
skater_scan <- function(sf_obj, cols, weights, ks = 3:12, min_bound = 5) {
  purrr::map_dfr(ks, function(k) {
    s <- skater(k, weights, st_drop_geometry(sf_obj)[cols],
                min_bound = min_bound,
                bound_variable = data.frame(ones = rep(1, nrow(sf_obj))),
                random_seed = SEED)
    tibble(k = k,
           ratio = s$`The ratio of between to total sum of squares`,
           min_size = min(table(s$Clusters)))
  })
}

scan <- skater_scan(panel, zvars, w)
write_tab(scan, "table_skater_k_scan")
print(scan)

# k selection: largest marginal gain before the curve flattens. Record the
# chosen value and the justification in the manuscript; do not eyeball silently.
scan <- scan %>% mutate(gain = ratio - lag(ratio))
K <- scan %>% filter(!is.na(gain)) %>% slice_max(gain, n = 1) %>% pull(k)
message("k selected by largest marginal gain: ", K,
        ". Inspect table_skater_k_scan.csv and override manually if warranted.")

fit_partition <- function(sf_obj, cols, weights, k, tag) {
  s <- skater(k, weights, st_drop_geometry(sf_obj)[cols], min_bound = 5,
              bound_variable = data.frame(ones = rep(1, nrow(sf_obj))),
              random_seed = SEED)
  setNames(tibble(lga_code = sf_obj$lga_code, cl = s$Clusters),
           c("lga_code", paste0("skater_", tag)))
}

panel <- left_join(panel, fit_partition(panel, zvars, w, K, "raw"), by = "lga_code")

# Alternative algorithm: REDCAP, for concordance
rc <- redcap(K, w, st_drop_geometry(panel)[zvars],
             method = "fullorder-completelinkage", random_seed = SEED)
panel$redcap_raw <- rc$Clusters

# Alternative algorithm: ClustGeo, mixing attribute and geographic distance
D0 <- dist(st_drop_geometry(panel)[zvars])
D1 <- dist(st_coordinates(st_centroid(st_transform(panel, CRS_PROJ))))
alpha_scan <- choicealpha(D0, D1, range.alpha = seq(0, 0.5, 0.1), K = K, graph = FALSE)
alpha <- 0.2   # replace with the value justified by alpha_scan$Q
panel$clustgeo_raw <- cutree(hclustgeo(D0, D1, alpha = alpha), K)

concord <- tibble(
  comparison = c("skater vs redcap", "skater vs clustgeo", "redcap vs clustgeo"),
  ari = c(adjustedRandIndex(panel$skater_raw, panel$redcap_raw),
          adjustedRandIndex(panel$skater_raw, panel$clustgeo_raw),
          adjustedRandIndex(panel$redcap_raw, panel$clustgeo_raw))
)
write_tab(concord, "table_algorithm_concordance")
print(concord)

if (max(concord$ari) < 0.4) {
  warning("Algorithms disagree substantially. Per the week 4 gate, consider ",
          "reporting the multivariate local Geary alone and dropping the ",
          "typology claim from the abstract.")
}

# ============================================================================
# PART C. The rurality residualisation test
# ============================================================================
# V1 to V3 are residualised on the rurality index. V4 is residualised on
# population density only, since travel time is partly definitionally rural and
# regressing it on the full index would remove the signal rather than the
# confounding.

res <- panel %>% st_drop_geometry()

for (v in VARS) {
  zcol <- paste0("z_", v)
  rhs  <- if (v == "v4_traveltime") "log1p(pop_density)" else "rurality"
  fit  <- lm(as.formula(paste(zcol, "~", rhs)), data = res)
  res[[paste0("r_", v)]] <- as.numeric(scale(residuals(fit)))
  message("residualised ", v, " on ", rhs,
          ": R2 = ", round(summary(fit)$r.squared, 3))
}
rvars <- paste0("r_", VARS)
panel <- bind_cols(panel, res[rvars])

# Repeat the whole procedure on residuals
panel <- left_join(panel, run_multigeary(panel, rvars, w, "res"), by = "lga_code")
panel <- left_join(panel, fit_partition(panel, rvars, w, K, "res"), by = "lga_code")

ARI <- adjustedRandIndex(panel$skater_raw, panel$skater_res)
transition <- table(raw = panel$skater_raw, residualised = panel$skater_res)

write_tab(as_tibble(as.data.frame.matrix(transition), rownames = "raw_class"),
          "table4_transition_matrix")
write_tab(tibble(metric = c("adjusted_rand_index", "n_movers", "k"),
                 value  = c(ARI, sum(panel$skater_raw != panel$skater_res), K)),
          "table4_rurality_test")

message("\n=== RURALITY TEST ===")
message("adjusted Rand index (raw vs residualised): ", round(ARI, 3))
message(if (ARI > 0.6) {
  "CONCLUSION: typology substantially independent of the settlement gradient."
} else if (ARI >= 0.3) {
  "CONCLUSION: rurality core with meaningful deviations. The deviations are the contribution."
} else {
  "CONCLUSION: the typology reduces to a rurality gradient. Report this as a negative methodological finding, per the pre-committed rule."
})

# ============================================================================
# PART D. Figures 4 to 6
# ============================================================================

tmap_mode("plot")
pal_mg <- c("Positive" = "#b2182b", "Negative" = "#2166ac",
            "Other Positive" = "#ef8a62", "Not significant" = "grey90",
            "Undefined" = "grey70", "Isolated" = "grey70")

f4 <- tm_shape(panel) +
  tm_polygons("mg_class_raw", palette = pal_mg, border.alpha = 0.3,
              title = "Multivariate local Geary, FDR 0.05") +
  tm_layout(legend.outside = TRUE, frame = FALSE)
save_fig(f4, "fig4_multivariate_geary")

panel$skater_raw_f <- factor(panel$skater_raw)
f5 <- tm_shape(panel) +
  tm_polygons("skater_raw_f", palette = "Set2", border.alpha = 0.3,
              title = paste0("SKATER regions, k = ", K)) +
  tm_layout(legend.outside = TRUE, frame = FALSE)
save_fig(f5, "fig5_skater_typology")

panel$moved <- panel$skater_raw != panel$skater_res
f6 <- tm_shape(panel) +
  tm_polygons(c("skater_raw", "skater_res"), style = "cat", palette = "Set2",
              border.alpha = 0.3) +
  tm_facets(ncol = 2) +
  tm_shape(panel[panel$moved, ]) + tm_borders(col = "black", lwd = 2) +
  tm_layout(legend.outside = TRUE, frame = FALSE,
            main.title = paste0("Raw vs rurality-residualised, ARI = ", round(ARI, 3)))
save_fig(f6, "fig6_rurality_residualisation", w = 12, h = 6)

st_write(panel, file.path(P$processed, "panel_clustered.gpkg"),
         delete_dsn = TRUE, quiet = TRUE)
saveRDS(list(K = K, ARI = ARI, concord = concord),
        file.path(P$interim, "cluster_meta.rds"))
message("04 complete")
