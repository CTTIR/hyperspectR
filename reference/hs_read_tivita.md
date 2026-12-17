# Read a TIVITA Suite Recording

Reads a Diaspective Vision TIVITA `*_SpecCube.dat` or `SpecCube.dat`
recording through the tivis.r package and returns it as an
[hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md).

## Usage

``` r
hs_read_tivita(
  path,
  bands = NULL,
  verbose = TRUE,
  profile = NULL,
  space = c("storage", "display"),
  rows = NULL,
  cols = NULL
)
```

## Arguments

- path:

  Path to a `*_SpecCube.dat` file.

- bands:

  Optional integer vector of band indices to read. `NULL` (default)
  reads all bands.

- verbose:

  Logical. Print progress messages. Default `TRUE`.

- profile:

  Optional declared profile from tivis.r.

- space:

  Native storage coordinates or explicitly registered display layout.

- rows, cols:

  Optional one-based spatial indices.

## Value

An [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
preserving native floats. A nominal axis without independent evidence is
labelled unknown for quantitative operations.

## Details

Unlike the Cubert reader, this needs no vendor SDK: the TIVITA container
is a plain binary format and tivis.r is pure R.

Acquisition metadata from the Suite's `*_meta.log` is attached to the
cube when present, along with the paths of the parameter images the
Suite exported beside the recording (RGB rendering, oxygenation, NIR
perfusion, THI, TWI). Those are vendor outputs for comparison, not
independent physiological ground truth or equivalents of this package's
research indices.

A logged Absorbance export is marked `vendor_absorbance`. Neither its
logarithm base nor its processing history is inferred. RawLinear is
labelled `raw` and still requires independent calibration evidence.

## See also

[`hs_read_cube()`](https://cttir.github.io/hyperspectR/reference/hs_read_cube.md)
for extension-based dispatch,
[`hs_read_cubert()`](https://cttir.github.io/hyperspectR/reference/hs_read_cubert.md)
for Cubert session files.

## Examples

``` r
if (requireNamespace("tivis.r", quietly = TRUE)) {
  cube <- hs_read_tivita(tivis.r::tivis_example_file(), verbose = FALSE)
  dim(cube)
}
#> [1] 12 16  8
```
