#' Read a Cubert .cu3s Session File
#'
#' Reads Cubert session files using the `cuvis.r` package, an R wrapper
#' for the Cubert CUVIS C SDK
#' (see \url{https://github.com/CTTIR/cuvis.r}).
#'
#' The processing context automatically loads dark/white references embedded
#' in the session file, so separate reference files are typically not needed.
#'
#' Cubert reflectance values are stored as uint16 scaled by 10000
#' (i.e. 10000 = 100% reflectance). This function automatically converts
#' to fractional reflectance without clipping when the effective mode is reflectance.
#'
#' @param path Path to `.cu3s` Cubert session file.
#' @param index Integer. Measurement index within session (1-based). Default `1`.
#'   Must be a finite positive whole number within the session's measurements;
#'   fractional indices are rejected before SDK initialization.
#' @param mode Character. Use `"stored"` (default) or explicitly reprocess to `"reflectance"`,
#'   `"spectral_radiance"`, `"dark_subtract"`, `"raw"`.
#' @param settings_dir Character or `NULL`. Path to the CUVIS settings
#'   directory (e.g., `"C:/ProgramData/cuvis"`). If `NULL` (default), uses
#'   the `CUVIS_SETTINGS` environment variable or a temporary directory.
#' @param verbose Logical. Print progress messages. Default `TRUE`.
#'
#' @param slot One-based physical slot. Supply either slot or the compressed index.
#' @param rows,cols,bands Optional one-based native selections. Bands must be unique.
#' @return An [hsi_cube] with provenance, original mode codes and quality fields.
#'   Stored reads never trigger processing. Use `hs_physical()` for strict checks.
#'
#' @examples
#' \donttest{
#' # Requires the cuvis.r package, the proprietary Cubert CUVIS SDK and the
#' # vendor sample data; does nothing where any of them is missing.
#' if (requireNamespace("cuvis.r", quietly = TRUE) &&
#'     cuvis.r::cuvis_available() &&
#'     !is.null(cuvis.r::cuvis_sample_data("test_mesu.cu3s"))) {
#'   cube <- hs_read_cubert(cuvis.r::cuvis_sample_data("test_mesu.cu3s"))
#'   dim(cube)
#' }
#' }
#'
#' @export
hs_read_cubert <- function(path, index = 1L,
                           mode = c("stored", "reflectance", "spectral_radiance",
                                    "dark_subtract", "raw"),
                           settings_dir = NULL,
                           verbose = TRUE, slot = NULL, rows = NULL, cols = NULL, bands = NULL) {
  if (!is.null(slot) && !missing(index)) cli::cli_abort("Supply index or slot, never both.")
  if (!is.numeric(index) || is.complex(index) || length(index) != 1L ||
      !is.finite(index) || index < 1 || index != floor(index) ||
      index > .Machine$integer.max) {
    cli::cli_abort("Measurement index must be a finite positive integer.")
  }
  index <- as.integer(index)
  rlang::check_installed("cuvis.r",
    reason = "to read Cubert .cu3s files",
    action = function(pkg, ...) {
      cli::cli_inform(c(
        "i" = "Install with: {.code install.packages('remotes'); remotes::install_github('CTTIR/cuvis.r')}",
        "i" = "Also requires the Cubert CUVIS SDK: {.url https://cloud.cubert-gmbh.de/s/qpxkyWkycrmBK9m}"
      ))
    }
  )

  if (!file.exists(path)) {
    cli::cli_abort("File not found: {.file {path}}")
  }

  mode <- match.arg(mode)

  if (verbose) cli::cli_inform("Reading Cubert session: {.file {basename(path)}}")

  sdk <- .hs_cubert_api()
  sdk$cuvis_init(settings_dir)
  session <- sdk$cuvis_session(path)
  if (is.null(slot)) {
    if (index > length(session)) cli::cli_abort("Measurement index {index} exceeds session size.")
    info <- sdk$cuvis_session_info(session)
    if (info$slots == info$frames) {
      slot <- index
    } else {
      map <- sdk$cuvis_slot_index(session)
      slot <- map$slot[which(map$compressed_index == index)]
      if (length(slot) != 1L) cli::cli_abort("Cannot resolve compressed measurement index.")
    }
  } else index <- NA_integer_
  read <- sdk$cuvis_read_slot(session, slot, rows = rows, cols = cols, bands = bands, mode = mode)
  if (read$status != "ok") {
    cli::cli_abort("Requested cube is {read$status}. Inspect the slot or specify a supported processing mode.",
                   class = "hs_slot_unavailable")
  }
  md <- read$after
  domain <- switch(as.character(md$processing_mode), "0" = "raw", "1" = "dark_subtract",
                   "2" = "reflectance", "3" = "spectral_radiance", "5" = "preview", "unknown")
  if (!length(read$wavelengths)) cli::cli_abort("Missing spectral wavelength axis.")
  q <- read$quality
  original <- read[["stored_quality"]]
  status <- read$provenance$stored_quality_status
  if (mode != "stored" && !identical(status, "no_stored_image") &&
      (is.null(original) || (!is.null(status) && !identical(status, "available")))) {
    # A missing original plane or incompatible grid cannot certify support.
    original <- matrix(NA_integer_, dim(read$values)[1], dim(read$values)[2])
  }
  meta <- list(source = "Cubert", camera = md$product_name, serial = md$serial_number,
    source_file = normalizePath(path), processing_mode = domain,
    sdk_mode = md$processing_mode, sdk_source_mode = read$before$processing_mode,
    sdk_capture_mode = md$processing_mode_at_capture, integration_time_ms = md$integration_time,
    measurement_name = md$name, measurement_index = index, slot = as.integer(slot),
    sdk_frame_id = md$measurement_frame_id, capture_time_ms = md$capture_time,
    source_sequence = md$session_info_sequence_no, frame_flags = read$frame_flags,
    stored_flags = read$before$measurement_flags %||%
      (if (mode == "stored") read$frame_flags else NA_integer_),
    native_quality = q, stored_quality = original,
    selection = read$selection, sdk_provenance = read$provenance,
    encoding = if (domain == "reflectance") "cuvis_uint16" else "native")
  ans <- hsi_cube(read$values, as.numeric(read$wavelengths), metadata = meta,
                  mask = if (is.null(q)) NULL else q == 0L & !is.na(q))
  if (domain == "reflectance") {
    ans <- hs_physical(ans, "exploratory")
    # Require explicit opt-in before subsequent quantitative use of flagged frames.
    ans$metadata$quality_policy <- "strict"
  }
  ans
}

# Only negotiate the slot contract when Cubert access is requested. Older
# releases must not silently use the in-place recalculation path.
.hs_cubert_api <- function() {
  methods <- c("cuvis_init", "cuvis_session", "cuvis_session_info",
               "cuvis_slot_index", "cuvis_read_slot")
  if (!all(methods %in% getNamespaceExports("cuvis.r"))) {
    cli::cli_abort("Update cuvis.r to a version providing cuvis_read_slot().",
                   class = "hs_reader_incompatible")
  }
  stats::setNames(lapply(methods, function(m) getExportedValue("cuvis.r", m)), methods)
}
