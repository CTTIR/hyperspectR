# Match calibrated bands to a common effective response

Freeze one plan per device before analysing outcomes. Use the same
wavelength knots, target curves, target identifiers and target pin
across devices. Supply measured effective curves that include any
relevant illumination weighting. Retain all pins independently.
Synthetic profiles are for testing only. A band centre or nominal FWHM
cannot establish a measured response. These functions do not estimate
response curves from the data, reconstruct spectra or establish device
equivalence.

## Usage

``` r
hs_response_plan(
  response_nm,
  native_nm,
  native,
  target_nm,
  target,
  weights,
  sensor_id,
  response_id,
  setup_id,
  target_id,
  native_sha256,
  target_sha256,
  max_tv,
  response_std,
  evidence = "synthetic",
  records = NULL
)

hs_response_validate(x, expected_digest, target_digest = NULL)

hs_response_apply(result, plan, result_digest, plan_digest)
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

- weights:

  Prespecified nonnegative numeric matrix, native bands in rows and
  targets in columns. Each column must sum to one. Use zero weights for
  unused bands. No data-dependent renormalization is allowed.

- sensor_id, response_id, setup_id:

  Identifiers from
  [`hs_reference_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_reference_calibrate.md).

- target_id:

  Identifier of the common response definition.

- native_sha256, target_sha256:

  Lowercase SHA-256 pins of the independently reviewed instrument and
  target response tables. Retain the identity, provenance and
  uncertainty records separately. A file hash alone cannot authenticate
  a measurement.

- max_tv:

  Prespecified maximum total variation per target in \[0, 1).

- response_std:

  Per-target upper bound on the additional standard uncertainty of the
  fractional output due to response characterization and weighting.
  Derive independently over the intended spectral range and avoid double
  counting components in the native budget. Nonnegative for tests,
  strictly positive for measured profiles.

- evidence:

  Explicitly select `"measured"` for measured curves only.

- records:

  For measured plans supply a named character vector of two local CSV
  paths, `native` and `target`. Each file must be at most 16 MiB. Use
  the literal header `nm` followed by numeric band labels, e.g.
  `nm,550,650`. Subsequent rows contain the response wavelength and
  corresponding ordinates. Use unquoted comma-separated decimal values
  without spaces. The reader verifies both pins and exact numeric
  equality with the supplied grids and curves before normalization.
  Leave NULL for synthetic tests.

- x:

  A plan, matched result,
  [`hs_response_protocol()`](https://cttir.github.io/hyperspectR/reference/hs_response_protocol.md)
  or
  [`hs_response_audit()`](https://cttir.github.io/hyperspectR/reference/hs_response_protocol.md)
  result.

- expected_digest:

  Independently retained SHA-256 digest of `x`.

- target_digest:

  Optional common target digest. Supply when checking both device
  results against the same target.

- result:

  Intact result from
  [`hs_reference_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_reference_calibrate.md).

- plan:

  Intact output of `hs_response_plan()`.

- result_digest, plan_digest:

  Independently retained SHA-256 digests.

## Value

A plan with normalized curves, achieved responses, TV, evidence and
digests, or a matched result with fractional `cube`, `std_upper`,
tri-state `valid`, union of contributing `flags`, TV and source, plan
and target digests. Synthetic target labels remain ineligible for
measured-wavelength analysis. Both keep `qualified = FALSE`. Matching a
target cannot replace independent day-level tests with
[`hs_paired_assess()`](https://cttir.github.io/hyperspectR/reference/hs_forward_response.md).
The validator returns invisible TRUE or raises an error.

## Details

Curves are piecewise linear and normalized to unit area. The weighted
effective response must cover all positive target knots. Total variation
(TV) is half the integrated absolute difference between the achieved and
desired normalized responses, with exact splitting at sign changes. If
an independent bound on spectral range is B, the absolute discrepancy of
the two ideal averages is at most B times TV. This follows because the
positive and negative masses of the residual each equal TV. It is a
conditional bias bound, kept separate from measurement uncertainty. Do
not assume B is one.

For unknown interband correlations, the triangle inequality bounds
standard uncertainty by the weighted sum of native standard
uncertainties plus `response_std`. This bound must meet the input
protocol's fractional uncertainty limit. Known exclusions override
unknown support. Any missing contributor prevents an estimate. Above-one
values are never clipped. Use bounded tiles for large acquisitions and
preserve the original calibration results, raw quality planes, plans and
external records.

## Examples

``` r
# Two synthetic overlapping triangular bands and their exact mixture.
f <- cbind(c(0, 1, .5, 0, 0), c(0, 0, .5, 1, 0))
w <- matrix(c(.5, .5), 2)
p <- hs_response_plan(seq(500, 700, 50), c(550, 650), f, 600, f %*% w, w,
  "device", "optics", "bench", "common", strrep("a", 64),
  strrep("b", 64), max_tv = .01, response_std = .001)
p$tv
#> [1] 0
hs_response_validate(p, p$digest)
```
