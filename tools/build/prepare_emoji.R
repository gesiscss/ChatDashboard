# Pack the public dictionary into one local file. Looking up individual images
# over HTTP during analysis would reveal which emoji appear in a chat.
args <- commandArgs(TRUE)
dictionary <- read.csv(args[1], fileEncoding = "UTF-8")
symbols <- unique(dictionary$R.native[!dictionary$status %in% c("minimally-qualified", "unqualified")])
paths <- list.files(args[2], pattern = "[.]png$", full.names = TRUE)
# Twemoji omits some variation selectors in filenames.
keys <- function(x) gsub("-fe0f", "", x, fixed = TRUE)
names(paths) <- keys(tools::file_path_sans_ext(basename(paths)))
ids <- vapply(symbols, function(s) paste(sprintf("%x", utf8ToInt(s)), collapse = "-"), "")
files <- setNames(paths[keys(ids)], symbols)
# WhatsR maps aliases such as XW and the Welsh subdivision flag to one
# description. Resolve against that canonical artwork before packing.
source(args[4])
by_name <- extra_icons()
present <- files[!is.na(files)]
descriptions <- setNames(dictionary$Desc, dictionary$R.native)
by_name[descriptions[names(present)]] <- lapply(present, function(path) {
  readBin(path, "raw", n = file.size(path))
})
missing <- setdiff(dictionary$Desc, names(by_name))
if (length(missing)) stop("Missing emoji artwork: ", paste(missing, collapse = ", "))
icons <- setNames(by_name[descriptions[symbols]], symbols)
# WhatsR's plot resolves alternative encodings to a canonical description.
# Verify the mapping for every dictionary entry and decode every image.
normalize <- function(x) gsub("\ufe0f", "", x, fixed = TRUE)
canonical <- match(normalize(dictionary$R.native), normalize(symbols))
stopifnot(!anyNA(canonical), !anyDuplicated(normalize(symbols)),
          all(dictionary$Desc == descriptions[symbols[canonical]]))
valid <- vapply(icons, function(bytes) {
  pixels <- png::readPNG(bytes, native = TRUE)
  all(dim(pixels) == 72L) && any(bitwShiftR(pixels, 24) > 0) &&
    length(unique(c(pixels))) > 1L
}, logical(1))
stopifnot(all(valid))
saveRDS(icons, args[3], compress = FALSE, version = 2)
