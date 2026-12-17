# Read a Multi-Channel TIFF File

Reads a multi-band TIFF file as a hyperspectral cube. Requires the
`terra` package for TIFF reading. Rows follow stored scanline order even
when the file has no geotransform.

## Usage

``` r
hs_read_tiff(
  path,
  wavelengths,
  fwhm = NULL,
  verbose = TRUE,
  quantity = "unknown",
  gain = NULL,
  offset = 0,
  pages = NULL
)
```

## Arguments

- path:

  Path to multi-channel TIFF file.

- wavelengths:

  Verified wavelengths in nm, in the selected page or channel order.
  Private wavelength tags are not interpreted.

- fwhm:

  Numeric vector of FWHM values. Default `NULL`.

- verbose:

  Logical. Print progress messages. Default `TRUE`.

- quantity:

  Explicit TIFF quantity, independent of the wavelength declaration.

- gain, offset:

  Linear conversion parameters applied by
  [`hs_physical()`](https://cttir.github.io/hyperspectR/reference/hs_physical.md).

- pages:

  Optional distinct one-based TIFF directory numbers in band order. Each
  selected page must contain one channel on the same grid. For a
  verified RGB preview followed by 51 spectral pages, specify
  `pages = 2:52`. A single multi-channel image needs no page selector.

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
