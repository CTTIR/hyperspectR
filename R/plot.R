#' Plot an hsi_cube Object
#'
#' Creates a ggplot2 visualization of a hyperspectral cube. Supports RGB
#' composite, single-band images, and spectral profile plots.
#'
#' @param object An [hsi_cube] object.
#' @param type Character. Plot type: `"rgb"` (default), `"band"`, or `"spectra"`.
#' @param band Integer. Band index for single-band display. Used when
#'   `type = "band"`.
#' @param wavelength Numeric. Wavelength (nm) for single-band display.
#'   Alternative to `band`.
#' @param r,g,b Numeric. Wavelengths for RGB channels. Defaults: 640, 550, 460.
#' @param ... Additional arguments passed to internal plot functions.
#'
#' @return A [ggplot2::ggplot] object.
#'
#' @examples
#' cube <- hs_example_cube()
#' ggplot2::autoplot(cube, type = "rgb")
#'
#' @importFrom ggplot2 autoplot
#' @export
autoplot.hsi_cube <- function(object, type = c("rgb", "band", "spectra"),
                              band = NULL, wavelength = NULL,
                              r = NULL, g = NULL, b = NULL, ...) {
  type <- match.arg(type)

  switch(type,
    rgb = hs_plot_rgb(object, r = r %||% 640, g = g %||% 550, b = b %||% 460, ...),
    band = {
      if (is.null(wavelength) && is.null(band)) wavelength <- 550
      hs_plot_image(object, wavelength = wavelength, band = band, ...)
    },
    spectra = hs_plot_spectra(object, ...)
  )
}

#' Plot Spectral Profiles
#'
#' Displays spectral profiles from an HSI cube. Can show mean spectrum,
#' random pixel spectra, or spectra from specific pixel locations.
#'
#' @param cube An [hsi_cube] object.
#' @param pixels Character or data.frame. `"mean"` for spatial mean,
#'   `"random"` for random pixel sample, or a data.frame with columns
#'   `x` and `y`. Default `"mean"`.
#' @param n Integer. Number of random spectra if `pixels = "random"`. Default `100`.
#' @param show_sd Logical. Show the mean +/- SD ribbon. Default `TRUE`; used
#'   only when `pixels = "mean"`.
#'
#' @return A [ggplot2::ggplot] object. The value axis is labelled with the
#'   cube's processing mode (for example "Reflectance"). Spectra of selected
#'   pixels are drawn in the colour-blind-safe Okabe-Ito palette for up to
#'   eight pixels and in viridis colours beyond that, with the legend in the
#'   order the pixels were supplied.
#'
#' @examples
#' cube <- hs_example_cube()
#' hs_plot_spectra(cube)
#' hs_plot_spectra(cube, pixels = data.frame(x = c(5, 25), y = c(5, 25)))
#'
#' @export
hs_plot_spectra <- function(cube, pixels = "mean", n = 100L,
                            show_sd = TRUE) {
  .validate_cube(cube)

  d <- dim(cube$data)
  wl <- if (identical(cube$metadata$wavelengths_known, FALSE)) {
    .native_band_indices(cube)
  } else cube$wavelengths

  if (is.character(pixels) &&
      (length(pixels) != 1L || !pixels %in% c("mean", "random"))) {
    cli::cli_abort("{.arg pixels} must be 'mean', 'random', or a data.frame with x/y columns.")
  }
  if (length(show_sd) != 1L || !(is.logical(show_sd) || is.numeric(show_sd)) ||
      is.na(show_sd)) {
    cli::cli_abort("{.arg show_sd} must be TRUE or FALSE.")
  }
  show_sd <- as.logical(show_sd)

  if (is.character(pixels) && pixels == "mean") {
    pixel_mat <- .pixel_matrix(cube)
    mean_spec <- colMeans(pixel_mat, na.rm = TRUE)
    sd_spec <- apply(pixel_mat, 2L, stats::sd, na.rm = TRUE)

    df <- tibble::tibble(wavelength = wl, value = mean_spec)

    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength, y = .data$value))

    if (show_sd) {
      ribbon_df <- tibble::tibble(
        wavelength = wl,
        ymin = mean_spec - sd_spec,
        ymax = mean_spec + sd_spec
      )
      p <- p + ggplot2::geom_ribbon(
        data = ribbon_df,
        ggplot2::aes(x = .data$wavelength, ymin = .data$ymin, ymax = .data$ymax),
        alpha = 0.3, fill = "#2E86AB", inherit.aes = FALSE
      )
    }

    p <- p +
      ggplot2::geom_line(color = "#2E86AB", linewidth = 0.8) +
      ggplot2::labs(x = .wavelength_label(cube), y = .value_label(cube),
                    title = "Mean Spectrum") +
      theme_hsi()

  } else if (is.character(pixels) && pixels == "random") {
    valid <- which(.valid_pixels(cube))
    if (length(n) != 1L || !is.finite(n) || n < 1 || n != as.integer(n)) cli::cli_abort("n must be a positive integer.")
    n <- min(n, length(valid))
    if (!n) cli::cli_abort("No valid spectra to plot.")
    idx <- valid[sample.int(length(valid), n)]
    pixel_mat <- .pixel_matrix(cube)

    df <- tidyr::pivot_longer(
      tibble::as_tibble(
        cbind(
          pixel_id = seq_len(n),
          as.data.frame(pixel_mat[idx, , drop = FALSE])
        ),
        .name_repair = "minimal"
      ),
      cols = -1L,
      names_to = "band",
      values_to = "value"
    )
    df$wavelength <- rep(wl, times = n)

    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength, y = .data$value,
                                           group = .data$pixel_id)) +
      ggplot2::geom_line(alpha = 0.2, color = "#2E86AB") +
      ggplot2::labs(x = .wavelength_label(cube), y = .value_label(cube),
                    title = paste(n, "Random Spectra")) +
      theme_hsi()

  } else {
    # Specific pixel locations
    if (is.data.frame(pixels)) {
      .validate_pixel_coordinates(pixels, cube)
      pixel_mat <- .pixel_matrix(cube)
      specs <- list()
      for (i in seq_len(nrow(pixels))) {
        specs[[i]] <- tibble::tibble(
          wavelength = wl,
          value = pixel_mat[pixels$y[i] + (pixels$x[i] - 1L) * d[1], ],
          pixel_id = paste0("(", pixels$x[i], ",", pixels$y[i], ")")
        )
      }
      df <- do.call(rbind, specs)
      # Keep the legend in the order the pixels were supplied.
      df$pixel_id <- factor(df$pixel_id, levels = unique(df$pixel_id))

      p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$wavelength, y = .data$value,
                                             color = .data$pixel_id)) +
        ggplot2::geom_line(linewidth = 0.8) +
        ggplot2::scale_color_manual(values = .qualitative_colors(nlevels(df$pixel_id))) +
        ggplot2::labs(x = .wavelength_label(cube), y = .value_label(cube),
                      title = "Pixel Spectra", color = "Pixel (x,y)") +
        theme_hsi()
    } else {
      cli::cli_abort("{.arg pixels} must be 'mean', 'random', or a data.frame with x/y columns.")
    }
  }

  p
}

#' Plot Single-Band Spatial Image
#'
#' Displays a single spectral band as a spatial image using a pseudocolour palette.
#'
#' @param cube An [hsi_cube] object.
#' @param wavelength Numeric. Centre wavelength to display (nearest band selected).
#'   Default `NULL`.
#' @param band Integer. Band index. Alternative to `wavelength`. Default `NULL`.
#' @param palette Character. Colour palette name: `"viridis"` (default),
#'   `"magma"`, `"inferno"` or `"plasma"`. Any other name falls back to
#'   `"viridis"`.
#'
#' @return A [ggplot2::ggplot] object using [ggplot2::geom_raster()]. Masked
#'   and nonfinite pixels are drawn in grey.
#'
#' @examples
#' cube <- hs_example_cube()
#' hs_plot_image(cube, wavelength = 550)
#'
#' @export
hs_plot_image <- function(cube, wavelength = NULL, band = NULL,
                          palette = "viridis") {
  .validate_cube(cube)

  if (is.null(wavelength) && is.null(band)) {
    band <- ceiling(dim(cube$data)[3] / 2)
  }

  if (!is.null(wavelength)) {
    .require_wavelengths(cube)
    if (!is.numeric(wavelength)) cli::cli_abort("Target wavelength must be a finite scalar.")
    band <- .band_index(cube$wavelengths, wavelength)
    actual_wl <- round(cube$wavelengths[band])
    title <- paste0("Band at ", actual_wl, " nm")
  } else {
    if (!is.numeric(band) || length(band) != 1L || !is.finite(band) ||
        band != as.integer(band) || band < 1L || band > dim(cube$data)[3]) {
      cli::cli_abort("Band must be a valid band index.")
    }
    actual_wl <- round(cube$wavelengths[band])
    title <- if (identical(cube$metadata$wavelengths_known, FALSE)) paste0("Band ", .native_band_indices(cube)[band], " (wavelength unknown)") else paste0("Band ", band, " (", actual_wl, " nm)")
  }

  img <- .band_matrix(cube, band)
  d <- dim(img)

  df <- expand.grid(y = seq_len(d[1]), x = seq_len(d[2]))
  df$value <- as.vector(img)

  pal_fun <- switch(palette,
    viridis = viridisLite::viridis,
    magma = viridisLite::magma,
    inferno = viridisLite::inferno,
    plasma = viridisLite::plasma,
    viridisLite::viridis
  )

  ggplot2::ggplot(df, ggplot2::aes(x = .data$x, y = .data$y, fill = .data$value)) +
    ggplot2::geom_raster() +
    ggplot2::scale_fill_gradientn(colors = pal_fun(256)) +
    ggplot2::scale_y_reverse() +
    ggplot2::coord_equal() +
    ggplot2::labs(x = "Column", y = "Row", fill = "Value", title = title) +
    theme_hsi()
}

#' Synthesize RGB Image from Spectral Cube
#'
#' Creates a pseudo-colour RGB composite by mapping three wavelength bands
#' to the red, green, and blue channels.
#'
#' @param cube An [hsi_cube] object.
#' @param r,g,b Numeric. Centre wavelengths for R, G, B channels.
#'   Defaults: r=640, g=550, b=460.
#' @param stretch Character. Histogram stretch: `"linear"` (default), `"none"`.
#'
#' @return A [ggplot2::ggplot] object.
#'
#' @examples
#' cube <- hs_example_cube()
#' hs_plot_rgb(cube)
#'
#' @export
hs_plot_rgb <- function(cube, r = 640, g = 550, b = 460,
                        stretch = "linear") {
  .validate_cube(cube)

  stretch <- match.arg(stretch, c("linear", "none"))
  .require_wavelengths(cube)
  r_idx <- .band_index(cube$wavelengths, r)
  g_idx <- .band_index(cube$wavelengths, g)
  b_idx <- .band_index(cube$wavelengths, b)

  r_band <- .band_matrix(cube, r_idx)
  g_band <- .band_matrix(cube, g_idx)
  b_band <- .band_matrix(cube, b_idx)

  if (stretch == "linear") {
    r_band <- .linear_stretch(r_band)
    g_band <- .linear_stretch(g_band)
    b_band <- .linear_stretch(b_band)
  }

  d <- dim(r_band)

  valid <- is.finite(r_band) & is.finite(g_band) & is.finite(b_band)
  colors <- rep("#00000000", length(valid))
  colors[valid] <- grDevices::rgb(pmin(1, pmax(0, r_band[valid])),
    pmin(1, pmax(0, g_band[valid])), pmin(1, pmax(0, b_band[valid])))
  hex_matrix <- matrix(colors, d[1], d[2])

  df <- expand.grid(y = seq_len(d[1]), x = seq_len(d[2]))
  df$color <- as.vector(hex_matrix)

  ggplot2::ggplot(df, ggplot2::aes(x = .data$x, y = .data$y)) +
    ggplot2::geom_raster(fill = df$color) +
    ggplot2::scale_y_reverse() +
    ggplot2::coord_equal() +
    ggplot2::labs(
      x = "Column", y = "Row",
      title = paste0("RGB (R=", round(cube$wavelengths[r_idx]),
                     " G=", round(cube$wavelengths[g_idx]),
                     " B=", round(cube$wavelengths[b_idx]), " nm)")
    ) +
    theme_hsi()
}
