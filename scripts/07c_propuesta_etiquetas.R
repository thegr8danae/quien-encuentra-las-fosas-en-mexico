# 07c_propuesta_etiquetas.R
# Propuesta de etiquetas para las 100 notas de 07b. El modelo E (Claude Opus
# 5.5, API de Anthropic) lee cada nota y llena las mismas columnas que llena
# el equipo. La propuesta se escribe en los 4 archivos de etiquetado, y cada
# integrante la revisa: lee la nota en su liga, corrige lo que esté mal y pone
# "si" en la columna revisado. 07 solo cuenta las filas con revisado = "si".
#
# Por qué E y no D: D (Sonnet) es el modelo que se está midiendo. E es otro
# modelo, aunque de la misma empresa, así que puede fallar en las mismas
# notas. Eso y que ver la propuesta antes de leer puede hacer que uno la
# acepte aunque tenga dudas (sesgo de anclaje) se dicen en el reporte.
#
# Lo que ya tiene propuesta con la misma version_prompt no se vuelve a mandar.
# Una fila que el equipo ya empezó a llenar (o ya marcó como revisada) no se
# toca nunca.
# Privacidad: se manda el texto de la nota, como en 04b, pero solo se guardan
# categorías, números, la fecha y el nombre del municipio.
#
# Entradas: data/processed/etiquetado_muestra.csv (07b: id de cada nota)
#           data/processed/notas_clasificadas.csv  (04: fecha y texto)
#           data/raw/etiquetas/etiquetado_1.csv a _4.csv (07b)
# Salidas:  data/processed/etiquetado_propuesta.csv (lo que propuso E, sin cambios;
#           07 lo compara con lo revisado para contar cuántas se corrigieron)
#           data/raw/etiquetas/etiquetado_1.csv a _4.csv con la propuesta y la
#           columna revisado vacía
#           una fila en data/processed/bitacora_claude.csv (tokens y USD)
# Tope de gasto: el mismo de 04b para Opus (USD 30, variable CLAUDE_TOPE_USD).
# Llave: ANTHROPIC_API_KEY en .Renviron.
#
# Estado: LISTO.

library(tidyverse)
library(ellmer)       # chat_anthropic() y parallel_chat_structured(), como en 04b
library(here)

# ---- Parámetros ----
modelo_claude  <- "claude-opus-5-5"     # modelo E
precio_entrada <- 4                     # USD por millón de tokens (diciembre de 2026)
precio_salida  <- 20
# Esfuerzo de razonamiento. En 04b E usó "low" para leer miles de notas; aquí
# son 100 y la propuesta sirve de referencia, así que piensa más.
esfuerzo       <- "high"
version_actual <- "etiq_v1"             # si se cambian las instrucciones, subir a "etiq_v2"
tope_usd       <- as.numeric(Sys.getenv("CLAUDE_TOPE_USD", "30"))
# Para probar con pocas notas: Sys.setenv(ETIQ_N = "3"). Vacío = todas las pendientes.
n_maximo       <- as.numeric(Sys.getenv("ETIQ_N", "Inf"))
# Tokens por nota para estimar el costo antes de mandar: unos 3.5 caracteres
# por token de entrada y, para la salida (con lo que piensa), un tope alto.
caracteres_por_token <- 3.5
salida_estimada      <- 5000
semilla        <- 2026

archivo_muestra   <- here("data", "processed", "etiquetado_muestra.csv")
archivo_notas     <- here("data", "processed", "notas_clasificadas.csv")
archivo_propuesta <- here("data", "processed", "etiquetado_propuesta.csv")
archivo_bitacora  <- here("data", "processed", "bitacora_claude.csv")
archivos_etiq     <- here("data", "raw", "etiquetas", paste0("etiquetado_", 1:4, ".csv"))
columnas_etiqueta <- c("reporta_hallazgo", "quien_encontro", "respuesta_autoridad",
                       "num_fosas", "num_cuerpos", "fecha_hallazgo", "municipio")

# Categorías permitidas (data/raw/reportajes/diccionario.csv), las mismas de 07b
categorias_quien <- c("colectivo", "conjunto", "autoridad",
                      "ciudadano_denuncia", "no_especificado")
categorias_respuesta <- c("acudio_proceso", "acudio_con_retraso", "no_acudio",
                          "colectivo_proceso_solo", "amenazas_criminalizacion",
                          "minimizo_nego", "no_especificado")

# ---- Instrucciones para el modelo ----
# Son las mismas reglas que sigue el equipo (explicacion_general.md, en 07b),
# con las definiciones del diccionario.
instrucciones <- paste(
  "Etiquetas notas de prensa de México sobre fosas clandestinas y restos humanos. Tu etiqueta es una propuesta que después revisa una persona.",
  "Contesta solo con lo que dice la nota; no adivines. Si la nota habla de varios hallazgos, etiqueta el principal (el del título).",
  "",
  "reporta_hallazgo: si = la nota reporta el hallazgo de un sitio concreto (fosa clandestina, restos humanos, osamentas, crematorio o campo de exterminio) con un lugar o una fecha. no = es opinión, aniversario, cifras generales, marcha, juicio o no trata de fosas.",
  "",
  "Los campos que siguen se llenan solo si reporta_hallazgo es si; si es no, déjalos vacíos.",
  "quien_encontro: colectivo = un colectivo de familias buscadoras hizo el hallazgo; conjunto = búsqueda coordinada entre un colectivo y la autoridad; autoridad = fiscalía, policía, ejército, Guardia Nacional o comisión de búsqueda, sin colectivo; ciudadano_denuncia = vecinos, trabajadores o una denuncia anónima; no_especificado = la nota no lo dice.",
  "respuesta_autoridad: acudio_proceso = la autoridad acudió y procesó el sitio; acudio_con_retraso = acudió tarde (horas o días después); no_acudio = no acudió; colectivo_proceso_solo = el colectivo procesó el sitio sin la autoridad; amenazas_criminalizacion = hubo amenazas o criminalización contra las buscadoras; minimizo_nego = la autoridad negó o minimizó el hallazgo; no_especificado = la nota no lo dice. Si hay varias, elige la más grave en este orden: minimizo_nego, amenazas_criminalizacion, no_acudio, colectivo_proceso_solo, acudio_con_retraso, acudio_proceso.",
  "num_fosas y num_cuerpos: el número que dice la nota para el hallazgo principal; vacío si no lo dice. No cuentes fragmentos sueltos como cuerpos.",
  "fecha_hallazgo: AAAA-MM-DD si la nota permite saberla (puedes usar la fecha de publicación para traducir 'ayer' o 'el lunes'); vacío si no.",
  "municipio: solo el nombre del municipio o alcaldía del hallazgo, sin el estado; vacío si la nota no lo dice.",
  "Nunca escribas nombres de personas en ningún campo.",
  sep = "\n"
)

# Forma de la respuesta. required = FALSE deja vacío lo que la nota no dice.
tipo_respuesta <- type_object(
  reporta_hallazgo    = type_enum(c("si", "no"), "¿Reporta el hallazgo de un sitio concreto?"),
  quien_encontro      = type_enum(categorias_quien, "Quién hizo el hallazgo", required = FALSE),
  respuesta_autoridad = type_enum(categorias_respuesta, "Qué hizo la autoridad", required = FALSE),
  num_fosas           = type_integer("Número de fosas, si la nota lo dice", required = FALSE),
  num_cuerpos         = type_integer("Número de cuerpos, si la nota lo dice", required = FALSE),
  fecha_hallazgo      = type_string("Fecha del hallazgo AAAA-MM-DD, si se sabe", required = FALSE),
  municipio           = type_string("Municipio del hallazgo, si la nota lo dice", required = FALSE)
)

# ---- Funciones ----
# Recibe: tokens de entrada y de salida. Regresa: el costo en USD.
costo_usd <- function(entrada, salida) {
  round((entrada * precio_entrada + salida * precio_salida) / 1e6, 4)
}

# Recibe: un vector de fechas que escribió el modelo.
# Regresa: las que tienen forma AAAA-MM-DD; las demás, NA (igual que en 04b).
limpiar_fecha <- function(x) {
  if_else(str_detect(coalesce(x, ""), "^\\d{4}-\\d{2}-\\d{2}$"), x, NA_character_)
}

# ---- Leer datos ----
muestra <- read_csv(archivo_muestra, col_types = cols(.default = col_character()))
notas   <- read_csv(archivo_notas, col_types = cols(.default = col_character())) %>%
  select(medio, id, fecha, texto, titulo)
if (file.exists(archivo_propuesta)) {
  anteriores <- read_csv(archivo_propuesta, col_types = cols(.default = col_character()))
} else {
  anteriores <- tibble(id_etiqueta = character(), version_prompt = character())
}
hechas <- anteriores %>% filter(version_prompt == version_actual)

pendientes <- muestra %>%
  anti_join(hechas, by = "id_etiqueta") %>%
  left_join(notas, by = c("medio", "id")) %>%
  head(n_maximo)
stopifnot(!any(is.na(coalesce(pendientes$texto, pendientes$titulo))))
message("Notas en la muestra: ", nrow(muestra), " | ya tenían propuesta: ", nrow(hechas),
        " | por mandar: ", nrow(pendientes))

# ---- Revisar el tope de gasto ----
# Lo gastado con Opus sale de la bitácora (incluye 04b). Lo que costaría esta
# corrida se estima con el largo de las notas, más 20% de margen.
gastado <- 0
if (file.exists(archivo_bitacora)) {
  bitacora <- read_csv(archivo_bitacora, show_col_types = FALSE)
  gastado  <- sum(bitacora$usd[bitacora$modelo == modelo_claude])
}
entrada_estimada <- sum(nchar(coalesce(pendientes$texto, pendientes$titulo))) / caracteres_por_token +
  nrow(pendientes) * nchar(instrucciones) / caracteres_por_token
estimado <- 1.2 * costo_usd(entrada_estimada, nrow(pendientes) * salida_estimada)
message("Gastado con Opus: USD ", round(gastado, 2), " | esta corrida costaría hasta unos USD ",
        round(estimado, 2), " | tope: USD ", tope_usd)
if (gastado + estimado > tope_usd) {
  stop("Con esta corrida se pasaría del tope de USD ", tope_usd, ". No se mandó nada.", call. = FALSE)
}

# ---- Mandar al modelo ----
# Varias llamadas a la vez (parallel_chat_structured), con respuesta inmediata.
# Una nota que falle sale vacía y se vuelve a mandar en la siguiente corrida.
resultados <- NULL
if (nrow(pendientes) > 0) {
  if (Sys.getenv("ANTHROPIC_API_KEY") == "") stop("Falta ANTHROPIC_API_KEY en .Renviron (ver README).", call. = FALSE)
  chat <- chat_anthropic(model = modelo_claude, system_prompt = instrucciones, echo = "none",
                         params = params(reasoning_effort = esfuerzo, max_tokens = 16000))
  prompts <- as.list(paste0("Fecha de publicación: ", pendientes$fecha, "\n\n",
                            coalesce(pendientes$texto, pendientes$titulo)))
  resultados <- parallel_chat_structured(chat, prompts, type = tipo_respuesta,
                                         include_tokens = TRUE, on_error = "continue")
}

# ---- Guardar la propuesta ----
if (!is.null(resultados)) {
  nuevas <- pendientes %>%
    select(id_etiqueta, medio, id) %>%
    bind_cols(as_tibble(resultados)) %>%
    filter(!is.na(reporta_hallazgo)) %>%
    transmute(id_etiqueta, medio, id, version_prompt = version_actual, modelo = modelo_claude,
              esfuerzo, reporta_hallazgo,
              # Si dijo que no hay hallazgo, quién y respuesta quedan vacíos.
              quien_encontro = if_else(reporta_hallazgo == "si", quien_encontro, NA_character_),
              respuesta_autoridad = if_else(reporta_hallazgo == "si", respuesta_autoridad, NA_character_),
              num_fosas, num_cuerpos, fecha_hallazgo = limpiar_fecha(fecha_hallazgo),
              municipio = str_squish(municipio)) %>%
    mutate(across(everything(), as.character))
  todas <- bind_rows(nuevas, anteriores) %>%
    distinct(id_etiqueta, version_prompt, .keep_all = TRUE) %>%
    arrange(id_etiqueta)
  write_csv(todas, archivo_propuesta, na = "")

  gasto <- tibble(fecha_corrida = format(Sys.time()), modo = "etiquetado", modelo = modelo_claude,
                  esfuerzo, version_prompt = version_actual, textos = nrow(pendientes),
                  con_respuesta = nrow(nuevas),
                  tokens_entrada = sum(resultados$input_tokens, na.rm = TRUE),
                  tokens_salida = sum(resultados$output_tokens, na.rm = TRUE)) %>%
    mutate(usd = costo_usd(tokens_entrada, tokens_salida))
  write_csv(gasto, archivo_bitacora, append = file.exists(archivo_bitacora))
}

# ---- Escribir la propuesta en los archivos del equipo ----
# Solo se llenan las filas que siguen vacías. Se agrega la columna revisado
# (vacía) al final. write_excel_csv() es write_csv() con una marca al inicio
# para que Excel lea bien los acentos.
propuesta <- read_csv(archivo_propuesta, col_types = cols(.default = col_character())) %>%
  filter(version_prompt == version_actual) %>%
  select(id_etiqueta, all_of(columnas_etiqueta))
for (archivo in archivos_etiq) {
  equipo <- read_csv(archivo, col_types = cols(.default = col_character()))
  if (!"revisado" %in% names(equipo)) equipo$revisado <- NA_character_
  # Una fila está vacía si no tiene ninguna etiqueta, ni comentario, ni revisado.
  vacia <- rowSums(!is.na(equipo[, c(columnas_etiqueta, "comentario", "revisado")])) == 0
  con_propuesta <- equipo %>%
    select(id_etiqueta) %>%
    left_join(propuesta, by = "id_etiqueta")
  for (columna in columnas_etiqueta) {
    equipo[[columna]][vacia] <- con_propuesta[[columna]][vacia]
  }
  equipo %>%
    relocate(revisado, .after = last_col()) %>%
    write_excel_csv(archivo, na = "")
  message(basename(archivo), ": ", sum(vacia & !is.na(con_propuesta$reporta_hallazgo)),
          " filas con propuesta nueva | ya trabajadas por el equipo (no se tocaron): ", sum(!vacia))
}

# ---- Revisión ----
final <- read_csv(archivo_propuesta, col_types = cols(.default = col_character())) %>%
  filter(version_prompt == version_actual) %>%
  left_join(muestra %>% select(id_etiqueta, grupo), by = "id_etiqueta")
message("Notas con propuesta: ", nrow(final), " de ", nrow(muestra))
print(count(final, grupo, reporta_hallazgo))
print(count(final, quien_encontro))
print(count(final, respuesta_autoridad))
print(colSums(is.na(final)))
# Muestra de 5 filas (sin título, texto ni liga)
set.seed(semilla)
final %>%
  slice_sample(n = min(5, nrow(final))) %>%
  select(id_etiqueta, grupo, all_of(columnas_etiqueta)) %>%
  print()
bitacora <- read_csv(archivo_bitacora, show_col_types = FALSE)
if (!is.null(resultados)) {
  message("Gasto de esta corrida: USD ", tail(bitacora$usd, 1), " | tokens por nota: entrada ",
          round(tail(bitacora$tokens_entrada, 1) / max(1, tail(bitacora$textos, 1))),
          ", salida ", round(tail(bitacora$tokens_salida, 1) / max(1, tail(bitacora$textos, 1))))
}
message("Gastado con Opus: USD ", round(sum(bitacora$usd[bitacora$modelo == modelo_claude]), 2),
        " (tope USD ", tope_usd, ") | total con Claude: USD ", round(sum(bitacora$usd), 2))
