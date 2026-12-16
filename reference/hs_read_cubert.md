# Read a Cubert .cu3s Session File

Reads Cubert session files using the `cuvis.r` package, an R wrapper for
the Cubert CUVIS C SDK (see <https://github.com/CTTIR/cuvis.r>).

## Usage

``` r
hs_read_cubert(
  path,
  index = 1L,
  mode = c("stored", "reflectance", "spectral_radiance", "dark_subtract", "raw"),
  settings_dir = NULL,
  verbose = TRUE,
  slot = NULL,
  rows = NULL,
  cols = NULL,
  bands = NULL
)
```

## Arguments

- path:

  Path to `.cu3s` Cubert session file.

- index:

  Integer. Measurement index within session (1-based). Default `1`. Must
  be a finite positive whole number within the session's measurements;
  fractional indices are rejected before SDK initialization.

- mode:

  Character. Use `"stored"` (default) or explicitly reprocess to
  `"reflectance"`, `"spectral_radiance"`, `"dark_subtract"`, `"raw"`.

- settings_dir:

  Character or `NULL`. Path to the CUVIS settings directory (e.g.,
  `"C:/ProgramData/cuvis"`). If `NULL` (default), uses the
  `CUVIS_SETTINGS` environment variable or a temporary directory.

- verbose:

  Logical. Print progress messages. Default `TRUE`.

- slot:

  One-based physical slot. Supply either slot or the compressed index.

- rows, cols, bands:

  Optional one-based native selections. Bands must be unique.

## Value

An [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
with provenance, original mode codes and quality fields. Stored reads
never trigger processing. Use
[`hs_physical()`](https://cttir.github.io/hyperspectR/reference/hs_physical.md)
for strict checks.

## Details

The processing context automatically loads dark/white references
embedded in the session file, so separate reference files are typically
not needed.

Cubert reflectance values are stored as uint16 scaled by 10000 (i.e.
10000 = 100% reflectance). This function automatically converts to
fractional reflectance without clipping when the effective mode is
reflectance.

## Examples

``` r
# \donttest{
# Requires the cuvis.r package, the proprietary Cubert CUVIS SDK and the
# vendor sample data; does nothing where any of them is missing.
if (requireNamespace("cuvis.r", quietly = TRUE) &&
    cuvis.r::cuvis_available() &&
    !is.null(cuvis.r::cuvis_sample_data("test_mesu.cu3s"))) {
  cube <- hs_read_cubert(cuvis.r::cuvis_sample_data("test_mesu.cu3s"))
  dim(cube)
}
# }
```
