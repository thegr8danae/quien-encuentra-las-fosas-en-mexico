# 01c_descarga_inegi.R
# Baja del INEGI el catálogo de estados y municipios (Marco Geoestadístico,
# diciembre de 2025) con su API pública "wscatgeo". Igual que en la sesión de
# APIs: se pide con una URL y regresa un JSON.
#
# Salidas (en data/raw/inegi/):
#   municipios_inegi.csv      una fila por municipio: claves, nombre, población
#                             y su centroide (lon, lat) para el mapa
#   municipios_inegi.geojson  contorno simplificado (~500 m) de cada municipio,
#                             para el mapa de calor por municipio del reporte
#   estados_inegi.geojson     contorno simplificado de los 32 estados (mapa)
#
# Lo usan 03_extraccion.R (buscar municipios en el texto), 06_brecha.R y el
# reporte (mapa). Se corre una sola vez: si los archivos ya existen, no baja
# nada y solo hace la revisión.
#
# Ética: el mapa nunca usa coordenadas exactas de un hallazgo; usa el
# centroide del municipio que se calcula aquí.

library(httr)
library(jsonlite)
library(dplyr)
library(readr)
library(sf)
library(here)

# ---- Parámetros ----
# Dirección de la API, carpeta y archivos de salida.
url_api         <- "https://gaia.inegi.org.mx/wscatgeo/v2"
dir_inegi       <- here("data", "raw", "inegi")
archivo_mun     <- file.path(dir_inegi, "municipios_inegi.csv")
archivo_mun_geo <- file.path(dir_inegi, "municipios_inegi.geojson")
archivo_estados <- file.path(dir_inegi, "estados_inegi.geojson")
agente          <- "Proyecto academico Ciencia de Datos 2, Tec de Monterrey"

# Los contornos de los estados se simplifican a ~1 km: para un mapa nacional
# no se nota y el archivo pasa de 12 MB a menos de 1 MB.
tolerancia_metros <- 1000

# Los de los municipios, a ~500 m: así los 2,478 caben en pocos MB y no se
# pierde ningún municipio chico (se probó con Oaxaca, que tiene 570).
tolerancia_municipios <- 500

# ---- Función para pedir a la API ----
# Recibe: el final de la URL, por ejemplo "mgee/" o "geo/mgem/01".
# Regresa: el texto (JSON) de la respuesta.
# El servidor del INEGI a veces corta la conexión con los archivos grandes
# (Oaxaca pesa 8 MB), así que se intenta hasta 3 veces con una pausa de 10
# segundos. tryCatch() evita que un corte detenga todo; si los 3 fallan, se
# detiene el script con un mensaje.
pedir_inegi <- function(ruta) {
  for (intento in 1:3) {
    r <- tryCatch(GET(paste0(url_api, "/", ruta), user_agent(agente), timeout(300)),
                  error = function(e) NULL)
    if (!is.null(r) && status_code(r) == 200) {
      return(content(r, as = "text", encoding = "UTF-8"))
    }
    message("  falló el intento ", intento, " con ", ruta, "; reintentando...")
    Sys.sleep(10)
  }
  stop("No se pudo bajar ", ruta, " después de 3 intentos. Vuelve a correr el script.")
}

# ---- Estados ----
# "mgee/" regresa los 32 estados con su clave (cve_ent) y nombre (nomgeo).
# fromJSON() lo convierte en tabla; la tabla viene dentro de "datos".
estados <- fromJSON(pedir_inegi("mgee/"))$datos %>%
  transmute(cve_ent, nom_ent = nomgeo)

# ---- Municipios: centroide y contorno simplificado ----
# Para cada estado se pide la geometría de sus municipios ("geo/mgem/01", ...).
# st_read() lee el GeoJSON, st_centroid() calcula el centro de cada municipio
# y st_coordinates() saca su longitud y latitud.
# El contorno se simplifica para el mapa de calor: st_transform(6372) lo pasa
# a metros (proyección del INEGI para México), st_simplify() quita vértices a
# 500 m y st_transform(4326) lo regresa a longitud y latitud, que es lo que
# pide leaflet (como se vio en la clase de mapas).
# Solo se baja lo que falte: si ya existen los dos archivos, no se pide nada.
if (!file.exists(archivo_mun) || !file.exists(archivo_mun_geo)) {
  lista_centros  <- list()
  lista_contorno <- list()
  for (e in estados$cve_ent) {
    message("Municipios del estado ", e)
    geo    <- st_read(pedir_inegi(paste0("geo/mgem/", e)), quiet = TRUE)
    centro <- st_coordinates(st_centroid(st_geometry(geo)))
    lista_centros[[e]] <- tibble(
      cve_ent   = geo$cve_ent,
      cve_mun   = geo$cvegeo,            # 5 dígitos: estado (2) + municipio (3)
      nom_mun   = geo$nomgeo,
      pob_total = as.integer(geo$pob_total),
      lon       = round(centro[, "X"], 4),
      lat       = round(centro[, "Y"], 4)
    )
    lista_contorno[[e]] <- geo %>%
      transmute(cve_ent, cve_mun = cvegeo, nom_mun = nomgeo) %>%
      st_transform(6372) %>%
      st_simplify(dTolerance = tolerancia_municipios, preserveTopology = TRUE) %>%
      st_transform(4326)
    Sys.sleep(1)                         # pausa para no saturar la API
  }
  # Centroides: se apilan los 32 estados y se agrega el nombre del estado
  # (unido por clave). Solo se escribe si no existía.
  if (!file.exists(archivo_mun)) {
    municipios <- do.call(rbind, lista_centros) %>%
      left_join(estados, by = "cve_ent") %>%
      relocate(nom_ent, .after = cve_ent)
    write_csv(municipios, archivo_mun)
  }
  # Contornos: rbind() también apila objetos sf.
  if (!file.exists(archivo_mun_geo)) {
    write_sf(do.call(rbind, lista_contorno), archivo_mun_geo)
  }
}

# ---- Contorno de los estados ----
# "geo/mgee/" regresa los 32 estados como polígonos. st_simplify() quita
# vértices que no se ven a escala nacional y write_sf() lo guarda en GeoJSON.
if (!file.exists(archivo_estados)) {
  estados_geo <- st_read(pedir_inegi("geo/mgee/"), quiet = TRUE) %>%
    select(cve_ent, nom_ent = nomgeo) %>%
    st_simplify(dTolerance = tolerancia_metros)
  write_sf(estados_geo, archivo_estados)
}

# ---- Revisión ----
# Se leen los archivos guardados (claves como texto) y se revisan.
municipios  <- read_csv(archivo_mun,
                        col_types = cols(cve_ent = col_character(),
                                         cve_mun = col_character()))
estados_geo <- read_sf(archivo_estados)
mun_geo     <- read_sf(archivo_mun_geo)

message("Estados: ", nrow(estados_geo), " (deben ser 32)")
message("Municipios: ", nrow(municipios),
        " | con contorno: ", nrow(mun_geo),
        " | contornos vacíos: ", sum(st_is_empty(mun_geo)),
        " | MB del GeoJSON: ", round(file.size(archivo_mun_geo) / 1e6, 1))
message("cve_ent de 2 dígitos: ", all(nchar(municipios$cve_ent) == 2),
        " | cve_mun de 5 dígitos: ", all(nchar(municipios$cve_mun) == 5))
message("Centroides dentro de México (lon -118 a -86, lat 14 a 33): ",
        all(between(municipios$lon, -118, -86) & between(municipios$lat, 14, 33)))

# Municipios por estado (los que más tienen: Oaxaca, Puebla, Veracruz)
municipios %>% count(cve_ent, nom_ent, sort = TRUE) %>% print(n = 5)

# NA por columna (deben ser 0)
print(colSums(is.na(municipios)))

# Muestra de 5 municipios
set.seed(2026)
municipios %>% slice_sample(n = 5) %>% print()
