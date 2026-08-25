# Data sources: verified links, access routes and known issues

**Study:** Dual-burden communities, North West Nigeria (186 LGAs)
**Compiled:** 1 August 2026
**Verification standard:** every URL below was resolved at the source on the compilation date. Nothing is reproduced from memory. Nevertheless, portals move, therefore re-check anything you have not opened yourself within the last month.

---

## A. Core analytical layers

These four populate V1 to V4. Nothing downstream runs without them.

| # | Layer | Dataset and provider | Unit / resolution | Period | Link | Access | Licence (verify) |
|---|---|---|---|---|---|---|---|
| A1 | **V1 food insecurity** | West and Central Africa Food Security Data: Cadre Harmonisé and IPC, Food Security and Nutrition Working Group WCA | Admin2 (LGA), with population per phase | Jan 2014 to Aug 2025, updated per cycle | https://data.humdata.org/dataset/cadre-harmonise | Open, no registration | Check the HDX dataset page; CH releases are normally open with attribution |
| A2 | **V2 nutrition** | See Table B. Two routes | | | | | |
| A3 | **V3 disease** | Malaria Atlas Project modelled surfaces: *Pf* incidence, *Pf*PR<sub>2-10</sub>, mortality | ~5 km raster | Annual, 2000 to latest | https://data.malariaatlas.org/maps | Open | CC BY, confirm per dataset |
| A4 | **V4 accessibility** | GRID3 NGA Travel Time (Nigeria-specific, preferred) | Raster | 2025 release | https://grid3.org/geospatial-data-nigeria | Open, may require free account on data.grid3.org | CC BY 4.0 |
| A5 | **V4 accessibility, fallback** | Global travel time to healthcare, Weiss et al. 2020, hosted by MAP | 1 km raster | 2019 base | https://data.malariaatlas.org/maps | Open | CC BY |
| A6 | **Denominators** | WorldPop / NPopC modelled gridded population estimates for Nigeria 2025, **version 3.0**, with age and sex | 3 arc-sec (~100 m) grid, plus LGA and ward summaries | 2025, projected to UN WPP total | https://wopr.worldpop.org/ and README at https://data.worldpop.org/repo/wopr/NGA/population/v3.0/NGA_population_v3_0_README.pdf | Open | CC BY 4.0 |

**On A1.** The HDX resource is an **XLSX workbook**, named in the pattern `cadre_harmonise_caf_ipc_<Mon><YY>.xlsx`, not a CSV. Filter on `adm0_name == "Nigeria"` and the seven North West states. The workbook carries the phase population breakdown, which is what the chronicity index needs; do not settle for the headline phase alone.

**On A4 versus A5.** GRID3 now publishes a Nigeria-specific travel time surface, which did not exist when the original design was drafted. Prefer it. It will be built on national road data rather than on a globally generalised friction surface, therefore it is closer to the reality your reviewers in Nigeria will know. Keep A5 as the sensitivity run, since the global surface is what the comparable literature uses and a reviewer may ask for it.

**On A6.** Version 3.0 supersedes the version 2.0 currently referenced in `01_build_layers.R`. It provides age and sex structure, which is exactly what the under-five denominator requires, and it is projected against the UN WPP national total of approximately 237.5 million. Use v3.0.

---

## B. The nutrition layer: two routes

| Route | Dataset | Unit | Link | Access | Assessment |
|---|---|---|---|---|---|
| **B1. Reduced scope (recommended for the abstract)** | IPC Acute Malnutrition analysis, Nigeria | LGA, within AMN analysis domains | https://www.ipcinfo.org/ipc-country-analysis/en/?country=NGA | Open | The **October 2025 analysis covers 204 LGAs across the North East, North West and North Central**, a substantial expansion on the 133 LGAs covered in 2024. This materially improves the route and largely removes the coverage objection |
| B1a | Latest AMN report, Oct 2025 to Sep 2026 | | https://www.ipcinfo.org/fileadmin/user_upload/ipcinfo/docs/IPC_Nigeria_Acute_Malnutrition_Oct2025_Sep2026_Report.pdf | Open | Contains the domain-level GAM, disease and WASH indicators used for characterisation |
| B1b | May 2024 to Apr 2025 analysis, for the time series | | https://www.ipcinfo.org/ipc-country-analysis/details-map/en/c/1159140/ | Open | 133 LGAs, of which 53 North West LGAs in Phase 3 or 4 |
| B1c | IPC Population Tracking Tool | Country, structured | https://www.ipcinfo.org/ipc-country-analysis/en/?country=NGA | Open, registration | Structured population figures, avoids PDF scraping |
| **B2. Full scope (journal paper)** | NNHS microdata, NBS | Survey cluster | https://microdata.nigerianstat.gov.ng/index.php/catalog | Registration and request | 2014 and 2015 rounds are catalogued and downloadable. **The 2018 round is published as a report PDF; the microdata is not visibly in the open catalogue** |
| B2a | NNHS 2018 report | State domain | https://www.nigerianstat.gov.ng/pdfuploads/NNHS_2018_Final%20Report.pdf | Open | Report only, use for validating aggregated SAE predictions |
| B2b | NNHS 2014 via FAO mirror | Survey cluster | https://microdata.fao.org/index.php/catalog/911 | Redirects to NBS login | Useful only as a metadata cross-check |
| B2c | Northwest SMART surveys, 2024 and 2025 | Domain, sometimes LGA | Request via UNICEF Nigeria and the Nutrition Sector | Request | The recent high-GAM readings sit here, therefore this is the request most worth making early |

**The blunt point on B2.** Geolocated cluster coordinates are the binding constraint on the small area estimation, and they are not in the open catalogue. Make the request in week one of whatever timeline you are on, not when you need the data, because the request is the schedule.

---

## C. Boundaries, settlements and infrastructure

| # | Dataset | Provider | Link | Note |
|---|---|---|---|---|
| C1 | GRID3 NGA Operational LGA Boundaries (Dec 2020) | GRID3 / CIESIN | https://grid3.org/geospatial-data-nigeria | The analytical frame. Also the naming authority against which CH names must be reconciled |
| C2 | GRID3 NGA Operational Wards v3.0 (July 2026) | GRID3 | https://grid3.org/geospatial-data-nigeria | Covers Jigawa, Kaduna, Kano, Katsina, Kebbi, Sokoto and Zamfara among others. Enables the ward-level MAUP sensitivity run |
| C3 | GRID3 NGA Settlement Extents v4.0 (March 2026) | GRID3 / CIESIN | https://grid3.org/geospatial-data-nigeria | **See the warning below** |
| C4 | GRID3 Nigeria Settlement Extents v02, HDX mirror | CIESIN | https://data.humdata.org/dataset/grid3-nigeria-settlement-extents-version-02 | Mirror, useful if the portal is down |
| C5 | GRID3 NGA Health Facilities v2.0 (Nov 2024) | GRID3 | https://data.grid3.org/datasets/GRID3::grid3-nga-health-facilities-/explore | Facility points for the accessibility computation and for facility density as a descriptor |
| C6 | GRID3 NGA Roads v1.0 (Oct 2025) | GRID3 | https://grid3.org/geospatial-data-nigeria | Needed only if you build your own friction surface rather than using A4 |
| C7 | GRID3 Nigeria data portal, government-operated | NASRDA | https://grid3.gov.ng | Primary national portal, roughly 980 datasets across 37 states |
| C8 | GRID3 Data Hub | GRID3 | https://data.grid3.org | Alternative front end, easier for programmatic download |

**Warning on C3, and it affects your code.** Settlement Extents version 02 onwards **replaced the previous classification of built-up areas, small settlement areas and hamlets with the degree of urbanisation**, removed boundary names, and removed population figures. `01_build_layers.R` currently filters on `type == "Built-up Area"`, which will return nothing against a v3 or v4 file. The rurality index must be rebuilt against the degree of urbanisation field. This is a fifteen minute fix if you catch it in week one and a lost afternoon if you catch it in week four.

---

## D. Post-hoc descriptors

Used to characterise classes after clustering. Never inputs.

| # | Dataset | Provider | Resolution | Link | Licence (verify) |
|---|---|---|---|---|---|
| D1 | MapSPAM, Global Spatially-Disaggregated Crop Production Statistics **2020, version 2.0 Release 2 (2026)** | IFPRI | 5 arc-minute (~10 km), 42 crops, 6 production systems | https://www.mapspam.info/data/ and https://doi.org/10.7910/DVN/SWPENT | Harvard Dataverse terms, confirm per version |
| D2 | MapSPAM 2017 Africa South of the Sahara v1.1 | IFPRI | 10 km | https://doi.org/10.7910/DVN/FSSKBW | As above |
| D3 | CHIRPS v2.0 rainfall | UCSB Climate Hazards Center | 0.05 degree, dekadal and monthly | https://www.chc.ucsb.edu/data/chirps | Public domain |
| D4 | MODIS NDVI, MOD13Q1 v061 | NASA LP DAAC | 250 m, 16-day | https://lpdaac.usgs.gov/products/mod13q1v061/ | Open, NASA Earthdata login |
| D5 | ACLED conflict events | ACLED | Event points with coordinates | https://acleddata.com/data/ | Free academic access on registration. **Redistribution restricted, therefore do not publish the raw extract in your repository** |
| D6 | Nigeria humanitarian datasets, aggregate | OCHA HDX | Various | https://data.humdata.org/group/nga | Convenient single entry point for several of the above |

**On D1.** MapSPAM 2020 v2.0 Release 2 is dated 2026 and supersedes the 2010 release that most of the Nigerian literature still cites. Using the current release is a small, cheap point of superiority over the comparison papers, therefore take it.

---

## E. Validation and cross-check

| # | Purpose | Dataset | Link |
|---|---|---|---|
| E1 | Independent disease check against V3 | MAP *Pf*PR<sub>2-10</sub>, distinct evidence stream from routine reporting | https://data.malariaatlas.org/maps |
| E2 | Nutrition benchmark | Local Burden of Disease child growth failure estimates, 5 by 5 km | Published in *Nature Medicine* 2020, doi:10.1038/s41591-020-0807-6 |
| E3 | Population benchmark | WorldPop top-down global estimates, as a contrast to the bottom-up v3.0 | https://www.worldpop.org/ |
| E4 | Survey benchmark for malaria and nutrition | Nigeria DHS and MIS | https://dhsprogram.com/data/ (registration and project request) |
| E5 | Agricultural and household benchmark | LSMS-ISA Nigeria General Household Survey Panel | https://microdata.worldbank.org/index.php/catalog/lsms |
| E6 | Method comparability | Choosing the right WorldPop dataset | https://www.worldpop.org/choosing-the-right-worldpop-population-data-for-you/ |

---

## F. Restricted, request required

| # | Data | Holder | Route | Realistic lead time | Risk |
|---|---|---|---|---|---|
| F1 | NHMIS / DHIS2 LGA-month malaria and IDSR extracts | Federal Ministry of Health, Department of Planning Research and Statistics; State Ministries of Health | Formal written request, usually with an institutional letter | 6 to 16 weeks, unpredictable | **The principal schedule risk in the whole study** |
| F2 | Geolocated NNHS and SMART cluster coordinates | National Bureau of Statistics; UNICEF Nigeria | Microdata catalogue request plus direct approach | 4 to 12 weeks | Blocks the small area estimation entirely |
| F3 | Northwest SMART 2024 and 2025 raw data | UNICEF Nigeria, Nutrition Sector | Direct request | 4 to 8 weeks | Improves but does not block |
| F4 | Cadre Harmonisé worksheets with underlying evidence | Food Security Sector Nigeria, CILSS | Direct request | Variable | Only needed if you wish to interrogate the classification process itself, which is a separate paper |

Displaced coordinates are acceptable for F2. Ask for them explicitly rather than asking for exact coordinates and being refused, since the displacement used in DHS-style releases is small relative to an LGA and will not materially degrade an LGA-level model.

---

## G. Programmatic access

Prefer these to manual downloading, because they are reproducible and they timestamp themselves.

| Tool | Covers | Install | Note |
|---|---|---|---|
| `malariaAtlas` (R) | MAP rasters, parasite rate points, shapefiles | `install.packages("malariaAtlas")` | Current CRAN version 1.7.0. Use `listRaster()` to get `dataset_id`, then `getRaster()`. Documentation: https://cran.r-project.org/package=malariaAtlas |
| `wopr` (R) | WorldPop Open Population Repository, bottom-up estimates with uncertainty | https://github.com/wpgp/wopr | Downloads into `./wopr/NGA/population/v3.0/`. Also exposes a REST API returning Bayesian uncertainty |
| `wpgpDownloadR` (R) / `wpgpDownloadPy` (Python) | WorldPop top-down estimates | https://github.com/wpgp | For E3 only |
| HDX HAPI | Cadre Harmonisé and IPC, p-coded | https://hapi.humdata.org | Structured API, avoids parsing the XLSX by hand |
| `rhdx` (R) | HDX datasets generally | https://gitlab.com/dickoa/rhdx | Convenient for A1 |
| `chirps` (R) | CHIRPS rainfall | CRAN | Avoids downloading the full global archive |
| Google Earth Engine | CHIRPS, MODIS, settlement layers | https://earthengine.google.com | Sensible if disk or bandwidth is the constraint, which in Lagos it may well be |

---

## H. Documentation and method references to hold alongside the data

| Document | Why you need it | Link |
|---|---|---|
| WorldPop NGA population v3.0 README | Documents the UN WPP anchoring and the state-level age/sex constraint, both of which are limitations you must state | https://data.worldpop.org/repo/wopr/NGA/population/v3.0/NGA_population_v3_0_README.pdf |
| WorldPop NGA population v2.0 README | Method lineage, cites the GRID3 portal and the Boo et al. household survey approach | https://data.worldpop.org/repo/wopr/NGA/population/v2.0/NGA_population_v2_0_README.pdf |
| IPC AMN classification overview | Defines the phase thresholds you are treating as ordinal | https://www.ipcinfo.org/ipcinfo-website/ipc-overview-and-classification-system/ipc-acute-malnutrition-classification/en/ |
| IPC Nigeria AMN report, Oct 2025 to Sep 2026 | Domain-level GAM, fever and diarrhoea prevalence, WASH coverage. Directly usable for class characterisation | https://www.ipcinfo.org/fileadmin/user_upload/ipcinfo/docs/IPC_Nigeria_Acute_Malnutrition_Oct2025_Sep2026_Report.pdf |
| GRID3 Nigeria data overview | Version numbers and release dates for every GRID3 layer | https://grid3.org/geospatial-data-nigeria |
| MapSPAM data centre | Version history and citation strings | https://www.mapspam.info/data/ |

---

## I. Three corrections your current scripts need

| Script | Line concerned | Problem | Fix |
|---|---|---|---|
| `01_build_layers.R` | `read_csv(.../cadre_harmonise.csv)` | The HDX resource is XLSX, not CSV | `readxl::read_excel()`, and add `readxl` to `00_setup.R` |
| `01_build_layers.R` | `filter(type == "Built-up Area")` | Settlement Extents v02 onwards use degree of urbanisation, and the old classes no longer exist | Inspect the v4.0 field names, then rebuild the rurality index against the degree of urbanisation classes |
| `01_build_layers.R` | `nga_ppp_2025_100m.tif`, v2.0 assumption | v3.0 (Aug 2025) supersedes v2.0 and carries the age and sex structure you need for the under-five denominator | Point at the v3.0 gridded and `NGA_population_v3_0_agesex` products |

One further note rather than a correction. The GRID3 Nigeria travel time layer means you may not need to compute least-cost paths yourself at all, which removes the single most computationally awkward step in the pipeline. Check what it contains before writing any accessibility code.

---

## J. Licence and citation obligations

| Source | Obligation |
|---|---|
| WorldPop and GRID3 | CC BY 4.0. Cite the version explicitly, for example "WorldPop and NPopC. 2025. Modelled gridded population estimates for Nigeria 2025, version 3.0" |
| CIESIN settlement extents | Cite with the DOI, for example doi:10.7916/1tb8-bm49 for v01.02 |
| Malaria Atlas Project | Cite the specific `dataset_id`, since MAP releases are versioned by date, for example `Malaria__202206_Global_Pf_Parasite_Rate` |
| ACLED | Attribution required and redistribution restricted. Publish derived counts, never the event extract |
| IPC and Cadre Harmonisé | Attribution to the analysis partners. State the cycle date for every figure used |
| MapSPAM | Cite the Harvard Dataverse DOI and version number |
| CHIRPS | Cite Funk et al. 2015 alongside the data |

For the reproducibility statement, record the access date for every layer. Three of the sources above were revised within the last twelve months, therefore "downloaded from the MAP portal" without a date is not a reproducible provenance claim.
