#' Define Rectangular ROI
#'
#' Creates a rectangular region of interest on an HSI cube.
#'
#' @param cube An [hsi_cube] object.
#' @param x_range Numeric vector of length 2 (column indices, min and max).
#' @param y_range Numeric vector of length 2 (row indices, min and max).
#'
#' @return A list with class `"hsi_roi"` containing the mask and bounds.
#'
#' @examples
#' cube <- hs_example_cube()
#' roi <- hs_roi_rect(cube, x_range = c(5, 15), y_range = c(5, 15))
#' sum(roi$mask)
#'
#' @export
hs_roi_rect <- function(cube, x_range, y_range) {
  .validate_cube(cube)

  d <- dim(cube$data)
  mask <- matrix(FALSE, nrow = d[1], ncol = d[2])

  for (bounds in list(x_range, y_range)) {
    if (length(bounds) != 2L || any(!is.finite(bounds)) || any(bounds != as.integer(bounds)) || bounds[1] > bounds[2]) {
      cli::cli_abort("ROI ranges must be ordered pairs of finite integer coordinates.")
    }
  }
  y_idx <- which(seq_len(d[1]) >= y_range[1] & seq_len(d[1]) <= y_range[2])
  x_idx <- which(seq_len(d[2]) >= x_range[1] & seq_len(d[2]) <= x_range[2])
  mask[y_idx, x_idx] <- TRUE

  result <- list(
    mask = mask,
    type = "rectangle",
    x_range = x_range,
    y_range = y_range
  )
  class(result) <- "hsi_roi"
  result
}

#' Define Polygon ROI
#'
#' Creates a polygon region of interest using point-in-polygon testing of
#' integer pixel centres. A half-open ray-crossing rule handles boundaries;
#' reversing the vertex order leaves the selected pixels unchanged.
#'
#' @param cube An [hsi_cube] object.
#' @param vertices Matrix with columns `x` and `y` (polygon vertices in pixel
#'   coordinates).
#'
#' @return A list with class `"hsi_roi"` containing the mask.
#'
#' @examples
#' cube <- hs_example_cube()
#' verts <- matrix(c(5, 5, 15, 15, 5, 20, 5, 20), ncol = 2,
#'                 dimnames = list(NULL, c("x", "y")))
#' roi <- hs_roi_polygon(cube, verts)
#'
#' @export
hs_roi_polygon <- function(cube, vertices) {
  .validate_cube(cube)

  if (is.data.frame(vertices)) vertices <- as.matrix(vertices)
  if (!is.matrix(vertices) || !is.numeric(vertices) || ncol(vertices) != 2L || nrow(vertices) < 3L || any(!is.finite(vertices))) {
    cli::cli_abort("{.arg vertices} must have 2 columns (x, y).")
  }

  d <- dim(cube$data)
  mask <- matrix(FALSE, nrow = d[1], ncol = d[2])

  # Point-in-polygon test using ray casting
  poly_x <- vertices[, 1]
  poly_y <- vertices[, 2]
  n_verts <- nrow(vertices)

  mask[] <- .point_in_polygon(
    px = rep(seq_len(d[2]), each = d[1]), py = rep(seq_len(d[1]), times = d[2]),
    poly_x, poly_y, n_verts
  )

  result <- list(
    mask = mask,
    type = "polygon",
    vertices = vertices
  )
  class(result) <- "hsi_roi"
  result
}

#' Compute ROI Statistics
#'
#' Computes per-band spectral statistics within a region of interest.
#'
#' @param cube An [hsi_cube] object.
#' @param roi An `hsi_roi` object (from [hs_roi_rect()] or [hs_roi_polygon()]),
#'   or a logical mask matrix.
#'
#' @return A [tibble::tibble] with columns `wavelength`, `mean`, `sd`, `median`,
#'   `min`, `max`, `n_pixels`, `n_roi_pixels`, `valid_fraction`, and
#'   `n_repaired_pixels`. Counts and fractions are per band; SD describes
#'   spatial variation, not uncertainty of an independent-group mean. For
#'   an unknown axis, `wavelength` is missing and `band` gives the source index.
#'
#' @examples
#' cube <- hs_example_cube()
#' roi <- hs_roi_rect(cube, x_range = c(5, 15), y_range = c(5, 15))
#' stats <- hs_roi_stats(cube, roi)
#' head(stats)
#'
#' @export
hs_roi_stats <- function(cube, roi) {
  .validate_cube(cube)

  if (inherits(roi, "hsi_roi")) {
    mask <- roi$mask
  } else if (is.logical(roi) && is.matrix(roi)) {
    mask <- roi
  } else {
    cli::cli_abort("{.arg roi} must be an {.cls hsi_roi} object or logical matrix.")
  }

  d <- dim(cube$data)
  .validate_spatial_mask(mask, cube)
  requested_n <- sum(mask)
  unknown <- identical(cube$metadata$wavelengths_known, FALSE)
  axis <- if (unknown) rep(NA_real_, d[3]) else cube$wavelengths
  if (!is.null(cube$mask)) mask <- mask & cube$mask
  n_pixels <- sum(mask)

  if (n_pixels == 0L) {
    cli::cli_warn("ROI contains no pixels.")
    result <- tibble::tibble(
      wavelength = axis,
      mean = NA_real_, sd = NA_real_, median = NA_real_,
      min = NA_real_, max = NA_real_, n_pixels = 0L, n_roi_pixels = requested_n,
      valid_fraction = if (requested_n > 0L) 0 else NA_real_, n_repaired_pixels = 0L
    )
    if (unknown) result$band <- .native_band_indices(cube)
    return(result)
  }

  # Extract ROI pixels
  result <- tibble::tibble(
    wavelength = axis,
    mean = NA_real_,
    sd = NA_real_,
    median = NA_real_,
    min = NA_real_,
    max = NA_real_,
    n_pixels = as.integer(n_pixels), n_roi_pixels = requested_n,
    valid_fraction = NA_real_, n_repaired_pixels = 0L
  )

  if (unknown) result$band <- .native_band_indices(cube)
  # Reshape the cube once; masked and nonfinite values are already NA.
  selected <- which(mask)
  roi_values <- .pixel_matrix(cube)[selected, , drop = FALSE]
  repaired <- cube$metadata$repair_mask
  if (!is.null(repaired)) repaired <- as.logical(repaired)[selected]
  for (b in seq_len(d[3])) {
    finite <- !is.na(roi_values[, b])
    band_vals <- roi_values[finite, b]
    result$n_pixels[b] <- length(band_vals)
    result$valid_fraction[b] <- length(band_vals) / requested_n
    if (!is.null(repaired)) result$n_repaired_pixels[b] <- sum(repaired & finite, na.rm = TRUE)
    if (!length(band_vals)) next
    result$mean[b] <- mean(band_vals, na.rm = TRUE)
    result$sd[b] <- stats::sd(band_vals, na.rm = TRUE)
    result$median[b] <- stats::median(band_vals, na.rm = TRUE)
    result$min[b] <- min(band_vals, na.rm = TRUE)
    result$max[b] <- max(band_vals, na.rm = TRUE)
  }

  result
}

#' Point-in-Polygon Test (Ray Casting)
#'
#' Vectorized over the points `px`, `py`; the loop runs over polygon edges.
#' @noRd
.point_in_polygon <- function(px, py, poly_x, poly_y, n) {
  inside <- rep(FALSE, length(px))
  j <- n
  for (i in seq_len(n)) {
    crosses <- which((poly_y[i] > py) != (poly_y[j] > py))
    if (length(crosses)) {
      # Use the same lower-to-upper edge arithmetic for either winding. A
      # crossing edge cannot be horizontal, so no denominator epsilon is needed.
      edge <- if (poly_y[i] < poly_y[j]) c(i, j) else c(j, i)
      weight <- .normalize_range(py[crosses], poly_y[edge])
      crossing <- (1 - weight) * poly_x[edge[1]] + weight * poly_x[edge[2]]
      flip <- crosses[px[crosses] < crossing]
      inside[flip] <- !inside[flip]
    }
    j <- i
  }
  inside
}
