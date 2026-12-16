transport_reference <- function(device = "scan", width = 20, centre = 750, evidence = "synthetic") {
  wave <- c(730, 741, 750, 770)
  reference <- cbind(train = rep(.4, 4), control = rep(.1, 4),
                     signal = 1 - abs(wave - 750) / 20)
  native <- switch(device, scan = seq(500, 995, 5), xmr = seq(430, 910, 8),
                   slow = seq(350, 1002, 4))
  hs_forward_response(wave, reference, 750 + c(-width, 0, width), c(0, 1, 0),
                      centre, native, device, "independent-panel", evidence)
}

transport_design <- function() {
  data.frame(day = c("fit", rep(paste0("d", 1:6), each = 2)),
    target = c("train", rep(c("control", "signal"), 6)),
    split = c("calibration", rep("validation", 12)),
    control = c(FALSE, rep(c(TRUE, FALSE), 6)))
}

transport_protocol <- function(design = transport_design(), evidence = "synthetic") {
  margin <- c(tivita = .03, cubert = .03, difference = .02)
  hs_paired_protocol(transport_reference(evidence = evidence), transport_reference("xmr", 10, evidence = evidence),
                     design, margin, margin / 10, "calibration", "geometry", "illumination",
                     min_days = 6L)
}

transport_observations <- function(p) {
  d <- p$schedule[p$schedule$split == "validation", ]
  step <- rep(c(-3,-2,-1,1,2,3) / 1000, each = 4)
  d$tivita <- p$tivita$values[d$target] + step
  d$cubert <- p$cubert$values[d$target] - step
  d$reference_ok <- d$geometry_ok <- d$stable <- d$control_ok <- d$independent <- TRUE
  for (name in names(p$ids)) d[[name]] <- p$ids[[name]]
  d
}

test_that("measured response support determines analytic projection on irregular grids", {
  a <- transport_reference()
  b <- transport_reference("xmr", 10)
  expect_equal(a$values[["signal"]], 2/3, tolerance = 1e-12)
  expect_equal(b$values[["signal"]], 5/6, tolerance = 1e-12)
  expect_equal(a$values[["control"]], .1, tolerance = 1e-12)
  expect_equal(a$centre_nm, b$centre_nm)
  expect_error(transport_reference("xmr", centre = 970), "Unsupported")
  expect_error(transport_reference("scan", width = 30), "extrapolation")
  expect_error(transport_reference("scan", evidence = "camera"), "Independent")
  expect_error(hs_forward_response(1:3, cbind(x = 1:3), 1:3, NULL, 2, 1:3, "a", "b"),
               "response")
  expect_error(hs_forward_response(1:3, cbind(x = 1:3), 1:3, c(0,1,0), 2, 1:3, "a", "a"),
               "Independent")
})

test_that("registered paired error uses held-out days and no synthetic qualification", {
  p <- transport_protocol()
  d <- transport_observations(p)
  result <- hs_paired_assess(p, d[nrow(d):1, ], p$digest)
  expect_identical(result$status, "SYNTHETIC")
  expect_false(result$qualified)
  expect_equal(result$n_days, 6)
  expect_equal(result$n_pairs, 24)
  expect_equal(result$intervals["difference", "estimate"], 0, tolerance = 1e-12)
  expected <- stats::qt(.95, 5) * stats::sd(c(-3,-2,-1,1,2,3) * .002) / sqrt(6) + .002
  expect_equal(result$intervals["difference", "upper"], expected, tolerance = 1e-12)
  expect_true(all(result$intervals$inside))
  d$cubert <- d$cubert + .1
  expect_false(hs_paired_assess(p,d,p$digest)$intervals["difference", "inside"])
  expect_identical(hs_paired_assess(p,registration=p$digest)$reason, "paired_study_absent")
})

test_that("incomplete or confounded observations and altered protocols fail closed", {
  p <- transport_protocol()
  d <- transport_observations(p)
  expect_identical(hs_paired_assess(p, d[-1,], p$digest)$status, "BLOCKED")
  for (g in c("geometry_ok","reference_ok","stable","control_ok","independent")) {
    bad <- d
    bad[[g]][1] <- FALSE
    expect_identical(hs_paired_assess(p,bad,p$digest)$reason, g)
  }
  bad <- d
  bad$first <- "tivita"
  expect_identical(hs_paired_assess(p,bad,p$digest)$reason, "acquisition_schedule_changed")
  bad <- d
  bad$geometry_id <- "changed"
  expect_identical(hs_paired_assess(p,bad,p$digest)$reason, "acquisition_record_changed")
  bad <- d
  bad$tivita[bad$control] <- NA_real_
  expect_identical(hs_paired_assess(p,bad,p$digest)$reason, "invalid_measurement")
  p$margins[] <- 100
  expect_identical(hs_paired_assess(p,d,p$digest)$reason, "unverified_registration")
  design <- transport_design()
  design$target[1] <- "signal"
  expect_error(transport_protocol(design), "separate")
  design <- transport_design()
  design$day[1] <- "d1"
  expect_error(transport_protocol(design), "separate")
  expect_error(transport_protocol(transport_design()[-2,]), "complete")
})
