[Overview](../README.md) | **Run locally** | [Study preparation](study-preparation.md) | [Deploy on server](deploy-on-server.md) | [Decrypt donations](decrypt-donations.md)

# 1. Run locally

Install [R 4.3 or later](https://cran.r-project.org/). The demo includes a login and a test chat. No study server or keys are needed.

## 1.1 Install the requirements

**Windows.** Skip the terminal commands below and go straight to the R console. If R needs to compile a package from source, install the [Rtools version for your R release](https://cran.r-project.org/bin/windows/Rtools/).

**Ubuntu and Debian only.** Install these system libraries in a terminal first. Use the same repository for R and `r-base-dev`.

```sh
# Refresh the package index
sudo apt update

# Install libraries needed to build R packages from source
sudo apt install --no-install-recommends \
  r-base-dev build-essential pkg-config \
  libcurl4-openssl-dev libssl-dev libxml2-dev libicu-dev libuv1-dev zlib1g-dev \
  libfontconfig-dev libfreetype-dev libharfbuzz-dev libfribidi-dev \
  libpng-dev libtiff-dev libjpeg-dev libwebp-dev
```

**All systems.** Run this block in the R console. It installs missing packages and updates WhatsR if you have a version older than 1.1.1.

```r
# Packages for ChatDashboard and its browser build
app_packages <- c(
  "shiny", "shinymanager", "shinyjs", "shinythemes",
  "shinyWidgets", "DT", "shinyalert", "openssl", "png"
)

# A direct WhatsR source installation needs these packages first
whatsr_packages <- c(
  "stringi", "qdapRegex", "tokenizers", "data.table", "ggplot2",
  "ggwordcloud", "dplyr", "ragg", "checkmate", "visNetwork",
  "lubridate", "htmlwidgets", "htmltools", "jsonlite"
)

# Install only the packages missing from your R library
packages <- c(app_packages, whatsr_packages)
missing_packages <- setdiff(packages, rownames(installed.packages()))

if (length(missing_packages) > 0) {
  install.packages(missing_packages)
}

# Install WhatsR 1.1.1 if it is missing or outdated
if (!"WhatsR" %in% rownames(installed.packages()) ||
    packageVersion("WhatsR") < "1.1.1") {
  install.packages(
    "https://github.com/gesiscss/WhatsR/archive/refs/tags/v1.1.1.tar.gz",
    repos = NULL,
    type = "source"
  )
}
```

If you updated WhatsR, restart R before continuing.

## 1.2 Explore a chat in WhatsR

Run the example below to see how WhatsR turns an export into a table. In the data viewer, compare the sender names with their pseudonyms. The bar chart shows how many messages each person sent.

```r
# Locate the example chat included in WhatsR
example_chat <- system.file(
  "extdata",
  "examples",
  "englishandroid24h.txt",
  package = "WhatsR",
  mustWork = TRUE
)

# Inspect the messages and compare senders with their pseudonyms
chat <- WhatsR::parse_chat(example_chat, anonymize = "add")
View(chat)

# Plot message counts by sender
message_plot <- WhatsR::plot_messages(chat, exclude_sm = TRUE)
```

## 1.3 Download and build ChatDashboard

On [GitHub](https://github.com/gesiscss/ChatDashboard), choose **Code → Download ZIP**. Extract the archive and set R’s working directory to the folder containing [app.R](../app.R).

```r
# Download and bundle webR, WhatsR, R packages and emoji artwork
source("tools/build.R")
```

Run the build once. Wait for `ChatDashboard browser assets ready.` before continuing.

## 1.4 Run the demo

```r
# Start ChatDashboard and open it in your browser
shiny::runApp(launch.browser = TRUE)
```

1. Sign in as **TestUser** with the password **password**.
2. Select [Examples/TestingChat.txt](../Examples/TestingChat.txt). Choose the time zone the phone used when exporting the chat. For this example, keep `Europe/Berlin`.
3. Process the file. The first chat takes longer because the browser loads R and its packages.
4. Choose your pseudonym, review your donation and open the charts. Stop the app in R when you finish.

---

[← Overview](../README.md) | [Study preparation →](study-preparation.md)
