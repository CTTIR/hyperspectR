test_that("Cubert encoded reflectance is scaled exactly once with independent QC", {
  x <- hsi_cube(array(c(5000, 0, 15000, 10000), c(1,2,2)), c(500, 910),
    metadata = list(processing_mode = "reflectance", encoding = "cuvis_uint16",
                    frame_flags = 80L, native_quality = matrix(c(24L,0L),1)))
  expect_error(hs_physical(x), class = "hs_quality_error")
  expect_error(hs_absorbance(x), class = "hs_quality_error")
  a <- hs_physical(x, "exploratory")
  expect_identical(as.vector(a$data), c(.5,0,1.5,1))
  expect_identical(hs_physical(a, "exploratory"), a)
  expect_equal(hs_absorbance(a)$data[1], .301030, tolerance = 1e-6)
  expect_true(is.na(hs_absorbance(a)$data[2]))
  expect_identical(a[, 1, ]$metadata$native_quality, matrix(24L))
  expect_false(hs_support(a, 970, 100)$supported)
  expect_false(hs_support(a, 705, 500)$supported)
  expect_error(hs_band_ratio(a, 970, 500), class = "hs_support_error")
  a$metadata$encoding <- "cuvis_uint16"
  expect_error(hs_physical(a, "exploratory"), "twice")
  expect_error(hs_absorbance(hsi_cube(array(1, c(1,1,1)), 750)), "requires reflectance")
})

test_that("ENVI native scale, no-data and band-wise coefficients remain distinguishable", {
  d <- withr::local_tempdir()
  x <- hsi_cube(array(c(5000, -999, 3000, 4000), c(1,2,2)), c(500,970))
  path <- hs_write_envi(x, file.path(d, "encoded"), verbose = FALSE)[[1]]
  cat("\nreflectance scale factor = 10000\ndata ignore value = -999\n", file = path, append = TRUE)
  a <- hs_read_envi(path, verbose = FALSE)
  expect_equal(as.vector(a$data), c(5000, NA, 3000, 4000))
  expect_equal(as.vector(hs_physical(a)$data), c(.5, NA, .3, .4))
  next_path <- hs_write_envi(a, file.path(d, "copy"), verbose = FALSE)[[1]]
  b <- hs_read_envi(next_path, verbose = FALSE)
  expect_equal(hs_physical(b)$data, hs_physical(a)$data)
  expect_equal(hs_physical(b[, , 2])$data[1], .3)
  expect_error(hs_read_envi(path, "terra", verbose = FALSE), class = "hs_encoding_error")
  cat("data gain values = {1,2}\n", file = path, append = TRUE)
  expect_error(hs_read_envi(path, verbose = FALSE), "Conflicting")
})

test_that("unverified domains and validation-only fits cannot poison cached results", {
  d <- withr::local_tempdir()
  x <- hsi_cube(array(1:12, c(2,2,3)), c(500,750,970))
  path <- hs_write_envi(x, file.path(d, "example"), verbose = FALSE)[[1]]
  manifest <- data.frame(id = "a",path = path,domain = "reflectance")
  a <- hs_batch(manifest, out_dir = d)
  expect_match(a$error, "conflicts")
  manifest$domain <- "unknown"
  manifest$partition <- "validation"
  b <- hs_batch(manifest, hs_recipe(list(list(method = "msc"))), out_dir = d)
  expect_match(b$error, "training")
})

test_that("unknown TIVITA evidence is preserved until declared", {
  skip_if_not_installed("tivis.r")
  path <- file.path(withr::local_tempdir(), "without_log_SpecCube.dat")
  expect_true(file.copy(tivis.r::tivis_example_file(), path))
  raw <- hs_read_tivita(path, verbose = FALSE)
  expect_identical(raw$metadata$processing_mode, "unknown")
  expect_error(hs_support(raw, 500), "Measured wavelengths")
  if (!"tivis_profile" %in% getNamespaceExports("tivis.r")) {
    expect_error(hs_read_tivita(path, rows = 1, verbose = FALSE),
                 class = "hs_reader_incompatible")
    return(invisible(NULL))
  }
  make_profile <- getExportedValue("tivis.r", "tivis_profile")
  p <- make_profile(path, list(value_unit = "reflectance", scale = 1,
    row_order = "bottom_up", wavelengths = raw$wavelengths))
  z <- hs_read_tivita(path, profile = p, space = "display", verbose = FALSE)
  expect_equal(hs_physical(z)$data, raw$data[nrow(raw$data):1, , ])
  expect_equal(z[, 2, 1]$metadata$native_flags, z$metadata$native_flags[, 2, 1, drop = FALSE])
  expect_true(hs_support(z, 500)$supported)
})
