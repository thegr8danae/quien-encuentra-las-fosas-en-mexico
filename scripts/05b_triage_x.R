# 05b_triage_x.R
# Revisión con Claude Sonnet 5.5 de las pistas que solo vienen de X
# (verificacion == "solo_x" en hallazgos.csv), en lugar de revisarlas a mano.
#
# Para cada pista, el modelo lee:
#   - sus posts (ya sin nombres, ligas ni menciones: los limpió 01d);
#   - los hallazgos conocidos del mismo estado a 30 días o menos (la base
#     verificada y los de los siete medios), para ver si es uno de ellos.
# Y contesta en JSON:
#   veredicto:    hallazgo_nuevo | seguimiento | ficha_o_busqueda |
#                 no_es_hallazgo | no_se_sabe
#   confianza:    alta | media | baja
#   coincide_con: el id de un hallazgo conocido, si es el mismo (o vacío)
#
# Las pistas siguen fuera de las cifras principales: la regla del proyecto
# dice que lo que solo viene de X entra hasta que lo confirme un medio. Esto
# sirve para ordenarlas y mostrar aparte las "pistas revisadas por el modelo".
#
# Modos (variable de entorno TRIAGE_MODO): piloto (10 pistas, una por una)
# o todo (todas las pendientes, en lote: 50% más barato). Lo ya revisado con
# la misma version_prompt no se vuelve a mandar.
#
# Entrada: data/processed/hallazgos.csv (05), notas_clasificadas.csv (04) y
#          data/raw/reportajes/hallazgos_reportajes_2024_2026.csv (la base)
# Salida:  data/processed/triage_pistas_x.csv
#          data/processed/bitacora_claude.csv (se le agrega una fila)
#
# Estado: LISTO.

library(tidyverse)
library(ellmer)
library(here)

# ---- Parámetros ----
modo           <- Sys.getenv("TRIAGE_MODO", "piloto")
modelo_claude  <- "claude-sonnet-5-5"
esfuerzo       <- "low"
version_actual <- "v1"
n_piloto       <- 10
semilla        <- 2026
dias_ventana   <- 30      # hallazgos conocidos a 30 días o menos de la pista
max_conocidos  <- 25      # tope de hallazgos conocidos por pista (los más cercanos)

precio_entrada <- 2       # USD por millón de tokens (Sonnet 5.5)
precio_salida  <- 10
descuento_lote <- 0.5

archivo_hallazgos <- here("data", "processed", "hallazgos.csv")
archivo_notas     <- here("data", "processed", "notas_clasificadas.csv")
archivo_base      <- here("data", "raw", "reportajes", "hallazgos_reportajes_2024_2026.csv")
archivo_salida    <- here("data", "processed", "triage_pistas_x.csv")
archivo_bitacora  <- here("data", "processed", "bitacora_claude.csv")
archivo_lote      <- here("data", "processed", paste0("claude_triage_", version_actual, ".json"))

veredictos <- c("hallazgo_nuevo", "seguimiento", "ficha_o_busqueda", "no_es_hallazgo", "no_se_sabe")

# ---- Instrucciones ----
instrucciones <- paste(
  "Revisas pistas de hallazgos de fosas clandestinas y restos humanos en México que solo aparecieron en X (antes Twitter), en cuentas de medios, instituciones y organizaciones.",
  "Cada pista junta uno o varios posts del mismo lugar y de fechas cercanas. Los nombres de personas ya se cambiaron por [nombre].",
  "",
  "veredicto: hallazgo_nuevo = los posts reportan el hallazgo de un sitio concreto (fosa, restos, osamentas, crematorio) que no está en la lista de hallazgos conocidos; seguimiento = es el mismo hallazgo que uno de la lista, o habla de un hallazgo viejo (identificaciones, exhumaciones que siguen, aniversarios); ficha_o_busqueda = es una ficha de búsqueda, una convocatoria o una jornada de búsqueda sin hallazgo; no_es_hallazgo = habla del tema pero no reporta un hallazgo (opinión, cifras generales, política, otro delito); no_se_sabe = los posts no alcanzan para decidir.",
  "confianza: alta si los posts lo dicen claramente; media si hay que inferir algo; baja si hay mucha duda.",
  "coincide_con: si es el mismo hallazgo que uno de la lista de conocidos, escribe su id tal cual (por ejemplo N0123 o H0045); si no, déjalo vacío.",
  "Contesta solo con lo que dicen los posts y la lista; no adivines.",
  sep = "\n"
)

tipo_respuesta <- type_object(
  veredicto    = type_enum(veredictos, "Qué es la pista"),
  confianza    = type_enum(c("alta", "media", "baja"), "Qué tan seguro es el veredicto"),
  coincide_con = type_string("Id del hallazgo conocido que es el mismo, si lo hay", required = FALSE)
)

# ---- Funciones ----
# Recibe: tokens de entrada y salida, y si fue en lote. Regresa: USD.
costo_usd <- function(entrada, salida, lote) {
  usd <- (entrada * precio_entrada + salida * precio_salida) / 1e6
  if (lote) usd <- usd * descuento_lote
  round(usd, 4)
}

# Recibe: el texto con las ligas de un hallazgo ("liga1 | liga2 | ...").
# Regresa: los ids de los posts de X que vienen en esas ligas.
# Regex: status/(\d+) = la palabra "status/" seguida de dígitos; se guardan
#        los dígitos. Atrapa "x.com/cuenta/status/1790123456789" -> "1790123456789".
ids_de_ligas <- function(urls) {
  str_match_all(urls, "status/(\\d+)")[[1]][, 2]
}

# Recibe: una pista (una fila), sus posts y la tabla de hallazgos conocidos.
# Regresa: el texto que se le manda al modelo.
armar_prompt <- function(pista, posts, conocidos) {
  cerca <- conocidos %>%
    filter(cve_ent == pista$cve_ent,
           abs(as.numeric(fecha - pista$fecha_hallazgo)) <= dias_ventana) %>%
    arrange(abs(as.numeric(fecha - pista$fecha_hallazgo))) %>%
    head(max_conocidos)
  lineas_conocidos <- if (nrow(cerca) == 0) "- ninguno" else
    paste0("- ", cerca$id, " | ", cerca$fecha, " | ", coalesce(cerca$municipio, "sin municipio"),
           " | ", coalesce(cerca$tipo_sitio, "sin tipo"))
  paste0("Pista ", pista$id_hallazgo, ": ", pista$estado, ", ",
         coalesce(pista$municipio, "sin municipio"), ", fecha ", pista$fecha_hallazgo, "\n\n",
         "Posts:\n", paste0("- ", posts$fecha, " ", posts$medio, ": ", posts$texto, collapse = "\n"),
         "\n\nHallazgos conocidos del mismo estado a ", dias_ventana, " días o menos:\n",
         paste(lineas_conocidos, collapse = "\n"))
}

# ---- Leer ----
hallazgos <- read_csv(archivo_hallazgos, col_types = cols(.default = col_character(),
                                                          fecha_hallazgo = col_date()))
notas_x <- read_csv(archivo_notas, col_types = cols(.default = col_character())) %>%
  filter(fuente == "x") %>%
  transmute(id, medio, fecha, texto = coalesce(titulo, texto))
base <- read_csv(archivo_base, col_types = cols(.default = col_character()))

# Hallazgos conocidos: la base verificada (id H...) y los de los siete medios
# (confirmados o solo medios, id N...). Se usan solo como referencia.
conocidos <- bind_rows(
  base %>% transmute(id, fecha = as.Date(fecha_hallazgo), cve_ent, municipio, tipo_sitio),
  hallazgos %>% filter(verificacion != "solo_x") %>%
    transmute(id = id_hallazgo, fecha = fecha_hallazgo, cve_ent, municipio, tipo_sitio)
)

pistas <- hallazgos %>% filter(verificacion == "solo_x")
if (file.exists(archivo_salida)) {
  anteriores <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
} else {
  anteriores <- tibble(id_hallazgo = character(), llave = character(), version_prompt = character())
}
# Las pistas se reconocen por las ligas de sus posts, no por su id: 05
# numera en orden y los números se recorren cuando cambia algo. La llave que
# se guarda sigue siendo "id ligas"; para comparar, str_remove() le quita el id.
pistas <- pistas %>% mutate(llave = paste(id_hallazgo, urls))
hechas <- anteriores %>%
  filter(version_prompt == version_actual) %>%
  mutate(ligas_pista = str_remove(llave, "^\\S+ "))
pendientes <- pistas %>% filter(!urls %in% hechas$ligas_pista)

if (modo == "piloto") {
  set.seed(semilla)
  pendientes <- pendientes %>% slice_sample(n = min(n_piloto, nrow(pendientes)))
} else if (modo != "todo") {
  stop("TRIAGE_MODO tiene que ser piloto o todo.", call. = FALSE)
}
message("Pistas solo de X: ", nrow(pistas), " | ya revisadas: ", sum(pistas$urls %in% hechas$ligas_pista),
        " | por mandar ahora: ", nrow(pendientes))

# ---- Armar los textos ----
# Un for recorre las pistas; cada una junta sus posts por id.
prompts <- list()
for (i in seq_len(nrow(pendientes))) {
  ids   <- ids_de_ligas(pendientes$urls[i])
  posts <- notas_x %>% filter(id %in% ids) %>% arrange(fecha)
  prompts[[i]] <- armar_prompt(pendientes[i, ], posts, conocidos)
}

# ---- Mandar al modelo ----
if (length(prompts) > 0 && Sys.getenv("ANTHROPIC_API_KEY") == "") {
  stop("Falta ANTHROPIC_API_KEY en .Renviron (ver README).", call. = FALSE)
}
chat <- chat_anthropic(model = modelo_claude, system_prompt = instrucciones, echo = "none",
                       params = params(reasoning_effort = esfuerzo, max_tokens = 4000))
if (length(prompts) == 0) {
  resultados <- NULL
  message("No hay pistas pendientes.")
} else if (modo == "piloto") {
  resultados <- parallel_chat_structured(chat, prompts, type = tipo_respuesta,
                                         include_tokens = TRUE, on_error = "continue")
} else {
  resultados <- batch_chat_structured(chat, prompts, path = archivo_lote, type = tipo_respuesta,
                                      include_tokens = TRUE)
}

# ---- Guardar ----
if (!is.null(resultados)) {
  ids_validos <- conocidos$id
  nuevas <- pendientes %>%
    select(id_hallazgo, llave, fecha_hallazgo, cve_ent, estado, cve_mun, municipio, n_cuentas_x) %>%
    bind_cols(as_tibble(resultados)) %>%
    filter(!is.na(veredicto)) %>%
    mutate(coincide_con = if_else(coincide_con %in% ids_validos, coincide_con, NA_character_),
           version_prompt = version_actual) %>%
    select(-any_of(c("input_tokens", "output_tokens", "cached_input_tokens"))) %>%
    mutate(across(everything(), as.character))
  todas <- bind_rows(nuevas, anteriores) %>% distinct(llave, version_prompt, .keep_all = TRUE)
  write_csv(todas, archivo_salida)

  lote <- modo != "piloto"
  gasto <- tibble(fecha_corrida = format(Sys.time()), modo = paste0("triage_", modo),
                  modelo = modelo_claude, esfuerzo, version_prompt = version_actual,
                  textos = length(prompts), con_respuesta = nrow(nuevas),
                  tokens_entrada = sum(resultados$input_tokens, na.rm = TRUE),
                  tokens_salida = sum(resultados$output_tokens, na.rm = TRUE)) %>%
    mutate(usd = costo_usd(tokens_entrada, tokens_salida, lote))
  write_csv(gasto, archivo_bitacora, append = file.exists(archivo_bitacora))
  if (lote && file.exists(archivo_lote)) file.remove(archivo_lote)
}

# ---- Revisión ----
final <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
message("Pistas revisadas: ", nrow(final))
print(colSums(is.na(final)))
final %>% count(veredicto, confianza) %>% print(n = Inf)
message("Pistas que el modelo dice que son el mismo hallazgo que uno conocido: ",
        sum(!is.na(final$coincide_con)))

# Muestra de 5 filas (sin texto de los posts)
set.seed(semilla)
final %>%
  slice_sample(n = min(5, nrow(final))) %>%
  select(id_hallazgo, fecha_hallazgo, estado, n_cuentas_x, veredicto, confianza, coincide_con) %>%
  print()

bitacora <- read_csv(archivo_bitacora, show_col_types = FALSE)
message("Gasto de esta corrida: USD ", tail(bitacora$usd, 1),
        " | total con Claude: USD ", round(sum(bitacora$usd), 4))
