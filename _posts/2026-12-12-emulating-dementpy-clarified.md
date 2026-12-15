---
title: "Emulating DEMENTpy, a stochastic model of microbial litter decomposition"
date: 2026-12-12
categories: [emulation, machine-learning]
tags: [dementpy, gaussian-process, tabpfn, morris-screening, conformal-prediction, uncertainty, surrogate-models, soil-ecology]
description: "Input ranges, experimental design, a 26-input Morris screen, Gaussian-process and TabPFN emulators with conformal intervals, a comparison with five field sites and a simulated reciprocal transplant."
math: true
mermaid: true
---

## Abstract

DEMENTpy simulates litter decomposition by microbial taxa on a spatial grid. One simulated year takes about two minutes, and the result depends on a random seed. This study builds emulators (fast statistical approximations) of four annual DEMENTpy outputs: litter mass loss, cumulative respiration, mean microbial carbon and mean enzyme carbon. The experiments used 8,698 runs, none of which failed: 8,648 of one year and 50 of three years.

- **Phase 1** varied 8 inputs.
- **A Morris screen of 26 inputs** then selected the inputs for phase 2.
- **Phase 2** varied 19 inputs over a wider climate range.

Six emulator types were compared on held-out runs with new seeds, using split-conformal 90% prediction intervals.

- **What drives the outputs:** the water-potential scale (moisture) had the largest effect on all four outputs.
- **GP accuracy:** a Gaussian process (GP) reached Q² 0.87–0.97 in phase 1, within 0.03 of the maximum that seed noise allows. In phase 2 it reached 0.90–0.96.
- **TabPFN accuracy and intervals:** TabPFN reached Q² 0.92–0.96 in phase 2, and its intervals covered 86–97% of runs in every quarter of the output range. In the lowest quarter, the GP's coverage fell to 78%.
- **Speed:** TabPFN predictions were about 3,800 times slower than the GP's.
- **Field sites:** at five sites on a Southern California climate gradient, the phase-2 GP's intervals contained 99 of 100 simulator runs. DEMENTpy itself predicted two to three times the litterbag mass loss measured in the field.
- **Simulated transplant:** communities grown for three years at each site and then moved to every site reproduced the field's slowest site, the desert. They showed no site × community interaction (3% of the variation, against 15% in the field). Which 100 taxa a community started from explained 82% of the variation in mass loss.

Sections 1–11 each end with a key-takeaways box in two parts: one for data scientists and one for soil ecologists. Section 13 summarises the main findings in the same format. Appendix A lists every model's settings and fitted hyperparameters.

---

## 1. Introduction

DEMENT (Allison 2012) and its Python implementation, DEMENTpy (Wang & Allison 2021), simulate litter decomposition by microbial taxa that differ in enzyme production, uptake and carbon-use traits. One simulated year takes about two minutes on one CPU core, and the outcome depends on a random seed. Both properties limit work that needs many runs, such as sensitivity analysis, calibration against field data and scenario studies.

An emulator is a statistical model trained on simulator runs. For a stochastic simulator, it must predict both the mean output at new inputs and the spread of a single run around that mean (Baker et al. 2022).

This study addresses five questions:

1. Which of 26 DEMENTpy inputs and parameters affect four annual outputs?
2. How accurately do six emulator types predict the mean output, compared with the limit set by seed noise?
3. Do their 90% prediction intervals for a single run hold on average and across the range of outputs?
4. How long does a prediction take?
5. How do the emulator and the simulator compare with five real sites and their litterbag data?
6. In a simulated version of the field's reciprocal transplant, do the site, the community and their interaction affect decomposition as they do in the field?

> **Key takeaways for data scientists:**
>
> - The target is a stochastic simulator: an emulator predicts a mean and an interval for a single run, and is evaluated on both.
>
> **Key takeaways for soil ecologists:**
>
> - An emulator makes DEMENTpy usable for analyses that need thousands of runs, including calibration against field data.
{: .prompt-tip }

---

## 2. Simulator, configuration and outputs

### 2.1 Model

**Grid:** DEMENTpy divides the soil into a grid of boxes. Each box holds:

- litter substrates (for example cellulose, hemicellulose and lignin);
- enzymes and monomers;
- the biomass of each microbial taxon.

**Traits:** each taxon's traits are drawn at random within parameter ranges. These traits are enzyme production, uptake kinetics, carbon-use efficiency (CUE) and drought tolerance.

**Daily step:**

- Enzymes degrade substrates with Michaelis–Menten kinetics, modified by temperature and water potential.
- Microbes take up monomers, respire, grow and die, and their offspring disperse to neighbouring boxes.

**Randomness:** one integer seed controls the trait draws, where taxa start on the grid, and the daily random events.

![A grid of boxes, each holding litter, enzymes and microbes, stepped one day at a time]({{ '/assets/img/posts/emulating-dementpy-clarified/dementpy-one-minute.png' | relative_url }})
_Figure 1. DEMENTpy: each grid box holds litter, enzymes, monomers and microbial taxa, and the grid is advanced one day at a time._

![Litter decay under different random seeds]({{ '/assets/img/posts/emulating-dementpy-clarified/dementpy-seed-variance.png' | relative_url }})
_Figure 2. Fraction of the initial litter carbon decomposed by day 90 with grassland inputs: four seeds, each run under three treatments. The seed changes the result up to three-fold; each treatment moves every seed the same way._

### 2.2 Configuration

All runs use the settings in Table 1.

| Setting | Value |
| --- | --- |
| DEMENTpy version | commit `e8249bd` of [DEMENT-Model/DEMENTpy](https://github.com/DEMENT-Model/DEMENTpy) |
| Base input set | DEMENTpy's `grassland` folder |
| Grid | 10 × 10 boxes |
| Run length | 365 days, one pulse (the spin-ups of experiment 08: three pulses of 365 days) |
| Base climate | daily temperature: mean 19.3 °C, range 7.7 to 30.1 °C; daily water potential: mean −2.84 MPa, range −6.4 to −0.4 MPa |
| Litter | 12 substrates; litter and monomers are added every day |
| Base community | 100 taxa, all bacterial; each taxon starts in a box with probability 0.01 |
| Enzymes | 50 |
| Seed | one seed per run |

_Table 1. Simulator configuration shared by all experiments._

### 2.3 Outputs

| Output | Definition | Units | Modelled on |
| --- | --- | --- | --- |
| Mass loss | sum of daily litter decay carbon ÷ initial litter carbon | fraction | log scale |
| Respiration | sum of daily respiration | mg C | log scale |
| Microbial C | mean over days of total microbial carbon | mg C | log scale |
| Enzyme C | mean over days of total enzyme carbon | mg C | log scale |

_Table 2. Outputs. Litter is every substrate except dead microbes and dead enzymes._

**Why mass loss can exceed 1:** litter is added every day, so mass loss counts decay of both the initial litter and the added litter. It reaches about 2 in the fastest runs. The litterbag cases in section 4.4 and the transplant runs in section 4.5 switch daily input off, so their mass loss is a fraction of the initial litter.

> **Key takeaways for data scientists:**
>
> - All four outputs are modelled on the log scale. Interval bounds are transformed back exactly. The natural-scale mean is computed from the full predictive distribution.
> - At fixed inputs, the seed alone changes the outputs substantially (Figure 2). Table 13 gives this spread for each output.
>
> **Key takeaways for soil ecologists:**
>
> - Mass loss in the main experiments includes decay of litter added during the year, so values up to about 2 occur.
> - Every run starts from DEMENTpy's grassland input set. The climate inputs modify the grassland's daily series.
{: .prompt-tip }

---

## 3. Inputs and ranges

Table 3 lists the 26 inputs and the range of each in each experiment:

- **Phase 1** varied eight of them (those with a range in the Phase 1 column): climate, litter chemistry, community size and composition, CUE and maximum enzyme rate.
- **The Morris screen** varied all 26.
- **Phase 2** varied 19 (section 7).

An input that an experiment does not vary stays at its base value, the grassland default.

**How the climate inputs work:** they change the base daily series. Temperature becomes $$ T_d + \text{offset} $$ and water potential becomes $$ \psi_d \times \text{scale} $$. Water potential is negative, so a scale above 1 means drier conditions.

**How the parameter ranges were set:** for the 18 parameters that phase 1 held fixed, the ranges run from half to twice the default for rates and costs, and over plausible spans for thresholds. They are screening ranges, not calibrated priors.

**Wider climate ranges in phase 2:** phase 2 widened two ranges so that the five field sites (section 4.4) lie inside the input space:

- **Temperature offset:** widened from [−3, +5] to [−10, +6] °C. The sites' offsets run from −9.5 to +2.8 °C.
- **Moisture scale:** widened from [0.5, 2] to [0.4, 2]. The sites' scales run from 0.53 to 1.32.

**Scales:** log-uniform inputs are sampled uniformly on the log scale. All designs and models use inputs mapped to the unit cube, on the log scale for log-uniform inputs.

| Input | Meaning | Units | Base | Phase 1 | Screen and phase 2 | Scale |
| --- | --- | --- | --- | --- | --- | --- |
| `temp_offset` | added to every day's temperature | °C | 0 | −3 to 5 | −10 to 6 | uniform |
| `psi_scale` | multiplies every day's water potential (above 1 is drier) | – | 1 | 0.5–2 | 0.4–2 | log |
| `n_scale` | multiplies substrate N, so divides litter C:N | – | 1 | 0.5–2 | 0.5–2 | log |
| `lignin_scale` | multiplies lignin C and N in initial and added litter | – | 1 | 0.5–2 | 0.5–2 | log |
| `input_scale` | multiplies daily litter and monomer input | – | 1 | fixed | 0.5–2 | log |
| `n_taxa` | number of taxa | taxa | 100 | 50–200 | 50–200 | integer |
| `fb` | fungal fraction of taxa | – | 0 | 0–0.5 | 0–0.5 | uniform |
| `taxa_per_box` | probability that a taxon starts in a box | – | 0.01 | fixed | 0.005–0.02 | log |
| `CUE_ref` | reference carbon-use efficiency | – | 0.5 | 0.3–0.7 | 0.3–0.7 | uniform |
| `CUE_temp` | change in CUE per degree | °C⁻¹ | −0.008 | fixed | −0.016 to 0 | uniform |
| `Vmax0_max` | upper bound of the enzyme maximum-rate draw | mg substrate mg⁻¹ enzyme d⁻¹ | 50 | 25–100 | 25–100 | log |
| `Vmax0_min` | lower bound of the enzyme maximum-rate draw | mg substrate mg⁻¹ enzyme d⁻¹ | 5 | fixed | 2.5–10 | log |
| `Km_min` | lower bound of enzyme half-saturation constants | mg cm⁻³ | 0.01 | fixed | 0.005–0.02 | log |
| `Vmax_Km` | slope linking Km to Vmax (speed–affinity trade-off) | – | 1 | fixed | 0.5–2 | log |
| `Enz_Prod_max` | upper bound of inducible enzyme production | fraction of biomass d⁻¹ | 1 × 10⁻⁴ | fixed | 0.5–2 × 10⁻⁴ | log |
| `Constit_Prod_max` | upper bound of constitutive enzyme production | fraction of biomass d⁻¹ | 1 × 10⁻⁴ | fixed | 0.5–2 × 10⁻⁴ | log |
| `Uptake_Vmax0_max` | upper bound of the uptake maximum-rate draw | d⁻¹ | 10 | fixed | 5–20 | log |
| `Uptake_Km_min` | lower bound of uptake half-saturation constants | mg cm⁻³ | 0.001 | fixed | 0.0005–0.002 | log |
| `Uptake_C_cost_max` | upper bound of the carbon cost of uptake transporters | – | 0.1 | fixed | 0.05–0.2 | log |
| `death_rate_bac` | basal bacterial death probability | d⁻¹ | 0.001 | fixed | 0.0005–0.002 | log |
| `beta_bac` | rate at which bacterial death probability rises as water potential falls below `wp_fc` | – | 10 | fixed | 5–20 | log |
| `wp_fc` | field-capacity water potential: threshold for drought mortality and osmolyte production | MPa | −2 | fixed | −3 to −1 | uniform |
| `wp_th` | water-potential threshold of the drought response | MPa | −6 | fixed | −8 to −4 | uniform |
| `alpha` | moisture sensitivity of osmolyte production | – | 0.1 | fixed | 0.05–0.2 | log |
| `R_moist_decay` | sensitivity of enzymatic decay to drying | MPa⁻¹ | 0.05 | fixed | 0.025–0.1 | log |
| `R_moist_uptake` | sensitivity of monomer uptake to drying | MPa⁻¹ | 0.1 | fixed | 0.05–0.2 | log |

_Table 3. The 26 inputs. "Fixed" means held at the base value. Phase 2 varied 19 of the 26 (Table 12)._

**Two parameters with limited or no effect at this commit:**

- **`wp_fc`:** the decay and uptake moisture functions use 0 MPa in its place, so `wp_fc` acts only through mortality and osmolyte production.
- **`wp_th`:** the simulator reads it but does not use it (section 11).

> **Key takeaways for data scientists:**
>
> - Inputs on mixed scales (uniform, log-uniform, integer) are mapped to one unit cube before design and modelling.
> - Phase 2 widened two ranges so that the real sites need no extrapolation.
>
> **Key takeaways for soil ecologists:**
>
> - Phase 2 adds enzyme production and kinetics, uptake cost, mortality, moisture sensitivity, community density and litter input rate to phase 1's climate, litter and community inputs.
> - The ranges of the 18 added parameters (mostly half to twice the default) are for screening, not calibrated priors.
{: .prompt-tip }

---

## 4. Experimental design

### 4.1 Overview

```mermaid
flowchart TD
  P["Preliminary runs, 120 days<br/>sweeps 81 · seed study 48 · pilot 168"] --> E4
  E4["04 Phase 1 emulators<br/>8 inputs · 2,048 runs"] --> E5
  E5["05 Morris screen<br/>26 inputs · 1,080 runs"] -->|19 inputs| E7
  E7["07 Phase 2 emulators<br/>19 inputs · 5,120 runs"]
  E6["06 Real-site cases<br/>5 sites × 3 cases × 10 seeds · 150 runs"]
  E8["08 Simulated transplant<br/>50 three-year spin-ups · 250 transplants"]
  E4 -.->|phase-1 GP| E6
  E7 -.->|phase-2 GP| E6
  E6 -->|three open explanations| E8
```

_Figure 3. Experimental flow. Dotted arrows: each emulator is evaluated at the real sites. Experiment 08 tests explanations that experiment 06 left open._

**Preliminary experiments:** three experiments with 120-day runs tested the pipeline and set the seed strategy for phase 1:

- 81 one-at-a-time sweep runs;
- a 48-run seed study;
- a 168-run pilot.

Only the seed-offset comparison in section 6.3 uses them.

The five main experiments are listed in Table 4.

| Experiment | Purpose | Inputs varied | Design | Runs | Parallel workers | Wall time |
| --- | --- | --- | --- | --- | --- | --- |
| 04 Phase 1 | train and test emulators | 8 | Table 5 | 2,048 | 4 | 17.7 h |
| 05 Morris screen | rank 26 inputs | 26 | 20 trajectories × 27 points × 2 seeds | 1,080 | 8 | 7.5 h |
| 06 Real sites | site climates and field comparison | 2 climate + litter input | 5 sites × 3 cases × 10 seeds | 150 | 8 | 1.9 h |
| 07 Phase 2 | train and test emulators | 19 | Table 5 | 5,120 | 8 | 30.8 h |
| 08 Transplant | site and community effects, as in the field | site climate, community | 5 homes × 10 draws, then × 5 sites | 300 | 8 | see caption |
| Total | | | | 8,698 | | |

_Table 4. Main experiments. All runs are 365 days long except the 50 spin-ups of experiment 08, which are three years long. Experiments 05 and 06 ran at the same time. The 250 transplant runs of experiment 08 took about 1.3 h of wall time on 8 workers (from their run times); the spin-up times are not in the analysis files._

### 4.2 Emulator designs

Each phase has three separate stages (Table 5):

- **Train:** the runs the models are fitted to. They use a scrambled Sobol sequence (Sobol' 1967).
- **Calibrate:** the runs that set the conformal interval scale. They use Latin-hypercube points (McKay et al. 1979).
- **Test:** the runs that produce every reported metric, also Latin-hypercube points. Each test point is run with three seeds, so its mean and its seed scatter can be estimated.

| Stage | Role | Phase 1 | Phase 2 |
| --- | --- | --- | --- |
| Train | fit the models | 512 Sobol points × 3 seeds = 1,536 runs | 2,048 Sobol points × 2 seeds = 4,096 runs |
| Calibrate | set the conformal interval scale | 128 Latin-hypercube points × 1 seed = 128 runs | 256 × 1 = 256 runs |
| Test | all reported metrics | 128 Latin-hypercube points × 3 seeds = 384 runs | 256 × 3 = 768 runs |

_Table 5. Stages of the two emulator designs._

**Seeds:**

- **Phase-1 training:** seeds were drawn from a shared pool of 32, so the same seed appears at many input points. This allows the per-seed offset model in section 5.1.
- **Phase 2:** every run has its own seed.
- **Calibration and test:** in both phases these runs use seeds that never appear in training.

### 4.3 Morris screen

The screen follows Morris (1991), with trajectories chosen for spread as in Campolongo et al. (2007).

**Design:**

- **Grid and step:** four levels per input. Each step moves one input by Δ = 2/3 of its unit-cube range.
- **Trajectories:** each trajectory starts at a random grid point and moves each of the 26 inputs once, in random order, which gives 27 runs. Twenty trajectories were kept from 200 random candidates to maximise their spread.
- **Seeds:** all 27 runs of a trajectory share one seed, so the community draw cancels out of each step. Each trajectory was run with two seeds: 20 × 27 × 2 = 1,080 runs.

**Elementary effects:** the elementary effect of input $$ i $$ in trajectory $$ t $$ is the change in the log output per unit of the unit-cube input:

$$
\mathrm{EE}_{i,t} = \frac{\log y(\mathbf{u} + \Delta\,\mathbf{e}_i) - \log y(\mathbf{u})}{\Delta}
$$

The two seeds' effects are averaged. Over the 20 trajectories, the screen computes three statistics:

- **Mean effect μ:** the direction.
- **Mean absolute effect μ\*:** the overall influence, with a bootstrap 95% interval (1,000 resamples of trajectories).
- **Standard deviation σ of the effects:** a non-linear effect or interactions.

**Noise floor:** the difference between the two seeds' effects measures the seed noise left in an elementary effect. The noise floor is the μ\* that an input with no effect would show from that noise alone:

$$
s_{\text{noise}}^2 = \tfrac{1}{2}\,\overline{\left(\mathrm{EE}^{(1)} - \mathrm{EE}^{(2)}\right)^2}, \qquad \text{floor} = \sqrt{\tfrac{2}{\pi}}\;\frac{s_{\text{noise}}}{\sqrt{2}}
$$

**Selection rule (fixed before the runs):** an input passes if, for at least one output, both of these hold:

- its μ\* is at least 10% of the largest μ\* for that output;
- the lower bound of its bootstrap interval is above the noise floor.

The same rule keeps the eight phase-1 inputs in phase 2 whatever their screen result, so that the phase-2 input space contains phase 1's. The phase-1 inputs keep their definitions and base values, so a phase-2 run at phase-1 inputs is the same DEMENTpy run.

### 4.4 Real-site cases

**Sites and inputs:** Wang & Allison (2022) set up DEMENTpy for five sites on a Southern California climate gradient: desert, scrubland, grassland, pine-oak forest and subalpine forest. Each site's daily temperature and litter water potential came from their repository at commit `94c6174`. Every file was checked against a fixed SHA-256 hash.

**Field data:** the same five sites hosted the reciprocal transplant experiment of Glassman et al. (2018):

- **Design:** microbial communities from each of the five sites were added to sterilised (irradiated) grassland litter, in bags that keep outside microbes out. Bags carrying each of the five communities were placed at every site: 5 communities × 5 sites.
- **Dates:** the bags were deployed on 19 October 2015. The bags used here were collected on 23–25 October 2016, about 12 months later.
- **Field value per site:** the mean over all bags at that site. Every site has bags with all five communities, 3–5 bags of each (99 bags in total), so every site carries the same mix of communities. The field's differences between sites are therefore not differences between local communities.

**Three cases per site,** with 10 seeds each:

- **Real climate:** the site's own daily climate, with grassland litter and parameters and daily litter input.
- **Projected:** the grassland climate with the temperature offset set to the difference in mean temperature from the grassland, and the moisture scale set to the ratio of mean water potentials. This is all the emulators' two climate inputs can represent.
- **Litterbag:** the site's own climate with daily litter input switched off (`input_scale` = 0), so mass loss is the fraction of the initial litter decomposed in a year.

**A built-in control:** at the grassland, the real and projected cases have the same climate file (same hash). They differ only in their seeds.

**Analysis:**

- **Real vs projected:** a Welch t-test compares real and projected mass loss at each site.
- **Litterbags across sites:** a one-way ANOVA tests the simulated litterbag mass loss across the five sites.
- **Field site and community effects:** a two-way ANOVA (site, community of origin and their interaction; type II sums of squares) splits the field mass loss into the share due to the site and the share due to the community.
- **Emulators at the sites:** both GPs predict at each site's projected inputs, with all other inputs at base. The phase-1 GP has to clip temperatures below −3 °C to the edge of its range. For each GP, the count is how many of the 100 runs (5 sites × real and projected × 10 seeds) fall inside the 90% interval.

### 4.5 Simulated reciprocal transplant

Experiment 08 repeats the field design of section 4.4 inside DEMENTpy, following the simulated transplants of Wang & Allison (2022). It has two stages.

**Stage 1, spin-up (50 runs):**

- **Starting draw:** DEMENTpy's random set of 100 taxa, each with its own traits.
- **Growth at home:** each draw grows for three years at each of the five sites, its home, with the site's year of daily climate repeated and daily litter input on.
- **Saved community:** for each taxon, how common it was in the last two days of the third year.
- **Count:** 10 draws × 5 homes = 50 communities.

**Shared draws:** draw r uses the same seed at every home. The five communities of one draw therefore start from the same taxa with the same traits, and differ only through the climate they grew under. This makes the draw a block in the analysis.

**Stage 2, transplant (250 runs):**

- **Design:** every community is moved to every site, its home included: 50 × 5 = 250 runs of one year.
- **What carries over:** a transplant starts a new DEMENTpy year exactly as DEMENTpy does between its own years (its `reinitialization` step). Litter, monomers and enzymes return to their starting amounts, and each grid box receives each taxon with a probability equal to how common that taxon was in the saved community. Traits do not change.
- **Litter and climate:** fresh grassland litter with no daily input (`input_scale` = 0), as in the litterbag case of section 4.4, and the destination's daily climate.
- **Checks:** each transplant has its own seed. Before it starts, it checks the community file's SHA-256 hash and the fingerprint of the rebuilt home world.

**Analysis:**

- **Two-way ANOVA:** mass loss is split into site (where the litter lay), community (the home where the microbes grew) and their interaction, with type II sums of squares, as for the field bags.
- **Blocked ANOVA:** the same model with the starting draw added as a block. A term's share without the draw is its sum of squares divided by the total minus the draw's sum of squares. This makes it comparable with the field, which has no draw.
- **Communities:** taxa alive and the effective number of taxa after the spin-up. The effective number is the exponential of the Shannon diversity of the taxon frequencies: the number of equally common taxa with the same diversity. Bray–Curtis dissimilarity compares the communities of one draw at two homes (0: the same taxa in the same proportions; 1: no taxa in common).

### 4.6 Execution

**Hardware:** all runs used one desktop computer with 8 logical (4 physical) CPU cores.

**Run handling:**

- Each run executes in its own process with a 30–40 minute time limit.
- A run is identified by a hash of its complete inputs and seed.
- Results are stored in a store that can resume after an interruption.
- The DEMENTpy source, input files and package versions are recorded for every run.

> **Key takeaways for data scientists:**
>
> - Train, calibrate and test are separate sets of runs. No calibration or test seed appears in training, and three seeds per test point give both the test means and the seed scatter.
> - In the Morris screen, shared seeds within a trajectory plus a second seed per trajectory give the effects and their noise floor from the same 1,080 runs.
> - In the transplant, the same starting draw at every home makes the draw a block that the analysis can remove.
>
> **Key takeaways for soil ecologists:**
>
> - The real-site experiment asks three separate questions:
>   - Does reducing a site's climate to two numbers change DEMENTpy's output?
>   - Does the emulator reproduce DEMENTpy at the sites?
>   - Does DEMENTpy reproduce the field litterbags?
> - The litterbag cases switch off daily litter input, so their mass loss is directly comparable with the field.
> - The simulated transplant grows a community at each site before moving it to every site, as the field experiment did with real communities.
{: .prompt-tip }

---

## 5. Emulators and evaluation

### 5.1 Models

Each model fits one emulator per output on the log scale, with inputs in the unit cube.

| Model | Mean prediction | Interval before calibration | Calibration |
| --- | --- | --- | --- |
| Mean only | training mean | ± 1.645 × training SD | normalised conformal |
| Quadratic ridge | ridge regression on all linear, squared and pairwise terms; penalty chosen by cross-validation | ± 1.645 × residual SD from 5-fold grouped cross-validation | normalised conformal |
| Boosted quantile trees | 50% quantile; histogram gradient boosting, 300 iterations | 5% and 95% quantile models | CQR |
| GP | exact GP: constant × ARD Matérn-5/2 kernel + white noise, fitted by maximum marginal likelihood | ± 1.645 × SD (latent variance + seed noise) | normalised conformal |
| GP + seed (phase 1 only) | the GP plus a random offset per seed, estimated with shrinkage | adds the offset variance for a new seed | normalised conformal |
| TabPFN v2 | median of 19 predicted quantiles (5% to 95%) | 5% and 95% quantiles | CQR |

_Table 6. Emulators. CQR: conformalised quantile regression._

**GP details (Rasmussen & Williams 2006):**

- **Phase 1:** each training run is one row (1,536 rows), with `n_restarts_optimizer` = 3.
- **Phase 2:** the GP is fitted to the 2,048 point means. Each mean carries its known seed-noise variance (pooled within-point variance ÷ 2) on the diagonal, plus a small white-noise term for misfit, and `n_restarts_optimizer` = 1. This gives the same latent fit as using every run as a row, at half the rows.
- **Intervals:** a GP interval for a new run includes the full within-point variance.

**TabPFN (Hollmann et al. 2025)** is a transformer pretrained on synthetic tables. It is not trained on this data: it predicts from the training table supplied as context. This study used the TabPFN v2 weights.

**Natural-scale mean:** predictions are transformed back from the log scale, as the log-normal mean for the Gaussian models and from the quantile grid for TabPFN.

**Settings and fitted values:** Appendix A lists each model's settings, the hyperparameters fitting chose and the calibration adjustments, for both phases.

### 5.2 Interval calibration

All intervals are calibrated by split conformal prediction (Lei et al. 2018) on the calibration stage, which none of the models saw in training.

- **Gaussian models:** the score is $$ \lvert z - \hat\mu \rvert / \hat s $$ on the log scale.
- **Quantile models:** the CQR score of Romano et al. (2019) is used.

For each output, the calibration quantile $$ q $$ is the $$ \lceil (n+1)(1-\alpha) \rceil $$-th smallest score, with α = 0.1 and n = 128 (phase 1) or 256 (phase 2). Every future interval is then scaled or shifted by $$ q $$. This guarantees at least 90% coverage on average for new runs from the same distribution. It does not guarantee coverage in any particular region of the inputs.

### 5.3 Metrics

All metrics are computed on the test stage. Let $$ \bar y_j $$ be the mean of the $$ R = 3 $$ test runs at point $$ j $$, let $$ \hat y_j $$ be the predicted mean, and let $$ s_w $$ be the pooled within-point standard deviation.

**Accuracy (Q²):** 1 is a perfect prediction; 0 is no better than predicting the test mean everywhere.

$$
Q^2 = 1 - \frac{\sum_j (\bar y_j - \hat y_j)^2}{\sum_j (\bar y_j - \bar{\bar y})^2}
$$

**Noise ceiling (Q²max):** each test mean still carries seed noise with variance $$ s_w^2 / R $$. Q²max is therefore the highest Q² that an emulator predicting the true mean exactly could reach:

$$
Q^2_{\max} = 1 - \frac{s_w^2 / R}{\operatorname{Var}_j(\bar y_j)}
$$

**Coverage:** the share of individual test runs inside their 90% interval. Target: 0.90.

**Conditional coverage:** test runs are split into four equal groups (quartiles) by predicted mean, and coverage is computed within each group. The minimum over the four groups is reported.

**Sharpness:** the mean interval width on the log scale divided by $$ 2 \times 1.645 \times s_w $$, also on the log scale. A value of 1 means the interval is as narrow as seed noise alone allows.

**Speed:** the wall time of one prediction call for 1,000 random inputs, returning all four outputs with intervals. It is the median of three calls; in phase 2, a call that takes more than 10 s is not repeated.

**Domain:** a test point is in the domain if it lies inside the input ranges and its distance to the third-nearest training point is at most the 99th percentile of the same distance among the training points.

### 5.4 Acceptance criteria

The acceptance criteria, or gates (Table 7), were fixed before each phase was run. Each model is scored on 19 checks.

| Gate | Quantity | Threshold | Checks |
| --- | --- | --- | --- |
| G1 accuracy | Q² per output | ≥ 0.90; in phase 2, also passes if within 0.03 of Q²max | 4 |
| G2 coverage | coverage per output | 0.85–0.95 | 4 |
| G3 conditional coverage | lowest quartile coverage per output | ≥ 0.80 | 4 |
| G4 sharpness | sharpness per output | ≤ 2.0 | 4 |
| G5 speed | 1,000 predictions | < 1 s | 1 |
| G6 domain | test points in domain; corner points of the cube out of domain | ≥ 0.98; all | 2 |

_Table 7. Gates. 4 + 4 + 4 + 4 + 1 + 2 = 19 checks per model._

> **Key takeaways for data scientists:**
>
> - Every Q² is reported next to its noise ceiling Q²max, the best that any emulator can score when the test means still carry seed noise.
> - Split-conformal calibration guarantees only average coverage, so coverage is also checked within each quartile of the predictions.
>
> **Key takeaways for soil ecologists:**
>
> - A 90% interval here is for one new simulator run, seed noise included, not for the mean.
> - Q² measures how well an emulator reproduces DEMENTpy's average response to the inputs. It says nothing about agreement with field data (section 9).
{: .prompt-tip }

---

## 6. Results: phase 1 (8 inputs)

### 6.1 Accuracy

| Output | Q²max | GP | GP + seed | TabPFN | Quadratic ridge | Boosted trees |
| --- | --- | --- | --- | --- | --- | --- |
| Mass loss | 0.879 | 0.865 | 0.864 | 0.819 | 0.830 | 0.797 |
| Respiration | 0.888 | 0.881 | 0.882 | 0.833 | 0.843 | 0.829 |
| Microbial C | 0.971 | 0.965 | 0.965 | 0.962 | 0.956 | 0.943 |
| Enzyme C | 0.908 | 0.878 | 0.880 | 0.883 | 0.872 | 0.849 |

_Table 8. Phase-1 test accuracy (128 points × 3 seeds). The mean-only model scores between −0.016 and 0.000._

- **GP:** within 0.015 of Q²max for mass loss, respiration and microbial C, and within 0.030 for enzyme C.
- **Quadratic ridge:** within 0.04 of the GP for every output.
- **TabPFN:** within 0.005 of the GP for microbial and enzyme C, and 0.046–0.048 below it for mass loss and respiration.
- **The 0.90 threshold:** Q²max is below 0.90 for mass loss and respiration, so no model can reach Q² ≥ 0.90 for those outputs.

![Q² per model and output, with the noise ceiling dashed]({{ '/assets/img/posts/emulating-dementpy-clarified/phase1-q2-vs-ceiling.png' | relative_url }})
_Figure 4. Phase-1 Q² per model and output; dashed lines show Q²max._

### 6.2 Interval coverage

**Average coverage:** after calibration, all six models cover 86–95% of the 384 test runs.

**GP calibration factors:** the factors for the GP's intervals are 1.51–1.67, against 1.645 for a correctly scaled Gaussian 90% interval. So the GP's raw intervals were close to the right average width.

**Coverage by quartile:**

| Output | GP coverage | GP, lowest quartile | GP, top half | TabPFN coverage | TabPFN, worst quartile | TabPFN mean width vs GP |
| --- | --- | --- | --- | --- | --- | --- |
| Mass loss | 0.92 | 0.79 | 0.99–1.00 | 0.95 | 0.93 | 33% narrower |
| Respiration | 0.91 | 0.77 | 0.98 | 0.95 | 0.94 | 27% narrower |
| Microbial C | 0.91 | 0.78 | 0.96–1.00 | 0.92 | 0.90 | 24% narrower |
| Enzyme C | 0.89 | 0.79 | 0.93–0.94 | 0.89 | 0.86 | 15% narrower |

_Table 9. Phase-1 coverage of 90% intervals for single test runs, overall and by quartile of the predicted mean._

**Pattern:**

- **GP:** its intervals cover too few runs in the lowest quartile of predictions and too many in the top half.
- **TabPFN:** its intervals cover 86–94% in every quartile and are 15–33% narrower.
- **A likely cause:** the GP has one noise variance on the log scale. The pattern is consistent with seed noise that, on the log scale, is larger where outputs are low. TabPFN predicts quantiles separately at each input, so its interval width varies with the input.

![GP intervals on every test run, sorted by prediction]({{ '/assets/img/posts/emulating-dementpy-clarified/phase1-gp-intervals.png' | relative_url }})

![TabPFN intervals on every test run, sorted by prediction]({{ '/assets/img/posts/emulating-dementpy-clarified/phase1-tabpfn-intervals.png' | relative_url }})
_Figure 5. Phase-1 test runs sorted by prediction, with 90% intervals; runs outside the interval in orange. Top: GP. Bottom: TabPFN._

### 6.3 Seed offsets

**The question:** phase-1 training reused seeds from a pool of 32. The GP + seed model can therefore estimate a constant offset per seed.

**Result:**

| Experiment | Run length | Inputs | Share of within-point variance explained by per-seed offsets |
| --- | --- | --- | --- |
| Pilot | 120 days | 6 | 60–81% |
| Phase 1 | 365 days | 8 | 12–36% |

_Table 10. Variance share of per-seed offsets, estimated by the GP + seed model._

In phase 1, adding the offsets changed Q² by at most 0.002 (Table 8). Phase 2 therefore used a new, independent seed for every run.

### 6.4 Gates

| Model | Checks passed | Failed checks |
| --- | --- | --- |
| Boosted trees | 16 / 19 | G1 (3 outputs) |
| Quadratic ridge | 15 / 19 | G1 (3), G3 (1) |
| GP + seed | 13 / 19 | G1 (3), G3 (3) |
| TabPFN | 13 / 19 | G1 (3), G2 (2: coverage 0.951, that is 365 of 384 runs, against a cap of 364), G5 |
| Mean only | 13 / 19 | G1 (4), G3 (1), G4 (1) |
| GP | 12 / 19 | G1 (3), G3 (4) |

_Table 11. Phase-1 gate results._

The number of checks passed does not rank the models by accuracy. The boosted trees pass the most checks and have the lowest Q² of the five non-trivial models.

> **Key takeaways for data scientists:**
>
> - With a noisy target, compare Q² with Q²max, not with 1. Here the GP is within 0.03 of Q²max on every output, and a 0.90 threshold is unreachable on two outputs.
> - Average coverage can be correct while coverage within quartiles is not. A single noise variance (the GP) undercovers the lowest quartile; quantile predictions (TabPFN) do not.
> - Per-seed offsets mattered in 120-day runs but explained only 12–36% of the seed noise at one year.
>
> **Key takeaways for soil ecologists:**
>
> - Over the phase-1 ranges, DEMENTpy's mean response to climate, litter chemistry, community size, CUE and enzyme speed is smooth: a quadratic model explains 83–96% of the variance in test means.
> - Most of the width of a single-run interval comes from the seed (which community is drawn and how it develops), not from emulator uncertainty. GP intervals are 0.98–1.15 times as wide as seed noise alone requires.
{: .prompt-tip }

---

## 7. Results: Morris screen (26 inputs)

![One Morris trajectory on a grid of two inputs]({{ '/assets/img/posts/emulating-dementpy-clarified/morris-trajectory.png' | relative_url }})
_Figure 6. One Morris trajectory, shown for two inputs of the four-level grid._

| Rank | Input | Mass loss | Respiration | Microbial C | Enzyme C | Passes screen | Varied in phase 2 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `psi_scale` | **1.00 −** | **1.00 −** | **1.00 −** | **1.00 −** | yes | yes |
| 2 | `Constit_Prod_max` | **0.52 +** | **0.51 +** | **0.27 +** | **0.75 +** | yes | yes |
| 3 | `CUE_ref` | **0.38 +** | **0.31 +** | **0.51 +** | **0.57 +** | yes | yes |
| 4 | `input_scale` | **0.45 +** | **0.52 +** | **0.31 +** | **0.30 +** | yes | yes |
| 5 | `Vmax0_max` | **0.35 +** | **0.36 +** | **0.21 +** | **0.25 +** | yes | yes |
| 6 | `wp_fc` | **0.26 −** | **0.26 −** | **0.33 −** | **0.33 −** | yes | yes |
| 7 | `Vmax_Km` | **0.31 −** | **0.33 −** | **0.23 −** | **0.23 −** | yes | yes |
| 8 | `n_taxa` | 0.22 + | **0.25 +** | **0.29 +** | **0.28 +** | yes | yes |
| 9 | `temp_offset` | **0.25 +** | **0.28 +** | **0.16 ±** | **0.18 ±** | yes | yes |
| 10 | `taxa_per_box` | 0.14 + | **0.18 +** | **0.27 +** | **0.26 +** | yes | yes |
| 11 | `death_rate_bac` | **0.23 −** | **0.24 −** | **0.25 −** | **0.22 −** | yes | yes |
| 12 | `beta_bac` | **0.24 −** | **0.24 −** | **0.21 −** | **0.21 −** | yes | yes |
| 13 | `R_moist_decay` | **0.20 −** | **0.20 −** | 0.11 − | 0.13 − | yes | yes |
| 14 | `Uptake_C_cost_max` | 0.06 ± | 0.07 ± | **0.17 −** | 0.11 ± | yes | yes |
| 15 | `CUE_temp` | **0.12 ±** | 0.09 ± | **0.16 ±** | **0.16 ±** | yes | yes |
| 16 | `fb` | 0.13 ± | 0.15 ± | 0.11 ± | 0.16 ± | no | yes |
| 17 | `n_scale` | 0.10 ± | 0.11 ± | **0.15 +** | **0.14 +** | yes | yes |
| 18 | `lignin_scale` | 0.06 ± | **0.13 ±** | 0.06 ± | 0.08 ± | yes | yes |
| 19 | `Vmax0_min` | **0.10 ±** | **0.10 ±** | 0.07 ± | 0.08 ± | yes | yes |
| 20 | `alpha` | 0.05 − | 0.06 − | 0.08 − | 0.07 − | no | no |
| 21 | `Uptake_Vmax0_max` | 0.06 ± | 0.08 + | 0.04 ± | 0.06 ± | no | no |
| 22 | `Enz_Prod_max` | 0.06 ± | 0.06 ± | 0.03 ± | 0.07 + | no | no |
| 23 | `R_moist_uptake` | 0.04 − | 0.05 − | 0.03 − | 0.05 − | no | no |
| 24 | `Km_min` | 0 | 0 | 0 | 0 | no | no |
| 25 | `Uptake_Km_min` | 0 | 0 | 0 | 0 | no | no |
| 26 | `wp_th` | 0 | 0 | 0 | 0 | no | no |

_Table 12. Morris results. Each cell gives μ\* relative to the largest μ\* for that output. The sign is that of μ when ∣μ∣ ≥ 0.8 μ\*, and ± (mixed sign) otherwise. Bold: the input passes the selection rule for that output. Inputs are ranked by their largest relative μ\*._

![Relative effect of 26 inputs on four outputs]({{ '/assets/img/posts/emulating-dementpy-clarified/phase2-morris.png' | relative_url }})
_Figure 7. Relative μ\* of the 26 inputs for each output; dots mark effects that pass the selection rule._

**Moisture:**

- The water-potential scale has the largest μ\* for all four outputs, and its effect is negative: drier conditions reduce every output.
- For mass loss, μ = −1.60. Across the full range from 0.4 to 2.0, this corresponds to a factor of about $$ e^{-1.6} \approx 0.2 $$, averaged over the other inputs.

**Next in rank (direction in brackets):** constitutive enzyme production (+), reference CUE (+), litter input rate (+), maximum enzyme rate (+), field-capacity water potential (−) and the Vmax–Km slope (−).

**Temperature:**

- **Mass loss and respiration:** positive effect, μ = +0.38 and +0.40, about a factor of 1.5 across −10 to +6 °C.
- **Microbial and enzyme C:** mixed-sign effect, with ∣μ∣ ≤ 0.05 against μ\* of about 0.3.

**Bacterial mortality:** the basal death probability and its moisture response reduce all four outputs.

**Selection:**

- **Passed:** 18 inputs.
- **Non-linear or interacting:** σ exceeds 0.5 μ\* for 22 of the 23 inputs with non-zero effects. The exception is `input_scale`.
- **Fungal fraction (`fb`):** it does not pass. Its relative μ\* is 0.11–0.16, but its bootstrap interval does not clear the noise floor.
- **Exactly zero effect:** `Km_min`, `Uptake_Km_min` and `wp_th` have μ\* = 0. Changing them left every output identical in every trajectory.

**Phase-2 inputs:** phase 2 varied the 18 inputs that passed, plus `fb`, which the selection rule keeps as a phase-1 input (section 4.3). That makes 19 inputs.

- **`fb` failed only the noise test:** its relative μ\* (0.11–0.16) is above the 10% line for every output, but its bootstrap interval does not clear the noise floor. For mass loss, the lower bound is 0.12 against a floor of 0.20.
- **Cost:** the phase-2 design has a fixed size (2,048 points × 2 seeds), so varying `fb` adds no runs.
- **Code behaviour:** at this commit, fungal offspring always disperse sideways (Table 22), so `fb`'s effect is not a clean test of fungal function.

> **Key takeaways for data scientists:**
>
> - Sharing a seed within each trajectory removes the community draw from each step. With that design, an exact zero identifies an input that has no effect.
> - A replicate seed gives each input its own noise floor, so "small" is defined as "below the noise", not by an arbitrary cut-off.
> - 22 of 23 active inputs show σ > 0.5 μ\*, so the response surface is non-additive.
>
> **Key takeaways for soil ecologists:**
>
> - In this grassland-based configuration, moisture has the largest effect on all four outputs, and drier conditions reduce all of them.
> - Constitutive enzyme production, CUE, litter input and enzyme kinetics come next.
> - Temperature raises decay and respiration but has mixed effects on microbial and enzyme biomass.
> - The fungal fraction's effect could not be separated from seed noise.
{: .prompt-tip }

---

## 8. Results: phase 2 (19 inputs)

### 8.1 Accuracy

| Output | Q²max | Seed SD (log scale) | GP | TabPFN | Quadratic ridge | Boosted trees |
| --- | --- | --- | --- | --- | --- | --- |
| Mass loss | 0.955 | 0.23 | 0.902 | 0.923 | 0.810 | 0.865 |
| Respiration | 0.955 | 0.22 | 0.909 | 0.925 | 0.834 | 0.866 |
| Microbial C | 0.983 | 0.19 | 0.960 | 0.964 | 0.920 | 0.911 |
| Enzyme C | 0.953 | 0.29 | 0.926 | 0.920 | 0.891 | 0.868 |

_Table 13. Phase-2 test accuracy (256 points × 3 seeds). Seed SD: the standard deviation of a single run's log output at fixed inputs, estimated from the GP fit. The mean-only model scores between −0.018 and 0.000._

**Q²max:** it is higher than in phase 1 (0.95–0.98), because the 19-input space produces more variation between test points relative to seed noise.

**GP and TabPFN:**

- The GP reaches Q² 0.90–0.96 and TabPFN 0.92–0.96, the highest on three of the four outputs.
- Every G1 pass by these two models has Q² ≥ 0.90.

**Ridge and trees:** quadratic ridge (0.81–0.92) and boosted trees (0.87–0.91) are 0.03–0.09 below the GP on every output.

### 8.2 Interval coverage

**GP calibration factors:** 1.70–1.87, against 1.645 for a correctly scaled Gaussian interval.

| Output | GP coverage | GP, lowest quartile | GP, top quartile | TabPFN coverage | TabPFN, range over quartiles | TabPFN mean width vs GP | Sharpness, GP / TabPFN |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Mass loss | 0.93 | 0.78 | 0.995 | 0.93 | 0.92–0.95 | 45% narrower | 1.27 / 1.00 |
| Respiration | 0.93 | 0.78 | 0.99 | 0.92 | 0.90–0.94 | 40% narrower | 1.25 / 1.03 |
| Microbial C | 0.93 | 0.83 | 0.995 | 0.91 | 0.885–0.97 | 31% narrower | 1.20 / 1.14 |
| Enzyme C | 0.93 | 0.85 | 0.97 | 0.92 | 0.86–0.95 | 29% narrower | 1.18 / 1.12 |

_Table 14. Phase-2 coverage of 90% intervals for single test runs, overall and by quartile of the predicted mean._

- **GP:** the same pattern as in phase 1. It covers too few runs in the lowest quartile (0.78–0.85) and too many in the top quartile (0.97–0.995).
- **TabPFN:** 0.86–0.97 in every quartile, with intervals 29–45% narrower than the GP's. Its sharpness of 1.00–1.14 means its intervals are close to the width that seed noise alone sets.

![Coverage by quarter of the prediction, GP against TabPFN]({{ '/assets/img/posts/emulating-dementpy-clarified/phase2-coverage.png' | relative_url }})
_Figure 8. Phase-2 coverage by quartile of the predicted mean, GP and TabPFN. Bars start at 0.60; dashed lines mark the 0.80 gate and the 0.90 target._

### 8.3 Gates

| Model | Checks passed | Failed checks |
| --- | --- | --- |
| TabPFN | 18 / 19 | G5 (2,569 s per 1,000 predictions) |
| GP | 17 / 19 | G3 for mass loss (0.776) and respiration (0.781) |
| Quadratic ridge | 15 / 19 | G1 (3 outputs), G3 (1) |
| Boosted trees | 12 / 19 | G1 (3), G3 (3), G4 (1) |
| Mean only | 11 / 19 | G1 (4), G4 (4) |

_Table 15. Phase-2 gate results. The phase-1 and phase-2 test sets cover different input spaces, so the gate counts of the two phases are not directly comparable._

![All 19 checks for every phase-2 model]({{ '/assets/img/posts/emulating-dementpy-clarified/phase2-gates.png' | relative_url }})
_Figure 9. Phase-2 gate checks per model._

### 8.4 Temperature range

![Mass loss across temperature, phase-1 and phase-2 GP]({{ '/assets/img/posts/emulating-dementpy-clarified/phase2-temperature.png' | relative_url }})
_Figure 10. Predicted mass loss against temperature offset, with all other inputs at base. The phase-1 GP clips inputs below −3 °C; the phase-2 GP covers −10 to +6 °C._

> **Key takeaways for data scientists:**
>
> - With 2.7 times as many training runs, the GP still undercovers the lowest quartile (0.78–0.85). The constant-noise assumption, not the sample size, limits its intervals. Input-dependent noise models (a heteroscedastic GP, or locally weighted conformal scores) are the usual remedies.
> - Fitting the GP to point means with their known noise variance halves the number of rows. The fit took 97–169 s per output for 2,048 means.
> - TabPFN passes every check except speed.
>
> **Key takeaways for soil ecologists:**
>
> - Over −10 to +6 °C and 19 inputs, the GP reproduces DEMENTpy's mean outputs with Q² 0.90–0.96, against a seed-noise limit of 0.95–0.98.
> - Where predicted outputs are lowest, the GP's 90% intervals contain only 78–85% of runs, while TabPFN's contain 86–95%. For predictions in that range, TabPFN's intervals are the more reliable.
{: .prompt-tip }

---

## 9. Results: real sites

### 9.1 Climate projection and emulator check

| Site | Offset (°C) | Moisture scale | Simulator, real climate | Simulator, projected | Welch p | Phase-2 GP mean (90% interval) | GP vs projected | Runs inside, phase-1 / phase-2 GP |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Desert | +2.85 | 1.32 | 1.54 ± 0.20 | 1.44 ± 0.25 | 0.37 | 1.74 (1.07–2.62) | +21% | 19 / 19 |
| Scrubland | −3.75 | 0.86 | 1.70 ± 0.14 | 1.67 ± 0.20 | 0.72 | 1.79 (1.10–2.69) | +7% | 20 (clipped) / 20 |
| Grassland | 0 | 1.00 | 1.56 ± 0.23 | 1.69 ± 0.21 | 0.21 | 1.86 (1.15–2.80) | +10% | 19 / 20 |
| Pine-oak | −3.26 | 0.86 | 1.70 ± 0.17 | 1.77 ± 0.16 | 0.39 | 1.81 (1.12–2.73) | +3% | 20 (clipped) / 20 |
| Subalpine | −9.47 | 0.53 | 1.69 ± 0.30 | 1.69 ± 0.31 | 0.98 | 1.71 (1.05–2.58) | +1% | 16 (clipped) / 20 |
| Total | | | | | | | | 94 / 99 of 100 |

_Table 16. Mass loss over one year with daily litter input: mean ± SD over 10 seeds. "Clipped": the phase-1 GP was evaluated at −3 °C instead of the site's offset._

**Real vs projected climate:** at no site does mass loss differ significantly between the two (Welch p = 0.21–0.98). The grassland's two cases have identical climate, and their difference of 0.13 (p = 0.21) is seed noise alone.

**The GPs at the sites:**

- **Phase-1 GP:** clipped three sites and contained 94 of the 100 runs in its 90% intervals.
- **Phase-2 GP:** clipped none and contained 99 of 100.
- **Phase-2 GP accuracy by site:** its mean is 1–10% above the projected-climate simulator mean at four sites and 21% above it at the desert.

### 9.2 Simulator vs field litterbags

| Site | DEMENTpy litterbag, 1 year | Field, about 12 months | Ratio |
| --- | --- | --- | --- |
| Desert | 0.85 ± 0.12 | 0.29 ± 0.04 | 3.0 |
| Scrubland | 0.94 ± 0.05 | 0.40 ± 0.08 | 2.4 |
| Grassland | 0.95 ± 0.05 | 0.47 ± 0.07 | 2.0 |
| Pine-oak | 0.91 ± 0.11 | 0.44 ± 0.06 | 2.1 |
| Subalpine | 0.89 ± 0.14 | 0.43 ± 0.09 | 2.1 |

_Table 17. Fraction of initial litter mass lost: DEMENTpy without daily litter input (mean ± SD over 10 seeds) and field litterbags (mean ± SD over bags; Glassman et al. 2018)._

**Magnitude:** with default grassland parameters, DEMENTpy loses 0.85–0.95 of the litter in a year, where the field bags lost 0.29–0.47.

**Differences between sites:** DEMENTpy's site means do not differ significantly (one-way ANOVA, F = 1.62, p = 0.19). The field values range from 0.29 at the desert to 0.47 at the grassland.

**Site and community effects in the field (two-way ANOVA, 99 bags):**

- **Site:** 46% of the variation in mass loss (F = 24.4, p < 0.0001).
- **Community of origin:** 5% (F = 2.5, p = 0.047).
- **Site × community interaction:** 15% (F = 1.9, p = 0.029).
- **Between bags (residual):** 35%.

**What this comparison holds constant:** each site's field value averages the same five communities, and the simulations use the same grassland-default community at every site. Both sides therefore hold the community constant across sites and vary the site. The field's site effect includes every abiotic difference between the sites; the simulations change only the daily temperature and water potential.

**Why DEMENTpy may not show the field's differences between sites:** these runs alone cannot distinguish a climate response that is too weak from three other explanations, which section 9.3 tests:

1. **Saturation:** with default parameters, DEMENTpy decomposes 85–95% of the litter in a year. When nearly all of the litter is lost at every site, differences between sites are compressed, even if the response to climate is realistic.
2. **A different community:** the simulated community is drawn from DEMENTpy's grassland trait ranges. It is not the field's mix of five communities, each of which assembled under its own site's climate.
3. **No interaction:** a single simulated community cannot represent the site × community interaction, which accounts for 15% of the field variation.

![Mass loss at five real sites: simulator runs, both GPs, and the field]({{ '/assets/img/posts/emulating-dementpy-clarified/phase2-sites.png' | relative_url }})
_Figure 11. Left: simulator runs with real (filled) and projected (hollow) climate, with the phase-1 GP (top, dashed where clipped) and the phase-2 GP (bottom). Right: litterbag runs and field mass loss._

### 9.3 Simulated transplant

All 300 runs of experiment 08 finished. Table 18 summarises the five sites.

| | Desert | Scrubland | Grassland | Pine-oak | Subalpine |
| --- | --- | --- | --- | --- | --- |
| Mean temperature (°C) | 22.1 | 15.5 | 19.3 | 16.0 | 9.8 |
| Mean water potential (MPa) | −3.75 | −2.45 | −2.84 | −2.44 | −1.49 |
| Taxa alive after the spin-up, of 100 | 14.1 ± 2.4 | 18.5 ± 3.0 | 17.9 ± 2.2 | 19.7 ± 2.1 | 24.7 ± 2.5 |
| Effective number of taxa | 10.4 ± 2.0 | 15.6 ± 2.6 | 13.8 ± 2.3 | 16.0 ± 2.0 | 21.8 ± 1.9 |
| Mass loss at the site: DEMENTpy, 50 runs | 0.70 ± 0.18 | 0.78 ± 0.16 | 0.79 ± 0.15 | 0.79 ± 0.16 | 0.82 ± 0.15 |
| Mass loss at the site: field bags | 0.29 ± 0.04 | 0.40 ± 0.08 | 0.47 ± 0.07 | 0.44 ± 0.06 | 0.43 ± 0.09 |
| Mass loss of the site's communities: DEMENTpy, 50 runs | 0.76 ± 0.14 | 0.77 ± 0.18 | 0.76 ± 0.15 | 0.75 ± 0.18 | 0.84 ± 0.14 |
| Mass loss of the site's communities: field bags | 0.38 ± 0.08 | 0.43 ± 0.10 | 0.41 ± 0.12 | 0.40 ± 0.09 | 0.39 ± 0.07 |

_Table 18. The five sites in experiment 08. Climate: annual means of the site's daily series. Taxa: mean ± SD over the 10 draws. Mass loss: mean ± SD of the fraction of the initial litter lost in one year._

**The communities diverged:**

- **Taxa:** after three years, each community had kept 14 (desert) to 25 (subalpine) of its 100 taxa (Table 18, Figure 14). The hotter and drier the home, the fewer taxa survived. With five sites, temperature and moisture cannot be separated.
- **Composition:** communities of the same draw grown at two homes differ by a Bray–Curtis dissimilarity of 0.15 (pine-oak and scrubland, whose climates are nearly identical) to 0.50 (desert and subalpine, the two ends of the gradient).

**Site effect:**

- **The desert:** desert litter decomposed slowest for every community (5 of 5) and in every draw (10 of 10). In the field, the desert was also the slowest site for all five communities.
- **The other sites:** the five site means correlate with the field's (Pearson r = 0.91, p = 0.03), mainly through the desert. The other four sites lie within 0.05 of each other in DEMENTpy and in a different order from the field (rank correlation 0.6).

**Community effect:** subalpine-grown communities were the fastest in 9 of the 10 draws, and scrubland communities in the other. In the field, scrubland communities were the fastest and subalpine communities the second slowest. The community means do not agree (rank correlation 0.2).

**No interaction:** in DEMENTpy, a fast community was fast at every site, and the lines in Figure 12 are close to parallel. The site × community interaction is 2.7% of the variation once the draw is removed (p = 0.49), against 14.6% in the field (p = 0.029). Neither shows a home advantage: communities at their own home lost 0.78 on average in DEMENTpy against 0.77 elsewhere, and 0.39 in the field against 0.41.

![Mass loss by site, one line per home community, for DEMENTpy and the field]({{ '/assets/img/posts/emulating-dementpy-clarified/transplant-interaction.png' | relative_url }})
_Figure 12. Mass loss in each home × site cell, one line per home community. Left: DEMENTpy, mean of 10 runs. Right: field, mean of 3–5 bags. Both panels span 0.35 on the vertical axis._

**The starting draw (Table 19, Figure 13):**

- **Size:** which 100 taxa a community started from explains 82% of the variation in mass loss. Grouped by draw, the means range from 0.49 to 0.95; grouped by site, only from 0.70 to 0.82.
- **Without the block:** the two-way ANOVA leaves 89% of the variation in the residual, with site 6.7% (p = 0.002) and community 3.8% (p = 0.053). The SD between runs in one cell is 0.163.
- **With the draw removed:** the shares resemble the field's for the site (38% against 46%) and for the residual (38% against 35%). The SD between runs, 0.046, is close to the field's 0.064 between bags. The community share is larger than the field's and the interaction much smaller.

| Term | DEMENTpy, all terms | DEMENTpy, draw removed | Field, 99 bags |
| --- | --- | --- | --- |
| Starting draw | 82.3% (p < 0.0001) | – | – |
| Site | 6.7% | 38.1% (p < 0.0001) | 45.8% (p < 0.0001) |
| Community | 3.8% | 21.2% (p < 0.0001) | 4.8% (p = 0.047) |
| Site × community | 0.5% | 2.7% (p = 0.49) | 14.6% (p = 0.029) |
| Between runs or bags | 6.7% | 38.0% | 34.8% |
| SD between runs or bags in one cell | 0.046 | 0.046 | 0.064 |

_Table 19. Shares of the variation in mass loss, two-way ANOVA with type II sums of squares. "Draw removed": each term's sum of squares over the total minus the draw's. The p-values for DEMENTpy come from the model with the draw as a block._

![Group means by draw, site and home, and variance shares for DEMENTpy and the field]({{ '/assets/img/posts/emulating-dementpy-clarified/transplant-draw.png' | relative_url }})
_Figure 13. Left: the 250 transplant runs grouped by starting draw, by site and by home. Right: shares of the variation in mass loss for DEMENTpy with all terms, DEMENTpy with the draw removed, and the field._

**Other outputs:** the draw explains 81% of the variation in respiration, 47% in enzyme carbon and 24% in microbial carbon. With the draw removed, the site explains 87% of the variation in microbial carbon and 68% in enzyme carbon, against 38% for mass loss.

**Diversity and decomposition:** communities with more effective taxa lost more litter (r = 0.48 over the 50 communities, p = 0.0004; Figure 14). Compared within each home, r = 0.71. Both depend on the draw, so this is an association.

**Level:** grown communities lost 0.70–0.82 of the litter. That is 0.07–0.17 less than the fresh community of experiment 06 at the same sites, and 1.7–2.4 times the field bags. Of the transplant runs, 28% lost more than 90% of their litter.

![Taxa alive by home site, and diversity against mass loss for 50 communities]({{ '/assets/img/posts/emulating-dementpy-clarified/transplant-communities.png' | relative_url }})
_Figure 14. Left: taxa alive after the three-year spin-up, by home, with each home's mean temperature and water potential. Right: effective number of taxa against mean mass loss over the five sites, one point per community; dashed: least-squares line._

**The three explanations of section 9.2:**

1. **Saturation:** relieved, not removed. Grown communities decompose less than a fresh one, but still about twice as much as the field bags.
2. **A different community:** communities grown at different homes diverge and decompose at different rates, but in a different order from the field.
3. **No interaction:** confirmed. Even communities that diverged under different climates show no site × community interaction in DEMENTpy.

**Why experiment 06 saw no site differences:** experiment 06 gave every run its own draw and had 10 runs per site. The draw's variation was therefore part of its noise, which likely hid the desert's lower mass loss (0.85 against 0.89–0.95 at the other sites).

> **Key takeaways for data scientists:**
>
> - Check an emulator at real inputs, not only on a test design. The phase-2 GP, trained on the wider ranges, needed no clipping and contained 99 of 100 runs, against 94 for the phase-1 GP.
> - A pair of cases with identical inputs gives a direct measure of seed noise for comparisons like real vs projected climate.
> - Sharing the random draw across factor levels turns part of the seed noise into a measured block. In the transplant, the draw explained 82% of the variation in mass loss, and removing it cut the SD between runs from 0.16 to 0.05.
> - Remove design factors that the field data do not have, such as the draw, before comparing variance shares with the field.
>
> **Key takeaways for soil ecologists:**
>
> - At these five sites, mean temperature and a water-potential scale capture the climate's effect on DEMENTpy's annual outputs.
> - With default grassland parameters, DEMENTpy decomposes two to three times more litter in a year than the field litterbags. Communities grown at the sites first lose 0.70–0.82, still 1.7–2.4 times the field.
> - Communities grown under hotter, drier climates kept fewer taxa (14 at the desert, 25 at the subalpine site), and communities from different climates diverged.
> - DEMENTpy reproduces the field's slowest site, the desert, for every community. It shows a community effect, but in a different order from the field, and no site × community interaction (3% against the field's 15%).
> - In DEMENTpy, which taxa a community starts from matters more than the climate: 82% of the variation in mass loss. Site-level use requires calibration against field data.
{: .prompt-tip }

---

## 10. Results: computational cost

| Quantity | Phase 1 | Phase 2 |
| --- | --- | --- |
| Simulator runs | 2,048 | 6,350 (experiments 05–07) |
| Parallel workers (4 physical cores) | 4 | 8 |
| Median time per run | 121 s | 169 s |
| Wall time | 17.7 h | about 38 h |
| GP fit, per output | 201–235 s (1,536 rows) | 97–169 s (2,048 point means) |
| GP, 1,000 predictions | 0.49 s | 0.68 s |
| TabPFN, 1,000 predictions | 222 s | 2,569 s |

_Table 20. Computational cost. A prediction returns all four outputs with 90% intervals._

**Simulator throughput:** with 8 workers on 4 physical cores, each run took longer (median 169 s against 121 s with 4 workers), but about 44% more runs were completed per hour.

**GP speed:** one GP prediction takes about 0.7 ms, about 250,000 times less than one simulator run.

**Transplant runs:** the 250 one-year transplant runs of experiment 08 took a median of 148 s each with 8 workers.

**TabPFN speed:**

- Fitting takes seconds, because it only stores the training table.
- Every prediction call processes the whole training table. From 1,536 to 4,096 training rows, prediction time per 1,000 inputs rose 11.6-fold.
- TabPFN ran on an NVIDIA GTX 1060 (6 GB) with the default settings of the `tabpfn` package (version 10.3.0). Settings that cache the training context were not tested.

> **Key takeaways for data scientists:**
>
> - For an in-context model such as TabPFN, prediction cost grows with the training-set size. Measure it at the size you will deploy.
> - On 4 physical cores, 8 workers completed about 44% more runs per hour than 4, despite slower individual runs.
>
> **Key takeaways for soil ecologists:**
>
> - One simulated year costs 2–3 minutes. The GP returns the same four outputs with intervals in under a millisecond, which makes sensitivity analysis and calibration practical on a desktop computer.
{: .prompt-tip }

---

## 11. Simulator carbon balance and known code behaviours

**Carbon residual:** every run records a carbon residual: carbon inputs minus respiration minus the change in all carbon stocks. A closed budget gives zero.

| Quantity | Phase 1 | Phase 2 |
| --- | --- | --- |
| Median residual, % of respired carbon | 7.3% | 7.7% |
| Largest residual | 36% | 52% |
| Training and test runs with a residual above 5% | 76% | 76% |

_Table 21. Carbon-budget residuals._

The 250 transplant runs of experiment 08 have a median residual of 8.5% of respired carbon (largest 22%; 90% above 5%).

At commit `e8249bd`, reading and running the code identifies the behaviours in Table 22. The first three remove carbon from the budget.

| Behaviour | Location | Effect |
| --- | --- | --- |
| Dead biomass is added to the dead-microbe pool only on days when some grid cell needs stoichiometric rebalancing | `Grid.mortality` | dead carbon is lost on other days |
| Osmolyte carbon is not added to any pool | metabolism | about 1% of uptake carbon is lost |
| Daughters of the same taxon that land in the same box overwrite each other | reproduction | carbon is lost at each collision |
| The decay and uptake moisture functions use 0 MPa in place of `wp_fc` | `enzyme.Allison` | `wp_fc` acts only through mortality and osmolytes |
| `int(direct)` truncates the 0.95 setting to 0 | `Grid.__init__` | fungal daughters always disperse sideways |
| `wp_th` is read but never used | `grid.py` | no effect (μ\* = 0, Table 12) |

_Table 22. Code behaviours relevant to this study._

The emulators reproduce DEMENTpy as it runs at this commit, including these behaviours.

> **Key takeaways for data scientists:**
>
> - Record a conservation check (here, a carbon residual) for every run. An emulator learns the simulator's defects along with its behaviour.
>
> **Key takeaways for soil ecologists:**
>
> - Three quarters of the runs have a carbon residual above 5% of respired carbon, and Table 22 lists three code paths that remove carbon. Fixing them changes the outputs, so it should come before any calibration against field data.
> - The effects of `wp_fc` and the fungal fraction partly reflect code behaviour at this commit (Table 22).
{: .prompt-tip }

---

## 12. Limitations

- **Hardware:** all runs used one computer. Timings depend on the hardware and on the number of workers per core.
- **TabPFN settings:** TabPFN was timed at default settings on one older GPU.
- **Communities:** in experiment 06, every site had the same fresh community. Experiment 08 grows a community at each site, but DEMENTpy's taxa keep the traits they were drawn with, so a community can change only through which of its 100 taxa survive and how common they are.
- **Transplant start:** a transplant carries over how common each taxon was, not its biomass, because it uses DEMENTpy's own reset between years (section 4.5).
- **Transplant size:** 10 draws per home and one run per community and site. Every site uses DEMENTpy's grassland litter and parameters; only the climate differs.
- **Climate as two numbers:** the emulators see climate as a temperature offset and a moisture scale. The seasonal pattern is always the grassland's.
- **Screening ranges:** the ranges of the 18 added parameters are screening ranges, not priors derived from data.
- **Morris scope:** with 20 trajectories, the screen ranks inputs. It does not estimate variance shares.
- **What the emulators reproduce:** DEMENTpy at commit `e8249bd`, including its carbon residuals and its over-prediction of litterbag mass loss.

---

## 13. Summary

> **Key takeaways for data scientists:**
>
> 1. Report Q² next to the seed-noise ceiling Q²max. The GP reached within 0.03 of Q²max in phase 1 and scored 0.90–0.96 in phase 2.
> 2. Calibrated average coverage can hide undercoverage in parts of the output range. A GP with constant noise undercovered the lowest quartile in both phases; TabPFN's quantile intervals did not.
> 3. TabPFN was the most accurate model, with the sharpest intervals, in phase 2, but at 4,096 training rows it was about 3,800 times slower than the GP.
> 4. A Morris screen with shared seeds per trajectory and a replicate seed reduced 26 inputs to 18, with a measured noise floor.
> 5. Sharing the random draw of taxa across sites showed that the draw causes 82% of the variation in transplant mass loss. If the same holds for the emulators' training runs, most of what they treat as seed noise is the draw.
>
> **Key takeaways for soil ecologists:**
>
> 1. Moisture (the water-potential scale) has the largest effect on all four annual outputs. Enzyme production, CUE, litter input, enzyme kinetics and bacterial mortality follow.
> 2. Eleven parameters that phase 1 held fixed pass the screen, and several rank above phase-1 inputs (constitutive enzyme production is second overall). Three parameters have no effect at this code version.
> 3. At five Southern California sites, two climate numbers capture DEMENTpy's response to the site climate, and the phase-2 GP reproduces DEMENTpy there.
> 4. With default parameters, DEMENTpy decomposes two to three times more litter than field litterbags, and 1.7–2.4 times with communities grown at the sites first. It reproduces the field's slowest site, the desert.
> 5. In a simulated transplant, communities diverged with the climate they grew under, but a fast community was fast at every site: DEMENTpy shows no site × community interaction, where the field shows 15%.
{: .prompt-tip }

---

## Appendix A. Model settings and fitted hyperparameters

This appendix lists what each model was given before fitting, and what fitting chose, in both phases. Every value comes from the bundle manifests that `dementemu fit` writes.

**Common to every model:**

- One model per output, fitted to the log output.
- Inputs mapped to the unit cube: each input's range becomes 0 to 1, on the log scale for log-uniform inputs.
- The experiment's design seed as random state.
- Intervals calibrated as in section 5.2.

### A.1 Settings

| Model | Implementation | Settings | Fitted from the data |
| --- | --- | --- | --- |
| GP | scikit-learn `GaussianProcessRegressor` | kernel: constant × Matérn-5/2 with one length scale per input (ARD), plus white noise; bounds: constant 10⁻³–10², length scales 0.01–100, noise 10⁻⁶–10; starting values 1, 0.5 and 0.1; outputs standardised before fitting; L-BFGS-B with `n_restarts_optimizer` = 3 (phase 1) or 1 (phase 2) | signal variance, one length scale per input (8 or 19), noise |
| GP + seed (phase 1) | the GP, backfitted with a random offset per seed (4 iterations) | as the GP | the GP's values, plus the offset variance and one offset for each of the 32 seeds |
| TabPFN | `tabpfn` 10.3.0, v2 weights, on the GPU | package defaults; 19 quantiles, 5% to 95% | nothing: the training table is the model's context |
| Quadratic ridge | scikit-learn `PolynomialFeatures(2)`, `StandardScaler`, `RidgeCV` | all linear, squared and pairwise terms (44 in phase 1, 209 in phase 2); 30 penalties from 10⁻⁴ to 10³ | the penalty α, by efficient leave-one-out; the interval SD, by 5-fold grouped cross-validation |
| Boosted quantile trees | scikit-learn `HistGradientBoostingRegressor`, quantile loss | three models (5%, 50%, 95%); 300 iterations, learning rate 0.05, at least 5 samples per leaf, no early stopping; other settings default | the trees |
| Mean only | – | – | training mean and SD |

_Table A1. Model settings._

### A.2 Fitted values

| Output | Phase 1: signal SD | Phase 1: noise SD | Phase 1: fit (s) | Phase 2: signal SD | Phase 2: misfit SD | Phase 2: seed SD (given) | Phase 2: fit (s) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Mass loss | 1.83 | 0.21 | 213 | 2.92 | 0.020 | 0.23 | 169 |
| Respiration | 1.87 | 0.20 | 202 | 2.42 | 0.024 | 0.22 | 141 |
| Microbial C | 2.77 | 0.17 | 235 | 3.34 | 0.037 | 0.19 | 154 |
| Enzyme C | 2.72 | 0.28 | 201 | 3.31 | 0.009 | 0.29 | 97 |

_Table A2. Fitted GP hyperparameters, as standard deviations on the log scale. Phase 1 fits every run, so its noise term holds the seed noise. Phase 2 fits the point means with their seed noise given (section 5.1), so its own noise term holds only the misfit._

- **GP + seed (phase 1):** per-seed offsets with an SD of 0.08–0.12 on the log scale; the remaining noise SD is 0.15–0.26.
- **Quadratic ridge:** penalty α of 0.73–3.86 in phase 1 and 3.86–6.72 in phase 2. The cross-validated residual SD is 0.18–0.28 and 0.23–0.32.

### A.3 Interval calibration

| Model | Adjustment | Phase 1 | Phase 2 |
| --- | --- | --- | --- |
| GP | factor q (1.645 leaves the interval unchanged) | 1.51–1.67 | 1.70–1.87 |
| GP + seed | factor q | 1.51–1.75 | – |
| Quadratic ridge | factor q | 1.49–1.68 | 1.64–1.81 |
| Mean only | factor q | 1.08–1.47 | 1.38–1.66 |
| TabPFN | CQR shift of each bound, log scale (0 leaves it unchanged) | −0.007 to 0.018 | −0.016 to 0.011 |
| Boosted quantile trees | CQR shift of each bound, log scale | 0.04–0.08 | 0.08–0.22 |

_Table A3. The calibration adjustment of each model: the range over the four outputs._

- **Normalised models:** q multiplies the model's own SD, so a value above 1.645 means the raw interval was too narrow. The mean-only model's q is below 1.645 because its SD is the total spread of the training outputs.
- **Quantile models:** the CQR shift moves each bound outwards on the log scale. TabPFN's 5% and 95% quantiles needed almost no change. The trees' needed widening by up to 0.22 log units, about 25%, on each side.

### A.4 GP length scales

| Input | Mass loss | Respiration | Microbial C | Enzyme C | Morris rank |
| --- | --- | --- | --- | --- | --- |
| `psi_scale` | 1.9 | 1.8 | 2.3 | 2.4 | 1 |
| `CUE_ref` | 2.9 | 3.0 | 3.0 | 3.0 | 3 |
| `Constit_Prod_max` | 3.0 | 3.0 | 4.3 | 3.8 | 2 |
| `Vmax0_max` | 4.0 | 3.6 | 6.4 | 6.1 | 5 |
| `Vmax_Km` | 3.8 | 3.9 | 5.3 | 5.2 | 7 |
| `n_scale` | 5.8 | 6.4 | 4.2 | 4.6 | 17 |
| `temp_offset` | 4.3 | 4.2 | 5.1 | 4.4 | 9 |
| `wp_fc` | 5.6 | 5.1 | 4.8 | 5.0 | 6 |
| `n_taxa` | 8.1 | 7.3 | 5.8 | 5.0 | 8 |
| `death_rate_bac` | 5.7 | 5.5 | 6.1 | 6.0 | 11 |
| `CUE_temp` | 8.6 | 8.6 | 5.8 | 5.6 | 15 |
| `beta_bac` | 6.3 | 6.1 | 6.9 | 6.7 | 12 |
| `input_scale` | 8.4 | 6.9 | 11.2 | 12.3 | 4 |
| `R_moist_decay` | 7.0 | 7.0 | 11.8 | 12.3 | 13 |
| `Uptake_C_cost_max` | 11.3 | 10.6 | 7.6 | 7.8 | 14 |
| `taxa_per_box` | 9.3 | 9.3 | 12.0 | 10.7 | 10 |
| `lignin_scale` | 22.1 | 18.0 | 57.6 | 27.8 | 18 |
| `Vmax0_min` | 21.7 | 19.0 | 32.5 | 41.5 | 19 |
| `fb` | 30.1 | 32.1 | 22.9 | 21.0 | 16 |

_Table A4. Phase-2 GP length scales in unit-cube units (1 is the input's full range), ordered by the shortest over the four outputs, beside the input's rank in the Morris screen (Table 12)._

**A smooth surface:** a shorter length scale means the output changes faster along that input. Every length scale is longer than its input's range. The shortest, moisture at 1.8, still gives a Matérn-5/2 correlation of about 0.8 between the two ends of the range. Within the input box the fitted surface is smooth and close to a low-order polynomial, which is why quadratic ridge comes close to the GP.

**Phase 1:** the same order at the top: `psi_scale` 1.9, `CUE_ref` 2.5, `Vmax0_max` 2.7, `n_scale` 2.9. Lignin's length scale for mass loss reached the upper bound of 100, so the GP found no effect of lignin on mass loss.

**Length scales against the Morris screen:**

- **Agreement:** the three shortest length scales belong to the Morris screen's top three inputs, in a slightly different order.
- **Litter input rate (`input_scale`):** 4th by Morris but 13th by length scale. A length scale measures how quickly the output changes, not how much, and this input's effect is close to linear (σ < 0.5 μ\*). A GP represents a linear effect with a long length scale and a large signal variance.
- **Litter nitrogen (`n_scale`):** the other way, 17th by Morris but 6th by length scale. Its effect on mass loss and respiration changes sign across the range (Table 12), which needs a short length scale even though the effect is small.

> **Key takeaways for data scientists:**
>
> - The fitted GP surface is smooth: every length scale is longer than its input's range, so a quadratic model gets close.
> - ARD length scales measure curvature as much as importance. Rank inputs with a sensitivity analysis (Morris or Sobol), not with length scales.
> - TabPFN's quantiles arrived calibrated (CQR shift of at most 0.02 log units). The boosted trees' quantiles and the GP's constant-noise intervals needed widening.
>
> **Key takeaways for soil ecologists:**
>
> - The GP and the Morris screen agree on what matters most: moisture, carbon-use efficiency and constitutive enzyme production. They also agree on what matters least: litter lignin, the lower bound of enzyme speed and the fungal fraction.
> - Most of the uncertainty about a single run is the seed: an SD of 0.19–0.29 on the log scale, against a misfit SD of 0.01–0.04 for the phase-2 GP's mean.
{: .prompt-tip }

---

## Code, data and software

- **Simulator:** [DEMENTpy](https://github.com/DEMENT-Model/DEMENTpy), commit `e8249bd0cbf95441c6c1c74fc2f29fd80751efbf`, `grassland` input set.
- **Site climates and field data:** [microbiome-climate-gradient](https://github.com/bioatmosphere/microbiome-climate-gradient), commit `94c6174`, with each file checked by SHA-256. The repository has no licence file, so its files are not redistributed here.
- **Experiment pipeline:** dementemu 0.2 for experiments 04–07 and 0.3.1 for experiment 08, experiment files `04_phase1.toml` to `08_transplant.toml`.
- **Design seeds:** 20261130 (phase 1), 20261207 (Morris), 20261208 (sites), 20261209 (phase 2) and 20261214 (transplant).
- **Phase-2 training points:** the configuration lists seven inputs twice, with the later column setting the value. The points are therefore the 19 used coordinates of a 26-dimensional scrambled Sobol sequence.
- **Software:**
  - Python 3.12, NumPy 2.5, pandas 3.1, SciPy 1.18 and scikit-learn 1.9 (Pedregosa et al. 2011);
  - PyTorch 2.14 with CUDA 12.6;
  - `tabpfn` 10.3.0 with the TabPFN v2 weights.
- **Hardware:** one desktop computer with 8 logical (4 physical) CPU cores and an NVIDIA GTX 1060 (6 GB).
- **Built with PriorLabs-TabPFN.** The TabPFN v2 weights are used under the [Prior Labs License](https://priorlabs.ai/tabpfn-license/).

## References

- Allison, S. D. (2012). A trait-based approach for modelling microbial litter decomposition. _Ecology Letters_, 15(9), 1058–1070. [doi:10.1111/j.1461-0248.2012.01807.x](https://doi.org/10.1111/j.1461-0248.2012.01807.x)
- Baker, E., Barbillon, P., Fadikar, A., Gramacy, R. B., Herbei, R., Higdon, D., Huang, J., Johnson, L. R., Ma, P., Mondal, A., Pires, B., Sacks, J., & Sokolov, V. (2022). Analyzing stochastic computer models: A review with opportunities. _Statistical Science_, 37(1), 64–89. [doi:10.1214/21-STS822](https://doi.org/10.1214/21-STS822)
- Campolongo, F., Cariboni, J., & Saltelli, A. (2007). An effective screening design for sensitivity analysis of large models. _Environmental Modelling & Software_, 22, 1509–1518. [doi:10.1016/j.envsoft.2006.10.004](https://doi.org/10.1016/j.envsoft.2006.10.004)
- Glassman, S. I., Weihe, C., Li, J., Albright, M. B. N., Looby, C., Martiny, A., Treseder, K. K., Allison, S. D., & Martiny, J. B. H. (2018). Decomposition responses to climate depend on microbial community composition. _Proceedings of the National Academy of Sciences_, 115(47), 11994–11999. [doi:10.1073/pnas.1811269115](https://doi.org/10.1073/pnas.1811269115)
- Hollmann, N., Müller, S., Purucker, L., Krishnakumar, A., Körfer, M., Hoo, S. B., Schirrmeister, R. T., & Hutter, F. (2025). Accurate predictions on small data with a tabular foundation model. _Nature_, 637(8045), 319–326. [doi:10.1038/s41586-024-08328-6](https://doi.org/10.1038/s41586-024-08328-6)
- Lei, J., G'Sell, M., Rinaldo, A., Tibshirani, R. J., & Wasserman, L. (2018). Distribution-free predictive inference for regression. _Journal of the American Statistical Association_, 113(523), 1094–1111. [doi:10.1080/01621459.2017.1307116](https://doi.org/10.1080/01621459.2017.1307116)
- McKay, M. D., Beckman, R. J., & Conover, W. J. (1979). A comparison of three methods for selecting values of input variables in the analysis of output from a computer code. _Technometrics_, 21(2), 239–245. [doi:10.1080/00401706.1979.10489755](https://doi.org/10.1080/00401706.1979.10489755)
- Morris, M. D. (1991). Factorial sampling plans for preliminary computational experiments. _Technometrics_, 33(2), 161–174. [doi:10.2307/1269043](https://doi.org/10.2307/1269043)
- Pedregosa, F., Varoquaux, G., Gramfort, A., Michel, V., Thirion, B., Grisel, O., Blondel, M., Prettenhofer, P., Weiss, R., Dubourg, V., Vanderplas, J., Passos, A., Cournapeau, D., Brucher, M., Perrot, M., & Duchesnay, É. (2011). Scikit-learn: Machine learning in Python. _Journal of Machine Learning Research_, 12, 2825–2830.
- Rasmussen, C. E., & Williams, C. K. I. (2006). _Gaussian Processes for Machine Learning_. MIT Press.
- Romano, Y., Patterson, E., & Candès, E. J. (2019). Conformalized quantile regression. _Advances in Neural Information Processing Systems_, 32, 3543–3553. [arXiv:1905.03222](https://arxiv.org/abs/1905.03222)
- Sobol', I. M. (1967). On the distribution of points in a cube and the approximate evaluation of integrals. _USSR Computational Mathematics and Mathematical Physics_, 7(4), 86–112. [doi:10.1016/0041-5553(67)90144-9](https://doi.org/10.1016/0041-5553%2867%2990144-9)
- Wang, B., & Allison, S. D. (2021). Drought legacies mediated by trait trade-offs in soil microbiomes. _Ecosphere_, 12(6), e03562. [doi:10.1002/ecs2.3562](https://doi.org/10.1002/ecs2.3562)
- Wang, B., & Allison, S. D. (2022). Climate-driven legacies in simulated microbial communities alter litter decomposition rates. _Frontiers in Ecology and Evolution_, 10, 841824. [doi:10.3389/fevo.2022.841824](https://doi.org/10.3389/fevo.2022.841824)

{% bibliography --file 2026-12-12-emulating-dementpy-clarified --cited %}
