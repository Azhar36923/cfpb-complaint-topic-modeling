# ============================================================
# DSCI 784 Project Capstone
# Topic Discovery in Consumer Complaints About Checking and
# Savings Accounts
#
# Author: Azharul Islam, University of South Dakota
#
# Data source:
#   CFPB Consumer Complaint Database Narratives Archive
#   Source file: CCDB_Export_20_July_2026.csv
#   Complaints received July 1 to July 31, 2026
#
# Selection done in Excel before this script:
#   Product     = "Checking or savings account"           (7,963)
#   Sub-product = "Checking account" or "Savings account" (7,191)
#   Saved as "Checking And Saving Account data.xlsx"
#
# Outputs (created automatically):
#   <project folder>/plots    all charts as PNG files
#   <project folder>/results  tables (CSV), model files (RDS),
#                             results summary and session info
#
# The model uses a fixed seed (784), so every run gives the
# same topics and numbers.
# ============================================================


# 1 Install and load packages ####
packages <- c("readxl", "dplyr", "quanteda", "topicmodels")

missing_packages <- packages[
  !vapply(packages, requireNamespace, logical(1), quietly = TRUE)
]

if (length(missing_packages) > 0) {
  install.packages(missing_packages, repos = "https://cloud.r-project.org")
}

library(readxl)
library(dplyr)
library(quanteda)
library(topicmodels)


# 2 Set file locations and output folders ####
## 2.1 Input data ####
data_folder <- "D:/Semester 5/Project Capstone/Project/Final data set"

data_file <- file.path(
  data_folder,
  "Checking And Saving Account data.xlsx"
)

if (!file.exists(data_file)) {
  print(list.files(data_folder, full.names = TRUE))
  stop("Data file not found. Check the folder and Excel file name.")
}

## 2.2 Output folders: one for plots, one for results ####
project_folder <- "D:/Semester 5/Project Capstone/Project/Project Capstone"

plot_folder    <- file.path(project_folder, "plots")
results_folder <- file.path(project_folder, "results")

dir.create(plot_folder,    recursive = TRUE, showWarnings = FALSE)
dir.create(results_folder, recursive = TRUE, showWarnings = FALSE)


# 3 Import and inspect the data ####
## 3.1 Import every column as text to protect IDs and ZIP codes ####
complaints_raw <- read_excel(
  data_file,
  sheet = 1,
  col_types = "text"
)

cat("\nOriginal data dimensions:\n")
print(dim(complaints_raw))

cat("\nColumn names:\n")
print(names(complaints_raw))

cat("\nData structure:\n")
str(complaints_raw)

cat("\nFirst three records:\n")
print(head(complaints_raw, 3))

## 3.2 Confirm the required columns exist ####
required_columns <- c(
  "Complaint ID",
  "Product",
  "Sub-product",
  "Consumer complaint narrative",
  "Company",
  "Issue"
)

if (!all(required_columns %in% names(complaints_raw))) {
  stop("Required columns are missing. Check the column names.")
}


# 4 Check missing values, products and sub-products ####
## 4.1 Count NA values and blank strings in every column ####
missing_counts <- data.frame(
  column = names(complaints_raw),
  missing_or_blank = vapply(
    complaints_raw,
    function(x) sum(is.na(x) | trimws(x) == ""),
    numeric(1)
  ),
  row.names = NULL
)

cat("\nMissing values by column:\n")
print(missing_counts)

## 4.2 Product and sub-product categories ####
# The sub-product counts document the Excel selection step
cat("\nProduct categories:\n")
print(
  complaints_raw %>%
    count(Product, sort = TRUE, name = "records")
)

cat("\nSub-product categories:\n")
print(
  complaints_raw %>%
    count(`Sub-product`, sort = TRUE, name = "records")
)


# 5 Keep banking complaints that contain text ####
## 5.1 Trim spaces from every narrative ####
complaints_checked <- complaints_raw %>%
  mutate(
    narrative = trimws(
      coalesce(`Consumer complaint narrative`, "")
    )
  )

banking_text <- complaints_checked %>%
  filter(
    Product == "Checking or savings account",
    nzchar(narrative)
  )

cat("\nBanking records containing text:\n")
print(nrow(banking_text))

cat("\nRepeated complaint IDs among these records:\n")
print(sum(duplicated(banking_text$`Complaint ID`)))

cat("\nRepeated narratives after trimming spaces:\n")
print(sum(duplicated(banking_text$narrative)))

## 5.2 Remove repeated IDs first, then repeated exact narratives ####
banking_clean <- banking_text %>%
  distinct(`Complaint ID`, .keep_all = TRUE) %>%
  distinct(narrative, .keep_all = TRUE) %>%
  transmute(
    document_id  = paste0("complaint_", `Complaint ID`),
    complaint_id = `Complaint ID`,
    product      = Product,
    company      = Company,
    issue        = Issue,
    text         = narrative
  )

if (anyNA(banking_clean$complaint_id) ||
    any(trimws(banking_clean$complaint_id) == "")) {
  stop("Missing complaint IDs found.")
}

if (nrow(banking_clean) < 30) {
  stop("Fewer than 30 documents remain.")
}

cat("\nDocuments retained after cleaning:\n")
print(nrow(banking_clean))


# 6 Examine document lengths and examples ####
## 6.1 Approximate word counts based on spaces ####
banking_clean$word_count <- lengths(
  strsplit(banking_clean$text, "\\s+")
)

cat("\nDocument length summary in words:\n")
print(summary(banking_clean$word_count))

## 6.2 Display three complete complaints ####
for (i in seq_len(min(3L, nrow(banking_clean)))) {
  cat("\nDocument:", banking_clean$document_id[i], "\n")
  cat(banking_clean$text[i], "\n")
}


# 7 Create a corpus and tokenize the text ####
## 7.1 One complete complaint equals one document ####
banking_corpus <- corpus(
  banking_clean,
  text_field  = "text",
  docid_field = "document_id"
)

banking_tokens <- tokens(
  banking_corpus,
  remove_punct   = TRUE,
  remove_numbers = TRUE,
  remove_symbols = TRUE,
  remove_url     = TRUE,
  split_hyphens  = TRUE
)

banking_tokens <- tokens_tolower(banking_tokens)

## 7.2 Remove stop words but keep negation ####
# Words such as "not" change meaning in complaints
stop_words <- setdiff(
  stopwords("en"),
  c("no", "not", "nor")
)

banking_tokens <- tokens_remove(
  banking_tokens,
  pattern = stop_words
)

## 7.3 Remove redaction placeholders such as XXXX ####
banking_tokens <- tokens_remove(
  banking_tokens,
  pattern = "^x+$",
  valuetype = "regex"
)

## 7.4 Keep alphabetic tokens with at least two letters ####
banking_tokens <- tokens_select(
  banking_tokens,
  pattern = "^[a-z]{2,}$",
  valuetype = "regex",
  selection = "keep"
)

cat("\nFirst document's cleaned tokens:\n")
print(head(as.list(banking_tokens)[[1]], 50))


# 8 Build the document-term matrix ####
# Rows = documents, columns = unique tokens, cells = counts
dfm_initial <- dfm(banking_tokens)

empty_after_cleaning <- sum(ntoken(dfm_initial) == 0)

## 8.1 Remove documents with no remaining tokens ####
dfm_clean <- dfm_initial[ntoken(dfm_initial) > 0, ]

## 8.2 Keep tokens that appear in at least 5 documents ####
dfm_model <- dfm_trim(
  dfm_clean,
  min_docfreq  = 5,
  docfreq_type = "count"
)

empty_after_filtering <- sum(ntoken(dfm_model) == 0)

dfm_model <- dfm_model[ntoken(dfm_model) > 0, ]

if (ndoc(dfm_model) < 30 || nfeat(dfm_model) < 5) {
  stop("Too few documents or token features remain.")
}

## 8.3 Align the complaints with the final matrix rows ####
banking_model <- banking_clean[
  match(docnames(dfm_model), banking_clean$document_id),
]

stopifnot(
  identical(banking_model$document_id, docnames(dfm_model))
)


# 9 Preprocessing counts ####
preprocessing_counts <- data.frame(
  measure = c(
    "Original Excel rows",
    "Original Excel columns",
    "Banking rows containing text",
    "Documents after duplicate removal",
    "Empty documents after token cleaning",
    "Clean matrix document rows",
    "Clean matrix token columns",
    "Empty documents after frequency filtering",
    "Final modeling matrix document rows",
    "Final modeling matrix token columns",
    "Final modeling matrix total token occurrences"
  ),
  value = c(
    nrow(complaints_raw),
    ncol(complaints_raw),
    nrow(banking_text),
    nrow(banking_clean),
    empty_after_cleaning,
    ndoc(dfm_clean),
    nfeat(dfm_clean),
    empty_after_filtering,
    ndoc(dfm_model),
    nfeat(dfm_model),
    sum(ntoken(dfm_model))
  )
)

cat("\nPreprocessing counts:\n")
print(preprocessing_counts, row.names = FALSE)


# 10 Analyze word frequencies ####
## 10.1 Use the cleaned matrix before rare-token filtering ####
frequency_vector <- sort(
  colSums(dfm_clean),
  decreasing = TRUE
)

word_frequencies <- data.frame(
  token = names(frequency_vector),
  frequency = as.numeric(frequency_vector),
  documents_containing_token = as.numeric(
    docfreq(dfm_clean)[names(frequency_vector)]
  ),
  row.names = NULL
)

cat("\nThirty most frequent tokens:\n")
print(head(word_frequencies, 30), row.names = FALSE)

## 10.2 Small preview: 5 documents and 10 frequent tokens ####
matrix_preview <- as.matrix(
  dfm_clean[
    seq_len(min(5L, ndoc(dfm_clean))),
    head(word_frequencies$token, 10)
  ]
)

cat("\nDocument-term matrix preview:\n")
print(matrix_preview)


# 11 Fit the LDA topic model ####
# LDA uses raw integer counts, so TF-IDF is not applied
lda_dtm <- convert(dfm_model, to = "topicmodels")

# Five topics is an exploratory choice, not a validated optimum
number_of_topics <- 5L

lda_model <- LDA(
  lda_dtm,
  k = number_of_topics,
  method = "Gibbs",
  control = list(
    seed   = 784,
    burnin = 500,
    iter   = 2000,
    thin   = 100
  )
)


# 12 Words that describe each topic ####
## 12.1 Top 12 words per topic ####
top_terms <- terms(lda_model, 12)

topic_terms <- data.frame(
  topic = seq_len(number_of_topics),
  top_words = vapply(
    seq_len(number_of_topics),
    function(i) paste(top_terms[, i], collapse = ", "),
    character(1)
  )
)

cat("\nTop words for each topic:\n")
print(topic_terms, row.names = FALSE)

## 12.2 Topic labels ####
# Assigned after reading the five highest-probability complaints
# for each topic (Section 14), not from the word lists alone
topic_labels <- c(
  "Purchase and refund disputes",
  "Customer service interactions and account problems",
  "Frozen accounts and withheld funds",
  "Unauthorized transactions and denied fraud claims",
  "Account terms, fees, and promotional bonuses"
)


# 13 Topics within documents ####
## 13.1 Every document has a mixture of topic probabilities ####
topic_probabilities <- posterior(lda_model)$topics

stopifnot(
  identical(rownames(topic_probabilities), banking_model$document_id)
)

document_topics <- banking_model %>%
  mutate(
    dominant_topic = max.col(topic_probabilities, ties.method = "first"),
    dominant_topic_probability = apply(topic_probabilities, 1, max)
  )

## 13.2 Documents by highest-probability topic ####
topic_counts <- document_topics %>%
  count(dominant_topic, name = "documents") %>%
  mutate(percentage = round(100 * documents / sum(documents), 2))

cat("\nDocument counts by dominant topic:\n")
print(topic_counts)

## 13.3 Average topic proportions keep the mixed-topic structure ####
average_topic_shares <- data.frame(
  topic = seq_len(number_of_topics),
  average_percentage = round(100 * colMeans(topic_probabilities), 2)
)

cat("\nAverage topic proportions across documents:\n")
print(average_topic_shares, row.names = FALSE)


# 14 Read representative complaints for each topic ####
## 14.1 Print the 2 highest-probability documents per topic ####
for (topic_number in seq_len(number_of_topics)) {

  selected_rows <- head(
    order(topic_probabilities[, topic_number], decreasing = TRUE),
    2
  )

  cat("\n========================================\n")
  cat("TOPIC", topic_number, "-", topic_labels[topic_number], "\n")
  cat("Top words:", topic_terms$top_words[topic_number], "\n")

  for (j in selected_rows) {
    cat("\nDocument:", banking_model$document_id[j], "\n")
    cat(
      "Topic probability:",
      round(topic_probabilities[j, topic_number], 3),
      "\n"
    )
    cat(banking_model$text[j], "\n")
  }
}


# 15 Audit and summary tables ####
## 15.1 Internal consistency checks ####
stopifnot(
  ndoc(dfm_model) == nrow(banking_model),
  nrow(topic_probabilities) == nrow(banking_model),
  all(abs(rowSums(topic_probabilities) - 1) < 1e-6),
  sum(topic_counts$documents) == nrow(banking_model),
  all(ntoken(dfm_model) > 0)
)

## 15.2 Selection audit ####
selection_audit <- data.frame(
  measure = c(
    "Imported spreadsheet records",
    "Checking or savings account records",
    "Checking account sub-product records",
    "Savings account sub-product records",
    "Selected product records missing narrative",
    "Selected product records with narrative",
    "Repeated IDs among narratives",
    "Repeated trimmed narratives",
    "Narratives after duplicate removal",
    "Empty documents after preprocessing",
    "Final model documents",
    "Final model token features"
  ),
  value = c(
    nrow(complaints_raw),
    sum(complaints_checked$Product == "Checking or savings account",
        na.rm = TRUE),
    sum(complaints_checked$`Sub-product` == "Checking account",
        na.rm = TRUE),
    sum(complaints_checked$`Sub-product` == "Savings account",
        na.rm = TRUE),
    sum(complaints_checked$Product == "Checking or savings account" &
          !nzchar(complaints_checked$narrative), na.rm = TRUE),
    nrow(banking_text),
    sum(duplicated(banking_text$`Complaint ID`)),
    sum(duplicated(banking_text$narrative)),
    nrow(banking_clean),
    empty_after_cleaning,
    ndoc(dfm_model),
    nfeat(dfm_model)
  )
)

## 15.3 Narrative length summary ####
length_summary <- data.frame(
  measure = c("Documents", "Minimum", "First quartile", "Median",
              "Mean", "Third quartile", "Maximum", "Standard deviation"),
  value = c(
    nrow(banking_clean),
    min(banking_clean$word_count),
    unname(quantile(banking_clean$word_count, 0.25)),
    median(banking_clean$word_count),
    mean(banking_clean$word_count),
    unname(quantile(banking_clean$word_count, 0.75)),
    max(banking_clean$word_count),
    sd(banking_clean$word_count)
  )
)

## 15.4 Topic summary, including topics that are never dominant ####
all_topic_counts <- data.frame(
  topic = seq_len(number_of_topics),
  documents = as.integer(table(factor(
    document_topics$dominant_topic,
    levels = seq_len(number_of_topics)
  )))
)
all_topic_counts$percentage <- 100 * all_topic_counts$documents /
  nrow(document_topics)

topic_summary <- merge(topic_terms, all_topic_counts,
                       by = "topic", sort = TRUE)
topic_summary <- merge(topic_summary, average_topic_shares,
                       by = "topic", sort = TRUE)
topic_summary$label <- topic_labels[topic_summary$topic]
topic_summary <- topic_summary[, c("topic", "label", "top_words",
                                   "documents", "percentage",
                                   "average_percentage")]

## 15.5 Five representative complaints per topic ####
# These examples support interpretation, not estimates of prevalence
representative_complaints <- do.call(rbind, lapply(
  seq_len(number_of_topics), function(k) {
    index <- head(order(topic_probabilities[, k], decreasing = TRUE), 5)
    data.frame(
      topic = k,
      label = topic_labels[k],
      rank_within_topic = seq_along(index),
      topic_probability = topic_probabilities[index, k],
      document_id = banking_model$document_id[index],
      company = banking_model$company[index],
      issue = banking_model$issue[index],
      text = banking_model$text[index],
      row.names = NULL
    )
  }
))

## 15.6 Topic uncertainty for every document ####
# The highest-probability topic is only a summary
topic_uncertainty <- data.frame(
  document_id = banking_model$document_id,
  dominant_topic = document_topics$dominant_topic,
  dominant_probability = document_topics$dominant_topic_probability,
  normalized_entropy = apply(topic_probabilities, 1, function(p) {
    positive <- p[p > 0]
    -sum(positive * log(positive)) / log(number_of_topics)
  })
)

## 15.7 Documents removed because they became empty ####
excluded_empty_documents <- data.frame(
  document_id = docnames(dfm_initial)[ntoken(dfm_initial) == 0],
  row.names = NULL
)

## 15.8 Date audit ####
# Dates imported as text may be Excel serial numbers.
# Dates are audited only and do not enter the text model.
parse_complaint_date <- function(x) {
  x <- trimws(x)
  answer <- as.Date(rep(NA_character_, length(x)))
  serial <- !is.na(x) & grepl("^[0-9]{5}(\\.[0-9]+)?$", x)
  answer[serial] <- as.Date(as.numeric(x[serial]), origin = "1899-12-30")
  for (fmt in c("%m/%d/%Y", "%Y-%m-%d", "%m/%d/%Y %H:%M:%S")) {
    index <- which(!serial & is.na(answer) & !is.na(x) & nzchar(x))
    answer[index] <- as.Date(x[index], format = fmt)
  }
  answer
}

if ("Date received" %in% names(complaints_raw)) {
  received_dates <- parse_complaint_date(complaints_raw$`Date received`)
  date_audit <- data.frame(
    measure = c("Earliest received date",
                "Latest received date",
                "Unparsed dates"),
    value = c(
      if (all(is.na(received_dates))) NA_character_
      else as.character(min(received_dates, na.rm = TRUE)),
      if (all(is.na(received_dates))) NA_character_
      else as.character(max(received_dates, na.rm = TRUE)),
      as.character(sum(is.na(received_dates)))
    )
  )
} else {
  date_audit <- data.frame(measure = "Date received column",
                           value = "Not available")
}


# 16 Save results ####
## 16.1 Tables and cleaned data as CSV files ####
tables_to_save <- list(
  banking_complaints_cleaned       = banking_clean,
  banking_complaints_used_in_model = banking_model,
  preprocessing_counts             = preprocessing_counts,
  selection_audit                  = selection_audit,
  missing_values                   = missing_counts,
  date_audit                       = date_audit,
  narrative_length_summary         = length_summary,
  word_frequencies                 = word_frequencies,
  topic_top_words                  = topic_terms,
  topic_summary                    = topic_summary,
  document_topics                  = document_topics,
  dominant_topic_counts            = topic_counts,
  average_topic_shares             = average_topic_shares,
  document_topic_probabilities     = data.frame(
    document_id = rownames(topic_probabilities),
    topic_probabilities,
    row.names = NULL
  ),
  representative_complaints        = representative_complaints,
  topic_uncertainty                = topic_uncertainty,
  excluded_empty_documents         = excluded_empty_documents
)

for (table_name in names(tables_to_save)) {
  write.csv(
    tables_to_save[[table_name]],
    file = file.path(results_folder, paste0(table_name, ".csv")),
    row.names = FALSE,
    fileEncoding = "UTF-8",
    na = ""
  )
}

## 16.2 Matrix, fitted model and session information ####
saveRDS(dfm_model, file.path(results_folder, "document_term_matrix.rds"))
saveRDS(lda_model, file.path(results_folder, "lda_model.rds"))

capture.output(
  sessionInfo(),
  file = file.path(results_folder, "session_info.txt")
)


# 17 Create and save plots ####
# Each chart uses its own color
color_tokens    <- "#2E86AB"   # blue
color_counts    <- "#1B998B"   # teal
color_shares    <- "#F18F01"   # orange
color_lengths   <- "#8E7CC3"   # purple
color_median    <- "#C73E1D"   # dark red
topic_colors    <- c("#2E86AB", "#1B998B", "#F18F01", "#C73E1D", "#6A4C93")

## 17.1 Plot functions ####
plot_document_lengths <- function() {
  par(mar = c(5, 5, 4, 2))
  hist(
    banking_clean$word_count,
    breaks = 35,
    col = color_lengths,
    border = "white",
    main = "Complaint Narrative Lengths Before Text Cleaning",
    xlab = "Approximate words per complaint",
    ylab = "Number of complaints"
  )
  abline(v = median(banking_clean$word_count),
         col = color_median, lwd = 2, lty = 2)
  legend("topright",
         legend = paste("Median =", median(banking_clean$word_count)),
         col = color_median, lty = 2, lwd = 2, bty = "n")
}

plot_word_frequencies <- function() {
  top_words <- head(word_frequencies, 20)
  par(mar = c(5, 10, 4, 2))
  bar_positions <- barplot(
    rev(top_words$frequency),
    names.arg = rev(top_words$token),
    horiz = TRUE,
    las = 1,
    col = color_tokens,
    border = NA,
    main = "Twenty Most Frequent Tokens",
    xlab = "Number of occurrences",
    xlim = c(0, max(top_words$frequency) * 1.15)
  )
  text(
    x = rev(top_words$frequency),
    y = bar_positions,
    labels = format(rev(top_words$frequency), big.mark = ","),
    pos = 4,
    cex = 0.8,
    col = "gray20"
  )
}

plot_topic_counts <- function() {
  par(mar = c(5, 5, 4, 2))
  bar_positions <- barplot(
    all_topic_counts$documents,
    names.arg = paste("Topic", all_topic_counts$topic),
    col = color_counts,
    border = NA,
    main = "Complaints by Dominant Topic",
    xlab = "Highest-probability topic",
    ylab = "Number of complaints",
    ylim = c(0, max(all_topic_counts$documents) * 1.15)
  )
  text(
    x = bar_positions,
    y = all_topic_counts$documents,
    labels = all_topic_counts$documents,
    pos = 3,
    cex = 0.9,
    col = "gray20"
  )
}

plot_topic_shares <- function() {
  par(mar = c(5, 5, 4, 2))
  bar_positions <- barplot(
    average_topic_shares$average_percentage,
    names.arg = paste("Topic", average_topic_shares$topic),
    col = color_shares,
    border = NA,
    main = "Average Topic Proportions",
    xlab = "Topic",
    ylab = "Average proportion (%)",
    ylim = c(0, max(average_topic_shares$average_percentage) * 1.15)
  )
  text(
    x = bar_positions,
    y = average_topic_shares$average_percentage,
    labels = sprintf("%.2f%%", average_topic_shares$average_percentage),
    pos = 3,
    cex = 0.9,
    col = "gray20"
  )
}

# New chart: the 10 strongest words in each topic, to support
# the topic label table in the report
plot_topic_top_words <- function() {
  topic_word_probs <- posterior(lda_model)$terms
  par(mfrow = c(2, 3), mar = c(4, 8, 4, 1), oma = c(0, 0, 2, 0))
  for (k in seq_len(number_of_topics)) {
    top <- sort(topic_word_probs[k, ], decreasing = TRUE)[1:10]
    barplot(
      rev(top),
      horiz = TRUE,
      las = 1,
      col = topic_colors[k],
      border = NA,
      main = paste0("Topic ", k, "\n", topic_labels[k]),
      cex.main = 0.85,
      xlab = "Word probability",
      cex.names = 0.9
    )
  }
  mtext("Top Ten Words per Topic", outer = TRUE, cex = 1.2, font = 2)
}

## 17.2 Save each plot as a PNG file ####
save_plot <- function(filename, plot_function,
                      width = 1800, height = 1200) {
  png(
    filename = file.path(plot_folder, filename),
    width = width,
    height = height,
    res = 180
  )
  on.exit(dev.off(), add = TRUE)
  plot_function()
}

save_plot("01_complaint_length_histogram.png", plot_document_lengths)
save_plot("02_top_20_tokens.png",              plot_word_frequencies)
save_plot("03_dominant_topic_counts.png",      plot_topic_counts)
save_plot("04_average_topic_proportions.png",  plot_topic_shares)
save_plot("05_top_words_per_topic.png",        plot_topic_top_words,
          width = 2400, height = 1500)

## 17.3 Show the plots in RStudio ####
# Use the back arrow in the Plots pane to see earlier plots
if (interactive()) {
  original_par <- par(no.readonly = TRUE)
  plot_document_lengths()
  plot_word_frequencies()
  plot_topic_counts()
  plot_topic_shares()
  plot_topic_top_words()
  par(original_par)
}


# 18 Results summary and final checks ####
## 18.1 Readable summary for the report ####
capture.output({
  cat("CHECKING AND SAVINGS ACCOUNT COMPLAINT ANALYSIS\n\n")
  cat("SELECTION AND PREPROCESSING\n")
  print(selection_audit, row.names = FALSE)
  cat("\nMATRIX COUNTS\n")
  print(preprocessing_counts, row.names = FALSE)
  cat("\nDATE AUDIT\n")
  print(date_audit, row.names = FALSE)
  cat("\nNARRATIVE LENGTHS BEFORE TOKEN CLEANING\n")
  print(length_summary, row.names = FALSE)
  cat("\nTHIRTY MOST FREQUENT TOKENS\n")
  print(head(word_frequencies, 30), row.names = FALSE)
  cat("\nEXPLORATORY TOPIC SUMMARY\n")
  print(topic_summary, row.names = FALSE)
  cat("\nDOMINANT TOPIC PROBABILITY\n")
  cat("Median:", round(median(topic_uncertainty$dominant_probability), 4), "\n")
  cat("Documents with no topic at or above 0.50:",
      sum(topic_uncertainty$dominant_probability < 0.5), "of",
      nrow(topic_uncertainty), "\n")
  cat("\nInterpretation notes:\n")
  cat("Spreadsheet filtered in Excel to Product = 'Checking or savings account'",
      "and Sub-product = 'Checking account' or 'Savings account'.\n")
  cat("Five topics is an exploratory setting, not a validated optimum.\n")
  cat("Dominant-topic percentages and average topic proportions measure",
      "different things.\n")
  cat("Institution names and date-redaction artifacts such as 'year'",
      "may influence topics.\n")
  cat("Exact duplicate removal does not detect similar complaint templates.\n")
  cat("Results describe this selected corpus, not all banking customers.\n")
}, file = file.path(results_folder, "report_results_summary.txt"))

## 18.2 Confirm the plots were saved ####
figure_files <- list.files(plot_folder, pattern = "\\.png$", full.names = TRUE)

stopifnot(
  length(figure_files) >= 5,
  all(file.info(figure_files)$size > 0)
)

cat("\nCOMPLETE: results and five charts saved.\n")
cat("Plots folder:  ", plot_folder, "\n")
cat("Results folder:", results_folder, "\n")
print(topic_summary, row.names = FALSE)

## 18.3 Open the project folder in Windows File Explorer ####
if (interactive() && .Platform$OS.type == "windows") {
  shell.exec(normalizePath(project_folder, winslash = "\\"))
}
