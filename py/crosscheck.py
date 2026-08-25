"""
crosscheck.py
Independent replication of the multivariate step in PySAL, run against the
same panel the R pipeline produced. Two implementations agreeing is the
cheapest credibility available; if they disagree, find out now rather than
after a reviewer does.

Usage:  python py/crosscheck.py
Reads:  data/processed/panel.gpkg
Writes: outputs/tables/crosscheck_multigeary.csv
"""

from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd
from esda.geary_local_mv import Geary_Local_MV
from libpysal.weights import Queen
from sklearn.metrics import adjusted_rand_score
from spopt.region import Skater

SEED = 20260901
ROOT = Path(__file__).resolve().parents[1]
VARS = ["z_v1_ch_chronicity", "z_v3_malaria", "z_v4_traveltime"]

gdf = gpd.read_file(ROOT / "data" / "processed" / "panel.gpkg")
print(f"loaded {len(gdf)} LGAs")

w = Queen.from_dataframe(gdf, use_index=False)
w.transform = "r"
if w.islands:
    print(f"WARNING islands: {w.islands}. R pipeline must handle these identically.")

# --- Multivariate local Geary ----------------------------------------------
X = [gdf[v].to_numpy() for v in VARS]
mg = Geary_Local_MV(connectivity=w, permutations=99999).fit(X)

p = mg.p_sim
# Benjamini-Hochberg, matching lisa_fdr() in rgeoda
order = np.argsort(p)
m = len(p)
thresh = 0.05 * (np.arange(1, m + 1) / m)
passed = p[order] <= thresh
cutoff = p[order][passed].max() if passed.any() else 0.0
sig = p <= cutoff

print(f"multivariate local Geary: {sig.sum()} significant, FDR cutoff {cutoff:.5f}")

# --- SKATER ------------------------------------------------------------------
K = 4  # set to the K chosen in R/04, do not let the two scripts drift
# NOTE: three-variable specification as of 18 Aug 2026; V2 (nutrition) removed.
model = Skater(
    gdf,
    w,
    VARS,
    n_clusters=K,
    floor=5,
    trace=False,
    islands="increase",
)
model.solve()
gdf["skater_py"] = model.labels_

out = gdf[["lga_code"]].copy()
out["mg_p_py"] = p
out["mg_sig_py"] = sig
out["skater_py"] = gdf["skater_py"]
out.to_csv(ROOT / "outputs" / "tables" / "crosscheck_multigeary.csv", index=False)

# --- Compare against the R result if it is already on disk ------------------
r_path = ROOT / "data" / "processed" / "lga_assignments.csv"
if r_path.exists():
    # lga_code round-trips through CSV as all-digit strings; pandas infers
    # int64 unless told otherwise, which then fails to merge against the
    # str dtype geopandas reads from the gpkg (same class of bug as the
    # read_csv() coercion fixed in R/02_assemble_panel.R).
    r = pd.read_csv(r_path, dtype={"lga_code": str})
    m = out.merge(r[["lga_code", "mg_sig_raw", "skater_raw"]], on="lga_code")
    agree_sig = (m.mg_sig_py == m.mg_sig_raw).mean()
    ari = adjusted_rand_score(m.skater_raw, m.skater_py)
    print(f"significance agreement R vs Python: {agree_sig:.3f}")
    print(f"partition ARI R vs Python:          {ari:.3f}")
    if agree_sig < 0.9 or ari < 0.7:
        print(
            "\nDISAGREEMENT. Likely causes, in order of frequency:\n"
            "  1. Different island handling between Queen.from_dataframe and rgeoda\n"
            "  2. Row standardisation applied in one and not the other\n"
            "  3. Different standardisation of the input columns\n"
            "  4. Different K or floor in SKATER\n"
            "Resolve before using either result."
        )
else:
    print("R assignments not found; run R/05 first to enable the comparison.")
