# Cubert Camera Data Workflow

![hyperspectR logo](figures/logo.svg)![hyperspectR
logo](figures/logo-dark.svg)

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

This vignette demonstrates the package’s ENVI and calibration interfaces
using synthetic data. Device support tests use fixtures and SDK mocks;
real camera sessions remain an external validation requirement. Read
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

## Step 2: Calibration

Apply dark current subtraction and white reference normalization:

``` r

# Simulate dark and white references
dark_data <- array(0.02, dim(cube$data))
white_data <- array(0.95, dim(cube$data))
dark <- hsi_cube(dark_data, cube$wavelengths)
white <- hsi_cube(white_data, cube$wavelengths)

# Demonstrate the calibration arithmetic (these references are synthetic)
calibrated <- hs_calibrate(cube, dark, white)
range(calibrated$data)
#> [1] -0.0001928245  0.7640440072
```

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

``` r

hs_plot_clinical(smoothed, indices = c("sto2", "npi", "thi"))
#> Warning: ! Wavelength range (446-894 nm) does not fully cover NPI requirements (655-910
#>   nm).
#> ℹ Results may be approximate.
```

![Research panel in a two-by-two grid: RGB composite, fitted haemoglobin
fraction map, near-infrared band ratio map and haemoglobin-band ratio
map of the synthetic scene, each with rows and columns as axes and its
own colour
bar.](cubert-workflow_files/figure-html/unnamed-chunk-6-1.png)

## Step 5: Saving Results

``` r

# Save processed cube
hs_write_envi(smoothed, "path/to/processed_cube")

# Export index map as PNG
sto2 <- hs_sto2(smoothed)
hs_export_png(sto2, "path/to/sto2_map.png")
```
