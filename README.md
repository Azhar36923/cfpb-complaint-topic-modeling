# Topic Discovery in Consumer Complaints About Checking and Savings Accounts

**DSCI 784 Project Capstone, University of South Dakota**
**Author:** Azharul Islam

This project uses text analytics in R to find the recurring themes in consumer complaints about checking and savings accounts. It analyzes 1,826 written complaints submitted to the Consumer Financial Protection Bureau (CFPB) in July 2026, using word-frequency analysis and a five-topic Latent Dirichlet Allocation (LDA) model.

---

## Key Findings

- **Five recurring themes** emerged from the complaints:

  | Topic | Label | Example complaint |
  |---|---|---|
  | 1 | Purchase and refund disputes | Klarna applied a canceled concert's refund to a different purchase |
  | 2 | Customer service interactions and account problems | A customer tried for weeks to close a U.S. Bank account by phone |
  | 3 | Frozen accounts and withheld funds | Citi held $9,500 after closing a customer's account |
  | 4 | Unauthorized transactions and denied fraud claims | SoFi denied a claim because the customer still had the physical card |
  | 5 | Account terms, fees, and promotional bonuses | Marcus did not pay a promised $1,500 cash bonus |

- **Topic labels come from reading the complaints,** not from word lists alone. For each topic, the five highest-probability complaints were read before a label was chosen.

- **Most complaints mix several themes.** Topic 2 was the dominant topic in 36.31% of complaints, but its average share was only 22.22%, and all five topics averaged close to 20%. In **90.74%** of complaints, no single topic reached 50%. A dominant-topic count is therefore a rough guide, not a clean classification.

---

## Data

**Source:** [CFPB Consumer Complaint Database Narratives Archive](https://www.consumerfinance.gov/foia-requests/foia-electronic-reading-room/cfpb-consumer-complaint-database-narratives-archive/)
**Source file:** `CCDB_Export_20_July_2026.csv` (complaints received July 1 to July 31, 2026; retrieved November 17, 2026)

The raw file (672,036 complaints) is not included in this repository because of its size. To reproduce the analysis:

1. Download the file from the link above.
2. In Excel, filter to:
   - `Product` = **Checking or savings account** (7,963 records)
   - `Sub-product` = **Checking account** or **Savings account** (7,191 records)
3. Save the result as `Checking And Saving Account data.xlsx`.

| Step | Count |
|---|---|
| Complaints in the full CFPB file | 672,036 |
| Checking or savings account product | 7,963 |
| Checking and savings sub-products only | 7,191 |
| Records with a written narrative | 1,827 |
| Final documents after text cleaning | 1,826 |

---

## Methods

**Text preparation** (each full complaint is one document):

| Technique | Reason |
|---|---|
| Lowercase all words | "Bank" and "bank" count as one word |
| Remove punctuation, numbers, symbols and URLs | Keeps the focus on vocabulary |
| Remove stop words, but keep "no," "not" and "nor" | Negation matters: "not authorized" is the opposite of "authorized" |
| Remove XXXX placeholders | CFPB redactions carry no meaning |
| Keep words with two or more letters | Removes stray letters |
| Keep words found in at least five complaints | Rare words cannot form shared topics |

**Document-term matrix:** 1,826 documents × 8,777 words, trimmed to 3,280 words (225,288 word occurrences) for modeling.

**Topic model:** LDA with Gibbs sampling, 5 topics, seed 784, 500 burn-in iterations, 2,000 iterations, thinning of 100. Raw counts are used instead of TF-IDF because LDA is designed for whole-number counts.

---

## Visualizations

| | |
|---|---|
| ![Complaint lengths](Plot/01_complaint_length_histogram.png) | ![Top 20 words](Plot/02_top_20_tokens.png) |
| ![Dominant topic counts](Plot/03_dominant_topic_counts.png) | ![Average topic proportions](Plot/04_average_topic_proportions.png) |

![Top ten words per topic](Plot/05_top_words_per_topic.png)

---

## Repository Structure

```
├── Data Analysis/
│   └── Checking_Savings_Complaint_Analysis.R   Full analysis script
├── Plot/                                        Five charts (PNG)
├── Result/                                      Output tables (CSV)
│   ├── selection_audit.csv                      Record counts at each step
│   ├── preprocessing_counts.csv                 Matrix sizes
│   ├── word_frequencies.csv                     Word and document frequencies
│   ├── topic_summary.csv                        Labels, top words and topic shares
│   ├── representative_complaints.csv            Five strongest complaints per topic
│   ├── document_topic_probabilities.csv         Topic mix for every complaint
│   ├── topic_uncertainty.csv                    Dominant probability and entropy
│   └── ...
└── Report/
    ├── Final_Report.pdf                         Full written report
    └── Project Proposal.pdf                     Original project proposal
```

---

## How to Run

1. Install [R](https://www.r-project.org/) (version 4.5 or later recommended) and, optionally, RStudio.
2. Prepare the data file as described in the **Data** section.
3. Open `Data Analysis/Checking_Savings_Complaint_Analysis.R` and change the two folder paths in **Section 2**:
   ```r
   data_folder    <- "path/to/your/data/folder"
   project_folder <- "path/to/your/project/folder"
   ```
4. Run the whole script. Missing packages (`readxl`, `dplyr`, `quanteda`, `topicmodels`) are installed automatically.
5. The script creates a `plots` folder and a `results` folder inside the project folder.

Because the model uses a fixed seed (784), every run reproduces the same topics and numbers.

---

## Limitations

- The data covers one month of complaints, and about three in four records had no written narrative.
- Complaint narratives are consumers' own accounts and are not verified.
- Five topics was an exploratory choice and was not formally validated against other topic counts.
- Bank names (such as "wells" and "fargo") and leftover redaction words (such as "year") may influence some topics.
- The bag-of-words approach ignores word order.

**Future work:** compare different topic counts and seeds, clean redaction artifacts further, merge bank names into single phrases, and validate topics against a hand-coded sample.

---

## Tools

R · readxl · dplyr · quanteda · topicmodels

## References

- Blei, D. M., Ng, A. Y., & Jordan, M. I. (2003). Latent Dirichlet allocation. *Journal of Machine Learning Research, 3*, 993–1022.
- Benoit, K., et al. (2018). quanteda: An R package for the quantitative analysis of textual data. *Journal of Open Source Software, 3*(30), 774.
- Grün, B., & Hornik, K. (2011). topicmodels: An R package for fitting topic models. *Journal of Statistical Software, 40*(13), 1–30.
- Consumer Financial Protection Bureau. (2026). *Consumer complaint database narratives archive* [Data set].
