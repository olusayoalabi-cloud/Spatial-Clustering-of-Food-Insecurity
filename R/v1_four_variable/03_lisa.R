# 03_lisa.R ------------------------------------------------------------------
# Weights, global statistics, univariate LISA (the comparator), bivariate LISA.
# Figures 1 to 3.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel.gpkg"), quiet = TRUE)
zvars <- paste0("z_", VARS)
df    <- st_drop_geometry(panel)[zvars]

# --- 1. Weights -------------------------------------------------------------

w_queen <- queen_weights(panel)
w_k5    <- knn_weights(panel, 5)
w_k6    <- knn_weights(panel, 6)
WLIST   <- list(queen = w_queen, knn5 = w_k5, knn6 = w_k6)

conn <- tibble(lga = panel$lga, n_neighbours = w_queen$GetNeighborSize(seq_len(nrow(panel)) - 1L))
write_tab(conn, "qc_connectivity")
message("queen connectivity: min ", min(conn$n_neighbours),
        ", median ", median(conn$n_neighbours),
        ", max ", max(conn$n_neighbours))
if (min(conn$n_neighbours) == 0) {
  stop("Island present under queen contiguity. Either merge the unit, or use ",
       "knn as primary and say so. Do not proceed silently.")
}

# --- 2. Global statistics ---------------------------------------------------

nb  <- poly2nb(panel, queen = TRUE)
lw  <- nb2listw(nb, style = "W", zero.policy = TRUE)

global_tab <- purrr::map_dfr(VARS, function(v) {
  x  <- panel[[paste0("z_", v)]]
  mi <- moran.mc(x, lw, nsim = 9999, zero.policy = TRUE)
  gc <- geary.mc(x, lw, nsim = 9999, zero.policy = TRUE)
  tibble(variable = v, label = VAR_LABELS[[v]],
         morans_i = unname(mi$statistic), moran_p = mi$p.value,
         gearys_c = unname(gc$statistic), geary_p  = gc$p.value)
})
write_tab(global_tab, "table_global_autocorrelation")
print(global_tab)

# --- 3. Univariate LISA, FDR controlled -------------------------------------
# This reproduces current operational practice and exists to be beaten.

uni <- list()
for (v in VARS) {
  lm_v <- local_moran(w_queen, st_drop_geometry(panel)[paste0("z_", v)],
                      permutations = 99999, seed = SEED)
  cut  <- lisa_fdr(lm_v, 0.05)
  clus <- lisa_clusters(lm_v)
  pval <- lisa_pvalues(lm_v)
  lbl  <- lisa_labels(lm_v)

  panel[[paste0("lisa_", v)]]     <- ifelse(pval <= cut, lbl[clus + 1], "Not significant")
  panel[[paste0("lisa_p_", v)]]   <- pval
  uni[[v]] <- list(fdr_cutoff = cut,
                   n_sig = sum(pval <= cut),
                   n_hh  = sum(pval <= cut & clus == 1),
                   n_ll  = sum(pval <= cut & clus == 2))
  message(v, ": FDR cutoff ", signif(cut, 3), ", ", uni[[v]]$n_sig,
          " significant, ", uni[[v]]$n_hh, " high-high")
}
saveRDS(uni, file.path(P$interim, "univariate_lisa_summary.rds"))

# The number the abstract needs: LGAs that are high-high on NEITHER burden map.
panel$uni_hh_any <- (panel$lisa_v1_ch_chronicity == "High-High") |
                    (panel$lisa_v2_amn           == "High-High") |
                    (panel$lisa_v3_malaria       == "High-High")

# --- 4. Bivariate LISA ------------------------------------------------------

pairs_list <- list(c("v1_ch_chronicity", "v2_amn"),
                   c("v1_ch_chronicity", "v3_malaria"),
                   c("v2_amn",           "v3_malaria"))

bi_summary <- purrr::map_dfr(pairs_list, function(pr) {
  d  <- st_drop_geometry(panel)[paste0("z_", pr)]
  bl <- local_bimoran(w_queen, d, permutations = 99999, seed = SEED)
  cut  <- lisa_fdr(bl, 0.05)
  clus <- lisa_clusters(bl); pval <- lisa_pvalues(bl); lbl <- lisa_labels(bl)
  col  <- paste0("bilisa_", pr[1], "__", pr[2])
  panel[[col]] <<- ifelse(pval <= cut, lbl[clus + 1], "Not significant")
  tibble(pair = paste(pr, collapse = " x "),
         fdr_cutoff = cut, n_sig = sum(pval <= cut),
         n_hh = sum(pval <= cut & clus == 1))
})
write_tab(bi_summary, "table_bivariate_lisa")
print(bi_summary)

# --- 5. Figures -------------------------------------------------------------

tmap_mode("plot")

# Figure 1: the current operational picture, four raw choropleths
f1 <- tm_shape(panel) +
  tm_polygons(VARS, style = "quantile", n = 5, palette = "YlOrRd",
              title = unname(VAR_LABELS), border.alpha = 0.3) +
  tm_facets(free.scales = TRUE, ncol = 2) +
  tm_layout(legend.outside = TRUE, frame = FALSE)
save_fig(f1, "fig1_four_choropleths", w = 11, h = 9)

# Figure 2: univariate LISA cluster maps, FDR corrected
lisa_cols <- paste0("lisa_", VARS)
pal <- c("High-High" = "#b2182b", "Low-Low" = "#2166ac",
         "High-Low" = "#ef8a62", "Low-High" = "#67a9cf",
         "Not significant" = "grey90", "Undefined" = "grey70",
         "Isolated" = "grey70")
f2 <- tm_shape(panel) +
  tm_polygons(lisa_cols, palette = pal, border.alpha = 0.3,
              title = unname(VAR_LABELS)) +
  tm_facets(free.scales = TRUE, ncol = 2) +
  tm_layout(legend.outside = TRUE, frame = FALSE)
save_fig(f2, "fig2_univariate_lisa", w = 11, h = 9)

# Figure 3: bivariate LISA
bi_cols <- grep("^bilisa_", names(panel), value = TRUE)
f3 <- tm_shape(panel) +
  tm_polygons(bi_cols, palette = pal, border.alpha = 0.3) +
  tm_facets(free.scales = TRUE, ncol = 3) +
  tm_layout(legend.outside = TRUE, frame = FALSE)
save_fig(f3, "fig3_bivariate_lisa", w = 13, h = 6)

st_write(panel, file.path(P$processed, "panel_lisa.gpkg"), delete_dsn = TRUE, quiet = TRUE)
message("03_lisa complete")
