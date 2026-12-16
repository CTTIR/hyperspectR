# Convert Reflectance to Absorbance

Computes `A(lambda) = -log10(R(lambda))`. Values of R at or below zero
become missing unless a positive sensitivity floor is supplied.

## Usage

``` r
hs_absorbance(cube, floor = NULL)
```

## Arguments

- cube:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object with reflectance values.

- floor:

  Optional positive replacement for nonpositive reflectance.

## Value

An [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
object with absorbance values.

## Examples

``` r
cube <- hs_example_cube()
abs_cube <- hs_absorbance(cube)
```
