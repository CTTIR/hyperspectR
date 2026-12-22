# Getting Started with hyperspectR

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

### Installation

``` r

# From a local source checkout, with R >= 4.1.0
install.packages("remotes", repos = "https://cloud.r-project.org")
remotes::install_local(".", dependencies = NA, upgrade = "never",
                       build_vignettes = FALSE)
```

### Loading the Package

``` r

library(hyperspectR)
#> hyperspectR v0.3.0 - Hyperspectral Imaging Analysis for Biomedical Applications
```

### Creating and Inspecting a Cube

In hyperspectR, synthetic data can be generated for testing and
demonstration.
[`hs_example_cube()`](https://cttir.github.io/hyperspectR/reference/hs_example_cube.md)
creates a 30x30 pixel tissue scene with 61 spectral bands spanning
430-910 nm:

``` r

cube <- hs_example_cube()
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

Check the dimensions:

``` r

dim(cube)
#> [1] 30 30 61
```

The summary provides per-band statistics:

``` r

s <- summary(cube)
s$wavelength_range
#> [1] 430 910
s$data_range
#> [1] 0.01982067 0.73056093
```

### Verify the layout before analysis

Some TIFF files store a colour preview in the first directory. Check the
instrument export and directory list before supplying wavelengths. For
example, if directory 1 is RGB and directories 2 through 52 contain one
measured band each from 450 to 950 nm in 10 nm steps, use the page
numbers below. The reader rejects a selection that includes RGB.

``` r

oral <- hs_read_tiff("recording.tif", wavelengths = seq(450, 950, 10),
                     pages = 2:52)
stopifnot(identical(oral$metadata$tiff_pages, 2:52))
```

For a large ENVI image, read a small region first. The built-in reader
seeks to the requested rows and columns. For pixel-interleaved files it
reads all channels of the selected pixels before selecting bands. An
excluded band stays on the wavelength axis with missing values. Check
support before selecting a pair for an index.

``` r

window <- hs_read_envi("recording.hdr", extent = c(1881, 1931, 2675, 2745))
window$metadata$excluded_wavelengths
hs_support(window, c(750, 762, 774))
```

A supported wavelength establishes spectral coverage only. Check the
measurement units, sensor quality and calibration evidence separately.

### Subsetting

Subsets of a cube can be selected in the spatial and spectral dimensions
while retaining its class:

``` r

sub <- cube[1:15, 1:15, 1:30]
dim(sub)
#> [1] 15 15 30
```

### Keep source bands and sample support together

A TIVITA export can contain native values without an independently
established wavelength grid. This example mimics a three-band crop. The
constructor needs numeric coordinates for storage, so the metadata marks
the provisional axis as unknown. Three of the twelve samples at source
band 8 lack support. Their finite stored values must stay out of the
mean.

``` r

index <- c(2L, 8L, 13L)
small <- cube$data[1:3, 1:4, index]
ok <- array(TRUE, dim(small))
ok[, 1, 2] <- NA
scan <- hsi_cube(small, cube$wavelengths[index],
  metadata = list(wavelengths_known = FALSE, sample_valid = ok,
                  selection = list(bands = index)))
stats <- hs_roi_stats(scan, matrix(TRUE, 3, 4))
if (!all(is.na(stats$wavelength)) || !all(stats$n_pixels == c(12, 9, 12))) {
  cli::cli_abort("The source grid or sample counts changed.")
}
stats[, c("band", "n_pixels", "valid_fraction", "mean")]
#> # A tibble: 3 × 4
#>    band n_pixels valid_fraction   mean
#>   <int>    <int>          <dbl>  <dbl>
#> 1     2       12           1    0.0911
#> 2     8        9           0.75 0.458 
#> 3    13       12           1    0.450
ggplot2::ggplot(stats, ggplot2::aes(band, mean)) +
  ggplot2::geom_point(ggplot2::aes(size = n_pixels), colour = "#00796B") +
  ggplot2::scale_x_continuous(breaks = index) +
  ggplot2::scale_size_continuous(breaks = c(9, 12), range = c(3, 6)) +
  ggplot2::labs(x = "Source band", y = "Mean input value", size = "Samples") +
  theme_hsi()
```

![Three points at original band indices 2, 8 and 13 show means from 12,
9 and 12 supported samples
respectively.](hyperspectR_files/figure-html/support-by-band-1.png)

With a local recording, select bands in storage order through
[`hs_read_tivita()`](https://cttir.github.io/hyperspectR/reference/hs_read_tivita.md).
The optional reader’s bundled file exercises the same route without
requiring access to a recording.

``` r

window <- hs_read_tivita(tivis.r::tivis_example_file(), rows = 1:3,
                         cols = 1:4, bands = c(2, 4, 6))
dim(window)
window$metadata$selection
window$metadata$wavelength_evidence
```

Keep band-index plots until a supported axis is available. For Cubert
files, review stored and processed quality separately in the [Cubert
workflow](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/cubert-workflow.Rmd).

### Match calibrated bands across instruments

A narrow measurement at 600 nm and a weighted average around 600 nm can
differ even if the band labels match. Start from complete effective
spectral response curves, including illumination weighting where
relevant. This synthetic example uses a two-band instrument A and a
single broad channel on instrument B. Both plans target the same curve.
All identifiers, hashes and thresholds below are illustrative.

``` r

nm <- seq(500, 700, 50)
basis <- cbind(c(0, 1, .5, 0, 0), c(0, 0, .5, 1, 0))
mix <- matrix(c(.5, .5), 2)
goal <- basis %*% mix
mixture <- hs_response_weights(nm, c(550, 650), basis, 600, goal)
if (!all(mixture$covered) || mixture$relative_gap > 1e-10) {
  cli::cli_abort("Inspect coverage and convergence before registering the plan.")
}
plan_a <- hs_response_plan(nm, c(550, 650), basis, 600, goal, mixture$weights,
  "A", "lens-a", "bench", "common", strrep("a", 64),
  strrep("c", 64), max_tv = .01, response_std = .001)
plan_b <- hs_response_plan(nm, 600, goal, 600, goal, matrix(1),
  "B", "lens-b", "bench", "common", strrep("b", 64),
  strrep("c", 64), max_tv = .01, response_std = .002)
stopifnot(identical(plan_a$target_digest, plan_b$target_digest),
          plan_a$tv < 1e-12, plan_b$tv < 1e-12)
curves <- data.frame(wavelength = rep(nm, 3),
  response = c(plan_a$native, plan_a$target),
  band = rep(c("A 550", "A 650", "Common target"), each = length(nm)))
ggplot2::ggplot(curves, ggplot2::aes(wavelength, response, colour = band)) +
  ggplot2::geom_line(linewidth = .95) +
  ggplot2::scale_colour_manual(values = c("#00796B", "#5368A6", "#9E5212")) +
  ggplot2::labs(x = "Wavelength (nm)", y = "Normalized response (1/nm)",
                colour = NULL) +
  theme_hsi()
```

![Two triangular instrument responses overlap at 600 nm. Their equal
mixture forms a broad flat central
target.](hyperspectR_files/figure-html/response-comparison-1.png)

The optimizer uses the response curves alone. Its gap bounds the
suboptimality of the squared-error objective. Inspect the selected
contributors and their measurement quality separately. Total variation
measures the remaining difference in curve shape. If independent
evidence bounds the spectral range by 0.8, a TV of 0.01 bounds that
component of absolute bias by 0.008. Keep this bias bound separate from
random uncertainty. Choose weights and limits before observing
validation outcomes.

For the second pixel, support in the second native band is unknown. It
cannot contribute to the weighted estimate. No remaining weight is
increased to compensate for a missing measurement.

``` r

d <- c(1L, 2L, 2L)
capture <- function(counts, role, key) {
  id <- list(role = role, source_sha256 = strrep(key, 64), sensor_id = "A",
    grid_id = "grid", response_id = "lens-a", setup_id = "bench",
    integration_time_ms = 25, gain = 1, temperature_c = 20,
    linear = TRUE, verified = TRUE)
  support <- array(TRUE, d)
  if (role == "signal") support[1, 2, 2] <- NA
  hsi_cube(array(counts, d), c(550, 650), mask = matrix(TRUE, 1, 2),
    metadata = list(processing_mode = "raw", encoding = "linear",
      sample_valid = support, frame_flags = 0L, reference = id))
}
protocol <- list(id = "demo", evidence = "test design", panel_id = "panel",
  panel_evidence = "test certificate", independent = TRUE, min_span = 10,
  min_snr = 5, saturation = 255, max_uncertainty = .05,
  max_temperature_delta = 1)
u <- list(signal = array(1, d), dark = array(1, d), white = array(1, d),
          panel = c(.01, .01))
fit <- hs_reference_calibrate(capture(c(60, 60, 80, 80), "signal", "d"),
  capture(10, "dark", "e"), capture(110, "white", "f"),
  data.frame(wavelength = c(550, 650), reflectance = c(.8, .8)), u, protocol)
matched <- hs_response_apply(fit, plan_a, fit$digest, plan_a$digest)
hs_response_validate(matched, matched$digest, plan_b$target_digest)
stopifnot(abs(matched$cube$data[1] - .48) < 1e-12,
          is.na(matched$valid[2]), is.na(matched$cube$data[2]))
data.frame(pixel = 1:2, fractional = c(matched$cube$data),
           standard_uncertainty_bound = c(matched$std_upper))
#>   pixel fractional standard_uncertainty_bound
#> 1     1       0.48                 0.01262617
#> 2     2         NA                         NA
```

For measured work, supply `evidence = "measured"` and `records` with the
paths to the instrument and target tables documented in
[`?hs_response_plan`](https://cttir.github.io/hyperspectR/reference/hs_response_plan.md).
Check each table against the laboratory record. Keep independently
retained digests for every check. Compute the additional response
uncertainty over the intended range of specimens and conditions. The
upper bound allows for unknown correlations among bands. Matching a
common target establishes neither agreement on independent standards nor
clinical accuracy.

#### Challenge the plans with independent spectra

A flat panel can hide a shape error. Reserve a flat standard and two
opposite slopes. Check the two plans above alongside a deliberate
failure in which the first instrument gives excess weight to its shorter
band. The wider shape allowance applies exclusively to this negative
control. Compare every projected value with the same target and then
compare the instruments directly. All margins are illustrative
fractional units.

``` r

shifted <- hs_response_plan(nm, c(550, 650), basis, 600, goal,
  matrix(c(.65, .35)), "A", "lens-a", "bench", "common", strrep("a", 64),
  strrep("c", 64), max_tv = .15, response_std = .001)
register <- function(a) {
  hs_response_protocol(a, plan_b, a$digest, plan_b$digest,
    "synthetic-panel", c("Flat", "Rising", "Falling"),
    c(first = .02, second = .02, difference = .02), guard = 2)
}
exact <- register(plan_a)
stress <- register(shifted)
registrations <- c(exact$digest, stress$digest)
```

Archive each registration independently before retrieving the reserved
spectra. For this demonstration, build the spectra on a finer grid with
a standard uncertainty of 0.002 at each knot. The screen subtracts
response curves before propagating shared reference uncertainty. This
preserves the cancellation when two responses coincide. The uncertainty
in characterizing the devices still contributes.

``` r

knots <- seq(500, 700, 20)
panel <- cbind(Flat = rep(.4, 11), Rising = seq(.1, .8, length.out = 11),
               Falling = seq(.8, .1, length.out = 11))
u_panel <- 0 * panel + .002
ok <- hs_response_audit(exact, registrations[1], knots, panel, u_panel)
bad <- hs_response_audit(stress, registrations[2], knots, panel, u_panel)
if (!ok$all_inside || bad$all_inside || ok$qualified) {
  cli::cli_abort("The synthetic panel checks changed.")
}
z <- bad$results
z$radius <- bad$guard * z$std_upper
z$comparison <- factor(z$contrast, levels = c("first", "second", "difference"),
                       labels = c("A minus target", "B minus target", "B minus A"))
ggplot2::ggplot(z, ggplot2::aes(x = standard, y = bias, colour = inside)) +
  ggplot2::geom_hline(yintercept = 0, colour = "grey65") +
  ggplot2::geom_hline(yintercept = c(-.02, .02), linetype = "dashed") +
  ggplot2::geom_errorbar(ggplot2::aes(ymin = bias - radius, ymax = bias + radius),
                         width = .15) +
  ggplot2::geom_point(size = 2.8) +
  ggplot2::facet_wrap(~comparison) +
  ggplot2::scale_colour_manual(values = c("FALSE" = "#9E5212", "TRUE" = "#00796B")) +
  ggplot2::labs(x = NULL, y = "Signed bias (fraction)", colour = "Inside limits") +
  theme_hsi()
```

![Flat reference differences lie near zero. Rising and falling standards
reveal opposite biases in instrument A and the device contrast beyond
the two dashed
limits.](hyperspectR_files/figure-html/response-audit-1.png)

Each bar extends twice the upper bound on standard uncertainty. Its
width has no assigned confidence level. The shifted instrument passes on
the flat patch. The slopes expose biases of opposite sign that would
cancel in a mean. Every bar must fit strictly between the dashed lines.
These are model projections. Follow them with independent paired
acquisitions across days, preserving the original quality flags and
registration records. See
[`?hs_paired_assess`](https://cttir.github.io/hyperspectR/reference/hs_forward_response.md)
for the separate paired experiment.

### Visualization

#### RGB Composite

``` r

ggplot2::autoplot(cube, type = "rgb")
```

![RGB composite of the synthetic 30 by 30 pixel example cube built from
the bands nearest 640, 550 and 460 nm; rows run downwards and columns to
the right.](hyperspectR_files/figure-html/unnamed-chunk-7-1.png)

#### Single Band Image

``` r

hs_plot_image(cube, wavelength = 550)
```

![Pseudocolour image of the band nearest 550 nm in the example cube,
with a viridis colour bar for the reflectance
value.](hyperspectR_files/figure-html/unnamed-chunk-8-1.png)

#### Mean Spectrum

``` r

hs_plot_spectra(cube, pixels = "mean", show_sd = TRUE)
```

![Mean reflectance spectrum of the example cube from 430 to 910 nm with
a shaded band of one standard deviation; reflectance dips between 540
and 580 nm and rises towards the near
infrared.](hyperspectR_files/figure-html/unnamed-chunk-9-1.png)

### Computing Tissue Indices

The package provides a research haemoglobin fraction estimate and
dimensionless band ratios. These outputs are not validated clinical
measurements:

``` r

sto2 <- hs_sto2(cube)
hs_plot_index(sto2, title = "Fitted Hb fraction (%)", palette = "sto2")
```

![Map of the fitted oxygenated haemoglobin fraction in percent; the four
quadrants of the synthetic scene take four distinct levels on a
blue-to-red
scale.](hyperspectR_files/figure-html/unnamed-chunk-10-1.png)

#### Clinical Panel Display

``` r

hs_plot_clinical(cube, indices = c("sto2", "npi", "thi"))
```

![Research panel in a two-by-two grid: RGB composite, fitted haemoglobin
fraction map, near-infrared band ratio map and haemoglobin-band ratio
map of the synthetic scene, each with rows and columns as axes and its
own colour bar.](hyperspectR_files/figure-html/unnamed-chunk-11-1.png)

### Interactive Exploration

Open the **Viewer** with the same example cube. Install the optional
packages once, then start the app in an interactive R session.

``` r

install.packages(c("shiny", "bslib", "callr"))
hyperspectR::hs_run_app(cube)
```

Select **RGB Composite** to compare three measured channels. In
**Spectra**, choose **Click on Image**, select a pixel and export its
coordinates and spectral values as CSV. In **Export**, the PNG retains
the current view and the ENVI archive contains the full current cube
with provenance.

The Explorer displays one cube at a time. For a sequence, check the
original slots, timing and quality masks in the [recorded sequence
guide](https://github.com/CTTIR/hypervideoR/blob/main/vignettes/hypervideoR.Rmd)
before selecting a frame.

### Next Steps

- Read real data with
  [`hs_read_envi()`](https://cttir.github.io/hyperspectR/reference/hs_read_envi.md)
  or
  [`hs_read_cube()`](https://cttir.github.io/hyperspectR/reference/hs_read_cube.md)
- Preprocess with
  [`hs_smooth()`](https://cttir.github.io/hyperspectR/reference/hs_smooth.md),
  [`hs_snv()`](https://cttir.github.io/hyperspectR/reference/hs_snv.md),
  [`hs_msc()`](https://cttir.github.io/hyperspectR/reference/hs_msc.md)
- Perform PCA with
  [`hs_pca()`](https://cttir.github.io/hyperspectR/reference/hs_pca.md)
  or MNF with
  [`hs_mnf()`](https://cttir.github.io/hyperspectR/reference/hs_mnf.md)
- Classify with
  [`hs_sam()`](https://cttir.github.io/hyperspectR/reference/hs_sam.md)
  or fit chromophores with
  [`hs_beer_lambert()`](https://cttir.github.io/hyperspectR/reference/hs_beer_lambert.md)

## Citation

To cite hyperspectR in publications, please use:

``` bibtex
@Manual{,
  title = {hyperspectR: Hyperspectral Imaging Analysis for Biomedical Applications},
  author = {R. Heller and V. Forstmeier},
  year = {2026},
  note = {R package version 0.3.0},
  url = {https://github.com/CTTIR/hyperspectR},
}
```
