# 07b_plantilla_etiquetado.R
# Arma la plantilla para el etiquetado manual: 100 notas al azar de los siete
# medios que el equipo lee y etiqueta a mano. Con esas etiquetas, 07 mide qué
# tan bien funcionan las variables que todavía no tienen etiqueta hecha a mano:
#   - habla_de_fosas: si la nota de verdad trata de fosas o restos humanos
#     (revisa el filtro de relevancia de 02);
#   - cuenta_hallazgo: si reporta el hallazgo de un sitio concreto (revisa la
#     regla de 03 y a los modelos D y E, que deciden qué notas se cuentan);
#   - y, de paso, quién encontró, la respuesta de la autoridad, fosas, cuerpos
#     y fecha en notas que no están en la base de reportajes.
# Las 262 filas de la base ya tienen etiqueta hecha a mano de quién encontró,
# respuesta, fosas, cuerpos y fecha; estas 100 notas son otras.
#
# Corre una sola vez. Si la plantilla ya existe NO la toca, para no borrar lo
# que el equipo ya llenó. Para sacar otra muestra, borrar el archivo a mano.
#
# Entrada: data/processed/notas_clasificadas.csv (salida de 04)
# Salida:  data/raw/etiquetas/etiquetado_manual.csv. Va en raw porque lo que
#          escribe el equipo es un dato original. No se publica (.gitignore):
#          trae las ligas de las notas, que pueden traer nombres.
#
# Cómo se llena (está explicado en explicacion_general.md, en 07b):
#   habla_de_fosas, cuenta_hallazgo   "si" o "no"
#   quien_encontro, respuesta_autoridad  una categoría de diccionario.csv
#   num_fosas, num_cuerpos            número, o vacío si la nota no lo dice
#   fecha_hallazgo                    AAAA-MM-DD, o vacío si no se sabe
#   comentario                        libre (sin nombres de víctimas)
#
# Estado: LISTO.

library(readr)
library(dplyr)
library(here)

# ---- Parámetros ----
archivo_notas  <- here("data", "processed", "notas_clasificadas.csv")
carpeta_salida <- here("data", "raw", "etiquetas")
archivo_salida <- file.path(carpeta_salida, "etiquetado_manual.csv")
n_notas        <- 100
semilla        <- 2026

# ---- Armar la plantilla ----
if (file.exists(archivo_salida)) {
  message("La plantilla ya existe y no se toca: ", archivo_salida)
} else {
  notas <- read_csv(archivo_notas, col_types = cols(.default = col_character()))

  # Solo notas de los siete medios que NO están en la prueba (esas ya tienen
  # etiqueta de la base). Todas pasaron el filtro de 02, cuenten o no un
  # hallazgo: así se mide también cuántas notas filtradas no sirven.
  set.seed(semilla)
  plantilla <- notas %>%
    filter(fuente != "x", en_prueba != "TRUE") %>%
    slice_sample(n = n_notas) %>%
    arrange(medio, fecha) %>%
    transmute(numero = row_number(), medio, id, fecha, link,
              habla_de_fosas = NA_character_, cuenta_hallazgo = NA_character_,
              quien_encontro = NA_character_, respuesta_autoridad = NA_character_,
              num_fosas = NA_character_, num_cuerpos = NA_character_,
              fecha_hallazgo = NA_character_, comentario = NA_character_)

  dir.create(carpeta_salida, showWarnings = FALSE)
  # na = "" deja las columnas por llenar vacías (y no con "NA") en Excel.
  write_csv(plantilla, archivo_salida, na = "")
  message("Plantilla guardada: ", archivo_salida)
}

# ---- Revisión ----
revision <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
message("Notas en la plantilla: ", nrow(revision),
        " | ya etiquetadas (cuenta_hallazgo lleno): ", sum(!is.na(revision$cuenta_hallazgo)))
print(count(revision, medio))
print(colSums(is.na(revision)))
# Muestra de 5 filas (sin liga)
set.seed(semilla)
revision %>% slice_sample(n = 5) %>% select(numero, medio, id, fecha, cuenta_hallazgo) %>% print()
