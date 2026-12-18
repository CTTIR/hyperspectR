# Re-read the same bytes used for the digest. A restricted numeric CSV keeps
# locale, comments, implicit missing values and column name repair out.
.response_record <- function(path, pin, nm, centres, x) {
  .ref_require(.ref_text(path) && file.exists(path) && !dir.exists(path),
               "Expected a local response record.")
  n <- file.size(path)
  .ref_require(is.finite(n) && n > 0 && n <= 16 * 1024^2,
               "Expected a response record of at most 16 MiB.")
  bytes <- readBin(path, "raw", n = n + 1L)
  .ref_require(length(bytes) == n && identical(
    paste0(openssl::sha256(bytes), collapse = ""), unname(pin)),
    "Response record digest mismatch.")
  .ref_require(!any(bytes == as.raw(0)), "Invalid response record.")
  lines <- strsplit(rawToChar(bytes), "\r?\n", useBytes = TRUE)[[1L]]
  .ref_require(length(lines) == length(nm) + 1L &&
    all(grepl("^[0-9nm.eE,+-]+$", lines, useBytes = TRUE)) &&
    !any(endsWith(lines, ",")), "Invalid response record.")
  fields <- strsplit(lines, ",", fixed = TRUE)
  .ref_require(all(lengths(fields) == length(centres) + 1L) &&
    identical(fields[[1L]][1L], "nm"), "Invalid response record header or columns.")
  numbers <- unlist(fields, use.names = FALSE)[-1L]
  .ref_require(all(grepl("^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)([eE][+-]?[0-9]+)?$",
                         numbers)), "Invalid decimal in response record.")
  k <- length(centres)
  values <- as.numeric(numbers)
  tab <- matrix(values[-seq_len(k)], ncol = k + 1L, byrow = TRUE)
  .ref_require(all(values[seq_len(k)] == centres) && all(tab[, 1L] == nm) &&
    all(tab[, -1L, drop = FALSE] == x), "Response matrix or grid differs from its record.")
}

.response_axis <- function(x) {
  is.numeric(x) && !is.object(x) && is.null(dim(x)) && length(x) > 0L &&
    all(is.finite(x) & x > 0) && all(diff(x) > 0)
}

.response_matrix <- function(x, n, k) {
  is.matrix(x) && is.numeric(x) && !is.object(x) &&
    nrow(x) == n && ncol(x) == k && all(is.finite(x) & x >= 0)
}

.response_normalize <- function(nm, centres, x) {
  n <- length(nm)
  .ref_require(.response_matrix(x, n, length(centres)) && all(x[c(1L, n), ] == 0),
    "Supply complete nonnegative response curves with zero endpoints.")
  step <- diff(nm)
  area <- colSums(step * (x[-1L, , drop = FALSE] / 2 + x[-n, , drop = FALSE] / 2))
  .ref_require(all(is.finite(area) & area > 0), "Degenerate response area.")
  out <- sweep(x, 2L, area, "/")
  .ref_require(all(is.finite(out)) && all((out > 0) == (x > 0)) &&
    all(vapply(seq_along(centres), function(j) {
      support <- which(out[, j] > 0)
      centres[j] > nm[min(support) - 1L] && centres[j] < nm[max(support) + 1L]
    }, logical(1))), "Invalid normalized response or centre outside its support.")
  out
}

# Integral of the absolute linear residual, splitting each sign-changing
# interval at its zero. Use ratios to avoid squaring large ordinates.
.response_tv <- function(nm, delta) {
  left <- delta[-length(delta)]
  right <- delta[-1L]
  a <- abs(left)
  b <- abs(right)
  cross <- sign(left) != sign(right) & a > 0 & b > 0
  half <- a / 2 + b / 2
  half[cross] <- half[cross] - (a[cross] / half[cross]) * (b[cross] / 2)
  sum(diff(nm) * half) / 2
}

#' Match calibrated bands to a common effective response
#'
#' Freeze one plan per device before analysing outcomes. Use the same
#' wavelength knots, target curves, target identifiers and target pin across
#' devices. Supply measured effective curves that include any relevant
#' illumination weighting. Retain all pins independently. Synthetic profiles
#' are for testing only. A band centre or nominal FWHM cannot establish a
#' measured response. These functions do not estimate response curves from
#' the data, reconstruct spectra or establish device equivalence.
#'
#' @param response_nm Common increasing positive wavelength knots in nm.
#' @param native_nm,target_nm Increasing native and target band labels in nm.
#' @param native,target Nonnegative numeric matrices, one row per knot and
#'   one column per corresponding band in exact grid order. The first and
#'   last rows must be zero. Supply the complete support of each curve.
#' @param weights Prespecified nonnegative numeric matrix, native bands in
#'   rows and targets in columns. Each column must sum to one. Use zero
#'   weights for unused bands. No data-dependent renormalization is allowed.
#' @param sensor_id,response_id,setup_id Identifiers from [hs_reference_calibrate()].
#' @param target_id Identifier of the common response definition.
#' @param native_sha256,target_sha256 Lowercase SHA-256 pins of the independently
#'   reviewed instrument and target response tables. Retain the identity,
#'   provenance and uncertainty records separately. A file hash alone cannot
#'   authenticate a measurement.
#' @param records For measured plans supply a named character vector of two
#'   local CSV paths, `native` and `target`. Each file must be at most
#'   16 MiB. Use the literal header `nm` followed by numeric band labels,
#'   e.g. `nm,550,650`. Subsequent rows contain the response wavelength
#'   and corresponding ordinates. Use unquoted comma-separated decimal
#'   values without spaces. The reader verifies both pins and exact numeric
#'   equality with the supplied grids and curves before normalization.
#'   Leave NULL for synthetic tests.
#' @param max_tv Prespecified maximum total variation per target in [0, 1).
#' @param response_std Per-target upper bound on the additional standard
#'   uncertainty of the fractional output due to response characterization
#'   and weighting. Derive independently over the intended spectral range
#'   and avoid double counting components in the native budget. Nonnegative
#'   for tests, strictly positive for measured profiles.
#' @param evidence Explicitly select `"measured"` for measured curves only.
#' @param result Intact result from [hs_reference_calibrate()].
#' @param plan Intact output of `hs_response_plan()`.
#' @param result_digest,plan_digest Independently retained SHA-256 digests.
#' @param x A plan, matched result, [hs_response_protocol()] or [hs_response_audit()] result.
#' @param expected_digest Independently retained SHA-256 digest of `x`.
#' @param target_digest Optional common target digest. Supply when checking
#'   both device results against the same target.
#' @details Curves are piecewise linear and normalized to unit area.
#'   The weighted effective response must cover all positive target knots.
#'   Total variation (TV) is half the integrated absolute difference between
#'   the achieved and desired normalized responses, with exact splitting at
#'   sign changes. If an independent bound on spectral range is B, the
#'   absolute discrepancy of the two ideal averages is at most B times TV.
#'   This follows because the positive and negative masses of the residual
#'   each equal TV. It is a conditional bias bound, kept separate from
#'   measurement uncertainty. Do not assume B is one.
#'
#'   For unknown interband correlations, the triangle inequality bounds
#'   standard uncertainty by the weighted sum of native standard uncertainties
#'   plus `response_std`. This bound must meet the input protocol's fractional
#'   uncertainty limit. Known exclusions override unknown support. Any missing
#'   contributor prevents an estimate. Above-one values are never clipped.
#'   Use bounded tiles for large acquisitions and preserve the original
#'   calibration results, raw quality planes, plans and external records.
#' @return A plan with normalized curves, achieved responses, TV, evidence
#'   and digests, or a matched result with fractional `cube`, `std_upper`,
#'   tri-state `valid`, union of contributing `flags`, TV and source, plan
#'   and target digests. Synthetic target labels remain ineligible for
#'   measured-wavelength analysis. Both keep `qualified = FALSE`. Matching a target
#'   cannot replace independent day-level tests with [hs_paired_assess()].
#'   The validator returns invisible TRUE or raises an error.
#' @examples
#' # Two synthetic overlapping triangular bands and their exact mixture.
#' f <- cbind(c(0, 1, .5, 0, 0), c(0, 0, .5, 1, 0))
#' w <- matrix(c(.5, .5), 2)
#' p <- hs_response_plan(seq(500, 700, 50), c(550, 650), f, 600, f %*% w, w,
#'   "device", "optics", "bench", "common", strrep("a", 64),
#'   strrep("b", 64), max_tv = .01, response_std = .001)
#' p$tv
#' hs_response_validate(p, p$digest)
#' @export
hs_response_plan <- function(response_nm, native_nm, native, target_nm, target, weights,
                             sensor_id, response_id, setup_id, target_id,
                             native_sha256, target_sha256, max_tv, response_std,
                             evidence = "synthetic", records = NULL) {
  .ref_require(.response_axis(response_nm) && length(response_nm) >= 3L &&
    .response_axis(native_nm) && .response_axis(target_nm),
    "Require strictly increasing native, target and response grids.")
  ids <- list(sensor_id = sensor_id, response_id = response_id, setup_id = setup_id)
  .ref_require(all(vapply(ids, .ref_text, logical(1))) && .ref_text(target_id) &&
    .ref_sha(native_sha256) && .ref_sha(target_sha256) && .ref_text(evidence) &&
    evidence %in% c("measured", "synthetic"), "Invalid response evidence or identity.")
  n <- length(target_nm)
  limit <- function(x) is.numeric(x) && !is.object(x) && is.null(dim(x)) &&
    length(x) == n && all(is.finite(x) & x >= 0)
  .ref_require(limit(max_tv) && all(max_tv < 1) && limit(response_std) &&
    (evidence == "synthetic" || all(response_std > 0)),
    "Supply one TV limit and response uncertainty per target.")
  .ref_require(.response_matrix(weights, length(native_nm), n) &&
    all(abs(colSums(weights) - 1) <= 32 * .Machine$double.eps),
    "Use nonnegative weights summing to one per target.")
  weights <- sweep(weights, 2L, colSums(weights), "/")
  if (evidence == "measured") {
    .ref_require(is.character(records) && is.null(dim(records)) && length(records) == 2L &&
      setequal(names(records), c("native", "target")) &&
      .response_matrix(native, length(response_nm), length(native_nm)) &&
      .response_matrix(target, length(response_nm), n),
      "Measured response plans require two named records and conforming matrices.")
    .response_record(records[["native"]], native_sha256, response_nm, native_nm, native)
    .response_record(records[["target"]], target_sha256, response_nm, target_nm, target)
  } else {
    .ref_require(is.null(records), "Use measured evidence when supplying response records.")
  }
  native <- .response_normalize(response_nm, native_nm, native)
  target <- .response_normalize(response_nm, target_nm, target)
  achieved <- native %*% weights
  .ref_require(all(is.finite(achieved)) && !any(target > 0 & achieved <= 0),
               "Target response extends outside the contributing native support.")
  tv <- vapply(seq_len(n), function(j) {
    .response_tv(response_nm, achieved[, j] - target[, j])
  }, numeric(1))
  .ref_require(all(is.finite(tv) & tv <= max_tv), "Response mismatch exceeds the TV limit.")
  common <- list(response_nm = as.numeric(response_nm), target_nm = as.numeric(target_nm),
    target = unname(target), target_id = target_id, target_sha256 = target_sha256,
    evidence = evidence)
  plan <- c(list(contract = "response-plan-v1", identity = ids,
    native_nm = as.numeric(native_nm), native = native, native_sha256 = native_sha256,
    weights = weights, achieved = achieved, tv = tv, max_tv = max_tv,
    response_std = response_std, qualified = FALSE, target_digest = .ref_digest(common)),
    common)
  plan$digest <- .ref_digest(plan)
  plan
}

#' @rdname hs_response_plan
#' @export
hs_response_validate <- function(x, expected_digest, target_digest = NULL) {
  .ref_require(.ref_fields(x, c("contract", "digest", "target_digest")) &&
    .ref_text(x$contract) && x$contract %in% c("response-plan-v1", "response-match-v1",
                                        "response-protocol-v1", "response-audit-v1") &&
    .ref_sha(expected_digest) && identical(x$digest, expected_digest) &&
    identical(x$digest, .ref_digest(x[names(x) != "digest"])) &&
    (is.null(target_digest) || identical(x$target_digest, target_digest)),
    "Missing, changed or unexpected response record or target.")
  invisible(TRUE)
}

#' @rdname hs_response_plan
#' @export
hs_response_apply <- function(result, plan, result_digest, plan_digest) {
  .ref_require(.ref_sha(result_digest), "Retain the original calibration digest.")
  hs_reference_validate(result, result_digest)
  hs_response_validate(plan, plan_digest)
  a <- result$provenance$captures$signal$identity
  .ref_require(identical(plan$contract, "response-plan-v1") &&
    identical(result$provenance$method, "linear-panel-v1") &&
    identical(plan$identity, a[names(plan$identity)]) &&
    identical(plan$native_nm, result$cube$wavelengths),
    "Calibration identity or native grid differs from the response plan.")
  d <- dim(result$cube$data)
  d[3] <- length(plan$target_nm)
  values <- std <- array(NA_real_, d)
  valid <- array(NA, d)
  flags <- lapply(result$flags, function(x) array(FALSE, d))
  limit <- result$provenance$protocol$max_uncertainty
  for (j in seq_len(d[3])) {
    index <- which(plan$weights[, j] > 0)
    w <- plan$weights[index, j]
    combine <- function(x) {
      as.numeric(matrix(x[, , index, drop = FALSE], ncol = length(index)) %*% w)
    }
    ok <- Reduce(`&`, lapply(index, function(k) result$valid[, , k]))
    y <- combine(result$cube$data)
    u <- combine(result$uncertainty) + plan$response_std[j]
    for (name in names(flags)) {
      flags[[name]][, , j] <- Reduce(`|`, lapply(index, function(k) result$flags[[name]][, , k]))
    }
    numerical <- ok %in% TRUE & !(is.finite(y) & is.finite(u) & u > 0)
    uncertain <- plan$response_std[j] > limit | (is.finite(u) & u > limit)
    flags$numerical[, , j] <- flags$numerical[, , j] | numerical
    flags$uncertain[, , j] <- flags$uncertain[, , j] | uncertain
    good <- as.vector(ok) & !numerical & !uncertain
    valid[, , j] <- good
    y[!good %in% TRUE] <- u[!good %in% TRUE] <- NA_real_
    values[, , j] <- y
    std[, , j] <- u
  }
  mask <- matrix(rowSums(matrix(valid %in% TRUE, ncol = d[3])) > 0, d[1], d[2])
  metadata <- list(processing_mode = "reflectance", encoding = "fraction",
    value_unit = "fraction", scale_applied = TRUE, calibrated = TRUE, sample_valid = valid,
    calibration_invalid = is.na(valid) | !valid, calibration_saturated = flags$saturation,
    reference_receipt = result_digest, response_receipt = plan_digest,
    target_digest = plan$target_digest, response_evidence = plan$evidence,
    wavelength_evidence = plan$evidence, wavelengths_known = plan$evidence == "measured")
  out <- list(contract = "response-match-v1",
    cube = hsi_cube(values, plan$target_nm, metadata = metadata, mask = mask),
    std_upper = std, valid = valid, flags = flags, tv = plan$tv,
    result_digest = result_digest, plan_digest = plan_digest,
    target_digest = plan$target_digest, evidence = plan$evidence, qualified = FALSE)
  out$digest <- .ref_digest(out)
  out
}
