# 01f_privacidad_x.R
# Segunda revisión de privacidad de los posts de X, con Claude Sonnet 5.5.
# 01d ya cambia los nombres por "[nombre]" con regex y udpipe, y descarta las
# fichas de búsqueda; este script atrapa lo que se le haya escapado. Es una
# revisión que el equipo iba a hacer a mano.
#
# Para cada post guardado que no se haya revisado antes, Claude contesta:
#   nombres:  los nombres de personas que quedaron en el texto;
#   es_ficha: si el post es una ficha de búsqueda.
# Los nombres se cambian por "[nombre]" en data/raw/notas/notas_x_*.csv y las
# fichas se quitan. Es la segunda excepción a "no modificar raw" (la primera
# es 01e) y aplica la misma regla de privacidad de 01d. Los nombres solo se
# usan en memoria: nunca se guardan ni se imprimen.
#
# Todo va en lote (Batch API, 50% más barato). Lo ya revisado no se repite.
# Se corre cada mes desde 00_actualizar_mes.R, después de 01d y antes de 02.
#
# Entrada: data/raw/notas/notas_x_*.csv
# Salida:  los mismos archivos corregidos;
#          data/processed/revision_privacidad_x.csv (id, si traía nombre o era
#          ficha y qué se hizo; sin nombres);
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

dir_notas         <- here("data", "raw", "notas")
salida_privacidad <- here("data", "processed", "revision_privacidad_x.csv")
archivo_bitacora  <- here("data", "processed", "bitacora_claude.csv")
archivo_lote      <- here("data", "processed", "claude_revision_privacidad.json")

instrucciones <- paste(
  "Revisas posts de X sobre fosas clandestinas en México que ya pasaron por una limpieza: los nombres de personas se cambiaron por [nombre].",
  "nombres: copia exactamente, tal como aparecen, los nombres propios de personas que hayan quedado en el texto (víctimas, familiares, funcionarios o cualquier persona). No incluyas lugares, colectivos, instituciones, medios ni [nombre]. Si no queda ninguno, deja la lista vacía.",
  "es_ficha: true si el post es una ficha de búsqueda de una persona desaparecida (pide ayuda para encontrar a alguien, con sus datos o señas).",
  sep = "\n")

tipo_respuesta <- type_object(
  nombres  = type_array(type_string(), "Nombres de personas que quedaron en el texto"),
  es_ficha = type_boolean("¿Es una ficha de búsqueda?")
)

# ---- Funciones ----
# Recibe: tokens de entrada y salida. Regresa: USD en lote (la mitad).
costo_lote <- function(entrada, salida) {
  round((entrada * precio_entrada + salida * precio_salida) / 1e6 * 0.5, 4)
}

# Recibe: un vector de textos y una lista con los nombres de cada texto.
# Regresa: los textos con cada nombre cambiado por "[nombre]". fixed() busca
#          el nombre tal cual (sin regex), así un punto o paréntesis no estorba.
#          Se ignoran "nombres" de menos de 3 letras.
tapar_nombres <- function(textos, nombres) {
  for (i in seq_along(textos)) {
    for (n in nombres[[i]]) {
      if (str_length(n) >= 3) textos[i] <- str_replace_all(textos[i], fixed(n), "[nombre]")
    }
  }
  textos
}

# ---- Leer ----
archivos <- list.files(dir_notas, pattern = "^notas_x_.*\\.csv$", full.names = TRUE)
if (Sys.getenv("ANTHROPIC_API_KEY") == "" || length(archivos) == 0) {
  message("Falta ANTHROPIC_API_KEY o no hay posts de X: no hay nada que revisar.")
} else {
  posts <- do.call(rbind, lapply(archivos, function(a) {
    read_csv(a, col_types = cols(.default = col_character())) %>% select(id, titulo)
  })) %>% distinct(id, .keep_all = TRUE)
  if (file.exists(salida_privacidad)) {
    anteriores <- read_csv(salida_privacidad, col_types = cols(.default = col_character()))
  } else {
    anteriores <- tibble(id = character())
  }
  pendientes <- posts %>% filter(!id %in% anteriores$id)
  message("Posts de X guardados: ", nrow(posts), " | por revisar: ", nrow(pendientes))

  # ---- Mandar en lote ----
  if (nrow(pendientes) > 0) {
    chat <- chat_anthropic(model = modelo_claude, system_prompt = instrucciones, echo = "none",
                           params = params(reasoning_effort = "low", max_tokens = 2000))
    r <- batch_chat_structured(chat, as.list(pendientes$titulo), path = archivo_lote,
                               type = tipo_respuesta, include_tokens = TRUE)

    # ---- Corregir raw ----
    # Los nombres se quedan en memoria (r$nombres) y solo se usan para taparlos.
    con_nombre <- lengths(r$nombres) > 0
    revisados <- pendientes %>% select(id) %>%
      mutate(tenia_nombre = con_nombre, era_ficha = coalesce(r$es_ficha, FALSE),
             accion = case_when(era_ficha ~ "se quitó (ficha)", tenia_nombre ~ "se tapó el nombre",
                                TRUE ~ "sin cambios"),
             version_prompt = version_actual)
    ids_fichas     <- revisados$id[revisados$era_ficha]
    nombres_por_id <- setNames(r$nombres, pendientes$id)
    for (a in archivos) {
      datos <- read_csv(a, col_types = cols(.default = col_character())) %>% filter(!id %in% ids_fichas)
      tocar <- datos$id %in% names(nombres_por_id)[con_nombre]
      datos$titulo[tocar] <- tapar_nombres(datos$titulo[tocar], nombres_por_id[datos$id[tocar]])
      write_csv(datos, a)
    }
    write_csv(bind_rows(anteriores, revisados %>% mutate(across(everything(), as.character))),
              salida_privacidad)

    # ---- Bitácora de gasto ----
    gasto <- tibble(fecha_corrida = format(Sys.time()), modo = "revision_privacidad",
                    modelo = modelo_claude, esfuerzo = "low", version_prompt = version_actual,
                    textos = nrow(pendientes), con_respuesta = nrow(r),
                    tokens_entrada = sum(r$input_tokens, na.rm = TRUE),
                    tokens_salida = sum(r$output_tokens, na.rm = TRUE)) %>%
      mutate(usd = costo_lote(tokens_entrada, tokens_salida))
    write_csv(gasto, archivo_bitacora, append = file.exists(archivo_bitacora))
    file.remove(archivo_lote)
  }

  # ---- Revisión ----
  p <- read_csv(salida_privacidad, col_types = cols(.default = col_character()))
  message("Posts de X revisados en total: ", nrow(p))
  print(count(p, accion))
  print(colSums(is.na(p)))
  set.seed(2026)
  print(p %>% slice_sample(n = min(5, nrow(p))))   # sin texto ni nombres
  bitacora <- read_csv(archivo_bitacora, show_col_types = FALSE)
  message("Total gastado con Claude: USD ", round(sum(bitacora$usd), 4))
}
