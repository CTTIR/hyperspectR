# Apply Dark Current Correction

Subtracts a dark reference from the cube data.

## Usage

``` r
hs_dark_correct(cube, dark)
```

## Arguments

- cube:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object.

- dark:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object or 3D array representing the dark reference.

## Value

An [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
object with dark-corrected values.

## Examples

``` r
cube <- hsi_cube(array(0.5, c(10, 10, 2)), c(500, 600))
dark <- hsi_cube(array(0.01, dim(cube$data)), cube$wavelengths)
corrected <- hs_dark_correct(cube, dark)
```
