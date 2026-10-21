# From the assembled archive root: Rscript validate.R
# No package installation; all fresh outputs stay in .validate-work/.
start <- proc.time()[["elapsed"]]
work <- ".validate-work"
if (file.exists(work) || dir.exists(work)) {
  stop("Existing .validate-work refused (stale-result guard); move it aside before a new full run",
       call. = FALSE)
}

cat("Step 1: exact R/package versions\n")
source("r/versions.R")
cat(".libPaths():\n")
print(.libPaths())
cat(R.version.string, "\n", sep = "")
actual <- installed_versions()
print(actual)
check_versions(actual)
cat("Version check PASS\n")

cat("Step 2: complete source SHA-256 inventory\n")
verifier <- new.env(parent = globalenv())
sys.source("r/verify_archive.R", envir = verifier)
verifier$verify_archive()
if (!dir.create(work)) stop("Cannot create .validate-work", call. = FALSE)

read_json <- function(path) jsonlite::fromJSON(path, simplifyVector = FALSE)
write_json <- function(value, path) {
  jsonlite::write_json(value, path, auto_unbox = TRUE, digits = I(17),  # exact round trip
                       null = "null", na = "null", pretty = FALSE)
}
same_bytes <- function(a, b) {
  sizes <- file.info(c(a, b))$size
  if (anyNA(sizes) || sizes[1L] != sizes[2L]) return(FALSE)
  left <- file(a, open = "rb")
  on.exit(close(left), add = TRUE)
  right <- file(b, open = "rb")
  on.exit(close(right), add = TRUE)
  repeat {
    x <- readBin(left, what = "raw", n = 65536L)
    y <- readBin(right, what = "raw", n = 65536L)
    if (!identical(x, y)) return(FALSE)
    if (!length(x)) return(TRUE)
  }
}

cat("Step 3: fresh corpus rebuild\n")
builder <- new.env(parent = globalenv())
sys.source("r/build_corpus.R", envir = builder)
corpus_path <- file.path(work, "corpus.json")
write_json(builder$build_corpus(), corpus_path)
if (!same_bytes(corpus_path, "data/corpus.json")) {
  stop("Fresh corpus is not byte-identical to data/corpus.json", call. = FALSE)
}
corpus <- read_json(corpus_path)
cat("Corpus byte equality PASS\n")

cat("Step 4: fresh oracle for every valid configuration and page_default\n")
oracle_env <- new.env(parent = globalenv())
sys.source("r/oracle.R", envir = oracle_env)
reference <- list()
for (cfg in corpus$configs) {
  if (!identical(cfg$expect, "valid")) next
  if (is.null(cfg$id) || cfg$id == "__page_default__" ||
      cfg$id %in% names(reference)) stop("Invalid or duplicate oracle id")
  reference[[cfg$id]] <- oracle_env$oracle(cfg)
}
reference[["__page_default__"]] <- oracle_env$oracle(corpus$page_default)
reference_path <- file.path(work, "reference.json")
write_json(list(versions = as.list(actual), reference = reference), reference_path)
fresh <- read_json(reference_path)
if (!identical(fresh, read_json("data/reference.json"))) {
  stop("Fresh oracle differs from data/reference.json", call. = FALSE)
}
cat(sprintf("Reference equality PASS: %d configurations including page_default\n",
            length(fresh$reference)))

cat("Step 5: page re-capture when node is available\n")
variants <- c("original", "fixed")
archived <- setNames(lapply(variants, function(v) {
  read_json(file.path("captures", paste0("app_", v, ".json")))
}), variants)
node <- Sys.which("node")
if (!nzchar(node)) {
  cat("node not found: re-capture SKIPPED (archived captures used)\n")
} else {
  for (v in variants) {
    output <- file.path(work, paste0("app_", v, ".json"))
    args <- c("bench/harness.js", file.path("app", v), "data/corpus.json", output)
    status <- system2(node, args = shQuote(args))
    if (!identical(as.integer(status), 0L) || !file.exists(output)) {
      stop("Node re-capture failed for ", v, " (exit status ", status, ")",
           call. = FALSE)
    }
    recaptured <- read_json(output)
    if (is.null(recaptured$captures) ||
        !identical(recaptured$captures, archived[[v]]$captures)) {
      stop("Re-captured captures differ for ", v, call. = FALSE)
    }
    cat("Re-capture equality PASS: ", v, "\n", sep = "")
  }
}

cat("Step 6: archived page gates against the fresh reference\n")
gate_env <- new.env(parent = globalenv())
sys.source("r/gate.R", envir = gate_env)
expected <- read_json("EXPECTED.json")
is_count <- function(x) {
  is.numeric(x) && length(x) == 1L && is.finite(x) && x >= 0 && x == floor(x)
}
# PREREG deviation 4: the verdict is on assessable checks (all checks except the tau_s checks of the exact-tie inputs,
# defined from R); the pre-registered all-check count is also printed and pinned in EXPECTED.json.
gate_pass <- function(result) {
  isTRUE(result$coverage_ok) && isTRUE(result$assessable_pass) &&
    all(result$checks$pass[result$checks$assessable])
}
results <- list()
for (v in variants) {
  result <- gate_env$gate(corpus, fresh, archived[[v]],
                          if (v == "original") "Original page" else "Fixed page")
  results[[v]] <- result
  for (group in unique(result$checks$group)) {
    keep <- result$checks$group == group
    cat(v, " ", group, ": ", sum(result$checks$pass[keep]), "/", sum(keep),
        " checks pass\n", sep = "")
  }
  cat(result$final_line, "\n", sep = "")
  cat(result$assessable_line, "\n", sep = "")
  counts <- expected[[v]]
  if (!is.list(counts) || !is_count(counts$passed) || !is_count(counts$n) ||
      counts$passed > counts$n || result$passed != counts$passed || result$n != counts$n ||
      !identical(as.numeric(c(result$passed_assessable, result$n_assessable)),
                 as.numeric(c(counts$passed_assessable, counts$n_assessable)))) {
    stop("Gate counts differ from EXPECTED.json for ", v, call. = FALSE)
  }
  if (!isTRUE(result$coverage_ok)) {
    stop("Keyed coverage failed for ", v, call. = FALSE)
  }
}
if (!gate_pass(results$fixed)) stop("Fixed page must GATE PASS", call. = FALSE)
cat("Expected original/fixed counts and fixed GATE PASS confirmed\n")

cat("Step 7: planted defects in independent in-memory fixed captures\n")
valid <- Filter(function(cfg) identical(cfg$expect, "valid"), corpus$configs)
valid_ids <- vapply(valid, function(cfg) cfg$id, "")
significant_ids <- valid_ids[vapply(valid_ids, function(id) {
  isTRUE(fresh$reference[[id]]$significant)
}, logical(1))]
if (!length(valid_ids) || !length(significant_ids)) {
  stop("Planted checks require valid and significant configurations", call. = FALSE)
}
require_plant_failure <- function(capture, name) {
  result <- gate_env$gate(corpus, fresh, capture, paste("Planted", name))
  failing <- sum(!result$checks$pass)
  if (gate_pass(result) || failing < 1L) {
    stop("Planted ", name, " unexpectedly passed the gate", call. = FALSE)
  }
  cat(sprintf("Planted %s: gate FAIL as required (%d failing checks)\n", name, failing))
}
# R's copy-on-modify semantics leave the archived fixed capture unchanged.
planted <- archived$fixed
# Plant on the largest assessable tau_s (exact-tie inputs excluded): |app - R|/max(1, |R|) then equals 1e-8, ten times
# the 1e-9 tolerance.
p1_ids <- setdiff(significant_ids, results$fixed$tie_ids)
id <- p1_ids[which.max(vapply(p1_ids, function(i) fresh$reference[[i]]$priorSD, 0))]
sd <- planted$captures[[id]]$result$sceptical$priorSD
if (!is.numeric(sd) || length(sd) != 1L || !is.finite(sd) || sd <= 0) {
  stop("P1 requires a finite positive priorSD", call. = FALSE)
}
planted$captures[[id]]$result$sceptical$priorSD <- sd * (1 + 1e-8)
require_plant_failure(planted, "P1")
planted <- archived$fixed
id <- valid_ids[length(valid_ids)]
planted$captures[[id]] <- NULL
require_plant_failure(planted, "P2")
planted <- archived$fixed
id <- valid_ids[1L]
planted$captures[[id]]$display$rz <- paste0(planted$captures[[id]]$display$rz, "x")
require_plant_failure(planted, "P3")

cat("Step 8: validation complete\n")
cat(sprintf("Runtime: %.1f seconds\n", proc.time()[["elapsed"]] - start))
for (v in variants) { cat(results[[v]]$final_line, "\n", sep = ""); cat(results[[v]]$assessable_line, "\n", sep = "") }
cat("VALIDATION PASS\n")
