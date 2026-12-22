# Research Spectral Indices Explained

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

## Haemoglobin Absorption

The assessment of tissue oxygenation by HSI is based on the distinct
absorption spectra of oxyhaemoglobin (HbO2) and deoxyhaemoglobin (Hb).

``` r

hb_data <- hs_chromophore_data(c("HbO2", "Hb"), wavelength_range = c(430, 910))
library(ggplot2)
ggplot(hb_data, aes(x = wavelength)) +
  geom_line(aes(y = HbO2, color = "HbO2"), linewidth = 0.8) +
  geom_line(aes(y = Hb, color = "Hb"), linewidth = 0.8) +
  scale_color_manual(values = c(HbO2 = "#E41A1C", Hb = "#377EB8")) +
  labs(x = "Wavelength (nm)", y = "Molar extinction coefficient (cm^-1 / (mol/L))",
       title = "Hemoglobin Absorption Spectra", color = "Hemoglobin") +
  theme_hsi()
```

![Line plot of the tabulated molar extinction coefficients of
oxyhaemoglobin and deoxyhaemoglobin from 430 to 910 nm; both are highest
at the blue end, show peaks between 540 and 580 nm and are low in the
near
infrared.](biomedical-indices_files/figure-html/unnamed-chunk-2-1.png)

## Tissue Oxygen Saturation (StO2)

[`hs_sto2()`](https://cttir.github.io/hyperspectR/reference/hs_sto2.md)
reports the fitted HbO2 fraction using tabulated decadic extinction
coefficients. It assumes the stated Beer-Lambert model; it is not an
empirically validated measure of tissue oxygen saturation for a camera
or clinical task.

``` r

cube <- hs_example_cube()
sto2 <- hs_sto2(cube)
hs_plot_index(sto2, title = "Fitted Hb fraction (%)", palette = "sto2")
```

![Map of the fitted oxygenated haemoglobin fraction in percent; the four
quadrants of the synthetic scene take four distinct levels on a
blue-to-red
scale.](biomedical-indices_files/figure-html/unnamed-chunk-3-1.png)

## Near-Infrared Perfusion Index (NPI)

The legacy NPI name returns an unscaled NIR band ratio. It has no
calibrated perfusion or depth interpretation.

``` r

npi <- hs_npi(cube)
hs_plot_index(npi, title = "NIR ratio", palette = "perfusion")
```

![Map of the dimensionless near-infrared band ratio of the example cube
on a viridis
scale.](biomedical-indices_files/figure-html/unnamed-chunk-4-1.png)

## Tissue Haemoglobin Index (THI)

The legacy THI name returns a dimensionless reference/Hb-band ratio. It
is not a concentration.

``` r

thi <- hs_thi(cube)
hs_plot_index(thi, title = "Hb-band ratio", palette = "hemoglobin")
```

![Map of the dimensionless haemoglobin-band ratio of the example cube on
a magma scale; the four quadrants take four distinct
levels.](biomedical-indices_files/figure-html/unnamed-chunk-5-1.png)

## Custom Normalized Difference Index

Check the measured centres before computing a contrast. The example grid
is sampled every 8 nm. A prespecified tolerance of 4 nm admits 542 and
662 nm for these requested centres. A target outside the recorded
interval remains unsupported.

``` r

centres <- hs_support(cube, c(540, 660, 970), tolerance_nm = 4)
centres
#>   target_nm index achieved_nm supported
#> 1       540    15         542      TRUE
#> 2       660    30         662      TRUE
#> 3       970    NA          NA     FALSE
if (!identical(centres$supported, c(TRUE, TRUE, FALSE))) {
  cli::cli_abort("Review target support before calculating the index.")
}
ndi <- hs_ndi(cube, band1 = 540, band2 = 660)
hs_plot_index(ndi, title = "NDI at 542 and 662 nm", range = c(-1, 1))
```

![Map of the normalized difference index of the bands at 542 and 662 nm,
drawn on a fixed scale from minus one to
one.](biomedical-indices_files/figure-html/unnamed-chunk-6-1.png)

## Compare two spectral responses at the same centre

Two instruments can report the same centre while averaging different
parts of an absorption feature. Both synthetic profiles are assessed
with a flat standard and a narrow dip. The narrower response should
resolve a deeper dip, while the flat standard stays unchanged.

``` r

nm <- 520:580
standards <- cbind(flat = rep(.6, length(nm)),
                   dip = .6 - .3 * exp(-((nm - 550) / 4)^2))
project <- function(width) {
  hs_forward_response(nm, standards, c(550 - width, 550, 550 + width),
                      c(0, 1, 0), 550, c(540, 550, 560),
                      paste0("synthetic-", width), "demo")$values
}
projected <- vapply(c(5, 20), project, numeric(2))
if (max(abs(projected[1, ] - .6)) > 1e-12 || projected[2, 1] >= projected[2, 2]) {
  cli::cli_abort("Unexpected spectral response.")
}
marks <- data.frame(centre = 550, value = projected[2, ],
                    width = c("5 nm", "20 nm"))
ggplot(data.frame(nm, value = standards[, "dip"]), aes(nm, value)) +
  geom_line(colour = "#173451", linewidth = .9) +
  geom_point(data = marks, aes(x = centre, colour = width), size = 4) +
  scale_colour_manual(values = c("5 nm" = "#00796B", "20 nm" = "#C35314")) +
  labs(x = "Wavelength (nm)", y = "Reflectance", colour = "Half-width") +
  theme_hsi()
```

![A synthetic absorption dip with two response-weighted observations at
550 nm. The narrow response retains a deeper dip than the broad
response.](biomedical-indices_files/figure-html/response-width-1.png)

The triangular responses illustrate a sensitivity check. A TIVITA and
Cubert comparison requires measured response functions, the illumination
spectrum and independent reference targets for the actual
configurations.

## Research Panel

The research panel combines RGB with model fractions and relative
indices. It does not reproduce vendor indices:

``` r

hs_plot_clinical(cube)
```

![Research panel in a two-by-two grid: RGB composite, fitted haemoglobin
fraction map, near-infrared band ratio map and haemoglobin-band ratio
map of the synthetic scene, each with rows and columns as axes and its
own colour
bar.](biomedical-indices_files/figure-html/unnamed-chunk-7-1.png)
