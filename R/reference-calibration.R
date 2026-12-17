.ref_require <- function(ok, message) {
  if (!isTRUE(ok)) cli::cli_abort(message, class = "hs_calibration_error")
}

.ref_text <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x)) &&
    !tolower(trimws(x)) %in% c("unknown", "unavailable", "missing", "caller_declared")
}

.ref_sha <- function(x) .ref_text(x) && grepl("^[0-9a-f]{64}$", x)

.ref_number <- function(x) {
  is.numeric(x) && !is.object(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
}

.ref_fields <- function(x, fields) {
  is.list(x) && !anyDuplicated(names(x)) && all(fields %in% names(x))
}

.ref_digest <- function(x) {
  paste0(openssl::sha256(serialize(x, NULL, version = 2L)), collapse = "")
}

.ref_warning <- function(m) {
  qc <- m[["acquisition_qc"]]
  any(vapply(list(m, qc), function(x) {
    isTRUE(x[["ambient"]]) || isTRUE(x[["ambient_pixels"]] > 0) ||
      any(x[["context"]] %in% c("ambient_warning", "malformed", "conflict")) ||
      any(x[["log_status"]] %in% c("malformed", "conflict"))
  }, logical(1)))
}

# Elementary arithmetic still accepts anonymous arrays. It cannot certify
# recorded vendor measurements or undo a previous processing operation.
.ref_unprocessed <- function(x, allow_dark = FALSE, checked = FALSE) {
  if (!inherits(x, "hsi_cube")) return(invisible(NULL))
  m <- x$metadata
  allowed <- c("raw", "unknown", if (allow_dark) "dark_corrected")
  mode <- m[["processing_mode"]] %||% "unknown"
  flags <- m[["stored_flags"]]
  .ref_require(!anyDuplicated(names(m)) && length(mode) == 1L && mode %in% allowed &&
    !isTRUE(m[["calibrated"]]) && !isTRUE(m[["scale_applied"]]) &&
    !isTRUE(m[["white_normalized"]]) && (allow_dark || !isTRUE(m[["dark_corrected"]])) &&
    !any(m[["value_unit"]] %in% c("reflectance", "fraction", "absorbance", "radiance")) &&
    !any(m[["encoding"]] %in% c("fraction", "cuvis_uint16")) &&
    is.null(m[["hypermodR"]]) && is.null(m[["source_hypermodR"]]) &&
    is.null(m[["reference_receipt"]]) && !.ref_warning(m) &&
    !any(m[["quality_policy"]] %in% c("native", "exploratory")) &&
    (is.null(flags) || (.ref_number(flags) && flags == 0)),
    "Calibration requires unprocessed signal and references without acquisition warnings.")
  if (!checked) {
    .ref_require(!any(m[["source"]] %in% c("TIVITA", "Cubert")) &&
      is.null(m[["reference"]]) && is.null(m[["sample_valid"]]) &&
      is.null(m[["native_quality"]]) && is.null(m[["frame_flags"]]),
      "Use hs_reference_calibrate() with verified raw acquisition evidence.")
  }
}

.ref_capture <- function(x, role, template) {
  .validate_cube(x)
  .ref_unprocessed(x, checked = TRUE)
  m <- x$metadata
  a <- m[["reference"]]
  d <- dim(x$data)
  axis <- m[["wavelength_evidence"]]
  known <- m[["wavelengths_known"]]
  .ref_require(identical(d, dim(template$data)) &&
    identical(x$wavelengths, template$wavelengths) &&
    identical(x$fwhm, template$fwhm) && (is.null(known) || isTRUE(known)) &&
    (is.null(axis) || (.ref_text(axis) && !tolower(trimws(axis)) %in% c("nominal", "synthetic"))) &&
    identical(m[["selection"]], template$metadata[["selection"]]) &&
    identical(m[["source"]], template$metadata[["source"]]) &&
    identical(m[["space"]], template$metadata[["space"]]) &&
    identical(m[["geometry"]], template$metadata[["geometry"]]),
    "Require identical detector grids, selections and band responses.")
  .ref_require(identical(m[["processing_mode"]], "raw") &&
    identical(m[["encoding"]], "linear") && !length(m[["history"]]) &&
    !is.null(x$mask) && is.logical(m[["sample_valid"]]) &&
    identical(dim(m[["sample_valid"]]), d),
    "Require a raw linear cube with spatial and sample support.")
  ids <- c("sensor_id", "grid_id", "response_id", "setup_id")
  .ref_require(.ref_fields(a, c(ids, "role", "source_sha256", "integration_time_ms",
    "gain", "temperature_c", "linear", "verified")) &&
    identical(a$role, role) && .ref_sha(a$source_sha256) &&
    all(vapply(a[ids], .ref_text, logical(1))) &&
    .ref_number(a$integration_time_ms) && a$integration_time_ms > 0 &&
    .ref_number(a$gain) && a$gain > 0 && .ref_number(a$temperature_c) &&
    isTRUE(a$linear) && isTRUE(a$verified),
    "Invalid exposure role, identity or linearity evidence.")
  for (field in c(ids, "integration_time_ms", "gain", "temperature_c", "source_sha256")) {
    if (!is.null(m[[field]])) {
      .ref_require(isTRUE(all.equal(m[[field]], a[[field]], tolerance = 0)),
                   "Capture metadata contradicts the supplied reference evidence.")
    }
  }
  for (field in c("sdk_mode", "sdk_source_mode", "sdk_capture_mode")) {
    if (!is.null(m[[field]])) {
      .ref_require(.ref_number(m[[field]]) && m[[field]] == 0,
                   "Processed SDK inputs cannot be recalibrated.")
    }
  }
  f <- m[["frame_flags"]]
  if (identical(m[["source"]], "TIVITA")) {
    qc <- m[["acquisition_qc"]]
    qa <- m[["external_qa"]]
    .ref_require((is.null(f) || (length(f) == 1L && is.na(f))) &&
      .ref_fields(qc, c("ambient", "ambient_pixels", "context", "log_status", "log_sha256")) &&
      identical(qc$context, "ambient_clear") && identical(qc$log_status, "matched") &&
      isFALSE(qc$ambient) && isTRUE(qc$ambient_pixels == 0) && .ref_sha(qc$log_sha256) &&
      (is.null(qc[["mode"]]) || identical(qc[["mode"]], "raw_linear")) &&
      !any(m[["profile"]][["value_unit"]] %in% c("reflectance", "radiance", "absorbance")) &&
      inherits(qa, "hs_external_qa") &&
      .ref_fields(qa, c("verified", "raw_linear", "source_sha256",
                        "certificate_sha256", "qa_sha256")) &&
      isTRUE(qa$verified) && isTRUE(qa$raw_linear) &&
      identical(qa$source_sha256, a$source_sha256) &&
      .ref_sha(qa$certificate_sha256) && .ref_sha(qa$qa_sha256),
      "TIVITA requires clear acquisition evidence and verified external raw linear QA.")
  } else {
    .ref_require(.ref_number(f) && f == 0, "Require a measured clear frame flag.")
  }
  support <- m[["sample_valid"]] & as.vector(x$mask)
  excluded <- x$wavelengths %in% m[["excluded_wavelengths"]]
  if (any(excluded)) support[, , excluded] <- FALSE
  for (field in c("native_quality", "stored_quality")) {
    q <- m[[field]]
    if (!is.null(q)) {
      .ref_require(is.numeric(q) && identical(dim(q), d[1:2]),
                   "Original and derived quality planes must match the detector grid.")
      support <- support & as.vector(q == 0L)
    }
  }
  if (identical(m[["source"]], "Cubert")) {
    .ref_require(!is.null(m[["native_quality"]]) && isTRUE(m[["sdk_mode"]] == 0),
                 "Cubert requires original raw mode and measured pixel quality.")
  }
  list(support = support, identity = a, frame_flags = f,
       stored_flags = m[["stored_flags"]], acquisition_qc = m[["acquisition_qc"]],
       external_qa = m[["external_qa"]], input_digest = .ref_digest(x))
}

# A scaled norm avoids overflow and underflow from squaring in sensor units.
.ref_norm <- function(...) {
  terms <- list(...)
  scale <- Reduce(pmax, lapply(terms, abs))
  scale[scale == 0 & !is.na(scale)] <- 1
  scale * sqrt(Reduce(`+`, lapply(terms, function(z) (z / scale)^2)))
}

#' Compute reflectance and standard uncertainty from matched raw exposures
#'
#' Use three independent, linear detector measurements on one grid with one
#' common dark acquisition. For signal S, dark D, white W and certified
#' per-band panel factor P, the estimate is `P * (S - D) / (W - D)`.
#' The same D appears twice. With B equal to W minus D and A equal to
#' (S minus D) divided by B, the sensitivities to S, D, W and P are
#' `P/B`, `P*(A-1)/B`, `-P*A/B` and `A`. Combine their products with the
#' corresponding standard uncertainties in quadrature. This is a first-order
#' approximation for independent input errors at one pixel and band.
#' Shared panel or detector errors can correlate outputs. Do not divide their
#' uncertainty by the square root of the pixel count or use this interface
#' when an input covariance model is required.
#'
#' @param signal,dark,white Three [hsi_cube] objects with identical grids,
#'   selections, wavelengths and FWHM. Supply an explicit binary spatial mask
#'   and logical three-dimensional `metadata$sample_valid` for each. Unknown
#'   samples remain unknown unless an exclusion is known. Excluded wavelengths
#'   are unsupported. Provisional wavelength evidence prevents calibration.
#'   Metadata requires
#'   `processing_mode = "raw"`, `encoding = "linear"`, measured clear
#'   `frame_flags` and a list named `reference`. Its fields are `role`
#'   ("signal", "dark" or "white"), a distinct lowercase `source_sha256`
#'   for each exposure, `sensor_id`, `grid_id`, `response_id`, `setup_id`,
#'   positive `integration_time_ms` and `gain`, measured `temperature_c`,
#'   `linear = TRUE` and `verified = TRUE`. The setup identity must cover
#'   illumination, geometry and detector configuration. Verify the source
#'   digests, calibration records and matched conditions before calling.
#' @param panel Data frame with `wavelength` in nm in exact measurement order
#'   and `reflectance` in (0, 1]. Supply traceable response-weighted factors
#'   for the actual illumination and geometry. No interpolation is performed.
#' @param uncertainty Named list of positive finite standard uncertainties.
#'   Supply `signal`, `dark` and `white` arrays in detector units with the
#'   exact cube dimensions and `panel` as one fractional value per band.
#' @param protocol Named list with protocol `id`, documented `evidence`,
#'   `panel_id`, certificate reference `panel_evidence`, `independent = TRUE`
#'   and predeclared limits. Supply minimum white-minus-dark `min_span` in
#'   counts, minimum span divided by its standard uncertainty `min_snr`,
#'   first saturated count `saturation`, maximum fractional standard uncertainty
#'   `max_uncertainty` and nonnegative maximum temperature spread in Celsius
#'   `max_temperature_delta`. All other limits must be strictly positive.
#' @param result Output of hs_reference_calibrate().
#' @param expected_digest Optional SHA-256 digest retained independently.
#' @details A missing TIVITA frame flag stays missing. For `source = "TIVITA"`
#'   require `acquisition_qc` with matched log status, `log_sha256`,
#'   `context = "ambient_clear"`, `ambient = FALSE` and `ambient_pixels = 0`.
#'   If a mode is supplied it must be `raw_linear`.
#'   Each capture must carry `external_qa`, a list of class `hs_external_qa`
#'   with `verified = TRUE`, `raw_linear = TRUE`, matching `source_sha256`,
#'   `certificate_sha256` and `qa_sha256`. These are declarations requiring
#'   independent verification. Never substitute a zero flag. For Cubert,
#'   require a native quality plane and raw SDK mode. Stored reflectance
#'   does not meet the input contract.
#'
#'   Signal below dark is excluded and flagged. Equality is retained as zero
#'   when the other criteria pass. Report exclusions with any summaries as
#'   this selection can bias estimates near the detection limit. Finite
#'   estimates above one are flagged and retained without clipping.
#' @return A list with fractional `cube`, aligned three-dimensional
#'   `uncertainty` and tri-state `valid`, logical `flags`, `provenance`
#'   and a SHA-256 `digest` of the result payload. Invalid and unknown
#'   measurements have missing values and uncertainties. The cube spatial
#'   mask marks pixels with at least one usable band. The validator returns
#'   invisible TRUE or raises an error. A digest detects edits but does not
#'   authenticate the laboratory protocol or establish clinical accuracy.
#' @references
#' [Reflectance measurement with panel factors](https://pmc.ncbi.nlm.nih.gov/articles/PMC9269223/).
#' [NIST guidance on combining standard uncertainties](https://physics.nist.gov/cuu/Uncertainty/combination.html).
#' @examples
#' # Synthetic identities and thresholds illustrate the contract only.
#' d <- c(1L, 2L, 1L)
#' capture <- function(counts, role, key) {
#'   ref <- list(role = role, source_sha256 = strrep(key, 64),
#'     sensor_id = "demo", grid_id = "grid", response_id = "band",
#'     setup_id = "bench", integration_time_ms = 25, gain = 1,
#'     temperature_c = 20, linear = TRUE, verified = TRUE)
#'   hsi_cube(array(counts, d), 550, mask = matrix(TRUE, 1, 2),
#'     metadata = list(processing_mode = "raw", encoding = "linear",
#'       sample_valid = array(TRUE, d), frame_flags = 0L, reference = ref))
#' }
#' u <- list(signal = array(2, d), dark = array(1, d),
#'           white = array(3, d), panel = 0.01)
#' rules <- list(id = "demo", evidence = "test design", panel_id = "P",
#'   panel_evidence = "test fixture", independent = TRUE, min_span = 10,
#'   min_snr = 5, saturation = 255, max_uncertainty = .05,
#'   max_temperature_delta = 1)
#' z <- hs_reference_calibrate(capture(c(60, 255), "signal", "a"),
#'   capture(10, "dark", "b"), capture(110, "white", "c"),
#'   data.frame(wavelength = 550, reflectance = .8), u, rules)
#' hs_reference_validate(z)
#' z$cube$data
#' z$uncertainty
#' @export
hs_reference_calibrate <- function(signal, dark, white, panel, uncertainty, protocol) {
  inputs <- list(signal = signal, dark = dark, white = white)
  captures <- Map(function(x, role) .ref_capture(x, role, signal), inputs, names(inputs))
  ids <- lapply(captures, function(x) x$identity)
  .ref_require(!anyDuplicated(vapply(ids, function(a) a$source_sha256, character(1))),
               "Require three distinct exposure identities.")
  for (field in c("sensor_id", "grid_id", "setup_id", "response_id",
                  "integration_time_ms", "gain")) {
    .ref_require(all(vapply(ids, function(x) identical(x[[field]], ids$signal[[field]]),
                            logical(1))), "Acquisition settings or grid identities differ.")
  }
  labels <- c("id", "evidence", "panel_id", "panel_evidence")
  limits <- c("min_span", "min_snr", "saturation", "max_uncertainty", "max_temperature_delta")
  .ref_require(.ref_fields(protocol, c(labels, limits, "independent")) &&
    all(vapply(protocol[labels], .ref_text, logical(1))) &&
    all(vapply(protocol[limits], .ref_number, logical(1))) &&
    all(unlist(protocol[limits[1:4]]) > 0) && protocol$max_temperature_delta >= 0 &&
    protocol$min_span < protocol$saturation && isTRUE(protocol$independent),
    "Require documented protocol and panel evidence, independence and explicit thresholds.")
  temperature <- vapply(ids, function(x) x$temperature_c, numeric(1))
  .ref_require(diff(range(temperature)) <= protocol$max_temperature_delta,
               "Measured temperatures exceed the accepted spread.")
  wl <- signal$wavelengths
  d <- dim(signal$data)
  .ref_require(is.data.frame(panel) && .ref_fields(panel, c("wavelength", "reflectance")) &&
    is.numeric(panel$wavelength) && is.null(dim(panel$wavelength)) &&
    identical(as.numeric(panel$wavelength), wl) && is.numeric(panel$reflectance) &&
    is.null(dim(panel$reflectance)) && all(is.finite(panel$reflectance)) &&
    all(panel$reflectance > 0 & panel$reflectance <= 1),
    "Panel factors must be positive fractions on the exact band grid.")
  u <- uncertainty
  quantities <- c(names(inputs), "panel")
  .ref_require(.ref_fields(u, quantities) && all(vapply(quantities, function(k) {
    a <- u[[k]]
    shape <- if (k == "panel") is.null(dim(a)) && length(a) == d[3] else identical(dim(a), d)
    is.numeric(a) && !is.object(a) && shape && all(is.finite(a) & a > 0)
  }, logical(1))), "Require positive finite standard uncertainties on each input grid.")

  support <- Reduce(`&`, lapply(captures, function(x) x$support))
  flags <- list(unsupported = !is.na(support) & !support, unknown = is.na(support))
  values <- std <- array(NA_real_, d)
  valid <- support
  for (k in seq_len(d[3])) {
    s <- as.double(signal$data[, , k])
    w <- as.double(white$data[, , k])
    dark_value <- as.double(dark$data[, , k])
    p <- panel$reflectance[k]
    span <- w - dark_value
    ud <- u$dark[, , k]
    uw <- u$white[, , k]
    u_span <- .ref_norm(ud, uw)
    noise <- !is.finite(u_span) | span < protocol$min_snr * u_span
    saturated <- s >= protocol$saturation | w >= protocol$saturation |
      dark_value >= protocol$saturation
    weak <- span < protocol$min_span | span <= 0
    nonfinite <- !(is.finite(s) & is.finite(w) & is.finite(dark_value) & is.finite(span))
    span[nonfinite | weak] <- NA_real_
    ratio <- (s - dark_value) / span
    r <- p * ratio
    # The dark measurement is shared by numerator and denominator.
    combined <- .ref_norm(p * (u$signal[, , k] / span),
      p * (ratio - 1) * (ud / span), r * (uw / span), ratio * u$panel[k])
    failures <- list(nonfinite = nonfinite, saturation = saturated, weak_span = weak,
      low_snr = noise, below_dark = s < dark_value,
      numerical = !nonfinite & !weak & (!is.finite(r) | !is.finite(combined) | combined <= 0),
      uncertain = combined > protocol$max_uncertainty)
    for (name in names(failures)) {
      if (k == 1L) flags[[name]] <- array(FALSE, d)
      bad <- failures[[name]] %in% TRUE
      flags[[name]][, , k] <- bad
      valid[, , k] <- valid[, , k] & !bad
    }
    use <- valid[, , k] %in% TRUE
    r[!use] <- combined[!use] <- NA_real_
    values[, , k] <- r
    std[, , k] <- combined
  }
  flags$above_one <- is.finite(values) & values > 1
  records <- lapply(captures, function(x) {
    x$support <- NULL
    x
  })
  provenance <- list(method = "linear-panel-v1", protocol = protocol,
    captures = records, panel = panel, uncertainty_digest = .ref_digest(u),
    support_digest = .ref_digest(support), uncertainty_method = "first-order-independent")
  metadata <- list(processing_mode = "reflectance", encoding = "fraction",
    value_unit = "fraction", scale_applied = TRUE, calibrated = TRUE,
    calibration_invalid = is.na(valid) | !valid, calibration_saturated = flags$saturation,
    saturation_checked = TRUE, reference_receipt = .ref_digest(provenance))
  mask <- matrix(rowSums(matrix(valid %in% TRUE, ncol = d[3])) > 0, d[1], d[2])
  cube <- hsi_cube(values, wl, signal$fwhm, metadata, mask)
  out <- list(cube = cube, uncertainty = std, valid = valid,
              flags = flags, provenance = provenance)
  out$digest <- .ref_digest(out)
  out
}

#' @rdname hs_reference_calibrate
#' @export
hs_reference_validate <- function(result, expected_digest = NULL) {
  fields <- c("cube", "uncertainty", "valid", "flags", "provenance", "digest")
  .ref_require(.ref_fields(result, fields) && identical(names(result), fields) &&
    .ref_sha(result$digest) && identical(result$digest, .ref_digest(result[fields[-6L]])) &&
    (is.null(expected_digest) || identical(result$digest, expected_digest)),
    "Missing, changed or unexpected calibration result.")
  .validate_cube(result$cube)
  .ref_require(identical(result$cube$metadata$reference_receipt, .ref_digest(result$provenance)),
               "Calibration provenance disagrees with cube receipt.")
  invisible(TRUE)
}
