# Dual-burden communities, North West Nigeria: reduced-scope analysis pipeline

**Purpose.** Produce defensible numbers for the GFS 2027 abstract by 9 September 2026, using only data that is already public. The Bayesian small area estimation version remains the journal paper and is deliberately excluded from this pipeline.

**Analytical frame.** 186 Local Government Areas across Jigawa, Kaduna, Kano, Katsina, Kebbi, Sokoto and Zamfara.

---

## 1. What changed from the full design, and why

| Layer | Full design | Reduced scope | Consequence |
|---|---|---|---|
| Nutrition (V2) | Bayesian small area estimation of GAM from geolocated NNHS and SMART clusters | IPC Acute Malnutrition phase, mapped from AMN analysis domain to LGA | Coarser, and shares a consensus methodology with V1. **This must be stated as a limitation in the abstract's method section and in the paper.** The correlation between V1 and V2 will be partly methodological |
| Disease (V3) | DHIS2 confirmed malaria, completeness and care-seeking adjusted | Malaria Atlas Project incidence surface, population-weighted zonal mean, with DHIS2 used only if the extract arrives in time | Loses the care-seeking argument, gains independence from health system reporting. On balance an acceptable trade for six weeks |
| Uncertainty | 200 posterior draws propagated | None. Point estimates only | Class stability cannot be reported. Do not claim it |
| Robustness | Full suite | Weights sensitivity, k sensitivity, algorithm concordance, rurality residualisation only | Sufficient for an abstract, not sufficient for submission to a methods journal |

The rurality residualisation is **not** reduced. It is the argument, and it survives intact.

---

## 2. Data acquisition checklist

Complete in week one. Nothing downstream can start until the first two rows are done.

| # | Dataset | Source | Format | Status |
|---|---|---|---|---|
| 1 | Cadre Harmonisé, West and Central Africa, admin2 with population per phase | HDX, dataset `cadre-harmonise` at https://data.humdata.org/dataset/cadre-harmonise | CSV | ☐ |
| 2 | LGA and ward boundaries, Nigeria | GRID3 Nigeria portal, https://grid3.gov.ng | Shapefile / GeoPackage | ☐ |
| 3 | IPC Acute Malnutrition analyses, Nigeria North East and North West | https://www.ipcinfo.org, country analysis pages | PDF plus shapefile where published | ☐ |
| 4 | Malaria incidence and *Pf*PR<sub>2-10</sub> | Malaria Atlas Project, https://data.malariaatlas.org | GeoTIFF | ☐ |
| 5 | Motorised and walking travel time to healthcare | MAP accessibility layers (Weiss et al. 2020) | GeoTIFF | ☐ |
| 6 | Population counts and age-sex structure | WorldPop bottom-up Nigeria v2.0, https://wopr.worldpop.org | GeoTIFF plus LGA summary CSV | ☐ |
| 7 | Settlement extents and classification | GRID3 Nigeria | Shapefile | ☐ |
| 8 | Health facility locations | GRID3 Nigeria health facilities | Shapefile / CSV | ☐ |
| 9 | Conflict events | ACLED, https://acleddata.com (free academic access, registration required) | CSV | ☐ |
| 10 | Cropping system, descriptor only | MapSPAM, https://mapspam.info | GeoTIFF | ☐ |
| 11 | Rainfall, descriptor only | CHIRPS | GeoTIFF | ☐ |
| 12 | *Optional upgrade* NHMIS/DHIS2 malaria extract | FMoH DPRS request | CSV | ☐ |

Place everything under `data/raw/` using the exact subfolder names referenced in `R/00_setup.R`.

**The row that will cost you the most time is not on this list.** It is reconciling Cadre Harmonisé LGA names against GRID3 LGA names. Expect roughly 15 to 30 mismatches across 186 units, arising from spelling variants, hyphenation and one or two genuine boundary disputes. `R/01_build_layers.R` writes an unmatched list to `data/interim/name_mismatches.csv`; resolve it by hand into `data/raw/crosswalk_ch_grid3.csv` and rerun. Budget two full days for this and do not start it in week three.

---

## 3. Run order

```
R/00_setup.R                          # sourced by everything else, do not run alone
R/01_build_layers.R                   # boundaries, crosswalk, V1 to V4, rurality inputs
R/02_assemble_panel.R                 # merge, QC, standardise, Table 1
R/03_lisa.R                           # global stats, univariate LISA, bivariate LISA, Figures 1 to 3
R/04_cluster_and_rurality.R           # multivariate local Geary, SKATER, residualisation, Figures 4 to 6
R/05_characterise_and_report.R        # Tables 2 to 5, population burden
R/99_abstract_numbers.R               # prints the eight numbers the abstract needs
py/crosscheck.py                      # independent replication of the multivariate step in PySAL
```

`py/crosscheck.py` is not optional. Two independent implementations of the multivariate local Geary agreeing is the cheapest credibility you will ever buy, and if they disagree you need to know before September, not after a reviewer finds it.

---

## 4. Six-week schedule

Today is 1 August 2026. The deadline is 11 September. **Target submission is 9 September**, therefore two days of buffer exist and should not be spent.

| Week | Dates | Work | Gate at end of week |
|---|---|---|---|
| 1 | 3 to 9 Aug | Acquire items 1 to 8. Build boundaries. Resolve the CH to GRID3 name crosswalk | All 186 LGAs matched, zero unresolved names |
| 2 | 10 to 16 Aug | Construct V1 to V4 and the rurality index. Run `01` and `02` | Panel of 186 rows, 4 complete variables, correlation matrix inspected |
| 3 | 17 to 23 Aug | Weights, global statistics, univariate and bivariate LISA. Run `03` | Figures 1 to 3 produced. **Sanity check: does the univariate malaria map look like the published MAP pattern? If not, stop and find the error** |
| 4 | 24 to 30 Aug | Multivariate local Geary, SKATER, k selection, algorithm concordance. Run `04` first half and `py/crosscheck.py` | A stable k chosen with a written justification, not an eyeballed elbow |
| 5 | 31 Aug to 6 Sep | Rurality residualisation and adjusted Rand index. Characterisation and population burden. Run `04` second half, `05` | ARI computed. Interpretation fixed per the pre-committed rule below |
| 6 | 7 to 9 Sep | Fill the abstract, internal read, submit | Submitted |

### Kill gates

| Gate | Condition | Action if failed |
|---|---|---|
| End of week 1 | CH to GRID3 crosswalk complete | Reduce the frame to the states that did reconcile, and say so. Four states and roughly 110 LGAs is still a viable abstract. Do not extend into week 2 |
| End of week 2 | All four variables present for at least 170 of 186 LGAs | Drop V3 to a three-variable analysis rather than imputing. A three-variable dual-burden paper is honest; an imputed four-variable one is not |
| End of week 4 | SKATER produces a stable solution across at least two algorithms | Report the multivariate local Geary result alone and drop the typology claim from the abstract. Retitle accordingly |
| End of week 5 | ARI computed | **No fallback.** If the ARI is below 0.3, the abstract reports that the typology reduces to a rurality gradient. That is the finding and it is submittable |

### The pre-committed interpretation rule

Written down now so that it cannot be revised in September.

| Adjusted Rand index | Reported conclusion |
|---|---|
| Above 0.6 | The dual-burden typology is substantially independent of the settlement gradient |
| 0.3 to 0.6 | A rurality core with meaningful deviations. The contribution becomes the identification of the deviations |
| Below 0.3 | Multivariate clustering of these layers at LGA level adds little to a settlement classification. Reported as a negative methodological finding |

---

## 5. Environment

R 4.3 or later:

```r
install.packages(c("sf","terra","exactextractr","dplyr","tidyr","readr","stringr",
                   "stringdist","spdep","rgeoda","ClustGeo","mclust","ggplot2",
                   "tmap","patchwork","janitor","here"))
```

Python 3.10 or later:

```
pip install geopandas libpysal esda spopt numpy pandas scikit-learn matplotlib
```

Record `sessionInfo()` and `pip freeze` into `docs/` on the day you generate the final figures. Set every seed. The scripts use `SEED <- 20260901` throughout.
