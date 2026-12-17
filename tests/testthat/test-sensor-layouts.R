test_that("bare TIVITA cubes do not act as their own metadata log", {
  skip_if_not_installed("tivis.r")
  skip_if_not_installed("withr")
  dir <- withr::local_tempdir()
  f <- file.path(dir, "SpecCube.dat")
  writeBin(c(writeBin(c(2L, 2L, 100L), raw(), endian = "big"),
             writeBin(rep(0.5, 400), raw(), size = 4L, endian = "big")), f)
  file.create(file.path(dir, c("other.png", "_meta.log")))
  for (read in list(hs_read_tivita, hs_read_cube)) {
    x <- read(f, verbose = FALSE)
    expect_true(all(x$data == 0.5))
    expect_false(x$metadata$wavelengths_known)
    expect_length(x$metadata$tivita_meta, 0L)
    expect_length(x$metadata$reference_images, 0L)
  }
})

test_that("TIFF import keeps native scanlines without a geotransform", {
  skip_if_not_installed("terra")
  skip_if_not_installed("withr")
  path <- withr::local_tempfile(fileext = ".tif")
  # Tiny independent TIFF, single unsigned strip, top-left orientation.
  short <- function(x) writeBin(as.integer(x), raw(), size = 2L, endian = "little")
  long <- function(x) writeBin(as.integer(x), raw(), size = 4L, endian = "little")
  tag <- function(id, value, type = 3L) c(short(c(id, type)), long(c(1L, value)))
  writeBin(c(charToRaw("II"), short(42), long(8), short(10),
             tag(256, 3), tag(257, 2), tag(258, 8), tag(259, 1),
             tag(262, 1), tag(273, 134, 4), tag(274, 1), tag(277, 1),
             tag(278, 2), tag(279, 6, 4), long(0), as.raw(1:6)), path)
  x <- suppressWarnings(hs_read_tiff(path, 550, verbose = FALSE))
  expect_equal(x$data[, , 1], matrix(1:6, 2, byrow = TRUE))
})

test_that("ENVI bad bands stay on their original axis and cannot supply values", {
  skip_if_not_installed("withr")
  base <- file.path(withr::local_tempdir(), "bands")
  hdr <- paste0(base, ".hdr")
  writeBin(as.raw(1:12), paste0(base, ".dat"))
  header <- c("ENVI", "samples = 2", "lines = 2", "bands = 3", "data type = 1",
              "interleave = bsq", "byte order = 0", "wavelength = {550, 762, 800}")
  writeLines(c(header, "BBL = {1,", " 0, 1}"), hdr)
  for (backend in c("builtin", if (requireNamespace("terra", quietly = TRUE)) "terra")) {
    x <- hs_read_envi(hdr, backend = backend, bands = 2:3, verbose = FALSE)
    expect_equal(x$wavelengths, c(762, 800))
    expect_true(all(is.na(x$data[, , 1])))
    expect_equal(sort(as.vector(x$data[, , 2])), 9:12)
    expect_equal(x$metadata$excluded_wavelengths, 762)
    expect_identical(hs_support(x, c(762, 763, 800), 40)$supported,
                     c(FALSE, FALSE, TRUE))
    expect_false(hs_support(x[, , 2], 762, 40)$supported)
  }
  for (bad in c("{1}", "{1,2,1}", "{1,NA,1}", "{1,,0,1}", "{1,0,1}\nbbl = {1,1,1}")) {
    writeLines(c(header, paste("bbl =", bad)), hdr)
    expect_error(hs_read_envi(hdr, verbose = FALSE), "bbl")
  }
})

test_that("a preview cannot silently supply spectral samples", {
  skip_if_not_installed("terra")
  skip_if_not_installed("withr")
  path <- withr::local_tempfile(fileext = ".tif")
  short <- function(x) writeBin(as.integer(x), raw(), size = 2L, endian = "little")
  long <- function(x) writeBin(as.integer(x), raw(), size = 4L, endian = "little")
  tag <- function(id, value, type = 3, n = 1) c(short(c(id, type)), long(c(n, value)))
  # Three 126-byte directories and a six-byte RGB bits-per-sample list.
  page <- function(start, after, rgb = FALSE) {
    c(short(10), tag(256, 3), tag(257, 2),
      if (rgb) tag(258, 386, n = 3) else tag(258, 8),
      tag(259, 1), tag(262, if (rgb) 2 else 1), tag(273, start, 4),
      tag(277, if (rgb) 3 else 1), tag(278, 2),
      tag(279, if (rgb) 18 else 6, 4), tag(284, 1), long(after))
  }
  writeBin(c(charToRaw("II"), short(42), long(8), page(392, 134, TRUE),
             page(410, 260), page(416, 0), short(rep(8, 3)),
             as.raw(c(rep(87, 18), 1:12))), path)
  read <- function(...) suppressWarnings(hs_read_tiff(path, ..., verbose = FALSE))
  expect_error(read(501:505), "pages")
  expect_error(read(501:502, pages = 1:2), "single")
  for (pages in list(c(0, 1), c(2, 2), 1.5, 4, NA, integer())) {
    expect_error(read(501, pages = pages), "pages")
  }
  x <- read(c(500, 600), pages = 3:2)
  expect_equal(x$data[, , 1], matrix(7:12, 2, byrow = TRUE))
  expect_equal(x$data[, , 2], matrix(1:6, 2, byrow = TRUE))
  expect_identical(x$metadata$tiff_pages, 3:2)
  expect_identical(x[, , 2]$metadata$tiff_pages, 2L)
  expect_identical(suppressWarnings(x[, , 2:1])$metadata$tiff_pages, 3:2)
})

test_that("small ENVI windows do not load complete planes or header padding", {
  skip_if_not_installed("withr")
  dir <- withr::local_tempdir()
  path <- file.path(dir, "window.dat")
  hdr <- file.path(dir, "window.hdr")
  x <- array(seq_len(7 * 9 * 4), c(7, 9, 4))
  for (layout in c("bil", "bip", "bsq")) {
    perm <- switch(layout, bil = c(2, 3, 1), bip = c(3, 2, 1), bsq = c(2, 1, 3))
    writeLines(c("ENVI", "samples = 9", "lines = 7", "bands = 4", "header offset = 37",
                 "data type = 12", "byte order = 1", paste("interleave =", layout),
                 "wavelength = {400,450,500,550}"), hdr)
    writeBin(c(raw(37), writeBin(as.integer(aperm(x, perm)), raw(), size = 2L,
                                 endian = "big")), path)
    reader <- .read_envi_builtin
    bounded <- function(con, what, n, ...) {
      if (n > 12) stop("Requested more than one cropped interleaved row.")
      readBin(con, what, n, ...)
    }
    environment(reader) <- list2env(list(readBin = bounded), parent = environment(reader))
    expect_equal(reader(path, .parse_envi_header(hdr), c(4, 2), c(4, 6, 3, 5)),
                 x[4:6, 3:5, c(4, 2)])
    y <- hs_read_envi(hdr, bands = 4, extent = c(7, 7, 9, 9), verbose = FALSE)
    expect_equal(y$data[1], x[7, 9, 4])
    expect_error(hs_read_envi(hdr, bands = TRUE, verbose = FALSE), "indices")
  }
})
