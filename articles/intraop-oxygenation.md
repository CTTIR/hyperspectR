# Research Oxygenation Model Workflow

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

The processing steps used for research are illustrated with a synthetic
scene. The simulator is not a tissue measurement or an independent
validation dataset. No surgical decision or diagnostic threshold follows
from these examples.

## Step 1: Load Data

``` r

cube <- hs_simulate_cube(rows = 50, cols = 50, n_regions = 4,
                          sto2_range = c(0.2, 0.95), seed = 42)
print(cube)
#> 
#> ── hsi_cube ────────────────────────────────────────────────────────────────────
#> Dimensions: 50 rows x 50 cols x 61 bands
#> Wavelengths: 430-910 nm (61 bands)
#> FWHM: 25 nm (mean)
#> Mask: 2500/2500 valid pixels (100%)
#> Data range: [0.0163, 0.734]
#> Metadata: camera, spectral_model, interpretation, processing_mode,
#> acquisition_time, region_map, sto2_ground_truth, seed
```

## Step 2: Preprocessing

``` r

smoothed <- hs_smooth(cube, window = 7, poly = 3)
hs_plot_spectra(smoothed)
```

![Mean spectrum of the smoothed synthetic cube with a shaded band of one
standard deviation across the
image.](intraop-oxygenation_files/figure-html/unnamed-chunk-3-1.png)

## Step 3: Dimensionless Band Ratio

``` r

sto2_ratio <- hs_band_ratio(smoothed, c(700, 800), c(500, 650))
hs_plot_index(sto2_ratio, title = "Relative NIR/visible ratio", palette = "sto2")
```

![Map of the dimensionless ratio of the 700 to 800 nm band to the 500 to
650 nm band; the four regions of the synthetic scene take four distinct
levels.](intraop-oxygenation_files/figure-html/unnamed-chunk-4-1.png)

## Step 4: Beer-Lambert Chromophore Fitting

``` r

fit <- hs_beer_lambert(smoothed)
hs_plot_index(fit$sto2, title = "Fitted Hb fraction (%)", palette = "sto2")
```

![Map of the fitted oxygenated haemoglobin fraction in percent from the
Beer-Lambert fit for the four synthetic
regions.](intraop-oxygenation_files/figure-html/unnamed-chunk-5-1.png)

### Inspect the residual error first

A plausible fraction can still come from a poor fit. Examine the status
and the root mean squared error in absorbance on the same pixels. The
plot preserves the original grid, so edges can be compared with the
fitted fraction image above.

``` r

table(fit$status, useNA = "always")
#> 
#>   ok <NA> 
#> 2500    0
if (!identical(dim(fit$rmse), dim(fit$sto2)) ||
    !all(is.finite(fit$rmse[fit$status == "ok"]))) {
  cli::cli_abort("The residual map is inconsistent with the fit.")
}
hs_plot_index(fit$rmse, title = "Residual error in absorbance")
```

![Spatial pattern in the residual absorbance error of a two-component
fit to the synthetic
scene.](intraop-oxygenation_files/figure-html/residual-map-1.png)

## Step 5: ROI-Based Statistical Analysis

``` r

# Define ROIs for different surgical field regions
roi_left <- hs_roi_rect(smoothed, x_range = c(1, 20), y_range = c(1, 20))
roi_right <- hs_roi_rect(smoothed, x_range = c(30, 50), y_range = c(1, 20))

stats_left <- hs_roi_stats(smoothed, roi_left)
stats_right <- hs_roi_stats(smoothed, roi_right)

library(ggplot2)
ggplot() +
  geom_ribbon(data = stats_left,
              aes(x = wavelength, ymin = mean - sd, ymax = mean + sd),
              fill = "#2E86AB", alpha = 0.3) +
  geom_line(data = stats_left,
            aes(x = wavelength, y = mean, color = "Region 1"), linewidth = 0.8) +
  geom_ribbon(data = stats_right,
              aes(x = wavelength, ymin = mean - sd, ymax = mean + sd),
              fill = "#E41A1C", alpha = 0.3) +
  geom_line(data = stats_right,
            aes(x = wavelength, y = mean, color = "Region 2"), linewidth = 0.8) +
  scale_color_manual(values = c("Region 1" = "#2E86AB", "Region 2" = "#E41A1C")) +
  labs(x = "Wavelength (nm)", y = "Reflectance",
       title = "ROI Spectral Comparison", color = "") +
  theme_hsi()
```

![Line plot of the mean reflectance spectra of two regions of interest
with shaded bands of one standard deviation, from about 450 to 890
nm.](intraop-oxygenation_files/figure-html/unnamed-chunk-6-1.png)

## Step 6: Research Panel

The near-infrared ratio in
[`hs_npi()`](https://cttir.github.io/hyperspectR/reference/hs_npi.md)
uses a second interval from 825 to 910 nm. The synthetic input includes
910 nm. Smoothing drops the edge bands, so the last centre is now 886
nm. Check the processed grid before choosing which maps to show. The
ratio is omitted to avoid changing the wavelength interval on which it
is based.

``` r

edge <- rbind(
  input = hs_support(cube, 910),
  smoothed = hs_support(smoothed, 910)
)
edge
#>          target_nm index achieved_nm supported
#> input          910    61         910      TRUE
#> smoothed       910    NA          NA     FALSE
if (!edge$supported[1] || edge$supported[2] ||
    max(smoothed$wavelengths) != 886) {
  cli::cli_abort("Recheck the panel against the processed wavelength grid.")
}
```

``` r

hs_plot_clinical(smoothed, indices = c("sto2", "thi"), ncol = 3)
```

![Three maps of the synthetic scene show the RGB composite, fitted
haemoglobin fraction and haemoglobin-band ratio after
smoothing.](intraop-oxygenation_files/figure-html/supported-panel-1.png)

## Step 7: PCA for Quality Assessment

``` r

pca <- hs_pca(smoothed, n_components = 3)
round(pca$variance_explained * 100, 1)
#> [1] 83.7  1.2  1.0
hs_plot_index(pca$scores[, , 1], title = "First component score")
```

![Spatial scores of the leading principal component, showing image
structure retained after
smoothing.](intraop-oxygenation_files/figure-html/pc-scores-1.png)

The sign of a component can reverse across numerical implementations.
Use the spatial pattern and variance share for orientation. For
prediction, fit smoothing choices and any learned projection using
training acquisitions before examining the held-out cases.
