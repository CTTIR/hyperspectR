test_that("a spectral crop keeps source coordinates, native bands and quality", {
  d <- c(3L, 4L, 3L)
  flags <- array(seq_len(12), c(d[1:2], 1L))
  info <- list(geometry = list(origin = c(0, 0), transform = diag(3)),
               sorted_to_native = c(18L, 41L, 53L),
               native_band_map = data.frame(native_index = c(41L, 18L, 53L),
                 wavelength = c(670, 540, 715), valid = c(FALSE, TRUE, NA)))
  x <- hsi_cube(array(seq_len(prod(d)), d), c(540, 670, 715),
                metadata = list(hypermodR = info, pixel_flags = flags))
  z <- x[2:3, 3:4, 2]
  expect_identical(z$metadata$hypermodR$sorted_to_native, 41L)
  expect_identical(z$metadata$pixel_flags, flags[2:3, 3:4, , drop = FALSE])
  expect_equal(z$metadata$hypermodR$geometry$origin, c(2, 1))
  expect_identical(z$data, x$data[2:3, 3:4, 2, drop = FALSE])
  expect_equal(summary(z)$band_counts, 0)
  expect_true(is.na(summary(z)$band_means[1]))
  expect_equal(summary(x)$band_counts, c(12, 0, 0))
  expect_equal(summary(x)$n_valid_pixels, 0)
  x$metadata$pixel_flags <- x$data
  expect_warning(v <- x[3:1, 4:3, c(3, 1)], "sorting")
  expect_identical(v$metadata$pixel_flags, v$data)
  expect_identical(v$metadata$hypermodR$sorted_to_native, c(18L, 53L))
  expect_equal(as.vector(v$metadata$hypermodR$geometry$transform %*% c(1, 2, 1)), c(2, 0, 1))
  expect_error(x[, c(1, 2, 4), ], "irregular")
})

test_that("per-sample validity stays aligned through singleton crops", {
  x <- hsi_cube(array(1:24, c(3, 4, 2)), c(510, 610))
  v <- array(TRUE, c(3, 4, 2, 1))
  v[1, 2, 2, 1] <- NA
  x$metadata$hypermodR <- list(hv_qc = list(valid = v, band_valid = matrix(TRUE, 2, 1),
    quality = array(0L, c(3, 4, 1)), spatial = array(TRUE, c(3, 4, 1))))
  expect_equal(summary(x)$band_counts, c(12, 11))
  expect_equal(summary(x)$n_valid_pixels, 11)
  expect_equal(summary(x[1, 2, 2])$band_counts, 0)
  expect_identical(x$data, array(1:24, c(3, 4, 2)))
  u <- array(seq_len(24) / 100, dim(v))
  x$metadata$hypermodR$hv_qc$uncertainty <- u
  expect_identical(x[1, 2, 2]$metadata$hypermodR$hv_qc$uncertainty, u[1, 2, 2, , drop = FALSE])
  x$metadata$hypermodR$hv_qc$uncertainty <- u[, , , 1]
  expect_error(x[1, 2, 2], "uncertainty")
})

test_that("quantitative kernels and summaries agree on selected support", {
  x <- hsi_cube(array(seq_len(24), c(3, 4, 2)), c(510, 610))
  v <- array(TRUE, c(3, 4, 2, 1))
  v[1, 2, 2, 1] <- NA
  v[1, 3, 1, 1] <- FALSE
  x$metadata$hypermodR <- list(hv_qc = list(valid = v, band_valid = matrix(TRUE, 2, 1),
    quality = array(0L, c(3, 4, 1)), spatial = array(TRUE, c(3, 4, 1))))
  y <- hs_band_ratio(x, 510, 610)
  expect_equal(sum(is.finite(y)), 10)
  expect_equal(sum(is.finite(.pixel_matrix(x, 1))), 11)
  expect_equal(sum(is.finite(.pixel_matrix(x, 2))), 11)
  z <- hs_resample(x, c(510, 550, 610))
  expect_equal(summary(z)$band_counts, rep(10, 3))
  expect_identical(z$metadata$source_hypermodR$hv_qc$valid, v)
  x$metadata$hypermodR$hv_qc$band_valid[2, 1] <- NA
  expect_true(all(is.na(hs_band_ratio(x, 510, 610))))
  expect_equal(summary(x)$band_counts, c(11, 0))
  expect_equal(sum(is.finite(.pixel_matrix(x, 1))), 11)
})

test_that("unknown wavelengths stay unavailable in plots, tables and ROI summaries", {
  d <- c(3L, 4L, 3L)
  support <- array(TRUE, d)
  support[1:2, 1, 1] <- c(FALSE, NA)
  b <- c(2L, 4L, 6L)
  x <- hsi_cube(array(seq_len(prod(d)), d), c(505, 515, 525),
    metadata = list(wavelengths_known = FALSE, selection = list(bands = b),
                    sample_valid = support))
  expect_identical(hs_plot_spectra(x)$data$wavelength, b)
  expect_true(all(is.na(summary(x)$wavelength_range)))
  expect_equal(summary(x)$band_counts, c(10, 12, 12))
  expect_equal(summary(x[, , c(1, 3)])$band_counts, c(10, 12))
  expect_equal(names(as.data.frame(x)), c("x", "y", "band_2", "band_4", "band_6"))
  z <- as.data.frame(x, long = TRUE)
  expect_true(all(is.na(z$wavelength)))
  expect_identical(unique(z$band), b)
  roi <- hs_roi_stats(x, matrix(TRUE, 3, 4))
  expect_identical(roi$band, b)
  expect_true(all(is.na(roi$wavelength)))
  expect_equal(roi$n_pixels, c(10, 12, 12))
  expect_error(hs_support(x, 505), "wavelength")
  expect_equal(sum(is.na(.pixel_matrix(x, 1))), 2L)
  x$metadata$sample_valid <- support[,,1]
  expect_error(summary(x), "support")
})
