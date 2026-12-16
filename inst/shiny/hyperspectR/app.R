# hyperspectR Shiny Application
# No library() calls — use namespace qualification throughout

# Source modules
for (mod_file in list.files(
  system.file("shiny", "hyperspectR", "modules", package = "hyperspectR"),
  full.names = TRUE, pattern = "\\.R$")) {
  source(mod_file, local = TRUE)
}

brand <- utils::getFromNamespace(".cttir_brand_logo", "hyperspectR")
asset <- utils::getFromNamespace(".cttir_brand_text", "hyperspectR")

ui <- bslib::page_navbar(
  window_title = "hyperspectR",
  lang = "en",
  title = shiny::tagList(
    brand(height = 52, mode = "dark"),
    shiny::span("hyperspectR", shiny::tags$small("Cube explorer"))
  ),
  id = "main_nav",
  theme = bslib::bs_theme(
    version = 5, bootswatch = "flatly", primary = "#1565c0",
    secondary = "#49647a", base_font = "system-ui",
    `web-font-path` = FALSE
  ),
  header = shiny::tagList(
    shiny::tags$head(
      shiny::tags$style(shiny::HTML(asset("hsi-app.css"))),
      shiny::tags$link(rel = "stylesheet", href = "custom.css"),
      shiny::tags$script(shiny::HTML(asset("navigation.js")))
    ),
    shiny::div(
      class = "hs-context",
      shiny::uiOutput("cube_overview", role = "status", `aria-live` = "polite"),
      if ("input_dark_mode" %in% getNamespaceExports("bslib")) {
        bslib::input_dark_mode(id = "dark")
      }
    )
  ),
  bslib::nav_panel("Viewer",     mod_viewer_ui("viewer")),
  bslib::nav_panel("Spectra",    mod_spectra_ui("spectra")),
  bslib::nav_panel("Indices",    mod_indices_ui("indices")),
  bslib::nav_panel("Processing", mod_processing_ui("processing")),
  bslib::nav_panel("Analysis",   mod_analysis_ui("analysis")),
  bslib::nav_panel("Export",     mod_export_ui("export"))
)

server <- function(input, output, session) {
  cube_rv <- shiny::reactiveValues(
    cube = NULL,
    original_cube = NULL
  )

  # Initialize once; subsequent processing and uploads own the session state.
  obj <- shiny::getShinyOption("hyperspectR_cube", default = NULL)
  if (is.null(obj)) obj <- hyperspectR::hs_example_cube()
  utils::getFromNamespace(".validate_cube", "hyperspectR")(obj)
  cube_rv$cube <- obj
  cube_rv$original_cube <- obj

  output$cube_overview <- shiny::renderUI({
    cube <- shiny::req(cube_rv$cube)
    d <- dim(cube$data)
    domain <- cube$metadata$processing_mode
    if (is.null(domain)) domain <- "Domain unknown"
    support <- if (identical(cube$metadata$wavelengths_known, FALSE)) {
      "Wavelengths unknown"
    } else {
      paste0(paste(range(cube$wavelengths), collapse = "\u2013"), " nm")
    }
    shiny::tagList(
      shiny::strong(if (identical(cube$metadata$camera, "simulated")) {
        "Synthetic cube"
      } else "Current cube"),
      shiny::span(paste(d[1], "\u00d7", d[2], "pixels")),
      shiny::span(paste(d[3], if (d[3] == 1) "band" else "bands")),
      shiny::span(support),
      shiny::span(domain)
    )
  })

  shiny::exportTestValues(cube_dim = dim(cube_rv$cube$data),
    cube_domain = cube_rv$cube$metadata$processing_mode,
    cube_first = cube_rv$cube$data[1, 1, ])

  viewer_plot <- mod_viewer_server("viewer", cube_rv)
  mod_spectra_server("spectra", cube_rv)
  mod_indices_server("indices", cube_rv)
  mod_processing_server("processing", cube_rv)
  mod_analysis_server("analysis", cube_rv)
  mod_export_server("export", cube_rv, viewer_plot)
}

shiny::shinyApp(ui, server)
