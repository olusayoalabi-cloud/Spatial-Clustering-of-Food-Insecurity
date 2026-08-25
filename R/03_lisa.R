# 03_lisa.R ------------------------------------------------------------------
# Weights, global statistics, univariate LISA (the comparator), bivariate LISA.
# Figures 1 to 3. Three variables, therefore three bivariate pairs, which is
# convenient: the pairwise set is now complete rather than a selection.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel.gpkg"), quiet = TRUE)
zvars <- paste0("z_", VARS)

# --- 1. Weights -------------------------------------------------------------

w_queen <- queen_weights(panel)

# GetNeighborSize() takes one index at a time, not a vector -- passing the
# whole seq_len(nrow(panel)) vector fails inside rgeoda's C++ layer with
# "Expecting a single value: [extent=186]", which (having no queen_weights
# output printed before it) looks like queen_weights() itself failed. It
# doesn't; confirmed by isolating each call separately.
conn <- tibble(lga = panel$lga,
               n_neighbours = sapply(seq_len(nrow(panel)) - 1L, w_queen$GetNeighborSize))
write_tab(conn, "qc_connectivity")
message("queen connectivity: min ", min(conn$n_neighbours),
        ", median ", median(conn$n_neighbours),
        ", max ", max(conn$n_neighbours))
if (min(conn$n_neighbours) == 0) {
  stop("Island present under queen contiguity. Either merge the unit or adopt ",
       "knn as primary and state it. Do not proceed silently.")
}

nb <- poly2nb(panel, queen = TRUE)
lw <- nb2listw(nb, style = "W", zero.policy = TRUE)

# --- 2. Global statistics ---------------------------------------------------

global_tab <- map_dfr(VARS, function(v) {
  x  <- panel[[paste0("z_", v)]]
  mi <- moran.mc(x, lw, nsim = 9999, zero.policy = TRUE)
  gc <- geary.mc(x, lw, nsim = 9999, zero.policy = TRUE)
  tibble(variable = v, label = VAR_LABELS[[v]],
         morans_i = unname(mi$statistic), moran_p = mi$p.value,
         gearys_c = unname(gc$statistic), geary_p = gc$p.value)
})
write_tab(global_tab, "table_global_autocorrelation")
print(global_tab)

# --- 3. Univariate LISA, FDR controlled -------------------------------------
# Reproduces current operational practice. Exists to be beaten.

uni <- list()
for (v in VARS) {
  lm_v <- local_moran(w_queen, st_drop_geometry(panel)[paste0("z_", v)],
                      permutations = 99999, seed = SEED)
  cut  <- lisa_fdr(lm_v, 0.05)
  clus <- lisa_clusters(lm_v); pval <- lisa_pvalues(lm_v); lbl <- lisa_labels(lm_v)

  panel[[paste0("lisa_", v)]]   <- ifelse(pval <= cut, lbl[clus + 1], "Not significant")
  panel[[paste0("lisa_p_", v)]] <- pval
  uni[[v]] <- list(fdr_cutoff = cut, n_sig = sum(pval <= cut),
                   n_hh = sum(pval <= cut & clus == 1),
                   n_ll = sum(pval <= cut & clus == 2))
  message(v, ": FDR cutoff ", signif(cut, 3), ", ", uni[[v]]$n_sig,
          " significant, ", uni[[v]]$n_hh, " high-high")
}
saveRDS(uni, file.path(P$interim, "univariate_lisa_summary.rds"))

# The quantity the abstract's N3 depends on: high-high on ANY single map.
# With three variables this now covers the complete univariate comparator set.
panel$uni_hh_any <- Reduce(`|`, lapply(VARS, function(v)
  panel[[paste0("lisa_", v)]] == "High-High"))
message("LGAs high-high on at least one single-variable map: ",
        sum(panel$uni_hh_any))

# --- 4. Bivariate LISA, all three pairs -------------------------------------

pairs_list <- combn(VARS, 2, simplify = FALSE)

bi_summary <- map_dfr(pairs_list, function(pr) {
  d  <- st_drop_geometry(panel)[paste0("z_", pr)]
  bl <- local_bimoran(w_queen, d, permutations = 99999, seed = SEED)
  cut  <- lisa_fdr(bl, 0.05)
  clus <- lisa_clusters(bl); pval <- lisa_pvalues(bl); lbl <- lisa_labels(bl)
  col  <- paste0("bilisa_", pr[1], "__", pr[2])
  panel[[col]] <<- ifelse(pval <= cut, lbl[clus + 1], "Not significant")
  tibble(pair = paste(pr, collapse = " x "), fdr_cutoff = cut,
         n_sig = sum(pval <= cut), n_hh = sum(pval <= cut & clus == 1))
})
write_tab(bi_summary, "table_bivariate_lisa")
print(bi_summary)

# --- 5. Figures -------------------------------------------------------------

tmap_mode("plot")
pal <- c("High-High" = "#b2182b", "Low-Low" = "#2166ac",
         "High-Low" = "#ef8a62", "Low-High" = "#67a9cf",
         "Not significant" = "grey90", "Undefined" = "grey70",
         "Isolated" = "grey70")

# Multi-column tm_polygons() applies one title to every facet, therefore all
# three panels inherited the first variable's label. Building each panel
# separately and composing with tmap_arrange gives each its own legend title.

panel_map <- function(col, title, style_args) {
  do.call(tm_polygons,
          c(list(col = col, title = title, border.alpha = 0.3), style_args)) |>
    (\(layer) tm_shape(panel) + layer +
       tm_layout(legend.outside = TRUE, frame = FALSE,
                 panel.labels = title))()
}

f1 <- tmap_arrange(
  panel_map(VARS[1], VAR_LABELS[[VARS[1]]],
            list(style = "quantile", n = 5, palette = "YlOrRd")),
  panel_map(VARS[2], VAR_LABELS[[VARS[2]]],
            list(style = "quantile", n = 5, palette = "YlOrRd")),
  panel_map(VARS[3], VAR_LABELS[[VARS[3]]],
            list(style = "quantile", n = 5, palette = "YlOrRd")),
  ncol = 3)
save_fig(f1, "fig1_three_choropleths", w = 14, h = 5.5)

f2 <- tmap_arrange(
  panel_map(paste0("lisa_", VARS[1]), VAR_LABELS[[VARS[1]]], list(palette = pal)),
  panel_map(paste0("lisa_", VARS[2]), VAR_LABELS[[VARS[2]]], list(palette = pal)),
  panel_map(paste0("lisa_", VARS[3]), VAR_LABELS[[VARS[3]]], list(palette = pal)),
  ncol = 3)
save_fig(f2, "fig2_univariate_lisa", w = 14, h = 5.5)

bi_cols <- grep("^bilisa_", names(panel), value = TRUE)
bi_titles <- map_chr(bi_cols, function(cc) {
  parts <- str_split(str_remove(cc, "^bilisa_"), "__")[[1]]
  paste(VAR_LABELS[parts[1]], "x", VAR_LABELS[parts[2]])
})
f3 <- tmap_arrange(
  panel_map(bi_cols[1], bi_titles[1], list(palette = pal)),
  panel_map(bi_cols[2], bi_titles[2], list(palette = pal)),
  panel_map(bi_cols[3], bi_titles[3], list(palette = pal)),
  ncol = 3)
save_fig(f3, "fig3_bivariate_lisa", w = 14, h = 5.5)

st_write(panel, file.path(P$processed, "panel_lisa.gpkg"),
         delete_dsn = TRUE, quiet = TRUE)
message("03_lisa complete")
