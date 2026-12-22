# Cubert Camera Data Workflow

Package maintainer R. Heller ([ORCID
0000-0001-8006-9742](https://orcid.org/0000-0001-8006-9742))

![hyperspectR logo](figures/logo.svg)![hyperspectR
logo](figures/logo-dark.svg)

The Zenodo DOI `10.5281/zenodo.21889940` is reserved for `hyperspectR`
and will resolve after publication.

[![R-CMD-check](https://github.com/CTTIR/hyperspectR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/hyperspectR/actions/workflows/R-CMD-check.yaml)
[![pkgdown](https://github.com/CTTIR/hyperspectR/actions/workflows/pkgdown.yaml/badge.svg)](https://cttir.github.io/hyperspectR/)
[![Codecov test
coverage](https://codecov.io/gh/CTTIR/hyperspectR/branch/main/graph/badge.svg)](https://app.codecov.io/gh/CTTIR/hyperspectR?branch=main)
[![License:
MIT](https://img.shields.io/badge/license-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Lifecycle:
experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)

**CTTIR · Hyperspectral imaging** ·
[hyperspectR](https://github.com/CTTIR/hyperspectR) ·
[Suite](https://github.com/CTTIR/hyperloom)

``` r

library(hyperspectR)
#> hyperspectR v0.3.0 - Hyperspectral Imaging Analysis for Biomedical Applications
```

## Overview

The ENVI and calibration interfaces of the package are illustrated using
synthetic data. Device support tests use fixtures and SDK mocks; real
camera sessions remain an external validation requirement. Read
wavelength, FWHM, processing mode and acquisition settings from each
recording. Do not infer them from a model name or this demonstration’s
defaults.

## Step 1: Reading ENVI Data

After exporting from CUVIS Export to ENVI format:

``` r

# Read the ENVI header + binary pair
cube <- hs_read_envi("path/to/measurement.hdr")

# Or use the auto-detect reader
cube <- hs_read_cube("path/to/measurement.hdr")
```

For this vignette we use synthetic data:

``` r

cube <- hs_simulate_cube(rows = 30, cols = 30, seed = 42)
print(cube)
#> 
#> ── hsi_cube ────────────────────────────────────────────────────────────────────
#> Dimensions: 30 rows x 30 cols x 61 bands
#> Wavelengths: 430-910 nm (61 bands)
#> FWHM: 25 nm (mean)
#> Mask: 900/900 valid pixels (100%)
#> Data range: [0.0198, 0.7306]
#> Metadata: camera, spectral_model, interpretation, processing_mode,
#> acquisition_time, region_map, sto2_ground_truth, seed
```

## Step 2. Reference calibration from linear counts

A stored reflectance cube has already undergone processing. Use
[`hs_physical()`](https://cttir.github.io/hyperspectR/reference/hs_physical.md)
to check its encoding and quality before quantitative use. A warning on
the stored measurement survives SDK reprocessing. Do not feed stored
reflectance through a second dark or white correction.

Three separate raw exposures are generated from the simulated scene. All
digests, settings, uncertainties and thresholds below are synthetic. For
recordings, verify exposure identities, detector linearity, temperature,
the panel certificate and the acquisition protocol independently. Use
measured quality masks and flags for every exposure.

``` r

d <- dim(cube$data)
capture <- function(counts, role, key) {
  ref <- list(role = role, source_sha256 = strrep(key, 64),
    sensor_id = "demo", grid_id = "grid", response_id = "bands",
    setup_id = "bench", integration_time_ms = 25, gain = 1,
    temperature_c = 20, linear = TRUE, verified = TRUE)
  hsi_cube(array(counts, d), cube$wavelengths, cube$fwhm,
    metadata = list(processing_mode = "raw", encoding = "linear",
      sample_valid = array(TRUE, d), frame_flags = 0L, reference = ref),
    mask = matrix(TRUE, d[1], d[2]))
}
panel <- data.frame(wavelength = cube$wavelengths, reflectance = .95)
u <- list(signal = array(2, d), dark = array(1, d),
          white = array(3, d), panel = rep(.002, d[3]))
rules <- list(id = "demo", evidence = "test design", panel_id = "P",
  panel_evidence = "test certificate", independent = TRUE, min_span = 100,
  min_snr = 5, saturation = 4095, max_uncertainty = .05,
  max_temperature_delta = 1)
z <- hs_reference_calibrate(
  capture(100 + (2000 / .95) * cube$data, "signal", "a"),
  capture(100, "dark", "b"), capture(2100, "white", "c"), panel, u, rules)
hs_reference_validate(z)
calibrated <- z$cube
range(calibrated$data, na.rm = TRUE)
#> [1] 0.01982067 0.73056093
range(z$uncertainty, na.rm = TRUE)
#> [1] 0.001058295 0.002116819
table(z$valid, useNA = "always")
#> 
#>  TRUE  <NA> 
#> 54900     0
```

Archive the complete result and retain its digest independently.
Standard uncertainties describe individual samples under an
independent-input model. The same dark exposure affects both differences
in the ratio. Shared panel errors also correlate pixels. Quantifying
uncertainty after smoothing or computing indices requires an additional
propagation model.

### Stress the reference with known failures

In this example, saturation of a sample, a weak white exposure and a
below-dark signal have different causes. Confirm that all three
disappear from the output and that an unaffected sample recovers the
original scene. The map shows the propagated standard uncertainty before
smoothing.

``` r

sample_counts <- 100 + (2000 / .95) * cube$data
white_counts <- array(2100, d)
k <- hs_support(cube, 550)$index
sample_counts[1, 1, k] <- 4095
sample_counts[2, 1, k] <- 80
white_counts[3, 1, k] <- 101
audit <- hs_reference_calibrate(
  capture(sample_counts, "signal", "d"), capture(100, "dark", "b"),
  capture(white_counts, "white", "e"), panel, u, rules)
hs_reference_validate(audit)
if (!audit$flags$saturation[1, 1, k] || !audit$flags$below_dark[2, 1, k] ||
    !audit$flags$weak_span[3, 1, k] || any(audit$valid[1:3, 1, k]) ||
    abs(audit$cube$data[4, 1, k] - cube$data[4, 1, k]) > 1e-12) {
  cli::cli_abort("The reference controls failed.")
}
hs_plot_index(audit$uncertainty[, , k], title = "Standard uncertainty at 550 nm")
```

![Map of per-sample standard uncertainty at the selected band, with gaps
at three deliberately invalid
samples.](cubert-workflow_files/figure-html/failure-controls-1.png)

Use the unaffected result `calibrated` below. An archived SDK
reflectance product with a temperature warning needs separate review.
Changing a display range cannot restore acquisition quality.

## Step 3: Preprocessing

Apply spectral smoothing to reduce noise:

``` r

smoothed <- hs_smooth(calibrated, window = 5, poly = 2)
hs_plot_spectra(smoothed, pixels = "mean", show_sd = TRUE)
```

![Mean spectrum of the calibrated and smoothed synthetic cube with a
shaded band of one standard deviation across the
image.](cubert-workflow_files/figure-html/unnamed-chunk-5-1.png)

## Step 4: Computing Indices

The near-infrared ratio in
[`hs_npi()`](https://cttir.github.io/hyperspectR/reference/hs_npi.md)
uses a second interval from 825 to 910 nm. The synthetic input includes
910 nm. Smoothing drops the edge bands, so the last centre is now 894
nm. Check the processed grid before choosing which maps to show. The
ratio is omitted to avoid changing the wavelength interval on which it
is based.

``` r

edge <- rbind(
  input = hs_support(calibrated, 910),
  smoothed = hs_support(smoothed, 910)
)
edge
#>          target_nm index achieved_nm supported
#> input          910    61         910      TRUE
#> smoothed       910    NA          NA     FALSE
if (!edge$supported[1] || edge$supported[2] ||
    max(smoothed$wavelengths) != 894) {
  cli::cli_abort("Recheck the panel against the processed wavelength grid.")
}
```

``` r

hs_plot_clinical(smoothed, indices = c("sto2", "thi"), ncol = 3)
```

![Three maps of the synthetic scene show the RGB composite, fitted
haemoglobin fraction and haemoglobin-band ratio after
smoothing.](cubert-workflow_files/figure-html/supported-panel-1.png)

## Step 5: Saving Results

``` r

# Save processed cube
hs_write_envi(smoothed, "path/to/processed_cube")

# Export index map as PNG
sto2 <- hs_sto2(smoothed)
hs_export_png(sto2, "path/to/sto2_map.png")
```
