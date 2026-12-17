#' Qualify a Cube and Convert Native Reflectance Once
#'
#' Native values require explicit quantity and conversion evidence. Set
#' metadata processing_mode to "reflectance" and encoding to "cuvis_uint16"
#' for Cubert counts, or supply a numeric physical_gain and physical_offset
#' for a declared linear encoding. A plain declared reflectance cube uses
#' fractional units. No values are clipped. Frame flags are independent of
#' the per-pixel mask. Strict Cubert reads require clear stored and processed
#' frame flags and a quality plane. Nonzero or unknown pixel codes stay outside
#' quantitative support, including codes from before reprocessing. Strict
#' TIVITA scaling requires evidence for both unit and scale. For verified
#' raw references use [hs_reference_calibrate()]. Profile values alone do not verify
#' either quantity. Ambient warnings and malformed logs prevent strict use.
#'
#' @param cube An [hsi_cube].
#' @param policy "strict" rejects acquisition warnings and unresolved scale.
#'   "exploratory" permits warnings but still requires an explicit conversion.
#' @return A fractional reflectance cube with conversion and support metadata.
#' @export
hs_physical <- function(cube, policy = c("strict", "exploratory")) {
  .validate_cube(cube)
  policy <- match.arg(policy)
  m <- cube$metadata
  if (!identical(m$processing_mode, "reflectance")) {
    cli::cli_abort("A declared reflectance quantity is required.", class = "hs_domain_error")
  }
  qc <- m$acquisition_qc
  if (identical(policy, "strict") && (isTRUE(m$ambient) ||
      isTRUE(m$ambient_pixels > 0) || isTRUE(qc$ambient) ||
      isTRUE(qc$ambient_pixels > 0) ||
      any(qc$context %in% c("ambient_warning", "malformed", "conflict")) ||
      any(qc$log_status %in% c("malformed", "conflict")) ||
      (!is.null(m$frame_flags) && !isTRUE(m$frame_flags == 0)) ||
      (!is.null(m$stored_flags) && !isTRUE(m$stored_flags == 0)) ||
      any(m$log_status %in% c("malformed", "conflict")))) {
    cli::cli_abort("Acquisition warnings prevent strict conversion.", class = "hs_quality_error")
  }
  if (identical(policy, "strict") && identical(m$source, "TIVITA")) {
    documented <- function(x) is.character(x) && length(x) == 1L &&
      !is.na(x) && !trimws(x) %in% c("", "caller_declared", "unknown", "unavailable")
    evidence <- m$profile$evidence
    if (!documented(evidence$value_unit) || !documented(evidence$scale)) {
      cli::cli_abort("Strict TIVITA conversion requires unit and scale evidence.",
                     class = "hs_quality_error")
    }
  }
  if (identical(m$source, "Cubert")) {
    supported <- .hs_cubert_support(cube, policy, require_quality = TRUE)
    if (!is.null(supported)) {
      cube$mask <- if (is.null(cube$mask)) supported else cube$mask & supported
    }
  }
  encoding <- m$encoding %||% "fraction"
  if (!encoding %in% c("fraction", "cuvis_uint16", "linear")) {
    cli::cli_abort("Unknown reflectance encoding.", class = "hs_domain_error")
  }
  if (isTRUE(m$scale_applied) && encoding != "fraction") {
    cli::cli_abort("Conflicting conversion history would apply scaling twice.")
  }
  if (encoding != "fraction") {
    gain <- if (encoding == "cuvis_uint16") 1 / 10000 else m$physical_gain
    offset <- if (encoding == "cuvis_uint16") 0 else m$physical_offset
    n <- length(cube$wavelengths)
    valid <- function(x) is.numeric(x) && is.null(dim(x)) &&
      length(x) %in% c(1L, n) && all(is.finite(x))
    if (!valid(gain) || !valid(offset) || any(gain <= 0)) {
      cli::cli_abort("Missing or invalid physical gain or offset.", class = "hs_domain_error")
    }
    if (encoding == "cuvis_uint16") {
      if (any(cube$data < 0 | cube$data > 65535 | cube$data != floor(cube$data), na.rm = TRUE)) {
        cli::cli_abort("Cubert reflectance counts must be unsigned 16-bit integers.")
      }
      cube$data <- cube$data / 10000
    } else {
      gain <- rep_len(gain, n)
      offset <- rep_len(offset, n)
      for (j in seq_len(n)) cube$data[, , j] <- cube$data[, , j] * gain[j] + offset[j]
    }
    m$native_encoding <- encoding
    m$scale_applied <- TRUE
    m$encoding <- "fraction"
    cube$metadata <- m
    cube <- .record_step(cube, "physical", list(gain = gain, offset = offset, policy = policy))
  }
  cube$metadata$value_unit <- "fraction"
  cube$metadata$quality_policy <- policy
  cube$metadata$usable_positions <- if (is.null(cube$mask)) prod(dim(cube$data)[1:2]) else sum(cube$mask)
  cube
}

.hs_cubert_support <- function(cube, policy, require_quality = FALSE) {
  m <- cube$metadata
  q <- m$native_quality
  d <- unname(dim(cube$data)[1:2])
  if (!is.null(q) && (!is.numeric(q) || !identical(unname(dim(q)), d))) {
    cli::cli_abort("Invalid Cubert quality plane.", class = "hs_quality_error")
  }
  if (identical(policy, "strict") && (!isTRUE(m$frame_flags == 0) ||
      (!is.null(m$stored_flags) && !isTRUE(m$stored_flags == 0)) ||
      is.null(q) || all(is.na(q)))) {
    if (require_quality) {
      cli::cli_abort("Cubert quality is unresolved.", class = "hs_quality_error")
    }
    return(matrix(FALSE, d[1], d[2]))
  }
  original <- m[["stored_quality"]]
  if (!is.null(original) && (!is.numeric(original) ||
      !identical(unname(dim(original)), d))) {
    cli::cli_abort("Invalid original quality plane.", class = "hs_quality_error")
  }
  ok <- if (!is.null(q)) q == 0L & !is.na(q)
  if (is.null(original)) return(ok)
  if (identical(policy, "strict") && require_quality && all(is.na(original))) {
    cli::cli_abort("Original Cubert quality is unresolved.", class = "hs_quality_error")
  }
  clear <- original == 0L & !is.na(original)
  if (is.null(ok)) clear else ok & clear
}

#' Check Wavelength Support Without Extrapolation
#'
#' @param cube An [hsi_cube] with known wavelengths.
#' @param target_nm Positive target wavelengths, in nm.
#' @param tolerance_nm Maximum distance to a unique nearest centre, in nm.
#' @return A data frame with one row per target. Unsupported targets, including
#'   ties, ENVI bad bands and values outside the measured interval, have missing indices.
#' @export
hs_support <- function(cube, target_nm, tolerance_nm = 0) {
  .validate_cube(cube)
  .require_wavelengths(cube)
  .validate_spectral_vector(target_nm, "target_nm")
  if (!length(target_nm) || any(!is.finite(target_nm) | target_nm <= 0) ||
      !is.numeric(tolerance_nm) || length(tolerance_nm) != 1L ||
      !is.finite(tolerance_nm) || tolerance_nm < 0) cli::cli_abort("Invalid wavelength or tolerance.")
  w <- cube$wavelengths
  idx <- vapply(target_nm, function(x) {
    d <- abs(w - x)
    nearest <- which(d == min(d))
    if (x < min(w) || x > max(w) || length(nearest) != 1L ||
        d[nearest] > tolerance_nm || w[nearest] %in% cube$metadata[["excluded_wavelengths"]]) {
      NA_integer_
    } else nearest
  }, integer(1))
  data.frame(target_nm = target_nm, index = idx, achieved_nm = w[idx],
             supported = !is.na(idx), row.names = NULL)
}

.hs_ready <- function(cube) {
  if (identical(cube$metadata$processing_mode, "reflectance")) {
    hs_physical(cube, cube$metadata$quality_policy %||% "strict")
  } else cube
}

# Preserve legacy off-grid targets within half of one local sampling interval.
.hs_quant_band <- function(cube, target) {
  .require_wavelengths(cube)
  w <- cube$wavelengths
  i <- .band_index(w, target)
  spacing <- if (length(w) == 1L) 0 else min(abs(w[-i] - w[i]))
  found <- hs_support(cube, target, spacing / 2)
  if (!found$supported) cli::cli_abort("Wavelength is unsupported or ambiguous.", class = "hs_support_error")
  found$index
}
