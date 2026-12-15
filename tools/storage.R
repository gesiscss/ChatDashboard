public_spki <- function(path) {
  if (!file.exists(path)) return(NULL)
  pem <- readLines(path, warn = FALSE)
  stopifnot(identical(pem[1], "-----BEGIN PUBLIC KEY-----"),
            identical(tail(pem, 1), "-----END PUBLIC KEY-----"))
  key <- openssl::read_pubkey(paste(pem, collapse = "\n"))
  stopifnot(inherits(key, "rsa"), key$size == 3072)
  openssl::base64_encode(openssl::write_der(key))
}

donation_file_id <- function(participant) {
  gsub("[^[:alnum:]_.@-]", "_", participant)
}

store_closing_reasons <- function(row, directory) {
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  stem <- sprintf("CLOSING_REASONS_%s_%s", row$ID, row$timestamp)
  path <- file.path(directory, paste0(stem, ".csv"))
  # Reserve the name exclusively, including when two sessions submit together.
  con <- tryCatch(
    suppressWarnings(file(path, open = "wx", encoding = "UTF-8")),
    error = function(e) {
      if (!file.exists(path)) stop(e)
      unique_path <- tempfile(paste0(stem, "_"), tmpdir = directory, fileext = ".csv")
      file(unique_path, open = "wx", encoding = "UTF-8")
    }
  )
  on.exit(close(con))
  write.csv(row, file = con, row.names = FALSE)
}

# Store only the three raw vectors expected by openssl::decrypt_envelope().
# The server never deserializes a participant's RDS or receives their source filename.
store_donation <- function(x, directory, participant, max_bytes) {
  stopifnot(is.list(x), identical(sort(names(x)), c("data", "iv", "session")))
  decode <- function(s, min_size, max_size = min_size) {
    stopifnot(is.character(s), length(s) == 1L, !is.na(s),
              nchar(s, "bytes") <= 4 * ceiling(max_size / 3))
    bytes <- openssl::base64_decode(s)
    stopifnot(length(bytes) >= min_size, length(bytes) <= max_size,
              identical(openssl::base64_encode(bytes), s))
    bytes
  }
  envelope <- list(iv = decode(x$iv, 12), session = decode(x$session, 384),
                   data = decode(x$data, 17, max_bytes))

  id <- donation_file_id(participant)
  name <- sprintf("%s_%s_%s.rds", id, format(Sys.time(), "%Y-%m-%d_%H-%M-%S"),
                  as.character(openssl::sha512(envelope$data)))
  dir.create(directory, recursive = TRUE, showWarnings = FALSE, mode = "0700")
  dest <- file.path(directory, name)
  tmp <- tempfile(tmpdir = directory)
  on.exit(unlink(tmp))
  saveRDS(envelope, tmp, compress = FALSE)
  if (file.exists(dest) || !file.rename(tmp, dest)) stop("Storage failed")
  invisible(dest)
}
