#' Convert Reflectance to Absorbance
#'
#' Computes `A(lambda) = -log10(R(lambda))`. Values of R at or below zero
#' become missing unless a positive sensitivity floor is supplied.
#'
#' @param cube An [hsi_cube] object with reflectance values.
#' @param floor Optional positive replacement for nonpositive reflectance.
#'
#' @return An [hsi_cube] object with absorbance values.
#'
#' @examples
#' cube <- hs_example_cube()
#' abs_cube <- hs_absorbance(cube)
#'
#' @export
hs_absorbance <- function(cube, floor = NULL) {
  .validate_cube(cube)

  if (!is.null(floor) && (length(floor) != 1L || !is.numeric(floor) || !is.finite(floor) || floor <= 0 || floor >= 1)) cli::cli_abort("floor must be finite and between zero and one.")
  domain <- cube$metadata$processing_mode %||% "unknown"
  if (!identical(domain, "reflectance")) cli::cli_abort("Absorbance conversion requires reflectance; current domain is {domain}.")
  cube <- .hs_ready(cube)
  data <- array(.pixel_matrix(cube), dim(cube$data))
  clipped <- is.finite(data) & data <= 0
  data[clipped | !is.finite(data)] <- NA_real_
  if (!is.null(floor)) data[clipped] <- floor
  cube$metadata$value_unit <- "absorbance"
  cube$metadata$absorbance_clipped <- clipped
  data <- -log10(data)

  cube$data <- data
  .record_step(cube, "absorbance", list(floor = floor), "absorbance")
}

#' Continuum Removal
#'
#' Removes the spectral continuum (convex hull) from each spectrum. Useful
#' for enhancing absorption features and normalizing baseline variations.
#'
#' @param cube An [hsi_cube] object.
#' @param method Character. `"division"` (default) divides by the continuum,
#'   `"subtraction"` subtracts the continuum.
#'
#' @return An [hsi_cube] object with continuum-removed spectra.
#'
#' @examples
#' cube <- hs_example_cube()
#' cr <- hs_continuum_removal(cube, method = "division")
#'
#' @references
#' Clark, R. N. and Roush, T. L. (1984). Reflectance spectroscopy:
#' quantitative analysis techniques for remote sensing applications.
#' *Journal of Geophysical Research: Solid Earth*, 89(B7), 6329-6340.
#' `doi:10.1029/JB089iB07p06329`
#'
#' @export
hs_continuum_removal <- function(cube, method = c("division", "subtraction")) {
  .validate_cube(cube)
  method <- match.arg(method)

  d <- dim(cube$data)
  pixel_mat <- .pixel_matrix(cube)
  wl <- cube$wavelengths

  cr_mat <- matrix(NA_real_, nrow = nrow(pixel_mat), ncol = ncol(pixel_mat))

  for (i in which(.valid_pixels(cube))) {
    spec <- pixel_mat[i, ]
    hull <- .convex_hull_upper(wl, spec)

    if (method == "division") {
      hull[hull == 0] <- 1e-10
      cr_mat[i, ] <- spec / hull
    } else {
      cr_mat[i, ] <- spec - hull
    }
  }

  cube$data <- array(cr_mat, dim = d)
  cube$metadata$continuum_removed <- method
  .record_step(cube, "continuum_removal", list(method = method), "continuum_removed")
}

#' Resample Spectra to New Wavelength Grid
#'
#' Interpolates the spectral data to a new set of wavelength positions.
#'
#' @param cube An [hsi_cube] object.
#' @param target_wavelengths Numeric vector. Target wavelength positions in nm.
#' @param method Character. Interpolation method: `"linear"` (default),
#'   `"spline"`.
#'
#' @details Band-specific quality flags are not interpolated. Existing
#'   calibration and absorbance flags move to `metadata$source_spectral_qc`,
#'   where each record retains its original `wavelengths` and named `flags`.
#'   Their former current-grid fields are removed. Repeated resampling without
#'   new flags does not duplicate these records; spatial subsetting retains
#'   aligned source flags without changing their original spectral axis.
#' @return An [hsi_cube] object with resampled spectra.
#'
#' @examples
#' cube <- hs_example_cube()
#' resampled <- hs_resample(cube, target_wavelengths = seq(450, 900, by = 10))
#' length(resampled$wavelengths)
#'
#' @export
hs_resample <- function(cube, target_wavelengths, method = "linear") {
  cube <- .hs_ready(cube)
  .validate_cube(cube)
  method <- match.arg(method, c("linear", "spline"))

  d <- dim(cube$data)
  .require_wavelengths(cube)
  if (length(cube$wavelengths) < 2L) cli::cli_abort("Resampling requires at least two input bands.")
  if (!length(target_wavelengths) || any(!is.finite(target_wavelengths)) || anyDuplicated(target_wavelengths) ||
      is.unsorted(target_wavelengths) || min(target_wavelengths) < min(cube$wavelengths) || max(target_wavelengths) > max(cube$wavelengths)) {
    cli::cli_abort("Target wavelengths must be unique, increasing and within measured wavelength coverage; extrapolation is not supported.")
  }
  n_new_bands <- length(target_wavelengths)
  pixel_mat <- .pixel_matrix(cube)

  resampled <- matrix(NA_real_, nrow = nrow(pixel_mat), ncol = n_new_bands)

  for (i in which(.valid_pixels(cube))) {
    if (method == "linear") {
      resampled[i, ] <- stats::approx(cube$wavelengths, pixel_mat[i, ],
                                       xout = target_wavelengths,
                                       rule = 2)$y
    } else {
      resampled[i, ] <- stats::spline(cube$wavelengths, pixel_mat[i, ],
                                       xout = target_wavelengths,
                                       method = "natural")$y
    }
  }

  new_fwhm <- if (!is.null(cube$fwhm)) {
    stats::approx(cube$wavelengths, cube$fwhm,
                  xout = target_wavelengths, rule = 2)$y
  } else {
    NULL
  }

  metadata <- cube$metadata
  fields <- intersect(.spectral_quality_fields(), names(metadata))
  flags <- metadata[fields]
  flags <- flags[!vapply(flags, is.null, logical(1))]
  if (length(flags)) {
    for (flag in flags) {
      if (!is.logical(flag) || !is.array(flag) ||
          !identical(unname(dim(flag)), unname(d))) {
        cli::cli_abort("Current spectral QC flags must match the cube before resampling.")
      }
    }
    metadata[["source_spectral_qc"]] <- c(metadata[["source_spectral_qc"]] %||% list(),
      list(list(wavelengths = cube$wavelengths, flags = flags)))
  }
  metadata[fields] <- NULL
  if (!is.null(metadata$native_flags)) {
    metadata$source_native_flags <- list(wavelengths = cube$wavelengths, flags = metadata$native_flags)
    metadata$native_flags <- NULL
  }
  # A resampled grid has no one-to-one native band mapping. Retain the
  # source receipt separately and never index it as current-grid support.
  if (!is.null(metadata[["hypermodR"]])) {
    metadata$source_hypermodR <- metadata[["hypermodR"]]
    metadata[["hypermodR"]] <- NULL
  }
  metadata$physical_gain <- metadata$physical_offset <- NULL
  metadata$selection$bands <- NULL
  result <- hsi_cube(
    data = array(resampled, dim = c(d[1], d[2], n_new_bands)),
    wavelengths = target_wavelengths,
    fwhm = new_fwhm,
    metadata = metadata,
    mask = cube$mask
  )
  .record_step(result, "resample", list(method = method, wavelengths = target_wavelengths))
}

#' Compute Upper Convex Hull for Continuum Removal
#' @noRd
.convex_hull_upper <- function(wl, spec) {
  n <- length(spec)
  hull <- numeric(n)

  # Simple upper convex hull using linear interpolation between hull vertices
  hull_pts <- c(1L)
  i <- 2L
  while (i <= n) {
    # Check if current point is above line from last hull point to next
    best_slope <- -Inf
    best_j <- i
    for (j in i:n) {
      slope <- (spec[j] - spec[hull_pts[length(hull_pts)]]) /
        (wl[j] - wl[hull_pts[length(hull_pts)]] + 1e-10)
      if (slope > best_slope) {
        best_slope <- slope
        best_j <- j
      }
    }
    hull_pts <- c(hull_pts, best_j)
    i <- best_j + 1L
  }

  # Interpolate hull between vertices
  hull <- stats::approx(wl[hull_pts], spec[hull_pts], xout = wl, rule = 2)$y
  hull
}
