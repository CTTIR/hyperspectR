screen_plan <- function(id = "one", mix = .4, common = "reference", u = .001) {
  curves <- cbind(c(0, 1, 0, 0, 0), c(0, 0, 0, 1, 0))
  hs_response_plan(seq(500, 700, 50), c(550, 650), curves, 600,
    curves %*% c(.5, .5), matrix(c(mix, 1 - mix)), id, "lens", "setup",
    common, strrep("a", 64), strrep("c", 64), .2, u)
}

screen_protocol <- function(first = screen_plan(), second = screen_plan("two", .6),
                            margins = c(first = .05, second = .06, difference = .09),
                            guard = 2, development = "training") {
  hs_response_protocol(first, second, first$digest, second$digest,
    "panel", c("flat", "up", "down"), margins, guard, development)
}

screen_panel <- function(nm = c(500, 600, 700)) {
  x <- cbind(flat = rep(.8, length(nm)), up = (nm - 500) / 200,
             down = (700 - nm) / 200)
  list(wavelengths = nm, spectra = x, reference_std = 0 * x + .01)
}

screen_run <- function(p, x = screen_panel(), digest = p$digest) {
  hs_response_audit(p, digest, x$wavelengths, x$spectra, x$reference_std)
}

test_that("a flat standard conceals opposite response errors on slopes", {
  p <- screen_protocol()
  a <- screen_run(p)
  expect_true(hs_response_validate(p, p$digest))
  expect_true(hs_response_validate(a, a$digest, p$target_digest))
  expect_false(a$qualified)
  expect_identical(a$response_evidence, "synthetic")
  expect_false(a$all_inside)
  d <- a$results
  expect_equal(d$bias, c(0, .05, -.05, 0, -.05, .05, 0, -.1, .1),
               tolerance = 1e-14)
  expect_equal(d$tv, rep(c(.1, .1, .2), each = 3))
  expect_true(all(abs(d$bias) <= d$range_bound + 1e-14))
  expect_identical(d$inside, c(TRUE, FALSE, FALSE, rep(TRUE, 4), FALSE, FALSE))
  expect_equal(d$guarded, abs(d$bias) + 2 * d$std_upper)
  # Half the integrated weight of each triangle is on the shared
  # centre knot. Its sensitivity cancels in the signed contrast.
  expect_equal(d$std_reference, rep(c(.001, .001, .002), each = 3))
  expect_equal(d$std_upper, rep(c(.002, .002, .004), each = 3))
  expect_equal(d$margin, rep(c(.05, .06, .09), each = 3))
  a$results$inside[1L] <- FALSE
  expect_error(hs_response_validate(a, a$digest), class = "hs_calibration_error")
})

test_that("uncertainty bounds use the same reference on irregular grids", {
  p <- screen_protocol()
  x <- screen_panel(c(490, 510, 555, 613, 670, 678, 735))
  x$spectra[4, 2] <- 1.23
  x$reference_std[, 2] <- seq(.01, .07, .01)
  a <- screen_run(p, x)
  # Enumerate every sign pattern of simultaneous deviations at the
  # original knots. The maximum absolute shift must reach the bound.
  signs <- as.matrix(expand.grid(rep(list(c(-1, 1)), nrow(x$spectra))))
  y <- t(sweep(sweep(signs, 2, x$reference_std[, 2], "*"), 2, x$spectra[, 2], "+"))
  colnames(y) <- paste0("s", seq_len(ncol(y)))
  project <- function(curve) {
    hs_forward_response(x$wavelengths, y, p$first$response_nm, curve, 600,
                        c(550, 600), "control", "panel")$values
  }
  v1 <- project(p$first$achieved[, 1])
  v2 <- project(p$second$achieved[, 1])
  ref <- project(p$first$target[, 1])
  d <- a$results[a$results$standard == "up", ]
  shifts <- sweep(cbind(v1 - ref, v2 - ref, v2 - v1), 2, d$bias, "-")
  expect_equal(unname(apply(abs(shifts), 2, max)), d$std_reference, tolerance = 1e-12)
  expect_equal(unname(colMeans(shifts)), rep(0, 3), tolerance = 1e-14)
})

test_that("identical responses retain device uncertainty and require strict margins", {
  p <- screen_protocol(screen_plan(mix = .5), screen_plan("two", .5))
  ok <- screen_run(p)
  expect_true(ok$all_inside)
  expect_true(all(ok$results$std_reference == 0))
  expect_true(all(ok$results$std_upper > 0))
  p <- screen_protocol(screen_plan(mix = .5), screen_plan("two", .5),
                       c(difference = .004, second = .06, first = .03))
  expect_false(screen_run(p)$all_inside)
  expect_false(screen_run(p)$qualified)
})

test_that("source identity, holdout and registration cannot change silently", {
  expect_error(screen_protocol(second = screen_plan()), "distinct")
  expect_error(screen_protocol(second = screen_plan("two", common = "other")))
  expect_error(screen_protocol(development = "flat"), "disjoint")
  expect_error(screen_protocol(margins = c(.1, .2, .3)), "margin")
  expect_error(screen_protocol(margins = c(first = .1, second = .2, difference = 0)))
  expect_error(screen_protocol(guard = 0))
  p <- screen_protocol()
  expect_error(screen_run(p, digest = p$first$digest))
  p$margins[] <- 1
  expect_error(screen_run(p))
  p <- screen_protocol()
  p$first$achieved[1] <- .3
  expect_error(screen_run(p))
})

test_that("reference grids and uncertainty records cannot be replaced or dropped", {
  p <- screen_protocol()
  reject <- function(x) expect_error(screen_run(p, x), class = "hs_calibration_error")
  x <- screen_panel()
  x$reference_std <- x$reference_std[, 3:1]
  reject(x)
  x <- screen_panel()
  x$spectra[1] <- NA
  reject(x)
  x <- screen_panel()
  x$reference_std[3] <- -.01
  reject(x)
  x <- screen_panel()
  x$spectra <- x$spectra[, -1]
  reject(x)
  x <- screen_panel()
  x$wavelengths <- rev(x$wavelengths)
  reject(x)
  reject(screen_panel(c(501, 600, 700)))
  x <- screen_panel()
  a <- screen_run(p, x)
  x$reference_std[1] <- .2
  expect_false(identical(a$reference_digest, screen_run(p, x)$reference_digest))
})

screen_weights <- function(iterations = 100L) {
  grid <- c(400, 440, 470, 510, 570, 600, 625, 660, 700)
  labels <- c(440, 510, 600, 660)
  basis <- matrix(0, length(grid), length(labels))
  basis[cbind(c(2, 4, 6, 8), 1:4)] <- 1
  unit <- sweep(basis, 2, c(35, 50, 27.5, 37.5), "/")
  target <- unit %*% cbind(c(.15, .55, .30, 0), c(0, 0, 0, 1))
  hs_response_weights(grid, labels, basis, c(500, 660), target,
                      tolerance = 1e-12, max_iter = iterations)
}

test_that("response-only weights recover known mixtures on an uneven grid", {
  w <- screen_weights()
  expect_equal(w$weights, cbind(c(.15, .55, .30, 0), c(0, 0, 0, 1)),
               tolerance = 1e-10)
  expect_equal(colSums(w$weights), c(1, 1))
  expect_true(all(w$weights >= 0))
  expect_true(all(w$relative_gap <= 1e-12))
  expect_true(all(w$covered))
  expect_true(all(w$tv < 1e-10))
  expect_false(w$qualified)
  expect_equal(w$iterations[2], 0L)
  expect_error(screen_weights(1L), "converge", class = "hs_calibration_error")
  expect_error(screen_weights(1.25), class = "hs_calibration_error")
})

test_that("shape optimization checks support and agrees with numerical integration", {
  nm <- c(400, 450, 480, 520, 600)
  x <- cbind(c(0, 1, .2, 0, 0), c(0, 0, .6, 1, 0))
  target <- matrix(c(0, .45, .32, .8, 0))
  fit <- function() hs_response_weights(nm, c(450, 520), x, 500, target)
  w <- fit()
  f <- function(y) {
    fun <- stats::approxfun(nm, y)
    area <- sum(vapply(seq_len(length(nm) - 1), function(i) {
      stats::integrate(fun, nm[i], nm[i + 1])$value
    }, numeric(1)))
    function(t) fun(t) / area
  }
  u <- f(x[, 1])
  v <- f(x[, 2])
  z <- f(target[, 1])
  loss <- function(a) {
    sum(vapply(seq_len(length(nm) - 1), function(i) {
      stats::integrate(function(t) (a * u(t) + (1 - a) * v(t) - z(t))^2,
                       nm[i], nm[i + 1])$value
    }, numeric(1)))
  }
  optimum <- stats::optimize(loss, c(0, 1), tol = 1e-10)
  expect_equal(w$weights[1, 1], optimum$minimum, tolerance = 1e-8)
  expect_equal(w$integrated_squared_error, optimum$objective, tolerance = 1e-9)
  expect_gt(w$tv, 0)
  x[, 2] <- x[, 2] * 30
  expect_equal(fit()$weights, w$weights)
  x[3, ] <- 0
  expect_error(fit(), "support")
})

test_that("pairwise agreement alone cannot excuse a shared target error", {
  p <- screen_protocol(screen_plan(mix = .4), screen_plan("two", .4),
                       c(first = .04, second = .04, difference = .01))
  a <- screen_run(p)
  expect_false(a$all_inside)
  expect_true(all(a$results$inside[a$results$contrast == "difference"]))
  expect_false(any(a$results$inside[a$results$contrast != "difference" &
                                    a$results$standard != "flat"]))
})

test_that("a flat-only or mislabeled panel cannot screen response shape", {
  p <- screen_protocol()
  x <- screen_panel()
  x$spectra[] <- .2
  expect_error(screen_run(p, x), "structured")
  x <- screen_panel()
  rownames(x$spectra) <- rownames(x$reference_std) <- c("700", "600", "500")
  expect_error(screen_run(p, x))
  rownames(x$spectra) <- rownames(x$reference_std) <- as.character(x$wavelengths)
  expect_identical(screen_run(p, x)$reference_id, p$reference_id)
})

test_that("a single native curve and redundant columns need no special optimizer", {
  knots <- c(450, 490, 530)
  x <- matrix(c(0, 1, 0), 3)
  a <- hs_response_weights(knots, 490, x, 490, x)
  expect_equal(a$weights, matrix(1))
  b <- hs_response_weights(knots, c(485, 495), cbind(x, x), 490, x)
  expect_equal(sum(b$weights), 1)
  expect_equal(b$integrated_squared_error, 0)
  expect_true(b$covered)
})
