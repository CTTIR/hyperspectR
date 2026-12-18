# Gauss nodes integrate a quadratic exactly on each interval. Scale each
# ordinate by the square root of the integration weight for crossprod().
.response_basis <- function(nm, y) {
  k <- seq_len(length(nm) - 1L)
  low <- y[k, , drop = FALSE]
  high <- y[k + 1L, , drop = FALSE]
  step <- sqrt(diff(nm) / 2)
  f <- .5 - 1 / sqrt(12)
  rbind(step * ((1 - f) * low + f * high),
        step * (f * low + (1 - f) * high))
}

# Each step transfers mass from a positive coordinate with the largest
# gradient to the coordinate with the smallest gradient. Exact line search
# on that segment preserves nonnegativity and the unit sum.
.response_fit <- function(x, gram, y, tolerance, max_iter) {
  scale <- sum(y^2)
  z <- c(crossprod(x, y))
  start <- diag(gram) / 2 - z
  .ref_require(is.finite(scale) && scale > 0 && all(is.finite(start)),
               "Nonfinite or degenerate response objective.")
  w <- numeric(ncol(x))
  w[which.min(start)] <- 1
  iter <- 0L
  repeat {
    g <- c(gram %*% w) - z
    j <- which.min(g)
    gap <- sum(w * (g - g[j])) / scale
    .ref_require(is.finite(gap), "Nonfinite response optimization gap.")
    if (gap <= tolerance) break
    .ref_require(iter < max_iter, "Response fit did not converge within max_iter.")
    active <- which(w > 0)
    i <- active[which.max(g[active])]
    curvature <- sum((x[, i] - x[, j])^2)
    .ref_require(is.finite(curvature) && curvature > 0, "Degenerate response direction.")
    step <- min(w[i], (g[i] - g[j]) / curvature)
    w[i] <- w[i] - step
    w[j] <- w[j] + step
    w <- w / sum(w)
    iter <- iter + 1L
  }
  list(weights = w, relative_gap = gap, iterations = iter,
       loss = sum((x %*% w - y)^2))
}

#' Choose convex weights from instrument and target response curves
#'
#' Use effective response records alone, before inspecting any validation
#' spectra or camera outcomes. For each target the solver minimizes the
#' integrated squared difference between the normalized target and a convex
#' combination of normalized native curves. It uses no extrapolation,
#' negative weights or inverse reconstruction.
#'
#' @inheritParams hs_response_plan
#' @param tolerance Positive stopping threshold below one on the relative
#'   objective gap. This is a numerical criterion, separate from the
#'   physical response mismatch limit.
#' @param max_iter Maximum number of mass transfers per target. An
#'   unconverged target raises an error and no weights are returned.
#' @details
#' The curves are piecewise linear. Two-point Gaussian quadrature on each
#' interval integrates their squared difference exactly up to rounding.
#' For each target, let the objective be half the integrated squared
#' difference, divided by the integral of the squared normalized target.
#' If `g` is its gradient at weights `w`, the gap
#' `sum(w * g) - min(g)` bounds the excess objective over the best
#' convex mixture by the supporting hyperplane inequality. This checks
#' convergence independently of the size of the last step. Redundant
#' native curves can have multiple optimal solutions.
#'
#' Review the selected contributors, the reliability of their measurements,
#' total variation, uncertainty, and support. Minimizing squared error
#' need not minimize total variation. Where no native curve covers a
#' positive target knot the fit stops. Even with available coverage the
#' selected mixture can leave unsupported knots. [hs_response_plan()]
#' rejects such a mixture. Freeze that plan with the exact input curves
#' and the returned weights before [hs_response_protocol()] and validation.
#' @return A list with the native-by-target `weights`, per-target
#'   `iterations`, `relative_gap`, `integrated_squared_error` (in inverse
#'   nm), `tv` (total variation), `covered` and `qualified = FALSE`.
#'   The fit does not authenticate response records or qualify a sensor.
#' @examples
#' nm <- seq(500, 700, 50)
#' basis <- cbind(c(0, 1, .5, 0, 0), c(0, 0, .5, 1, 0))
#' goal <- basis %*% c(.25, .75)
#' fit <- hs_response_weights(nm, c(550, 650), basis, 625, goal)
#' fit$weights
#' @export
hs_response_weights <- function(response_nm, native_nm, native, target_nm, target,
                                tolerance = 1e-10, max_iter = 5000L) {
  .ref_require(.response_axis(response_nm) && length(response_nm) >= 3L &&
    .response_axis(native_nm) && .response_axis(target_nm),
    "Require strictly increasing native, target and response grids.")
  .ref_require(.ref_number(tolerance) && tolerance > 0 && tolerance < 1 &&
    .ref_number(max_iter) && max_iter >= 1 && max_iter == floor(max_iter) &&
    max_iter <= .Machine$integer.max, "Invalid numerical tolerance or max_iter.")
  x <- .response_normalize(response_nm, native_nm, native)
  y <- .response_normalize(response_nm, target_nm, target)
  .ref_require(!any(rowSums(y > 0) > 0 & rowSums(x > 0) == 0),
               "Target extends outside all available native support.")
  a <- .response_basis(response_nm, x)
  b <- .response_basis(response_nm, y)
  gram <- crossprod(a)
  .ref_require(all(is.finite(gram)), "Nonfinite native response products.")
  fit <- lapply(seq_along(target_nm), function(j) {
    .response_fit(a, gram, b[, j], tolerance, max_iter)
  })
  weights <- do.call(cbind, lapply(fit, `[[`, "weights"))
  achieved <- x %*% weights
  tv <- vapply(seq_along(target_nm), function(j) {
    .response_tv(response_nm, achieved[, j] - y[, j])
  }, numeric(1))
  loss <- vapply(fit, `[[`, numeric(1), "loss")
  .ref_require(all(is.finite(loss)) && all(is.finite(tv)),
               "Nonfinite response fit diagnostics.")
  list(weights = weights, iterations = vapply(fit, `[[`, integer(1), "iterations"),
       relative_gap = vapply(fit, `[[`, numeric(1), "relative_gap"),
       integrated_squared_error = loss, tv = tv,
       covered = colSums(y > 0 & achieved <= 0) == 0, qualified = FALSE)
}
