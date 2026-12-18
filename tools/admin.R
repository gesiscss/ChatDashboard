# The dashboard is built only for the authenticated research account.
admin_label <- function(keys) unname(admin_text[paste0("admin.", keys)])
admin_choices <- function(keys) setNames(keys, admin_label(keys))

admin_ui <- function() {
  label <- admin_label
  panel <- function(id, title = id) {
    tags$section(class = "cd-card admin-table",
      tags$div(class = "admin-heading", h2(label(title)),
        downloadButton(paste0("get", id), label("download"))),
      DT::DTOutput(paste0("show", id)))
  }
  tags$div(id = "cd-admin", lang = display_locale,
    tags$header(class = "admin-heading",
      tags$div(class = "admin-brand", tags$img(src = "images/logo.png", alt = "WhatsR"), h1(label("title"))),
      tags$div(actionButton("refreshAdmin", label("refresh"), icon("rotate")),
               downloadButton("getMonitoring", label("all")),
               actionButton("resetMonitoring", label("reset")))),
    tags$main(
      tags$div(class = "admin-time", textOutput("adminUpdated", inline = TRUE)),
      uiOutput("adminReadErrors"),
      tabsetPanel(id = "adminTabs",
        tabPanel(label("overview"), value = "overview",
          uiOutput("adminCards"),
          tags$p(class = "admin-note", label("statsHelp")),
          tags$section(class = "cd-card admin-trends",
            h2(label("trends")),
            tags$div(class = "admin-controls",
              dateRangeInput("adminDates", label("range"), format = "dd.mm.yyyy", weekstart = 1,
                             language = display_locale, separator = display_text[56]),
              selectInput("adminPeriod", label("interval"), admin_choices(c("day","week","month")),
                          selectize = FALSE),
              selectInput("adminMode", label("mode"), admin_choices(c("counts","rates")), selectize = FALSE),
              checkboxInput("adminCumulative", label("cumulative"))),
            uiOutput("adminMetricChoices"),
            tags$div(class = "admin-charts",
              tags$div(plotOutput("adminPlot", height = "300px"),
                       tags$p(class = "admin-note", textOutput("adminExplanation", inline = TRUE))),
              tags$div(h3(label("funnel")), uiOutput("adminFunnel"), tags$p(label("cohorts")))))),
        tabPanel(label("Sessions"), value = "sessions",
          tags$p(class = "admin-note", label("durationHelp")), panel("Sessions"),
          tags$p(class = "admin-note", label("failureHelp")), panel("Failures")),
        tabPanel(label("Donations"), value = "donations",
          uiOutput("adminDuplicates"), tags$p(class = "admin-note", label("hashHelp")),
          panel("Donations"), tags$p(class = "admin-note", label("attemptHelp")), panel("Attempts")),
        tabPanel(label("Configuration"), value = "config",
          uiOutput("adminReadiness"), panel("Configuration"), panel("Columns"),
          panel("History"), panel("ColumnHistory"))
      )))
}

admin_percent <- function(n, total) {
  if (total == 0) return("—")
  paste0(format(round(100 * n / total, 1), trim = TRUE), "%")
}

admin_cards <- function(data) {
  s <- data$Sessions
  d <- data$Donations
  people <- length(unique(s$Participant))
  donors <- length(unique(d$Participant))
  repeat_count <- length(unique(d$Participant[d$Repeat]))
  median_time <- round(median(s$Duration[!is.na(s$Logout)]))
  if (is.na(median_time)) median_time <- NULL
  stats <- list(Participants = people, Logins = nrow(s), active = sum(s$Status == "active"),
                Stored = nrow(d), conversion = admin_percent(donors, people),
                repeats = paste0(repeat_count, " (", admin_percent(repeat_count, donors), ")"),
                median = if (is.null(median_time)) "—" else
                  sprintf("%d:%02d", floor(median_time / 60), round(median_time) %% 60),
                storage = format(structure(sum(d$Size), class = "object_size"), units = "auto"))
  tags$div(class = "admin-cards", lapply(names(stats), function(key) {
    tags$div(class = "cd-card", tags$span(admin_label(key)), tags$strong(stats[[key]]))
  }))
}

admin_funnel <- function(stages) {
  tags$div(class = "admin-funnel", lapply(names(stages), function(key) {
    amount <- stages[[key]]
    share <- if (stages[1] > 0) amount / stages[1] else 0
    tags$div(tags$div(class = "admin-heading", tags$span(admin_label(key)),
                      tags$strong(amount, " (", admin_percent(amount, stages[1]), ")")),
             tags$div(class = "admin-track", tags$div(style = sprintf("width:%.3f%%", 100 * share))))
  }))
}

admin_plot <- function(series, metrics, rates) {
  palette <- c(Logins = "#214563", Participants = "#107254", Consent = "#A05718",
               Received = "#7655AD", Stored = "#00818D", Failed = "#C24143")
  metrics <- intersect(names(palette), intersect(names(series), metrics))
  validate(need(length(metrics) > 0, admin_label("pick")))
  frame <- do.call(rbind, lapply(metrics, function(key) {
    data.frame(Date = series$Date, Metric = key, Value = series[[key]])
  }))
  validate(need(any(is.finite(frame$Value)), admin_label("empty")))
  plot <- ggplot2::ggplot(frame, ggplot2::aes(x = Date, y = Value, colour = Metric, group = Metric)) +
    ggplot2::scale_colour_manual(values = palette, breaks = metrics, labels = admin_label(metrics)) +
    ggplot2::scale_x_date(date_labels = "%d.%m.%y",
                          breaks = series$Date[unique(round(seq(1, nrow(series), length.out = 5)))]) +
    ggplot2::scale_y_continuous(limits = if (rates) c(0, 100) else c(0, NA),
                                breaks = function(x) Filter(function(y) y == round(y), pretty(x)),
                                labels = if (rates) function(x) paste0(x, "%") else ggplot2::waiver()) +
    ggplot2::labs(x = NULL, y = NULL, colour = NULL) +
    ggplot2::theme_minimal(base_size = 12) +
    ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank(),
                   axis.text.x = ggplot2::element_text(angle = 25, hjust = 1)) +
    ggplot2::guides(colour = ggplot2::guide_legend(ncol = 2))
  if (length(series$Date) > 1) plot <- plot + ggplot2::geom_line(linewidth = 1, na.rm = TRUE)
  plot + ggplot2::geom_point(size = 2.4, na.rm = TRUE)
}

admin_table <- function(data) {
  text <- function(name) unname(copy_text[paste0("table.", name)])
  language <- as.list(setNames(text(c("search","lengthMenu","info","infoEmpty","infoFiltered",
                                      "emptyTable","zeroRecords")),
                               c("search","lengthMenu","info","infoEmpty","infoFiltered",
                                 "emptyTable","zeroRecords")))
  language$paginate <- list(previous = text("previous"), "next" = text("next"),
                            first = text("first"), last = text("last"))
  labels <- admin_label(names(data))
  labels[names(data) == "Stored"] <- admin_label("savedAt")
  labels[names(data) == "Received"] <- admin_label("receivedAt")
  labels[names(data) == "Failed"] <- admin_label("failedAttempt")
  labels[names(data) == "Failures"] <- admin_label("Failed")
  order_cols <- list()
  for (key in names(data)) {
    value <- data[[key]]
    if (inherits(value, "POSIXct")) {
      # Sort the localized dates by their underlying instant.
      pos <- match(key, names(data)) - 1L
      order_cols <- c(order_cols, list(list(targets = pos, orderData = ncol(data)),
                                       list(targets = ncol(data), visible = FALSE, searchable = FALSE)))
      data[[paste0(key, "Unix")]] <- as.numeric(value)
      labels <- c(labels, key)
      data[[key]] <- ifelse(is.na(value), "", format(value, "%d.%m.%Y %H:%M:%S", tz = default_timezone))
    } else if (is.logical(value)) {
      data[[key]] <- ifelse(value, admin_label("yes"), admin_label("no"))
    } else if (key == "Status") {
      data[[key]] <- admin_label(ifelse(value == "active", "inProgress", value))
    } else if (key == "Code") {
      present <- !is.na(value)
      data[[key]][present] <- paste(admin_label(value[present]), paste0("(", value[present], ")"))
    }
  }
  DT::datatable(data, rownames = FALSE, colnames = labels, escape = TRUE,
                options = list(order = list(), columnDefs = order_cols, scrollX = TRUE,
                               language = language, pageLength = 10))
}

admin_server <- function(input, output, session, auth) {
  authorized <- function() req(isTRUE(auth$cd_admin), identical(auth$user, admin_username))
  confirmation <- reactiveVal(NULL)
  archive <- reactiveVal(NULL)
  # A snapshot keeps every table and download consistent until the next refresh.
  snapshot <- eventReactive(list(input$refreshAdmin, archive()), {
    authorized()
    now <- Sys.time()
    directory <- monitor_period()
    list(time = now, directory = directory, data = read_monitoring(now, directory))
  }, ignoreNULL = FALSE)
  data <- reactive({
    authorized()
    snapshot()$data
  })
  output$adminUpdated <- renderText({
    paste(admin_label("updated"), format(snapshot()$time, "%d.%m.%Y %H:%M:%S", tz = default_timezone),
          default_timezone)
  })
  output$adminReadErrors <- renderUI({
    files <- attr(data(), "unreadable")
    if (!length(files)) return(NULL)
    tags$div(class = "alert alert-danger", role = "alert",
             tags$strong(admin_label("incompleteStats")),
             tags$p(admin_label("resetUnreadable")),
             tags$ul(lapply(files, function(path) tags$li(tags$code(path)))))
  })
  output$adminCards <- renderUI(admin_cards(data()))
  output$adminDuplicates <- renderUI({
    duplicates <- na.omit(data()$Donations$Duplicate)
    tags$p(class = "admin-duplicates", admin_label("duplicates"), " ",
           tags$strong(sum(duplicates), " (", admin_percent(sum(duplicates), length(duplicates)), ")"))
  })
  output$adminReadiness <- renderUI({
    input$refreshAdmin
    available <- c(save = save_to_server, public = !is.null(public_key),
                   browser = !length(browser_file_problems()))
    tags$div(class = "admin-cards", lapply(names(available), function(key) {
      tags$div(class = "cd-card", tags$span(admin_label(key)),
               tags$strong(admin_label(if (available[[key]]) "yes" else "no")))
    }))
  })
  observeEvent(snapshot(), {
    today <- monitor_day(snapshot()$time)
    updateDateRangeInput(session, "adminDates",
                         start = min(today, monitor_day(data()$Sessions$Login)), end = today)
  }, once = TRUE)
  output$adminMetricChoices <- renderUI({
    keys <- if (identical(input$adminMode, "rates")) c("Consent","Received","Stored") else
      c("Logins","Participants","Consent","Received","Stored","Failed")
    checkboxGroupInput("adminMetrics", NULL, admin_choices(keys),
                       selected = intersect(keys, c("Logins","Consent","Received","Stored")), inline = TRUE)
  })
  series <- reactive({
    dates <- req(input$adminDates)
    period <- req(input$adminPeriod)
    req(length(dates) == 2, !anyNA(dates), dates[1] <= dates[2], period %in% c("day","week","month"))
    monitor_trends(data(), dates, period, isTRUE(input$adminCumulative))
  })
  output$adminPlot <- renderPlot({
    mode <- req(input$adminMode)
    req(mode %in% c("counts","rates"))
    admin_plot(series()[[mode]], input$adminMetrics, mode == "rates")
  }, res = 96)
  output$adminFunnel <- renderUI(admin_funnel(series()$funnel))
  output$adminExplanation <- renderText({
    admin_label(if (identical(input$adminMode, "rates")) "rateHelp" else "countHelp")
  })

  for (name in c("Sessions","Donations","Attempts","Failures","Configuration","Columns","History","ColumnHistory")) {
    local({
      key <- name
      output[[paste0("show", key)]] <- DT::renderDT(admin_table(data()[[key]]), server = FALSE)
      output[[paste0("get", key)]] <- downloadHandler(
        filename = paste0(key, ".rds"),
        content = function(file) {
          authorized()
          saveRDS(data()[[key]], file)
        })
    })
  }
  output$getMonitoring <- downloadHandler(
    filename = "MonitoringData.rds",
    content = function(file) {
      authorized()
      saveRDS(data(), file)
    })

  observeEvent(input$resetMonitoring, {
    authorized()
    if (length(attr(data(), "unreadable"))) {
      showNotification(admin_label("resetUnreadable"), type = "error")
      return()
    }
    confirmation(snapshot()$directory)
    showModal(modalDialog(
      title = admin_label("resetTitle"), admin_label("resetHelp"),
      footer = tagList(actionButton("cancelReset", admin_label("cancel")),
                       actionButton("confirmReset", admin_label("reset"), class = "btn-danger")),
      easyClose = FALSE
    ))
  })
  observeEvent(input$cancelReset, {
    confirmation(NULL)
    removeModal()
  })
  observeEvent(input$confirmReset, {
    authorized()
    directory <- req(confirmation())
    confirmation(NULL)
    removeModal()
    result <- tryCatch(reset_monitoring(directory), error = function(e) {
      warning(conditionMessage(e), call. = FALSE)
      list(error = "resetFailed")
    })
    if (!is.null(result$error)) {
      showNotification(admin_label(result$error), type = "error", duration = NULL)
      return()
    }
    archive(result$archive)
    today <- monitor_day(Sys.time())
    updateDateRangeInput(session, "adminDates", start = today, end = today)
    showModal(modalDialog(
      title = admin_label("resetDone"),
      tags$p(admin_label("resetSaved")), tags$p(tags$code(result$archive)),
      footer = tagList(modalButton(admin_label("close")),
                       downloadButton("getArchive", admin_label("downloadArchive")))
    ))
  })
  output$getArchive <- downloadHandler(
    filename = function() basename(req(archive())),
    content = function(file) {
      authorized()
      stopifnot(file.copy(req(archive()), file, overwrite = TRUE))
    })
}
