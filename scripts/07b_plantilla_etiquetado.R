# 07b_plantilla_etiquetado.R
# Arma la muestra para el etiquetado manual: 100 notas de los siete medios
# (el scraper), sacadas al azar de tres grupos:
#   - 40 notas que descartó la regla de 03 (menciona_hallazgo = FALSE);
#   - 30 notas que descartó el modelo D (cuenta_hallazgo_d = FALSE);
#   - 30 notas que sí se contaron, una por hallazgo (de 30 hallazgos distintos).
# Con las etiquetas, 07 (sección 1d) mide cuántos hallazgos reales tira cada
# filtro, la sensibilidad de D en notas del scraper (para volver a corregir
# el % de colectivos) y qué tanto coinciden fosas, cuerpos y fecha.
#
# Se reparten en 4 archivos de 25, uno por integrante del equipo, con los tres
# grupos revueltos. Los archivos NO dicen de qué grupo salió cada nota ni qué
# contestó el modelo, para que eso no influya al etiquetar. El grupo de cada
# nota queda aparte, en data/processed/etiquetado_muestra.csv.
#
# Corre una sola vez. Si los archivos ya existen NO los toca, para no borrar lo
# que el equipo ya llenó. Para sacar otra muestra hay que borrarlos a mano.
#
# Entradas: data/processed/notas_clasificadas.csv (04) y nota_hallazgo.csv (05)
#           data/final/hallazgos_mapa.csv          (06: qué hallazgos quedaron)
# Salidas:  data/raw/etiquetas/etiquetado_1.csv a etiquetado_4.csv (25 notas cada uno)
#           data/processed/etiquetado_muestra.csv (id, grupo, medio e id de la nota)
#           Las etiquetas van en raw porque lo que escribe el equipo es un dato
#           original. No se suben (.gitignore): traen el título y la liga.
#
# Cómo se llena (está explicado en explicacion_general.md, en 07b):
#   reporta_hallazgo      "si" o "no": la nota reporta el hallazgo de un sitio concreto
#   quien_encontro        colectivo, conjunto, autoridad, ciudadano_denuncia o no_especificado
#   respuesta_autoridad   acudio_proceso, acudio_con_retraso, no_acudio,
#                         colectivo_proceso_solo, amenazas_criminalizacion,
#                         minimizo_nego o no_especificado
#   num_fosas, num_cuerpos  número, o vacío si la nota no lo dice
#   fecha_hallazgo        AAAA-MM-DD, o vacío si no se sabe
#   municipio             nombre del municipio, o vacío
#   comentario            libre (sin nombres de víctimas)
#
# Estado: LISTO.

library(readr)
library(dplyr)
library(here)

# ---- Parámetros ----
archivo_notas    <- here("data", "processed", "notas_clasificadas.csv")
archivo_nota_h   <- here("data", "processed", "nota_hallazgo.csv")
archivo_mapa     <- here("data", "final", "hallazgos_mapa.csv")
carpeta_salida   <- here("data", "raw", "etiquetas")
archivo_muestra  <- here("data", "processed", "etiquetado_muestra.csv")
archivos_salida  <- file.path(carpeta_salida, paste0("etiquetado_", 1:4, ".csv"))
n_por_grupo      <- c(descartada_regla_03 = 40, descartada_modelo_d = 30, aceptada = 30)
semilla          <- 2026

# ---- Armar la muestra ----
if (any(file.exists(archivos_salida))) {
  message("Los archivos de etiquetado ya existen y no se tocan: ", carpeta_salida)
} else {
  notas <- read_csv(archivo_notas, col_types = cols(.default = col_character())) %>%
    filter(fuente != "x")
  nota_hallazgo <- read_csv(archivo_nota_h, col_types = cols(.default = col_character()))
  scraper <- read_csv(archivo_mapa, col_types = cols(.default = col_character())) %>%
    filter(fuente == "scraper")

  set.seed(semilla)
  # Grupo 1: la regla de 03 dijo que la nota no cuenta un hallazgo.
  grupo_03 <- notas %>%
    filter(menciona_hallazgo == "FALSE") %>%
    slice_sample(n = n_por_grupo[["descartada_regla_03"]]) %>%
    mutate(grupo = "descartada_regla_03")
  # Grupo 2: pasó la regla de 03, pero D dijo que no es un hallazgo concreto.
  grupo_d <- notas %>%
    filter(menciona_hallazgo == "TRUE", cuenta_hallazgo_d %in% "FALSE") %>%
    slice_sample(n = n_por_grupo[["descartada_modelo_d"]]) %>%
    mutate(grupo = "descartada_modelo_d")
  # Grupo 3: notas que sí se contaron. Primero se sortean 30 hallazgos del
  # scraper y después una nota de cada uno, para que no se repita el caso.
  hallazgos_sorteados <- scraper %>%
    distinct(id_hallazgo) %>%
    slice_sample(n = n_por_grupo[["aceptada"]])
  grupo_aceptada <- nota_hallazgo %>%
    filter(fuente != "x") %>%
    semi_join(hallazgos_sorteados, by = "id_hallazgo") %>%
    group_by(id_hallazgo) %>%
    slice_sample(n = 1) %>%
    ungroup() %>%
    select(medio, id) %>%
    left_join(notas, by = c("medio", "id")) %>%
    mutate(grupo = "aceptada")

  # Se revuelven los tres grupos (slice_sample(prop = 1) cambia el orden al
  # azar), se numeran y se reparten en 4 partes de 25.
  muestra <- bind_rows(grupo_03, grupo_d, grupo_aceptada) %>%
    slice_sample(prop = 1) %>%
    mutate(id_etiqueta = sprintf("E%03d", row_number()),
           parte = rep(1:4, each = 25))

  # Lo que ve el equipo: sin grupo y sin respuestas del modelo.
  plantilla <- muestra %>%
    transmute(parte, id_etiqueta, medio, fecha_publicacion = fecha, titulo, link,
              reporta_hallazgo = NA_character_, quien_encontro = NA_character_,
              respuesta_autoridad = NA_character_, num_fosas = NA_character_,
              num_cuerpos = NA_character_, fecha_hallazgo = NA_character_,
              municipio = NA_character_, comentario = NA_character_)

  dir.create(carpeta_salida, showWarnings = FALSE)
  # Un archivo por parte. na = "" deja las columnas por llenar vacías en Excel.
  for (k in 1:4) {
    plantilla %>%
      filter(parte == k) %>%
      select(-parte) %>%
      write_csv(archivos_salida[k], na = "")
  }
  # La clave, aparte: de qué grupo salió cada nota (sin título ni liga).
  muestra %>%
    select(id_etiqueta, parte, grupo, medio, id) %>%
    write_csv(archivo_muestra)
  message("Muestra guardada en 4 archivos: ", carpeta_salida)
}

# ---- Revisión ----
clave <- read_csv(archivo_muestra, col_types = cols(.default = col_character()))
message("Notas en la muestra: ", nrow(clave), " | archivos: ", n_distinct(clave$parte))
print(count(clave, parte, grupo))
print(count(clave, medio))
print(colSums(is.na(clave)))
set.seed(semilla)
clave %>% slice_sample(n = 5) %>% print()
