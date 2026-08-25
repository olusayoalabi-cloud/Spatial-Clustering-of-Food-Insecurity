# 99_abstract_numbers.R ------------------------------------------------------
# Prints the values the GFS 2027 abstract needs, and the warnings that stop you
# keeping a claim whilst shrinking the number behind it. Run last.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel_final.gpkg"), quiet = TRUE)
meta  <- readRDS(file.path(P$interim, "cluster_meta.rds"))
bi    <- read_csv(file.path(P$tab, "table_bivariate_lisa.csv"), show_col_types = FALSE)

d <- st_drop_geometry(panel)

N   <- max(d$n_cycles_analysed, na.rm = TRUE)   # CH cycles, max per LGA
Nmin <- min(d$n_cycles_analysed, na.rm = TRUE)  # ragged panel floor
K   <- meta$K
ARI <- meta$ARI

dual <- d |> filter(grepl("^1\\.|^2\\.", type))
N1 <- nrow(dual)
N2 <- sum(grepl("^1\\.", d$type))
P_u5 <- sum(dual$pop_u5, na.rm = TRUE) / 1e6
N3 <- dual |> filter(!uni_hh_any) |> nrow()

bi_best <- bi |> slice_max(n_hh, n = 1)
X <- round(bi_best$n_hh[1] / max(N1, 1), 2)
# skater_res carries raw (unmatched) SKATER label IDs -- differencing against
# it counts label permutation as reassignment, the exact inflation 04's
# match_labels() exists to remove (87 naive movers vs 42 matched, confirmed
# in the 19 Aug run). skater_res_matched is the corrected column; report only
# that one here, per REFRAME_2026-08-19.md Part 1 fix #1.
stopifnot("skater_res_matched" %in% names(d))
Y <- round(100 * mean(d$skater_raw == d$skater_res_matched), 1)

# Type 6 is the group the abstract's fourth section describes: moderate burden,
# severe access constraint. Report it even though it has no placeholder.
N6 <- sum(grepl("^6\\.", d$type))

cat("\n================ ABSTRACT NUMBERS ================\n")
cat(sprintf("[N]   CH cycles, max per LGA ................... %s\n", N))
cat(sprintf("      CH cycles, min per LGA (ragged floor) .... %s\n", Nmin))
cat(sprintf("[K]   contiguous classes ....................... %s\n", K))
cat(sprintf("[N1]  convergent dual-burden LGAs .............. %s\n", N1))
cat(sprintf("[N2]  of which severely access-constrained ..... %s\n", N2))
cat(sprintf("[P]   under-fives in those LGAs, millions ...... %.1f\n", P_u5))
cat(sprintf("[N3]  dual-burden, not HH on any single map .... %s\n", N3))
cat(sprintf("[X]   bivariate agreement with multivariate .... %.2f\n", X))
cat(sprintf("[Y]   per cent retaining class after residual .. %.1f\n", Y))
cat(sprintf("[ARI] adjusted Rand index ...................... %.3f\n", ARI))
cat(sprintf("      Type 6, access-constrained moderate ...... %s\n", N6))
cat("==================================================\n")
cat("Access finding: read table8b_access_holdout_test.csv, NOT table6.\n")
cat("The test in 05 is circular; v4 is a clustering variable.\n\n")

if (Nmin < N) {
  cat(sprintf("NOTE: the CH panel is ragged (%s to %s cycles per LGA). Write\n",
              Nmin, N),
      "     the abstract as 'across up to [N] cycles' and state the per-LGA\n",
      "     denominator in the methods.\n\n")
}
if (N3 < 3) {
  cat("WARNING: N3 is small. Replace 'indicating that superposition understates\n",
      "     joint risk' with 'indicating that the two-map approach recovers\n",
      "     most, though not all, of the joint structure'. Do not keep the\n",
      "     claim and shrink the number.\n\n")
}
if (ARI < 0.3) {
  cat("WARNING: ARI below 0.3. Per the pre-committed rule, sections 3 and 4\n",
      "     must report that the typology reduces to a settlement gradient.\n\n")
}
if (K < 4) {
  cat("NOTE: fewer than four classes. Report the classes obtained, not the\n",
      "     seven-type schema anticipated in the design.\n\n")
}
if (N6 == 0) {
  cat("NOTE: no access-constrained moderate-burden class emerged. The fourth\n",
      "     abstract section claims single-burden maps omit such areas. Either\n",
      "     support it from the spatial outliers or soften the claim.\n\n")
}
if (N3 == 0) {
  cat("WARNING: N3 is zero. Every dual-burden LGA is already high-high on at\n",
      "     least one single-variable map. The claim that superposition\n",
      "     understates joint risk is NOT supported and must be removed from\n",
      "     the abstract entirely, not softened.\n\n")
}
