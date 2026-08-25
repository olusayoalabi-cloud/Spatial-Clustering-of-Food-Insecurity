# 01a_ch_diagnostic.R --------------------------------------------------------
# RUN THIS FIRST, BEFORE 01_build_layers.R.
#
# The sufficiency check found coverage for the seven target states fluctuating
# between 139 and 242 LGAs across cycles, with some 2022 and 2023 cycles
# exceeding 186. A count above 186 means duplicate rows, and duplicates inflate
# the chronicity denominator silently. This script establishes the true shape of
# the panel and writes a defensible cycle list. Nothing downstream should run
# until its three gates pass.

source(here::here("R", "00_setup.R"))

ch <- read_excel(F$ch_xlsx) |> clean_names()

message("workbook columns:")
print(names(ch))

nga <- ch |>
  filter(adm0_name %in% c("Nigeria", "NIGERIA", "nigeria")) |>
  filter(adm1_name %in% NW_STATES)

# The workbook carries blank rows (adm1_name populated, adm2_name and
# adm2_pcod2 both NA) scattered across all seven states: 333 of 5,442 NW rows,
# roughly 6 per cent. Confirmed on inspection, not a boundary or naming issue.
# These are what turned "186 LGAs" into "187" in several kept cycles.
n_blank <- sum(is.na(nga$adm2_name))
if (n_blank > 0) message("dropping ", n_blank, " blank-row artefacts (adm2_name NA)")
nga <- nga |> filter(!is.na(adm2_name))

message("Nigeria NW rows in workbook: ", nrow(nga))

# --- 1. What cycle identifiers exist ---------------------------------------
# The data dictionary (consolidation-of-ch-data-2014-march-2023) defines chtype,
# exercise_year and reference_year. A cycle is exercise_year x reference_label.

nga <- nga |>
  mutate(cycle_id = paste0(exercise_year, "_", reference_label),
         chtype   = str_to_lower(chtype))

message("chtype values present: ", paste(unique(nga$chtype), collapse = ", "))

# --- 2. Coverage by cycle ---------------------------------------------------

coverage <- nga |>
  group_by(exercise_year, reference_label, cycle_id, chtype) |>
  summarise(
    n_rows        = n(),
    n_adm2_unique = n_distinct(adm2_name),
    n_adm2_pcode  = n_distinct(adm2_pcod2),
    .groups = "drop"
  ) |>
  mutate(
    dup_flag = n_adm2_unique != n_adm2_pcode | n_adm2_unique > EXPECTED_N_LGA,
    keep     = chtype == CH_TYPE_KEEP &
               exercise_year >= CH_START_YEAR &
               n_adm2_unique >= EXPECTED_N_LGA
  ) |>
  arrange(exercise_year, reference_label)

write_tab(coverage, "diag_ch_coverage_by_cycle")
print(coverage, n = Inf)

# --- 3. Duplicate diagnosis -------------------------------------------------
# Where a cycle exceeds 186, list the offending names so the cause can be seen
# rather than guessed. Two usual causes: an LGA appearing under both a name and
# an alternate spelling, or a state appearing in two CH sub-analyses.

dups <- nga |>
  group_by(cycle_id, adm1_name, adm2_name) |>
  filter(n() > 1) |>
  summarise(n_rows = n(), pcodes = paste(unique(adm2_pcod2), collapse = "|"),
            .groups = "drop") |>
  arrange(desc(n_rows))

if (nrow(dups) > 0) {
  write_tab(dups, "diag_ch_duplicates")
  message("\nDUPLICATES FOUND: ", nrow(dups), " name-within-cycle repeats. ",
          "See diag_ch_duplicates.csv. Resolve before building V1: either the ",
          "pcode differs (two genuine units) or it does not (one unit counted ",
          "twice).")
} else {
  message("\nNo within-cycle duplicate adm2 names.")
}

# --- 4. Which LGAs are analysed in which cycles -----------------------------
# This matrix is what the chronicity denominator must be built from. An LGA
# analysed in 9 of 12 kept cycles has a denominator of 9, not 12.

kept <- coverage |> filter(keep) |> pull(cycle_id)
message("\ncycles retained: ", length(kept))
message(paste(kept, collapse = ", "))

if (length(kept) < 6) {
  stop("Fewer than six usable cycles. A chronicity index over this few cycles ",
       "is a short average, not a chronicity measure. Either widen the window ",
       "and accept ragged coverage explicitly, or redefine V1 as a single ",
       "recent current-cycle phase and say so in the methods.")
}

presence <- nga |>
  filter(cycle_id %in% kept) |>
  distinct(adm2_pcod2, adm2_name, adm1_name, cycle_id) |>
  dplyr::count(adm2_pcod2, adm2_name, adm1_name, name = "n_cycles_analysed")
  # dplyr:: qualified: mclust::count(x, bins) masks dplyr::count() once
  # mclust is attached in 00_setup.R, since mclust loads after dplyr.

write_tab(presence, "diag_ch_lga_cycle_presence")

message("\nLGAs appearing in kept cycles: ", nrow(presence))
message("distribution of cycles analysed per LGA:")
print(table(presence$n_cycles_analysed))

ragged <- sum(presence$n_cycles_analysed < length(kept))
message(ragged, " LGAs are analysed in fewer than all ", length(kept),
        " kept cycles. The chronicity denominator must be per-LGA.")

# --- 5. Gates ---------------------------------------------------------------

gate1 <- nrow(presence) >= EXPECTED_N_LGA
gate2 <- nrow(dups) == 0 || all(!coverage$dup_flag[coverage$keep])
gate3 <- length(kept) >= 6

message("\n=== CH DIAGNOSTIC GATES ===")
message("gate 1, at least 186 LGAs present across kept cycles: ", gate1)
message("gate 2, no unresolved duplicates in kept cycles: ", gate2)
message("gate 3, at least six kept cycles: ", gate3)

saveRDS(list(kept_cycles = kept, coverage = coverage, presence = presence),
        file.path(P$interim, "ch_diagnostic.rds"))

if (!(gate1 && gate2 && gate3)) {
  stop("One or more CH gates failed. Resolve before running 01_build_layers.R. ",
       "Do not proceed by relaxing EXPECTED_N_LGA.")
}
message("all gates pass. proceed to 01_build_layers.R")
