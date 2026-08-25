# Manuscript outline: three-variable specification

**Working title.** Superposition misses joint structure: a multivariate spatial typology of concurrent food insecurity and malaria burden in North West Nigeria

**Target.** *International Journal of Health Geographics* (first choice) or *Spatial and Spatio-temporal Epidemiology*. Both take methodological contributions with an applied case, and both will accept a modelled disease layer provided the limitation is stated.

**Total budget.** 5,800 words excluding abstract, references and captions.

**Framing decision.** The paper's contribution is methodological. The Nigerian case demonstrates the method and supplies the policy relevance, but the claim that carries the paper is that superposition of univariate hotspot maps misses roughly half the joint structure. Do not let the geography become the headline, because the geography rests on a disease layer with no external validation whilst the method claim does not.

---

## Structure and budget

| Section | Words | Carries |
|---|---:|---|
| 1. Background | 900 | The two-map problem; why superposition is not multivariate; what is new |
| 2. Methods | 1,700 | Study area, data, three variables, statistics, the rurality test, pre-committed rules |
| 3. Results | 1,500 | Six findings in a fixed order, three of them qualified or negative |
| 4. Discussion | 1,200 | What the method shows; what the null means for targeting; comparison with the literature |
| 5. Limitations | 700 | Eight points, worst first |
| 6. Conclusions | 300 | Two paragraphs, no new material |
| **Total** | **6,300** | Trim to 5,800 at revision. Methods and Results are the sections to protect |

---

## 1. Background, 900 words

**Paragraph 1, 150 words.** The operational problem, stated concretely. Cadre Harmonisé classifies food insecurity at LGA level twice yearly and feeds the humanitarian architecture. Malaria burden is estimated separately and feeds the malaria control architecture. Different institutions, different cycles, different budget lines. Practitioners therefore infer joint priority by overlaying two choropleths, a procedure with no significance level and no rule for what constitutes convergence.

**Paragraph 2, 200 words.** Why superposition is not equivalent to a multivariate statistic, and make this the theoretical anchor rather than a passing remark. Cite Anselin (2019): a multivariate measure of attribute similarity is not an extrapolation of its univariate counterparts, and multivariate local statistics recover groupings invisible in the individual variables. State the consequence plainly, namely that a location may fail significance on each variable separately whilst occupying a distinctive and significant position in joint attribute space. **This paragraph sets up the paper's headline result, therefore write it so that the N3 finding in Results reads as a confirmation of something predicted rather than a curiosity.**

**Paragraph 3, 200 words.** The substantive relationship, stated with appropriate caution. Scrimshaw et al. (1968) for the synergism, then the contradictory epidemiological record: Das et al. (2018) finding no consistent association between acute malnutrition and malaria risk, Gari et al. (2018) finding malaria predicting subsequent undernutrition but not the reverse, the Gambian cohort finding nothing either way. Conclude that the individual-level causal question is unsettled whilst ecological co-location is not disputed, therefore this paper maps co-location and makes no causal claim.

**Paragraph 4, 200 words.** Existing spatial work and the gap. Kinyoki et al. (2018) on shared spatial components of wasting and parasitaemia in Somalia, noting their empirical correlations of 0.16 and 0.23, which usefully calibrates expectations. Bivariate LISA at district level in India, municipal level in Ecuador. State the gap precisely: pairwise or grid-scale without a delivered typology, and none in Nigeria using the operational food security classification as an input. **Claim novelty at the level of assembly, case and the rurality test. Do not claim a new method, since every technique used is documented and implemented in free software, and a reviewer will catch it.**

**Paragraph 5, 150 words.** Aim and the four questions. Keep RQ4, the rurality question, last and flag that it is the question the paper's interpretation depends on.

---

## 2. Methods, 1,700 words

### 2.1 Study area, 200 words

186 LGAs, seven states. Justify the selection on three grounds: all layers available at LGA level, burden documented and deteriorating, and, most importantly, genuine internal variation on the rurality axis because Kano and Kaduna sit alongside sparsely served rural LGAs. **State the third reason explicitly, since it is why the rurality test is answerable here and would not be in a wholly rural frame.**

### 2.2 Data and variable construction, 500 words

One subsection per variable, roughly 130 words each, plus 100 for denominators.

| Variable | Must state |
|---|---|
| V1 chronicity | Mean population share in Phase 3 or above across current-period cycles from 2019. **Per-LGA denominator**, since coverage ran 139 to 242 LGAs across cycles. Projected cycles excluded. Zero-inflation reported, over half the LGAs never recording Phase 3 or above |
| V3 malaria | MAP modelled incidence, population-weighted, band identified empirically. **Report the band identification in one sentence with its evidence**, namely ordering chain, PfPR correlation and national magnitude check. This is unusual to include and it is a strength |
| V4 accessibility | Population-weighted walking travel time to nearest PHC. State that walking is primary because it reflects the constraint on the relevant households, and motorised is a sensitivity run |
| Denominators | WorldPop v2.0, total derived by summing 36 atomic age-sex bands. State the derived national figure |

**Then the design rationale paragraph, 120 words, and this one matters.** Explain why access enters the clustering rather than sitting as a descriptor: the typology is a targeting instrument, and delivery modality depends on reachability independently of severity, therefore a class definition that omits access cannot support the operational decision it exists to inform. Note that this is a design choice made in advance, and that the paper reports what happens when access is subsequently held out.

Add the independence sentence: three variables, three producing institutions, no shared producer. Pairwise correlations all below 0.46.

### 2.3 Spatial statistics, 400 words

Weights, global statistics, univariate LISA presented as the comparator, bivariate LISA across all three pairs, multivariate local Geary with FDR control at q of 0.05, permutation inference at 99,999 with seeds recorded.

State the dimensionality caution from Anselin and note that three variables sit comfortably inside it, with the principal components variant reported as a robustness check rather than a necessity.

### 2.4 Regionalisation, 250 words

SKATER under queen contiguity. **State the k rule and state that the alternative was rejected**: largest marginal gain is mechanically biased because the between-total ratio rises with diminishing returns regardless of the data, therefore the largest computable gain is almost always the second k scanned. The adopted rule is the largest k whose smallest class exceeds 20 LGAs, justified by field assignability. REDCAP and ClustGeo for concordance.

### 2.5 The rurality test, 250 words

The pre-committed protocol, and say that it was committed in advance. Rurality index by principal components from density, built-up share and distance to urban centre, deliberately excluding travel time to avoid circularity. V1 and V3 residualised on the full index, V4 on log density alone. Label matching by linear assignment before any mover count, since SKATER labels are arbitrary. Adjusted Rand index with the three-band interpretation rule stated as pre-committed, including the band under which the paper would report a negative result.

### 2.6 Characterisation and inference caution, 100 words

Descriptors excluded from clustering, tested against the four classes. **State that contiguity is enforced, therefore spatially autocorrelated descriptors differ across classes almost automatically, and that Kruskal-Wallis assumes independence which these data violate.** Effect size is the reported quantity, with a spatially constrained permutation null giving honest p-values for the top five.

---

## 3. Results, 1,500 words

Fixed order. Each finding gets a stated status, and the qualified ones are qualified in the Results rather than rescued in the Discussion.

### 3.1 Descriptives and spatial structure, 250 words
Table 1, correlation matrix, global Moran and Geary. Note V1 zero-inflation and its implication for reading Moran's I of 0.763.

### 3.2 The comparator: what current practice sees, 200 words
Univariate LISA, 31 on chronicity, 61 on malaria, 13 on travel time, 41 high-high on at least one. Bivariate LISA across three pairs. **Present these as the operational status quo, reproduced deliberately.**

### 3.3 The headline: superposition misses joint structure, 250 words
Multivariate local Geary, 133 of 186 significant, stable at 121, 132 and 133 across specifications. Then **N3 = 27 of 55 dual-burden LGAs reaching significance on no single-variable map, being 49 per cent.** Give the reader the count, the percentage and a named example or two so it is concrete.

### 3.4 The typology, 300 words
Four classes, Table 2 with signatures and z-profiles, Table 5 with population burden. **Report classes 3 and 4 separately** and state openly that the labelling rule collapses two distinguishable profiles, since class 3 sits at z = 1.89 on chronicity against 0.28 for class 4.

### 3.5 The rurality test, qualified, 300 words
ARI 0.849 overall, 42 of 186 reassigned after label matching. Then the qualification, and give it its own paragraph: classes 1 and 4 are perfectly stable and together comprise 120 of 186, therefore the high ARI substantially reflects the unburdened class staying unburdened. Report the ARI restricted to the burdened subset. State the honest conclusion, namely that the burdened and unburdened boundary is independent of the settlement gradient whilst structure within the burdened group is not.

Then the class 3 dissolution, 100 words. A class defined by extreme chronicity, on a variable residualising at R² of 0.030, dissolving completely means the reorganisation is driven by the other two variables. Report it as an open question rather than explaining it away.

### 3.6 Access does not track burden, 200 words
The held-out result. Burden-only clustering at k = 3, dual-burden n = 24 against disease-dominant n = 71, median difference 1.65 minutes with a confidence interval spanning zero, p = 0.327. ARI 0.767 between the two partitions. **State plainly that an earlier analysis testing access across classes it helped form was circular and has been withdrawn.** Reporting this in the paper costs nothing and buys credibility.

### 3.7 Characterisation, 150 words
Effect sizes with spatial-null p-values. Facility density the only descriptor clearly surviving. **If `cor(fac_per_10k, v4_traveltime)` exceeds 0.6, qualify it in the same sentence.**

### 3.8 Cross-implementation, 150 words
Multivariate local Geary replicates at 99.5 per cent. SKATER does not, at ARI 0.478, and the four candidate causes were ruled out individually, leaving solution multiplicity in an NP-hard problem. State the consequence: the partition is one reasonable regionalisation, not the unique one.

---

## 4. Discussion, 1,200 words

**4.1, 300 words.** What the method contributes. Forty-nine per cent of dual-burden areas invisible to the two-map approach is the number to lead with, and it confirms what Anselin's formal result predicts. Connect to the operational reality: a state government using overlay inspection will systematically miss half the joint-burden areas, and the omission is not random.

**4.2, 300 words.** The access null and what it means practically. Burden and reachability are independent axes here. Consequently a targeting rule treating remoteness as a proxy for severity misdirects in both directions, and access must be carried explicitly in any targeting instrument because burden will not proxy for it. **This is the strongest practical sentence in the paper and it comes from a null result.**

**4.3, 300 words.** The rurality finding, honestly bounded. Food insecurity chronicity residualises at R² of 0.030, therefore it is barely a settlement gradient at all, which is itself informative. The burdened and unburdened boundary survives adjustment; the internal structure does not. Compare with Kinyoki et al., whose modest correlations of 0.16 and 0.23 suggest co-location and correlation are different quantities.

**4.4, 300 words.** Reproducibility as a contribution. Nineteen documented defects, an independent cross-language replication, pre-committed interpretation rules, and one withdrawn result. Argue briefly that spatial epidemiology in data-scarce settings would benefit from this being normal, and note that the pipeline and code are available.

---

## 5. Limitations, 700 words

Use the drafted text at `docs/REFRAME_2026-08-19.md` Part 4, worst first, with three amendments.

| Amendment | Reason |
|---|---|
| **Rewrite the access-related wording throughout** | Part 4 was drafted before the retraction and its framing assumes the inverted finding |
| Add the qualified rurality reading | The burdened-subset ARI changes the claim |
| Add band 2 emptiness | Zero valid pixels in both rasters suggests a damaged file. Does not block, since band 1 is corroborated three ways, but disclose it |

V3's absence of external validation leads, at roughly 200 words, and concedes that the malaria axis may partly reflect environmental covariates correlated with the gradient the paper tests against.

---

## 6. Conclusions, 300 words

Two paragraphs, no new material, no restatement of the abstract. First paragraph on the method claim. Second on what a targeting instrument built this way offers, namely contiguous classes assignable to field teams, built from data governments already publish.

---

## Figures and tables

| Item | Content | Status |
|---|---|---|
| Fig 1 | Three choropleths | Ready |
| Fig 2 | Univariate LISA, the comparator | Ready |
| Fig 3 | Bivariate LISA, three pairs | Ready |
| Fig 4 | Multivariate local Geary | Ready |
| Fig 5 | SKATER typology, k = 4 | Ready |
| Fig 6 | Raw against residualised, matched movers | Ready |
| Fig 7 | Burden-only classes beside travel time | Ready |
| Table 1 | Descriptives with correlation matrix and V1 zero share | Ready |
| Table 2 | Class profiles and signatures | Ready |
| Table 3 | Descriptor effect sizes with spatial-null p | Ready |
| Table 4 | Rurality test, transition matrix, class stability | **Add burdened-subset ARI** |
| Table 5 | Population burden by class | Ready |
| Table 6 | Held-out access test | Ready |
| Supplementary | Full robustness suite, LGA assignments, code repository | Ready |

Seven figures is one too many for most journals. Fig 3 is the first to move to supplementary, since the bivariate result is a comparator rather than a finding.

---

## Before drafting

| # | Task | Time |
|---|---|---|
| 1 | ARI restricted to the burdened subset, 92 LGAs | 1 hour |
| 2 | `cor(fac_per_10k, v4_traveltime)` | 10 min |
| 3 | ClustGeo alpha revisited, or drop the concordance number from the methods | 1 hour |
| 4 | Fresh MAP pull via `malariaAtlas::getRaster()` to settle band 2 | 1 hour |

Item 1 is the only one that changes what the paper says. Do it first.

---

## Schedule

| Week | Work |
|---|---|
| 1 | Four tasks above. Methods section, which is the longest and the most mechanical |
| 2 | Results, following the fixed order above |
| 3 | Background and Discussion |
| 4 | Limitations, Conclusions, references, supplementary assembly |
| 5 | Full read, trim to 5,800, internal review |
| 6 | Submit |

Six weeks from a standing start, and the Methods section can be drafted directly from the scripts, which is why it goes first.
