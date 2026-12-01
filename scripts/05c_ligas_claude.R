# 05c_ligas_claude.R
# Revisa con Claude Sonnet 5.5 las ligas de las notas de los siete medios
# antes de publicarlas en el mapa. Regla del README: "Tampoco ligas cuya
# dirección traiga el nombre de una víctima". Es una revisión que el equipo
# iba a hacer a mano.
#
# Para cada liga nueva (dirección y título de la nota), Claude contesta
# nombre_victima: si trae el nombre de una víctima, de una persona
# desaparecida o asesinada, o de un familiar que la busca. Los nombres de
# funcionarios, periodistas, colectivos o lugares no cuentan. Las ligas sin
# nombre quedan como publicables y 06 las pone en el mapa.
#
# Todo va en lote (Batch API, 50% más barato). Lo ya revisado no se repite.
# Se corre cada mes desde 00_actualizar_mes.R, después de 05 y antes de 06.
#
# Entrada: data/processed/hallazgos.csv (05) y notas_clasificadas.csv (04)
# Salida:  data/processed/revision_ligas.csv (liga, si trae nombre y si se
#          puede publicar; sin nombres);
#          data/processed/bitacora_claude.csv (se le agrega una fila)
# Llave: ANTHROPIC_API_KEY en .Renviron; sin llave no hace nada.
#
# Estado: LISTO.

library(tidyverse)
library(ellmer)
library(here)

# ---- Parámetros ----
modelo_claude  <- "claude-sonnet-5-5"
version_actual <- "v1"
precio_entrada <- 2       # USD por millón de tokens (Sonnet 5.5); el lote cobra la mitad
precio_salida  <- 10

archivo_hallazgos <- here("data", "processed", "hallazgos.csv")
archivo_notas     <- here("data", "processed", "notas_clasificadas.csv")
salida_ligas      <- here("data", "processed", "revision_ligas.csv")
archivo_bitacora  <- here("data", "processed", "bitacora_claude.csv")
archivo_lote      <- here("data", "processed", "claude_revision_ligas.json")

instrucciones <- paste(
  "Revisas ligas de notas de prensa mexicanas sobre fosas clandestinas y restos humanos antes de publicarlas en un mapa.",
  "nombre_victima: true si la dirección (URL) o el título traen el nombre propio de una víctima, de una persona desaparecida o asesinada, o de un familiar que la busca.",
  "Los nombres de funcionarios, políticos, periodistas, colectivos, lugares o empresas no cuentan: en esos casos contesta false.",
  sep = "\n")

tipo_respuesta <- type_object(nombre_victima = type_boolean("¿Trae el nombre de una víctima?"))

# ---- Funciones ----
# Recibe: tokens de entrada y salida. Regresa: USD en lote (la mitad).
costo_lote <- function(entrada, salida) {
  round((entrada * precio_entrada + salida * precio_salida) / 1e6 * 0.5, 4)
}

if (Sys.getenv("ANTHROPIC_API_KEY") == "") {
  message("Falta ANTHROPIC_API_KEY: no se revisan las ligas.")
} else {
  # ---- Leer ----
  hallazgos <- read_csv(archivo_hallazgos, col_types = cols(.default = col_character()))
  titulos <- read_csv(archivo_notas, col_types = cols(.default = col_character())) %>%
    filter(fuente != "x") %>%
    distinct(link, .keep_all = TRUE) %>%
    select(link, titulo)
  # Todas las ligas de notas de medios ("liga1 | liga2"); las de X nunca se publican.
  # Regex: " \\| " = espacio, barra y espacio (la barra lleva \\ porque en
  # regex significa "o"). Atrapa el separador "liga1 | liga2".
  ligas <- tibble(link = unlist(str_split(hallazgos$urls[hallazgos$verificacion != "solo_x"], " \\| "))) %>%
    filter(!str_detect(link, "x\\.com|twitter\\.com")) %>%
    distinct() %>%
    left_join(titulos, by = "link")
  if (file.exists(salida_ligas)) {
    anteriores <- read_csv(salida_ligas, col_types = cols(.default = col_character()))
  } else {
    anteriores <- tibble(link = character())
  }
  pendientes <- ligas %>% filter(!link %in% anteriores$link)
  message("Ligas de notas de medios: ", nrow(ligas), " | por revisar: ", nrow(pendientes))

  # ---- Mandar en lote ----
  if (nrow(pendientes) > 0) {
    chat <- chat_anthropic(model = modelo_claude, system_prompt = instrucciones, echo = "none",
                           params = params(reasoning_effort = "low", max_tokens = 2000))
    prompts <- as.list(paste0("Dirección: ", pendientes$link, "\nTítulo: ",
                              coalesce(pendientes$titulo, "(sin título)")))
    r <- batch_chat_structured(chat, prompts, path = archivo_lote, type = tipo_respuesta,
                               include_tokens = TRUE)
    nuevas <- pendientes %>% select(link) %>%
      mutate(nombre_victima = r$nombre_victima, publicable = !nombre_victima,
             version_prompt = version_actual) %>%
      filter(!is.na(nombre_victima)) %>%
      mutate(across(everything(), as.character))
    write_csv(bind_rows(anteriores, nuevas), salida_ligas)

    gasto <- tibble(fecha_corrida = format(Sys.time()), modo = "revision_ligas",
                    modelo = modelo_claude, esfuerzo = "low", version_prompt = version_actual,
                    textos = nrow(pendientes), con_respuesta = nrow(nuevas),
                    tokens_entrada = sum(r$input_tokens, na.rm = TRUE),
                    tokens_salida = sum(r$output_tokens, na.rm = TRUE)) %>%
      mutate(usd = costo_lote(tokens_entrada, tokens_salida))
    write_csv(gasto, archivo_bitacora, append = file.exists(archivo_bitacora))
    file.remove(archivo_lote)
  }

  # ---- Revisión ----
  l <- read_csv(salida_ligas, col_types = cols(.default = col_character()))
  message("Ligas revisadas: ", nrow(l), " | publicables: ", sum(l$publicable == "TRUE"),
          " | con nombre de víctima (no se publican): ", sum(l$nombre_victima == "TRUE"))
  print(colSums(is.na(l)))
  set.seed(2026)
  print(l %>% slice_sample(n = min(5, nrow(l))) %>% select(nombre_victima, publicable, version_prompt))
  bitacora <- read_csv(archivo_bitacora, show_col_types = FALSE)
  message("Total gastado con Claude: USD ", round(sum(bitacora$usd), 4))
}
