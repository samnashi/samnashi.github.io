---
title: Task Complexity Analysis
description: A 100-question math benchmark ranks small language models differently depending on which 100 questions you draw. We resample 100-question subsets from MATH 500 and from the other 4,500 questions of the Hendrycks MATH test set, 20,000 times per sampling strategy, and measure how much the ranking of 11 small (≤7B) open-weight models, scored by an LLM judge, moves. Stratifying by subject and tilting toward higher theoretical difficulty (the levels assigned by the dataset authors) cuts rank entropy by about 7% on both pools, but the gain is uneven across models and no single difficulty tilt is best on both pools.

date: 2026-12-10
future: true
htmlwidgets: true
hidden: true
math: true

# Mermaid diagrams
mermaid:
  enabled: true
  zoomable: true

# must be the exact same name as your blogpost
bibliography: 2026-12-10-task-complexity-analysis.bib

# Add a table of contents to your post.
#   - make sure that TOC names match the actual section names
#     for hyperlinks within the post to work correctly.
#   - please use this format rather than manually creating a markdown table of contents.
toc:
  - name: Key Findings
  - name: Introduction
  - name: Setup
    subsections:
      - name: Question Pools
      - name: Sampling Strategies
      - name: Models and Scoring
      - name: Measuring Ranking Stability
  - name: Results
    subsections:
      - name: Random Subsets Are a Noisy Ranking Instrument
      - name: Tilting Toward Hard Questions Helps on Both Pools
      - name: The Gain Is Uneven Across Models
      - name: No Single Difficulty Tilt Wins Everywhere
  - name: Interpretation
  - name: Recommendations
  - name: Limitations
  - name: Appendix
---

<style>
figcaption {
  color: white !important;
}
</style>

<style>
.info-panel {
  background-color: #e7f3ff;
  border-left: 4px solid #2196F3;
  padding: 15px 20px;
  margin: 20px 0;
  border-radius: 4px;
  color: black !important;

}
.info-panel strong {
  color: #1976d2;
}
</style>

## Key Findings

<div class="info-panel">
<strong>1. A random 100-question subset is a noisy ranking instrument.</strong> Under uniform sampling, mid-table models carry more than 2 bits of rank entropy: each is spread across roughly five of the 11 positions.<br><br>
<strong>2. Copying MATH 500's subject and level mix does not help.</strong> It lands within 2% of uniform sampling on both question pools.<br><br>
<strong>3. Stratifying by subject and tilting toward theoretical Levels 4–5 does help.</strong> Mean rank entropy drops about 7% and rank volatility about 9%, on both pools.<br><br>
<strong>4. The gain is uneven.</strong> The leaders and the lower half of the table get pinned down. The models competing for 3rd to 5th place become <i>harder</i> to separate, because harder questions change who is in that contest.<br><br>
<strong>5. No single difficulty tilt wins everywhere.</strong> On MATH 500 the theoretically <i>easiest</i> tilt is the most stable of all; on the larger pool it is worse than uniform sampling. Strategies based on empirical difficulty flip direction between pools.
</div>

## Introduction

Small language models (1–7B parameters) are attracting sustained interest <d-cite key="belcak2025small"></d-cite>: they are cheap to train, run on-device, and serve as draft models in speculative decoding <d-cite key="chen2023accelerating"></d-cite>. They are usually evaluated on benchmarks built to challenge models orders of magnitude larger.

That mismatch has a practical cost. When a benchmark is too hard for the models being compared, their scores bunch together, and the ordering starts to depend on which questions happened to be included. A model that is third on one 100-question draw can be seventh on the next without any difference in capability. We call this _ranking shakeup_, in the spirit of earlier work showing how sensitive leaderboards are to benchmark details <d-cite key="alzahrani2024benchmarks"></d-cite>.

This post asks a narrow, practical question: **if you can only afford a 100-question math evaluation, how should you choose the 100 questions so that the ranking you report is reproducible?** We go back to the Hendrycks MATH dataset <d-cite key="hendrycks2021measuring"></d-cite>, the source of the widely used MATH 500 subset <d-cite key="lightman2023lets"></d-cite>, and compare ways of drawing 100 questions from it.

Note that we chose sampling strategies that are still easy to interpret, and chosen a priori. 

We did try to come up with another sampling strategy that involves optimization, but that is the topic for another blog post. 

## Setup

The whole experiment in one picture. Everything on the left is done once: `math_eval_harness.py` collects the answers and `answer_checker.py` grades them. Everything on the right is repeated for each of the 2 question pools and 9 sampling strategies, and only ever reads the stored correctness tables: no model is run again.

```mermaid
flowchart LR
    subgraph ONCE["1 · Done once"]
        direction TB
        SRC[("Hendrycks MATH test set<br/>5,000 questions · 7 subjects<br/>Levels 1–5")]
        POOLS[("MATH 500 · 500 questions<br/>Hendrycks' 4500 · the other 4,500")]
        GEN["math_eval_harness.py<br/>11 models answer every question once<br/>temperature 1.0 · ≤ 8,192 tokens<br/>regex extracts the boxed answer"]
        JUDGE["answer_checker.py<br/>judge qwen3-4b-2507 grades each answer<br/>CORRECT or INCORRECT + reason"]
        TAB[("Correctness tables<br/>500 × 11 and 4,500 × 11")]
        SRC --> POOLS --> GEN --> JUDGE --> TAB
    end
    subgraph LOOP["2 · Repeated for 2 pools × 9 strategies"]
        direction TB
        STRAT{"Sampling<br/>strategy"}
        DRAW["Draw 100 questions<br/>20,000 times"]
        RANK["Each draw: accuracy per<br/>model, rank the 11 models"]
        RANKS[("20,000 rankings")]
        MET["Stability metrics<br/>rank entropy · volatility<br/>τ · ρ"]
        STRAT --> DRAW --> RANK --> RANKS --> MET
    end
    ONCE ==> LOOP
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    class SRC,POOLS,TAB,RANKS data
    class GEN,JUDGE,DRAW,RANK step
    class STRAT choice
    class MET good
```

### Question Pools

| Pool | Size | What it is |
| :--- | ---: | :--- |
| **MATH 500** (M500) | 500 | The standard subset of the Hendrycks MATH test set. |
| **Hendrycks' 4500** (H4500) | 4,500 | The other 4,500 questions of that 5,000-question test set. |

Every question carries a subject (7 of them) and a difficulty level from 1 to 5. This post uses two kinds of difficulty, and keeps them apart throughout:

| | Theoretical difficulty | Empirical difficulty |
| :--- | :--- | :--- |
| **What it is** | The level, 1 to 5, assigned by the dataset authors | The share of our 11 models that answered the question correctly |
| **Known before running any model?** | Yes | No: it comes from the judged results |
| **Strategies that use it** | `…_subjlvl` | `…_empdiffic` |

A 100-question subset drawn from MATH 500 is written **M100**; one drawn from Hendrycks' 4500 is written **H100**.

### Sampling Strategies

The main text compares three ways of choosing the 100 questions (always without replacement):

| Strategy | How the 100 questions are chosen |
| :--- | :--- |
| `no_constraints` | Uniformly at random. The baseline. |
| `base_subjlvl` | Same subject × level proportions as MATH 500 ([exact counts](#math-500-composition-scaled-to-100-questions)). |
| `high_subjlvl` | 35 Level-4 and 35 Level-5 questions, split evenly across subjects; the other 30 unconstrained. |

`base_subjlvl` tests whether MATH 500's own composition is what makes a subset well-behaved. `high_subjlvl` tests whether concentrating on theoretically harder questions gives a more reproducible ranking.

How one 100-question subset is put together under each strategy. The `low` and `mid` variants use the same recipe as `high_subjlvl` with different levels.

```mermaid
flowchart TD
    POOL[("Question pool<br/>M500 or H4500")] --> S{"Strategy"}
    S -->|no_constraints| U["Pick 100 uniformly at random"]
    S -->|base_subjlvl| B["Fill 35 subject × level cells<br/>with MATH 500's counts, scaled to 100"]
    S -->|"low / mid / high_subjlvl"| L["Fix two theoretical levels<br/>low: 2 and 3 · mid: 3 and 4 · high: 4 and 5"]
    L --> L2["35 from each fixed level,<br/>5 per subject in each"]
    L2 --> L3["Top up with 30 from<br/>any remaining question"]
    S -.->|"…_empdiffic"| E["Empirical-difficulty bins<br/>(see Appendix)"]
    U --> OUT["100 distinct questions"]
    B --> OUT
    L3 --> OUT
    E -.-> OUT
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    class POOL data
    class U,B,L,L2,L3,E step
    class S choice
    class OUT good
```

Six more strategies (easier and middle tilts of theoretical difficulty, plus four based on empirical difficulty) are defined in the [Appendix](#all-nine-strategies) and summarised in [the last results section](#no-single-difficulty-tilt-wins-everywhere).

### Models and Scoring

We evaluate 11 open-weight models: ten dense models from 1B to 4B parameters, and `granite-4-h-tiny`, a mixture-of-experts model with 7B total and about 1B active parameters.

Each model answers every question in both pools **once**. All resampling is done on these stored responses, so the variation we report comes only from _which questions are selected_, not from re-generating answers.

Scoring takes two scripts. `math_eval_harness.py` sends each question to each model with the [solving prompt](#solving-prompt), stores the full response, and pulls the final answer out of `\boxed{}` with a regex. `answer_checker.py` then re-grades every stored response with an **LLM judge**, `qwen3-4b-2507`, run locally in LM Studio. For each response the judge receives the question, the reference answer, the regex-extracted answer (or `(none extracted)` if there was none), and the full response as context. It must reply with a single JSON object: a `CORRECT` or `INCORRECT` verdict and a reason of at most 20 words. Its rules:

- Judge only the final answer's mathematical value, never the reasoning.
- Accept the same value written differently: `1/2` = `0.5`, `{1, 2}` = `{2, 1}`, unsimplified fractions or radicals.
- Reject a different value, sign, unit or quantity.
- Mark a missing, cut-off or ambiguous final answer `INCORRECT`. No partial credit.

The full prompts are in the [Appendix](#judge-prompts). Because the judge reads the whole response, a correct answer that the model forgot to put in `\boxed{}` can still be credited.

The judge runs at temperature 0 with at most 300 output tokens, so re-grading the same response should give the same verdict. Small models do not always return clean JSON, so `answer_checker.py` reads the reply in up to three steps and flags any verdict that did not come from clean JSON:

```mermaid
flowchart TD
    subgraph IN["Judge input for one stored response"]
        Q["Question"]
        G["Reference<br/>answer"]
        X["Extracted boxed answer<br/>or '(none extracted)'"]
        R["Full response<br/>(context only)"]
    end
    IN --> J["answer_checker.py<br/>judge qwen3-4b-2507 in LM Studio<br/>temperature 0 · ≤ 300 tokens · asked for one JSON object"]
    J --> PARSE["Read the reply, trying in order:<br/>1. the whole reply as JSON<br/>2. a JSON object inside the reply<br/>3. the word INCORRECT, then CORRECT"]
    PARSE -->|"1 or 2 works"| OK["Verdict + reason<br/>parsed_cleanly = True"]
    PARSE -->|"only 3 works"| KW["Verdict from keyword<br/>parsed_cleanly = False"]
    PARSE -->|"nothing works"| UNK["UNKNOWN<br/>parsed_cleanly = False"]
    J -.->|"request fails"| UNK
    OK --> OUT[("_judged.csv per model and pool<br/>verdict · reason · parsed_cleanly · agrees with exact match?")]
    KW --> OUT
    UNK --> OUT
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    class Q,G,X,R,OUT data
    class J step
    class PARSE choice
    class OK good
    class KW,UNK bad
```

Each judged row also records whether the judge agrees with the old exact-match score, so every change in a model's score can be traced back to specific answers. `qwen3-4b-2507` was one of the models in our first, 13-model run; we removed it from the evaluated set so that no model grades its own answers.

We moved to a judge because exact string matching rejects correct answers written in a different but equivalent form, and it does so unevenly across models: in an earlier exact-match pass, `nemotron-research-reasoning-qwen-1.5b` scored near the bottom on MATH 500; under judged scoring it is first on both pools.

The table shows where each model typically lands. It is the mean rank over 20,000 uniformly random 100-question subsets (1 = best).

| Model | Mean rank on H100 | Mean rank on M100 |
| :--- | ---: | ---: |
| `nemotron-research-reasoning-qwen-1.5b` | 1.1 | 1.0 |
| `llama-3.1-nemotron-nano-4b-v1.1` | 1.9 | 2.0 |
| `internvl3_5-2b` | 3.3 | 3.4 |
| `granite-3.3-2b-instruct` | 3.9 | 5.2 |
| `lfm2-1.2b` | 6.1 | 6.1 |
| `smollm3-3b-128k` | 6.3 | 3.8 |
| `granite-4-h-tiny` | 6.7 | 7.0 |
| `qwen2.5-vl-3b-instruct` | 7.4 | 8.3 |
| `granite-3.2-2b-instruct` | 9.0 | 9.1 |
| `llama-3.2-3b-instruct` | 9.3 | 9.3 |
| `gemma-3-1b` | 11.0 | 10.8 |

Most models hold the same place on both pools. The exception is `smollm3-3b-128k`, which is around 4th on M100 and around 6th on H100, a reminder that the two pools are not interchangeable.

<!-- TODO (author):
  1. Add judged accuracy per model on M500 and H4500.
  2. Report how often the judge disagreed with exact match, per model (column judge_agrees_with_rule_based); this is the direct evidence for the nemotron claim above.
  3. Say how UNKNOWN verdicts and parsed_cleanly = False rows were counted, and how many there were.
  4. answer_checker.py line 472: confirm which column was passed as the gold answer for Hendrycks' 4500 (short "answer", or the full worked "solution"). If it was "solution", say so in Models and Scoring and in Limitations.
  5. Confirm that removing qwen3-4b-2507 from the evaluated set was to avoid self-grading. -->

### Measuring Ranking Stability

For each strategy and each pool we draw **20,000** subsets, rank the 11 models by accuracy on each subset, and look at how each model's rank is distributed across the 20,000 draws.

| Metric | What it measures | How to read it |
| :--- | :--- | :--- |
| **Rank entropy** (bits) | Shannon entropy of one model's rank distribution. | 0 = always the same rank. 1 bit ≈ a coin flip between two ranks. Maximum is log₂ 11 ≈ 3.46. |
| **Rank volatility** | Standard deviation of one model's rank. | 0.8 means the rank typically moves a little under one position. |
| **Kendall's τ, Spearman's ρ** | Agreement between the full rankings from two different draws, averaged over 20,000 random pairs of draws. | 1 = identical orderings. |

How the 20,000 rankings for one pool and one strategy turn into the numbers in the results tables:

```mermaid
flowchart LR
    R[("20,000 rankings<br/>one pool, one strategy")]
    R --> H1["Per model: share of draws<br/>at each rank 1 to 11"]
    H1 --> E["Rank entropy<br/>(bits)"]
    H1 --> V["Rank volatility<br/>(std of rank)"]
    E --> ME["Mean entropy<br/>average of 11 models"]
    V --> OV["Overall volatility<br/>average of 11 models"]
    E --> PM["Per-model and<br/>group tables"]
    R --> P["20,000 random pairs<br/>of rankings"]
    P --> TR["Kendall τ and Spearman ρ<br/>for each pair"]
    TR --> MT["Mean τ<br/>mean ρ"]
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    class R data
    class H1,E,V,P,TR step
    class ME,OV,PM,MT good
```

_Mean entropy_ and _overall volatility_ are the averages of the per-model values over all 11 models. Lower entropy and volatility, and higher τ and ρ, mean a more reproducible ranking. Formulas are in the [Appendix](#metric-definitions).

We report **means** for τ and ρ. With 11 models τ can only take 56 distinct values, so medians are heavily quantised and tie across strategies.

## Results

### Random Subsets Are a Noisy Ranking Instrument

Start with the baseline. Under `no_constraints`, two draws of 100 questions agree on the ordering of a random pair of models about 90% of the time on H100 (τ = 0.80) and about 93% on M100 (τ = 0.86). That sounds high, but the disagreement is concentrated in the middle of the table:

- On H100, the four models ranked 5th to 8th each carry **2.2 to 2.6 bits** of rank entropy, which is what you get from being spread across roughly five positions.
- The top two models and the last one barely move.

So the headline order (who is first, who is last) is safe, and the mid-table order is close to arbitrary on a single random draw.

### Tilting Toward Hard Questions Helps on Both Pools

**H100 (drawn from Hendrycks' 4500)**

| Strategy | Mean τ ↑ | Mean ρ ↑ | Mean entropy (bits) ↓ | Overall volatility ↓ |
| :--- | ---: | ---: | ---: | ---: |
| `no_constraints` | 0.802 | 0.909 | 1.554 | 0.842 |
| `base_subjlvl` | 0.808 | 0.913 | 1.525 | 0.823 |
| `high_subjlvl` | **0.826** | **0.924** | **1.446** | **0.766** |

**M100 (drawn from MATH 500)**

| Strategy | Mean τ ↑ | Mean ρ ↑ | Mean entropy (bits) ↓ | Overall volatility ↓ |
| :--- | ---: | ---: | ---: | ---: |
| `no_constraints` | 0.857 | 0.945 | 1.308 | 0.662 |
| `base_subjlvl` | 0.854 | 0.942 | 1.330 | 0.675 |
| `high_subjlvl` | **0.869** | **0.953** | **1.218** | **0.605** |

Three things to take from these tables:

1. **`high_subjlvl` is the most stable of the three on every metric, on both pools.** Relative to uniform sampling it lowers mean entropy by 7.0% (H100) and 6.9% (M100), and overall volatility by 9.0% and 8.6%.
2. **`base_subjlvl` is not a meaningful improvement.** It is 1.9% better than uniform on H100 and 1.7% _worse_ on M100. Reproducing MATH 500's composition is not what makes a subset stable.
3. **M100 looks more stable than H100 across the board, but that is partly mechanical.** Two 100-question draws from a 500-question pool share about 20 questions on average; two draws from 4,500 share about 2. Overlapping draws agree more. The two pools should not be compared on these numbers alone.

The figures below show the most frequent rank of each model under each strategy, with mean τ underneath.

<div class="l-page" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_per_subset_sorted_h100_kt_v1_3configs.png"
  class="img-fluid"
  caption="<b>H100, most frequent ranking per strategy.</b> The top four and bottom four positions are the same under all three strategies. The order of 5th to 7th changes: <code>smollm3-3b-128k</code> is 5th under <i>high_subjlvl</i> and <i>no_constraints</i>, 6th under <i>base_subjlvl</i>."
%}
</div>

<div class="l-page" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_per_subset_sorted_m100_kt_v1_3configs.png"
  class="img-fluid"
  caption="<b>M100, most frequent ranking per strategy.</b> Nine of eleven positions are identical across strategies. <code>granite-4-h-tiny</code> and <code>lfm2-1.2b</code> swap 6th and 7th under <i>high_subjlvl</i>."
%}
</div>

### The Gain Is Uneven Across Models

An average over 11 models hides who benefits. The tables below give rank entropy per model, in bits, with models ordered by their mean rank under uniform sampling. The last column is the change from `no_constraints` to `high_subjlvl`; negative means more stable.

**H100**

| Model | Mean rank | `no_constraints` | `base_subjlvl` | `high_subjlvl` | Change |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `nemotron-research-reasoning-qwen-1.5b` | 1.1 | 0.63 | 0.56 | 0.16 | −0.47 |
| `llama-3.1-nemotron-nano-4b-v1.1` | 1.9 | 0.76 | 0.67 | 0.21 | −0.56 |
| `internvl3_5-2b` | 3.3 | 1.18 | 1.18 | 1.45 | +0.27 |
| `granite-3.3-2b-instruct` | 3.9 | 1.47 | 1.46 | 1.93 | +0.46 |
| `lfm2-1.2b` | 6.1 | 2.24 | 2.23 | 2.23 | −0.01 |
| `smollm3-3b-128k` | 6.3 | 2.60 | 2.54 | 2.42 | −0.18 |
| `granite-4-h-tiny` | 6.7 | 2.45 | 2.43 | 2.31 | −0.13 |
| `qwen2.5-vl-3b-instruct` | 7.4 | 2.34 | 2.32 | 2.01 | −0.33 |
| `granite-3.2-2b-instruct` | 9.0 | 1.84 | 1.80 | 1.62 | −0.22 |
| `llama-3.2-3b-instruct` | 9.3 | 1.57 | 1.59 | 1.46 | −0.11 |
| `gemma-3-1b` | 11.0 | 0.00 | 0.00 | 0.10 | +0.10 |

**M100**

| Model | Mean rank | `no_constraints` | `base_subjlvl` | `high_subjlvl` | Change |
| :--- | ---: | ---: | ---: | ---: | ---: |
| `nemotron-research-reasoning-qwen-1.5b` | 1.0 | 0.00 | 0.00 | 0.00 | 0.00 |
| `llama-3.1-nemotron-nano-4b-v1.1` | 2.0 | 0.09 | 0.09 | 0.01 | −0.08 |
| `internvl3_5-2b` | 3.4 | 1.14 | 1.15 | 1.08 | −0.06 |
| `smollm3-3b-128k` | 3.8 | 1.31 | 1.31 | 1.12 | −0.19 |
| `granite-3.3-2b-instruct` | 5.2 | 1.40 | 1.47 | 1.64 | +0.24 |
| `lfm2-1.2b` | 6.1 | 1.73 | 1.77 | 1.79 | +0.06 |
| `granite-4-h-tiny` | 7.0 | 2.08 | 2.19 | 1.91 | −0.17 |
| `qwen2.5-vl-3b-instruct` | 8.3 | 2.01 | 2.02 | 1.71 | −0.30 |
| `granite-3.2-2b-instruct` | 9.1 | 2.02 | 2.05 | 1.85 | −0.17 |
| `llama-3.2-3b-instruct` | 9.3 | 1.95 | 1.91 | 1.70 | −0.24 |
| `gemma-3-1b` | 10.8 | 0.67 | 0.67 | 0.58 | −0.08 |

Reading the H100 table from top to bottom:

- **The two leaders separate cleanly.** Entropy for 1st and 2nd place falls from 0.63 and 0.76 bits to 0.16 and 0.21. On harder questions `nemotron-research-reasoning-qwen-1.5b` pulls away from `llama-3.1-nemotron-nano-4b-v1.1`, so they stop trading places.
- **3rd and 4th place get noisier.** `internvl3_5-2b` and `granite-3.3-2b-instruct` go from 1.18 and 1.47 bits to 1.45 and 1.93. The reason is visible in the mean ranks: `smollm3-3b-128k` moves up from an average rank of 6.3 to 5.0 on the harder mix and starts competing with them.
- **The lower half gets pinned down.** Every model from 5th to 10th place becomes more stable or stays flat, by up to 0.33 bits.
- **Last place is fixed either way.** `gemma-3-1b` is 11th in nearly every H100 draw under all three strategies.

M100 shows a similar pattern, with the leaders already fixed under every strategy. `granite-3.3-2b-instruct` is again the model that loses the most stability (1.40 to 1.64 bits), while the five models from 7th place down all gain.

A common way to summarise this is to split the table into a stronger and a weaker group. Using the four models that lead on H4500 as the top group:

| Strategy | H100 top 4 | H100 bottom 7 | M100 top 4 | M100 bottom 7 |
| :--- | ---: | ---: | ---: | ---: |
| `no_constraints` | 1.011 | 1.864 | **0.659** | 1.679 |
| `base_subjlvl` | 0.966 | 1.845 | 0.677 | 1.703 |
| `high_subjlvl` | **0.936** | **1.737** | 0.682 | **1.523** |

The bottom seven gain on both pools (6.9% lower entropy on H100, 9.3% on M100). For the top four the picture is mixed: 7.4% lower on H100, 3.6% _higher_ on M100. Group averages like these depend on where the line is drawn, and the top group mixes two near-fixed leaders with two contested positions, so we treat the per-model tables as the primary evidence.

<div class="info-panel">
<strong>Takeaway.</strong> Harder subsets do not make every comparison more reliable. They make the top two and the lower half more reliable, and they move the uncertainty to whichever models sit just behind the leaders.
</div>

What this looks like on individual draws: each column below is one 100-question subset, and lines follow each model from one draw to the next. Five draws out of 20,000 are an illustration, not evidence; the tables above are the evidence.

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid
   path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_no_constraints.png"
   class="img-fluid"
   caption="<b>H100, <i>no_constraints</i>, five draws.</b> First, second and last place never change. Everything between 3rd and 10th does: <code>smollm3-3b-128k</code> (pale blue) appears in 8th, 5th, 5th, 7th and 6th."
%}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid
   path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_high_subjlvl.png"
   class="img-fluid"
   caption="<b>H100, <i>high_subjlvl</i>, five draws.</b> The same three positions are fixed. <code>smollm3-3b-128k</code> now reaches 4th in one draw, which is the extra competition for 3rd to 5th place described above."
%}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid
   path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_no_constraints.png"
   class="img-fluid"
   caption="<b>M100, <i>no_constraints</i>, five draws.</b> First and second are fixed; <code>internvl3_5-2b</code> and <code>smollm3-3b-128k</code> trade 3rd and 4th. In the last draw <code>gemma-3-1b</code> is not last, which never happens in the H100 draws."
%}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid
   path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_high_subjlvl.png"
   class="img-fluid"
   caption="<b>M100, <i>high_subjlvl</i>, five draws.</b> First, second and last are fixed in all five. The 3rd/4th swap between <code>internvl3_5-2b</code> and <code>smollm3-3b-128k</code> is still there."
%}
</div>

### No Single Difficulty Tilt Wins Everywhere

We ran six further strategies to see whether "harder is more stable" is a general rule. `low_subjlvl` and `mid_subjlvl` are built like `high_subjlvl` but force Levels 2–3 and Levels 3–4. The four `empdiffic` strategies stratify on empirical difficulty, the share of our 11 models that answered a question correctly, instead of theoretical difficulty. In those names, `low` means low difficulty (the easiest questions) and `high` means the hardest.

Lower is better in every column; the best value in each column is in bold.

| Strategy | H100 mean entropy | H100 volatility | M100 mean entropy | M100 volatility |
| :--- | ---: | ---: | ---: | ---: |
| `no_constraints` | 1.554 | 0.842 | 1.308 | 0.662 |
| `base_subjlvl` | 1.525 | 0.823 | 1.330 | 0.675 |
| `low_subjlvl` | 1.602 | 0.855 | **1.134** | **0.571** |
| `mid_subjlvl` | 1.491 | 0.784 | 1.200 | 0.593 |
| `high_subjlvl` | 1.446 | 0.766 | 1.218 | 0.605 |
| `base_empdiffic` | 1.536 | 0.826 | 1.344 | 0.678 |
| `low_empdiffic` | **1.444** | 0.753 | 1.568 | 0.830 |
| `mid_empdiffic` | 1.446 | **0.741** | 1.292 | 0.651 |
| `high_empdiffic` | 1.684 | 0.911 | 1.163 | 0.581 |

**On Hendrycks' 4500, theoretical difficulty behaves as expected.** Stability improves steadily from the easy tilt to the hard tilt: `low_subjlvl` is worse than uniform sampling, `mid_subjlvl` is better, `high_subjlvl` is better still.

**On MATH 500 it does not.** All three theoretical-difficulty tilts beat both baselines by 7 to 15%, and the theoretically _easiest_ tilt is the most stable of all nine strategies. What the three have in common is not difficulty but structure: an even split across subjects and a fixed level mix for 70 of the 100 questions. Our design cannot separate the effect of that structure from the effect of the level itself.

**Empirical difficulty is not a dependable lever.** On H100 the easy and middle empirical bins give the lowest volatility of anything we tried (on entropy they tie with `high_subjlvl`), and the hard bins give the highest. On M100 the order is reversed: the hard bins are second best and the easy bins are the worst by a wide margin. The middle bins (`mid_empdiffic`) are the exception and do well on both pools. Even so, we would not build a benchmark on empirical difficulty: the easy and hard variants change sign between two pools from the same dataset, and the whole approach is circular, because the bins are computed from the same models that are then ranked.

Three strategies beat both baselines on both pools: `mid_subjlvl`, `high_subjlvl` and `mid_empdiffic`. Only the first two use theoretical difficulty, so only they can be built before running any model.

## Interpretation

We did not run experiments that isolate a mechanism, so this section is our reading of the per-model tables rather than a tested claim. The diagram summarises that reading; each chain is explained in the paragraphs below it.

```mermaid
flowchart TD
    T["Tilt the subset toward<br/>theoretical Levels 4–5"]
    TOP["<b>Leaders</b><br/>1st and 2nd"]
    MID["<b>Chasing pack</b><br/>3rd to 5th on H100"]
    LOW["<b>Lower half</b><br/>of the table"]
    T --> TOP
    T --> MID
    T --> LOW
    TOP --> T1["Fewer easy questions,<br/>which both leaders solve"] --> T2["More hard questions,<br/>where the stronger one wins"] --> T3["Leaders stop<br/>trading places"]
    MID --> M1["smollm3 does relatively<br/>better on hard questions"] --> M2["Its gap to internvl3_5<br/>and granite-3.3 closes"] --> M3["Closer accuracies,<br/>more rank swaps"]
    LOW --> L1["Fewer easy questions<br/>to get lucky on"] --> L2["Weak models fail<br/>more uniformly"] --> L3["Ranks pinned down"]
    T3 -.-> Z["Overall more stable, but the ranking now<br/>measures performance on hard questions"]
    M3 -.-> Z
    L3 -.-> Z
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    classDef group fill:#ffffff,stroke:#e09b2d,stroke-width:2px,color:#3d2a07
    class T choice
    class TOP,MID,LOW group
    class T1,T2,M1,M2,L1,L2 step
    class T3,L3 good
    class M3 bad
    class Z data
```

**Why the lower half stabilises.** Weak models answer easy questions correctly some of the time. Which easy questions land in a subset then decides the order among models whose true accuracies are close. On Level 4–5 questions those models fail much more uniformly, so there are fewer subset-dependent successes to shuffle them.

**Why the leaders separate.** The reverse holds at the top. Easy questions are answered correctly by both leaders and carry no information about which is better. Hard questions are where the stronger one wins.

**Why 3rd to 5th gets noisier.** A model's rank is relative. `smollm3-3b-128k` does comparatively better on hard questions than on the full mix, which closes its gap to the models ahead of it. A smaller gap means more rank swaps, even though each model's own score is no noisier than before.

The last point matters for how to read every number in this post: **changing the sampling strategy changes what is being measured, not only how precisely.** A tilt toward hard questions gives a more reproducible ranking of performance _on hard questions_. Whether that is the ranking you want is a separate decision.

## Recommendations

The advice as a decision path, followed by the same advice as a table with the reason behind each step.

```mermaid
flowchart TD
    A["Need a 100-question subset<br/>to rank small models on math"] --> B{"MATH 500<br/>only?"}
    B -->|Yes| C["low_subjlvl, mid_subjlvl or high_subjlvl<br/>low_subjlvl was the most stable"]
    B -->|"No, or not sure"| D["high_subjlvl or mid_subjlvl<br/>the only theoretical-difficulty mixes<br/>that beat both baselines on both pools"]
    C --> E{"Must 3rd–5th<br/>be separated?"}
    D --> E
    E -->|Yes| F["Don't rely on a hard tilt alone:<br/>it made 3rd to 5th place less stable"]
    E -->|No| G["Report each model's rank spread<br/>over resamples, not one ordering"]
    F --> G
    A -.->|avoid| X["Uniform draws · MATH 500's own mix<br/>empirical-difficulty bins"]
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    class A data
    class B,E choice
    class C,D,G good
    class F,X bad
```

| If you are… | Do this | Because |
| :--- | :--- | :--- |
| Building a 100-question math subset for small models | Fix the composition: even subject split, and a set number of questions per level. | Uniform draws and MATH 500's own mix were both beaten by a mid or hard theoretical-difficulty tilt on both pools. |
| Choosing a level mix that works on either pool | Use `high_subjlvl` (35 Level-4, 35 Level-5) or `mid_subjlvl`. | The only two theoretical-difficulty strategies that beat both baselines on both pools. |
| Drawing only from MATH 500 | Any of the three theoretical-difficulty tilts; `low_subjlvl` was the most stable. | 7 to 15% lower entropy than the baselines. |
| Trying to separate models just behind the leaders | Do not rely on a hard tilt alone. | It made 3rd to 5th place less stable. |
| Tempted to stratify on empirical difficulty | Don't. | The easy and hard variants reversed between pools, and the approach is circular. |
| Reporting a ranking from any 100-question subset | Report each model's rank spread over resamples, not just one ordering. | Mid-table models moved across four or five positions under every strategy we tried. |

## Limitations

- **One generation per model per question, at temperature 1.0.** Decoding noise is frozen into the stored responses and is not measured here. Real run-to-run variation is larger than what we report.
- **Stability is not validity.** A subset can produce a very reproducible ranking of the wrong thing. We measure reproducibility only.
- **Pool size confounds the M100 and H100 comparison.** Draws from 500 questions overlap far more than draws from 4,500, and stratified draws from small subject × level cells overlap more still. Part of the gain from stratifying on MATH 500 may come from this.
- **Eleven models, all small.** Two models are near-fixed at the top and one at the bottom, so the aggregate metrics are driven by eight models. Results may not carry over to a different model set.
- **Correctness comes from one small judge.** Every score is the verdict of a single 4B-parameter model, `qwen3-4b-2507`. We have not checked its verdicts against human labels, or measured how much the rankings would change with a different judge. Moving from exact match to this judge already reordered the models substantially, so the choice matters.
- **Possible family bias in the judge.** Two of the graded models are built on Qwen models (`nemotron-research-reasoning-qwen-1.5b` and `qwen2.5-vl-3b-instruct`), and the judge is a Qwen model. We removed the judge itself from the evaluated set, but have not tested whether it favours related models.

## Appendix

### Technical Details

- Temperature 1.0, output limit 8,192 tokens, one generation per model per question.
- Answers collected with `math_eval_harness.py`; final answer extracted from `\boxed{}` by regex.
- Correctness assigned by `answer_checker.py`: judge `qwen3-4b-2507` in LM Studio, temperature 0.0, at most 300 output tokens, one JSON verdict and reason per response. Verdicts not parsed from clean JSON are flagged (`parsed_cleanly = False`); unreadable replies are recorded as `UNKNOWN`.
- 20,000 resamples per strategy per pool; rank correlations computed on 20,000 random pairs of resamples.
- Hardware and runtime: 6GB GTX 1060; LM Studio 0.3.23 with its CUDA llama.cpp v1.56.0 runtime; CUDA 12.9; NVIDIA driver 575.57.08.

### Solving Prompt

Used by `math_eval_harness.py` for every candidate model. The user prompt follows SimpleRL-Zoo <d-cite key="zeng2025simplerl"></d-cite>, with one extra line reinforcing the `\boxed{}` marker so that answers can be extracted reliably.

{% raw %}
```
user_prompt_simplerl_zoo = "{}\nPlease reason step by step,
and put your final answer within \\boxed{{}}.
PUT YOUR CORRECT FINAL ANSWER WITHIN \\boxed{{}}!!!"
```
{% endraw %}

The system prompt is:

```
You are a helpful assistant
```

### Judge Prompts

Used by `answer_checker.py`. The judge receives the system prompt below, and a user prompt built from the template, with the `{…}` fields filled in for each response. `candidate_extracted` is the regex-extracted `\boxed{}` answer, or `(none extracted)`. Both are shown exactly as in the script, where a `\` at the end of a line joins it to the next.

{% raw %}
```python
SYSTEM_PROMPT_JUDGE = """You are an exacting, impartial math-answer grader.

You will be given a math question, a gold (known-correct) answer, and a \
candidate answer produced by another model. Decide whether the candidate's \
FINAL answer is mathematically equivalent to the gold answer.

Rules:
1. Judge ONLY the final answer's mathematical value, never the quality, \
style, or validity of the reasoning shown to reach it.
2. Treat differently-formatted answers as equivalent if they represent the \
same value or set, for example: "1/2" = "0.5" = "2/4"; "3" = "3.0"; \
"{1, 2}" = "{2, 1}"; equivalent unsimplified vs. simplified fractions or \
radicals; equivalent expressions written in a different but correct order.
3. Treat answers as NOT equivalent if they differ in value, sign, units, \
or represent a different (even if related) quantity.
4. If the candidate gives no clear final answer (empty, cut off, off-topic, \
or genuinely ambiguous about which value is final), the verdict is \
"INCORRECT".
5. This is binary grading: never give partial credit.
6. Respond with ONLY one JSON object and nothing else -- no markdown \
fences, no preamble, no explanation outside the JSON:
{"verdict": "CORRECT" or "INCORRECT", "reason": "<one short sentence, \
at most 20 words, stating the specific reason for the verdict>"}
"""

USER_PROMPT_JUDGE_TEMPLATE = """Question:
{question}

Gold answer: {gold_answer}

Candidate's extracted final answer: {candidate_extracted}

Candidate's full response (context only -- do not grade this reasoning, \
only whether its final answer matches the gold answer):
{candidate_full_response}
"""
```
{% endraw %}

### All Nine Strategies

| Strategy | Difficulty used | How the 100 questions are chosen |
| :--- | :--- | :--- |
| `no_constraints` | none | Uniformly at random. |
| `base_subjlvl` | theoretical | Same subject × level proportions as MATH 500. |
| `low_subjlvl` | theoretical | 35 Level-2 and 35 Level-3, even subject split; 30 unconstrained. |
| `mid_subjlvl` | theoretical | 35 Level-3 and 35 Level-4, even subject split; 30 unconstrained. |
| `high_subjlvl` | theoretical | 35 Level-4 and 35 Level-5, even subject split; 30 unconstrained. |
| `base_empdiffic` | empirical | 25 questions from each of four empirical-difficulty bins. |
| `low_empdiffic` | empirical | 35 from the easiest bin, 35 from the second-easiest; 30 unconstrained. |
| `mid_empdiffic` | empirical | 35 from each of the two middle bins; 30 unconstrained. |
| `high_empdiffic` | empirical | 35 from the second-hardest bin, 35 from the hardest; 30 unconstrained. |

**Empirical difficulty** of a question is the share of the 11 models that answered it correctly under judged scoring. The four bins are the quartiles of that share on MATH 500, and the same cut-offs are applied to Hendrycks' 4500.

```mermaid
flowchart TD
    T[("Judged correctness tables<br/>question × 11 models")] --> D["Empirical difficulty of each question<br/>= share of the 11 models that solved it"]
    D --> Q["Quartile cut-offs<br/>computed on MATH 500"]
    Q --> BINS["Same cut-offs applied to both pools<br/>bin 1 easiest … bin 4 hardest"]
    BINS --> S{"Strategy"}
    S -->|base_empdiffic| B["25 from each bin"]
    S -->|low_empdiffic| L["35 from bin 1 + 35 from bin 2<br/>+ 30 from anywhere"]
    S -->|mid_empdiffic| M["35 from bin 2 + 35 from bin 3<br/>+ 30 from anywhere"]
    S -->|high_empdiffic| H["35 from bin 3 + 35 from bin 4<br/>+ 30 from anywhere"]
    D -.- C["Circular: the bins come from<br/>the same models that are ranked"]
    classDef data fill:#e7f3ff,stroke:#2196F3,color:#0d2b45
    classDef step fill:#f4f4f5,stroke:#71717a,color:#18181b
    classDef choice fill:#fff4e0,stroke:#e09b2d,color:#3d2a07
    classDef good fill:#e8f5e9,stroke:#43a047,color:#12321a
    classDef bad fill:#fdecea,stroke:#d9534f,color:#4a1210
    class T data
    class D,Q,BINS,B,L,M,H step
    class S choice
    class C bad
```

{% include figure.liquid path="assets/img/posts/task-complexity-analysis/emp_diff_hist.png"
   class="img-fluid"
   caption="Distribution of empirical difficulty (share of models answering correctly) in MATH 500 and Hendrycks' 4500."
%}

**Bottom-seven and top-four entropy for all nine strategies**, using the same grouping as in the main text:

| Strategy | H100 top 4 | H100 bottom 7 | M100 top 4 | M100 bottom 7 |
| :--- | ---: | ---: | ---: | ---: |
| `no_constraints` | 1.011 | 1.864 | 0.659 | 1.679 |
| `base_subjlvl` | 0.966 | 1.845 | 0.677 | 1.703 |
| `low_subjlvl` | 1.221 | 1.820 | **0.536** | **1.476** |
| `mid_subjlvl` | 1.033 | 1.752 | 0.640 | 1.521 |
| `high_subjlvl` | **0.936** | 1.737 | 0.682 | 1.523 |
| `base_empdiffic` | 1.012 | 1.836 | 0.693 | 1.716 |
| `low_empdiffic` | 1.020 | 1.686 | 0.856 | 1.974 |
| `mid_empdiffic` | 1.073 | **1.659** | 0.673 | 1.645 |
| `high_empdiffic` | 1.381 | 1.857 | 0.578 | 1.498 |

### Five-Draw Figures for the Remaining Strategies

Each figure shows five of the 20,000 draws for one strategy. They are illustrations of what a ranking looks like from draw to draw, not a basis for comparing strategies. Across all of them: `nemotron-research-reasoning-qwen-1.5b` is first in every M100 draw shown, `gemma-3-1b` is last in every H100 draw shown, and the movement is in between.

**H100, theoretical-difficulty strategies**

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_base_subjlvl.png" class="img-fluid"
   caption="<b>H100, <i>base_subjlvl</i>.</b> The top two and last place are fixed; 3rd and 4th are the same two models in all five draws." %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_mid_subjlvl.png" class="img-fluid"
   caption="<b>H100, <i>mid_subjlvl</i>.</b> One of the few cases where first place changes hands: <code>llama-3.1-nemotron-nano-4b-v1.1</code> (pink) is first in the 3rd and 4th draws." %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_low_subjlvl.png" class="img-fluid"
   caption="<b>H100, <i>low_subjlvl</i>.</b> The least stable theoretical-difficulty strategy on this pool. <code>smollm3-3b-128k</code> ranges from 4th to 8th." %}
</div>

**H100, empirical-difficulty strategies**

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_base_empdiffic.png" class="img-fluid"
   caption="<b>H100, <i>base_empdiffic</i>.</b>" %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_low_empdiffic.png" class="img-fluid"
   caption="<b>H100, <i>low_empdiffic</i></b> (easiest bins)." %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_mid_empdiffic.png" class="img-fluid"
   caption="<b>H100, <i>mid_empdiffic</i>.</b> Lowest overall volatility on this pool, although first place changes hands in the 3rd draw." %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_h100_high_empdiffic.png" class="img-fluid"
   caption="<b>H100, <i>high_empdiffic</i></b> (hardest bins). Highest volatility on this pool; even the top three reshuffle." %}
</div>

**M100, theoretical-difficulty strategies**

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_base_subjlvl.png" class="img-fluid"
   caption="<b>M100, <i>base_subjlvl</i>.</b>" %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_mid_subjlvl.png" class="img-fluid"
   caption="<b>M100, <i>mid_subjlvl</i>.</b>" %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_low_subjlvl.png" class="img-fluid"
   caption="<b>M100, <i>low_subjlvl</i>.</b> The most stable strategy on this pool. The top five and bottom two positions are identical in all five draws." %}
</div>

**M100, empirical-difficulty strategies**

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_base_empdiffic.png" class="img-fluid"
   caption="<b>M100, <i>base_empdiffic</i>.</b>" %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_low_empdiffic.png" class="img-fluid"
   caption="<b>M100, <i>low_empdiffic</i></b> (easiest bins). The least stable strategy on this pool; two different models finish last across the five draws." %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_mid_empdiffic.png" class="img-fluid"
   caption="<b>M100, <i>mid_empdiffic</i>.</b>" %}
</div>

<div class="l-screen" style="max-width: 3000px;">
{% include figure.liquid path="assets/img/posts/task-complexity-analysis/ranking_shifts_m100_high_empdiffic.png" class="img-fluid"
   caption="<b>M100, <i>high_empdiffic</i></b> (hardest bins). Second most stable on this pool; the top four are identical in all five draws." %}
</div>

### Question Length

{% include figure.liquid
   path="assets/img/posts/task-complexity-analysis/emp_diff_vs_question_length_lineplot_errorbar_ci.png"
   class="img-fluid"
   caption="Share of models answering correctly against question length, for both pools. Questions that fewer models solve tend to be longer, so question length is a cheap signal of difficulty that needs neither model runs nor author labels, and could be used alongside theoretical difficulty."
%}

### Metric Definitions

Let $r_{i,m}$ be the rank of model $m$ on resample $i$, with $N = 20{,}000$ resamples and $M = 11$ models.

**Rank entropy.** With $p_m(r)$ the fraction of resamples in which model $m$ has rank $r$:

$$H_m = -\sum_{r=1}^{M} p_m(r) \log_2 p_m(r)$$

_Mean entropy_ is the average of $H_m$ over the $M$ models.

**Rank volatility.** The standard deviation of a model's rank:

$$\sigma_m = \sqrt{\frac{1}{N}\sum_{i=1}^{N}(r_{i,m} - \bar{r}_m)^2}, \qquad \bar{r}_m = \frac{1}{N}\sum_{i=1}^{N} r_{i,m}$$

_Overall volatility_ is the average of $\sigma_m$ over the $M$ models.

**Kendall's τ.** For two rankings of the same $M$ models, with $n_c$ concordant and $n_d$ discordant pairs:

$$\tau = \frac{n_c - n_d}{\binom{M}{2}}$$

The share of model pairs on which the two rankings disagree (the normalised Kendall distance) is $(1 - \tau)/2$.

**Spearman's ρ.** With $d_m$ the difference between the two ranks of model $m$:

$$\rho = 1 - \frac{6\sum_m d_m^2}{M(M^2-1)}$$

### MATH 500 Composition Scaled to 100 Questions

The subject × level counts used by `base_subjlvl`:

```
    constraints_base_subjlvl = [
        {'subject': 'Intermediate Algebra', 'level': 5, 'count': 7},
        {'subject': 'Algebra', 'level': 4, 'count': 6},
        {'subject': 'Algebra', 'level': 5, 'count': 6},
        {'subject': 'Algebra', 'level': 3, 'count': 5},
        {'subject': 'Intermediate Algebra', 'level': 4, 'count': 5},
        {'subject': 'Algebra', 'level': 2, 'count': 4},
        {'subject': 'Prealgebra', 'level': 4, 'count': 4},
        {'subject': 'Number Theory', 'level': 4, 'count': 4},
        {'subject': 'Intermediate Algebra', 'level': 3, 'count': 4},
        {'subject': 'Prealgebra', 'level': 5, 'count': 4},
        {'subject': 'Prealgebra', 'level': 2, 'count': 4},
        {'subject': 'Prealgebra', 'level': 3, 'count': 3},
        {'subject': 'Algebra', 'level': 1, 'count': 3},
        {'subject': 'Number Theory', 'level': 3, 'count': 3},
        {'subject': 'Precalculus', 'level': 3, 'count': 3},
        {'subject': 'Precalculus', 'level': 2, 'count': 3},
        {'subject': 'Counting & Probability', 'level': 4, 'count': 3},
        {'subject': 'Geometry', 'level': 5, 'count': 3},
        {'subject': 'Precalculus', 'level': 4, 'count': 3},
        {'subject': 'Intermediate Algebra', 'level': 2, 'count': 2},
        {'subject': 'Number Theory', 'level': 5, 'count': 2},
        {'subject': 'Precalculus', 'level': 5, 'count': 2},
        {'subject': 'Counting & Probability', 'level': 5, 'count': 2},
        {'subject': 'Geometry', 'level': 4, 'count': 2},
        {'subject': 'Number Theory', 'level': 2, 'count': 2},
        {'subject': 'Geometry', 'level': 2, 'count': 1},
        {'subject': 'Geometry', 'level': 3, 'count': 2},
        {'subject': 'Prealgebra', 'level': 1, 'count': 1},
        {'subject': 'Counting & Probability', 'level': 2, 'count': 1},
        {'subject': 'Intermediate Algebra', 'level': 1, 'count': 1},
        {'subject': 'Number Theory', 'level': 1, 'count': 1},
        {'subject': 'Counting & Probability', 'level': 3, 'count': 1},
        {'subject': 'Precalculus', 'level': 1, 'count': 1},
        {'subject': 'Geometry', 'level': 1, 'count': 1},
        {'subject': 'Counting & Probability', 'level': 1, 'count': 1}
    ]
```