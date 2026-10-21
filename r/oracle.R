# Independent reference calculations from the typed input strings.
source("r/versions.R")

# Do not choose an alternative signature or formula on the user's behalf.
rs_call <- function(name, args) {
  value <- tryCatch({
    fun <- getExportedValue("ReplicationSuccess", name)
    do.call(fun, args)
  }, error = function(e) {
    stop("ReplicationSuccess::", name, " failed with the preregistered signature: ",
         conditionMessage(e),
         ". Any documented substitution must be decided and recorded by the owner.",
         call. = FALSE)
  })
  if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
      value < 0 || value > 1) {
    stop("ReplicationSuccess::", name,
         " did not return one finite probability; no fallback applied.", call. = FALSE)
  }
  as.numeric(value)
}

oracle <- function(cfg) {
  check_versions(installed_versions())
  if (!is.null(cfg$expect) && !identical(cfg$expect, "valid")) {
    stop("oracle() accepts only valid configs", call. = FALSE)
  }
  keys <- c("est", "lo", "hi", "alpha")
  if (!all(vapply(keys, function(key) is.character(cfg[[key]]) &&
                   length(cfg[[key]]) == 1L && !is.na(cfg[[key]]) &&
                   nzchar(cfg[[key]]), logical(1)))) {
    stop("Oracle inputs must be nonempty scalar strings", call. = FALSE)
  }
  x <- vapply(keys, function(key) suppressWarnings(as.numeric(cfg[[key]])), 0)
  if (!all(is.finite(x)) || !(x["lo"] < x["hi"]) ||
      !(x["alpha"] > 0 && x["alpha"] < 0.5) ||
      !cfg$scale %in% c("diff", "ratio")) {
    stop("Invalid input marked valid", call. = FALSE)
  }
  est <- unname(x["est"])
  lo <- unname(x["lo"])
  hi <- unname(x["hi"])
  alpha <- unname(x["alpha"])
  if (cfg$scale == "ratio") {
    if (any(c(est, lo, hi) <= 0)) stop("Nonpositive ratio input", call. = FALSE)
    est <- log(est)
    lo <- log(lo)
    hi <- log(hi)
  }
  z95 <- 1.959963984540054
  theta <- est
  s <- (hi - lo) / (2 * z95)
  if (!is.finite(s) || s <= 0) stop("Invalid recovered SE", call. = FALSE)
  z <- theta / s
  za <- qnorm(1 - alpha / 2)
  significant <- abs(z) > za
  priorSD <- priorVar <- priorInterval95 <- priorSDoverEffect <- predictiveZ <- NULL
  L <- theta - za * s
  U <- theta + za * s
  if (significant) {
    # Matthews' sign-symmetric scepticism limit from the (1-alpha) limits.
    # Both negative limits still have a positive product.
    if (!(L * U > 0)) stop("Significant input has nonpositive L*U", call. = FALSE)
    SL <- (U - L)^2 / (4 * sqrt(U * L))
    priorSD <- SL / za
    priorVar <- priorSD^2
    priorInterval95 <- c(-z95 * priorSD, z95 * priorSD)
    priorSDoverEffect <- priorSD / abs(theta)
    predictiveZ <- abs(theta) / sqrt(priorVar + s^2)
  }
  pLimit <- rs_call("thresholdIntrinsic",
                   list(alpha, alternative = "two.sided", type = "Held"))
  pIntrinsic <- rs_call("pIntrinsic",
                       list(z = z, alternative = "two.sided", type = "Held"))
  pSceptical <- rs_call("pSceptical",
                       list(zo = z, zr = z, c = 1, alternative = "two.sided",
                            type = "nominal"))
  zLimit <- sqrt(2) * za
  list(theta = theta, s = s, alpha = alpha, L = L, U = U,
       z = z, pObs = 2 * pnorm(-abs(z)), za = za, significant = significant,
       priorSD = priorSD, priorVar = priorVar, priorInterval95 = priorInterval95,
       priorSDoverEffect = priorSDoverEffect,
       zLimit = zLimit, zLimitFromThreshold = qnorm(1 - pLimit / 2),
       pLimit = pLimit, pIntrinsic = pIntrinsic, pSceptical = pSceptical,
       predictiveZ = predictiveZ, credible = abs(z) >= zLimit,
       credibleFromP = pIntrinsic <= alpha)
}

if (sys.nframe() == 0L) {
  actual <- installed_versions()
  check_versions(actual)
  corpus <- jsonlite::fromJSON(Sys.getenv("P26_CORPUS", "data/corpus.json"),
                               simplifyVector = FALSE)
  reference <- list()
  for (cfg in corpus$configs) {
    if (!identical(cfg$expect, "valid")) next
    if (is.null(cfg$id) || cfg$id == "__page_default__" ||
        cfg$id %in% names(reference)) stop("Invalid or duplicate oracle id")
    reference[[cfg$id]] <- oracle(cfg)
  }
  reference[["__page_default__"]] <- oracle(corpus$page_default)
  path <- Sys.getenv("P26_REFERENCE_OUT", "data/reference.json")
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  # Named list keeps versions a JSON object rather than an unnamed array.
  jsonlite::write_json(list(versions = as.list(actual), reference = reference),
                       path, auto_unbox = TRUE, digits = I(17),  # 17 significant digits: exact round trip
                       null = "null", na = "null", pretty = FALSE)
}
