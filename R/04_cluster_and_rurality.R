# 04_cluster_and_rurality.R --------------------------------------------------
# Multivariate local Geary, regionalisation, and the rurality residualisation
# test that determines what the abstract may claim.
#
# Three variables eases the dimensionality constraint Anselin flags for the
# multivariate statistic, therefore the principal-components variant becomes a
# robustness check rather than a necessity. It is retained anyway.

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
  pval <- lisa_pvalues(mg); clus <- lisa_clusters(mg); lbl <- lisa_labels(mg)
  out <- tibble(lga_code = sf_obj$lga_code,
                mg_p = pval, mg_sig = pval <= cut,
                mg_class = ifelse(pval <= cut, lbl[clus + 1], "Not significant"))
  names(out)[-1] <- paste0(names(out)[-1], "_", tag)
  attr(out, "fdr_cutoff") <- cut
  out
}

mg_raw <- run_multigeary(panel, zvars, w, "raw")
panel  <- left_join(panel, mg_raw, by = "lga_code")
message("multivariate local Geary, raw: ", sum(mg_raw$mg_sig_raw),
        " significant of ", nrow(mg_raw),
        " (FDR cutoff ", signif(attr(mg_raw, "fdr_cutoff"), 3), ")")

# Principal components variant
pc  <- prcomp(st_drop_geometry(panel)[zvars], center = TRUE, scale. = TRUE)
kpc <- which(cumsum(summary(pc)$importance[2, ]) >= 0.80)[1]
message("PCs retained at 80 per cent variance: ", kpc, " of ", length(zvars))
pcdf <- as_tibble(pc$x[, seq_len(kpc), drop = FALSE])
names(pcdf) <- paste0("pc", seq_len(kpc))
panel <- left_join(panel,
                   run_multigeary(bind_cols(panel, pcdf), names(pcdf), w, "pc"),
                   by = "lga_code")

# Weights sensitivity
for (k in c(5, 6)) {
  panel <- left_join(panel,
                     run_multigeary(panel, zvars, knn_weights(panel, k),
                                    paste0("knn", k)),
                     by = "lga_code")
}
sens_tab <- panel |> st_drop_geometry() |>
  summarise(across(starts_with("mg_sig_"), sum)) |>
  pivot_longer(everything(), names_to = "specification", values_to = "n_significant")
write_tab(sens_tab, "table_multigeary_sensitivity")
print(sens_tab)

# ============================================================================
# PART B. Regionalisation
# ============================================================================

skater_scan <- function(sf_obj, cols, weights, ks = 3:12, min_bound = 5) {
  map_dfr(ks, function(k) {
    s <- skater(k, weights, st_drop_geometry(sf_obj)[cols],
                min_bound = min_bound,
                bound_variable = data.frame(ones = rep(1, nrow(sf_obj))),
                random_seed = SEED)
    tibble(k = k,
           ratio = s$`The ratio of between to total sum of squares`,
           min_size = min(table(s$Clusters)))
  })
}

MIN_CLASS_SIZE <- 20   # pre-committed: a targeting region below this is not
                       # operationally assignable to a field team

scan <- skater_scan(panel, zvars, w) |> mutate(gain = ratio - lag(ratio))
write_tab(scan, "table_skater_k_scan")
print(scan)

# k selection, revised 19 August 2026.
#
# The previous rule, largest marginal gain, is mechanically biased: the
# between/total ratio rises monotonically with diminishing returns, therefore
# the largest computable gain is almost always the second k in the scanned
# range, since the first has no lag. It selected k=4 for that reason rather
# than on evidence.
#
# The replacement is an operational constraint stated in advance: take the
# largest k whose smallest class still exceeds MIN_CLASS_SIZE. This is
# defensible in the methods because it derives from what the typology is for,
# namely assigning contiguous regions to field teams, rather than from an
# eyeballed elbow.
viable <- scan |> filter(min_size >= MIN_CLASS_SIZE)
if (nrow(viable) == 0) {
  stop("No k satisfies the minimum class size of ", MIN_CLASS_SIZE,
       ". Either lower it with a stated justification, or report that the data ",
       "do not support an operationally usable regionalisation.")
}
K <- max(viable$k)
message("k selected: ", K, " (largest k with min class size >= ",
        MIN_CLASS_SIZE, ")")
message("marginal gain at this k: ",
        signif(scan$gain[scan$k == K], 3),
        ". Report both criteria in the methods, and state that the ",
        "largest-marginal-gain rule was rejected as mechanically biased.")

fit_partition <- function(sf_obj, cols, weights, k, tag) {
  s <- skater(k, weights, st_drop_geometry(sf_obj)[cols], min_bound = 5,
              bound_variable = data.frame(ones = rep(1, nrow(sf_obj))),
              random_seed = SEED)
  setNames(tibble(lga_code = sf_obj$lga_code, cl = s$Clusters),
           c("lga_code", paste0("skater_", tag)))
}

panel <- left_join(panel, fit_partition(panel, zvars, w, K, "raw"), by = "lga_code")

rc <- redcap(K, w, st_drop_geometry(panel)[zvars],
             method = "fullorder-completelinkage", random_seed = SEED)
panel$redcap_raw <- rc$Clusters

D0 <- dist(st_drop_geometry(panel)[zvars])
D1 <- dist(st_coordinates(st_centroid(st_transform(panel, CRS_PROJ))))
alpha_scan <- choicealpha(D0, D1, range.alpha = seq(0, 0.5, 0.1), K = K, graph = FALSE)
write_tab(as_tibble(alpha_scan$Q, rownames = "alpha"), "table_clustgeo_alpha")
alpha <- 0.2   # replace with the value justified by table_clustgeo_alpha.csv
panel$clustgeo_raw <- cutree(hclustgeo(D0, D1, alpha = alpha), K)

concord <- tibble(
  comparison = c("skater vs redcap", "skater vs clustgeo", "redcap vs clustgeo"),
  ari = c(adjustedRandIndex(panel$skater_raw, panel$redcap_raw),
          adjustedRandIndex(panel$skater_raw, panel$clustgeo_raw),
          adjustedRandIndex(panel$redcap_raw, panel$clustgeo_raw)))
write_tab(concord, "table_algorithm_concordance")
print(concord)

if (max(concord$ari) < 0.4) {
  warning("Algorithms disagree substantially. Per the week-4 gate, consider ",
          "reporting the multivariate local Geary alone and dropping the ",
          "typology claim from the abstract.")
}

# ============================================================================
# PART C. Rurality residualisation
# ============================================================================
# V1 and V3 residualise on the full rurality index. V4 residualises on
# population density alone, since travel time is partly definitionally rural and
# regressing it on the full index would remove the signal rather than the
# confounding.

res <- panel |> st_drop_geometry()
for (v in VARS) {
  zcol <- paste0("z_", v)
  rhs  <- if (v == "v4_traveltime") "log1p(pop_density)" else "rurality"
  fit  <- lm(as.formula(paste(zcol, "~", rhs)), data = res)
  res[[paste0("r_", v)]] <- as.numeric(scale(residuals(fit)))
  message("residualised ", v, " on ", rhs, ": R2 = ",
          round(summary(fit)$r.squared, 3))
}
rvars <- paste0("r_", VARS)
panel <- bind_cols(panel, res[rvars])

panel <- left_join(panel, run_multigeary(panel, rvars, w, "res"), by = "lga_code")
panel <- left_join(panel, fit_partition(panel, rvars, w, K, "res"), by = "lga_code")

# --- Label matching ---------------------------------------------------------
# SKATER cluster IDs are arbitrary integers. Differencing raw against
# residualised labels directly counts label permutation as reassignment, which
# inflates the mover count badly: a partition where membership is largely stable
# but labels 2, 3 and 4 permute reads as near-total reassignment.
#
# ARI is invariant to permutation and is therefore unaffected. The mover count,
# the transition matrix and the movers-outlined figure are NOT, and all three
# must be computed after matching.
#
# Matching is by maximum overlap, solved as a linear assignment problem on the
# negated contingency table.

match_labels <- function(reference, target) {
  ct <- table(target, reference)
  # pad to square so solve_LSAP accepts it
  n <- max(dim(ct))
  m <- matrix(0, n, n,
              dimnames = list(c(rownames(ct), rep(NA, n - nrow(ct)))[seq_len(n)],
                              c(colnames(ct), rep(NA, n - ncol(ct)))[seq_len(n)]))
  m[seq_len(nrow(ct)), seq_len(ncol(ct))] <- ct
  assign_idx <- clue::solve_LSAP(max(m) - m)          # maximise overlap
  map_tbl <- setNames(colnames(m)[as.integer(assign_idx)], rownames(m))
  out <- unname(map_tbl[as.character(target)])
  as.integer(out)
}

if (!requireNamespace("clue", quietly = TRUE)) {
  stop("Package 'clue' required for label matching. install.packages('clue')")
}

panel$skater_res_matched <- match_labels(panel$skater_raw, panel$skater_res)

n_movers_naive   <- sum(panel$skater_raw != panel$skater_res)
n_movers_matched <- sum(panel$skater_raw != panel$skater_res_matched)

message("movers before label matching: ", n_movers_naive,
        " | after matching: ", n_movers_matched)
if (n_movers_naive - n_movers_matched > 10) {
  message("NOTE: label permutation accounted for ",
          n_movers_naive - n_movers_matched,
          " apparent movers. Report the matched figure only.")
}

ARI <- adjustedRandIndex(panel$skater_raw, panel$skater_res)   # permutation-invariant
transition <- table(raw = panel$skater_raw,
                    residualised = panel$skater_res_matched)

write_tab(as_tibble(as.data.frame.matrix(transition), rownames = "raw_class"),
          "table4_transition_matrix")
write_tab(tibble(metric = c("adjusted_rand_index", "n_movers_matched",
                            "n_movers_naive_do_not_report", "k"),
                 value = c(ARI, n_movers_matched, n_movers_naive, K)),
          "table4_rurality_test")

# Which classes are stable, and which reshuffle? This is the substantive
# question the transition matrix was meant to answer.
stability <- panel |> st_drop_geometry() |>
  group_by(raw_class = skater_raw) |>
  summarise(n = n(),
            n_retained = sum(skater_raw == skater_res_matched),
            pct_retained = round(100 * mean(skater_raw == skater_res_matched), 1),
            .groups = "drop")
write_tab(stability, "table4b_class_stability")
print(stability)

message("\n=== RURALITY TEST ===")
message("adjusted Rand index (raw vs residualised): ", round(ARI, 3))
message(if (ARI > 0.6) {
  "CONCLUSION: typology substantially independent of the settlement gradient."
} else if (ARI >= 0.3) {
  "CONCLUSION: rurality core with meaningful deviations. The deviations are the contribution."
} else {
  "CONCLUSION: the typology reduces to a rurality gradient. Report as a negative methodological finding, per the pre-committed rule."
})

# ============================================================================
# PART D. Figures 4 to 6
# ============================================================================

tmap_mode("plot")
pal_mg <- c("Positive" = "#b2182b", "Negative" = "#2166ac",
            "Other Positive" = "#ef8a62", "Not significant" = "grey90",
            "Undefined" = "grey70", "Isolated" = "grey70")

save_fig(tm_shape(panel) +
           tm_polygons("mg_class_raw", palette = pal_mg, border.alpha = 0.3,
                       title = "Multivariate local Geary, FDR 0.05") +
           tm_layout(legend.outside = TRUE, frame = FALSE),
         "fig4_multivariate_geary")

panel$skater_raw_f <- factor(panel$skater_raw)
save_fig(tm_shape(panel) +
           tm_polygons("skater_raw_f", palette = "Set2", border.alpha = 0.3,
                       title = paste0("SKATER regions, k = ", K)) +
           tm_layout(legend.outside = TRUE, frame = FALSE),
         "fig5_skater_typology")

# Figure 6 uses the MATCHED residualised labels. Using raw labels here paints
# two maps in unrelated colour schemes and outlines the wrong units.
panel$moved <- panel$skater_raw != panel$skater_res_matched
panel$skater_raw_cat <- factor(panel$skater_raw)
panel$skater_res_cat <- factor(panel$skater_res_matched,
                               levels = levels(factor(panel$skater_raw)))

save_fig(tm_shape(panel) +
           tm_polygons(c("skater_raw_cat", "skater_res_cat"),
                       palette = "Set2", border.alpha = 0.3,
                       title = c("Raw partition", "Rurality-residualised")) +
           tm_facets(ncol = 2, free.scales = FALSE) +
           tm_shape(panel[panel$moved, ]) + tm_borders(col = "black", lwd = 2) +
           tm_layout(legend.outside = TRUE, frame = FALSE,
                     main.title = paste0("Raw vs rurality-residualised, ARI = ",
                                         round(ARI, 3), ", ",
                                         sum(panel$moved), " reassigned")),
         "fig6_rurality_residualisation", w = 12, h = 6)

st_write(panel, file.path(P$processed, "panel_clustered.gpkg"),
         delete_dsn = TRUE, quiet = TRUE)
saveRDS(list(K = K, ARI = ARI, concord = concord),
        file.path(P$interim, "cluster_meta.rds"))
message("04 complete")
