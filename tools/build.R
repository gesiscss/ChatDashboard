# Run source("tools/build.R") from the project root.
build_dashboard <- function() {
  root <- normalizePath(".")
  build_dir <- file.path(root, "tools", "build")
  vendor <- file.path(root, "www", "local", "vendor")
  repo <- file.path(vendor, "repo", "bin", "emscripten", "contrib", "4.6")
  dir.create(repo, recursive = TRUE, showWarnings = FALSE)
  work <- tempfile("chatdashboard-")
  dir.create(work)
  on.exit(unlink(work, recursive = TRUE))
  old <- options(timeout = max(600, getOption("timeout")))
  on.exit(options(old), add = TRUE)

  fetch <- function(url, path, digest) {
    verified <- function(path) {
      if (!file.exists(path)) return(FALSE)
      con <- file(path, "rb")
      on.exit(close(con))
      as.character(openssl::sha256(con)) == digest
    }
    if (verified(path)) return(invisible(NULL))
    tmp <- tempfile(tmpdir = work)
    for (attempt in 1:3) {
      status <- try(download.file(url, tmp, mode = "wb", quiet = TRUE), silent = TRUE)
      if (isTRUE(status == 0)) break
      Sys.sleep(attempt)
    }
    if (!isTRUE(status == 0)) stop("Download failed: ", url)
    if (!verified(tmp)) stop("Checksum mismatch: ", basename(path))
    if (!file.copy(tmp, path, overwrite = TRUE)) stop("Cannot write ", path)
    unlink(tmp)
  }

  message("Checking local WebAssembly packages...")
  packages <- read.table(file.path(build_dir, "wasm.sha256"), col.names = c("sha", "file"))
  for (i in seq_len(nrow(packages))) {
    name <- packages$file[i]
    fetch(paste0("https://repo.r-wasm.org/bin/emscripten/contrib/4.6/", name),
          file.path(repo, name), packages$sha[i])
  }
  index <- read.dcf(file.path(build_dir, "PACKAGES"))
  rownames(index) <- index[, "Package"]
  saveRDS(index, file.path(repo, "PACKAGES.rds"), version = 2)

  message("Preparing webR and WhatsR...")
  setwd(work)
  on.exit(setwd(root), add = TRUE, after = FALSE)
  fetch("https://registry.npmjs.org/webr/-/webr-0.6.1.tgz", "webr.tgz",
        "f9b59c8e179f2348110d74c6422f672912ada2df27ce32a902bfb4f3610de89b")
  fetch("https://api.github.com/repos/gesiscss/WhatsR/tarball/v1.1.0", "source.tar.gz",
        "1bc42dcff80a7a0f2434bd87e9fc0214ae0a5396d4e4fc97aba66e23f5b0cd94")
  untar("webr.tgz")
  untar("source.tar.gz")
  runtime <- file.path(vendor, "webr")
  dir.create(runtime, showWarnings = FALSE)
  assets <- c("vfs", "R.js", "R.wasm", "webr.js", "webr-worker.js", "libRblas.so", "libRlapack.so")
  stopifnot(all(file.copy(c(file.path("package/dist", assets), "package/LICENSE.md"),
                          runtime, recursive = TRUE, overwrite = TRUE)))

  run_r <- function(program, args) {
    if (.Platform$OS.type == "windows") program <- paste0(program, ".exe")
    if (system2(file.path(R.home("bin"), program), shQuote(args)) != 0L)
      stop(program, " failed.")
  }
  dir.create("library")
  run_r("R", c("CMD", "INSTALL", "--no-byte-compile", "--no-test-load", "-l", "library",
               Sys.glob("gesiscss-WhatsR-*")))

  # Bundle the complete artwork so the browser never requests individual emoji.
  message("Packing emoji artwork...")
  fetch("https://codeload.github.com/jdecked/twemoji/tar.gz/refs/tags/v17.0.2", "twemoji.tar.gz",
        "3678d74fc4e793b76cbc810c77195d08877b97afdcc9e8f1a812579d854dccc8")
  artwork <- "twemoji-17.0.2"
  files <- untar("twemoji.tar.gz", list = TRUE)
  untar("twemoji.tar.gz", tar = "internal", files = grep("/(assets/72x72/.*[.]png|LICENSE-GRAPHICS|README[.]md)$",
                                      files, value = TRUE))
  dir.create("emoji")
  stopifnot(all(file.copy(file.path(artwork, c("LICENSE-GRAPHICS", "README.md")), "emoji")))
  run_r("Rscript", c(file.path(build_dir, "prepare_emoji.R"),
                     "library/WhatsR/extdata/parser/EmojiDictionary.csv",
                     file.path(artwork, "assets/72x72"), "emoji/icons.rds",
                     file.path(build_dir, "generate_missing_emoji.R")))
  tar("WhatsR.tar", c("library/WhatsR", "emoji"), tar = "internal")
  stopifnot(file.copy("WhatsR.tar", vendor, overwrite = TRUE))
  message("ChatDashboard browser assets ready.")
}

build_dashboard()
