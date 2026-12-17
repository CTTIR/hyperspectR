# Getting Started with hyperspectR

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

hyperspectR provides synthetic data generators for testing and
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

You can subset cubes spatially and spectrally while preserving the
class:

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
