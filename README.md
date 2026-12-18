# hyperspectR <picture class="cttir-readme-logo"><source class="cttir-logo-dark-source" media="(prefers-color-scheme: dark)" srcset="man/figures/logo-with-name-dark.png" /><img src="man/figures/logo-with-name.png" align="right" alt="hyperspectR logo" width="120" height="139" /></picture>

<!-- badges: start -->
[![R-CMD-check](https://github.com/CTTIR/hyperspectR/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/CTTIR/hyperspectR/actions/workflows/R-CMD-check.yaml)
[![pkgdown](https://github.com/CTTIR/hyperspectR/actions/workflows/pkgdown.yaml/badge.svg)](https://cttir.github.io/hyperspectR/)
[![Codecov test coverage](https://codecov.io/gh/CTTIR/hyperspectR/branch/main/graph/badge.svg)](https://app.codecov.io/gh/CTTIR/hyperspectR?branch=main)
[![License: MIT](https://img.shields.io/badge/license-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Lifecycle: experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)
<!-- badges: end -->

Zenodo DOI reserved for the release: `10.5281/zenodo.21889940` (not yet published).

[CTTIR](https://cttir.github.io/website/) · [Hyperspectral imaging](https://cttir.github.io/website/projects/hsi-tissue-characterization/) · [hyperloom](https://github.com/CTTIR/hyperloom)

**hyperspectR** provides R workflows for hyperspectral research: file import,
calibration, spectral processing, model fitting, inspection and reproducible
exports. Version **0.3.0** produces research outputs;
camera-specific and clinical accuracy require independent validation.

## Installation

Requires R >= 4.1.0 and the required packages in `DESCRIPTION`, including
viridisLite >= 0.4.0. From GitHub:

```r
# install.packages("pak")
pak::pak("CTTIR/hyperspectR")
```

From a local source checkout:
 
```sh
Rscript -e 'install.packages("remotes", repos = "https://cloud.r-project.org")'
Rscript -e 'remotes::install_local(".", dependencies = NA, upgrade = "never", build_vignettes = FALSE)'
```

These commands install required dependencies without updating unrelated packages.
Update a dependency explicitly if an installed version is below its declared
minimum. A source installation of compiled dependencies requires the platform's
R development toolchain. Building articles additionally requires knitr,
rmarkdown and Pandoc. Optional readers and analysis backends are checked when
their functions are called.

## Quickstart

```r
library(hyperspectR)

# Load example cube (synthetic 30x30 tissue scene, 61 bands, 430-910 nm)
cube <- hs_example_cube()
print(cube)

# Plot RGB composite
rgb <- ggplot2::autoplot(cube, type = "rgb")
rgb
ggplot2::ggsave("example-rgb.png", rgb, width = 7, height = 6)

# Fit the research hemoglobin fraction under the stated model
sto2 <- hs_sto2(cube)
hs_plot_index(sto2, title = "Fitted Hb fraction (%)", palette = "sto2")

# Research panel display; these are not vendor clinical indices
hs_plot_clinical(cube)
```

### Explore the cube in Shiny

Run the Explorer locally with a synthetic 30 × 30 scene. The **Viewer**
starts on a single wavelength. Switch to **RGB Composite** or open
**Spectra** to compare the mean curve with selected pixels.

```r
install.packages(c("shiny", "bslib", "callr"))
hyperspectR::hs_run_app()
```

Supply an existing cube with `hyperspectR::hs_run_app(cube)`. The
`max_upload_mb` argument sets the upload limit in MiB. Allow memory for
both the current cube and background workers.

## Guides

[Browse the illustrated guides](https://cttir.github.io/hyperspectR/articles/index.html)
for worked checks of TIVITA band identities, Cubert reference uncertainty,
response width, model residuals and repeated observations.

| Guide | What you will learn |
|---|---|
| [Explore a cube](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/hyperspectR.Rmd) | Inspect wavelengths, plot a mean spectrum and launch the Explorer. |
| [Cubert and ENVI](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/cubert-workflow.Rmd) | Read an ENVI pair, check calibration inputs and save a processed cube. |
| [Research indices](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/biomedical-indices.Rmd) | Interpret haemoglobin fits, band ratios and their limitations. |
| [Simulated surgical field](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/intraop-oxygenation.Rmd) | Compare regions, fit chromophores and inspect principal components. |
| [Simulated tissue contrast](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/compartment-syndrome.Rmd) | Compare two regions on a controlled synthetic scene. |
| [Recorded sequences](https://github.com/CTTIR/hypervideoR/blob/main/vignettes/hypervideoR.Rmd) | Inspect original slots, missing frames and quality masks before analysis. |

## Features

- **I/O**: Read ENVI, multi-channel TIFF, Cubert .cu3s and TIVITA `*_SpecCube.dat` files; write ENVI, TIFF and PNG
- **Calibration**: Dark correction, white reference normalization, bad pixel repair
- **Preprocessing**: Savitzky-Golay smoothing, SNV, MSC, spectral derivatives
- **Research indices**: fitted haemoglobin fraction, dimensionless band ratios and normalized differences
- **Analysis**: PCA, MNF, SAM classification, SVM/RF pixel classification, Beer-Lambert unmixing
- **Visualization**: ggplot2-based spectral plots, research panel displays, interactive Shiny app
- **Research scope**: Spectral measurements and model sensitivity; the supplied
  examples do not establish tissue oxygen saturation or diagnostic performance

## Comparing calibrated instruments

[Match calibrated bands across instruments](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/hyperspectR.Rmd#match-calibrated-bands-across-instruments)
with a shared response definition. Use `hs_response_weights()` to choose
nonnegative mixtures from the response curves alone. Inspect the optimization
gap and residual shape. `hs_response_plan()` verifies measured
response files, coverage and a prespecified shape tolerance. Apply the plan
to a checked `hs_reference_calibrate()` result using `hs_response_apply()`.
Retain missing support, original quality records and uncertainty bounds
when comparing devices. Reserve independent standards with
`hs_response_protocol()` and check every band and standard with
`hs_response_audit()`. The [worked example](https://github.com/CTTIR/hyperspectR/blob/main/vignettes/hyperspectR.Rmd#challenge-the-plans-with-independent-spectra)
shows how a flat panel can hide disagreement. A separate paired camera
experiment is still required.

## Corrected research semantics

The development version changes numerical behaviour from 0.1.0. `hs_sto2()` now
fits tabulated haemoglobin reference spectra; `method = "ratio"` raises a migration
error. `hs_band_ratio()` and the legacy NPI/THI/TWI functions return dimensionless,
unscaled ratios. They are not vendor clinical indices or calibrated physiological
measurements. The simulator is a software demonstration, not validation data.

`hs_beer_lambert()` requires a declared reflectance/absorbance domain. It returns
`coefficients` in mol/L * cm; `concentrations` is available only with a supplied
`pathlength_cm`. Sensor response and tissue scattering require separate evaluation.

See the repository's [migration details](https://github.com/CTTIR/hyperspectR/blob/main/MIGRATION.md).

## Reproducible processing

```r
recipe <- hs_recipe(list(list(method = "smooth", args = list(window = 5))))
processed <- hs_process(hs_example_cube(), recipe)
# Use the saved recipe; MSC references, if present, are fitted only once.
new_data <- hs_process(hs_example_cube(), processed$recipe, learn = FALSE)
```

`hs_batch()` saves input checksums, recipes, results, implementation fingerprints
and environment versions, isolates failed recordings, and resumes matching work.
`hs_grouped_evaluate()` keeps subjects together across validation splits;
`hs_group_summary()` reports uncertainty using independent groups rather than pixels.

Device readers are covered by software fixtures and SDK mocks. Real camera,
phantom and independently labelled study validation remain separate evidence gates.

## Citation

To cite hyperspectR in publications, please use:

```bibtex
@Manual{,
  title = {hyperspectR: Hyperspectral Imaging Analysis for Biomedical Applications},
  author = {R. Heller and V. Forstmeier},
  year = {2026},
  note = {R package version 0.3.0},
  url = {https://github.com/CTTIR/hyperspectR},
}
```

Use the version actually analysed and retain its source revision. This version
has no confirmed published DOI.

## Licence

MIT; see [the full licence](https://github.com/CTTIR/hyperspectR/blob/main/LICENSE.md). The pinned haemoglobin reference data
retain their [upstream notice and provenance](https://github.com/CTTIR/hyperspectR/blob/main/inst/extdata/README-spectra.md).

## Use of LLM tools

Where applicable, LLM tools were used for narrowly defined, non-authorial tasks:
copyediting, prose refinement, Markdown/LaTeX formatting, boilerplate scaffolding
(such as CI configurations and build scripts), and code refactoring. Tools included
[Chat AI](https://kisski.gwdg.de/leistungen/2-02-llm-service/), the KISSKI
(GWDG) service, and self-hosted **Mistral Small (24B, Apache-2.0)** served through
a local **vLLM architecture** on an Ubuntu Linux workstation with Intel
processors and NVIDIA GPUs. Self-hosted use also includes models that were
further trained (fine-tuned) or weight-edited in-house for specific tasks.
All self-hosted models ran locally, with no data sent to third parties.

All scientific claims, methodological choices, analyses, interpretations and
conclusions remain the authors' own. Where applicable, LLM-generated material
must be reviewed and revised before inclusion, and references must be verified
against their DOI, arXiv ID or ISBN.

Local software setup: vLLM with Python/PyTorch, plus R and RStudio.  

## Branding  

Editable R sources and regeneration instructions are in
[tools/branding](https://github.com/CTTIR/hyperspectR/tree/main/tools/branding).
