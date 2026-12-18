# Changelog

## hyperspectR (development version)

- Estimate convex band weights from response curves alone with
  [`hs_response_weights()`](https://cttir.github.io/hyperspectR/reference/hs_response_weights.md).
  Use
  [`hs_response_protocol()`](https://cttir.github.io/hyperspectR/reference/hs_response_protocol.md)
  and
  [`hs_response_audit()`](https://cttir.github.io/hyperspectR/reference/hs_response_protocol.md)
  to check two plans against a reserved panel with correlated reference
  uncertainty and explicit bias limits.

- Match predeclared response curves after panel calibration with
  [`hs_response_plan()`](https://cttir.github.io/hyperspectR/reference/hs_response_plan.md)
  and
  [`hs_response_apply()`](https://cttir.github.io/hyperspectR/reference/hs_response_plan.md).
  Check weighted support, response mismatch and uncertainty before
  comparing instruments.

- Raw reference calibration rejects provisional wavelengths and
  propagates excluded bands. Explicit TIVITA Absorbance exports retain a
  distinct domain to prevent assuming an undocumented logarithm base.

- TIFF import preserves stored scanline order on ungeoreferenced images.
  Use `pages` to separate spectral planes from multi-channel previews.
  Reimport affected cubes and check alignment with masks before reuse.

- ENVI readers retain wavelengths and replace bands excluded by `bbl`
  with missing values. Malformed or repeated lists stop import. The
  built-in reader now seeks directly to the requested image window.

- Bare `SpecCube.dat` recordings no longer trigger binary log parsing or
  collect unpaired previews in pipeline provenance.

- The Cubert and oxygenation guides check band availability after
  smoothing and omit the near-infrared ratio when the 910 nm endpoint is
  lost.

- [`hs_reference_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_reference_calibrate.md)
  computes fractional reflectance and standard uncertainty from
  verified, matched raw captures.
  [`hs_reference_validate()`](https://cttir.github.io/hyperspectR/reference/hs_reference_calibrate.md)
  checks result integrity against a retained digest. Legacy calibration
  helpers now reject processed cubes and vendor data requiring evidence.
  A calibration flag alone no longer qualifies a TIVITA scale.

- Use stored Cubert cubes by default. Pass `mode = "reflectance"` for
  deliberate SDK processing. Pass `slot` for original session positions
  or `index` for the compressed enumeration. These imports require
  cuvis.r with `cuvis_read_slot()` or tivis.r with
  `tivis_read_window()`.

- Keep raw quality codes separate from masks and frame warnings. TIVITA
  axes without supporting profiles are nominal. Record the layout,
  quantity, scale and wavelength evidence with `tivis_profile()`.

- [`hs_physical()`](https://cttir.github.io/hyperspectR/reference/hs_physical.md)
  checks quantity, calibration encoding and quality policy.
  [`hs_support()`](https://cttir.github.io/hyperspectR/reference/hs_support.md)
  reports achievable band centres. Quantitative uses of flagged frames
  require deliberate `policy = "exploratory"` opt-in.

- [`hs_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_calibrate.md)
  keeps tails by default.
  [`hs_absorbance()`](https://cttir.github.io/hyperspectR/reference/hs_absorbance.md)
  marks nonpositive reflectance missing unless an explicit floor is
  supplied.

- Recompute older batch records. New records validate manifest domains
  and avoid reusing explicitly reprocessed SDK results.

## hyperspectR 0.3.0

### CRAN preparation

- Documentation uses British English (`Language: en-GB`); code
  identifiers, argument names and plot labels are unchanged.
- `CITATION.cff` and `.zenodo.json` name the author as R. Heller and use
  the package title of `citation("hyperspectR")`.
- Added runnable examples to
  [`hs_band_ratio()`](https://cttir.github.io/hyperspectR/reference/hs_band_ratio.md),
  [`hs_batch()`](https://cttir.github.io/hyperspectR/reference/hs_batch.md),
  [`hs_group_summary()`](https://cttir.github.io/hyperspectR/reference/hs_group_summary.md),
  [`hs_grouped_evaluate()`](https://cttir.github.io/hyperspectR/reference/hs_grouped_evaluate.md),
  [`hs_predict()`](https://cttir.github.io/hyperspectR/reference/hs_predict.md),
  [`hs_process()`](https://cttir.github.io/hyperspectR/reference/hs_process.md),
  [`hs_recipe()`](https://cttir.github.io/hyperspectR/reference/hs_recipe.md)
  and
  [`hs_transform()`](https://cttir.github.io/hyperspectR/reference/hs_transform.md),
  and replaced commented-out examples of the TIFF, TIVITA and Cubert
  readers and writers with code that runs whenever the optional backend
  is installed.
- Expanded acronyms in the Description, declared `Language: en-US`, and
  documented the copyright of the bundled haemoglobin reference spectra
  in `inst/COPYRIGHTS`.
- Updated the maintainer e-mail address to <raban.heller@uni-ulm.de>.
- Includes all changes of the 0.2.0.9000 and 0.2.0.9001 development
  candidates listed below.

### New features

- [`summary()`](https://rdrr.io/r/base/summary.html) of a cube and the
  results of
  [`hs_pca()`](https://cttir.github.io/hyperspectR/reference/hs_pca.md),
  [`hs_mnf()`](https://cttir.github.io/hyperspectR/reference/hs_mnf.md),
  [`hs_umap()`](https://cttir.github.io/hyperspectR/reference/hs_umap.md),
  [`hs_unmix_nnls()`](https://cttir.github.io/hyperspectR/reference/hs_unmix_nnls.md),
  [`hs_beer_lambert()`](https://cttir.github.io/hyperspectR/reference/hs_beer_lambert.md),
  [`hs_sam()`](https://cttir.github.io/hyperspectR/reference/hs_sam.md),
  [`hs_classify_svm()`](https://cttir.github.io/hyperspectR/reference/hs_classify_svm.md),
  [`hs_classify_rf()`](https://cttir.github.io/hyperspectR/reference/hs_classify_rf.md),
  [`hs_roi_rect()`](https://cttir.github.io/hyperspectR/reference/hs_roi_rect.md),
  [`hs_roi_polygon()`](https://cttir.github.io/hyperspectR/reference/hs_roi_polygon.md)
  and
  [`hs_recipe()`](https://cttir.github.io/hyperspectR/reference/hs_recipe.md)
  now print a compact overview instead of every score map, residual cube
  and fitted model. The objects themselves are unchanged lists.

### Bug fixes

- [`hs_plot_clinical()`](https://cttir.github.io/hyperspectR/reference/hs_plot_clinical.md)
  arranged four panels in one row by default, so panel titles overlapped
  on a default 7 inch device. The automatic layout (`ncol = NULL`) is
  now a near-square grid; pass `ncol = 4` for the former single row.
  `ncol` is validated.
- [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) (wide
  format), [`summary()`](https://rdrr.io/r/base/summary.html),
  [`hs_endmembers()`](https://cttir.github.io/hyperspectR/reference/hs_endmembers.md)
  and
  [`hs_write_tiff()`](https://cttir.github.io/hyperspectR/reference/hs_write_tiff.md)
  gave two bands the same name on wavelength grids finer than 1 nm (for
  example `band_500` twice). Such grids now use the full wavelength;
  names on whole-nm grids are unchanged.
- [`hs_plot_spectra()`](https://cttir.github.io/hyperspectR/reference/hs_plot_spectra.md)
  rejects a `pixels` value other than `"mean"`, `"random"` or a data
  frame with an informative error, and validates `show_sd`.
  [`hs_plot_image()`](https://cttir.github.io/hyperspectR/reference/hs_plot_image.md)
  validates `band` before using it, and
  [`hs_plot_index()`](https://cttir.github.io/hyperspectR/reference/hs_plot_index.md)
  rejects character and empty matrices and a `range` that is not two
  numbers or is infinite with an informative error. Logical matrices,
  reversed ranges and `NA` limits (taken from the data) keep working as
  before.
- The
  [`hs_twi()`](https://cttir.github.io/hyperspectR/reference/hs_twi.md)
  warning for missing bands now names the requested band ranges instead
  of a fixed 980 nm requirement that did not match the defaults.

### Performance

- Reading a single band no longer copies the whole cube.
  [`hs_roi_stats()`](https://cttir.github.io/hyperspectR/reference/hs_roi_stats.md)
  reshapes the cube once instead of twice per band, and
  [`hs_roi_polygon()`](https://cttir.github.io/hyperspectR/reference/hs_roi_polygon.md),
  [`hs_sam()`](https://cttir.github.io/hyperspectR/reference/hs_sam.md)
  and
  [`hs_simulate_cube()`](https://cttir.github.io/hyperspectR/reference/hs_simulate_cube.md)
  no longer loop over pixels. Results are identical to the previous
  implementations.

### Visualization

- [`hs_plot_spectra()`](https://cttir.github.io/hyperspectR/reference/hs_plot_spectra.md)
  labels the value axis with a readable processing mode (“Reflectance”
  instead of “reflectance”) and draws selected pixels in the
  colour-blind-safe Okabe-Ito palette, with the legend in the order the
  pixels were supplied.
- Figures in the reference examples of the website keep their colours in
  dark mode, and all vignette figures carry alternative text.
- The explorer app renders its plots at 96 dpi, so titles, axis labels
  and legends are no longer smaller than the surrounding controls.

### Documentation

- [`hs_smooth()`](https://cttir.github.io/hyperspectR/reference/hs_smooth.md),
  [`hs_snv()`](https://cttir.github.io/hyperspectR/reference/hs_snv.md),
  [`hs_msc()`](https://cttir.github.io/hyperspectR/reference/hs_msc.md),
  [`hs_mnf()`](https://cttir.github.io/hyperspectR/reference/hs_mnf.md),
  [`hs_umap()`](https://cttir.github.io/hyperspectR/reference/hs_umap.md),
  [`hs_sam()`](https://cttir.github.io/hyperspectR/reference/hs_sam.md),
  [`hs_unmix_nnls()`](https://cttir.github.io/hyperspectR/reference/hs_unmix_nnls.md)
  and
  [`hs_continuum_removal()`](https://cttir.github.io/hyperspectR/reference/hs_continuum_removal.md)
  cite their primary sources.
- The README lists the TIVITA reader and a GitHub installation command,
  the getting-started vignette cites the current version, and package
  URLs use the `CTTIR` organization spelling.

## hyperspectR 0.2.0.9001 (development candidate, not released)

- Retry UMAP’s identified older-R PCA dependency failure with base SVD
  while preserving embedding settings and propagating unrelated errors.
  Compare canonical filesystem paths in the cross-platform TIVITA resume
  regression.
- Preserve cube quality metadata through band selection and spatial
  subsets; reject ambiguous fields and malformed coordinate vectors.
  Resampling retains source-grid quality flags separately from
  current-grid data.
- Validate ENVI metadata and missing values, preserve int32 input,
  reject lossy float32 overflow, and stage TIFF exports before replacing
  existing files. TIFF output explicitly uses float64. Cubert
  measurement indices must be whole.
- Preserve calibration invalidity, avoid integer subtraction overflow,
  stabilize spectral angles, and validate derivative orders before
  conversion.
- Check ordered preprocessing when reusing fitted models; validate batch
  output schemas and checksums before resuming. See MIGRATION.md for
  saved-model and batch-output changes.
- Align explorer image/spectra downloads with the displayed selection,
  support unknown wavelengths as band indices, and restore launcher
  state on exit.
- Preserve scientific coverage warnings, anchor wavelength colours to
  physical wavelengths, and correct image scaling for small and large
  finite ranges.
- Require viridisLite \>= 0.4.0 for the documented palettes, repair
  standalone first-use instructions, and align citation metadata with
  the development state.

## hyperspectR 0.2.0.9000

- Standardize the named v5 package logo across README, documentation
  pages and available application headers, with matching light and dark
  artwork.

- Corrected cube dimensions, masks, wavelength/FWHM alignment, spatial
  plotting, TIFF/ENVI pixel order, truncated ENVI input and unsupported
  integer exports.

- SG smoothing now returns full-window centre bands consistently across
  explicit backends; derivatives use wavelength units. Calibration
  validates reference compatibility and bad-pixel repair uses immutable
  valid neighbours.

- Replaced generated haemoglobin fitting references with a pinned
  tabulated source. Beer-Lambert fitting requires an explicit domain and
  separates coefficients from concentrations requiring optical
  pathlength. Default StO2 is a research model fraction. The former
  ratio method errors; relative indices are unscaled.

- Added equality-constrained nonnegative unmixing with convergence
  diagnostics, optional residual storage and chunk equivalence. PCA/MNF
  respect masks and rank limits and expose reusable transforms.

- Repaired explorer initialization, stale results, paired uploads, TIFF
  metadata entry and complete archive downloads; added cancellable
  background computations.

- Added processing recipes, resumable manifest analysis, reusable
  classifier prediction, group-separated evaluation and group-level
  uncertainty summaries.

- Expanded exact-value regressions, browser and minimal-dependency
  validation, reference sensitivity reports, and performance
  measurements. Clinical claims remain outside the evidence supplied by
  synthetic tests. See MIGRATION.md for breaking changes.

## hyperspectR 0.1.0

### Initial release

#### Data I/O

- [`hs_read_envi()`](https://cttir.github.io/hyperspectR/reference/hs_read_envi.md):
  Read ENVI .hdr + binary hyperspectral cubes (BSQ/BIL/BIP).
- [`hs_read_tiff()`](https://cttir.github.io/hyperspectR/reference/hs_read_tiff.md):
  Read multi-channel TIFF files.
- [`hs_read_cubert()`](https://cttir.github.io/hyperspectR/reference/hs_read_cubert.md):
  Read Cubert .cu3s session files via Python bridge (optional).
- [`hs_read_cube()`](https://cttir.github.io/hyperspectR/reference/hs_read_cube.md):
  Auto-detect format and dispatch to correct reader.
- [`hs_write_envi()`](https://cttir.github.io/hyperspectR/reference/hs_write_envi.md),
  [`hs_write_tiff()`](https://cttir.github.io/hyperspectR/reference/hs_write_tiff.md),
  [`hs_export_png()`](https://cttir.github.io/hyperspectR/reference/hs_export_png.md):
  Export functions.

#### Calibration

- [`hs_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_calibrate.md):
  Full calibration workflow (dark + white reference).
- [`hs_fix_bad_pixels()`](https://cttir.github.io/hyperspectR/reference/hs_fix_bad_pixels.md):
  Statistical bad pixel detection and interpolation.

#### Preprocessing

- [`hs_smooth()`](https://cttir.github.io/hyperspectR/reference/hs_smooth.md):
  Savitzky-Golay smoothing and derivatives.
- [`hs_snv()`](https://cttir.github.io/hyperspectR/reference/hs_snv.md):
  Standard Normal Variate correction.
- [`hs_msc()`](https://cttir.github.io/hyperspectR/reference/hs_msc.md):
  Multiplicative Scatter Correction.
- [`hs_absorbance()`](https://cttir.github.io/hyperspectR/reference/hs_absorbance.md):
  Reflectance to absorbance conversion.
- [`hs_continuum_removal()`](https://cttir.github.io/hyperspectR/reference/hs_continuum_removal.md),
  [`hs_resample()`](https://cttir.github.io/hyperspectR/reference/hs_resample.md).

#### Biomedical Indices

- [`hs_sto2()`](https://cttir.github.io/hyperspectR/reference/hs_sto2.md):
  Tissue oxygen saturation (500-815 nm).
- [`hs_npi()`](https://cttir.github.io/hyperspectR/reference/hs_npi.md):
  Near-infrared perfusion index (655-910 nm).
- [`hs_thi()`](https://cttir.github.io/hyperspectR/reference/hs_thi.md):
  Tissue haemoglobin index (530-825 nm).
- [`hs_twi()`](https://cttir.github.io/hyperspectR/reference/hs_twi.md):
  Tissue water index (adapted for Cubert range).
- [`hs_ndi()`](https://cttir.github.io/hyperspectR/reference/hs_ndi.md):
  Generic normalized difference index.
- [`hs_clinical_indices()`](https://cttir.github.io/hyperspectR/reference/hs_clinical_indices.md):
  Compute all available indices.

#### Analysis

- [`hs_pca()`](https://cttir.github.io/hyperspectR/reference/hs_pca.md),
  [`hs_mnf()`](https://cttir.github.io/hyperspectR/reference/hs_mnf.md):
  Dimensionality reduction.
- [`hs_umap()`](https://cttir.github.io/hyperspectR/reference/hs_umap.md):
  UMAP spectral embedding (optional, requires uwot).
- [`hs_sam()`](https://cttir.github.io/hyperspectR/reference/hs_sam.md):
  Spectral Angle Mapper classification.
- [`hs_classify_svm()`](https://cttir.github.io/hyperspectR/reference/hs_classify_svm.md),
  [`hs_classify_rf()`](https://cttir.github.io/hyperspectR/reference/hs_classify_rf.md):
  Machine learning classification.
- [`hs_unmix_nnls()`](https://cttir.github.io/hyperspectR/reference/hs_unmix_nnls.md):
  Linear spectral unmixing via NNLS.
- [`hs_beer_lambert()`](https://cttir.github.io/hyperspectR/reference/hs_beer_lambert.md):
  Chromophore concentration fitting.

#### Visualization

- [`autoplot.hsi_cube()`](https://cttir.github.io/hyperspectR/reference/autoplot.hsi_cube.md):
  Plot RGB, single band, or spectra.
- [`hs_plot_clinical()`](https://cttir.github.io/hyperspectR/reference/hs_plot_clinical.md):
  TIVITA-style clinical panel display.
- [`hs_plot_index()`](https://cttir.github.io/hyperspectR/reference/hs_plot_index.md):
  Pseudocolor index map with clinical palette.
- [`hs_plot_spectra()`](https://cttir.github.io/hyperspectR/reference/hs_plot_spectra.md):
  Spectral profile plots with mean +/- SD.
- [`scale_color_wavelength()`](https://cttir.github.io/hyperspectR/reference/scale_color_wavelength.md),
  [`theme_hsi()`](https://cttir.github.io/hyperspectR/reference/theme_hsi.md).

#### Shiny Application

- [`hs_run_app()`](https://cttir.github.io/hyperspectR/reference/hs_run_app.md):
  Interactive 6-tab HSI explorer.

#### Data

- [`hs_example_cube()`](https://cttir.github.io/hyperspectR/reference/hs_example_cube.md):
  Synthetic 30x30 tissue cube (430-910 nm, 61 bands).
- [`hs_simulate_cube()`](https://cttir.github.io/hyperspectR/reference/hs_simulate_cube.md):
  Configurable synthetic cube generator.
- [`hs_chromophore_data()`](https://cttir.github.io/hyperspectR/reference/hs_chromophore_data.md):
  Published HbO2/Hb extinction coefficients.
