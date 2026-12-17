#' Print an hsi_cube Object
#'
#' Displays a compact summary of the hyperspectral cube.
#'
#' @param x An [hsi_cube] object.
#' @param ... Additional arguments (ignored).
#'
#' @return Invisible `x`.
#'
#' @examples
#' cube <- hs_example_cube()
#' print(cube)
#'
#' @export
print.hsi_cube <- function(x, ...) {
  d <- dim(x$data)
  wl <- x$wavelengths

  cli::cli_h1("hsi_cube")
  cli::cli_text("Dimensions: {d[1]} rows x {d[2]} cols x {d[3]} bands")
  if (identical(x$metadata$wavelengths_known, FALSE)) {
    cli::cli_text("Wavelengths unavailable. Use source band indices.")
  } else {
    cli::cli_text("Wavelengths: {round(min(wl), 1)}-{round(max(wl), 1)} nm ({d[3]} bands)")
  }

  if (!is.null(x$fwhm)) {
    cli::cli_text("FWHM: {round(mean(x$fwhm), 1)} nm (mean)")
  }

  if (!is.null(x$mask)) {
    n_valid <- sum(x$mask)
    n_total <- prod(d[1:2])
    cli::cli_text("Mask: {n_valid}/{n_total} valid pixels ({round(100 * n_valid / n_total, 1)}%)")
  }

  values <- .pixel_matrix(x)
  data_range <- if (any(is.finite(values))) range(values, na.rm = TRUE) else c(NA_real_, NA_real_)
  cli::cli_text("Data range: [{round(data_range[1], 4)}, {round(data_range[2], 4)}]")

  if (length(x$metadata) > 0L) {
    meta_names <- paste(names(x$metadata), collapse = ", ")
    cli::cli_text("Metadata: {meta_names}")
  }

  invisible(x)
}

#' Summarize an hsi_cube Object
#'
#' Returns a named list of cube statistics including per-band means and
#' standard deviations. Explicit companion band and sample validity are
#' applied in native band order. Unknown or invalid support is excluded
#' without changing stored pixel values.
#'
#' @param object An [hsi_cube] object.
#' @param ... Additional arguments (ignored).
#'
#' @return A list of class `summary.hsi_cube` with elements `dimensions`,
#'   `wavelength_range`, `n_bands`, `data_range`, `band_means`, `band_sds`,
#'   `band_counts` (finite values per band), `n_valid_pixels` (pixels whose
#'   whole spectrum is finite and unmasked), `n_total_pixels` and `metadata`.
#'   Band statistics are named by rounded wavelength, or by the full
#'   wavelength when rounding would give two bands the same name. Printing
#'   the object shows a compact overview instead of the full list.
#'
#' @examples
#' cube <- hs_example_cube()
#' s <- summary(cube)
#' s
#' s$dimensions
#'
#' @export
summary.hsi_cube <- function(object, ...) {
  d <- dim(object$data)
  n_pixels <- d[1] * d[2]

  .validate_cube(object)
  pixels <- .pixel_matrix(object)
  unknown <- identical(object$metadata$wavelengths_known, FALSE)
  axis <- if (unknown) .native_band_indices(object) else object$wavelengths
  band_means <- colMeans(pixels, na.rm = TRUE)
  band_means[!is.finite(band_means)] <- NA_real_
  band_sds <- apply(pixels, 2L, stats::sd, na.rm = TRUE)

  result <- list(
    dimensions = d,
    wavelength_range = if (unknown) c(NA_real_, NA_real_) else range(axis),
    n_bands = d[3],
    data_range = if (any(is.finite(pixels))) range(pixels, na.rm = TRUE) else c(NA_real_, NA_real_),
    band_means = stats::setNames(band_means, .band_labels(axis, "")),
    band_sds = stats::setNames(band_sds, .band_labels(axis, "")),
    band_counts = colSums(is.finite(pixels)),
    n_valid_pixels = sum(rowSums(is.finite(pixels)) == ncol(pixels)),
    n_total_pixels = n_pixels,
    metadata = object$metadata
  )

  class(result) <- "summary.hsi_cube"
  result
}

#' Get Dimensions of an hsi_cube
#'
#' @param x An [hsi_cube] object.
#'
#' @return Integer vector `c(rows, cols, bands)`.
#'
#' @examples
#' cube <- hs_example_cube()
#' dim(cube)
#'
#' @export
dim.hsi_cube <- function(x) {
  dim(x$data)
}

#' Subset an hsi_cube Object
#'
#' Extract spatial and/or spectral subsets from a cube. Subsetting preserves
#' the `hsi_cube` class. Regular crops update companion affine coordinates,
#' native band identities and aligned quality planes. Irregular spatial
#' selections with an affine companion grid are rejected. A crop does not
#' authenticate a new restoration identity for a previously bound cube.
#'
#' @param x An [hsi_cube] object.
#' @param i Row indices (spatial).
#' @param j Column indices (spatial).
#' @param k Band indices (spectral).
#' @param ... Additional arguments (ignored).
#'
#' @return A subsetted [hsi_cube] object.
#'
#' @examples
#' cube <- hs_example_cube()
#' sub <- cube[1:10, 1:10, 1:5]
#' dim(sub)
#'
#' @export
`[.hsi_cube` <- function(x, i, j, k, ...) {
  .validate_cube(x)
  d <- dim(x$data)

  if (missing(i)) i <- seq_len(d[1])
  if (missing(j)) j <- seq_len(d[2])
  if (missing(k)) k <- seq_len(d[3])

  new_data <- x$data[i, j, k, drop = FALSE]
  new_wl <- x$wavelengths[k]
  new_fwhm <- if (!is.null(x$fwhm)) x$fwhm[k] else NULL
  new_mask <- if (!is.null(x$mask)) x$mask[i, j, drop = FALSE] else NULL

  metadata <- x$metadata
  if (!is.null(metadata[["hypermodR"]])) {
    metadata <- .hsi_subset_companion(metadata, seq_len(d[1])[i], seq_len(d[2])[j],
                                      seq_len(d[3])[k][order(new_wl)], d)
  }
  flags <- metadata[["pixel_flags"]]
  if (!is.null(flags)) {
    fd <- unname(dim(flags))
    if (!length(fd) %in% c(2L, 3L) || !identical(fd[1:2], unname(d[1:2])) ||
        (length(fd) == 3L && !fd[3] %in% c(1L, d[3]))) {
      cli::cli_abort("Incompatible pixel flag grid.")
    }
    metadata$pixel_flags <- if (is.matrix(flags)) {
      flags[i, j, drop = FALSE]
    } else if (fd[3] == 1L) {
      flags[i, j, , drop = FALSE]
    } else {
      flags[i, j, k, drop = FALSE]
    }
  }
  if (!is.null(metadata$tiff_pages)) metadata$tiff_pages <- metadata$tiff_pages[k]
  if (!is.null(metadata$native_flags)) metadata$native_flags <- metadata$native_flags[i, j, k, drop = FALSE]
  if (!is.null(metadata$source_native_flags)) {
    metadata$source_native_flags$flags <- metadata$source_native_flags$flags[i, j, , drop = FALSE]
  }
  if (!is.null(metadata$selection)) {
    for (field in c("rows", "cols", "bands")) {
      axis <- switch(field, rows = 1L, cols = 2L, bands = 3L)
      sel <- list(i, j, k)[[axis]]
      metadata$selection[[field]] <- (metadata$selection[[field]] %||% seq_len(d[axis]))[sel]
    }
  }
  for (field in c("physical_gain", "physical_offset")) {
    if (length(metadata[[field]]) > 1L) metadata[[field]] <- metadata[[field]][k]
  }
  for (field in c("native_quality", "stored_quality", "region_map", "repair_mask", "defect_mask")) {
    if (is.matrix(metadata[[field]]) && identical(unname(dim(metadata[[field]])), unname(d[1:2]))) metadata[[field]] <- metadata[[field]][i, j, drop = FALSE]
  }
  for (field in .spectral_quality_fields()) {
    if (is.array(metadata[[field]]) && identical(unname(dim(metadata[[field]])), unname(d))) metadata[[field]] <- metadata[[field]][i, j, k, drop = FALSE]
  }
  if (!is.null(metadata[["source_spectral_qc"]])) {
    metadata[["source_spectral_qc"]] <- lapply(metadata[["source_spectral_qc"]], function(record) {
      record[["flags"]] <- lapply(record[["flags"]], function(flag) flag[i, j, , drop = FALSE])
      record
    })
  }
  hsi_cube(
    data = new_data,
    wavelengths = new_wl,
    fwhm = new_fwhm,
    metadata = metadata,
    mask = new_mask
  )
}

#' Convert hsi_cube to Data Frame
#'
#' @param x An [hsi_cube] object.
#' @param ... Additional arguments (ignored).
#' @param long Logical. If `TRUE`, returns long format with columns
#'   `x`, `y`, `wavelength`, `value`. If `FALSE`, returns wide format with
#'   columns `x`, `y`, and one column per band. Default `FALSE`.
#'
#' @return A `data.frame`. Wide columns are named `band_<wavelength>` with the
#'   wavelength rounded to whole nm, or the full wavelength when rounding
#'   would give two bands the same name. When wavelengths are unknown,
#'   wide names use source band indices and long results contain missing
#'   `wavelength` values and an additional `band` column.
#'
#' @examples
#' cube <- hs_example_cube()
#' df <- as.data.frame(cube[1:3, 1:3, 1:3], long = TRUE)
#' head(df)
#'
#' @export
as.data.frame.hsi_cube <- function(x, ..., long = FALSE) {
  .validate_cube(x)
  d <- dim(x$data)
  coords <- expand.grid(y = seq_len(d[1]), x = seq_len(d[2]))
  unknown <- identical(x$metadata$wavelengths_known, FALSE)
  axis <- if (unknown) .native_band_indices(x) else x$wavelengths

  if (long) {
    # Reshape to long format
    pixel_mat <- .pixel_matrix(x)
    long_coords <- coords[rep(seq_len(nrow(coords)), each = d[3]), ]
    long_coords$wavelength <- if (unknown) NA_real_ else rep(axis, times = nrow(coords))
    if (unknown) long_coords$band <- rep(axis, times = nrow(coords))
    long_coords$value <- as.vector(t(pixel_mat))
    rownames(long_coords) <- NULL
    long_coords[, c("x", "y", "wavelength", "value", if (unknown) "band")]
  } else {
    # Wide format
    pixel_mat <- .pixel_matrix(x)
    colnames(pixel_mat) <- .band_labels(axis)
    cbind(coords[, c("x", "y")], as.data.frame(pixel_mat))
  }
}

#' Convert hsi_cube to Tibble
#'
#' @param x An [hsi_cube] object.
#' @param ... Additional arguments (ignored).
#' @param long Logical. If `TRUE` (default), returns long format. See
#'   [as.data.frame.hsi_cube()] for details.
#' @param .name_repair Name repair strategy (passed to [tibble::as_tibble()]).
#'
#' @return A [tibble::tibble].
#'
#' @examples
#' cube <- hs_example_cube()
#' tb <- tibble::as_tibble(cube[1:3, 1:3, 1:3])
#' head(tb)
#'
#' @name as_tibble.hsi_cube
#' @exportS3Method tibble::as_tibble
as_tibble.hsi_cube <- function(x, ..., long = TRUE, .name_repair = "unique") {
  df <- as.data.frame.hsi_cube(x, long = long)
  tibble::as_tibble(df, .name_repair = .name_repair)
}

# Companion fields describe the sorted grid. Preserve the native lookup while
# reordering a band selection into the same order as the child wavelengths.
.hsi_subset_companion <- function(m, rows, cols, bands, d) {
  h <- m[["hypermodR"]]
  if (is.null(h)) return(m)
  if (!is.list(h)) cli::cli_abort("Invalid companion metadata.")
  if (anyNA(c(rows, cols, bands)) || !length(rows) || !length(cols)) {
    cli::cli_abort("Companion grid requires nonempty known indices.")
  }
  g <- h$geometry
  if (!is.null(g)) {
    stride <- function(v) {
      if (length(v) == 1L) return(1)
      steps <- unique(diff(v))
      if (length(steps) != 1L || steps == 0) {
        cli::cli_abort("An irregular crop has no single affine companion grid.")
      }
      steps
    }
    delta <- c(stride(cols), stride(rows))
    start <- c(cols[1], rows[1]) - 1
    if (!is.numeric(g$origin) || length(g$origin) != 2L ||
        !identical(dim(g$transform), c(3L, 3L))) {
      cli::cli_abort("Invalid companion geometry.")
    }
    g$origin <- g$origin + start
    if (any(delta != 1)) {
      shift <- diag(c(delta, 1))
      shift[1:2, 3] <- g$origin
      g$transform <- g$transform %*% shift
      g$origin <- c(0, 0)
    }
    if (!is.null(g$rows)) g$rows <- g$rows[rows]
    if (!is.null(g$cols)) g$cols <- g$cols[cols]
    if (!is.null(g$native_origin)) {
      g$native_origin <- as.numeric(g$transform %*% c(g$origin, 1))[1:2]
    }
    h$geometry <- g
  }
  if (!is.null(h$sorted_to_native)) {
    if (length(h$sorted_to_native) != d[3]) cli::cli_abort("Stale native band identity.")
    h$sorted_to_native <- h$sorted_to_native[bands]
    if (!is.null(h$native_band_map)) {
      map <- h$native_band_map
      h$native_band_map <- map[map$native_index %in% h$sorted_to_native, , drop = FALSE]
      h$inverse_sort <- match(h$native_band_map$native_index, h$sorted_to_native)
    }
  }
  if (!is.null(h$spatial_masks)) {
    h$spatial_masks <- lapply(h$spatial_masks, function(v) {
      if (!is.null(v)) v[rows, cols, drop = FALSE] else NULL
    })
  }
  qc <- h$hv_qc
  if (!is.null(qc)) {
    if (!is.null(qc$uncertainty)) {
      if (!identical(dim(qc$uncertainty), dim(qc$valid))) {
        cli::cli_abort("Incompatible companion uncertainty.")
      }
      qc$uncertainty <- qc$uncertainty[rows, cols, bands, , drop = FALSE]
    }
    qc$valid <- qc$valid[rows, cols, bands, , drop = FALSE]
    qc$band_valid <- qc$band_valid[bands, , drop = FALSE]
    qc$quality <- qc$quality[rows, cols, , drop = FALSE]
    if (!is.null(qc$stored_quality)) {
      qc$stored_quality <- qc$stored_quality[rows, cols, , drop = FALSE]
    }
    qc$spatial <- qc$spatial[rows, cols, , drop = FALSE]
    h$hv_qc <- qc
  }
  # A bound parent's identity remains unchanged. Only its originator may
  # authenticate a derived cube for later restoration.
  m$hypermodR <- h
  m
}

# Companion support belongs to the measured grid. Restrict it to the same
# columns as the requested data before any reduction or model input.
.hsi_companion_pixels <- function(x, object, bands) {
  h <- object$metadata[["hypermodR"]]
  d <- unname(dim(object$data))
  selected <- seq_len(d[3])
  if (!is.null(bands)) selected <- selected[bands]
  map <- h$native_band_map
  if (!is.null(map$valid)) {
    idx <- match(h$sorted_to_native, map$native_index)
    if (!is.logical(map$valid) || length(idx) != d[3] ||
        anyNA(idx) || anyDuplicated(idx) || anyDuplicated(map$native_index) ||
        !isTRUE(all.equal(map$wavelength[idx], object$wavelengths,
                          check.attributes = FALSE))) {
      cli::cli_abort("Incompatible companion band validity.")
    }
    x[, !map$valid[idx[selected]] %in% TRUE] <- NA_real_
  }
  qc <- h$hv_qc
  if (!is.null(qc)) {
    if (!is.logical(qc$valid) || !identical(unname(dim(qc$valid)), c(d, 1L)) ||
        !is.logical(qc$band_valid) || !identical(unname(dim(qc$band_valid)), c(d[3], 1L)) ||
        !is.logical(qc$spatial) || !identical(unname(dim(qc$spatial)), c(d[1:2], 1L))) {
      cli::cli_abort("Incompatible companion sample validity.")
    }
    x[!qc$spatial %in% TRUE, ] <- NA_real_
    x[, !qc$band_valid[selected, 1] %in% TRUE] <- NA_real_
    v <- if (is.null(bands)) qc$valid else qc$valid[, , selected, , drop = FALSE]
    x[!v %in% TRUE] <- NA_real_
  }
  x
}
