if (getRversion() < "4.3.0") {
  stop("ChatDashboard requires R 4.3.0 or later.", call. = FALSE)
}
library(shiny)
library(shinymanager)
library(shinyjs)
library(shinythemes)
library(shinyWidgets)
source("tools/storage.R", local = TRUE)

# Study settings ------------------------------------------------------------
landing_page_language <- "de"          # Login page code supported by shinymanager
display_language <- "German"           # Column name in Language/DisplayText.csv
datatable_language <- display_language # Or another CSV column for the table controls
default_timezone <- "Europe/Berlin"
consent_message <- NA_character_  # Or the exact message required from each sender.
save_to_server <- FALSE
# A mouse leaving the top of the page triggers this survey. Touch-only
# participants may leave without seeing it, so responses can underrepresent them.
enable_exit_questionnaire <- FALSE

# Choose individual credentials or a survey ID and a shared password.
credentials_file <- "Credentials/credentials.rds"
use_forwarding <- FALSE
forwarding_parameter <- "id"
forwarding_password <- ""  # Set in the deployment copy only.
session_timeout <- 0  # Minutes of Shiny inactivity. 0 disables logout.
reconnect_minutes <- 5  # Maximum time to resume the same page after a disconnect.

# Optional admin dashboard. Enabling it starts server-side monitoring.
enable_admin_dashboard <- FALSE
admin_username <- ""
admin_password <- ""  # Set a separate password in the deployment copy.
monitoring_dir <- "Monitoring"  # Private folder beside app.R

public_key_file <- "EncryptionKey/researcher-public.pem"
donations <- "Donations"
closing_reasons <- "ClosingReasons"
donation_timeout <- 60   # Seconds to wait for confirmation after sending.
max_file_mib <- 50       # TXT, ZIP and total uncompressed text in a ZIP
max_transcripts <- 100   # Maximum number of TXT files in a ZIP
max_donation_mib <- 50   # Encrypted data including the authentication tag

# WhatsR column names on the left, personal selection download names on the right.
# The participant-facing labels come from the corresponding column.* CSV entries.
Colnames_ppt_display <- c(
  DateTime = "Timestamp",
  Sender = "Sender",
  Sender_anon = "Sender_anonymized",
  Message = "Message",
  Flat = "Message_simplified",
  TokVec = "Message_words",
  URL = "Links",
  URL_anon = "Links_anonymized",
  Media = "Media",
  Media_anon = "Media_anonymized",
  Location = "Locations",
  Location_anon = "Locations_anonymized",
  Emoji = "Emoji",
  EmojiDescriptions = "Emoji_description",
  Smilies = "Smilies",
  SystemMessage = "System_messages",
  TokCount = "Word_count",
  Mentions = "Mentions",
  Mentions_anon = "Mentions_anonymized",
  TimeOrder = "Time_order",
  DisplayOrder = "Display_order"
)

# The 12 fields used by the demo. Use the WhatsR names on the left above.
standard_columns <- c("DateTime", "Sender_anon", "URL_anon", "Media_anon",
                      "Location_anon", "Emoji", "EmojiDescriptions", "Smilies",
                      "TokCount", "Mentions_anon", "TimeOrder", "DisplayOrder")

# Set these independently. Allowing another field does not preselect it.
display_columns <- names(Colnames_ppt_display)  # Available fields in display order
donation_columns <- standard_columns           # Permitted for donation
default_columns <- intersect(display_columns, standard_columns)  # Initially selected

# End of study settings -----------------------------------------------------
fields <- names(Colnames_ppt_display)
for (cols in list(display_columns, donation_columns, default_columns)) {
  stopifnot(is.character(cols), !anyDuplicated(cols), all(cols %in% fields))
}
eligible_columns <- intersect(display_columns, donation_columns)
# Use the same names for every donation in a study. If original columns
# are allowed, keep WhatsR's combined names even when a participant omits them.
original_columns <- c("Sender", "Message", "Flat", "TokVec", "URL", "Media",
                      "Location", "SystemMessage", "Mentions")
donation_names <- setNames(eligible_columns, eligible_columns)
if (!any(eligible_columns %in% original_columns)) {
  donation_names[] <- sub("_anon$", "", eligible_columns)
}
stopifnot(length(default_columns) > 0L, all(default_columns %in% display_columns),
          !save_to_server || length(eligible_columns) > 0L,
          !anyDuplicated(donation_names),
          !anyDuplicated(Colnames_ppt_display), !anyNA(Colnames_ppt_display),
          all(nzchar(Colnames_ppt_display)),
          default_timezone %in% setdiff(OlsonNames(), "Factory"))
for (limit in list(max_file_mib, max_donation_mib, max_transcripts, donation_timeout)) {
  stopifnot(is.numeric(limit), length(limit) == 1L, is.finite(limit), limit > 0, limit == floor(limit))
}
stopifnot(donation_timeout * 1000 <= .Machine$integer.max)
if (use_forwarding) {
  stopifnot(nzchar(forwarding_parameter, keepNA = FALSE),
            nzchar(trimws(forwarding_password), keepNA = FALSE))
} else {
  credentials <- readRDS(credentials_file)
  # The timestamp, hash, separators and extension add 153 bytes to the ID.
  id_bytes <- nchar(enc2utf8(donation_file_id(credentials$user)), type = "bytes")
  too_long <- which(id_bytes > 100L)
  if (length(too_long)) {
    stop("Shorten the usernames in ", credentials_file, " (rows ",
         paste(too_long, collapse = ", "),
         "). The ID portion of each donation filename must fit in 100 UTF-8 bytes.",
         call. = FALSE)
  }
}
public_key <- if (save_to_server) public_spki(public_key_file)
if (save_to_server && is.null(public_key)) {
  stop("Cannot collect donations. Place the study's public key at ", public_key_file,
       " or set save_to_server <- FALSE for the demo.", call. = FALSE)
}

# Check the browser installation before accepting logins, even in demo mode.
browser_file_problems <- function() {
  vendor <- "www/local/vendor"
  repo <- file.path(vendor, "repo/bin/emscripten/contrib/4.6")
  required <- c("www/bridge.js", "www/appearance.css",
                file.path("www/local", c("index.html", "style.css", "workspace.js",
                                         "engine.js", "analysis.R.txt")),
                file.path(vendor, "WhatsR.tar"), file.path(repo, "PACKAGES.rds"))

  # webR 0.6.1 and the package archives are pinned by tools/build.R.
  check_files <- function(directory, manifest) {
    if (!file.exists(manifest)) return(manifest)
    entries <- read.table(manifest, col.names = c("sha", "file"), colClasses = "character")
    paths <- file.path(directory, entries$file)
    matches <- vapply(seq_along(paths), function(i) {
      if (!file_test("-f", paths[i]) || file.access(paths[i], 4) != 0) return(FALSE)
      con <- file(paths[i], "rb")
      on.exit(close(con))
      as.character(openssl::sha256(con)) == entries$sha[i]
    }, logical(1))
    paths[!matches]
  }
  missing <- !file_test("-f", required) | file.access(required, 4) != 0 | file.size(required) == 0
  c(required[missing],
    check_files(file.path(vendor, "webr"), "tools/build/webr.sha256"),
    check_files(repo, "tools/build/wasm.sha256"))
}

problems <- browser_file_problems()
if (length(problems)) {
  stop("Missing or damaged browser files: ", paste(head(problems, 3), collapse = ", "),
       if (length(problems) > 3) " ...",
       ". Run source(\"tools/build.R\") on your computer and deploy the complete app folder.",
       call. = FALSE)
}

translations <- read.csv("Language/DisplayText.csv", check.names = FALSE, colClasses = "character")
languages <- names(translations)[-c(1, 2)]
if (!all(c(display_language, datatable_language) %in% languages) || anyDuplicated(languages)) {
  stop("Choose unique CSV language columns for display_language and datatable_language. Available: ",
       paste(languages, collapse = ", "))
}
keys <- translations$Script_position
display_text <- translations[[display_language]]
table_rows <- which(startsWith(keys, "table."))
display_text[table_rows] <- translations[[datatable_language]][table_rows]
copy_text <- setNames(display_text[!is.na(keys)], keys[!is.na(keys)])
stopifnot(!anyDuplicated(names(copy_text)))

# The first CSV column identifies the numbered text, even after sorting.
text_ids <- translations[[1]]
required_ids <- as.character(1:101)
numbered <- match(required_ids, text_ids)
if (anyNA(numbered) || anyDuplicated(text_ids[text_ids %in% required_ids])) {
  stop("Language/DisplayText.csv must contain each ID from 1 to 101 exactly once.", call. = FALSE)
}
display_text <- display_text[numbered]
display_locale <- gsub("_", "-", trimws(copy_text[["locale"]]), fixed = TRUE)
if (!nzchar(display_locale, keepNA = FALSE)) stop("Set the locale for the selected CSV language.")
copy_text[["fileError"]] <- gsub("{maxFileMiB}", max_file_mib, copy_text[["fileError"]], fixed = TRUE)
ui_labels <- setNames(copy_text[paste0("column.", display_columns)], display_columns)
ui_labels <- sub("_([^_]+)$", " (\\1)", ui_labels)
stopifnot(!anyNA(ui_labels), !anyDuplicated(ui_labels))

if (enable_admin_dashboard) {
  source("tools/admin.R", local = TRUE)
  source("tools/monitoring.R", local = TRUE)
  admin_text <- copy_text[startsWith(names(copy_text), "admin.")]
  copy_text <- copy_text[!startsWith(names(copy_text), "admin.")]
  if (save_to_server) {
    copy_text[["metadata"]] <- paste(copy_text[["metadata"]], copy_text[["selectionHashNotice"]])
  }
  monitor_config <- start_monitoring()
}

# The original Bootstrap controls are rendered once, without Shiny input bindings.
# Only static markup and study configuration go into the local document.
addResourcePath("cd-dt", system.file("htmlwidgets/lib/datatables", package = "DT", mustWork = TRUE))
addResourcePath("cd-widgets", system.file("assets", package = "shinyWidgets", mustWork = TRUE))
addResourcePath("cd-alert", system.file("assets/lib/sweetalert-1.0.1", package = "shinyalert", mustWork = TRUE))
addResourcePath("cd-icons", system.file("fontawesome", package = "fontawesome", mustWork = TRUE))

local_file <- tags$div(class = "file-picker",
  tags$label(class = "btn btn-default btn-file",
    tags$i(class = "fas fa-folder-open", `aria-hidden` = "true"), display_text[20],
    tags$input(id = "file", type = "file", accept = ".txt,.zip")),
  tags$input(id = "filename", type = "text", class = "form-control", readonly = NA,
             `aria-label` = display_text[16], placeholder = copy_text[["filePlaceholder"]])
)

export_guide <- function(platform, icon, link, image) {
  tags$details(name = "export-guide",
    tags$summary(tags$i(class = paste("fab", icon), `aria-hidden` = "true"), copy_text[[platform]]),
    tags$p(HTML(display_text[link])),
    tags$img(width = "100%", alt = "", src = image)
  )
}

step_title <- function(marker, heading) {
  tags$div(class = "step-title",
    tags$span(class = "step-marker", `aria-hidden` = "true", marker), heading)
}

choose <- tags$section(id = "choose", class = "cd-card",
  tags$ol(
    tags$li(
      step_title(1, HTML(display_text[22])),
      tags$p(tags$a(href = "#file-selection", HTML(display_text[23]))),
      tags$p(copy_text[["export.overview"]]),
      tags$p(HTML(display_text[24])),
      tags$div(class = "export-guides",
        export_guide("android", "fa-android", 26, "../images/ExportGuide_Android.png"),
        export_guide("iphone", "fa-apple", 27, "../images/ExportGuide_iOS.png"))
    ),
    tags$li(
      step_title(2, h2(copy_text[["export.email.title"]])),
      tags$ul(class = "email-steps",
        tags$li(copy_text[["export.email.attach"]]),
        tags$li(copy_text[["export.email.send"]]),
        tags$li(copy_text[["export.email.save"]])
      )
    ),
    tags$li(id = "file-selection", tabindex = "-1",
      step_title(3, h2(display_text[16])),
      tags$p(display_text[18]),
      local_file,
      tags$div(class = "zone-picker",
        tags$label(`for` = "tz", copy_text[["zone.label"]]),
        tags$select(id = "tz", class = "form-control", `aria-describedby` = "zone-help",
          lapply(setdiff(OlsonNames(), "Factory"), function(zone) {
            tags$option(value = zone, selected = if (zone == default_timezone) NA, zone)
          })),
        tags$p(id = "zone-help", copy_text[["zone.help"]])
      ),
      tags$p(display_text[19]),
      actionButton("submit", display_text[21], class = "btn-continue")
    )
  )
)

privacy_note <- function(text) {
  tags$div(class = "privacy-note", role = "note",
    tags$i(class = "fas fa-shield-halved", `aria-hidden` = "true"),
    tags$span(text))
}

identify <- tags$section(id = "identify", class = "cd-card", hidden = NA,
  step_title(icon("user"), h1(display_text[87])),
  tags$p(HTML(display_text[90])),
  privacy_note(copy_text[["senderPrivacy"]]),
  # The existing browser binding reads the chosen donor ID from this hidden field.
  tags$div(hidden = NA, tags$select(id = "person_select", tags$option(value = "", ""))),
  tags$div(id = "selection_frame", role = "group", `aria-label` = display_text[91]),
  actionButton("person_submit", display_text[89], class = "btn-continue")
)

review_text <- function(donation_row, local_key) {
  if (save_to_server) display_text[donation_row] else copy_text[[local_key]]
}

column_picker <- pickerInput("show_vars", display_text[35],
  choices = setNames(names(ui_labels), ui_labels),
  selected = default_columns, multiple = TRUE,
  choicesOpt = list(style = ifelse(!display_columns %in% eligible_columns,
    "background:lightgrey;color:black", "color:black;font-weight:bold;")))

review <- tags$section(id = "review", hidden = NA,
  mainPanel(tags$div(class = "cd-card",
    step_title(icon("table"), h1(review_text(43, "local.title"))),
    tags$div(id = "frame"),
    tags$button(id = "backToSelection", class = "btn btn-default", display_text[83]),
    tags$div(class = "downloads",
      downloadButton("downloadSelection", display_text[44]),
      downloadButton("downloadData", display_text[45]))
  )),
  sidebarPanel(
    step_title(icon("list-check"), h2(display_text[29])),
    if (nzchar(trimws(display_text[30]), keepNA = FALSE)) tags$p(HTML(display_text[30])),
    if (save_to_server) privacy_note(HTML(display_text[31])),
    step_title(1, h3(display_text[32])), helpText(display_text[33]),
    # Android Chrome needs size="1" to open a popup for a multiple select.
    htmltools::tagQuery(column_picker)$find("select")$addAttrs(size = "1")$allTags(),
    step_title(2, h3(display_text[36])), helpText(review_text(37, "local.rows")),
    tags$p(id = "selectionCount", role = "status"),
    actionButton("excludeRows", display_text[38]), actionButton("RestoreRows", display_text[39]),
    step_title(3, h3(review_text(40, "local.heading"))),
    helpText(review_text(41, "local.analysis")), tags$p(id = "notice"),
    actionButton("donation", review_text(42, "local.action"), class = "btn-continue")
  )
)

chart <- function(id) {
  addSpinner(plotOutput(id, height = "600px"), spin = "circle", color = "#25D366")
}
plot_tab <- function(title, description, senders, dates, heading, charts,
                     minimum = NULL, hint = NULL, initial = 5) {
  tabPanel(display_text[title],
    sidebarPanel(
      step_title(icon("sliders"), h2(display_text[48])),
      if (nzchar(trimws(display_text[description]), keepNA = FALSE)) tags$p(display_text[description]),
      h3(display_text[50]), helpText(display_text[51]),
      checkboxGroupButtons(paste0("Sender_input_", senders), "", display_text[52]),
      h3(display_text[53]),
      if (nzchar(trimws(display_text[54]), keepNA = FALSE)) helpText(display_text[54]),
      dateRangeInput(paste0("date_range_", dates), tags$span(class = "sr-only", display_text[55]), format = "dd-mm-yyyy",
        startview = "year", weekstart = 1, language = display_locale,
        autoclose = TRUE, separator = display_text[56]),
      if (!is.null(minimum)) tagList(
        h3(display_text[63]), helpText(display_text[hint]),
        sliderInput(minimum, "", min = 1, max = 100, value = initial))
    ),
    mainPanel(tags$div(class = "cd-card",
      step_title(icon("chart-column"), h1(display_text[heading])),
      privacy_note(display_text[58]),
      lapply(charts, function(id) tagList(
        if (id == "tokensbwah1") step_title(icon("chart-line"), h2(display_text[59])),
        chart(id)))
    ))
  )
}
results <- tags$section(id = "results", hidden = NA,
  tags$p(id = "receipt", class = "alert alert-success", role = "status", hidden = NA, copy_text[["receipt"]]),
  tabsetPanel(type = "tabs",
    plot_tab(47, 49, "msg", "messages", 57, c("message1", "tokensbwah1", "tokensbwah2")),
    plot_tab(60, 61, "links", "links", 65, c("links4", "links2", "links1"), "LinkMinimum", 64),
    plot_tab(66, 67, "smilies", "smilies", 69, c("smilies4", "smilies2", "smilies1"), "SmilieMinimum", 68),
    plot_tab(70, 71, "emoji", "emoji", 73, c("emoji4", "emoji2", "emoji1"), "EmojiMinimum", 72, 50),
    plot_tab(74, 75, "replies", "replies", 74, c("replytime1", "replytime2"))
  )
)
workspace <- as.character(htmltools::renderTags(tagList(choose, identify, review, results))$html)

intro <- tags$article(id = "overview", class = "cd-card", lang = display_locale,
  step_title(icon("comments"), HTML(display_text[4])),
  lapply(5:7, function(i) tags$p(HTML(display_text[i]))),
  Map(function(i, symbol) tags$section(
    step_title(icon(symbol), HTML(display_text[i])), HTML(display_text[i+1])),
    c(8, 10, 12), c("shield-halved", "magnifying-glass", "file-signature")),
  if (enable_admin_dashboard) tags$p(copy_text[["monitoringNotice"]]),
  tags$div(align = "center",
    actionButton("IntroCheck", display_text[14], class = "btn-continue"))
)

page_head <- tagList(
  tags$link(rel = "icon", href = "favicon.ico", type = "image/x-icon"),
  tags$link(rel = "stylesheet", href = "appearance.css")
)
participant_ui <- navbarPage(
    title = tags$img(height = 35, width = 35, src = "images/logo.png", alt = "WhatsR"),
    id = "ChatDashboard", windowTitle = "ChatDashboard",
    tabPanel(display_text[3], intro),
    tabPanel(display_text[15], tags$iframe(id = "workspace",
      title = display_text[15], referrerpolicy = "no-referrer")),
    tabPanel(display_text[76], tags$article(id = "imprint", class = "cd-card",
      step_title(icon("address-card"), h1(display_text[76])),
      tags$address(HTML(display_text[77]))))
)
# Keep the iframe outside renderUI so it survives a socket reconnect.
page_id <- function() paste(sprintf("%02x", as.integer(openssl::rand_bytes(16))), collapse = "")
app_instance <- page_id()
ui <- function(request) fluidPage(
  theme = shinytheme("flatly"), useShinyjs(), tags$head(page_head),
  tags$script(src = "bridge.js?v=resume1", `data-exit-questionnaire` = tolower(as.character(enable_exit_questionnaire))),
  tags$div(hidden = NA, textInput("cdPage", NULL, value = page_id())),
  tags$div(id = "participant", hidden = NA, participant_ui),
  if (enable_admin_dashboard) uiOutput("role_ui")
)
ui <- secure_app(ui, language = landing_page_language, head_auth = page_head, theme = shinytheme("flatly"))

# shinymanager retains user_info with the authenticated login. A new login
# always gets fresh state, even for the same participant in a second tab.
with_visit <- function(check) {
  force(check)
  function(user, password) {
    result <- check(user, password)
    if (isTRUE(result$result) && !isTRUE(result$user_info$cd_admin)) {
      visit <- new.env(parent = emptyenv())
      visit$app <- app_instance
      visit$started <- FALSE
      result$user_info <- as.list(result$user_info)
      result$user_info$cd_visit <- visit
    }
    result
  }
}

server <- function(input, output, session) {
  accounts <- if (use_forwarding) {
    referral <- parseQueryString(isolate(session$clientData$url_search))[[forwarding_parameter]]
    if (length(referral) == 1L && grepl("^[A-Za-z0-9_-]{1,100}$", referral)) {
      data.frame(user = referral, password = forwarding_password, admin = FALSE)
    } else {
      data.frame(user = character(), password = character(), admin = logical())
    }
  } else credentials
  check <- check_credentials(accounts)
  if (enable_admin_dashboard) check <- with_admin_login(check)
  res_auth <- secure_server(check_credentials = with_visit(check),
                            timeout = session_timeout)

  # secure_server resolves the login before this lower-priority observer.
  # Only authenticated pages have cdPage. A stale page must sign in again.
  observeEvent(input$cdPage, {
    if (enable_admin_dashboard && isTRUE(res_auth$cd_admin) && identical(res_auth$user, admin_username)) {
      output$role_ui <- renderUI(admin_ui())
      admin_server(input, output, session, res_auth)
      return()
    }
    visit <- res_auth$cd_visit
    grace <- if (session_timeout > 0) min(session_timeout, reconnect_minutes) else reconnect_minutes
    if (is.null(res_auth$user) || !is.environment(visit) ||
        !identical(visit$app, app_instance) || isTRUE(visit$ended) ||
        (!is.null(visit$page) && !identical(visit$page, input$cdPage)) ||
        (!is.null(visit$offline) && Sys.time() > visit$offline + 60 * grace) ||
        (enable_admin_dashboard && !is.null(visit$period) && visit$period != monitor_period())) {
      session$reload()
      return()
    }
    session$allowReconnect("force")
    visit$page <- input$cdPage
    visit$offline <- NULL
    visit$connection <- session$token
    current <- function() identical(visit$connection, session$token)
    session$onSessionEnded(function() {
      if (current()) visit$offline <- Sys.time()
    })
    observeEvent(input$.shinymanager_logout, {
      if (current()) visit$ended <- TRUE
    }, ignoreInit = TRUE, priority = 100)
    log <- if (enable_admin_dashboard) monitor_login(session, res_auth$user, visit, current)
    participant_server(input, output, session, res_auth, visit, current, log)
  }, once = TRUE, priority = -10)
}

participant_server <- function(input, output, session, res_auth, visit, current, log) {
  authorized <- function() req(res_auth$user, current(), !isTRUE(visit$ended))
  start_workspace <- function() {
    # Consent may have reached R just before the connection dropped.
    showTab("ChatDashboard", display_text[15], session = session)
    hideTab("ChatDashboard", display_text[3], session = session)
    if (!identical(input$ChatDashboard, display_text[76])) {
      updateNavbarPage(session, "ChatDashboard", display_text[15])
    }
    session$sendCustomMessage("startLocal", list(
      markup = workspace, text = display_text, copy = as.list(copy_text), language = display_locale,
      labels = as.list(Colnames_ppt_display[display_columns]), uiLabels = as.list(ui_labels),
      donationNames = as.list(donation_names),
      donationTimeout = donation_timeout * 1000, maxFileBytes = max_file_mib * 1024^2,
      maxTranscripts = max_transcripts, maxDonationBytes = max_donation_mib * 1024^2,
      failureCodes = if (!is.null(log)) as.list(browser_failures),
      hashSelection = save_to_server && !is.null(log),
      consent = if (is.na(consent_message)) NULL else consent_message,
      participant = res_auth$user, save = save_to_server, publicKey = public_key
    ))
  }
  if (visit$started) {
    start_workspace()
  } else {
    hideTab("ChatDashboard", display_text[15], session = session)
  }
  session$sendCustomMessage("visitReady", list(saved = visit$saved))

  # Initial Shiny inputs include the previous button counts on reconnect.
  observeEvent(input$IntroCheck, {
    authorized()
    if (visit$started) return()
    if (!is.null(log)) log$consent()
    visit$started <- TRUE
    start_workspace()
  }, ignoreInit = TRUE)

  if (!is.null(log)) observeEvent(input$technicalFailure, {
    authorized()
    req(visit$started)
    code <- input$technicalFailure
    if (is.character(code) && length(code) == 1L && code %in% browser_failures) {
      log$failure(browser_failures[match(code, browser_failures)])
    }
  }, ignoreInit = TRUE)

  observeEvent(input$encryptedDonation, {
    authorized()
    req(visit$started)
    received <- Sys.time()
    saved <- NULL
    envelope <- input$encryptedDonation
    # Each confirmation has a fresh encryption IV. A lost receipt can be
    # acknowledged again without writing another file or counting an attempt.
    if (!is.null(visit$saved)) {
      session$sendCustomMessage("donationResult", is.list(envelope) && identical(visit$saved, envelope[["iv"]]))
      return()
    }
    selection_hash <- NULL
    if (is.list(envelope)) {
      selection_hash <- envelope[["selectionHash"]]
      envelope[["selectionHash"]] <- NULL
    }
    if (save_to_server && !is.null(public_key)) {
      saved <- tryCatch({
        store_donation(envelope, donations, res_auth$user, max_donation_mib * 1024^2)
      }, error = function(e) NULL)
    }
    ok <- !is.null(saved)
    if (ok) visit$saved <- envelope[["iv"]]
    session$sendCustomMessage("donationResult", ok)
    if (!is.null(log)) log$submission(received, saved, selection_hash)
  }, ignoreInit = TRUE)

  # Exit-intent questionnaire (multi-select, random order; CSV named with ID+timestamp)
  if (!enable_exit_questionnaire) return(invisible(NULL))
  # Keep the values independent of the translated checkbox labels.
  reasons <- setNames(c("technical", "time", "privacy", "complexity", "other"), display_text[92:96])

  observeEvent(input$exit_intent, {
    authorized()
    choices <- c(sample(reasons[1:4]), reasons[5])
    showModal(modalDialog(
      title = display_text[97],
      tags$p(display_text[98]),
      tags$p(display_text[99]),
      checkboxGroupInput("reasons", NULL, choices = choices, selected = character(0)),
      conditionalPanel(
        "input.reasons && input.reasons.includes('other')",
        textAreaInput("reason_free", NULL, placeholder = copy_text[["freeText"]], width = "100%", height = "120px")
      ),
      footer = tagList(
        actionButton("reason_cancel", display_text[100]),
        actionButton("reason_submit",display_text[101], class = "btn-primary")
      ),
      easyClose = FALSE
    ))
    shinyjs::disable("reason_submit")
  }, ignoreInit = TRUE)

  # enable submit only when valid
  observe({
    sel <- if (is.null(input$reasons)) character(0) else input$reasons
    need_free <- "other" %in% sel
    ok <- length(sel) > 0 && (!need_free || nzchar(if (is.null(input$reason_free)) "" else input$reason_free))
    if (ok) shinyjs::enable("reason_submit") else shinyjs::disable("reason_submit")
  })

  observeEvent(input$reason_cancel, {
    authorized()
    removeModal()
    shinyjs::runjs("window.modalOpen=false;") # allow re-fire later
  }, ignoreInit = TRUE)

  observeEvent(input$reason_submit, {
    authorized()
    sel <- req(input$reasons)

    # Always use shinymanager username; make it OS-safe
    id_raw <- tryCatch(reactiveValuesToList(res_auth)$user, error = function(e) "")
    pid    <- if (nzchar(id_raw)) gsub("[^A-Za-z0-9_-]", "_", id_raw) else "UNKNOWN"

    ts     <- format(Sys.time(), "%Y-%m-%d_%H-%M-%S")
    other_txt <- if ("other" %in% sel) gsub("[\r\n]+", " ", req(input$reason_free)) else ""

    row <- data.frame(ID = pid, timestamp = ts, other_reason = other_txt, check.names = FALSE)
    for (i in seq_along(reasons)) row[[names(reasons)[i]]] <- as.integer(reasons[i] %in% sel)
    store_closing_reasons(row, closing_reasons)

    removeModal()
    shinyjs::runjs("window.stopExitIntent=true; window.modalOpen=false; window.armExit=false;") # never refire after one answer
  }, ignoreInit = TRUE)
}

shinyApp(ui = ui, server = server)
