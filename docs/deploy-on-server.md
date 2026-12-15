[Overview](../README.md) | [Run locally](run-locally.md) | [Study preparation](study-preparation.md) | **Deploy on server** | [Decrypt donations](decrypt-donations.md)

# 3. Deploy on server

![The researcher supplies the app and public key. The participant’s browser processes the chat and sends an encrypted selection to the server. The researcher downloads the donation and decrypts it locally.](workflow.png)

## 3.1 Install the server requirements

**On the study server**, use R 4.3 or later and an R library available to Shiny. The browser build already contains WhatsR. If your IT team manages the server, share this section with them.

**Ubuntu and Debian only.** Install the system libraries in a terminal first.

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

**Server R packages.** Run this block in the server’s R console.

```r
# Packages needed by the Shiny server
packages <- c(
  "shiny", "shinymanager", "shinyjs", "shinythemes",
  "shinyWidgets", "DT", "shinyalert", "openssl", "ggplot2"
)

# Install only the missing packages
missing_packages <- setdiff(packages, rownames(installed.packages()))

if (length(missing_packages) > 0) {
  install.packages(missing_packages)
}
```

## 3.2 Upload the app

Upload the **entire prepared ChatDashboard folder** to the application directory your IT team provided. First check that it contains no private keys, previous donations, monitoring records, `.Rhistory` or `.RData` files.

Open the study’s HTTPS address. A configured [Shiny Server](https://shiny.posit.co/r/articles/share/shiny-server/#host-a-directory-of-applications) starts the app automatically when someone visits. You should see the login page.

If startup fails, check the Shiny log for missing browser files or a missing study public key. For an incomplete browser installation, [rebuild the app locally](run-locally.md#13-download-and-build-chatdashboard) and upload the complete folder again. Donation mode requires the public key specified by `public_key_file` in `app.R`.

## 3.3 Test your donation app

**Test the version participants will use.** Sign in with a test account or follow the survey link with a test ID. Try recent Android and iPhone exports. WhatsR reads exports with or without media. Omitting media keeps the file smaller. WhatsApp exports do not reliably record the time zone, so select the phone’s zone at export.

Confirm a test donation and [decrypt it](decrypt-donations.md). Check that the participant ID, time zone and donated data match what you selected.

**Automated checks.** [DashboardTester](https://github.com/gesiscss/DashboardTester#readme) is an R tool that simulates participants in a browser so you can check many donations without repeating each test by hand.

DashboardTester expects the default donation columns and survey forwarding with `?id=`. For example, if participants visit `https://study.example/?id=P001`, enter `https://study.example/?id=` and the shared study password in DashboardTester. It supplies its own IDs, submits synthetic chats and logs the selections.

Download the simulated donations and run DashboardTester’s analysis to check rows, columns, values and time zones. For other login methods or custom donation columns, use the manual check above.

## 3.4 Run your study

Set aside any test donations and test questionnaire responses. If you enabled the [admin dashboard](study-preparation.md#optional-admin-dashboard), close all test participant sessions and select **Save and reset statistics**. Confirm the reset and download the archive.

Share the study link and individual logins or activate the survey redirect.

---

[← Study preparation](study-preparation.md) | [Decrypt donations →](decrypt-donations.md)
