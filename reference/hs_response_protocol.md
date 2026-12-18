# Screen two response plans against a reserved panel of spectra

Freeze two
[`hs_response_plan()`](https://cttir.github.io/hyperspectR/reference/hs_response_plan.md)
objects and a panel design before looking at the held-out spectra. For
every band and standard, evaluate the first response minus the common
target, the second minus the target, and the second minus the first.
Opposite biases on different standards cannot cancel in the decision.
Both devices can agree with each other while missing the target.

## Usage

``` r
hs_response_protocol(
  first,
  second,
  first_digest,
  second_digest,
  reference_id,
  standards,
  margins,
  guard,
  development = character()
)

hs_response_audit(protocol, registration, wavelengths, spectra, reference_std)
```

## Arguments

- first, second:

  Intact plans for distinct sensors with identical target digests,
  including the same evidence type.

- first_digest, second_digest:

  Independently retained SHA-256 plan digests.

- reference_id:

  Identifier of the independent reference record.

- standards:

  Ordered character vector of at least two unique held-out standard
  identifiers. Include both flat and structured spectra. A panel of
  constant spectra cannot probe response differences.

- margins:

  Three positive absolute limits in fractional units named `first`,
  `second` and `difference`, each applied across all bands and
  standards. Choose limits using independent requirements.

- guard:

  Prespecified multiplier of the standard uncertainty bound, at least
  one. The multiplier does not imply a confidence level.

- development:

  Identifiers of all standards used to choose the plans or limits. Leave
  empty for a design without development spectra. Resolve aliases before
  registration. Distinct names alone cannot prove independence.

- protocol:

  Intact output of `hs_response_protocol()`.

- registration:

  Independently archived protocol SHA-256 digest.

- wavelengths:

  Strictly increasing reference wavelengths in nm spanning the entire
  plan grid.

- spectra:

  Numeric matrix of fractional spectra, one row per wavelength, columns
  named exactly as `standards` in the same order. No clipping is
  performed. If present, row labels must match the supplied numeric
  wavelengths.

- reference_std:

  Pointwise standard uncertainties of the reference spectra with the
  same dimensions and labels. Nonnegative for synthetic plans, strictly
  positive for measured plans. Avoid double counting terms already in
  the plans' response uncertainties.

## Value

A protocol with the frozen plans and panel, or an audit with `results`
(one row per contrast, band and standard), `all_inside`,
`reference_digest` binding the reference grid, spectra and
uncertainties, and the registration. Both retain `target_digest`,
`response_evidence`, `digest` and `qualified = FALSE`. Check retained
digests using
[`hs_response_validate()`](https://cttir.github.io/hyperspectR/reference/hs_response_plan.md).
These projections cannot establish instrument agreement, calibration or
authenticity of the reference record.

## Details

The product of a piecewise linear spectrum and a piecewise linear
response difference is integrated exactly on the merged grid, up to
rounding. Each signed contrast is a linear combination of the original
reference samples. The same reference feeds both sides. Subtract the
responses before computing the coefficients to retain this dependence.
The sum of absolute coefficients times pointwise standard uncertainties
bounds the contrast's standard uncertainty from the reference alone,
allowing arbitrary correlations across wavelengths.

Add the plans' response uncertainty bounds for the devices involved. The
ideal target function is fixed. Include any relevant uncertainty in its
realization in the device budgets. This is a linear uncertainty model
conditional on the supplied profiles and reference interpolation.
Account for neglected interactions, spectral resolution, wavelength
errors and other systematic effects independently.

The screen requires absolute nominal bias plus `guard` times the
combined bound to be strictly below the margin in **every** row. Total
variation times the observed spectral range separately bounds the
absolute nominal bias under the interpolation model. Do not add this
second bound to the bias. Neither bound covers an unseen spectrum. Use
[`hs_paired_assess()`](https://cttir.github.io/hyperspectR/reference/hs_forward_response.md)
for a separate experiment on observed camera values across independent
days.

## Examples

``` r
nm <- seq(500, 700, 50)
basis <- cbind(c(0, 1, 0, 0, 0), c(0, 0, 0, 1, 0))
make <- function(id, weight) {
  hs_response_plan(nm, c(550, 650), basis, 600, basis %*% c(.5, .5),
    matrix(c(weight, 1 - weight)), id, "lens", "setup", "goal",
    strrep("a", 64), strrep("b", 64), .2, .001)
}
a <- make("A", .4)
b <- make("B", .6)
p <- hs_response_protocol(a, b, a$digest, b$digest, "panel",
  c("flat", "slope"), c(first = .06, second = .06, difference = .08), 2)
registration <- p$digest
y <- cbind(flat = rep(.4, 5), slope = seq(0, 1, length.out = 5))
audit <- hs_response_audit(p, registration, nm, y, 0 * y + .002)
audit$results
#>     contrast target_nm standard          bias  tv range_bound std_reference
#> 1      first       600     flat  2.104798e-18 0.1         0.0  0.0003333333
#> 2      first       600    slope  5.000000e-02 0.1         0.1  0.0003333333
#> 3     second       600     flat -2.104798e-18 0.1         0.0  0.0003333333
#> 4     second       600    slope -5.000000e-02 0.1         0.1  0.0003333333
#> 5 difference       600     flat -4.209596e-18 0.2         0.0  0.0006666667
#> 6 difference       600    slope -1.000000e-01 0.2         0.2  0.0006666667
#>   std_response   std_upper     guarded margin inside
#> 1        0.001 0.001333333 0.002666667   0.06   TRUE
#> 2        0.001 0.001333333 0.052666667   0.06   TRUE
#> 3        0.001 0.001333333 0.002666667   0.06   TRUE
#> 4        0.001 0.001333333 0.052666667   0.06   TRUE
#> 5        0.002 0.002666667 0.005333333   0.08   TRUE
#> 6        0.002 0.002666667 0.105333333   0.08  FALSE
```
