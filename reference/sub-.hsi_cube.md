# Subset an hsi_cube Object

Extract spatial and/or spectral subsets from a cube. Subsetting
preserves the `hsi_cube` class. Regular crops update companion affine
coordinates, native band identities and aligned quality planes.
Irregular spatial selections with an affine companion grid are rejected.
A crop does not authenticate a new restoration identity for a previously
bound cube.

## Usage

``` r
# S3 method for class 'hsi_cube'
x[i, j, k, ...]
```

## Arguments

- x:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  object.

- i:

  Row indices (spatial).

- j:

  Column indices (spatial).

- k:

  Band indices (spectral).

- ...:

  Additional arguments (ignored).

## Value

A subsetted
[hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
object.

## Examples

``` r
cube <- hs_example_cube()
sub <- cube[1:10, 1:10, 1:5]
dim(sub)
#> [1] 10 10  5
```
