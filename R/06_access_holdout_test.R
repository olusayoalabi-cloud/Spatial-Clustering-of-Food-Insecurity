# 06_access_holdout_test.R ---------------------------------------------------
# THE PROPER TEST OF THE ACCESS FINDING.
#
# Why this script exists. The access test in 05_characterise_and_report.R is
# circular: v4_traveltime is one of the three clustering variables, therefore
# the classes differ on travel time by construction, and a Wilcoxon test across
# those classes tests nothing. The p-value was determined before the data were
# seen. That test was written into 05 in error and should not be reported.
#
# The valid design holds access out entirely. Cluster on the two burden
# variables alone, then ask whether the resulting burden classes differ on
# travel time. Travel time now plays no part in forming the groups, therefore
# any difference is a finding rather than an artefact.
#
# If dual-burden areas identified WITHOUT any access information are still more
# accessible than disease-dominant areas, the claim is established properly and
# the paper is materially stronger.
#
# Run after 05. Writes its own tables; does not modify the main panel.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel_final.gpkg"), quiet = TRUE)
meta  <- readRDS(file.path(P$interim, "cluster_meta.rds"))

BURDEN_VARS <- c("z_v1_ch_chronicity", "z_v3_malaria")
HELDOUT     <- "v4_traveltime"

stopifnot(all(c(BURDEN_VARS, HELDOUT) %in% names(panel)))
message("clustering on burden only: ", paste(BURDEN_VARS, collapse = ", "))
message("held out: ", HELDOUT)

w <- queen_weights(panel)

# --- 1. k selection under the same operational rule -------------------------
# Same rule as the main analysis, namely the largest k whose smallest class
# exceeds MIN_CLASS_SIZE. Using a different rule here would make the two
# analyses incomparable.

MIN_CLASS_SIZE <- 20

scan_b <- map_dfr(3:12, function(k) {
  s <- skater(k, w, st_drop_geometry(panel)[BURDEN_VARS], min_bound = 5,
              bound_variable = data.frame(ones = rep(1, nrow(panel))),
              random_seed = SEED)
  tibble(k = k,
         ratio = s$`The ratio of between to total sum of squares`,
         min_size = min(table(s$Clusters)))
})
write_tab(scan_b, "table7_burden_only_k_scan")
print(scan_b)

viable <- scan_b |> filter(min_size >= MIN_CLASS_SIZE)
if (nrow(viable) == 0) {
  stop("No k satisfies the minimum class size on burden variables alone.")
}
KB <- max(viable$k)
message("burden-only k selected: ", KB,
        " (main analysis used k = ", meta$K, ")")

sb <- skater(KB, w, st_drop_geometry(panel)[BURDEN_VARS], min_bound = 5,
             bound_variable = data.frame(ones = rep(1, nrow(panel))),
             random_seed = SEED)
panel$burden_class <- sb$Clusters

# --- 2. Label the burden classes -------------------------------------------
# Same threshold convention as the main labelling rule, so the two are readable
# against one another.

lab <- function(x) ifelse(x > 0.25, "H", ifelse(x < -0.25, "L", "M"))

bprof <- panel |> st_drop_geometry() |>
  group_by(burden_class) |>
  summarise(n = n(),
            z_chron = mean(z_v1_ch_chronicity),
            z_mal   = mean(z_v3_malaria),
            .groups = "drop") |>
  mutate(sig = paste0(lab(z_chron), lab(z_mal)),
         burden_type = case_when(
           lab(z_chron) == "H" & lab(z_mal) == "H" ~ "Dual burden",
           lab(z_chron) == "H"                      ~ "Food-insecurity dominant",
           lab(z_mal)   == "H"                      ~ "Disease dominant",
           lab(z_chron) == "L" & lab(z_mal) == "L"  ~ "Comparatively unburdened",
           TRUE                                     ~ "Intermediate"))

write_tab(bprof, "table7b_burden_only_profiles")
print(bprof)

panel <- panel |> left_join(bprof |> select(burden_class, burden_type),
                            by = "burden_class")

# --- 3. THE TEST ------------------------------------------------------------
# Access across burden classes formed without access.

acc_by_class <- panel |> st_drop_geometry() |>
  group_by(burden_class, burden_type) |>
  summarise(n = n(),
            median_tt = median(.data[[HELDOUT]], na.rm = TRUE),
            mean_tt   = mean(.data[[HELDOUT]], na.rm = TRUE),
            mean_z_tt = mean(z_v4_traveltime, na.rm = TRUE),
            .groups = "drop") |>
  arrange(median_tt)
write_tab(acc_by_class, "table8_access_by_burden_class")
print(acc_by_class)

# Omnibus test across all burden classes. Valid, since travel time played no
# part in forming them.
kw_acc <- kruskal.test(panel[[HELDOUT]] ~ factor(panel$burden_class))
eta_sq <- (unname(kw_acc$statistic) - kw_acc$parameter + 1) /
          (nrow(panel) - kw_acc$parameter)
message("\nomnibus: chi-sq = ", round(kw_acc$statistic, 2),
        ", df = ", kw_acc$parameter,
        ", p = ", signif(kw_acc$p.value, 4),
        ", eta-sq = ", round(eta_sq, 3))

# Targeted comparison: dual burden against disease dominant, which is the
# specific claim the abstract makes.
d <- panel |> st_drop_geometry() |>
  filter(burden_type %in% c("Dual burden", "Disease dominant"))

if (length(unique(d$burden_type)) == 2 && nrow(d) > 10) {
  wt <- wilcox.test(d[[HELDOUT]] ~ d$burden_type, conf.int = TRUE)
  n1 <- sum(d$burden_type == "Dual burden")
  n2 <- sum(d$burden_type == "Disease dominant")
  # rank-biserial correlation as the effect size
  rb <- 1 - (2 * unname(wt$statistic)) / (n1 * n2)

  message("\n=== HELD-OUT ACCESS TEST ===")
  message("dual burden n = ", n1, ", disease dominant n = ", n2)
  message("W = ", unname(wt$statistic), ", p = ", signif(wt$p.value, 4))
  message("median difference = ", round(unname(wt$estimate), 2), " minutes")
  message("rank-biserial r = ", round(rb, 3))

  write_tab(tibble(
    test = "wilcoxon_traveltime_dual_vs_disease_HELD_OUT",
    n_dual = n1, n_disease = n2,
    W = unname(wt$statistic), p = wt$p.value,
    median_diff_min = unname(wt$estimate),
    ci_low = wt$conf.int[1], ci_high = wt$conf.int[2],
    rank_biserial = rb), "table8b_access_holdout_test")

  message("\nInterpretation:")
  if (wt$p.value < 0.05 && rb > 0) {
    message("  Dual-burden areas, identified using NO access information, are")
    message("  significantly MORE accessible than disease-dominant areas.")
    message("  The finding is established properly. Report this test in the")
    message("  paper, not the circular one in 05.")
  } else if (wt$p.value < 0.05) {
    message("  Dual-burden areas are significantly LESS accessible. This")
    message("  REVERSES the pattern seen in the main partition and means the")
    message("  earlier reading was an artefact of including v4 in clustering.")
    message("  The abstract must be rewritten. Do not report the 05 test.")
  } else {
    message("  No significant difference once access is held out. The pattern")
    message("  in the main partition was driven by v4's own contribution to")
    message("  the clustering. Report the class medians descriptively and drop")
    message("  the claim that the two axes are separable.")
  }
} else {
  message("\nBurden-only clustering did not produce both a dual-burden and a")
  message("disease-dominant class. Report the omnibus result and the class")
  message("medians instead, and do not make the paired claim.")
}

# --- 4. Correspondence with the main partition ------------------------------
# How much did dropping v4 change the grouping? If the two partitions are close,
# v4 was contributing little to the clustering and the main analysis is
# effectively a burden typology already.

ari_bm <- adjustedRandIndex(panel$burden_class, panel$skater_raw)
message("\nARI, burden-only vs full three-variable partition: ", round(ari_bm, 3))
write_tab(tibble(metric = "ari_burden_only_vs_full", value = ari_bm,
                 k_burden = KB, k_full = meta$K),
          "table8c_partition_correspondence")

if (ari_bm > 0.7) {
  message("  The two partitions are close. v4 contributed little to forming")
  message("  the classes, which strengthens the held-out test above.")
} else if (ari_bm < 0.4) {
  message("  The two partitions differ substantially. v4 was doing real work in")
  message("  the main clustering, therefore the held-out test is the only")
  message("  admissible evidence on the access question.")
}

# --- 5. Figure --------------------------------------------------------------

tmap_mode("plot")
panel$burden_class_f <- factor(panel$burden_class)

save_fig(tmap_arrange(
  tm_shape(panel) +
    tm_polygons("burden_class_f", palette = "Set2", border.alpha = 0.3,
                title = paste0("Burden-only classes, k = ", KB)) +
    tm_layout(legend.outside = TRUE, frame = FALSE),
  tm_shape(panel) +
    tm_polygons(HELDOUT, style = "quantile", n = 5, palette = "YlOrRd",
                border.alpha = 0.3, title = "Walking time to PHC (min)") +
    tm_layout(legend.outside = TRUE, frame = FALSE),
  ncol = 2), "fig7_burden_only_vs_access", w = 12, h = 6)

st_write(panel, file.path(P$processed, "panel_with_burden_classes.gpkg"),
         delete_dsn = TRUE, quiet = TRUE)
message("\n06 complete. Report table8b as the access finding; retire table6b.")
