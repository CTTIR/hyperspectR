#' Screen two response plans against a reserved panel of spectra
#'
#' Freeze two [hs_response_plan()] objects and a panel design before looking
#' at the held-out spectra. For every band and standard, evaluate the first
#' response minus the common target, the second minus the target, and the
#' second minus the first. Opposite biases on different standards cannot
#' cancel in the decision. Both devices can agree with each other while
#' missing the target.
#'
#' @param first,second Intact plans for distinct sensors with identical
#'   target digests, including the same evidence type.
#' @param first_digest,second_digest Independently retained SHA-256 plan digests.
#' @param reference_id Identifier of the independent reference record.
#' @param standards Ordered character vector of at least two unique held-out
#'   standard identifiers. Include both flat and structured spectra.
#'   A panel of constant spectra cannot probe response differences.
#' @param margins Three positive absolute limits in fractional units named
#'   `first`, `second` and `difference`, each applied across all bands and
#'   standards. Choose limits using independent requirements.
#' @param guard Prespecified multiplier of the standard uncertainty bound,
#'   at least one. The multiplier does not imply a confidence level.
#' @param development Identifiers of all standards used to choose the
#'   plans or limits. Leave empty for a design without development spectra.
#'   Resolve aliases before registration. Distinct names alone cannot prove
#'   independence.
#' @param protocol Intact output of `hs_response_protocol()`.
#' @param registration Independently archived protocol SHA-256 digest.
#' @param wavelengths Strictly increasing reference wavelengths in nm
#'   spanning the entire plan grid.
#' @param spectra Numeric matrix of fractional spectra, one row per
#'   wavelength, columns named exactly as `standards` in the same order.
#'   No clipping is performed. If present, row labels must match
#'   the supplied numeric wavelengths.
#' @param reference_std Pointwise standard uncertainties of the reference
#'   spectra with the same dimensions and labels. Nonnegative for synthetic
#'   plans, strictly positive for measured plans. Avoid double counting
#'   terms already in the plans' response uncertainties.
#'
#' @details
#' The product of a piecewise linear spectrum and a piecewise linear
#' response difference is integrated exactly on the merged grid, up to
#' rounding. Each signed contrast is a linear combination of the original
#' reference samples. The same reference feeds both sides. Subtract the
#' responses before computing the coefficients to retain this dependence.
#' The sum of absolute coefficients times pointwise standard uncertainties
#' bounds the contrast's standard uncertainty from the reference alone,
#' allowing arbitrary correlations across wavelengths.
#'
#' Add the plans' response uncertainty bounds for the devices involved.
#' The ideal target function is fixed. Include any relevant uncertainty
#' in its realization in the device budgets. This is a linear uncertainty
#' model conditional on the supplied profiles and reference interpolation.
#' Account for neglected interactions, spectral resolution, wavelength
#' errors and other systematic effects independently.
#'
#' The screen requires absolute nominal bias plus `guard` times the
#' combined bound to be strictly below the margin in **every** row.
#' Total variation times the observed spectral range separately bounds
#' the absolute nominal bias under the interpolation model. Do not add
#' this second bound to the bias. Neither bound covers an unseen spectrum.
#' Use [hs_paired_assess()] for a separate experiment on observed camera
#' values across independent days.
#'
#' @return A protocol with the frozen plans and panel, or an audit with
#'   `results` (one row per contrast, band and standard), `all_inside`,
#'   `reference_digest` binding the reference grid, spectra and uncertainties,
#'   and the registration. Both retain `target_digest`, `response_evidence`,
#'   `digest` and `qualified = FALSE`. Check retained digests using
#'   [hs_response_validate()]. These projections cannot establish instrument
#'   agreement, calibration or authenticity of the reference record.
#' @examples
#' nm <- seq(500, 700, 50)
#' basis <- cbind(c(0, 1, 0, 0, 0), c(0, 0, 0, 1, 0))
#' make <- function(id, weight) {
#'   hs_response_plan(nm, c(550, 650), basis, 600, basis %*% c(.5, .5),
#'     matrix(c(weight, 1 - weight)), id, "lens", "setup", "goal",
#'     strrep("a", 64), strrep("b", 64), .2, .001)
#' }
#' a <- make("A", .4)
#' b <- make("B", .6)
#' p <- hs_response_protocol(a, b, a$digest, b$digest, "panel",
#'   c("flat", "slope"), c(first = .06, second = .06, difference = .08), 2)
#' registration <- p$digest
#' y <- cbind(flat = rep(.4, 5), slope = seq(0, 1, length.out = 5))
#' audit <- hs_response_audit(p, registration, nm, y, 0 * y + .002)
#' audit$results
#' @export
hs_response_protocol <- function(first, second, first_digest, second_digest,
                                 reference_id, standards, margins, guard,
                                 development = character()) {
  hs_response_validate(first, first_digest)
  hs_response_validate(second, second_digest, first$target_digest)
  .ref_require(identical(first$contract, "response-plan-v1") &&
    identical(second$contract, "response-plan-v1") &&
    trimws(first$identity$sensor_id) != trimws(second$identity$sensor_id),
    "Use two plans for distinct sensors on a common target.")
  ids <- function(x) {
    is.character(x) && is.null(dim(x)) && !is.object(x) &&
      !anyDuplicated(x) && all(vapply(x, .ref_text, logical(1))) &&
      all(trimws(x) == x)
  }
  .ref_require(.ref_text(reference_id) &&
    !trimws(reference_id) %in% trimws(c(unlist(first$identity), unlist(second$identity))) &&
    ids(standards) && length(standards) >= 2L &&
    ids(development) && !any(standards %in% development),
    "Supply a reference identifier and unique disjoint development and held-out labels.")
  endpoints <- c("first", "second", "difference")
  .ref_require(is.numeric(margins) && !is.object(margins) && is.null(dim(margins)) &&
    length(margins) == 3L && setequal(names(margins), endpoints) &&
    all(is.finite(margins) & margins > 0) && .ref_number(guard) && guard >= 1,
    "Supply three positive named margins and a guard multiplier of at least one.")
  out <- list(contract = "response-protocol-v1", first = first, second = second,
              reference_id = reference_id, standards = unname(standards),
              development = unname(development), margins = margins[endpoints],
              guard = unname(guard), target_digest = first$target_digest,
              response_evidence = first$evidence, qualified = FALSE)
  out$digest <- .ref_digest(out)
  out
}

# Integral of linear interpolants, expressed in the *original* reference
# samples. Merged-grid ordinates are not independent measurements.
.response_sensitivity <- function(wavelengths, knots, delta) {
  grid <- sort(unique(c(knots, wavelengths[wavelengths > min(knots) &
                                           wavelengths < max(knots)])))
  r <- vapply(seq_len(ncol(delta)), function(j) {
    stats::approx(knots, delta[, j], grid)$y
  }, numeric(length(grid)))
  h <- diff(grid)
  k <- seq_along(h)
  # A segment contributes h/6 times (2r0+r1, r0+2r1) at its two ends.
  coef <- matrix(0, nrow(r), ncol(r))
  coef[k, ] <- h / 6 * (2 * r[k, ] + r[k + 1L, ])
  coef[k + 1L, ] <- coef[k + 1L, ] + h / 6 * (r[k, ] + 2 * r[k + 1L, ])
  left <- findInterval(grid, wavelengths, rightmost.closed = TRUE)
  f <- (grid - wavelengths[left]) / (wavelengths[left + 1L] - wavelengths[left])
  distribute <- function(index, weight) {
    out <- matrix(0, length(wavelengths), ncol(r))
    out[unique(index), ] <- rowsum(coef * weight, index, reorder = FALSE)
    out
  }
  distribute(left, 1 - f) + distribute(left + 1L, f)
}

#' @rdname hs_response_protocol
#' @export
hs_response_audit <- function(protocol, registration, wavelengths, spectra,
                              reference_std) {
  hs_response_validate(protocol, registration)
  .ref_require(identical(protocol$contract, "response-protocol-v1"),
               "Register a two-sensor response protocol first.")
  a <- protocol$first
  b <- protocol$second
  nm <- a$response_nm
  .ref_require(.response_axis(wavelengths) && min(wavelengths) <= min(nm) &&
    max(wavelengths) >= max(nm), "The reference grid must span the response grid.")
  .ref_require(is.matrix(spectra) && is.numeric(spectra) && !is.object(spectra) &&
    nrow(spectra) == length(wavelengths) && all(is.finite(spectra)) &&
    (is.null(rownames(spectra)) ||
       all(suppressWarnings(as.numeric(rownames(spectra))) == wavelengths)) &&
    identical(colnames(spectra), protocol$standards) &&
    .response_matrix(reference_std, nrow(spectra), ncol(spectra)) &&
    identical(dimnames(spectra), dimnames(reference_std)) &&
    (a$evidence == "synthetic" || all(reference_std > 0)),
    "Supply the entire registered panel and conforming reference uncertainties.")
  delta <- cbind(a$achieved - a$target, b$achieved - a$target, b$achieved - a$achieved)
  sensitivity <- .response_sensitivity(wavelengths, nm, delta)
  tv <- vapply(seq_len(ncol(delta)), function(j) {
    .response_tv(nm, delta[, j])
  }, numeric(1))
  span <- apply(spectra, 2L, function(x) diff(range(x)))
  .ref_require(any(span > 0), "Include a structured reference spectrum.")
  u <- c(a$response_std, b$response_std, a$response_std + b$response_std)
  n <- ncol(spectra)
  out <- data.frame(
    contrast = rep(names(protocol$margins), each = n * length(a$target_nm)),
    target_nm = rep(rep(a$target_nm, each = n), 3L),
    standard = rep(protocol$standards, ncol(delta)),
    bias = c(crossprod(spectra, sensitivity)),
    tv = rep(tv, each = n), range_bound = c(outer(span, tv)),
    std_reference = c(crossprod(reference_std, abs(sensitivity))),
    std_response = rep(u, each = n)
  )
  out$std_upper <- out$std_reference + out$std_response
  out$guarded <- abs(out$bias) + protocol$guard * out$std_upper
  .ref_require(all(is.finite(out$guarded)) && all(is.finite(out$range_bound)),
               "Nonfinite spectral contrast or uncertainty.")
  out$margin <- unname(protocol$margins[out$contrast])
  out$inside <- out$guarded < out$margin
  audit <- list(contract = "response-audit-v1", results = out,
                all_inside = all(out$inside), registration = registration,
                first = a$identity, second = b$identity, target_id = a$target_id,
                reference_id = protocol$reference_id, guard = protocol$guard,
                reference_digest = .ref_digest(list(wavelengths, spectra, reference_std)),
                response_evidence = protocol$response_evidence,
                target_digest = protocol$target_digest, qualified = FALSE)
  audit$digest <- .ref_digest(audit)
  audit
}
