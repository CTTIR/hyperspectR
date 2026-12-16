# Tests for hs_read_cubert. The real cuvis.r path requires the Cubert CUVIS
# SDK, so the success path is exercised via mocked cuvis.r bindings.

test_that("hs_read_cubert errors when cuvis.r is unavailable", {
  # rlang::check_installed aborts when the package can't be loaded.
  testthat::local_mocked_bindings(
    is_installed = function(...) FALSE,
    .package = "rlang"
  )
  expect_error(
    suppressMessages(hs_read_cubert("anything.cu3s", verbose = FALSE))
  )
})

test_that("hs_read_cubert errors on missing file when cuvis.r present", {
  # Neutralise the dependency guard itself: mocking `is_installed` is not
  # enough, because `check_installed()` does not route through the exported
  # binding, so the guard fired before the file check could be reached.
  testthat::local_mocked_bindings(
    check_installed = function(...) invisible(TRUE),
    .package = "rlang"
  )
  expect_error(
    hs_read_cubert("definitely_missing.cu3s", verbose = FALSE),
    "File not found"
  )
})

test_that("hs_read_cubert reads via mocked cuvis.r (reflectance scaling)", {
  skip_if_not_installed("cuvis.r")
  skip_if_not_installed("withr")

  dir <- withr::local_tempdir()
  fake <- file.path(dir, "session.cu3s")
  writeLines("x", fake)

  wl <- seq(500, 540, by = 10)
  raw_cube <- array(5000, dim = c(3, 4, length(wl)))  # uint16 scaled by 10000
  attr(raw_cube, "wavelengths") <- wl

  testthat::local_mocked_bindings(
    is_installed = function(...) TRUE,
    .package = "rlang"
  )
  testthat::local_mocked_bindings(.hs_cubert_api = function() list(
    cuvis_init = function(...) invisible(NULL),
    cuvis_session = function(...) list(1),
    cuvis_session_info = function(...) list(frames = 1L, slots = 1L),
    cuvis_read_slot = function(session, slot, mode, ...) {
      stopifnot(mode %in% c("stored", "raw"))
      md <- list(processing_mode = if (mode == "raw") 0L else 2L,
                 product_name = "FakeCam", integration_time = 10)
      list(status = "ok", before = md, after = md, frame_flags = 0L,
           wavelengths = attr(raw_cube, "wavelengths"), values = raw_cube)
    }
  ))

  cube <- hs_read_cubert(fake, verbose = FALSE)
  expect_s3_class(cube, "hsi_cube")
  expect_equal(dim(cube), c(3, 4, length(wl)))
  # 5000 / 10000 = 0.5 in reflectance mode
  expect_equal(unique(as.vector(cube$data)), 0.5)
  expect_equal(cube$metadata$camera, "FakeCam")
  expect_equal(cube$metadata$processing_mode, "reflectance")
})

test_that("hs_read_cubert raw mode skips reflectance scaling and is verbose", {
  skip_if_not_installed("cuvis.r")
  skip_if_not_installed("withr")

  dir <- withr::local_tempdir()
  fake <- file.path(dir, "session.cu3s")
  writeLines("x", fake)

  wl <- seq(500, 520, by = 10)
  raw_cube <- array(5000, dim = c(2, 2, length(wl)))
  attr(raw_cube, "wavelengths") <- wl

  testthat::local_mocked_bindings(
    is_installed = function(...) TRUE,
    .package = "rlang"
  )
  testthat::local_mocked_bindings(.hs_cubert_api = function() list(
    cuvis_init = function(...) invisible(NULL),
    cuvis_session = function(...) list(1),
    cuvis_session_info = function(...) list(frames = 1L, slots = 1L),
    cuvis_read_slot = function(session, slot, mode, ...) {
      stopifnot(mode %in% c("stored", "raw"))
      md <- list(processing_mode = if (mode == "raw") 0L else 2L,
                 product_name = "FakeCam", integration_time = 10)
      list(status = "ok", before = md, after = md, frame_flags = 0L,
           wavelengths = attr(raw_cube, "wavelengths"), values = raw_cube)
    }
  ))

  expect_message(
    cube <- hs_read_cubert(fake, mode = "raw", verbose = TRUE),
    "Reading Cubert"
  )
  expect_equal(unique(as.vector(cube$data)), 5000)
  expect_equal(cube$metadata$processing_mode, "raw")
})

test_that("reprocessing cannot clear an original Cubert reference warning", {
  skip_if_not_installed("cuvis.r")
  fake <- withr::local_tempfile()
  writeLines("session", fake)
  local_mocked_bindings(.hs_cubert_api = function() list(
    cuvis_init = function(...) NULL,
    cuvis_session = function(...) list(1),
    cuvis_read_slot = function(session, slot, mode, ...) {
      list(status = "ok", before = list(measurement_flags = 2L, processing_mode = 2L),
           after = list(measurement_flags = 0L, processing_mode = 2L),
           frame_flags = 0L, quality = matrix(0L, 1, 2),
           stored_quality = matrix(c(24L, 0L), 1),
           wavelengths = c(530, 610), values = array(5000, c(1, 2, 2)))
    }
  ))
  z <- suppressMessages(hs_read_cubert(fake, mode = "reflectance", slot = 1L))
  expect_identical(z$metadata$stored_flags, 2L)
  expect_identical(z$metadata$frame_flags, 0L)
  expect_error(hs_physical(z), class = "hs_quality_error")
  expect_equal(summary(z)$band_counts, c(0, 0))
  expect_identical(z$metadata$stored_quality, matrix(c(24L, 0L), 1))
  expect_equal(summary(hs_physical(z, "exploratory"))$band_counts, c(1, 1))
})

test_that("a lost original plane cannot grant strict support", {
  skip_if_not_installed("cuvis.r")
  fake <- withr::local_tempfile()
  writeLines("session", fake)
  local_mocked_bindings(.hs_cubert_api = function() list(
    cuvis_init = function(...) NULL,
    cuvis_session = function(...) list(1),
    cuvis_read_slot = function(session, slot, mode, ...) {
      md <- list(measurement_flags = 0L, processing_mode = 2L)
      list(status = "ok", before = md, after = md, frame_flags = 0L,
           provenance = list(stored_quality_status = status),
           quality = matrix(0L, 1, 2), wavelengths = c(530, 610),
           values = array(5000, c(1, 2, 2)))
    }
  ))
  read <- function() {
    suppressMessages(hs_read_cubert(fake, mode = "reflectance", slot = 1L))
  }
  for (status in c("missing_plane", "grid_mismatch")) {
    z <- read()
    expect_error(hs_physical(z), class = "hs_quality_error")
    expect_equal(summary(z)$band_counts, c(0, 0))
  }
  status <- "no_stored_image"
  expect_equal(summary(hs_physical(read()))$band_counts, c(2, 2))
})
