# 01b_descarga_notas.R
# Baja notas sobre hallazgos de fosas y restos humanos desde la API de
# WordPress de cada medio (/wp-json/wp/v2/posts). Es una API pública: se
# pide con una URL y regresa un JSON, igual que en la sesión de APIs.
#
# Salida: data/raw/notas/notas_wp_<inicio>_a_<fin>.csv
#         (una fila por nota; el texto va con HTML, se limpia en 02_limpieza.R)
#
# Para la actualización mensual, cambiar fecha_inicio y fecha_fin al mes
# nuevo. Cada corrida deja un archivo aparte; 02_limpieza.R los junta.

library(httr)
library(jsonlite)
library(dplyr)
library(readr)
library(here)

# ---- Parámetros -------------------------------------------------------------

# 00_actualizar_mes.R manda las fechas del mes con variables de entorno
# (FECHA_INICIO y FECHA_FIN). Si no las manda (corrida a mano), se usan
# estas: desde enero de 2024 hasta hoy. Sys.getenv() lee la variable o, si no
# existe, regresa el valor por defecto.
fecha_inicio <- Sys.getenv("FECHA_INICIO", "2024-01-01")
fecha_fin    <- Sys.getenv("FECHA_FIN", as.character(Sys.Date()))

# Medios con la API de WordPress abierta (revisados el 2 de noviembre de 2026).
# Para agregar uno, probar en el navegador:
#   https://DOMINIO/wp-json/wp/v2/posts?search=fosa
# Si regresa una lista en JSON, sirve.
medios <- tibble::tribble(
  ~medio,                          ~dominio,                               ~cobertura,
  "A dónde van los desaparecidos", "https://adondevanlosdesaparecidos.org", "Nacional",
  "Pie de Página",                 "https://piedepagina.mx",                "Nacional",
  "Zona Docs",                     "https://www.zonadocs.mx",               "Jalisco",
  "Zeta Tijuana",                  "https://zetatijuana.com",               "Baja California",
  "La Voz de Michoacán",           "https://www.lavozdemichoacan.com.mx",   "Michoacán",
  "Revista Espejo",                "https://www.revistaespejo.com",         "Sinaloa",
  "Proyecto Puente",               "https://www.proyectopuente.com.mx",     "Sonora"
)

# WordPress busca cada palabra por separado y como pedazo de texto:
# "fosa clandestina" también encuentra "fosas clandestinas".
terminos <- c(
  "fosa clandestina",
  "restos humanos",
  "crematorio clandestino",
  "campo de exterminio",
  "osamenta"
)

agente <- "Proyecto academico Ciencia de Datos 2, Tec de Monterrey"

# ---- Funciones --------------------------------------------------------------

# Pide una página de resultados (máximo 100 notas por página)
pedir_pagina <- function(dominio, termino, pagina) {
  url <- paste0(
    dominio, "/wp-json/wp/v2/posts",
    "?search=",   URLencode(termino, reserved = TRUE),
    "&after=",    fecha_inicio, "T00:00:00",
    "&before=",   fecha_fin, "T23:59:59",
    "&per_page=100",
    "&page=",     pagina,
    "&_fields=id,date,link,title,excerpt,content"
  )
  r <- tryCatch(GET(url, user_agent(agente), timeout(60)),
                error = function(e) NULL)
  if (is.null(r)) {
    message("  sin conexión con ", dominio)
    return(NULL)
  }
  if (status_code(r) != 200) {
    message("  HTTP ", status_code(r), " en ", dominio,
            " (", termino, ", página ", pagina, ")")
    return(NULL)
  }
  r
}

# Convierte la respuesta JSON en una tabla
parsear <- function(r) {
  x <- fromJSON(content(r, as = "text", encoding = "UTF-8"))
  if (length(x) == 0) return(NULL)
  tibble(
    id             = x$id,
    fecha          = as.Date(substr(x$date, 1, 10)),
    link           = x$link,
    titulo         = x$title$rendered,
    extracto_html  = x$excerpt$rendered,
    contenido_html = x$content$rendered
  )
}

# Todas las páginas de un medio para un término
descargar <- function(medio, dominio, termino) {
  r <- pedir_pagina(dominio, termino, 1)
  if (is.null(r)) return(NULL)

  total_paginas <- as.integer(headers(r)[["x-wp-totalpages"]])
  if (length(total_paginas) == 0 || is.na(total_paginas) || total_paginas == 0) {
    return(NULL)
  }

  paginas <- list(parsear(r))
  if (total_paginas > 1) {
    for (p in 2:total_paginas) {
      Sys.sleep(1)
      rp <- pedir_pagina(dominio, termino, p)
      if (!is.null(rp)) paginas[[p]] <- parsear(rp)
    }
  }
  bind_rows(paginas) %>% mutate(medio = medio, termino = termino)
}

# ---- Descarga ---------------------------------------------------------------

resultados <- list()
for (i in seq_len(nrow(medios))) {
  for (t in terminos) {
    message(medios$medio[i], " | ", t)
    resultados[[length(resultados) + 1]] <-
      descargar(medios$medio[i], medios$dominio[i], t)
    Sys.sleep(1)
  }
}

# Una misma nota puede salir con varios términos: se queda una sola vez
notas <- bind_rows(resultados) %>%
  group_by(medio, id) %>%
  summarise(
    fecha          = first(fecha),
    link           = first(link),
    titulo         = first(titulo),
    extracto_html  = first(extracto_html),
    contenido_html = first(contenido_html),
    terminos       = paste(unique(termino), collapse = "; "),
    .groups = "drop"
  ) %>%
  left_join(select(medios, medio, cobertura), by = "medio") %>%
  relocate(cobertura, .after = medio) %>%
  arrange(fecha, medio)

# ---- Guardar y revisar ------------------------------------------------------

archivo <- here("data", "raw", "notas",
                paste0("notas_wp_", fecha_inicio, "_a_", fecha_fin, ".csv"))
write_csv(notas, archivo)

message("\nNotas guardadas: ", nrow(notas), " en ", archivo)
notas %>% count(medio, sort = TRUE) %>% print()
notas %>% count(anio = format(fecha, "%Y")) %>% print()
