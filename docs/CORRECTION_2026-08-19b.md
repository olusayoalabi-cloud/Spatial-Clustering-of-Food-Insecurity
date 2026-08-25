# Correction: the access test was circular

**Date:** 19 August 2026
**Severity:** affects the paper's headline finding

---

## 1. What went wrong

`05_characterise_and_report.R` computed a Wilcoxon rank-sum test of walking travel time across the SKATER classes, reporting W = 1532, p < 0.0001, and the pipeline report presented it as a formally tested result.

**The test is circular.** `v4_traveltime` is one of the three clustering variables. The classes were formed partly on the basis of travel time, therefore they differ on travel time by construction, and the p-value was determined before any data were examined. The test establishes nothing.

I wrote that test into the script on 19 August and it should not have been there. The error is mine.

## 2. What replaces it

`06_access_holdout_test.R`, new. It clusters on the two burden variables alone, namely food insecurity chronicity and malaria incidence, then examines travel time across the resulting classes. Travel time now plays no part in forming the groups, therefore any difference is a finding rather than an artefact.

The script selects k under the same operational rule as the main analysis, so the two partitions are comparable, and it reports three things:

| Output | Purpose |
|---|---|
| `table8_access_by_burden_class.csv` | Access profile of each burden class |
| `table8b_access_holdout_test.csv` | **The admissible test.** Wilcoxon with confidence interval and rank-biserial effect size |
| `table8c_partition_correspondence.csv` | Adjusted Rand index between the burden-only and full partitions, indicating how much v4 contributed to the original clustering |

Three outcomes are possible and the script states the consequence of each rather than assuming the convenient one.

| Result | Consequence |
|---|---|
| Dual-burden areas significantly more accessible | The finding is established properly and is considerably stronger than the circular version, since it survives removing the variable that produced it |
| Dual-burden areas significantly less accessible | The pattern reverses. The earlier reading was an artefact and the abstract must be rewritten |
| No significant difference | The pattern was driven by v4's own contribution to the clustering. Report class medians descriptively and drop the separable-axes claim |

The third outcome is a real possibility and should not be treated as failure. It would mean the honest version of the paper reports a burden typology without an access claim, which remains publishable.

The block in `05` is retained but relabelled `table6_access_descriptive_only` with a warning in the script and in the console output. Class medians may be reported as a description of the partition, without a p-value and without the word "significant".

---

## 3. Descriptor testing: effect sizes replace p-values

The 19 August report presented seven descriptors, all significant, with rainfall CV moving from p = 0.145 to p = 0.0007 on a change of grouping.

That pattern is expected rather than impressive. SKATER enforces contiguity, therefore the classes are spatially coherent by construction, and any spatially autocorrelated descriptor will differ across them almost automatically. Rainfall, cropping area, conflict rate and population density are all strongly autocorrelated. Kruskal-Wallis assumes independent observations, which these are not, so the nominal p-values understate Type I error.

`table3b_kruskal.csv` is replaced by `table3b_descriptor_effect_sizes.csv`, which reports eta-squared as the primary quantity and marks the naive p-value as not for reporting. For the five descriptors with the largest effects, a spatial permutation null gives an honest p-value: class labels are permuted by generating random contiguous partitions of the same k and floor, thereby preserving the spatial structure under the null rather than destroying it.

The permutation runs 999 iterations and takes several minutes. Set `RUN_SPATIAL_NULL <- FALSE` to skip it, and then report effect sizes only.

---

## 4. Two verifications

`07_verify_matching_and_band.R`, new. It answers two questions the pipeline report leaves open.

### 4.1 Is the label matching optimal?

Class 3 reported 0 of 29 retained, with its members moving mostly into class 2's residualised equivalent. That is arithmetically odd. If the residualised class matched to raw class 2 contains 24 from raw 2 plus 29 from raw 3, whilst the 13 leavers from raw 2 sit in the class matched to raw 3, the current assignment scores 24 on those two rows where swapping them would score 42. Since `solve_LSAP` maximises total overlap, it should have found the swap.

With k of 4 there are only 24 permutations, therefore the script checks all of them exhaustively and reports whether a better one exists. If it does, `match_labels()` is faulty and both the 42-mover figure and Figure 6 need regenerating.

If the matching proves optimal, the dissolution is genuine and deserves explanation in the paper rather than a footnote. A class defined by extreme chronicity, at z = 1.89 on a variable residualising at R² = 0.030, should not dissolve on rurality adjustment unless the reorganisation is driven by the other two variables. That is worth understanding.

### 4.2 Does the chosen MAP band reproduce a published national figure?

The band diagnostic settled on band 1, and the reasoning was sound, but the decisive external test returned a near-tie of 0.976 against 0.973 and therefore did not discriminate. The conclusion rests on the ordering chain and a magnitude judgement.

The script adds a sharper test: aggregate each band to a population-weighted national mean and multiply out to an implied case count, then compare against the published MAP or World Malaria Report figure for Nigeria in the same year. A mean surface reproduces the published number. An uncertainty surface does not. That is one number against one published number.

It also flags the file integrity question. **A band with zero valid pixels in both the incidence and PfPR rasters is more likely a damaged download, clip or export than a band convention.** Before building further on these files, download one year fresh through `malariaAtlas::getRaster()`, which returns named layers, and compare. If the fresh file carries three bands rather than four with one empty, the current files should be replaced.

This matters because test 4 in the band diagnostic found rank correlations of 0.89, 0.84 and 0.71 across bands, all below the 0.95 threshold, therefore the band choice is load-bearing by the diagnostic's own criterion.

---

## 5. Two smaller corrections

**"Both rules land on k = 4" is not corroboration.** The rejected rule mechanically returns the second k in any scanned range, and 4 is the second k scanned. Agreement was guaranteed by the arithmetic and confirms nothing. Remove the sentence rather than presenting it as reassurance.

**N3 is still unreported.** `99_abstract_numbers.R` now prints it prominently and warns if it is zero, in which case the claim that superposition understates joint risk must be removed from the abstract entirely rather than softened.

---

## 6. Run order

| # | Command | Check |
|---|---|---|
| 1 | `Rscript R/07_verify_matching_and_band.R` | Matching optimality; national band check; file integrity |
| 2 | If matching is not optimal, fix `match_labels()` and rerun `04` | Mover count and Figure 6 |
| 3 | `Rscript R/05_characterise_and_report.R` | `table3b_descriptor_effect_sizes.csv`; `table6` now labelled descriptive |
| 4 | `Rscript R/06_access_holdout_test.R` | **`table8b` is the access finding** |
| 5 | `Rscript R/99_abstract_numbers.R` | N3, and the matched retention figure |

Step 4 is the one that determines what the abstract can claim. Do not fill the abstract's fourth section until it has run.
