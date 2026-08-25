# 99_abstract_numbers.R ------------------------------------------------------
# Prints the eight values the GFS 2027 abstract needs, and nothing else.
# Run this last. Copy the block it prints straight into the submission form.

source(here::here("R", "00_setup.R"))

panel <- st_read(file.path(P$processed, "panel_final.gpkg"), quiet = TRUE)
meta  <- readRDS(file.path(P$interim, "cluster_meta.rds"))
bi    <- read_csv(file.path(P$tab, "table_bivariate_lisa.csv"), show_col_types = FALSE)
ch    <- read_csv(file.path(P$interim, "layers_raw.csv"), show_col_types = FALSE)

d <- st_drop_geometry(panel)

N   <- max(ch$n_cycles, na.rm = TRUE)                      # CH cycles used
K   <- meta$K                                              # contiguous classes
ARI <- meta$ARI

dual <- d %>% filter(grepl("^1\\.|^2\\.", type))           # types 1 and 2
N1  <- nrow(dual)
N2  <- sum(grepl("^1\\.", d$type))                         # also access-deprived
P_u5 <- sum(dual$pop_u5, na.rm = TRUE) / 1e6               # millions of under-fives

# N3: dual-burden LGAs that were NOT high-high on ANY single-burden LISA map.
# This is the sentence in the abstract that carries the argument.
N3 <- dual %>% filter(!uni_hh_any) %>% nrow()

# X: agreement between the best bivariate solution and the multivariate one
bi_best <- bi %>% slice_max(n_hh, n = 1)
X <- round(bi_best$n_hh[1] / max(N1, 1), 2)

Y <- round(100 * mean(d$skater_raw == d$skater_res), 1)

cat("\n================ ABSTRACT NUMBERS ================\n")
cat(sprintf("[N]   Cadre Harmonise cycles ..................... %s\n", N))
cat(sprintf("[K]   contiguous classes ........................ %s\n", K))
cat(sprintf("[N1]  convergent dual-burden LGAs ............... %s\n", N1))
cat(sprintf("[N2]  of which severely access-constrained ...... %s\n", N2))
cat(sprintf("[P]   under-fives in those LGAs, millions ....... %.1f\n", P_u5))
cat(sprintf("[N3]  dual-burden but not HH on any single map .. %s\n", N3))
cat(sprintf("[X]   bivariate agreement with multivariate ..... %.2f\n", X))
cat(sprintf("[Y]   per cent retaining class after residual ... %.1f\n", Y))
cat(sprintf("[ARI] adjusted Rand index ....................... %.3f\n", ARI))
cat("==================================================\n\n")

if (N3 < 3) {
  cat("WARNING: N3 is small. Replace the abstract clause 'confirming that\n",
      "superposition understates joint risk' with 'indicating that the\n",
      "two-map approach recovers most, though not all, of the joint\n",
      "structure'. Do not keep the claim and shrink the number.\n\n")
}
if (ARI < 0.3) {
  cat("WARNING: ARI below 0.3. Per the pre-committed rule, the abstract must\n",
      "report that the typology reduces to a settlement gradient. Rewrite\n",
      "section 3 and section 4 accordingly before submitting.\n\n")
}
if (K < 4) {
  cat("NOTE: fewer than four classes. The six-type schema in the paper design\n",
      "will not be fully populated. Report the classes obtained, not the\n",
      "schema anticipated.\n\n")
}
