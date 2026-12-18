# Source from the ChatDashboard folder on the researcher's computer.

generate_keys <- function(directory) {
  if (file.exists(directory)) stop("Choose a new key directory.")
  key <- openssl::rsa_keygen(3072)
  if (!dir.create(directory, recursive = TRUE, mode = "0700")) stop("Cannot create key directory.")
  private <- file.path(directory, "researcher.private.pem")
  public <- file.path(directory, "researcher-public.pem")
  openssl::write_pem(key, private)
  Sys.chmod(private, "0600")
  writeLines(trimws(openssl::write_pem(key$pubkey)), public)
  invisible(public)
}

# Only open the server-created envelope here. Leave the recovered RDS unopened.
decrypt_donation <- function(file, private_key, output, verify_existing = FALSE) {
  if (package_version(getNamespaceVersion("openssl")) < "3.0.0") {
    stop("Recovery requires the R package openssl >= 3.0.0. Update it and restart R.")
  }
  existing <- file.exists(output)
  if (existing && !verify_existing) stop("Choose a new output file.")
  envelope <- readRDS(file)
  stopifnot(is.raw(envelope$data), is.raw(envelope$iv), is.raw(envelope$session))
  bytes <- openssl::decrypt_envelope(envelope$data, envelope$iv, envelope$session,
                                     key = openssl::read_key(private_key), cipher = "gcm")
  if (existing) {
    if (!isTRUE(file.size(output) == length(bytes)) ||
        !identical(readBin(output, "raw", n = length(bytes)), bytes)) {
      stop("Existing file differs from the decrypted donation.")
    }
    return(invisible(NULL))
  }

  tmp <- tempfile("donation-", tmpdir = dirname(output), fileext = ".tmp")
  con <- file(tmp, open = "wxb")
  on.exit(unlink(tmp))
  tryCatch({
    Sys.chmod(tmp, "0600")
    writeBin(bytes, con)
  }, finally = close(con))
  if (!isTRUE(file.size(tmp) == length(bytes))) stop("Incomplete write.")

  # A hard link gives the finished file its final name without replacing a
  # file created by another process during decryption.
  if (!file.link(tmp, output)) {
    stop("Could not create the final file. Check for an existing file or use a folder that supports hard links.")
  }
  invisible(output)
}

decrypt_donations <- function(downloads, private_key) {
  files <- list.files(downloads, pattern = "[.]rds$", full.names = TRUE)
  if (!length(files)) stop("No encrypted .rds files found in ", downloads)
  key <- openssl::read_key(private_key)
  decrypted <- file.path(downloads, "Decrypted")
  if (!dir.exists(decrypted) && !dir.create(decrypted, mode = "0700")) {
    stop("Cannot create ", decrypted)
  }

  recovered <- verified <- 0L
  failures <- character()
  for (file in files) {
    output <- file.path(decrypted, basename(file))
    result <- tryCatch(
      decrypt_donation(file, key, output, verify_existing = TRUE),
      error = identity
    )
    if (inherits(result, "error")) {
      failures[basename(file)] <- conditionMessage(result)
    } else if (is.null(result)) {
      verified <- verified + 1L
    } else {
      recovered <- recovered + 1L
    }
  }

  cat("Encrypted donations:    ", length(files), "\n",
      "Successfully decrypted: ", recovered, "\n",
      "Already decrypted:      ", verified, "\n",
      "Failed:                 ", length(failures), "\n", sep = "")
  if (length(failures)) {
    cat("\nFailed files:\n")
    for (name in names(failures)) cat(name, " - ", failures[[name]], "\n", sep = "")
  }
  invisible(failures)
}
