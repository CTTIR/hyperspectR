# Choose convex weights from instrument and target response curves

Use effective response records alone, before inspecting any validation
spectra or camera outcomes. For each target the solver minimizes the
integrated squared difference between the normalized target and a convex
combination of normalized native curves. It uses no extrapolation,
negative weights or inverse reconstruction.

## Usage

``` r
hs_response_weights(
  response_nm,
  native_nm,
  native,
  target_nm,
  target,
  tolerance = 1e-10,
  max_iter = 5000L
)
```

## Arguments

- response_nm:

  Common increasing positive wavelength knots in nm.

- native_nm, target_nm:

  Increasing native and target band labels in nm.

- native, target:

  Nonnegative numeric matrices, one row per knot and one column per
  corresponding band in exact grid order. The first and last rows must
  be zero. Supply the complete support of each curve.

- tolerance:

  Positive stopping threshold below one on the relative objective gap.
  This is a numerical criterion, separate from the physical response
  mismatch limit.

- max_iter:

  Maximum number of mass transfers per target. An unconverged target
  raises an error and no weights are returned.

## Value

A list with the native-by-target `weights`, per-target `iterations`,
`relative_gap`, `integrated_squared_error` (in inverse nm), `tv` (total
variation), `covered` and `qualified = FALSE`. The fit does not
authenticate response records or qualify a sensor.

## Details

The curves are piecewise linear. Two-point Gaussian quadrature on each
interval integrates their squared difference exactly up to rounding. For
each target, let the objective be half the integrated squared
difference, divided by the integral of the squared normalized target. If
`g` is its gradient at weights `w`, the gap `sum(w * g) - min(g)` bounds
the excess objective over the best convex mixture by the supporting
hyperplane inequality. This checks convergence independently of the size
of the last step. Redundant native curves can have multiple optimal
solutions.

Review the selected contributors, the reliability of their measurements,
total variation, uncertainty, and support. Minimizing squared error need
not minimize total variation. Where no native curve covers a positive
target knot the fit stops. Even with available coverage the selected
mixture can leave unsupported knots.
[`hs_response_plan()`](https://cttir.github.io/hyperspectR/reference/hs_response_plan.md)
rejects such a mixture. Freeze that plan with the exact input curves and
the returned weights before
[`hs_response_protocol()`](https://cttir.github.io/hyperspectR/reference/hs_response_protocol.md)
and validation.

## Examples

``` r
nm <- seq(500, 700, 50)
basis <- cbind(c(0, 1, .5, 0, 0), c(0, 0, .5, 1, 0))
goal <- basis %*% c(.25, .75)
fit <- hs_response_weights(nm, c(550, 650), basis, 625, goal)
fit$weights
#>      [,1]
#> [1,] 0.25
#> [2,] 0.75
```
