# Compute reflectance and standard uncertainty from matched raw exposures

Use three independent, linear detector measurements on one grid with one
common dark acquisition. For signal S, dark D, white W and certified
per-band panel factor P, the estimate is `P * (S - D) / (W - D)`. The
same D appears twice. With B equal to W minus D and A equal to (S minus
D) divided by B, the sensitivities to S, D, W and P are `P/B`,
`P*(A-1)/B`, `-P*A/B` and `A`. Combine their products with the
corresponding standard uncertainties in quadrature. This is a
first-order approximation for independent input errors at one pixel and
band. Shared panel or detector errors can correlate outputs. Do not
divide their uncertainty by the square root of the pixel count or use
this interface when an input covariance model is required.

## Usage

``` r
hs_reference_calibrate(signal, dark, white, panel, uncertainty, protocol)

hs_reference_validate(result, expected_digest = NULL)
```

## Arguments

- signal, dark, white:

  Three
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  objects with identical grids, selections, wavelengths and FWHM. Supply
  an explicit binary spatial mask and logical three-dimensional
  `metadata$sample_valid` for each. Unknown samples remain unknown
  unless an exclusion is known. Excluded wavelengths are unsupported.
  Provisional wavelength evidence prevents calibration. Metadata
  requires `processing_mode = "raw"`, `encoding = "linear"`, measured
  clear `frame_flags` and a list named `reference`. Its fields are
  `role` ("signal", "dark" or "white"), a distinct lowercase
  `source_sha256` for each exposure, `sensor_id`, `grid_id`,
  `response_id`, `setup_id`, positive `integration_time_ms` and `gain`,
  measured `temperature_c`, `linear = TRUE` and `verified = TRUE`. The
  setup identity must cover illumination, geometry and detector
  configuration. Verify the source digests, calibration records and
  matched conditions before calling.

- panel:

  Data frame with `wavelength` in nm in exact measurement order and
  `reflectance` in (0, 1\]. Supply traceable response-weighted factors
  for the actual illumination and geometry. No interpolation is
  performed.

- uncertainty:

  Named list of positive finite standard uncertainties. Supply `signal`,
  `dark` and `white` arrays in detector units with the exact cube
  dimensions and `panel` as one fractional value per band.

- protocol:

  Named list with protocol `id`, documented `evidence`, `panel_id`,
  certificate reference `panel_evidence`, `independent = TRUE` and
  predeclared limits. Supply minimum white-minus-dark `min_span` in
  counts, minimum span divided by its standard uncertainty `min_snr`,
  first saturated count `saturation`, maximum fractional standard
  uncertainty `max_uncertainty` and nonnegative maximum temperature
  spread in Celsius `max_temperature_delta`. All other limits must be
  strictly positive.

- result:

  Output of hs_reference_calibrate().

- expected_digest:

  Optional SHA-256 digest retained independently.

## Value

A list with fractional `cube`, aligned three-dimensional `uncertainty`
and tri-state `valid`, logical `flags`, `provenance` and a SHA-256
`digest` of the result payload. Invalid and unknown measurements have
missing values and uncertainties. The cube spatial mask marks pixels
with at least one usable band. The validator returns invisible TRUE or
raises an error. A digest detects edits but does not authenticate the
laboratory protocol or establish clinical accuracy.

## Details

A missing TIVITA frame flag stays missing. For `source = "TIVITA"`
require `acquisition_qc` with matched log status, `log_sha256`,
`context = "ambient_clear"`, `ambient = FALSE` and `ambient_pixels = 0`.
If a mode is supplied it must be `raw_linear`. Each capture must carry
`external_qa`, a list of class `hs_external_qa` with `verified = TRUE`,
`raw_linear = TRUE`, matching `source_sha256`, `certificate_sha256` and
`qa_sha256`. These are declarations requiring independent verification.
Never substitute a zero flag. For Cubert, require a native quality plane
and raw SDK mode. Stored reflectance does not meet the input contract.

Signal below dark is excluded and flagged. Equality is retained as zero
when the other criteria pass. Report exclusions with any summaries as
this selection can bias estimates near the detection limit. Finite
estimates above one are flagged and retained without clipping.

## References

[Reflectance measurement with panel
factors](https://pmc.ncbi.nlm.nih.gov/articles/PMC9269223/). [NIST
guidance on combining standard
uncertainties](https://physics.nist.gov/cuu/Uncertainty/combination.html).

## Examples

``` r
# Synthetic identities and thresholds illustrate the contract only.
d <- c(1L, 2L, 1L)
capture <- function(counts, role, key) {
  ref <- list(role = role, source_sha256 = strrep(key, 64),
    sensor_id = "demo", grid_id = "grid", response_id = "band",
    setup_id = "bench", integration_time_ms = 25, gain = 1,
    temperature_c = 20, linear = TRUE, verified = TRUE)
  hsi_cube(array(counts, d), 550, mask = matrix(TRUE, 1, 2),
    metadata = list(processing_mode = "raw", encoding = "linear",
      sample_valid = array(TRUE, d), frame_flags = 0L, reference = ref))
}
u <- list(signal = array(2, d), dark = array(1, d),
          white = array(3, d), panel = 0.01)
rules <- list(id = "demo", evidence = "test design", panel_id = "P",
  panel_evidence = "test fixture", independent = TRUE, min_span = 10,
  min_snr = 5, saturation = 255, max_uncertainty = .05,
  max_temperature_delta = 1)
z <- hs_reference_calibrate(capture(c(60, 255), "signal", "a"),
  capture(10, "dark", "b"), capture(110, "white", "c"),
  data.frame(wavelength = 550, reflectance = .8), u, rules)
hs_reference_validate(z)
z$cube$data
#> , , 1
#> 
#>      [,1] [,2]
#> [1,]  0.4   NA
#> 
z$uncertainty
#> , , 1
#> 
#>       [,1] [,2]
#> [1,] 0.021   NA
#> 
```
