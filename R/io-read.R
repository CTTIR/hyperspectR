#' Read an ENVI Hyperspectral Image File
#'
#' Reads ENVI format hyperspectral data consisting of a `.hdr` header file
#' and a binary data file. Supports BSQ, BIL, and BIP interleave formats.
#' A declared `data ignore value` becomes `NA` in either backend. Signed
#' 32-bit integer payloads retain their full range as R double values.
#'
#' @param path Path to the ENVI header file (.hdr) or binary file.
#' @param backend Character. `"auto"` (default) uses the deterministic built-in reader. `"builtin"` forces pure-R reader.
#'   `"terra"` forces terra (errors if not installed).
#' @param bands Integer vector of band indices to read. Default `NULL` = all.
#' @param extent Numeric vector `c(row_start, row_end, col_start, col_end)` for
#'   spatial subset. Default `NULL` = full image.
#' @param verbose Logical. Print progress messages. Default `TRUE`.
#'
#' @return An [hsi_cube] object.
#'
#' @examples
#' hdr_path <- hs_example_files()
#' cube <- hs_read_envi(hdr_path, verbose = FALSE)
#' dim(cube)
#'
#' @export
hs_read_envi <- function(path, backend = "auto", bands = NULL,
                         extent = NULL, verbose = TRUE) {
  backend <- match.arg(backend, c("auto", "builtin", "terra"))

  # Resolve header and data file paths
  paths <- .resolve_envi_paths(path)
  hdr_path <- paths$hdr
  dat_path <- paths$dat

  if (!file.exists(hdr_path)) {
    cli::cli_abort("Header file not found: {.file {hdr_path}}")
  }
  if (!file.exists(dat_path)) {
    cli::cli_abort("Data file not found: {.file {dat_path}}")
  }

  # Parse header
  header <- .parse_envi_header(hdr_path)
  .validate_envi_input(header, dat_path, bands, extent)

  if (verbose) {
    cli::cli_inform("Reading ENVI file: {.file {basename(dat_path)}}")
    cli::cli_inform("  {header$samples} cols x {header$lines} rows x {header$bands} bands ({header$interleave})")
  }

  # Use terra backend only if explicitly requested
  if (backend == "terra" && !is.null(header$physical_gain)) {
    cli::cli_abort("Scaled ENVI data require the built-in reader to avoid implicit GDAL conversion.",
                   class = "hs_encoding_error")
  }
  if (backend == "terra") {
    if (!requireNamespace("terra", quietly = TRUE)) {
      cli::cli_abort("Package {.pkg terra} is required for backend='terra'. Install with {.code install.packages('terra')}.")
    }
    cube_data <- .read_envi_terra(dat_path, header, bands, extent)
  } else {
    cube_data <- .read_envi_builtin(dat_path, header, bands, extent)
  }

  if (!is.null(header$data_ignore_value)) {
    ignored <- header$data_ignore_value
    if (header$data_type == 4L && is.finite(ignored)) {
      # Compare in the payload's precision, including decimal float32 sentinels.
      ignored <- readBin(writeBin(ignored, raw(), size = 4L), "double", n = 1L, size = 4L)
    }
    if (is.nan(ignored)) cube_data[is.nan(cube_data)] <- NA_real_
    else cube_data[!is.na(cube_data) & cube_data == ignored] <- NA_real_
  }

  # Extract wavelengths
  wavelengths <- header$wavelength
  if (!is.null(bands)) {
    wavelengths <- wavelengths[bands]
  }

  fwhm <- header$fwhm
  if (!is.null(fwhm) && !is.null(bands)) {
    fwhm <- fwhm[bands]
  }

  # Build metadata
  metadata <- list(
    source_file = normalizePath(hdr_path, mustWork = FALSE),
    interleave = header$interleave,
    data_type = header$data_type,
    wavelengths_known = header$wavelengths_known,
    data_ignore_value = header$data_ignore_value,
    physical_gain = if (is.null(bands)) header$physical_gain else header$physical_gain[bands],
    physical_offset = if (is.null(bands)) header$physical_offset else header$physical_offset[bands],
    encoding = if (!is.null(header$physical_gain)) "linear" else NULL,
    processing_mode = header$processing_mode %||% "unknown"
  )
  if (!is.null(header$description)) metadata$description <- header$description
  if (!is.null(header$sensor_type)) metadata$sensor_type <- header$sensor_type

  if (verbose) {
    cli::cli_inform("  Wavelength range: {round(min(wavelengths))}-{round(max(wavelengths))} nm")
  }

  hsi_cube(
    data = cube_data,
    wavelengths = wavelengths,
    fwhm = fwhm,
    metadata = metadata
  )
}

#' Read a Multi-Channel TIFF File
#'
#' Reads a multi-band TIFF file as a hyperspectral cube. Requires the `terra`
#' package for TIFF reading.
#'
#' @param path Path to multi-channel TIFF file.
#' @param wavelengths Numeric vector of wavelengths (required for TIFF files
#'   as they lack spectral metadata).
#' @param fwhm Numeric vector of FWHM values. Default `NULL`.
#' @param quantity Explicit TIFF quantity, independent of the wavelength declaration.
#' @param gain,offset Linear conversion parameters applied by `hs_physical()`.
#' @param verbose Logical. Print progress messages. Default `TRUE`.
#'
#' @return An [hsi_cube] object.
#'
#' @examples
#' \donttest{
#' if (requireNamespace("terra", quietly = TRUE)) {
#'   cube <- hs_example_cube()
#'   path <- file.path(tempdir(), "example_cube.tif")
#'   hs_write_tiff(cube, path, verbose = FALSE)
#'   back <- hs_read_tiff(path, wavelengths = cube$wavelengths, verbose = FALSE)
#'   dim(back)
#' }
#' }
#'
#' @export
hs_read_tiff <- function(path, wavelengths, fwhm = NULL, verbose = TRUE,
                         quantity = "unknown", gain = NULL, offset = 0) {
  if (!is.character(quantity) || length(quantity) != 1L || is.na(quantity) ||
      !quantity %in% c("unknown", "reflectance", "raw", "absorbance")) cli::cli_abort("Invalid TIFF quantity.")
  if (quantity == "reflectance" && is.null(gain)) cli::cli_abort("Declare a TIFF gain, including one for fractions.")
  if (!requireNamespace("terra", quietly = TRUE)) {
    cli::cli_abort(c(
      "!" = "Package {.pkg terra} is required to read TIFF files.",
      "i" = "Install with {.code install.packages('terra')}."
    ))
  }

  if (!file.exists(path)) {
    cli::cli_abort("File not found: {.file {path}}")
  }

  if (verbose) cli::cli_inform("Reading TIFF: {.file {basename(path)}}")

  r <- terra::rast(path)
  n_layers <- terra::nlyr(r)

  if (length(wavelengths) != n_layers) {
    cli::cli_abort(
      "Length of {.arg wavelengths} ({length(wavelengths)}) must match number of TIFF bands ({n_layers})."
    )
  }

  vals <- terra::values(r)
  rows <- terra::nrow(r)
  cols <- terra::ncol(r)
  data <- aperm(array(vals, dim = c(cols, rows, n_layers)), c(2, 1, 3))

  if (verbose) {
    cli::cli_inform("  {cols} cols x {rows} rows x {n_layers} bands")
  }

  hsi_cube(
    data = data,
    wavelengths = wavelengths,
    fwhm = fwhm,
    metadata = list(source_file = normalizePath(path, mustWork = FALSE),
                    processing_mode = quantity, encoding = if (!is.null(gain)) "linear" else NULL,
                    physical_gain = gain, physical_offset = offset)
  )
}

#' Read a Hyperspectral Data Cube from Any Supported Format
#'
#' Auto-detects format from file extension and dispatches to the appropriate
#' reader. Supported formats: ENVI (.hdr), TIFF (.tif/.tiff), Cubert (.cu3s).
#'
#' @param path Path to the hyperspectral data file.
#' @param ... Additional arguments passed to the format-specific reader.
#'
#' @return An [hsi_cube] object.
#'
#' @examples
#' hdr_path <- hs_example_files()
#' cube <- hs_read_cube(hdr_path, verbose = FALSE)
#' dim(cube)
#'
#' @export
hs_read_cube <- function(path, ...) {
  if (!file.exists(path)) {
    cli::cli_abort("File not found: {.file {path}}")
  }

  ext <- tolower(tools::file_ext(path))

  switch(ext,
    hdr = hs_read_envi(path, ...),
    # `.dat` is ambiguous: it is both the ENVI binary sidecar and the TIVITA
    # container. Decide on content rather than extension -- an ENVI .dat needs
    # a sibling .hdr, whereas a TIVITA .dat carries its own dimension header.
    dat = .read_dat_dispatch(path, ...),
    img = , raw = , bsq = , bil = , bip = hs_read_envi(path, ...),
    tif = , tiff = hs_read_tiff(path, ...),
    cu3s = hs_read_cubert(path, ...),
    cli::cli_abort(c(
      "!" = "Unsupported file extension: {.val {ext}}",
      "i" = "Supported formats: ENVI (.hdr, .dat/.img/.raw/.bsq/.bil/.bip),
             TIFF (.tif/.tiff), Cubert (.cu3s), TIVITA (.dat)"
    ))
  )
}


# Route a .dat file to the reader its content implies.
.read_dat_dispatch <- function(path, ...) {
  hdr <- paste0(tools::file_path_sans_ext(path), ".hdr")
  if (file.exists(hdr)) {
    return(hs_read_envi(path, ...))
  }
  if (.is_tivita_file(path)) {
    return(hs_read_tivita(path, ...))
  }
  cli::cli_abort(c(
    "Cannot determine the format of {.file {basename(path)}}.",
    "x" = "No ENVI header {.file {basename(hdr)}} sits beside it, and its
           first 12 bytes do not describe a TIVITA cube.",
    "i" = "For ENVI data, supply the {.file .hdr} file.",
    "i" = "For TIVITA data, call {.fn hs_read_tivita} directly to see why the
           header was rejected."
  ))
}


# ---- Internal ENVI parsing functions ----

#' Resolve ENVI Header and Data File Paths
#' @noRd
.resolve_envi_paths <- function(path) {
  ext <- tolower(tools::file_ext(path))
  base <- tools::file_path_sans_ext(path)

  if (ext == "hdr") {
    hdr <- path
    # Try common data file extensions
    dat_exts <- c("dat", "img", "raw", "bsq", "bil", "bip", "")
    dat <- NULL
    for (e in dat_exts) {
      candidate <- if (e == "") base else paste0(base, ".", e)
      if (file.exists(candidate) && candidate != hdr) {
        signature <- readBin(candidate, "raw", n = 5L)
        is_header <- length(signature) == 5L && identical(signature[1:4], charToRaw("ENVI")) && signature[5] %in% as.raw(c(10, 13, 32))
        if (is_header) next
        if (!is.null(dat)) cli::cli_abort("Ambiguous ENVI companions; supply the intended binary file path explicitly.")
        dat <- candidate
      }
    }
    if (is.null(dat)) {
      cli::cli_abort("Cannot find data file for header: {.file {path}}")
    }
  } else {
    dat <- path
    hdr <- paste0(base, ".hdr")
  }

  list(hdr = hdr, dat = dat)
}

#' Parse ENVI Header File
#' @noRd
.parse_envi_header <- function(path) {
  lines <- readLines(path, warn = FALSE)
  if (!length(lines) || !grepl("^ENVI[[:space:]]*$", lines[1])) cli::cli_abort("Invalid ENVI header signature.")

  # Remove "ENVI" header line if present
  if (length(lines) > 0L && grepl("^ENVI", lines[1])) {
    lines <- lines[-1L]
  }

  # Join continuation lines (lines starting with whitespace or within {})
  joined <- character()
  current <- ""
  in_braces <- FALSE

  for (line in lines) {
    line <- trimws(line, which = "right")
    if (nchar(line) == 0L) next

    if (in_braces) {
      current <- paste0(current, " ", trimws(line))
      if (grepl("\\}", line)) {
        in_braces <- FALSE
        joined <- c(joined, current)
        current <- ""
      }
    } else if (grepl("\\{", line) && !grepl("\\}", line)) {
      in_braces <- TRUE
      current <- line
    } else {
      joined <- c(joined, line)
    }
  }
  if (in_braces) cli::cli_abort("Unterminated ENVI header field.")

  # Parse key = value pairs
  header <- list()
  for (line in joined) {
    if (!grepl("=", line)) next
    parts <- strsplit(line, "=", fixed = TRUE)[[1]]
    key <- trimws(tolower(parts[1]))
    val <- trimws(paste(parts[-1], collapse = "="))
    header[[key]] <- val
  }

  # Extract required fields
  result <- list()
  for (name in c("samples", "lines", "bands")) {
    result[[name]] <- .envi_header_integer(header[[name]], name, minimum = 1)
  }
  result$data_type <- .envi_header_integer(header[["data type"]] %||% "4", "data type", minimum = 1)
  result$interleave <- tolower(header[["interleave"]] %||% "bsq")
  result$byte_order <- .envi_header_integer(header[["byte order"]] %||% "0", "byte order")
  result$header_offset <- .envi_header_integer(header[["header offset"]] %||% "0", "header offset")
  if (!is.null(header[["data ignore value"]])) {
    ignored <- suppressWarnings(as.numeric(header[["data ignore value"]]))
    if (length(ignored) != 1L || (!is.finite(ignored) && !is.nan(ignored))) {
      cli::cli_abort("ENVI data ignore value must be a finite number or NaN.")
    }
    result$data_ignore_value <- ignored
  }
  # Parse wavelengths
  wl_str <- header[["wavelength"]]
  result$wavelengths_known <- !is.null(wl_str)
  wl_units <- tolower(header[["wavelength units"]] %||% "nanometers")
  if (!is.null(wl_str)) {
    wl_str <- gsub("[{}]", "", wl_str)
    result$wavelength <- as.numeric(strsplit(trimws(wl_str), "[,\\s]+")[[1]])
    # Convert micrometers to nm if needed
    wl_units <- tolower(header[["wavelength units"]] %||% "nanometers")
    if (grepl("micro|^um$", wl_units)) {
      result$wavelength <- result$wavelength * 1000
    }
  } else {
    result$wavelength <- seq_len(result$bands)
  }

  # Parse FWHM
  fwhm_str <- header[["fwhm"]]
  if (!is.null(fwhm_str)) {
    fwhm_str <- gsub("[{}]", "", fwhm_str)
    result$fwhm <- as.numeric(strsplit(trimws(fwhm_str), "[,\\s]+")[[1]])
  }

  if (!is.null(result$fwhm) && grepl("micro|^um$", wl_units)) result$fwhm <- result$fwhm * 1000
  if (length(result$wavelength) != result$bands || any(!is.finite(result$wavelength)) ||
      any(result$wavelength <= 0) || anyDuplicated(result$wavelength)) {
    cli::cli_abort("ENVI wavelengths must be finite, positive, unique and match bands.")
  }
  if (!is.null(result$fwhm) && (length(result$fwhm) != result$bands ||
      any(!is.finite(result$fwhm)) || any(result$fwhm <= 0))) cli::cli_abort("ENVI FWHM must be positive and match bands.")
  if (!is.null(wl_str) && !grepl("nano|micro|^nm$|^um$", wl_units)) cli::cli_abort("Unsupported wavelength units: {wl_units}")
  result$processing_mode <- header[["hyperspectr domain"]]
  numeric_field <- function(key) {
    value <- header[[key]]
    if (is.null(value)) return(NULL)
    x <- suppressWarnings(as.numeric(strsplit(trimws(gsub("[{}]", "", value)), "[,[:space:]]+")[[1L]]))
    if (any(!is.finite(x)) || !length(x) %in% c(1L, result$bands)) {
      cli::cli_abort("Invalid ENVI calibration field {key}.")
    }
    x
  }
  factor <- numeric_field("reflectance scale factor")
  gain <- numeric_field("data gain values")
  offset <- numeric_field("data offset values")
  if (!is.null(factor)) {
    if (length(factor) != 1L || factor <= 0 || !is.null(gain) || !is.null(offset) ||
        !is.null(result$processing_mode) && !result$processing_mode %in% c("reflectance", "unknown")) {
      cli::cli_abort("Conflicting ENVI reflectance scale or gain and offset declarations.")
    }
    result$processing_mode <- "reflectance"
    gain <- 1 / factor
  }
  if (!is.null(gain) || !is.null(offset)) {
    if (is.null(gain) || any(gain <= 0)) cli::cli_abort("Positive ENVI gain required.")
    result$physical_gain <- rep_len(gain, result$bands)
    result$physical_offset <- rep_len(offset %||% 0, result$bands)
  }
  # Optional fields
  result$description <- header[["description"]]
  result$sensor_type <- header[["sensor type"]]

  result
}

.envi_header_integer <- function(value, name, minimum = 0) {
  value <- suppressWarnings(as.numeric(value))
  if (length(value) != 1L || !is.finite(value) || value < minimum ||
      value != floor(value) || value > .Machine$integer.max) {
    cli::cli_abort("ENVI header {name} must be a whole integer of at least {minimum} within the supported range.")
  }
  as.integer(value)
}

#' ENVI Data Type to R Type Mapping
#' @noRd
.envi_type_info <- function(data_type) {
  switch(as.character(data_type),
    "1"  = list(what = "integer", size = 1L, signed = FALSE),  # uint8
    "2"  = list(what = "integer", size = 2L, signed = TRUE),   # int16
    "3"  = list(what = "integer", size = 4L, signed = TRUE),   # int32
    "4"  = list(what = "double",  size = 4L, signed = TRUE),   # float32
    "5"  = list(what = "double",  size = 8L, signed = TRUE),   # float64
    "12" = list(what = "integer", size = 2L, signed = FALSE),  # uint16
    cli::cli_abort("Unsupported ENVI data type: {data_type}")
  )
}

#' Read ENVI Binary (Pure R Implementation)
#' @noRd
.read_envi_builtin <- function(dat_path, header, bands, extent) {
  type_info <- .envi_type_info(header$data_type)
  endian <- if (header$byte_order == 0L) "little" else "big"

  n_rows <- header$lines
  n_cols <- header$samples
  n_bands <- header$bands
  n_total <- prod(as.double(c(n_rows, n_cols, n_bands)))

  con <- file(dat_path, "rb")
  on.exit(close(con), add = TRUE)

  # Skip header offset
  if (header$header_offset > 0L) {
    readBin(con, "raw", n = header$header_offset)
  }

  # Read all data
  if (type_info$what == "double") {
    raw_data <- readBin(con, what = "double", n = n_total,
                        size = type_info$size, endian = endian)
  } else {
    raw_data <- readBin(con, what = "integer", n = n_total,
                        size = type_info$size, signed = type_info$signed,
                        endian = endian)
    raw_data <- as.numeric(raw_data)
    # R reserves this int32 bit pattern for NA; ENVI signed integers do not.
    if (header$data_type == 3L) raw_data[is.na(raw_data)] <- -2147483648
  }

  if (length(raw_data) != n_total) cli::cli_abort("Truncated ENVI data: expected {n_total} values, received {length(raw_data)}.")

  # Reshape based on interleave
  data <- switch(header$interleave,
    bsq = {
      # Band Sequential: [bands][rows][cols]
      arr <- array(raw_data, dim = c(n_cols, n_rows, n_bands))
      aperm(arr, c(2, 1, 3))
    },
    bil = {
      # Band Interleaved by Line: [rows][bands][cols]
      arr <- array(raw_data, dim = c(n_cols, n_bands, n_rows))
      aperm(arr, c(3, 1, 2))
    },
    bip = {
      # Band Interleaved by Pixel: [rows][cols][bands]
      arr <- array(raw_data, dim = c(n_bands, n_cols, n_rows))
      aperm(arr, c(3, 2, 1))
    },
    cli::cli_abort("Unsupported interleave: {header$interleave}")
  )

  # Apply spatial subset
  if (!is.null(extent)) {
    data <- data[extent[1]:extent[2], extent[3]:extent[4], , drop = FALSE]
  }

  # Apply band subset
  if (!is.null(bands)) {
    data <- data[, , bands, drop = FALSE]
  }

  data
}

#' Read ENVI via terra Backend
#' @noRd
.read_envi_terra <- function(dat_path, header, bands, extent) {
  r <- terra::rast(dat_path, noflip = TRUE)
  vals <- terra::values(r)
  n_rows <- terra::nrow(r)
  n_cols <- terra::ncol(r)
  n_bands <- terra::nlyr(r)

  data <- aperm(array(vals, dim = c(n_cols, n_rows, n_bands)), c(2, 1, 3))

  if (!is.null(extent)) {
    data <- data[extent[1]:extent[2], extent[3]:extent[4], , drop = FALSE]
  }
  if (!is.null(bands)) {
    data <- data[, , bands, drop = FALSE]
  }

  data
}

.validate_envi_input <- function(header, path, bands, extent) {
  type <- .envi_type_info(header$data_type)
  if (!header$interleave %in% c("bsq", "bil", "bip")) cli::cli_abort("Unsupported interleave: {header$interleave}")
  if (length(header$byte_order) != 1L || is.na(header$byte_order) || !header$byte_order %in% 0:1) cli::cli_abort("ENVI byte order must be 0 or 1.")
  if (length(header$header_offset) != 1L || !is.finite(header$header_offset) || header$header_offset < 0) cli::cli_abort("Invalid ENVI header offset.")
  expected <- prod(as.double(c(header$lines, header$samples, header$bands))) * type$size + header$header_offset
  actual <- file.info(path)$size
  if (!is.finite(expected) || !is.finite(actual) || actual < expected) {
    cli::cli_abort("Truncated ENVI data: expected at least {expected} bytes, found {actual}.")
  }
  if (!is.null(bands) && (!length(bands) || any(!is.finite(bands)) ||
      any(bands != as.integer(bands)) || any(bands < 1 | bands > header$bands) || anyDuplicated(bands))) {
    cli::cli_abort("Band indices must be unique integers within the available bands.")
  }
  if (!is.null(extent) && (length(extent) != 4L || any(!is.finite(extent)) ||
      any(extent != as.integer(extent)) || any(extent < 1) || extent[1] > extent[2] ||
      extent[3] > extent[4] || extent[2] > header$lines || extent[4] > header$samples)) {
    cli::cli_abort("Extent must contain ordered row/column bounds within image dimensions.")
  }
  invisible(header)
}
