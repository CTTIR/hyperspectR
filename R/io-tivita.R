#' Read a TIVITA Suite Recording
#'
#' Reads a Diaspective Vision TIVITA `*_SpecCube.dat` or `SpecCube.dat` recording through the
#' \pkg{tivis.r} package and returns it as an [hsi_cube].
#'
#' Unlike the Cubert reader, this needs no vendor SDK: the TIVITA container is
#' a plain binary format and \pkg{tivis.r} is pure R.
#'
#' Acquisition metadata from the Suite's `*_meta.log` is attached to the cube
#' when present, along with the paths of the parameter images the Suite
#' exported beside the recording (RGB rendering, oxygenation, NIR perfusion,
#' THI, TWI). Those are vendor outputs for comparison, not independent
#' physiological ground truth or equivalents of this package's research indices.
#'
#' A logged Absorbance export is marked `vendor_absorbance`. Neither its
#' logarithm base nor its processing history is inferred. RawLinear is
#' labelled `raw` and still requires independent calibration evidence.
#'
#' @param path Path to a `*_SpecCube.dat` file.
#' @param bands Optional integer vector of band indices to read. `NULL`
#'   (default) reads all bands.
#' @param verbose Logical. Print progress messages. Default `TRUE`.
#'
#' @param profile Optional declared profile from tivis.r.
#' @param space Native storage coordinates or explicitly registered display layout.
#' @param rows,cols Optional one-based spatial indices.
#' @return An [hsi_cube] preserving native floats. A nominal axis without
#'   independent evidence is labelled unknown for quantitative operations.
#'
#' @seealso [hs_read_cube()] for extension-based dispatch,
#'   [hs_read_cubert()] for Cubert session files.
#'
#' @examples
#' if (requireNamespace("tivis.r", quietly = TRUE)) {
#'   cube <- hs_read_tivita(tivis.r::tivis_example_file(), verbose = FALSE)
#'   dim(cube)
#' }
#'
#' @export
hs_read_tivita <- function(path, bands = NULL, verbose = TRUE, profile = NULL,
                           space = c("storage", "display"), rows = NULL, cols = NULL) {
  space <- match.arg(space)
  rlang::check_installed("tivis.r",
    reason = "to read TIVITA .dat recordings",
    action = function(pkg, ...) {
      cli::cli_inform(c(
        "i" = "Install with: {.code install.packages('remotes'); remotes::install_github('CTTIR/tivis.r')}",
        "i" = "No vendor SDK is required: {.pkg tivis.r} is pure R."
      ))
    }
  )

  if (!file.exists(path)) {
    cli::cli_abort("File not found: {.file {path}}")
  }

  if (verbose) cli::cli_inform("Reading TIVITA cube: {.file {basename(path)}}")

  if ("tivis_read_window" %in% getNamespaceExports("tivis.r")) {
    read_window <- getExportedValue("tivis.r", "tivis_read_window")
    w <- read_window(path, rows = rows, cols = cols, bands = bands,
                     profile = profile, space = space)
  } else {
    # Old readers can only attest to native arrays in storage coordinates.
    if (!is.null(profile) || !is.null(rows) || !is.null(cols) || space != "storage") {
      cli::cli_abort("Update tivis.r to a version providing tivis_read_window().",
                     class = "hs_reader_incompatible")
    }
    arr <- tivis.r::tivis_read_cube(path, bands = bands)
    h <- tivis.r::tivis_read_header(path)
    w <- list(data = arr, wavelengths = NULL, bands = bands %||% seq_len(h$bands),
      source_rows = seq_len(dim(arr)[1]), source_cols = seq_len(dim(arr)[2]),
      profile = list(value_unit = "unknown", scale = NA_real_, bands = h$bands,
                     evidence = list(wavelengths = "unavailable")),
      qc = list(ambient = NA, ambient_pixels = NA_real_, log_status = "unverified"))
  }
  arr <- w$data
  wl <- w$wavelengths
  supplied <- length(wl) == dim(arr)[3] && all(is.finite(wl))
  known <- supplied && !any(w$profile$evidence$wavelengths %in% c("nominal", "unavailable"))
  if (!supplied) wl <- tivis.r::tivis_get_wavelengths(w$profile$bands)[w$bands]
  attr(arr, "wavelengths") <- NULL
  log_file <- .hs_tivita_log(path)
  raw_meta <- if (is.null(log_file)) list() else tivis.r::tivis_get_metadata(log_file)
  refs <- if (is.null(log_file)) character() else tivis.r::tivis_reference_images(path)

  metadata <- list(
    source = "TIVITA",
    file = path,
    timestamp = tivis.r::tivis_parse_timestamp(basename(path)),
    processing_mode = switch(w$profile$value_unit, reflectance = "reflectance",
      absorbance = "vendor_absorbance", raw_linear = "raw", "unknown"),
    wavelengths_known = known, wavelength_evidence = w$profile$evidence$wavelengths,
    encoding = "linear", physical_gain = w$profile$scale, physical_offset = 0,
    ambient = w$qc$ambient, ambient_pixels = w$qc$ambient_pixels, log_status = w$qc$log_status,
    acquisition_qc = w$qc, native_flags = w$flags, profile = w$profile, space = space,
    selection = list(rows = w$source_rows, cols = w$source_cols, bands = w$bands),
    vendor_mode = raw_meta$Aufnahme$Aufnahmemodus %||% NA_character_,
    camera_id = raw_meta$Camera$CamID %||% NA_character_,
    integration_time = raw_meta$Camera$Exposure %||% NA_real_,
    software_version = raw_meta$SW$Version %||% NA_character_,
    reference_images = refs,
    tivita_meta = raw_meta
  )

  if (verbose) {
    axis <- if (known) paste0(min(wl), "-", max(wl), " nm") else "wavelengths unavailable"
    cli::cli_inform("{dim(arr)[2]} cols x {dim(arr)[1]} rows x {dim(arr)[3]} bands, {axis}")
  }

  hsi_cube(data = arr, wavelengths = wl, metadata = metadata)
}


# Unprefixed recordings have no pairing key for logs or previews.
.hs_tivita_log <- function(path) {
  if (grepl("_SpecCube[.]dat$", path)) sub("_SpecCube[.]dat$", "_meta.log", path)
}

# Does this file look like a TIVITA container? The header is three big-endian
# uint32 dimensions, and the file size must equal 12 + w*h*b*4 exactly. That
# arithmetic is specific enough to distinguish TIVITA from a headerless ENVI
# .dat without relying on the extension.
.is_tivita_file <- function(path) {
  if (!file.exists(path)) return(FALSE)
  size <- file.size(path)
  if (is.na(size) || size <= 12) return(FALSE)

  dims <- tryCatch({
    con <- file(path, "rb")
    on.exit(close(con), add = TRUE)
    readBin(con, what = "integer", n = 3L, size = 4L, endian = "big")
  }, error = function(e) NULL)

  if (is.null(dims) || length(dims) < 3L || anyNA(dims) || any(dims <= 0L)) {
    return(FALSE)
  }
  isTRUE(size == 12 + prod(as.double(dims)) * 4)
}
