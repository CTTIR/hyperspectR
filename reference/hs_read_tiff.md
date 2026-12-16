# Read a Multi-Channel TIFF File

Reads a multi-band TIFF file as a hyperspectral cube. Requires the
`terra` package for TIFF reading.

## Usage

``` r
hs_read_tiff(
  path,
  wavelengths,
  fwhm = NULL,
  verbose = TRUE,
  quantity = "unknown",
  gain = NULL,
  offset = 0
)
```

## Arguments

- path:

  Path to multi-channel TIFF file.

- wavelengths:

  Numeric vector of wavelengths (required for TIFF files as they lack
  spectral metadata).

- fwhm:

  Numeric vector of FWHM values. Default `NULL`.

- verbose:

  Logical. Print progress messages. Default `TRUE`.

- quantity:

  Explicit TIFF quantity, independent of the wavelength declaration.

- gain, offset:

  Linear conversion parameters applied by
  [`hs_physical()`](https://cttir.github.io/hyperspectR/reference/hs_physical.md).

## Value

An [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
object.

## Examples

``` r
# \donttest{
if (requireNamespace("terra", quietly = TRUE)) {
  cube <- hs_example_cube()
  path <- file.path(tempdir(), "example_cube.tif")
  hs_write_tiff(cube, path, verbose = FALSE)
  back <- hs_read_tiff(path, wavelengths = cube$wavelengths, verbose = FALSE)
  dim(back)
}
#> [1] 30 30 61
# }
```
