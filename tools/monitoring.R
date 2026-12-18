# Private, server-only metadata. Each participant login owns a different file.
donation_failures <- c("PREPARATION_FAILED", "DONATION_TOO_LARGE", "ENCRYPTION_FAILED", "TRANSFER_FAILED")
browser_failures <- c("FILE_UNSUPPORTED", "FILE_EMPTY", "FILE_TOO_LARGE", "CONSENT_FILTER_EMPTY",
                      "RUNTIME_FAILED", "PARSING_FAILED", "PREVIEW_FAILED", donation_failures)

monitor_id <- function() paste(sprintf("%02x", as.integer(openssl::rand_bytes(12))), collapse = "")

with_admin_login <- function(check_participant) {
  force(check_participant)
  check_admin <- check_credentials(data.frame(user = admin_username, password = admin_password,
                                              admin = FALSE, cd_admin = TRUE))
  function(user, password) {
    if (!is.character(user) || length(user) != 1L || is.na(user) ||
        !is.character(password) || length(password) != 1L || is.na(password)) {
      return(list(result = FALSE, expired = FALSE, authorized = FALSE))
    }
    # Reserve the name even if a survey link contains the admin username.
    if (identical(user, admin_username)) return(check_admin(user, password))
    result <- check_participant(user, password)
    if (isTRUE(result$result)) result$user_info$cd_admin <- FALSE
    result
  }
}

# Existing installations keep their first period directly in Monitoring/.
# Only a completed reset publishes a new, numbered period directory.
monitor_period <- function() {
  periods <- list.files(monitoring_dir, "^period-[0-9]{8}$", full.names = TRUE)
  if (length(periods)) tail(periods, 1) else monitoring_dir
}

write_monitor <- function(record, path) {
  tmp <- tempfile(tmpdir = dirname(path))
  on.exit(unlink(tmp))
  saveRDS(record, tmp, compress = FALSE)
  if (!file.rename(tmp, path)) stop("Cannot write monitoring record.")
}

# A damaged file can also be a readable RDS with the wrong structure.
read_monitor_record <- function(path) {
  check_table <- function(x, columns) {
    stopifnot(is.data.frame(x), setequal(names(x), columns), !anyDuplicated(names(x)),
              all(vapply(x, is.atomic, logical(1))))
  }
  tryCatch({
    x <- readRDS(path)
    stopifnot(is.list(x))
    if (startsWith(basename(path), "config-")) {
      stopifnot(is.character(x$ID), length(x$ID) == 1L, !is.na(x$ID),
                inherits(x$Recorded, "POSIXct"), length(x$Recorded) == 1L)
      check_table(x$Configuration, c("Setting", "Value"))
      check_table(x$Columns, c("Column", "SavedAs", "Visible", "Donatable", "Preselected"))
      stopifnot(nrow(x$Configuration) > 0L, nrow(x$Columns) > 0L)
    } else {
      check_table(x$row, c("Participant", "Session", "Login", "Consent", "Logout", "Config"))
      stopifnot(nrow(x$row) == 1L, is.finite(x$row$Login), !is.na(x$row$Session),
                inherits(x$row$Login, "POSIXct"), inherits(x$row$Consent, "POSIXct"),
                inherits(x$row$Logout, "POSIXct"))
      if (!is.null(x$attempts)) {
        # Older records only have a hash of the ciphertext.
        if (is.null(x$attempts$SelectionHash)) {
          x$attempts$SelectionHash <- rep(NA_character_, nrow(x$attempts))
        }
        check_table(x$attempts, c("Participant", "Session", "Received", "Stored", "Filename",
                                  "Size", "Hash", "SelectionHash"))
        stopifnot(all(x$attempts$Session == x$row$Session), is.numeric(x$attempts$Size),
                  all(is.finite(x$attempts$Size)), is.character(x$attempts$SelectionHash),
                  inherits(x$attempts$Received, "POSIXct"), inherits(x$attempts$Stored, "POSIXct"))
      }
      if (!is.null(x$failures)) {
        check_table(x$failures, c("Participant", "Session", "Recorded", "Code"))
        stopifnot(all(x$failures$Session == x$row$Session), inherits(x$failures$Recorded, "POSIXct"))
      }
    }
    x
  }, warning = function(w) NULL, error = function(e) NULL)
}

# Read the package participants actually use, independently of the server's R library.
browser_whatsr_version <- function() {
  directory <- tempfile()
  on.exit(unlink(directory, recursive = TRUE))
  description <- "library/WhatsR/DESCRIPTION"
  utils::untar("www/local/vendor/WhatsR.tar", files = description, exdir = directory, tar = "internal")
  read.dcf(file.path(directory, description), fields = "Version")[[1L]]
}

start_monitoring <- function() {
  for (value in list(admin_username, admin_password)) {
    stopifnot(is.character(value), length(value) == 1L, nzchar(trimws(value), keepNA = FALSE))
  }
  if (use_forwarding) {
    stopifnot(!identical(admin_password, forwarding_password))
  } else {
    stopifnot(!admin_username %in% credentials$user)
  }
  # Only a private top-level folder may contain the monitoring files.
  stopifnot(grepl("^[A-Za-z0-9_-]+$", monitoring_dir),
            !tolower(monitoring_dir) %in% c("www", "credentials", "encryptionkey", "tools",
                                           "language", "examples", "docs", tolower(donations),
                                           tolower(closing_reasons)))
  dir.create(monitoring_dir, showWarnings = FALSE, mode = "0700")
  stopifnot(dir.exists(monitoring_dir),
            identical(dirname(normalizePath(monitoring_dir)), normalizePath(".")))

  # Explicit allowlist. Never serialize the app environment, logins or key material.
  csv <- "Language/DisplayText.csv"
  text_hash <- openssl::sha256(readBin(csv, "raw", file.size(csv)))
  key_hash <- if (is.null(public_key)) NA_character_ else
    as.character(openssl::sha256(openssl::base64_decode(public_key)))
  settings <- c(landing_page_language = landing_page_language, display_language = display_language,
                datatable_language = datatable_language, default_timezone = default_timezone,
                save_to_server = save_to_server, use_forwarding = use_forwarding,
                forwarding_parameter = forwarding_parameter, consent_filter = !is.na(consent_message),
                consent_message = consent_message, display_text_sha256 = as.character(text_hash),
                public_key_sha256 = key_hash, WhatsR_version = browser_whatsr_version(),
                enable_exit_questionnaire = enable_exit_questionnaire, session_timeout = session_timeout,
                donation_timeout = donation_timeout, max_file_mib = max_file_mib,
                max_transcripts = max_transcripts, max_donation_mib = max_donation_mib,
                display_columns = paste(display_columns, collapse = ", "),
                donation_columns = paste(donation_columns, collapse = ", "),
                default_columns = paste(default_columns, collapse = ", "))
  columns <- data.frame(Column = fields, SavedAs = unname(donation_names[fields]),
                        Visible = fields %in% display_columns, Donatable = fields %in% eligible_columns,
                        Preselected = fields %in% default_columns)
  config <- data.frame(Setting = names(settings), Value = unname(settings))
  directory <- monitor_period()
  history <- sort(list.files(directory, "^config-.*[.]rds$", full.names = TRUE))
  if (length(history)) {
    previous <- read_monitor_record(tail(history, 1))
    if (identical(previous$Configuration, config) && identical(previous$Columns, columns)) return(previous)
  }
  now <- Sys.time()
  id <- paste(format(now, "%Y%m%d%H%M%OS6", tz = "UTC"), monitor_id(), sep = "-")
  snapshot <- list(ID = id, Recorded = now, Configuration = config, Columns = columns)
  write_monitor(snapshot, file.path(directory, paste0("config-", id, ".rds")))
  snapshot
}

login_record <- function(participant, login = Sys.time()) {
  data.frame(Participant = participant, Session = monitor_id(), Login = login,
             Consent = as.POSIXct(NA), Logout = as.POSIXct(NA), Config = monitor_config$ID)
}

attempt_record <- function(row, received, saved, selection_hash = NULL) {
  ok <- !is.null(saved)
  if (!ok || !is.character(selection_hash) || length(selection_hash) != 1L ||
      !grepl("^[0-9a-f]{128}$", selection_hash)) selection_hash <- NA_character_
  data.frame(Participant = row$Participant, Session = row$Session, Received = received,
             Stored = if (ok) Sys.time() else as.POSIXct(NA),
             Filename = if (ok) basename(saved) else NA_character_,
             Size = if (ok) file.size(saved) else 0,
             Hash = if (ok) sub("[.]rds$", "", sub("^.*_", "", basename(saved))) else NA_character_,
             SelectionHash = unname(selection_hash))
}

monitor_login <- function(session, participant, visit, current) {
  # Carry only the record across connections, never the old Shiny session.
  row <- visit$record$row
  if (is.null(row)) row <- login_record(participant)
  row$Logout <- as.POSIXct(NA)
  attempts <- visit$record$attempts
  failures <- visit$record$failures
  directory <- monitor_period()
  path <- file.path(directory, paste0("login-", row$Session, ".rds"))
  persist <- function() {
    if (!current()) return()
    visit$record <- list(row = row, attempts = attempts, failures = failures)
    # A monitoring failure must never turn a saved donation into a failed one.
    tryCatch(write_monitor(visit$record, path),
             error = function(e) warning("Failed to save session metadata.", call. = FALSE))
  }
  persist()
  # A login and a reset on different Shiny workers can race. Only one can
  # rename "ready". If the reset won, record this login in the new period.
  for (stage in list.files(monitoring_dir, "^[.]reset-", all.files = TRUE, full.names = TRUE)) {
    ready <- file.path(stage, "ready")
    if (dir.exists(ready)) suppressWarnings(file.rename(ready, file.path(stage, "cancelled")))
  }
  visit$period <- monitor_period()
  if (visit$period != directory) {
    path <- file.path(visit$period, basename(path))
    persist()
  }
  # A server-side heartbeat distinguishes an open connection from a crashed worker.
  observe({
    if (!current()) return()
    invalidateLater(30000, session)
    if (file.exists(path)) Sys.setFileTime(path, Sys.time())
  }, domain = session)
  session$onSessionEnded(function() {
    row$Logout <<- Sys.time()
    persist()
  })
  list(consent = function() {
         if (!is.na(row$Consent)) return()
         row$Consent <<- Sys.time()
         persist()
       },
       failure = function(code) {
         event <- data.frame(Participant = row$Participant, Session = row$Session,
                             Recorded = Sys.time(), Code = code)
         failures <<- rbind(failures, event)
         persist()
       },
       submission = function(received, saved, selection_hash = NULL) {
         attempts <<- rbind(attempts, attempt_record(row, received, saved, selection_hash))
         persist()
       })
}

read_monitoring <- function(now = Sys.time(), directory = monitor_period()) {
  paths <- list.files(directory, "^login-.*[.]rds$", full.names = TRUE)
  records <- lapply(paths, read_monitor_record)
  bad <- vapply(records, is.null, logical(1))
  unreadable <- paths[bad]
  # Keep the heartbeat timestamps aligned with the remaining sessions.
  paths <- paths[!bad]
  records <- records[!bad]
  if (length(records)) {
    s <- do.call(rbind, lapply(records, "[[", "row"))
    a <- do.call(rbind, lapply(records, "[[", "attempts"))
  } else {
    s <- login_record("")[0, ]
    a <- NULL
  }
  if (is.null(a)) a <- attempt_record(login_record(""), now, NULL)[0, ]
  # Older records contain only server receipts. Derive save errors from them
  # and keep browser failures separate from successfully received envelopes.
  a$Recorded <- a$Received
  a$Code <- rep(NA_character_, nrow(a))
  a$Code[is.na(a$Stored)] <- "SAVE_FAILED"
  errors <- a[is.na(a$Stored), c("Participant", "Session", "Recorded", "Code")]
  browser <- do.call(rbind, lapply(records, "[[", "failures"))
  if (!is.null(browser)) {
    errors <- rbind(errors, browser)
    confirmed <- browser[browser$Code %in% donation_failures, ]
    if (nrow(confirmed)) {
      confirmed$Received <- confirmed$Stored <- as.POSIXct(NA)
      confirmed$Filename <- confirmed$Hash <- confirmed$SelectionHash <- NA_character_
      confirmed$Size <- 0
      a <- rbind(a, confirmed)
    }
  }
  active <- is.na(s$Logout) & file.mtime(paths) >= now - 120
  s$Duration <- as.numeric(difftime(s$Logout, s$Login, units = "secs"))
  s$Duration[active] <- as.numeric(difftime(now, s$Login[active], units = "secs"))
  s$Duration <- pmax(0, round(s$Duration))
  s$Attempts <- tabulate(match(a$Session, s$Session), nrow(s))
  s$Failures <- tabulate(match(errors$Session, s$Session), nrow(s))
  d <- a[!is.na(a$Stored), ]
  d <- d[order(d$Stored, d$Received), ]
  d$Duplicate <- duplicated(d$SelectionHash)
  d$Duplicate[is.na(d$SelectionHash)] <- NA
  d$Repeat <- duplicated(d$Participant)
  s$Donations <- tabulate(match(d$Session, s$Session), nrow(s))
  s$Size <- numeric(nrow(s))
  if (nrow(d)) {
    sizes <- tapply(d$Size, d$Session, sum)
    s$Size[match(names(sizes), s$Session)] <- sizes
  }
  s$Status <- ifelse(active, "active", ifelse(s$Donations > 0, "completed",
                     ifelse(s$Failures > 0, "failed", "incomplete")))
  configs <- list.files(directory, "^config-.*[.]rds$", full.names = TRUE)
  snapshots <- lapply(configs, read_monitor_record)
  bad <- vapply(snapshots, is.null, logical(1))
  unreadable <- c(unreadable, configs[bad])
  snapshots <- snapshots[!bad]
  history <- do.call(rbind, lapply(snapshots, function(x) {
    data.frame(Recorded = x$Recorded, Config = x$ID, x$Configuration)
  }))
  column_history <- do.call(rbind, lapply(snapshots, function(x) data.frame(Config = x$ID, x$Columns)))
  if (!length(snapshots)) {
    history <- data.frame(Recorded = as.POSIXct(character()), Config = character(),
                          monitor_config$Configuration[0, ])
    column_history <- data.frame(Config = character(), monitor_config$Columns[0, ])
  }
  s <- s[c("Participant", "Login", "Consent", "Logout", "Status", "Duration", "Attempts",
           "Donations", "Failures", "Size", "Session", "Config")]
  d <- d[c("Participant", "Stored", "Size", "Repeat", "Duplicate", "Filename", "Session", "Received", "Hash", "SelectionHash")]
  a$Failed <- is.na(a$Stored)
  a <- a[c("Participant", "Recorded", "Failed", "Code", "Received", "Stored", "Size", "Filename", "Session", "Hash", "SelectionHash")]
  tables <- list(Sessions = s[order(s$Login, decreasing = TRUE), ], Donations = d,
       Attempts = a[order(a$Recorded, decreasing = TRUE), ],
       Failures = errors[order(errors$Recorded, decreasing = TRUE), c("Participant", "Recorded", "Code", "Session")],
       Configuration = monitor_config$Configuration,
       Columns = monitor_config$Columns, History = history, ColumnHistory = column_history)
  if (length(unreadable)) attr(tables, "unreadable") <- unreadable
  tables
}

reset_monitoring <- function(directory) {
  if (!identical(directory, monitor_period())) return(list(error = "resetChanged"))
  data <- read_monitoring(directory = directory)
  if (length(attr(data, "unreadable"))) return(list(error = "resetUnreadable"))
  if (any(data$Sessions$Status == "active")) return(list(error = "resetActive"))
  if (!nrow(data$Sessions)) return(list(error = "resetEmpty"))

  # Stage both files privately. A single directory rename commits the reset.
  stage <- tempfile(".reset-", tmpdir = monitoring_dir)
  if (!dir.create(stage, mode = "0700")) stop("Cannot prepare monitoring archive.")
  on.exit(unlink(stage, recursive = TRUE))
  pending <- file.path(stage, "pending")
  ready <- file.path(stage, "ready")
  if (!dir.create(pending, mode = "0700")) stop("Cannot prepare monitoring period.")
  stamp <- format(Sys.time(), "%Y-%m-%d_%H-%M-%S", tz = "UTC")
  number <- if (directory == monitoring_dir) 1L else as.integer(sub("^period-", "", basename(directory))) + 1L
  target <- file.path(monitoring_dir, sprintf("period-%08d", number))
  name <- sprintf("MonitoringData_%s_UTC_%08d.rds", stamp, number)
  archive <- file.path(pending, name)
  config <- file.path(pending, paste0("config-", monitor_config$ID, ".rds"))
  saveRDS(data, archive)
  saveRDS(monitor_config, config)
  if (!identical(readRDS(archive), data) || !identical(readRDS(config), monitor_config)) {
    stop("Monitoring archive verification failed.")
  }

  # Allow sign-ins to cancel the reset while we check for changes.
  if (!file.rename(pending, ready)) stop("Cannot prepare monitoring period.")
  if (!identical(directory, monitor_period()) || !identical(read_monitoring(directory = directory), data)) {
    return(list(error = "resetChanged"))
  }
  if (file.exists(target) || !suppressWarnings(file.rename(ready, target))) {
    if (!dir.exists(ready) || dir.exists(target)) return(list(error = "resetChanged"))
    stop("Cannot start monitoring period.")
  }
  list(archive = file.path(target, name))
}

# Counts use the event date. Rates follow each participant's first login in the
# chosen period, even if a later session or a donation crosses a date boundary.
monitor_day <- function(x) as.Date(x, tz = default_timezone)

monitor_trends <- function(data, dates, period, cumulative) {
  bucket <- function(day) {
    if (!length(day)) return(day)
    switch(period, week = as.Date(cut(day, "week", start.on.monday = TRUE)),
           month = as.Date(format(day, "%Y-%m-01")), day)
  }
  inside <- function(x) !is.na(x) & monitor_day(x) >= dates[1] & monitor_day(x) <= dates[2]
  s <- data$Sessions
  a <- data$Attempts
  span <- bucket(dates)
  days <- seq(span[1], span[2], by = period)
  counts <- function(x) {
    n <- tabulate(match(bucket(monitor_day(x[inside(x)])), days), length(days))
    if (cumulative) cumsum(n) else n
  }
  sessions <- s[inside(s$Login), ]
  sessions <- sessions[order(sessions$Login), ]
  first <- sessions[!duplicated(sessions$Participant), ]
  unique_users <- if (cumulative) first$Login else {
    sessions$Login[!duplicated(data.frame(ID = sessions$Participant, Day = bucket(monitor_day(sessions$Login))))]
  }
  totals <- data.frame(Date = days, Logins = counts(s$Login), Participants = counts(unique_users),
                       Consent = counts(s$Consent), Received = counts(a$Received),
                       Stored = counts(a$Stored), Failed = counts(data$Failures$Recorded))
  stages <- list(Participants = first$Participant, Consent = sessions$Participant[!is.na(sessions$Consent)],
                 Received = a$Participant[!is.na(a$Received) & a$Session %in% sessions$Session],
                 Stored = sessions$Participant[sessions$Donations > 0])
  reached <- vapply(stages, function(ids) length(unique(ids)), integer(1))
  cohort <- lapply(stages, function(ids) counts(first$Login[first$Participant %in% ids]))
  rates <- data.frame(Date = days, lapply(cohort[-1], function(x) {
    ifelse(cohort$Participants > 0, 100 * x / cohort$Participants, NA_real_)
  }))
  list(counts = totals, rates = rates, funnel = reached)
}
