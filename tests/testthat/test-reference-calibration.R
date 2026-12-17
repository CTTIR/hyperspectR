test_that("processed or unsupported inputs cannot enter legacy calibration", {
  x <- hsi_cube(array(0.5, c(1, 1, 1)), 510,
    metadata = list(processing_mode = "reflectance"))
  a <- array(0, c(1, 1, 1))
  expect_error(hs_calibrate(x, a, a + 1), class = "hs_calibration_error")
  expect_error(hs_dark_correct(x, a), class = "hs_calibration_error")
  expect_error(hs_white_normalize(x, a + 1), class = "hs_calibration_error")
  expect_error(hs_calibrate(hsi_cube(a, 510), a, x), class = "hs_calibration_error")
  x$metadata <- list(source = "TIVITA", processing_mode = "reflectance",
                     calibrated = TRUE, acquisition_qc = list(context = "missing"))
  expect_error(hs_physical(x), class = "hs_quality_error")
  x$metadata <- list(source = "Cubert", processing_mode = "raw", stored_flags = 2L)
  expect_error(hs_calibrate(x, a, a + 1), class = "hs_calibration_error")
  x$metadata <- list(processing_mode = "native",
                     hypermodR = list(product = list(policy = "native")))
  expect_error(hs_calibrate(x, a, a + 1), class = "hs_calibration_error")
})

reference_fixture <- function() {
  d <- c(2L, 3L, 2L)
  wl <- c(550, 690)
  make <- function(value, role, key) {
    ref <- list(role = role, source_sha256 = strrep(key, 64L), sensor_id = "sensor1",
      grid_id = "grid1", response_id = "response1", setup_id = "bench1",
      integration_time_ms = 25, gain = 1, temperature_c = 22,
      linear = TRUE, verified = TRUE)
    hsi_cube(array(value, d), wl, fwhm = 5, mask = matrix(TRUE, 2, 3),
      metadata = list(processing_mode = "raw", encoding = "linear",
        frame_flags = 0L, sample_valid = array(TRUE, d), reference = ref))
  }
  list(signal = make(60L, "signal", "a"), dark = make(10L, "dark", "b"),
    white = make(110L, "white", "c"),
    panel = data.frame(wavelength = wl, reflectance = c(.8, .9)),
    uncertainty = list(signal = array(2, d), dark = array(1, d),
      white = array(3, d), panel = c(.01, .02)),
    protocol = list(id = "synthetic-1", evidence = "test design",
      panel_id = "panel-1", panel_evidence = "test certificate",
      independent = TRUE, min_span = 10, min_snr = 5, saturation = 255,
      max_uncertainty = .05, max_temperature_delta = 1))
}

test_that("the reference factor and shared-dark derivative match hand calculations", {
  p <- reference_fixture()
  z <- do.call(hs_reference_calibrate, p)
  expect_equal(z$cube$data[1, 1, ], c(.4, .45))
  # Sensitivities to signal, dark, white and panel at the first band.
  expected <- sqrt((.008 * 2)^2 + (-.004 * 1)^2 + (-.004 * 3)^2 + (.5 * .01)^2)
  expect_equal(z$uncertainty[1], expected, tolerance = 1e-14)
  expect_true(all(z$valid))
  expect_identical(hs_physical(z$cube)$data, z$cube$data)
  expect_true(hs_reference_validate(z, z$digest))
  expect_error(hs_reference_validate(z, strrep("f", 64)), class = "hs_calibration_error")
  z$uncertainty[1] <- 0
  expect_error(hs_reference_validate(z), class = "hs_calibration_error")
})

test_that("sample decisions are aligned and singletons retain all dimensions", {
  p <- reference_fixture()
  p$signal$data[, , 1] <- c(9, 10, 111, 255, 60, NA)
  p$white$data[1, 3, 1] <- 15
  p$signal$metadata$sample_valid[1, 1, 2] <- NA
  p$dark$metadata$sample_valid[2, 1, 2] <- FALSE
  p$white$mask[2, 3] <- FALSE
  p$uncertainty$signal[1, 2, 2] <- 20
  p$uncertainty$white[2, 2, 2] <- 25
  p$dark$data[1, 3, 2] <- 255L
  z <- do.call(hs_reference_calibrate, p)
  expect_identical(dim(z$uncertainty), dim(p$signal$data))
  expect_identical(as.vector(z$valid), c(FALSE, TRUE, TRUE, rep(FALSE, 3),
                                         NA, rep(FALSE, 5)))
  expect_true(z$flags$below_dark[1])
  expect_equal(z$cube$data[2], 0)
  expect_true(z$flags$saturation[4])
  expect_true(z$flags$weak_span[5])
  expect_true(z$flags$nonfinite[6])
  expect_true(z$flags$unknown[7])
  expect_true(z$flags$unsupported[8])
  expect_true(z$flags$uncertain[9])
  expect_true(z$flags$low_snr[10])
  expect_true(z$flags$saturation[11])
  expect_true(z$flags$unsupported[12])
  expect_identical(is.finite(z$cube$data), is.finite(z$uncertainty))
  expect_identical(as.vector(is.finite(z$cube$data)), z$valid %in% TRUE)
  expect_equal(summary(z$cube)$band_counts, c(2, 0))

  p <- reference_fixture()
  p$signal$data[1] <- 150L
  z <- do.call(hs_reference_calibrate, p)
  expect_gt(z$cube$data[1], 1)
  expect_true(z$flags$above_one[1])
  for (k in c("signal", "dark", "white")) {
    p[[k]] <- p[[k]][1, 1, 1]
    p$uncertainty[[k]] <- p$uncertainty[[k]][1, 1, 1, drop = FALSE]
  }
  p$panel <- p$panel[1, ]
  p$uncertainty$panel <- p$uncertainty$panel[1]
  z <- do.call(hs_reference_calibrate, p)
  expect_identical(dim(z$valid), c(1L, 1L, 1L))
  expect_identical(dim(z$uncertainty), c(1L, 1L, 1L))
  expect_equal(z$cube$data[1], 1.12)
})

test_that("no default reference, threshold or uncertainty can silently substitute", {
  p <- reference_fixture()
  refuse <- function(a) {
    expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  }
  for (k in names(p$protocol)) {
    a <- p
    a$protocol[[k]] <- NULL
    refuse(a)
  }
  for (k in names(p$uncertainty)) {
    a <- p
    a$uncertainty[[k]] <- 1
    refuse(a)
    a <- p
    a$uncertainty[[k]][1] <- NA
    refuse(a)
  }
  a <- p
  a$protocol$independent <- FALSE
  refuse(a)
  a <- p
  a$panel <- a$panel[2:1, ]
  refuse(a)
  a <- p
  a$panel$reflectance[1] <- 95
  refuse(a)
  a <- p
  a$signal$metadata$reference$source_sha256 <- a$dark$metadata$reference$source_sha256
  refuse(a)
  for (k in c("setup_id", "sensor_id", "grid_id", "response_id")) {
    a <- p
    a$dark$metadata$reference[[k]] <- "different"
    refuse(a)
  }
  for (k in c("temperature_c", "gain", "integration_time_ms")) {
    a <- p
    a$white$metadata$reference[[k]] <- 42
    refuse(a)
  }
  for (k in c("frame_flags", "stored_flags", "sdk_source_mode", "sdk_mode")) {
    a <- p
    a$white$metadata[[k]] <- 2L
    refuse(a)
  }
  a <- p
  a$white$mask <- NULL
  refuse(a)
  a <- p
  a$signal$metadata$sample_valid <- NULL
  refuse(a)
  a <- p
  a$white$fwhm[1] <- 6
  refuse(a)
  a <- p
  a$white$metadata$selection <- list(rows = 2:1)
  refuse(a)
  a <- p
  a$signal$metadata$processing_mode <- "reflectance"
  refuse(a)
  z <- do.call(hs_reference_calibrate, p)
  p$signal <- z$cube
  refuse(p)
  expect_error(hs_calibrate(z$cube, p$dark, p$white), class = "hs_calibration_error")
})

test_that("TIVITA requires external evidence without inventing a zero flag", {
  p <- reference_fixture()
  for (k in c("signal", "dark", "white")) {
    m <- p[[k]]$metadata
    m$source <- "TIVITA"
    m$frame_flags <- NA_integer_
    m$acquisition_qc <- list(log_status = "matched", log_sha256 = strrep("d", 64),
       context = "ambient_clear", ambient = FALSE, ambient_pixels = 0)
    m$external_qa <- structure(list(source_sha256 = m$reference$source_sha256,
       qa_sha256 = strrep("e", 64), certificate_sha256 = strrep("f", 64),
       raw_linear = TRUE, verified = TRUE), class = "hs_external_qa")
    p[[k]]$metadata <- m
  }
  z <- do.call(hs_reference_calibrate, p)
  expect_true(is.na(z$provenance$captures$signal$frame_flags))
  expect_true(hs_reference_validate(z))
  for (k in names(p$signal$metadata$external_qa)) {
    a <- p
    a$signal$metadata$external_qa[[k]] <- NULL
    expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  }
  a <- p
  a$signal$metadata$frame_flags <- 0L
  expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  a <- p
  a$signal$metadata$acquisition_qc$ambient_pixels <- 1
  expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  a <- p
  a$white$metadata$acquisition_qc$mode <- "reflectance"
  expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
})

test_that("original per-pixel words survive a derived clear plane", {
  p <- reference_fixture()
  for (k in c("signal", "dark", "white")) {
    p[[k]]$metadata$source <- "Cubert"
    p[[k]]$metadata$sdk_mode <- 0L
    p[[k]]$metadata$native_quality <- matrix(0L, 2, 3)
  }
  p$signal$metadata$stored_quality <- matrix(c(24L, 0L, 0L, 0L, 0L, 0L), 2)
  p$dark$metadata$native_quality[2] <- 8L
  z <- do.call(hs_reference_calibrate, p)
  expect_identical(as.vector(z$valid), rep(c(FALSE, FALSE, rep(TRUE, 4)), 2))
  p$signal$metadata$stored_flags <- 80L
  expect_error(do.call(hs_reference_calibrate, p), class = "hs_calibration_error")
})

response_fixture <- function() {
  basis <- cbind(c(0, 1, 0, 0, 0), c(0, 0, 0, 1, 0))
  weights <- cbind(c(.25, .75), c(0, 1))
  list(response_nm = seq(480, 760, 70), native_nm = c(550, 690), native = basis,
    target_nm = c(655, 690), target = basis %*% weights, weights = weights,
    sensor_id = "sensor1", response_id = "response1", setup_id = "bench1",
    target_id = "test", native_sha256 = strrep("d", 64), target_sha256 = strrep("e", 64),
    max_tv = c(.01, .01), response_std = c(.001, .002))
}

test_that("positive mixtures preserve calibration and support without imputation", {
  a <- reference_fixture()
  a$signal$metadata$sample_valid[1] <- NA
  a$white$data[2] <- 255
  a$dark$metadata$sample_valid[8] <- NA
  a$signal$data[3] <- 160
  z <- do.call(hs_reference_calibrate, a)
  p <- do.call(hs_response_plan, response_fixture())
  m <- hs_response_apply(z, p, z$digest, p$digest)
  expect_true(hs_response_validate(m, m$digest, p$target_digest))
  expect_false(m$qualified)
  expect_equal(m$tv, c(0, 0), tolerance = 1e-14)
  expect_equal(m$cube$data[2, 2, ], c(.4375, .45))
  expect_equal(m$std_upper[2, 2, 1], sum(c(.25, .75) * z$uncertainty[2, 2, ]) + .001)
  expect_equal(m$std_upper[2, 2, 2], z$uncertainty[2, 2, 2] + .002)
  expect_identical(m$valid[1:3], c(NA, FALSE, TRUE))
  expect_identical(m$valid[7:9], c(TRUE, NA, TRUE))
  expect_true(m$flags$saturation[2] && m$flags$above_one[3] && !m$flags$above_one[9])
  expect_true(all(is.na(m$cube$data[!m$valid %in% TRUE])))
  expect_true(all(is.na(m$std_upper[!m$valid %in% TRUE])))
  expect_equal(hs_roi_stats(m$cube, matrix(TRUE, 2, 3))$n_pixels, c(4, 5))
  expect_true(hs_reference_validate(z))
  expect_error(hs_response_validate(m, m$digest, z$digest))
  expect_error(hs_response_apply(z, p, p$digest, z$digest))
  m$valid[1] <- TRUE
  expect_error(hs_response_validate(m, m$digest))
  p$weights[1] <- .5
  expect_error(hs_response_apply(z, p, z$digest, p$digest))
})

test_that("a common target digest excludes the device but includes the reviewed target", {
  a <- response_fixture()
  plan <- function() do.call(hs_response_plan, a)
  p <- plan()
  a$sensor_id <- "sensor2"
  a$native_sha256 <- strrep("f", 64)
  q <- plan()
  expect_identical(p$target_digest, q$target_digest)
  expect_false(identical(p$digest, q$digest))
  a$target_id <- "new"
  expect_false(identical(p$target_digest, plan()$target_digest))
  z <- do.call(hs_reference_calibrate, reference_fixture())
  for (field in c("sensor_id", "response_id", "setup_id", "native_nm")) {
    a <- response_fixture()
    a[[field]] <- if (field == "native_nm") c(551, 690) else "different"
    q <- plan()
    expect_error(hs_response_apply(z, q, z$digest, q$digest), "identity")
  }
})

test_that("response shape, coverage, uncertainty and numerical limits are checked", {
  a <- response_fixture()
  plan <- function() do.call(hs_response_plan, a)
  bad <- function() expect_error(plan(), class = "hs_calibration_error")
  a$target[3, 1] <- .01
  bad()
  a <- response_fixture()
  a$target[2, 1] <- .27
  bad()
  a$max_tv[1] <- .02
  expect_equal(plan()$tv[1], .27 / 1.02 - .25, tolerance = 1e-14)
  a <- response_fixture()
  a$weights[, 1] <- c(-.1, 1.1)
  bad()
  a$weights[, 1] <- c(.25, .8)
  bad()
  for (key in c("native", "response_nm", "weights", "target", "max_tv", "response_std")) {
    a <- response_fixture()
    a[[key]][1] <- NA
    bad()
  }
  a <- response_fixture()
  a$native[1, 1] <- 1
  bad()
  a <- response_fixture()
  a$native_sha256 <- "unknown"
  bad()
  a <- response_fixture()
  a$evidence <- "measured"
  a$response_std[1] <- 0
  bad()
  # Symmetric curves cross at the middle of the central segment.
  a <- response_fixture()
  a$response_nm <- c(410, 550, 690, 830)
  a$native <- cbind(c(0, 3, 1, 0), c(0, 1, 3, 0))
  a$weights <- diag(2)
  a$target <- a$native[, 2:1]
  a$max_tv <- rep(.4, 2)
  expect_equal(plan()$tv, rep(.375, 2), tolerance = 1e-14)
})

test_that("a provisional or excluded wavelength cannot silently enter the response", {
  a <- reference_fixture()
  a$signal$metadata$wavelength_evidence <- "nominal"
  expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  a <- reference_fixture()
  a$dark$metadata$excluded_wavelengths <- 550
  z <- do.call(hs_reference_calibrate, a)
  expect_false(any(z$valid[, , 1]))
  expect_true(all(z$valid[, , 2]))
})

test_that("a matching plan cannot restore a sample lost to uncertainty", {
  a <- reference_fixture()
  a$signal$data[3] <- 200
  z <- do.call(hs_reference_calibrate, a)
  expect_true(z$flags$uncertain[3])
  b <- response_fixture()
  b$response_std[2] <- .04
  p <- do.call(hs_response_plan, b)
  m <- hs_response_apply(z, p, z$digest, p$digest)
  expect_true(m$flags$uncertain[3] && all(m$flags$uncertain[, , 2]))
  expect_false(m$valid[3] || any(m$valid[, , 2]))
  expect_true(all(is.na(m$std_upper[, , 2])))
  expect_true(is.na(m$cube$data[3]))
  z$valid[3] <- TRUE
  expect_error(hs_response_apply(z, p, z$digest, p$digest))
})

test_that("a singleton target preserves all spatial dimensions", {
  z <- do.call(hs_reference_calibrate, reference_fixture())
  a <- response_fixture()
  for (key in c("weights", "target")) a[[key]] <- a[[key]][, 2, drop = FALSE]
  for (key in c("target_nm", "max_tv", "response_std")) a[[key]] <- a[[key]][2]
  p <- do.call(hs_response_plan, a)
  m <- hs_response_apply(z, p, z$digest, p$digest)
  expect_identical(dim(m$cube$data), c(2L, 3L, 1L))
  expect_identical(m$cube$data[, , 1], z$cube$data[, , 2])
})

test_that("measured plans bind matrix values and band order to both reviewed files", {
  a <- response_fixture()
  a$evidence <- "measured"
  make <- function() do.call(hs_response_plan, a)
  expect_error(make(), "record")
  files <- c(native = tempfile(), target = tempfile())
  on.exit(unlink(files))
  pin <- function(path) {
    bytes <- readBin(path, "raw", n = file.size(path))
    paste0(openssl::sha256(bytes), collapse = "")
  }
  for (key in names(files)) {
    body <- apply(cbind(a$response_nm, a[[key]]), 1, paste, collapse = ",")
    header <- paste(c("nm", a[[paste0(key, "_nm")]]), collapse = ",")
    writeLines(c(header, body), files[[key]])
    a[[paste0(key, "_sha256")]] <- pin(files[[key]])
  }
  a$records <- files
  p <- make()
  expect_identical(p$evidence, "measured")
  expect_null(p$records)
  a$native[2, 1] <- .5
  expect_error(make(), "matrix")
  a$native[2, 1] <- 1
  a$target_nm[1] <- 654
  expect_error(make(), "matrix")
  a$target_nm[1] <- 655
  cat("x", file = files[["target"]], append = TRUE)
  expect_error(make(), "digest")
  a$target_sha256 <- pin(files[["target"]])
  expect_error(make(), "record")
})

test_that("unknown grid declarations and synthetic targets cannot become measured", {
  for (label in list(NA_character_, " Nominal ", "", "caller_declared")) {
    a <- reference_fixture()
    a$signal$metadata$wavelength_evidence <- label
    expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  }
  a <- reference_fixture()
  a$white$metadata$wavelengths_known <- NA
  expect_error(do.call(hs_reference_calibrate, a), class = "hs_calibration_error")
  a <- reference_fixture()
  z <- do.call(hs_reference_calibrate, a)
  p <- do.call(hs_response_plan, response_fixture())
  m <- hs_response_apply(z, p, z$digest, p$digest)
  expect_error(hs_support(m$cube, 655), "Measured wavelengths")
})
