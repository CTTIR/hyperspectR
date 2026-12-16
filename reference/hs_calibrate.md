# Calibrate Raw HSI Data to Reflectance

Applies dark current subtraction and white reference normalization:
`R(x,y,lambda) = (raw - dark) / (white - dark)`. Values remain unclamped
by default. Nonfinite input or intermediate values remain missing. This
arithmetic assumes a unit panel. For instrument recordings use
[`hs_reference_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_reference_calibrate.md)
with independent raw exposure evidence. An existing reflectance cube
cannot serve as raw signal or reference.

## Usage

``` r
hs_calibrate(cube, dark, white, clamp = FALSE, saturation = NULL)
```

## Arguments

- cube:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object with raw data.

- dark:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object or 3D array representing the dark reference (lens cap
  measurement).

- white:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object or 3D array representing the white reference (Spectralon panel
  measurement).

- clamp:

  Logical. Default FALSE. Clamp output to `[0, 1]`.

- saturation:

  Optional finite saturation threshold in raw data units. Defaults to
  `metadata$saturation_value` when present; otherwise saturation remains
  an unresolved QC check.

## Value

An [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
object with reflectance values.

## Examples

``` r
cube <- hsi_cube(array(0.5, c(10, 10, 2)), c(500, 600))
dark <- hsi_cube(array(0.01, dim(cube$data)), cube$wavelengths)
white <- hsi_cube(array(0.95, dim(cube$data)), cube$wavelengths)
cal <- hs_calibrate(cube, dark, white)
range(cal$data)
#> [1] 0.5212766 0.5212766
```
