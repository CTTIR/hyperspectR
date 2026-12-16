.transport_require <- function(ok, message) {
  if (!isTRUE(ok)) cli::cli_abort(message, class = "hs_transport_error")
}

.transport_id <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
}

.transport_axis <- function(x) {
  is.numeric(x) && is.null(dim(x)) && length(x) > 1L &&
    all(is.finite(x) & x > 0) && all(diff(x) > 0)
}

.transport_seal <- function(x, type) {
  x$digest <- .object_checksum(x)
  structure(x, class = type)
}

.transport_valid <- function(x, type) {
  if (!inherits(x, type) || !is.list(x)) return(FALSE)
  y <- unclass(x)
  y$digest <- NULL
  identical(x$digest, .object_checksum(y))
}

#' Project Independent Standards and Assess Paired Stable Targets
#'
#' The forward operation integrates the product of piecewise-linear reference
#' spectra and an effective spectral response over their combined knots.
#' The denominator is the integral of the response. Include any relevant
#' illuminant weighting in the response. A native band centre alone cannot
#' identify a response. These functions never perform inverse reconstruction.
#'
#' Register one device pair and one native centre before observing validation
#' outcomes. Both devices must use the same traceable target spectra. Use
#' distinct calibration and validation days and targets. Every validation day
#' repeats the same panel, with a negative control and a signal target. Two
#' technical acquisitions per target-day use opposite camera orders and a
#' seeded first order. Archive the digest outside the analysis project.
#'
#' Only validation measurements enter the calculation. Average the two
#' repeats, weight each target equally within day and treat days as independent.
#' For each endpoint compute a Student t interval with coverage 1 minus twice
#' alpha. Expand each end by the declared systematic uncertainty. All three
#' intervals must lie strictly inside their symmetric margins. Check independent
#' day sampling and approximate normality externally. This fixed-panel result
#' cannot establish clinical or population-level equivalence.
#'
#' @param wavelengths Strictly increasing reference spectrum wavelengths in nm.
#' @param spectra Numeric matrix with wavelengths in rows and distinct named
#'   target columns, in fractional reflectance.
#' @param response_nm Strictly increasing response wavelengths in nm.
#' @param response Nonnegative effective response weights with zero endpoints.
#' @param centre_nm Native channel centre in nm.
#' @param native_nm Measured native centre grid of this specific device.
#' @param profile_id Unique device configuration identifier.
#' @param reference_id Independent traceability record identifier.
#' @param evidence One of "synthetic" or "independent". Only the latter is
#'   admissible as a declaration of independent instrument reference data.
#' @param tivita,cubert Sealed forward results, in this device order.
#' @param design Data frame with character day, target and split columns
#'   (calibration or validation), and logical control. One row per target-day.
#' @param margins,uncertainty Named numeric vectors of three predeclared limits
#'   and systematic allowances. Names are tivita, cubert and difference.
#' @param calibration_id,geometry_id,illumination_id Frozen acquisition records.
#' @param min_days Prospective minimum independent validation days, at least two.
#'   Choose using independent precision or power calculations.
#' @param alpha One-sided error probability, default 0.05.
#' @param seed Recorded positive integer for reproducible order randomisation.
#' @param protocol An unchanged paired protocol.
#' @param observations Validation schedule columns plus numeric tivita and cubert
#'   measurements, character calibration_id, geometry_id and illumination_id,
#'   and logical reference_ok, geometry_ok, stable, control_ok and independent.
#'   Every evidence check must pass. Omitting observations returns BLOCKED.
#' @param registration Previously archived protocol digest. A matching digest
#'   detects changes, without attesting to timing or authenticity.
#' @return A sealed forward result with predicted values, a sealed protocol
#'   containing the acquisition schedule, or an assessment with status, reason,
#'   day-level errors and intervals when estimable. Synthetic outcomes never
#'   count as independent evidence. No result grants clinical qualification.
#' @export
hs_forward_response <- function(wavelengths, spectra, response_nm, response,
                                centre_nm, native_nm, profile_id, reference_id,
                                evidence = "synthetic") {
  .transport_require(.transport_axis(wavelengths) && .transport_axis(response_nm) &&
    .transport_axis(native_nm), "Provide complete, increasing native and reference grids.")
  .transport_require(is.numeric(centre_nm) && length(centre_nm) == 1L &&
    centre_nm %in% native_nm && centre_nm > min(response_nm) && centre_nm < max(response_nm),
    "Unsupported native centre or response interval.")
  .transport_require(is.matrix(spectra) && is.numeric(spectra) &&
    nrow(spectra) == length(wavelengths) && ncol(spectra) > 0L && all(is.finite(spectra)) &&
    !is.null(colnames(spectra)) && !anyNA(colnames(spectra)) &&
    all(nzchar(colnames(spectra))) && !anyDuplicated(colnames(spectra)),
    "Provide finite independent spectra with unique target labels.")
  .transport_require(is.numeric(response) && is.null(dim(response)) &&
    length(response) == length(response_nm) && all(is.finite(response) & response >= 0) &&
    any(response > 0) && response[1L] == 0 && response[length(response)] == 0,
    "A measured nonnegative response with complete support is required.")
  .transport_require(min(response_nm) >= min(wavelengths) && max(response_nm) <= max(wavelengths),
    "Response support would require extrapolation.")
  .transport_require(.transport_id(profile_id) && .transport_id(reference_id) &&
    profile_id != reference_id && .transport_id(evidence) &&
    evidence %in% c("independent", "synthetic"), "Independent reference identifiers are required.")
  knots <- sort(unique(c(response_nm, wavelengths[wavelengths > min(response_nm) &
    wavelengths < max(response_nm)])))
  r <- stats::approx(response_nm, response, knots)$y
  h <- diff(knots)
  k <- seq_along(h)
  area <- sum(h * (r[k] + r[k + 1L]) / 2)
  .transport_require(is.finite(area) && area > 0, "Degenerate effective response.")
  value <- vapply(seq_len(ncol(spectra)), function(j) {
    y <- stats::approx(wavelengths, spectra[, j], knots)$y
    # Exact integral for each product of linear segments.
    sum(h * (y[k] * (2 * r[k] + r[k + 1L]) +
             y[k + 1L] * (r[k] + 2 * r[k + 1L])) / 6) / area
  }, numeric(1))
  .transport_require(all(is.finite(value)), "Forward projection produced a nonfinite result.")
  .transport_seal(list(profile_id = profile_id, centre_nm = centre_nm,
    reference_id = reference_id, evidence = evidence,
    values = stats::setNames(value, colnames(spectra)),
    reference_hash = .object_checksum(list(wavelengths, spectra)),
    response_hash = .object_checksum(list(native_nm, response_nm, response))), "hs_response")
}

#' @rdname hs_forward_response
#' @export
hs_paired_protocol <- function(tivita, cubert, design, margins, uncertainty,
                               calibration_id, geometry_id, illumination_id,
                               min_days, alpha = 0.05, seed = 1L) {
  .transport_require(.transport_valid(tivita, "hs_response") && .transport_valid(cubert, "hs_response"),
    "Both intact forward-response records are required.")
  .transport_require(tivita$centre_nm == cubert$centre_nm && tivita$profile_id != cubert$profile_id &&
    identical(tivita$reference_hash, cubert$reference_hash) &&
    identical(tivita$reference_id, cubert$reference_id) && identical(tivita$evidence, cubert$evidence),
    "Use distinct device profiles at one native centre with the same independent standards.")
  ids <- list(calibration_id = calibration_id, geometry_id = geometry_id, illumination_id = illumination_id)
  .transport_require(all(vapply(ids, .transport_id, logical(1))) &&
    !tivita$reference_id %in% c(unlist(ids), tivita$profile_id, cubert$profile_id),
    "Freeze calibration, geometry and illumination independently of the reference.")
  ends <- c("tivita", "cubert", "difference")
  triplet <- function(x) is.numeric(x) && length(x) == 3L && setequal(names(x), ends) && all(is.finite(x))
  .transport_require(triplet(margins) && triplet(uncertainty) &&
    all(uncertainty >= 0) && all(margins[ends] > uncertainty[ends]),
    "Supply positive named tolerances exceeding nonnegative uncertainty allowances.")
  scalar <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x)
  .transport_require(scalar(alpha) && alpha > 0 && alpha < 0.5 &&
    scalar(min_days) && min_days >= 2 && min_days == floor(min_days) &&
    scalar(seed) && seed > 0 && seed == floor(seed) && seed <= .Machine$integer.max,
    "Invalid alpha, minimum days or seed.")
  cols <- c("day", "target", "split", "control")
  .transport_require(is.data.frame(design) && length(names(design)) == 4L &&
    setequal(names(design), cols) && !anyNA(design) &&
    all(vapply(design[cols[1:3]], is.character, logical(1))) &&
    all(nzchar(design$day)) && all(design$target %in% names(tivita$values)) &&
    setequal(design$split, c("calibration", "validation")) && is.logical(design$control) &&
    !anyDuplicated(design[c("day", "target")]), "Invalid paired target-day design.")
  val <- design[design$split == "validation", cols]
  cal <- design[design$split == "calibration", cols]
  .transport_require(!length(intersect(val$day, cal$day)) &&
    !length(intersect(val$target, cal$target)), "Calibration and validation must use separate days and targets.")
  .transport_require(length(unique(val$day)) >= min_days &&
    nrow(val) == length(unique(val$day)) * length(unique(val$target)) &&
    nrow(unique(val[c("target", "control")])) == length(unique(val$target)) &&
    any(val$control) && any(!val$control), "Hold out a complete control and signal panel on independent days.")
  # One balanced order per pair, independent of global random state.
  order_bit <- vapply(seq_len(nrow(design)), function(i) {
    token <- .object_checksum(list(seed, design$day[i], design$target[i]))
    strtoi(substr(token, 1, 6), 16L) %% 2L == 0L
  }, logical(1))
  schedule <- design[rep(seq_len(nrow(design)), each = 2L), cols]
  rownames(schedule) <- NULL
  schedule$replicate <- rep(1:2, nrow(design))
  schedule$first <- ifelse(rep(order_bit, each = 2L) == (schedule$replicate == 1L), "tivita", "cubert")
  schedule$pair_id <- sprintf("pair-%06d", seq_len(nrow(schedule)))
  .transport_seal(list(tivita = tivita, cubert = cubert, schedule = schedule, ids = ids,
    margins = margins[ends], uncertainty = uncertainty[ends], min_days = min_days,
    alpha = alpha, seed = seed), "hs_paired_protocol")
}

#' @rdname hs_forward_response
#' @export
hs_paired_assess <- function(protocol, observations = NULL, registration = NULL) {
  block <- function(reason) list(status = "BLOCKED", reason = reason, qualified = FALSE)
  if (!.transport_valid(protocol, "hs_paired_protocol") ||
      !identical(registration, protocol$digest)) return(block("unverified_registration"))
  if (is.null(observations)) return(block("paired_study_absent"))
  plan <- protocol$schedule
  plan <- plan[plan$split == "validation", ]
  gates <- c("reference_ok", "geometry_ok", "stable", "control_ok", "independent")
  devices <- c("tivita", "cubert")
  required <- c(names(plan), devices, names(protocol$ids), gates)
  if (!is.data.frame(observations) || !all(required %in% names(observations)) ||
      anyDuplicated(names(observations)) || nrow(plan) != nrow(observations) ||
      !setequal(observations$pair_id, plan$pair_id)) return(block("missing_or_unmatched_pairs"))
  x <- observations[match(plan$pair_id, observations$pair_id), ]
  for (key in names(plan)) {
    if (!identical(x[[key]], plan[[key]])) return(block("acquisition_schedule_changed"))
  }
  for (key in names(protocol$ids)) {
    if (!identical(x[[key]], rep(protocol$ids[[key]], nrow(plan)))) return(block("acquisition_record_changed"))
  }
  for (g in gates) if (!is.logical(x[[g]]) || !isTRUE(all(x[[g]]))) return(block(g))
  for (d in devices) {
    if (!is.numeric(x[[d]]) || !is.null(dim(x[[d]])) || any(!is.finite(x[[d]]))) {
      return(block("invalid_measurement"))
    }
  }
  a <- x$tivita - protocol$tivita$values[x$target]
  b <- x$cubert - protocol$cubert$values[x$target]
  errors <- cbind(tivita = a, cubert = b, difference = b - a)
  by_day <- rowsum(errors, x$day, reorder = FALSE) / (2 * length(unique(x$target)))
  n <- nrow(by_day)
  se <- apply(by_day, 2, stats::sd) / sqrt(n)
  if (any(!is.finite(se) | se <= .Machine$double.eps)) return(block("degenerate_day_variance"))
  centre <- colMeans(by_day)
  radius <- stats::qt(1 - protocol$alpha, n - 1L) * se + protocol$uncertainty
  intervals <- data.frame(estimate = centre, lower = centre - radius, upper = centre + radius,
                          margin = protocol$margins)
  intervals$inside <- intervals$lower > -intervals$margin & intervals$upper < intervals$margin
  status <- if (protocol$tivita$evidence == "synthetic") "SYNTHETIC" else
    if (all(intervals$inside)) "WITHIN_PANEL_LIMITS" else "OUTSIDE_OR_INCONCLUSIVE"
  list(status = status, qualified = FALSE, intervals = intervals, day_errors = by_day,
       n_days = n, n_pairs = nrow(plan), registration = registration)
}
