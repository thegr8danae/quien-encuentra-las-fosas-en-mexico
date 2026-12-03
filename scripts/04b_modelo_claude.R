# 04b_modelo_claude.R
# Modelos D y E: un modelo de Claude (API de Anthropic) lee cada nota o post y
# contesta en JSON, con categorías fijas:
#   - quien_encontro y respuesta_autoridad (las categorías del diccionario);
#   - cuenta_hallazgo: si el texto reporta el hallazgo de un sitio concreto;
#   - num_fosas, num_cuerpos y si la cifra es acumulada;
#   - fecha_hallazgo, si el texto la dice.
# Hay dos modelos con las mismas instrucciones (variable de entorno CLAUDE_MODELO):
#   D  Claude Sonnet 5.5. Es la columna final porque le ganó a A.
#   E  Claude Opus 5.5, el modelo más grande. Se compara con D en 07 con la
#      misma regla (quién, respuesta y negativas); no le ganó, así que D se queda.
# Se comparan con A, B y C en 07 (la regla está en explicacion_general.md, en 04b).
#
# Modos (variable de entorno CLAUDE_MODO):
#   piloto  20 textos de la prueba (10 notas y 10 posts), uno por uno. Sirve
#           para medir el costo real y revisar que el JSON salga bien.
#   prueba  todos los textos de la prueba (notas y posts de X), en lote.
#   todo    además, todas las notas y posts que cuentan un hallazgo, en lote.
# El lote (Batch API) cuesta 50% menos y puede tardar hasta 24 horas. Si se
# interrumpe, se vuelve a correr el script y recoge los resultados sin cobrar
# de nuevo (ellmer guarda el estado en archivo_lote).
#
# Lo que ya tiene respuesta con la misma version_prompt no se vuelve a mandar.
# Privacidad: se manda el texto de la nota, que ya es público, pero solo se
# guardan categorías, números y fechas: nunca nombres ni texto.
#
# Entrada: data/processed/notas_extraidas.csv (de 03) y prueba_modelo.csv (de
#          la corrida anterior de 04, para saber qué textos son de la prueba)
# Salida:  data/processed/notas_claude.csv (modelo D) o notas_opus.csv (modelo E)
#          data/processed/bitacora_claude.csv (tokens y USD de cada corrida)
# Tope de gasto: antes de mandar textos calcula cuánto costarían; si con eso
# el modelo se pasa de tope_usd, se detiene sin mandar nada.
# Llave: ANTHROPIC_API_KEY en .Renviron (ellmer la lee sola con Sys.getenv()).
#
# Estado: LISTO.

library(tidyverse)
library(ellmer)       # chat_anthropic(), como chat_ollama() del modelo B
library(here)

# ---- Parámetros ----
# El modo se cambia sin editar el script: Sys.setenv(CLAUDE_MODO = "prueba").
modo           <- Sys.getenv("CLAUDE_MODO", "piloto")
letra_modelo   <- Sys.getenv("CLAUDE_MODELO", "D")   # "D" (Sonnet) o "E" (Opus)
# Esfuerzo de razonamiento: "low" piensa poco y es más barato; "medium" y
# "high" piensan más. Para clasificar, "low" suele bastar; el piloto lo mide.
esfuerzo       <- Sys.getenv("CLAUDE_ESFUERZO", "low")
version_actual <- "v1"      # si se cambian las instrucciones, subir a "v2"
n_piloto       <- 20
semilla        <- 2026
# En modo lote: TRUE espera a que termine; FALSE solo lo manda (o lo revisa).
esperar_lote   <- Sys.getenv("CLAUDE_ESPERAR", "TRUE") == "TRUE"

# Los dos modelos: nombre en la API, precios en USD por millón de tokens
# (noviembre de 2026) y archivo donde se guardan sus respuestas. El lote cobra
# la mitad. ellmer todavía no trae el precio de estos modelos, así que el
# costo se calcula aquí. Opus cuesta el doble que Sonnet.
modelos_claude <- tribble(
  ~letra, ~modelo,             ~precio_entrada, ~precio_salida, ~archivo,
  "D",    "claude-sonnet-5-5", 2,               10,             "notas_claude.csv",
  "E",    "claude-opus-5-5",   4,               20,             "notas_opus.csv"
)
descuento_lote <- 0.5
# Tope de gasto de ESTE modelo en USD (suma de sus corridas en la bitácora).
# Por defecto son USD 30 por modelo. Se cambia sin editar: CLAUDE_TOPE_USD.
tope_usd <- as.numeric(Sys.getenv("CLAUDE_TOPE_USD", "30"))

elegido <- modelos_claude[modelos_claude$letra == letra_modelo, ]
if (nrow(elegido) != 1) stop("CLAUDE_MODELO tiene que ser D o E.", call. = FALSE)
modelo_claude  <- elegido$modelo
precio_entrada <- elegido$precio_entrada
precio_salida  <- elegido$precio_salida
# Las columnas de respuesta terminan en la letra del modelo: quien_d, quien_e...
sufijo         <- paste0("_", str_to_lower(letra_modelo))

archivo_notas    <- here("data", "processed", "notas_extraidas.csv")   # sale de 03
archivo_prueba   <- here("data", "processed", "prueba_modelo.csv")
archivo_salida   <- here("data", "processed", elegido$archivo)
archivo_bitacora <- here("data", "processed", "bitacora_claude.csv")
archivo_lote     <- here("data", "processed",
                         paste0("claude_lote_", str_to_lower(letra_modelo), "_", modo, "_",
                                version_actual, ".json"))

# Categorías permitidas (data/raw/reportajes/diccionario.csv)
categorias_quien <- c("colectivo", "conjunto", "autoridad",
                      "ciudadano_denuncia", "no_especificado")
categorias_respuesta <- c("acudio_proceso", "acudio_con_retraso", "no_acudio",
                          "colectivo_proceso_solo", "amenazas_criminalizacion",
                          "minimizo_nego", "no_especificado")

# ---- Instrucciones para el modelo ----
# Las mismas definiciones del diccionario y del modelo B, más las reglas de
# las cifras. Van en el "system prompt", que es igual en todas las llamadas
# (así la API las guarda en caché y las cobra más barato).
instrucciones <- paste(
  "Clasificas notas de prensa y posts de X de México sobre hallazgos de fosas clandestinas y restos humanos.",
  "Contesta solo con lo que dice el texto; no adivines. Si habla de varios hallazgos, contesta sobre el principal (el del título o el más reciente).",
  "",
  "cuenta_hallazgo: true si el texto reporta el hallazgo de un sitio concreto (fosa clandestina, restos humanos, osamentas, crematorio o campo de exterminio) con un lugar o una fecha. false si solo toca el tema: opinión, cifras generales, aniversarios, marchas o juicios sin un hallazgo concreto.",
  "",
  "quien_encontro: colectivo = un colectivo de familias buscadoras hizo el hallazgo; conjunto = búsqueda coordinada entre un colectivo y la autoridad; autoridad = fiscalía, policía, ejército, Guardia Nacional o comisión de búsqueda, sin colectivo; ciudadano_denuncia = vecinos, trabajadores o una denuncia anónima; no_especificado = el texto no lo dice.",
  "",
  "respuesta_autoridad: acudio_proceso = la autoridad acudió y procesó el sitio; acudio_con_retraso = acudió tarde (horas o días después); no_acudio = no acudió; colectivo_proceso_solo = el colectivo procesó el sitio sin la autoridad; amenazas_criminalizacion = hubo amenazas o criminalización contra las buscadoras; minimizo_nego = la autoridad negó o minimizó el hallazgo (por ejemplo, dijo que no era una fosa o que eran restos de animales); no_especificado = el texto no lo dice. Si hay varias, elige la más grave en este orden: minimizo_nego, amenazas_criminalizacion, no_acudio, colectivo_proceso_solo, acudio_con_retraso, acudio_proceso.",
  "",
  "num_fosas: número de fosas del hallazgo principal, solo si el texto lo dice; si no, déjalo vacío. num_cuerpos: cuerpos u osamentas completas (personas), solo si el texto lo dice; no cuentes fragmentos sueltos como cuerpos. cifra_acumulada: true si la cifra es un total de varios días de excavación o de varios hallazgos; false si es de un solo hallazgo; vacío si no hay cifra.",
  "",
  "fecha_hallazgo: fecha del hallazgo en formato AAAA-MM-DD, solo si el texto permite saberla (puedes usar la fecha de publicación para traducir 'ayer' o 'el lunes'); si no, déjalo vacío.",
  sep = "\n"
)

# Forma de la respuesta: un JSON con estos campos. required = FALSE deja que
# el modelo deje vacío un campo que el texto no dice (sale NA en R).
tipo_respuesta <- type_object(
  cuenta_hallazgo     = type_boolean("¿Reporta un hallazgo concreto?"),
  quien_encontro      = type_enum(categorias_quien, "Quién hizo el hallazgo"),
  respuesta_autoridad = type_enum(categorias_respuesta, "Qué hizo la autoridad"),
  num_fosas           = type_integer("Número de fosas, si el texto lo dice", required = FALSE),
  num_cuerpos         = type_integer("Número de cuerpos u osamentas, si el texto lo dice", required = FALSE),
  cifra_acumulada     = type_boolean("¿La cifra es un total acumulado?", required = FALSE),
  fecha_hallazgo      = type_string("Fecha del hallazgo AAAA-MM-DD, si se sabe", required = FALSE)
)

# ---- Funciones ----
# Recibe: tokens de entrada y de salida, y si fue en lote (TRUE/FALSE).
# Regresa: el costo en USD con los precios de arriba.
costo_usd <- function(entrada, salida, lote) {
  usd <- (entrada * precio_entrada + salida * precio_salida) / 1e6
  if (lote) usd <- usd * descuento_lote
  round(usd, 4)
}

# Recibe: una tabla de notas (fecha, fuente, texto, titulo).
# Regresa: una lista de textos, uno por nota, para mandar al modelo. Cada uno
#          lleva la fecha de publicación (para traducir "ayer") y si es nota o post.
armar_prompts <- function(datos) {
  tipo  <- if_else(datos$fuente == "x", "post de X", "nota de prensa")
  texto <- coalesce(datos$texto, datos$titulo)
  as.list(paste0("Fecha de publicación: ", datos$fecha, "\nTipo de texto: ", tipo,
                 "\n\n", texto))
}

# Recibe: un vector de fechas que escribió el modelo.
# Regresa: las que tienen forma AAAA-MM-DD; las demás, NA.
# Regex: ^\d{4}-\d{2}-\d{2}$ = cuatro dígitos, guion, dos, guion, dos y nada
#        más. Atrapa "2025-03-07"; no atrapa "7 de marzo" ni "2025-3-7".
limpiar_fecha <- function(x) {
  if_else(str_detect(coalesce(x, ""), "^\\d{4}-\\d{2}-\\d{2}$"), x, NA_character_)
}

# ---- Leer datos ----
notas  <- read_csv(archivo_notas, col_types = cols(.default = col_character()))
prueba <- read_csv(archivo_prueba, col_types = cols(.default = col_character()))

# Respuestas anteriores. Solo cuentan las de la misma versión de instrucciones.
if (file.exists(archivo_salida)) {
  anteriores <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
} else {
  anteriores <- tibble(medio = character(), id = character(), version_prompt = character())
}
hechas <- anteriores %>% filter(version_prompt == version_actual)

# ---- Elegir qué textos mandar ----
# Textos de la prueba: los que tienen etiqueta hecha a mano (menos las citas,
# que no son notas). En "todo" se suman las notas y posts que cuentan un hallazgo.
ids_prueba <- prueba %>%
  filter(texto_usado %in% c("nota_completa", "mismo_hallazgo", "x_mismo_hallazgo")) %>%
  distinct(medio, id)

if (modo == "piloto") {
  set.seed(semilla)
  candidatas <- notas %>%
    semi_join(ids_prueba, by = c("medio", "id")) %>%
    group_by(fuente) %>%
    slice_sample(n = n_piloto / 2) %>%
    ungroup()
} else if (modo == "prueba") {
  candidatas <- notas %>% semi_join(ids_prueba, by = c("medio", "id"))
} else if (modo == "todo") {
  candidatas <- notas %>%
    filter(menciona_hallazgo == "TRUE" | paste(medio, id) %in% paste(ids_prueba$medio, ids_prueba$id))
} else {
  stop("CLAUDE_MODO tiene que ser piloto, prueba o todo.", call. = FALSE)
}

pendientes <- candidatas %>% anti_join(hechas, by = c("medio", "id"))
message("Modelo ", letra_modelo, " (", modelo_claude, ") | modo: ", modo, " | esfuerzo: ", esfuerzo,
        " | textos elegidos: ", nrow(candidatas),
        " | ya tenían respuesta: ", nrow(candidatas) - nrow(pendientes),
        " | por mandar: ", nrow(pendientes))

# ---- Revisar el tope de gasto ----
# Lo gastado con este modelo sale de la bitácora. Lo que costaría esta corrida
# se calcula con los tokens por texto de sus corridas anteriores (el piloto los
# mide), más 20% de margen. Si no hay corridas anteriores, solo deja correr el
# piloto (20 textos, unos centavos).
if (file.exists(archivo_bitacora)) {
  anteriores_gasto <- read_csv(archivo_bitacora, show_col_types = FALSE) %>%
    filter(modelo == modelo_claude)
} else {
  anteriores_gasto <- tibble(usd = numeric(), textos = numeric(),
                             tokens_entrada = numeric(), tokens_salida = numeric())
}
gastado <- sum(anteriores_gasto$usd)
# Para medir tokens por texto solo sirven las corridas de este script (las de
# 01f, 05b y 05c mandan otras instrucciones y otros textos).
corridas_clasificar <- anteriores_gasto %>% filter(modo %in% c("piloto", "prueba", "todo"))
if (nrow(corridas_clasificar) == 0 && modo != "piloto") {
  stop("Primero corre el piloto de este modelo para medir cuánto cuesta cada texto.",
       call. = FALSE)
}
if (nrow(corridas_clasificar) > 0 && nrow(pendientes) > 0) {
  entrada_por_texto <- sum(corridas_clasificar$tokens_entrada) / sum(corridas_clasificar$textos)
  salida_por_texto  <- sum(corridas_clasificar$tokens_salida) / sum(corridas_clasificar$textos)
  estimado <- 1.2 * costo_usd(nrow(pendientes) * entrada_por_texto,
                              nrow(pendientes) * salida_por_texto, lote = modo != "piloto")
  message("Gastado con este modelo: USD ", round(gastado, 2), " | esta corrida costaría unos USD ",
          round(estimado, 2), " | tope: USD ", tope_usd)
  if (gastado + estimado > tope_usd) {
    stop("Con esta corrida se pasaría del tope de USD ", tope_usd, ". No se mandó nada.",
         call. = FALSE)
  }
}

# ---- Mandar al modelo ----
# chat_anthropic() lee ANTHROPIC_API_KEY de .Renviron. reasoning_effort fija
# el esfuerzo de razonamiento; max_tokens es el tope de la respuesta (con lo
# que piensa). El piloto usa parallel_chat_structured(): varias llamadas a la
# vez, con respuesta inmediata. "prueba" y "todo" usan el lote.
if (nrow(pendientes) > 0 && Sys.getenv("ANTHROPIC_API_KEY") == "") {
  stop("Falta ANTHROPIC_API_KEY en .Renviron (ver README).", call. = FALSE)
}
chat <- chat_anthropic(model = modelo_claude, system_prompt = instrucciones, echo = "none",
                       params = params(reasoning_effort = esfuerzo, max_tokens = 4000))

if (nrow(pendientes) == 0) {
  resultados <- NULL
  message("No hay textos pendientes.")
} else if (modo == "piloto") {
  resultados <- parallel_chat_structured(chat, armar_prompts(pendientes), type = tipo_respuesta,
                                         include_tokens = TRUE, on_error = "continue")
} else {
  resultados <- batch_chat_structured(chat, armar_prompts(pendientes), path = archivo_lote,
                                      type = tipo_respuesta, wait = esperar_lote,
                                      include_tokens = TRUE)
  if (is.null(resultados)) {
    stop("El lote sigue en proceso. Vuelve a correr el script más tarde: ",
         "recoge los resultados sin cobrar de nuevo.", call. = FALSE)
  }
}

# ---- Guardar ----
# Una fila por texto. Las que fallaron (sin quien_d) no se guardan y se
# vuelven a intentar en la siguiente corrida.
if (!is.null(resultados)) {
  nuevas <- pendientes %>%
    select(medio, id) %>%
    bind_cols(as_tibble(resultados)) %>%
    transmute(medio, id, version_prompt = version_actual, modelo = modelo_claude, esfuerzo,
              cuenta_hallazgo, quien = quien_encontro, respuesta = respuesta_autoridad,
              num_fosas, num_cuerpos, cifra_acumulada,
              fecha_hallazgo = limpiar_fecha(fecha_hallazgo),
              tokens_entrada = input_tokens, tokens_salida = output_tokens) %>%
    filter(!is.na(quien)) %>%
    # rename_with() le pega la letra del modelo a las columnas de respuesta:
    # "quien" -> "quien_d" (Sonnet) o "quien_e" (Opus).
    rename_with(~ paste0(.x, sufijo),
                c(cuenta_hallazgo, quien, respuesta, num_fosas, num_cuerpos,
                  cifra_acumulada, fecha_hallazgo)) %>%
    mutate(across(everything(), as.character))

  # Las nuevas van primero: si un texto ya estaba, se queda la respuesta nueva.
  todas <- bind_rows(nuevas, anteriores) %>%
    distinct(medio, id, version_prompt, .keep_all = TRUE)
  write_csv(todas, archivo_salida)

  # Bitácora de gasto (una fila por corrida, como la de X)
  lote <- modo != "piloto"
  gasto <- tibble(fecha_corrida = format(Sys.time()), modo, modelo = modelo_claude, esfuerzo,
                  version_prompt = version_actual, textos = nrow(pendientes),
                  con_respuesta = nrow(nuevas),
                  tokens_entrada = sum(resultados$input_tokens, na.rm = TRUE),
                  tokens_salida = sum(resultados$output_tokens, na.rm = TRUE)) %>%
    mutate(usd = costo_usd(tokens_entrada, tokens_salida, lote))
  write_csv(gasto, archivo_bitacora, append = file.exists(archivo_bitacora))

  # El lote ya se recogió: se borra su estado para que la próxima corrida
  # (con otros textos pendientes) empiece limpia.
  if (lote && file.exists(archivo_lote)) file.remove(archivo_lote)
}

# ---- Revisión ----
# Para revisar se le quita la letra a las columnas ("quien_e" -> "quien"), así
# el mismo código sirve para D y para E. str_remove() con "_e$" quita "_e" solo
# al final del nombre: "quien_e" -> "quien", pero "tokens_entrada" no cambia.
final <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
final_sin_letra <- final %>% rename_with(~ str_remove(.x, paste0(sufijo, "$")))
message("Textos con respuesta del modelo ", letra_modelo, ": ", nrow(final),
        " | de esta versión (", version_actual, "): ", sum(final$version_prompt == version_actual))
print(colSums(is.na(final)))

# Muestra de 5 filas (sin título, texto ni liga)
set.seed(semilla)
final_sin_letra %>%
  slice_sample(n = min(5, nrow(final))) %>%
  select(medio, cuenta_hallazgo, quien, respuesta, num_fosas, num_cuerpos,
         cifra_acumulada, fecha_hallazgo) %>%
  print()

# Gasto: esta corrida (si mandó algo), este modelo y el total
bitacora <- read_csv(archivo_bitacora, show_col_types = FALSE)
if (!is.null(resultados)) {
  message("Gasto de esta corrida: USD ", tail(bitacora$usd, 1))
  message("Tokens por texto en esta corrida: entrada ",
          round(tail(bitacora$tokens_entrada, 1) / max(1, tail(bitacora$textos, 1))),
          " | salida ", round(tail(bitacora$tokens_salida, 1) / max(1, tail(bitacora$textos, 1))))
}
message("Gastado con ", modelo_claude, ": USD ",
        round(sum(bitacora$usd[bitacora$modelo == modelo_claude]), 4),
        " (tope USD ", tope_usd, ") | total con Claude: USD ", round(sum(bitacora$usd), 4))

# Acierto rápido contra la etiqueta hecha a mano, comparado con A y B en
# los mismos textos (la evaluación completa va en 07).
prueba %>%
  filter(texto_usado %in% c("nota_completa", "mismo_hallazgo", "x_mismo_hallazgo")) %>%
  inner_join(final_sin_letra %>% filter(version_prompt == version_actual) %>%
               select(medio, id, quien, respuesta), by = c("medio", "id")) %>%
  group_by(texto_usado) %>%
  summarise(textos         = n(),
            quien_A        = round(mean(quien_a == quien_real), 2),
            quien_B        = round(mean(quien_b == quien_real, na.rm = TRUE), 2),
            quien_modelo   = round(mean(quien == quien_real), 2),
            respuesta_A    = round(mean(respuesta_a == respuesta_real), 2),
            respuesta_B    = round(mean(respuesta_b == respuesta_real, na.rm = TRUE), 2),
            respuesta_modelo = round(mean(respuesta == respuesta_real), 2)) %>%
  print()
