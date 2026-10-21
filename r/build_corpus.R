# Run from work/ (or an archive root with the same layout).
source("r/versions.R")
fmt17 <- function(x) sprintf("%.17g", x)

# Rd examples of ReplicationSuccess 1.3.3 that supply a z or p (PREREG deviation 3); p converted with p2z (two-sided).
help_examples <- function() {
  p2z <- ReplicationSuccess::p2z
  data.frame(source = c(sprintf("pIntrinsic Rd: p = %s", c("0.005", "0.01", "0.05")), "pIntrinsic Rd: z = 2",
                        sprintf("pSceptical Rd: p = %s", c("0.01", "0.02")), sprintf("zSceptical Rd: z = %d", 2:3)),
             z = c(p2z(c(0.005, 0.01, 0.05)), 2, p2z(c(0.01, 0.02)), 2, 3), stringsAsFactors = FALSE)
}

build_corpus <- function() {
  check_versions(installed_versions())
  z95 <- 1.959963984540054
  alphas <- c("0.005", "0.01", "0.05", "0.1")
  page_default <- list(scale = "ratio", est = "1.60", lo = "1.15",
                       hi = "2.23", alpha = "0.05")
  configs <- dropped <- sources <- list()
  drop <- function(source, reason) {
    dropped[[length(dropped) + 1L]] <<- list(source = source, reason = reason)
  }
  record <- function(source, rows, note) {
    sources[[length(sources) + 1L]] <<- list(source = source, rows = rows, note = note)
  }
  add <- function(id, part, source, scale, est, lo, hi, alpha,
                  after = NULL, expect = "valid", fit = NULL) {
    cfg <- list(id = id, part = part, source = source, scale = scale,
                est = est, lo = lo, hi = hi, alpha = alpha,
                after = after, expect = expect)
    if (!is.null(fit)) cfg$fit <- fit
    configs[[length(configs) + 1L]] <<- cfg
  }
  add_all <- function(id, part, source, scale, est, lo, hi, fit = NULL) {
    for (alpha in alphas) {
      add(paste0(id, ":a", alpha), part, source, scale,
          fmt17(est), fmt17(lo), fmt17(hi), alpha, fit = fit)
    }
  }
  load_dataset <- function(name, package) {
    env <- new.env(parent = baseenv())
    tryCatch({
      utils::data(list = name, package = package, envir = env)
      if (!exists(name, envir = env, inherits = FALSE)) stop("dataset not loaded")
      dat <- get(name, envir = env, inherits = FALSE)
      if (!is.data.frame(dat)) stop("dataset is not a data.frame")
      dat
    }, error = function(e) {
      drop(name, paste("Load failed:", conditionMessage(e)))
      NULL
    })
  }

  # A: only the preregistered estimate/SE names are accepted.
  for (name in c("RProjects", "protzko2020", "SSRP")) {   # PREREG deviation 1: the package name is protzko2020
    dat <- load_dataset(name, "ReplicationSuccess")
    if (is.null(dat)) next
    pairs <- list()
    if (all(c("fiso", "se_fiso") %in% names(dat))) pairs$o <- c("fiso", "se_fiso")
    if (all(c("fisr", "se_fisr") %in% names(dat))) pairs$r <- c("fisr", "se_fisr")
    if (length(pairs) == 0L && all(c("smd", "se") %in% names(dat))) {
      pairs$long <- c("smd", "se")
    }
    if (length(pairs) == 0L) {
      drop(name, paste("No allowed estimate/SE pair. Columns:",
                       paste(names(dat), collapse = ", ")))
      next
    }
    for (arm in names(pairs)) {
      cols <- pairs[[arm]]
      if (!is.numeric(dat[[cols[1L]]]) || !is.numeric(dat[[cols[2L]]])) {
        drop(paste(name, arm, sep = ":"),
             paste("Non-numeric estimate/SE columns:", paste(cols, collapse = ", ")))
        next
      }
      keep <- is.finite(dat[[cols[1L]]]) & is.finite(dat[[cols[2L]]]) &
        dat[[cols[2L]]] > 0
      record(paste(name, arm, sep = ":"), sum(keep),
             paste0("Input rows: ", nrow(dat), "; skipped non-finite estimate/SE or SE <= 0: ",
                    sum(!keep), "; columns: ", paste(cols, collapse = ", ")))
      for (i in which(keep)) {
        est <- dat[[cols[1L]]][i]
        se <- dat[[cols[2L]]][i]
        add_all(paste("A", name, arm, i, sep = ":"), "A", name, "diff",
                est, est - z95 * se, est + z95 * se)
      }
    }
  }
  examples <- help_examples()
  record("help_examples", nrow(examples), "Placeholder pending reading the Rd files.")
  for (i in seq_len(nrow(examples))) {
    z <- examples$z[i]
    if (!is.finite(z)) stop("Non-finite help example z", call. = FALSE)
    add_all(paste0("A:help:", i), "A", examples$source[i], "diff",
            z, z - z95, z + z95)
  }

  # B: explicit measure/column mapping, in the preregistered dataset order.
  means <- c("m1i", "sd1i", "n1i", "m2i", "sd2i", "n2i")
  totals <- c("ai", "n1i", "ci", "n2i")
  rates <- c("x1i", "t1i", "x2i", "t2i")
  spec <- function(measure, cols, ratio = FALSE, group_totals = FALSE) {
    list(measure = measure, cols = cols, ratio = ratio, group_totals = group_totals)
  }
  specs <- list(
    dat.bcg = spec("RR", c(ai = "tpos", bi = "tneg", ci = "cpos", di = "cneg"), TRUE),
    dat.hackshaw1998 = spec("given", c("yi", "vi"), TRUE),
    dat.normand1999 = spec("MD", means),
    dat.raudenbush1985 = spec("given", c("yi", "vi")),
    dat.molloy2014 = spec("ZCOR", c("ri", "ni")),
    dat.egger2001 = spec("OR", totals, TRUE, TRUE),
    dat.li2007 = spec("OR", totals, TRUE, TRUE),
    dat.curtis1998 = spec("ROM", means, TRUE),
    dat.mcdaniel1994 = spec("ZCOR", c("ri", "ni")),
    dat.nielweise2007 = spec("OR", totals, TRUE, TRUE),
    dat.nielweise2008 = spec("IRR", rates, TRUE),
    dat.bangertdrowns2004 = spec("given", c("yi", "vi")),
    dat.hart1999 = spec("IRR", rates, TRUE),
    dat.laopaiboon2015 = spec("RR", totals, TRUE, TRUE),
    dat.axfors2021 = spec("OR", character(), TRUE, TRUE),
    dat.konstantopoulos2011 = spec("given", c("yi", "vi")),
    dat.gibson2002 = spec("SMD", means),
    dat.lehmann2018 = spec("given", c("yi", "vi"))
  )
  for (name in names(specs)) {
    dat <- load_dataset(name, "metadat")
    if (is.null(dat)) next
    sp <- specs[[name]]
    if (name == "dat.axfors2021") {
      # PREREG deviation 2: hydroxychloroquine rows, documented arm columns.
      sp$cols <- c(ai = "hcq_arm_event", n1i = "hcq_arm_total", ci = "control_arm_event", n2i = "control_arm_total")
      if (!"hcq_cq" %in% names(dat)) { drop(name, "No hcq_cq column"); next }
      dat <- dat[dat$hcq_cq == "hcq", , drop = FALSE]
    }
    if (!all(sp$cols %in% names(dat))) {
      drop(name, paste0("Missing required columns: ",
                         paste(setdiff(sp$cols, names(dat)), collapse = ", "),
                         ". Actual columns: ", paste(names(dat), collapse = ", ")))
      next
    }
    record(name, nrow(dat),
           paste("Measure:", sp$measure, "; columns:", paste(sp$cols, collapse = ", ")))
    es <- tryCatch({
      if (sp$measure == "given") {
        dat[c("yi", "vi")]
      } else {
        cols <- sp$cols
        if (is.null(names(cols))) names(cols) <- cols
        args <- lapply(cols, function(col) dat[[col]])
        if (sp$group_totals) {
          args$bi <- args$n1i - args$ai
          args$di <- args$n2i - args$ci
          args$n1i <- args$n2i <- NULL
        }
        do.call(metafor::escalc, c(list(measure = sp$measure), args))
      }
    }, error = function(e) {
      drop(name, paste("Effect-size calculation failed:", conditionMessage(e)))
      NULL
    })
    if (is.null(es)) next
    for (method in c("REML", "EE")) {
      fit <- tryCatch(
        metafor::rma(yi, vi, data = es, method = method, test = "z", level = 95),
        error = function(e) {
          drop(paste(name, method, sep = ":"),
               paste("Fit failed:", conditionMessage(e)))
          NULL
        })
      if (is.null(fit)) next
      trace <- list(b = as.numeric(fit$b), se = as.numeric(fit$se),
                    ci.lb = as.numeric(fit$ci.lb), ci.ub = as.numeric(fit$ci.ub),
                    k = as.numeric(fit$k))
      vals <- c(trace$b, trace$ci.lb, trace$ci.ub)
      if (sp$ratio) vals <- exp(vals)
      if (length(vals) != 3L || !all(is.finite(vals)) ||
          !(vals[2L] < vals[3L]) || (sp$ratio && any(vals <= 0))) {
        drop(paste(name, method, sep = ":"),
             "Fit cannot be represented by finite, ordered page inputs.")
        next
      }
      add_all(paste("B", name, method, sep = ":"), "B", name,
              if (sp$ratio) "ratio" else "diff", vals[1L], vals[2L], vals[3L],
              fit = trace)
    }
  }

  # C: alpha-relative boundaries are recomputed for each configuration's alpha.
  add_z <- function(tag, z, s, alpha) {
    est <- z * s
    add(paste0("C:", tag, ":a", alpha), "C", "boundary", "diff",
        fmt17(est), fmt17(est - z95 * s), fmt17(est + z95 * s), alpha)
  }
  for (alpha in alphas) {
    za <- qnorm(1 - as.numeric(alpha) / 2)
    add_z("z0", 0, 1, alpha)
    for (z in c(1, 2.5, 4, 8, 20, 37)) {
      for (sign in c(-1, 1)) {
        add_z(paste0("z", fmt17(sign * z)), sign * z, 1, alpha)
      }
    }
    for (eps in c(1e-6, 1e-3)) {
      for (side in c(-1, 1)) {
        for (sign in c(-1, 1)) {
          tag <- paste("za", fmt17(eps), side, sign, sep = ":")
          add_z(tag, sign * za * (1 + side * eps), 1, alpha)
        }
      }
    }
    for (side in c(-1, 1)) {
      for (sign in c(-1, 1)) {
        add_z(paste("sqrt2za", side, sign, sep = ":"),
              sign * sqrt(2) * za * (1 + side * 1e-6), 1, alpha)
      }
    }
    for (s in c(1e-6, 1e3)) add_z(paste0("s", fmt17(s)), 3, s, alpha)
    for (est in c(0.5, 2)) {
      s <- abs(log(est)) / 3
      add(paste0("C:ratio:", fmt17(est), ":a", alpha), "C", "boundary", "ratio",
          fmt17(est), fmt17(exp(log(est) - z95 * s)),
          fmt17(exp(log(est) + z95 * s)), alpha)
    }
    add_z("alpha", 3, 1, alpha)
  }
  for (alpha in c("0.0001", "0.2", "0.4999")) add_z("alpha", 3, 1, alpha)

  # D: each refusal starts from the same valid page-default analysis.
  add("D:base", "D", "page_default", page_default$scale, page_default$est,
      page_default$lo, page_default$hi, page_default$alpha)
  refusal <- function(tag, changes, expect = "refuse_check") {
    cfg <- page_default
    for (key in names(changes)) cfg[[key]] <- changes[[key]]
    add(paste0("D:", tag), "D", "refusal", cfg$scale, cfg$est, cfg$lo,
        cfg$hi, cfg$alpha, after = "D:base", expect = expect)
  }
  refusal("equal-limits", list(scale = "diff", lo = "1", hi = "1"))
  refusal("reversed-limits", list(scale = "diff", lo = "2", hi = "1"))
  for (alpha in c("0", "0.5", "-0.1", "1")) {
    refusal(paste0("alpha:", alpha), list(alpha = alpha))
  }
  for (est in c("0", "-1")) {
    refusal(paste0("ratio-est:", est), list(est = est), "refuse_ratio")
  }
  for (lo in c("0", "-1")) {
    refusal(paste0("ratio-lo:", lo), list(lo = lo), "refuse_ratio")
  }
  refusal("text-est", list(scale = "diff", est = "abc"))
  refusal("empty-est", list(scale = "diff", est = ""))
  refusal("overflow-lo", list(scale = "diff", lo = "1e999"))

  ids <- vapply(configs, function(cfg) cfg$id, "")
  if (anyDuplicated(ids)) stop("Duplicate corpus ids", call. = FALSE)
  # PREREG.md is pinned by the archive's SHA-256 inventory, not here, so the corpus is identical wherever it is rebuilt.
  list(alphas = as.list(alphas),
       page_default = page_default, dropped = dropped, sources = sources,
       configs = configs)
}

if (sys.nframe() == 0L) {
  corpus <- build_corpus()
  path <- Sys.getenv("P26_CORPUS_OUT", "data/corpus.json")
  dir.create("data", recursive = TRUE, showWarnings = FALSE)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  jsonlite::write_json(corpus, path, auto_unbox = TRUE, digits = I(17),  # exact round trip
                       null = "null", na = "null", pretty = FALSE)
}
