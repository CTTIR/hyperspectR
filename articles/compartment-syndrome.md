# Synthetic Regional Spectral Comparison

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

## Scope

The regional comparison is based on a synthetic image. The package has
not been validated to diagnose compartment syndrome, detect ischaemia,
or replace clinical assessment. No clinical threshold is defined by
these simulated outputs.

## Simulating a Demonstration Scene

The region parameters vary synthetic spectral shapes. Their assigned
values are simulation inputs, not established tissue oxygenation ground
truth.

``` r

cube <- hs_simulate_cube(rows = 50, cols = 50, n_regions = 4,
                          sto2_range = c(0.15, 0.9), seed = 123)
```

## Tissue Oxygenation Mapping

``` r

sto2 <- hs_sto2(cube)
hs_plot_index(sto2, title = "Research Hb fraction (%)", palette = "sto2")
```

![Map of the fitted haemoglobin fraction in percent for a synthetic 50
by 50 pixel scene with four regions on a blue-to-red
scale.](compartment-syndrome_files/figure-html/unnamed-chunk-3-1.png)

The fitted fractions may disagree with simulation parameters because the
simulator and reference inversion use different models.

## Perfusion Assessment

``` r

npi <- hs_npi(cube)
hs_plot_index(npi, title = "NIR ratio (dimensionless)", palette = "perfusion")
```

![Map of the dimensionless near-infrared band ratio of the synthetic
scene on a viridis
scale.](compartment-syndrome_files/figure-html/unnamed-chunk-4-1.png)

## Research Panel Overview

``` r

hs_plot_clinical(cube, indices = c("sto2", "npi", "thi"))
```

![Research panel in a two-by-two grid: RGB composite, fitted haemoglobin
fraction map, near-infrared band ratio map and haemoglobin-band ratio
map of the synthetic scene, each with rows and columns as axes and its
own colour
bar.](compartment-syndrome_files/figure-html/unnamed-chunk-5-1.png)

## Compare two regions chosen by position

``` r

roi_lower <- hs_roi_rect(cube, x_range = c(30, 50), y_range = c(30, 50))
roi_upper <- hs_roi_rect(cube, x_range = c(1, 20), y_range = c(1, 20))

stats_lower <- hs_roi_stats(cube, roi_lower)
stats_upper <- hs_roi_stats(cube, roi_upper)

library(ggplot2)
ggplot() +
  geom_line(data = stats_upper,
            aes(x = wavelength, y = mean, color = "Upper"), linewidth = 0.8) +
  geom_line(data = stats_lower,
            aes(x = wavelength, y = mean, color = "Lower"), linewidth = 0.8) +
  scale_color_manual(values = c(Upper = "#2E86AB", Lower = "#E41A1C")) +
  labs(x = "Wavelength (nm)", y = "Reflectance",
       title = "Spectral Comparison: Upper and Lower Regions", color = "") +
  theme_hsi()
```

![Line plot comparing the mean reflectance spectra of two regions of
interest, labelled upper and lower, from 430 to 910 nm; the spectra
differ mainly below 600
nm.](compartment-syndrome_files/figure-html/unnamed-chunk-6-1.png)

This plot describes within-image spectral variation. Pixel SD is not a
confidence interval for a population effect. For repeated measurements,
define subjects as independent groups and use
[`hs_group_summary()`](https://cttir.github.io/hyperspectR/reference/hs_group_summary.md)
on prespecified ROI summaries.

## Test sensitivity to repeated observations

The next example deliberately repeats the first simulated subject more
often. Define one paired difference per subject before summarising
across subjects. The numbers are constructed for this check and have no
clinical meaning.

``` r

delta <- c(.12, -.03, .02, -.04, .01, -.02, .04, -.01)
records <- data.frame(subject_id = rep(1:8, c(10, rep(2, 7))))
records$value <- delta[records$subject_id]
groups <- hs_group_summary(records, bootstrap = 500, seed = 41)
if (groups$n_groups != 8 || abs(groups$estimate - mean(delta)) > 1e-12) {
  cli::cli_abort("Repeated observations changed the group estimand.")
}
estimates <- data.frame(weighting = c("Each subject", "Each row"),
                        estimate = c(groups$estimate, mean(records$value)))
ggplot(data.frame(subject = 1:8, delta), aes(subject, delta)) +
  geom_hline(data = estimates, aes(yintercept = estimate, colour = weighting),
             linewidth = .9) +
  geom_point(size = 2.8, colour = "#173451") +
  scale_colour_manual(values = c("Each subject" = "#00796B", "Each row" = "#C35314")) +
  scale_x_continuous(breaks = 1:8) +
  labs(x = "Synthetic subject", y = "Paired contrast", colour = "Weighting") +
  theme_hsi()
```

![Eight synthetic subject differences and two horizontal estimates.
Repeating the first subject shifts the row mean away from the
equal-subject
mean.](compartment-syndrome_files/figure-html/group-balance-1.png)

Equal subject weighting answers a question about subjects. With row
weighting, individuals contributing more records have a greater
influence on the result. In a real study, define the unit and pairing
before inspecting the measurements.
