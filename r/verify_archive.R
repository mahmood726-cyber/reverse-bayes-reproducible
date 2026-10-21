# From the archive root: Rscript r/verify_archive.R [--write]
# Safe to source: the command-line entry point runs only in script mode.
archive_files <- function() {
  files <- list.files(".", recursive = TRUE, all.files = TRUE, no.. = TRUE,
                      include.dirs = FALSE)
  files <- files[!grepl("^(\\.git|\\.validate-work)/", files) &
                   files != "SOURCE_SHA256.json"]
  sort(files, method = "radix")
}

archive_hashes <- function(files) {
  hashes <- unname(tools::sha256sum(files))
  if (length(hashes) != length(files) || anyNA(hashes) ||
      any(!grepl("^[[:xdigit:]]{64}$", hashes))) {
    stop("Could not SHA-256 hash every archive file", call. = FALSE)
  }
  setNames(tolower(hashes), files)
}

verify_archive <- function(write = FALSE) {
  files <- archive_files()
  if (!length(files)) stop("Empty archive inventory", call. = FALSE)
  if (isTRUE(write)) {
    jsonlite::write_json(as.list(archive_hashes(files)), "SOURCE_SHA256.json",
                         auto_unbox = TRUE, pretty = TRUE)
    cat(sprintf("Source SHA-256 inventory written: %d files\n", length(files)))
    return(invisible(length(files)))
  }
  pins <- jsonlite::fromJSON("SOURCE_SHA256.json", simplifyVector = FALSE)
  keys <- names(pins)
  if (!is.list(pins) || is.null(keys) || anyDuplicated(keys) ||
      !setequal(files, keys) || length(files) != length(pins)) {
    stop("Source inventory mismatch: missing ",
         paste(utils::head(setdiff(keys, files), 5L), collapse = ", "),
         "; extra ", paste(utils::head(setdiff(files, keys), 5L), collapse = ", "),
         "; inventory must be an object with unique file keys", call. = FALSE)
  }
  valid_hash <- vapply(pins, function(x) {
    is.character(x) && length(x) == 1L && !is.na(x) &&
      grepl("^[0-9a-f]{64}$", x)
  }, logical(1))
  if (!all(valid_hash)) stop("Invalid SHA-256 inventory value", call. = FALSE)
  hashes <- archive_hashes(files)
  expected <- vapply(pins[files], identity, "")
  bad <- files[unname(hashes) != unname(expected)]
  if (length(bad)) {
    stop("Input SHA-256 mismatch: ",
         paste(utils::head(bad, 5L), collapse = ", "), call. = FALSE)
  }
  cat(sprintf("Input SHA-256 checks PASS: %d files\n", length(files)))
  invisible(length(files))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) && !identical(args, "--write")) {
    stop("Usage: Rscript r/verify_archive.R [--write]", call. = FALSE)
  }
  source("r/versions.R")
  check_versions(installed_versions())
  verify_archive(write = identical(args, "--write"))
}
