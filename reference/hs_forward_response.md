# Project Independent Standards and Assess Paired Stable Targets

The forward operation integrates the product of piecewise-linear
reference spectra and an effective spectral response over their combined
knots. The denominator is the integral of the response. Include any
relevant illuminant weighting in the response. A native band centre
alone cannot identify a response. These functions never perform inverse
reconstruction.

## Usage

``` r
hs_forward_response(
  wavelengths,
  spectra,
  response_nm,
  response,
  centre_nm,
  native_nm,
  profile_id,
  reference_id,
  evidence = "synthetic"
)

hs_paired_protocol(
  tivita,
  cubert,
  design,
  margins,
  uncertainty,
  calibration_id,
  geometry_id,
  illumination_id,
  min_days,
  alpha = 0.05,
  seed = 1L
)

hs_paired_assess(protocol, observations = NULL, registration = NULL)
```

## Arguments

- wavelengths:

  Strictly increasing reference spectrum wavelengths in nm.

- spectra:

  Numeric matrix with wavelengths in rows and distinct named target
  columns, in fractional reflectance.

- response_nm:

  Strictly increasing response wavelengths in nm.

- response:

  Nonnegative effective response weights with zero endpoints.

- centre_nm:

  Native channel centre in nm.

- native_nm:

  Measured native centre grid of this specific device.

- profile_id:

  Unique device configuration identifier.

- reference_id:

  Independent traceability record identifier.

- evidence:

  One of "synthetic" or "independent". Only the latter is admissible as
  a declaration of independent instrument reference data.

- tivita, cubert:

  Sealed forward results, in this device order.

- design:

  Data frame with character day, target and split columns (calibration
  or validation), and logical control. One row per target-day.

- margins, uncertainty:

  Named numeric vectors of three predeclared limits and systematic
  allowances. Names are tivita, cubert and difference.

- calibration_id, geometry_id, illumination_id:

  Frozen acquisition records.

- min_days:

  Prospective minimum independent validation days, at least two. Choose
  using independent precision or power calculations.

- alpha:

  One-sided error probability, default 0.05.

- seed:

  Recorded positive integer for reproducible order randomisation.

- protocol:

  An unchanged paired protocol.

- observations:

  Validation schedule columns plus numeric tivita and cubert
  measurements, character calibration_id, geometry_id and
  illumination_id, and logical reference_ok, geometry_ok, stable,
  control_ok and independent. Every evidence check must pass. Omitting
  observations returns BLOCKED.

- registration:

  Previously archived protocol digest. A matching digest detects
  changes, without attesting to timing or authenticity.

## Value

A sealed forward result with predicted values, a sealed protocol
containing the acquisition schedule, or an assessment with status,
reason, day-level errors and intervals when estimable. Synthetic
outcomes never count as independent evidence. No result grants clinical
qualification.

## Details

Register one device pair and one native centre before observing
validation outcomes. Both devices must use the same traceable target
spectra. Use distinct calibration and validation days and targets. Every
validation day repeats the same panel, with a negative control and a
signal target. Two technical acquisitions per target-day use opposite
camera orders and a seeded first order. Archive the digest outside the
analysis project.

Only validation measurements enter the calculation. Average the two
repeats, weight each target equally within day and treat days as
independent. For each endpoint compute a Student t interval with
coverage 1 minus twice alpha. Expand each end by the declared systematic
uncertainty. All three intervals must lie strictly inside their
symmetric margins. Check independent day sampling and approximate
normality externally. This fixed-panel result cannot establish clinical
or population-level equivalence.
