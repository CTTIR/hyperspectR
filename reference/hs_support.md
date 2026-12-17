# Check Wavelength Support Without Extrapolation

Check Wavelength Support Without Extrapolation

## Usage

``` r
hs_support(cube, target_nm, tolerance_nm = 0)
```

## Arguments

- cube:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md)
  with known wavelengths.

- target_nm:

  Positive target wavelengths, in nm.

- tolerance_nm:

  Maximum distance to a unique nearest centre, in nm.

## Value

A data frame with one row per target. Unsupported targets, including
ties, ENVI bad bands and values outside the measured interval, have
missing indices.
