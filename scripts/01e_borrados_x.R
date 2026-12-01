# 01e_borrados_x.R
# Revisa que los posts de X guardados sigan existiendo y quita los que ya no.
# Si alguien borra un post (o su cuenta se vuelve privada o suspendida), el
# proyecto no debe conservarlo. Usa twitterapi.io (proveedor externo, no la API
# oficial de X): GET /twitter/tweets con hasta 50 ids por llamada; los posts que
# ya no existen simplemente no vienen en la respuesta.
#
# Entrada y salida: data/raw/notas/notas_x_*.csv (salida de 01d)
#                   data/raw/x/ids_borrados.csv  (bitácora: id y fecha de revisión,
#                                                 sin texto; se agrega al final)
#
# EXCEPCIÓN a la regla "nunca sobrescribir data/raw": este script reescribe los
# archivos notas_x_*.csv sin las filas borradas. Es a propósito: guardar un post
# que su autor borró va contra la privacidad y contra las reglas de uso de X.
#
# Costo: USD 0.15 por cada 1,000 posts que regresa (15 créditos por post) y un
# mínimo de 15 créditos por llamada. Con 5,000 posts guardados, unos USD 0.75.
# Si una llamada falla, sus ids NO se marcan como borrados (podría ser una
# falla de la API y no un borrado).
#
# Se corre cada mes desde 00_actualizar_mes.R, antes de 01d.
#
# Estado: LISTO.

library(httr)
library(jsonlite)
library(dplyr)
library(readr)
library(here)

# ---- Parámetros ----
dir_notas        <- here("data", "raw", "notas")
archivo_bitacora <- here("data", "raw", "x", "ids_borrados.csv")
url_api          <- "https://api.twitterapi.io/twitter/tweets"
llave            <- Sys.getenv("TWITTERAPI_IO_KEY")
ids_por_llamada  <- 50        # máximo que acepta la API

# ---- Funciones ----
# Recibe: un vector de hasta 50 ids. Regresa: los ids que sí existen, o NULL
# si la llamada falló (reintenta con espera creciente si hay error 429 o 5xx).
ids_que_existen <- function(ids) {
  for (intento in 1:5) {
    r <- tryCatch(GET(url_api, add_headers(`X-API-Key` = llave),
                      query = list(tweet_ids = paste(ids, collapse = ",")), timeout(60)),
                  error = function(e) NULL)
    codigo <- if (is.null(r)) 0 else status_code(r)
    if (codigo == 200) {
      x <- fromJSON(content(r, as = "text", encoding = "UTF-8"))
      if (!identical(x$status, "success")) return(NULL)
      if (length(x$tweets) == 0) return(character())
      return(as.character(x$tweets$id))
    }
    if (codigo %in% c(400, 401, 402, 403, 404)) return(NULL)
    Sys.sleep(2^intento)
  }
  NULL
}

# ---- Leer los ids guardados ----
archivos <- list.files(dir_notas, pattern = "^notas_x_.*\\.csv$")
if (length(archivos) == 0 || llave == "") {
  message("No hay posts de X guardados o falta TWITTERAPI_IO_KEY: no hay nada que revisar.")
} else {
  # El id se lee como texto (19 dígitos; como número perdería los últimos)
  ids <- unique(unlist(lapply(archivos, function(a) {
    read_csv(file.path(dir_notas, a), col_types = cols(.default = col_character()))$id
  })))
  message("Posts guardados a revisar: ", length(ids))

  # ---- Preguntar a la API de 50 en 50 ----
  revisados <- c()
  existen   <- c()
  lotes <- split(ids, ceiling(seq_along(ids) / ids_por_llamada))
  for (lote in lotes) {
    respuesta <- ids_que_existen(lote)
    if (!is.null(respuesta)) {
      revisados <- c(revisados, lote)
      existen   <- c(existen, respuesta)
    }
  }
  borrados <- setdiff(revisados, existen)

  # ---- Quitar los borrados de cada archivo ----
  if (length(borrados) > 0) {
    for (a in archivos) {
      datos <- read_csv(file.path(dir_notas, a), col_types = cols(.default = col_character()))
      write_csv(datos %>% filter(!id %in% borrados), file.path(dir_notas, a))
    }
    write_csv(tibble(id = borrados, fecha_revision = as.character(Sys.Date())),
              archivo_bitacora, append = file.exists(archivo_bitacora))
  }

  # ---- Revisión ----
  message("Revisados: ", length(revisados), " | ya no existen (se quitaron): ", length(borrados),
          " | sin revisar por fallas de la API: ", length(ids) - length(revisados))
  message("Costo aprox.: USD ", round((length(existen) * 15 + length(lotes) * 15) / 100000, 4))
}
