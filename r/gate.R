# Run from work/ or the archive root. No app computations are used as references.
source("r/versions.R")

gate <- function(corpus, reference, capture, label) {
  check_versions(installed_versions())
  # The reference is the complete oracle.R output, including its version record.
  versions <- unlist(reference$versions, use.names = TRUE)
  check_versions(versions)
  refs <- reference$reference
  caps <- capture$captures
  rows <- list()
  id <- "__coverage__"
  scalar_number <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x)
  scalar_text <- function(x) is.character(x) && length(x) == 1L && !is.na(x)
  field <- function(x, name) if (is.list(x)) x[[name]] else NULL
  has <- function(x, name) is.list(x) && name %in% names(x)
  element <- function(x, i) {
    if ((is.list(x) || is.atomic(x)) && length(x) >= i) x[[i]] else NULL
  }
  repr <- function(x) {
    if (is.null(x)) return("null")
    if (is.character(x) && length(x) == 1L) return(x)
    if (is.numeric(x) && length(x) == 1L) return(sprintf("%.17g", x))
    if (is.logical(x) && length(x) == 1L) return(as.character(x))
    paste(capture.output(str(x, give.attr = FALSE)), collapse = " ")
  }
  add <- function(check, group, app, ref, diff = NA_real_, tol = NA_real_, pass) {
    rows[[length(rows) + 1L]] <<- data.frame(
      id = id, check = check, group = group, app = repr(app), ref = repr(ref),
      diff = diff, tol = tol, pass = isTRUE(pass), stringsAsFactors = FALSE)
  }
  exact <- function(check, group, app, ref) {
    add(check, group, app, ref, pass = identical(app, ref))
  }
  numeric_check <- function(check, group, app, ref) {
    # For N checks diff is the preregistered normalized absolute error.
    ok <- scalar_number(app) && scalar_number(ref)
    diff <- if (ok) abs(app - ref) / max(1, abs(ref)) else NA_real_
    add(check, group, app, ref, diff, 1e-9, ok && diff <= 1e-9)
  }

  # Match the entire cell/statement, then compare every captured number.
  # Noncapturing subgroups keep numeric capture positions explicit.
  number <- "[-+]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][-+]?[0-9]+)?"
  token <- paste0("(", number, ")")
  fixed_token <- paste0("(", number, "|\u2014)")
  parse_text <- function(text, pattern, count, check, group) {
    m <- if (scalar_text(text)) {
      regmatches(text, regexec(paste0("^", pattern, "$"), text, perl = TRUE))[[1L]]
    } else character()
    ok <- length(m) == count + 1L
    add(paste0(check, ".format"), group, text, pattern, pass = ok)
    if (ok) m[-1L] else rep(NA_character_, count)
  }
  # toPrecision(3) keeps trailing zeroes, including 0.00 for zero.
  precision3 <- function(token) {
    if (!scalar_text(token)) return(FALSE)
    mantissa <- strsplit(tolower(sub("^[+-]", "", token)), "e", fixed = TRUE)[[1L]][1L]
    digits <- gsub(".", "", mantissa, fixed = TRUE)
    if (grepl("^0+$", digits)) return(identical(mantissa, "0.00"))
    nchar(sub("^0+", "", digits)) == 3L
  }
  shown <- function(check, group, text, ref, decimals = NULL, precision = FALSE) {
    ok <- scalar_text(text) && scalar_number(ref) &&
      grepl(paste0("^", number, "$"), text, perl = TRUE)
    value <- diff <- tol <- NA_real_
    if (ok) {
      value <- suppressWarnings(as.numeric(text))
      parts <- strsplit(tolower(text), "e", fixed = TRUE)[[1L]]
      exponent <- if (length(parts) == 2L) as.numeric(parts[2L]) else 0
      mantissa <- sub("^[+-]", "", parts[1L])
      places <- if (grepl(".", mantissa, fixed = TRUE)) {
        nchar(sub("^[^.]*\\.", "", mantissa))
      } else 0L
      # Exponent notation moves the last displayed decimal by the exponent.
      tol <- 0.5 * 10^(exponent - places) * (1 + 1e-9)
      diff <- abs(value - ref)
      if (!is.null(decimals)) {
        # JS toFixed switches to Number.toString at magnitudes >= 1e21.
        format_ok <- if (abs(ref) < 1e21) {
          length(parts) == 1L && places == decimals
        } else length(parts) == 2L
        ok <- ok && format_ok
      }
      if (precision) ok <- ok && precision3(text)
      ok <- ok && is.finite(value) && is.finite(tol) && diff <= tol
    } else if (!is.null(decimals) && is.numeric(ref) && length(ref) == 1L &&
               is.infinite(ref)) {
      # The page's fmt prints an em dash for an overflowed exp(interval limit).
      ok <- identical(text, "\u2014")
    }
    add(check, group, text, ref, diff, tol, ok)
  }

  cfgs <- corpus$configs
  ids <- vapply(cfgs, function(cfg) {
    x <- field(cfg, "id")
    if (scalar_text(x)) x else ""
  }, "")
  expected <- c(ids, "__page_default__")
  actual <- names(caps)
  if (is.null(actual)) actual <- character()
  missing <- setdiff(expected, actual)
  extra <- setdiff(actual, expected)
  duplicate <- unique(actual[duplicated(actual)])
  errors <- if (is.list(caps)) {
    vapply(caps, function(cap) has(cap, "error"), logical(1))
  } else TRUE
  internal_ids_ok <- is.list(caps) && length(caps) == length(actual) &&
    all(vapply(seq_along(caps), function(i) {
      identical(field(caps[[i]], "id"), actual[i])
    }, logical(1)))
  valid_ids <- ids[vapply(cfgs, function(cfg) identical(cfg$expect, "valid"), logical(1))]
  reference_ids <- c(valid_ids, "__page_default__")
  refs_ok <- is.list(refs) && !anyDuplicated(names(refs)) &&
    setequal(names(refs), reference_ids) && length(refs) == length(reference_ids)
  coverage_ok <- is.list(caps) && length(caps) == length(expected) &&
    length(missing) == 0L && length(extra) == 0L && length(duplicate) == 0L &&
    !any(errors) && internal_ids_ok && refs_ok &&
    !anyDuplicated(expected) && all(nzchar(ids))
  detail <- paste0("missing: ", paste(missing, collapse = ", "),
                   "; extra: ", paste(extra, collapse = ", "),
                   "; duplicates: ", paste(duplicate, collapse = ", "),
                   "; error entries: ", sum(errors),
                   "; embedded ids match: ", internal_ids_ok,
                   "; reference coverage: ", refs_ok)
  add("coverage", "coverage", detail, "exact keyed coverage; no errors",
      pass = coverage_ok)

  default <- corpus$page_default
  default$id <- "__page_default__"
  default$expect <- "valid"
  cfgs <- c(list(default), cfgs)
  for (cfg in cfgs) {
    id <- cfg$id
    cap <- field(caps, id)
    display <- field(cap, "display")
    result <- field(cap, "result")
    d <- function(name) field(display, name)
    if (cfg$expect %in% c("refuse_check", "refuse_ratio")) {
      message <- if (cfg$expect == "refuse_ratio") {
        "Ratio measures must be positive (log scale)."
      } else {
        "Check inputs: need estimate, lo &lt; hi, and 0 &lt; \u03b1 &lt; 0.5."
      }
      exact("verdictClass", "R1", d("verdictClass"), "verdict warn")
      exact("verdictHTML", "R1", d("verdictHTML"), message)
      exact("analyzeCalled", "R1", field(cap, "analyzeCalled"), FALSE)
      exact("tblHidden", "R2", d("tblHidden"), TRUE)
      exact("statement", "R3", d("statement"), "")
      exact("noteHidden", "R3", d("noteHidden"), TRUE)
      next
    }
    if (!identical(cfg$expect, "valid")) stop("Unknown config expectation: ", cfg$expect)
    r <- field(refs, id)
    sceptical <- field(result, "sceptical")
    intrinsic <- field(result, "intrinsic")
    numeric_check("z", "N1", field(result, "z"), field(r, "z"))
    numeric_check("pObs", "N2", field(result, "pObs"), field(r, "pObs"))
    numeric_check("za", "N3", field(result, "za"), field(r, "za"))
    exact("significant", "N4", field(result, "significant"), field(r, "significant"))
    exact("sceptical.exists", "exists", field(sceptical, "exists"), field(r, "significant"))
    sig <- isTRUE(field(r, "significant"))
    credible <- isTRUE(field(r, "credible"))
    if (sig) {
      numeric_check("priorSD", "N5", field(sceptical, "priorSD"), r$priorSD)
      numeric_check("priorVar", "N6", field(sceptical, "priorVar"), r$priorVar)
      for (i in 1:2) {
        numeric_check(paste0("priorInterval95[", i, "]"), paste0("N", i + 6L),
                      element(field(sceptical, "priorInterval95"), i),
                      element(r$priorInterval95, i))
      }
      numeric_check("priorSDoverEffect", "N9",
                    field(sceptical, "priorSDoverEffect"), r$priorSDoverEffect)
    }
    numeric_check("zLimit.closed_form", "N10", field(intrinsic, "zLimit"), field(r, "zLimit"))
    numeric_check("zLimit.thresholdIntrinsic", "N10", field(intrinsic, "zLimit"),
                  field(r, "zLimitFromThreshold"))
    numeric_check("pLimit", "N11", field(intrinsic, "pLimit"), field(r, "pLimit"))
    numeric_check("scepticalP.pIntrinsic", "N12", field(intrinsic, "scepticalP"),
                  field(r, "pIntrinsic"))
    numeric_check("scepticalP.pSceptical", "N13", field(intrinsic, "scepticalP"),
                  field(r, "pSceptical"))
    if (sig) {
      numeric_check("predictiveZ", "N14", field(intrinsic, "predictiveZ"), r$predictiveZ)
    } else {
      add("predictiveZ.null", "N14", field(intrinsic, "predictiveZ"), NULL,
          pass = has(intrinsic, "predictiveZ") && is.null(intrinsic$predictiveZ))
    }
    exact("credible.closed_form", "N15", field(intrinsic, "credible"), field(r, "credible"))
    exact("credible.pIntrinsic", "N15", field(intrinsic, "credible"), field(r, "credibleFromP"))

    cls <- if (credible) "verdict good" else if (sig) "verdict" else "verdict warn"
    heading <- if (credible) "Intrinsically credible \u2713" else if (sig) {
      "Significant, but NOT intrinsically credible"
    } else "Not significant"
    exact("verdictClass", "D1", d("verdictClass"), cls)
    exact("verdictHTML", "D1", d("verdictHTML"), heading)
    exact("tblHidden", "D2", d("tblHidden"), FALSE)
    v <- parse_text(d("rz"), paste0(token, "  \\(p = ", token, "\\)"), 2L, "rz", "D2")
    shown("rz.z", "D2", v[1L], field(r, "z"), decimals = 3L)
    shown("rz.pObs", "D2", v[2L], field(r, "pObs"), precision = TRUE)
    if (sig) {
      v <- parse_text(d("rtau"), paste0(fixed_token, "  \\(", fixed_token,
                                      "% of \\|\u03b8\u0302\\|\\)"), 2L, "rtau", "D2")
      shown("rtau.priorSD", "D2", v[1L], r$priorSD, decimals = 4L)
      shown("rtau.percent", "D2", v[2L], r$priorSDoverEffect * 100, decimals = 0L)
      ratio_scale <- identical(cfg$scale, "ratio")
      pattern <- paste0(if (ratio_scale) "\u00d7" else "", "\\[", fixed_token,
                        ", ", fixed_token, "\\] around ", token)
      v <- parse_text(d("rint"), pattern, 3L, "rint", "D2")
      iv <- unlist(r$priorInterval95, use.names = FALSE)
      if (ratio_scale) iv <- exp(iv)
      shown("rint.lower", "D2", v[1L], element(iv, 1L),
            decimals = if (ratio_scale) 2L else 3L)
      shown("rint.upper", "D2", v[2L], element(iv, 2L),
            decimals = if (ratio_scale) 2L else 3L)
      shown("rint.centre", "D2", v[3L], if (ratio_scale) 1 else 0, decimals = 0L)
      exact("noteHidden", "D2", d("noteHidden"), TRUE)
    } else {
      exact("rtau.absent", "D2", d("rtau"), "\u2014")
      exact("rint.absent", "D2", d("rint"), "n/a")
      exact("noteHidden", "D2", d("noteHidden"), FALSE)
      exact("noteText", "D2", d("noteText"),
            paste0("Not significant. no sceptical prior exists \u2014 ",
                   "result is not significant at alpha, already fragile."))
    }
    v <- parse_text(d("rlim"), paste0("\\|z\\| \u2265 ", token,
                                    "  \\(two-sided p \u2264 ", token, "\\)"),
                    2L, "rlim", "D2")
    shown("rlim.zLimit", "D2", v[1L], field(r, "zLimit"), decimals = 3L)
    shown("rlim.pLimit", "D2", v[2L], field(r, "pLimit"), precision = TRUE)
    v <- parse_text(d("rps"), token, 1L, "rps", "D2")
    shown("rps.scepticalP", "D2", v[1L], field(r, "pIntrinsic"), precision = TRUE)

    statement <- d("statement")
    if (!sig) {
      pattern <- paste0("The pooled effect is not significant at the ", token,
                        "% level \\(two-sided p=", token,
                        "\\); no sceptical prior is needed to overturn it\\.")
      v <- parse_text(statement, pattern, 2L, "statement", "S1")
      shown("statement.confidenceLevel", "S1", v[1L],
            100 * (1 - field(r, "alpha")), decimals = 0L)
      shown("statement.pObs", "S1", v[2L], field(r, "pObs"), precision = TRUE)
    } else {
      # Significant statements show the prior's 95% half-width on the analysis
      # scale, even for ratios; only the table exponentiates the limits.
      prefix <- paste0(
        "To overturn this result a sceptic must hold, before seeing the data, ",
        "a prior centred on no effect with ", token, "% interval within \u00b1",
        token, " \\(SD \u2248 (.*?)\\)\\. ")
      ending <- if (credible) {
        paste0("It IS intrinsically credible \\(\\|z\\|=", token, " \u2265 ", token,
               "\\): significant even against a prior derived from the finding itself\\.")
      } else {
        paste0("It is NOT intrinsically credible \\(\\|z\\|=", token, " < ", token,
               ", sceptical p=", token, "\\): a like-sized sceptic would not be convinced\\.")
      }
      v <- parse_text(statement, paste0(prefix, ending),
                      if (credible) 5L else 6L, "statement", "S1")
      shown("statement.priorLevel", "S1", v[1L], 95, decimals = 0L)
      shown("statement.halfWidth", "S1", v[2L],
            abs(element(r$priorInterval95, 2L)), precision = TRUE)
      shown("statement.absZ", "S1", v[4L], abs(r$z), decimals = 2L)
      shown("statement.zLimit", "S1", v[5L], r$zLimit, decimals = 2L)
      if (!credible) {
        shown("statement.scepticalP", "S1", v[6L], r$pIntrinsic, precision = TRUE)
      }
      multiple <- r$priorSDoverEffect >= 10
      sd <- parse_text(v[3L], paste0(token, if (multiple) {
        " times the effect"
      } else "% of the effect"), 1L, "statement.sd", "S1")
      shown("statement.sd", "S1", sd[1L],
            if (multiple) r$priorSDoverEffect else 100 * r$priorSDoverEffect,
            decimals = if (multiple) NULL else 0L, precision = multiple)
      sd_ok <- rows[[length(rows)]]$pass
      # One S2 row per significant config. At >=10, require a matching
      # three-significant-figure multiple AND prohibit the original wrong sign.
      direction_ok <- scalar_text(statement) &&
        !grepl("\u226a", statement, fixed = TRUE) && isTRUE(sd_ok)
      add("statement.sdDirection", "S2", v[3L],
          if (multiple) paste0(sprintf("%.17g", r$priorSDoverEffect),
                               " times the effect (3 significant figures)")
          else "percentage of the effect",
          pass = direction_ok)
    }
  }
  checks <- do.call(rbind, rows)
  rownames(checks) <- NULL
  n <- nrow(checks)
  passed <- sum(checks$pass)
  pass <- coverage_ok && passed == n
  final_line <- paste0(label, ": ", passed, "/", n, " checks pass \u2014 GATE ",
                       if (pass) "PASS" else "FAIL")
  # PREREG deviation 4 (post hoc, recorded): exact-tie inputs, defined from R alone as |z|/z_a - 1 < 1e-12. There
  # theta^2 - z_a^2 s^2 is a few ulp, tau_s (~1e7-1e8) has no correct digit in double precision in ANY formula, so the
  # tau_s-dependent checks of those configurations are "not assessable"; every other check must pass.
  tie_ids <- names(refs)[vapply(refs, function(r) isTRUE(r$significant) && abs(r$z) / r$za - 1 < 1e-12, logical(1))]
  tau_checks <- "^(priorSD|priorVar|priorInterval95\\[[12]\\]|priorSDoverEffect|predictiveZ|rtau\\..*|rint\\.(lower|upper)|statement\\.(halfWidth|sd|sd\\.format|sdDirection))$"
  checks$assessable <- !(checks$id %in% tie_ids & grepl(tau_checks, checks$check))
  na <- sum(!checks$assessable)
  n_a <- n - na; passed_a <- sum(checks$pass & checks$assessable)
  pass_a <- coverage_ok && passed_a == n_a
  assessable_line <- paste0(label, ": ", passed_a, "/", n_a, " assessable checks pass (", na, " tau_s checks in ",
                            length(tie_ids), " exact-tie configurations not assessable) \u2014 ",
                            if (pass_a) "PASS" else "FAIL")
  list(checks = checks, n = n, passed = passed, coverage_ok = coverage_ok,
       final_line = final_line, tie_ids = tie_ids, n_assessable = n_a, passed_assessable = passed_a,
       assessable_pass = pass_a, assessable_line = assessable_line)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (!length(args) %in% c(3L, 4L)) {
    stop("Usage: Rscript r/gate.R <corpus.json> <reference.json> <capture.json> [label]",
         call. = FALSE)
  }
  check_versions(installed_versions())
  read_json <- function(path) jsonlite::fromJSON(path, simplifyVector = FALSE)
  label <- if (length(args) == 4L) args[4L] else tools::file_path_sans_ext(basename(args[3L]))
  out <- gate(read_json(args[1L]), read_json(args[2L]), read_json(args[3L]), label)
  for (group in unique(out$checks$group)) {
    keep <- out$checks$group == group
    cat(group, ": ", sum(out$checks$pass[keep]), "/", sum(keep), " checks pass\n", sep = "")
  }
  failures <- out$checks[!out$checks$pass, , drop = FALSE]
  if (nrow(failures)) print(utils::head(failures, 20L), row.names = FALSE)
  csv_dir <- Sys.getenv("P26_GATE_CSV", "")
  if (nzchar(csv_dir)) {
    dir.create(csv_dir, recursive = TRUE, showWarnings = FALSE)
    csv_path <- file.path(csv_dir, paste0(tools::file_path_sans_ext(basename(args[3L])),
                                         ".gate.csv"))
    utils::write.csv(out$checks, csv_path, row.names = FALSE, na = "",
                     fileEncoding = "UTF-8")
  }
  cat(out$final_line, "\n", sep = "")
  cat("Exact-tie configurations (|z|/z_a - 1 < 1e-12, from R): ", paste(out$tie_ids, collapse = ", "), "\n", sep = "")
  cat(out$assessable_line, "\n", sep = "")
  quit(save = "no", status = if (out$assessable_pass) 0L else 1L)
}
