# Qualify a Cube and Convert Native Reflectance Once

Native values require explicit quantity and conversion evidence. Set
metadata processing_mode to "reflectance" and encoding to "cuvis_uint16"
for Cubert counts, or supply a numeric physical_gain and physical_offset
for a declared linear encoding. A plain declared reflectance cube uses
fractional units. No values are clipped. Frame flags are independent of
the per-pixel mask. Strict Cubert reads require clear stored and
processed frame flags and a quality plane. Nonzero or unknown pixel
codes stay outside quantitative support, including codes from before
reprocessing. Strict TIVITA scaling requires evidence for both unit and
scale. For verified raw references use
[`hs_reference_calibrate()`](https://cttir.github.io/hyperspectR/reference/hs_reference_calibrate.md).
Profile values alone do not verify either quantity. Ambient warnings and
malformed logs prevent strict use.

## Usage

``` r
hs_physical(cube, policy = c("strict", "exploratory"))
```

## Arguments

- cube:

  An
  [hsi_cube](https://cttir.github.io/hyperspectR/reference/hsi_cube.md).

- policy:

  "strict" rejects acquisition warnings and unresolved scale.
  "exploratory" permits warnings but still requires an explicit
  conversion.

## Value

A fractional reflectance cube with conversion and support metadata.
