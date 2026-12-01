# 07_validacion.R
# Comprueba que los resultados tengan sentido. No es parte de la corrida mensual.
#
# Entradas: data/processed/prueba_modelo.csv        (04: predicciones en la prueba)
#           data/processed/prueba_modelo_c.csv      (04: A, B y C en la prueba del modelo C)
#           data/processed/modelo_c_validacion_cruzada.csv (04)
#           data/processed/notas_claude.csv y notas_opus.csv (04b: modelos D y E)
#           data/processed/prueba_ml_clasico.csv    (04c: modelos clásicos de ML)
#           data/processed/notas_clasificadas.csv   (04: todas las notas)
#           data/raw/etiquetas/etiquetado_manual.csv (07b, llenada a mano por el equipo)
#           data/raw/reportajes/hallazgos_reportajes_2024_2026.csv
#           data/processed/pcdf_estatal_2024_2025.csv y pcdf_desde_2024.csv (01a)
#           data/final/hallazgos_mapa.csv            (06: todos los hallazgos)
# Salidas:  outputs/validacion_modelo.csv    precisión y recall por categoría (A y B)
#           outputs/validacion_modelo_c.csv  A, B y C en la pregunta sí/no "colectivo"
#           outputs/validacion_estados.csv   hallazgos y fosas por estado contra la Plataforma
#           outputs/figuras/estados_muestra_vs_plataforma.png
#           outputs/figuras/modelo_c_curva_roc.png
#           outputs/modelo_c_curva_roc.csv   puntos de la curva ROC (para la gráfica interactiva del reporte)
#           outputs/validacion_etiquetado_manual.csv  modelos contra la plantilla de 07b
#           outputs/criterios_revision.csv   cifras para revisar los criterios de investigación
#           outputs/validacion_binaria.csv   A, D y E en sí/no "colectivo", con intervalos
#           outputs/validacion_d_vs_a.csv    D contra A: McNemar e intervalo de la diferencia
#           outputs/correccion_colectivos.csv  % de colectivos del scraper corregido y descomposición
#           (y todo en consola)
#
# 1. Modelo de texto (04 y 04b): exactitud, precisión y recall por categoría
#    de los modelos A (regex), B (LLM local), D (Claude Sonnet 5.5) y E
#    (Claude Opus 5.5) contra las etiquetas hechas a mano.
#      precisión = de las que el modelo puso en la categoría, cuántas sí eran.
#      recall    = de las que sí eran de la categoría, cuántas encontró.
#    Y todos los modelos en la pregunta sí/no "¿lo encontró un colectivo?",
#    con yardstick (tidymodels): A, B, D y E pasados a sí/no, C (regresión
#    logística) y los clásicos de 04c (árbol, random forest, XGBoost, glmnet
#    tuneado y stacking), con la curva ROC del modelo C, como en la sesión 15.
# 1c. Fosas, cuerpos y fecha de la regex de 03 y de D y E contra la base.
# 1d. Etiquetado manual: si el equipo ya llenó la plantilla de 07b, mide el
#    filtro de 02, la regla de 03 y los modelos en esas notas.
# 1e. Pregunta sí/no "colectivo" en las 123 notas del mismo hallazgo, con
#    intervalos del 95% (bootstrap agrupado por hallazgo); D contra A con
#    McNemar; y la corrección del % de colectivos del scraper por lo que el
#    modelo deja pasar, con la descomposición de la diferencia base-scraper.
# 2. Cobertura: hallazgos por estado (2024 + 2025) contra las fosas de la
#    Plataforma (prensa y fiscalías). Correlación de Spearman por estado:
#    cor(x, y, method = "spearman"). Referencia del Excel (hoja Verificacion):
#      base de reportajes vs prensa de la Plataforma = 0.81
#      base de reportajes vs fiscalías estatales     = 0.68
#      prensa vs fiscalías                           = 0.66
#    Se repite con la muestra completa (base + scraper).
# 3. Totales nacionales contra Causa en Común (301 fosas en 2025;
#    157 de enero a abril de 2026).
# 4. Control de 01a: la suma por municipio de la Plataforma da lo mismo que
#    la tabla por estado.
# 5. Antes y después de agregar X (01d): hallazgos por estado y por tipo de
#    fuente. "Antes" es outputs/hallazgos_mapa_sin_x.csv: el hallazgos_mapa.csv
#    que sale al correr 02 a 06 con INCLUIR_X = "FALSE" (se guardó el 19 de
#    noviembre de 2026; para rehacerlo, correr 02 a 06 así y copiarlo).
# 6. Criterios de investigación: periodo, cuántas notas deja pasar cada paso,
#    qué tan útil es cada término del filtro de 02 y cuántos hallazgos salen
#    si la regla de "mismo hallazgo" usa otra ventana de días.
#
# Estado: LISTO.

library(yardstick)  # métricas de clasificación de tidymodels (sesión 15)
library(rsample)    # group_bootstraps(): intervalos por hallazgo (sección 1e)
library(readr)
library(dplyr)
library(stringr)    # str_detect() en la sección 6
library(ggplot2)
library(here)

# ---- Parámetros ----
archivo_prueba    <- here("data", "processed", "prueba_modelo.csv")
archivo_prueba_c  <- here("data", "processed", "prueba_modelo_c.csv")
archivo_prueba_c_x <- here("data", "processed", "prueba_modelo_c_x.csv")   # posts de X (aparte)
# Modelos D (Claude Sonnet 5.5) y E (Claude Opus 5.5), de 04b. Si el archivo
# no existe, ese modelo no aparece.
archivo_claude    <- here("data", "processed", "notas_claude.csv")
archivo_opus      <- here("data", "processed", "notas_opus.csv")
version_claude    <- "v1"
# Modelos clásicos de ML (04c) y etiquetado manual (07b)
archivo_ml        <- here("data", "processed", "prueba_ml_clasico.csv")
archivo_notas_clas <- here("data", "processed", "notas_clasificadas.csv")
archivo_etiquetado <- here("data", "raw", "etiquetas", "etiquetado_manual.csv")
salida_etiquetado <- here("outputs", "validacion_etiquetado_manual.csv")
salida_cifras     <- here("outputs", "validacion_cifras.csv")
# Sección 1e: bootstrap agrupado por hallazgo
repeticiones_boot <- 1000
semilla_boot      <- 2026
salida_binaria    <- here("outputs", "validacion_binaria.csv")
salida_d_vs_a     <- here("outputs", "validacion_d_vs_a.csv")
salida_correccion <- here("outputs", "correccion_colectivos.csv")
# Criterios de investigación (sección 6)
dir_notas_raw     <- here("data", "raw", "notas")
archivo_notas_02  <- here("data", "processed", "notas.csv")
salida_criterios  <- here("outputs", "criterios_revision.csv")
terminos_relevancia <- c("fosas?\\b", "restos humanos", "osamenta", "crematorio", "exterminio")
ventanas_dias     <- c(1, 2, 3, 5, 7, 14)
# Nombre de cada modelo en las tablas
nombres_modelos <- c(a = "A", b = "B", c = "C", d = "D", e = "E",
                     arbol = "Árbol", random_forest = "Random forest",
                     xgboost = "XGBoost", glmnet = "glmnet tuneado", stack = "Stacking")
salida_negativas  <- here("outputs", "validacion_negativas.csv")
negativas <- c("no_acudio", "minimizo_nego", "colectivo_proceso_solo", "amenazas_criminalizacion")
archivo_cv_c      <- here("data", "processed", "modelo_c_validacion_cruzada.csv")
salida_modelo_c   <- here("outputs", "validacion_modelo_c.csv")
salida_roc        <- here("outputs", "figuras", "modelo_c_curva_roc.png")
salida_roc_csv    <- here("outputs", "modelo_c_curva_roc.csv")
archivo_base      <- here("data", "raw", "reportajes", "hallazgos_reportajes_2024_2026.csv")
archivo_pcdf_est  <- here("data", "processed", "pcdf_estatal_2024_2025.csv")
archivo_pcdf_mun  <- here("data", "processed", "pcdf_desde_2024.csv")
archivo_mapa      <- here("data", "final", "hallazgos_mapa.csv")
salida_modelo     <- here("outputs", "validacion_modelo.csv")
salida_estados    <- here("outputs", "validacion_estados.csv")
salida_figura     <- here("outputs", "figuras", "estados_muestra_vs_plataforma.png")
# Antes y después de X: hallazgos_mapa.csv de la corrida con INCLUIR_X = "FALSE"
archivo_sin_x     <- here("outputs", "hallazgos_mapa_sin_x.csv")
salida_x_estado   <- here("outputs", "comparacion_x_estado.csv")
salida_x_tipo     <- here("outputs", "comparacion_x_tipo_fuente.csv")

# Referencias externas
causa_en_comun <- tibble::tribble(
  ~periodo,                 ~desde,       ~hasta,       ~fosas_referencia,
  "2025",                   "2025-01-01", "2025-12-31", 301,
  "enero a abril de 2026",  "2026-01-01", "2026-04-30", 157
)

# ---- Funciones ----
# Recibe: dos vectores del mismo largo: la etiqueta real y la que predijo el modelo.
# Regresa: una tabla con una fila por categoría (cuántas había, cuántas predijo,
#          aciertos, precisión y recall) y una fila final con la exactitud total.
metricas <- function(real, predicho) {
  categorias <- sort(unique(c(real, predicho)))
  por_categoria <- do.call(rbind, lapply(categorias, function(k) {
    tibble(categoria = k, n_real = sum(real == k), n_predicho = sum(predicho == k),
           aciertos = sum(real == k & predicho == k))
  }))
  por_categoria %>%
    mutate(precision = round(aciertos / n_predicho, 2),
           recall    = round(aciertos / n_real, 2)) %>%
    bind_rows(tibble(categoria = "TOTAL (exactitud)", n_real = length(real),
                     n_predicho = length(predicho), aciertos = sum(real == predicho),
                     precision = round(mean(real == predicho), 2), recall = NA))
}

# ---- 1. Modelo de texto ----
prueba <- read_csv(archivo_prueba, col_types = cols(.default = col_character()))

# Respuestas de los modelos D y E (Claude), unidas por medio e id. Las citas
# no tienen nota, así que ahí D y E quedan vacíos (igual que B).
# Recibe: el archivo de respuestas de 04b y la letra del modelo ("d" o "e").
# Regresa: medio, id y las respuestas de ese modelo; vacía si no hay archivo.
leer_claude <- function(archivo, letra) {
  columnas <- paste0(c("quien_", "respuesta_", "cuenta_hallazgo_", "num_fosas_", "num_cuerpos_",
                       "fecha_hallazgo_"), letra)
  if (!file.exists(archivo)) {
    vacia <- tibble(medio = character(), id = character())
    for (k in columnas) vacia[[k]] <- character()
    return(vacia)
  }
  read_csv(archivo, col_types = cols(.default = col_character())) %>%
    filter(version_prompt == version_claude) %>%
    select(medio, id, all_of(columnas))
}
claude <- leer_claude(archivo_claude, "d")
opus   <- leer_claude(archivo_opus, "e")
prueba <- prueba %>%
  left_join(claude %>% select(medio, id, quien_d, respuesta_d), by = c("medio", "id")) %>%
  left_join(opus %>% select(medio, id, quien_e, respuesta_e), by = c("medio", "id"))

# Un for recorre cada tipo de texto, modelo y variable. Si el modelo no tiene
# predicciones ahí (B, D y E en las citas), se salta.
resultados <- list()
for (texto in unique(prueba$texto_usado)) {
  for (modelo in c("a", "b", "d", "e")) {
    for (variable in c("quien", "respuesta")) {
      datos <- prueba %>% filter(texto_usado == texto)
      real     <- datos[[paste0(variable, "_real")]]
      predicho <- datos[[paste0(variable, "_", modelo)]]
      con_dato <- !is.na(predicho)
      if (sum(con_dato) == 0) next
      resultados[[length(resultados) + 1]] <- metricas(real[con_dato], predicho[con_dato]) %>%
        mutate(texto_usado = texto, modelo = toupper(modelo), variable = variable, .before = 1)
    }
  }
}
validacion_modelo <- do.call(rbind, resultados)
write_csv(validacion_modelo, salida_modelo)

message("== 1. Modelo de texto: exactitud ==")
validacion_modelo %>%
  filter(categoria == "TOTAL (exactitud)") %>%
  select(texto_usado, modelo, variable, filas = n_real, exactitud = precision) %>%
  print(n = Inf)

message("Precisión y recall de quien_encontro en notas del mismo hallazgo:")
validacion_modelo %>%
  filter(texto_usado == "mismo_hallazgo", variable == "quien", categoria != "TOTAL (exactitud)") %>%
  select(modelo, categoria, n_real, n_predicho, precision, recall) %>%
  print(n = Inf)

# Respuestas negativas juntas (no acudió, minimizó o negó, el colectivo
# procesó solo, amenazas): son las que más importan al reporte. recall = de
# las negativas reales, cuántas encontró; precision = de las que marcó como
# negativas, cuántas sí lo eran. Solo filas donde el modelo contestó.
filas_neg <- list()
for (texto in setdiff(unique(prueba$texto_usado), "cita")) {
  for (modelo in c("a", "b", "d", "e")) {
    datos    <- prueba %>% filter(texto_usado == texto)
    predicho <- datos[[paste0("respuesta_", modelo)]]
    con_dato <- !is.na(predicho)
    if (sum(con_dato) == 0) next
    datos    <- datos[con_dato, ]
    real_neg <- datos$respuesta_real %in% negativas
    pred_neg <- predicho[con_dato] %in% negativas
    filas_neg[[length(filas_neg) + 1]] <- tibble(
      texto_usado = texto, modelo = toupper(modelo), textos = nrow(datos),
      negativas_reales = sum(real_neg), marcadas = sum(pred_neg), aciertos = sum(real_neg & pred_neg),
      recall = round(sum(real_neg & pred_neg) / sum(real_neg), 2),
      precision = round(sum(real_neg & pred_neg) / sum(pred_neg), 2))
  }
}
validacion_negativas <- do.call(rbind, filas_neg)
write_csv(validacion_negativas, salida_negativas)
message("Respuestas negativas (juntas), por modelo:")
print(validacion_negativas, n = Inf)

# ---- 1b. Todos los modelos en la pregunta sí/no "colectivo" ----
# Las mismas 41 notas de prueba del modelo C (que nunca vio al entrenar). A y
# B se pasaron a sí/no en 04; D y E se pasan aquí; los clásicos de 04c ya
# contestan sí/no. metric_set() junta varias métricas de yardstick:
#   accuracy      exactitud
#   bal_accuracy  exactitud balanceada (promedio de acertar "si" y acertar "no")
#   sensitivity   de las notas de colectivo, cuántas encontró
#   specificity   de las que no eran de colectivo, cuántas encontró
#   precision     de las que marcó como colectivo, cuántas sí eran
# Recibe: un archivo prueba_modelo_c*.csv. Regresa: la tabla con la etiqueta
# real como factor ("si" primero, que es la clase que se busca).
# Predicciones de los modelos clásicos (04c), una columna por modelo:
# pivot_wider() pasa de una fila por nota y modelo a una fila por nota, con
# prob_si_arbol, pred_arbol, prob_si_xgboost, pred_xgboost, etc.
if (file.exists(archivo_ml)) {
  ml_clasico <- read_csv(archivo_ml, col_types = cols(.default = col_character())) %>%
    mutate(prob_si = as.numeric(prob_si)) %>%
    tidyr::pivot_wider(id_cols = c(medio, id), names_from = modelo, values_from = c(prob_si, pred))
} else {
  ml_clasico <- tibble(medio = character(), id = character())
}
modelos_ml <- intersect(c("arbol", "random_forest", "xgboost", "glmnet", "stack"),
                        sub("^pred_", "", names(ml_clasico)))

# Recibe: un archivo prueba_modelo_c*.csv. Regresa: la tabla con la etiqueta
# real como factor ("si" primero) y las predicciones sí/no de D, E y los
# modelos clásicos (vacías donde el modelo no contestó).
leer_prueba_c <- function(archivo) {
  a_si_no <- function(x) if_else(is.na(x), NA_character_,
                                 if_else(x %in% c("colectivo", "conjunto"), "si", "no"))
  read_csv(archivo, col_types = cols(medio = col_character(), id = col_character())) %>%
    mutate(colectivo_real = factor(colectivo_real, levels = c("si", "no"))) %>%
    left_join(claude %>% select(medio, id, quien_d), by = c("medio", "id")) %>%
    left_join(opus %>% select(medio, id, quien_e), by = c("medio", "id")) %>%
    left_join(ml_clasico, by = c("medio", "id")) %>%
    mutate(pred_d = a_si_no(quien_d), pred_e = a_si_no(quien_e))
}
prueba_c   <- leer_prueba_c(archivo_prueba_c)     # notas de los siete medios
prueba_c_x <- if (file.exists(archivo_prueba_c_x)) leer_prueba_c(archivo_prueba_c_x) else NULL
metricas_si_no <- metric_set(accuracy, bal_accuracy, sensitivity, specificity, precision)

# Recibe: una prueba sí/no (prueba_modelo_c*.csv) y el nombre del conjunto.
# Regresa: las métricas de cada modelo que contestó, y el AUC de los que dan
# probabilidad (C y los clásicos), con ese nombre en la columna conjunto. Si
# el conjunto tiene una sola clase, no hay AUC.
metricas_colectivo <- function(datos_prueba, conjunto) {
  filas <- list()
  for (modelo in c("a", "b", "c", "d", "e", modelos_ml)) {
    columna <- paste0("pred_", modelo)
    if (!columna %in% names(datos_prueba)) next
    datos <- tibble(real = datos_prueba$colectivo_real,
                    pred = factor(datos_prueba[[columna]], levels = c("si", "no"))) %>%
      filter(!is.na(pred))
    if (nrow(datos) == 0) next
    filas[[modelo]] <- metricas_si_no(datos, truth = real, estimate = pred) %>%
      transmute(conjunto = conjunto, modelo = nombres_modelos[[modelo]],
                notas = nrow(datos), metrica = .metric, valor = round(.estimate, 2))
    # AUC: solo si el modelo da probabilidad y hay notas de las dos clases.
    # La probabilidad se copia a una columna "prob" para usar roc_auc() igual
    # con todos los modelos.
    columna_prob <- paste0("prob_si_", modelo)
    if (!columna_prob %in% names(datos_prueba)) next
    con_prob <- datos_prueba[!is.na(datos_prueba[[columna_prob]]), ]
    con_prob$prob <- as.numeric(con_prob[[columna_prob]])
    if (nrow(con_prob) > 0 && n_distinct(con_prob$colectivo_real) == 2) {
      auc <- roc_auc(con_prob, truth = colectivo_real, prob)
      filas[[paste0(modelo, "_auc")]] <- tibble(conjunto = conjunto, modelo = nombres_modelos[[modelo]],
                                                notas = nrow(con_prob), metrica = "roc_auc",
                                                valor = round(auc$.estimate, 2))
    }
  }
  do.call(rbind, filas)
}

# Los posts de X son una prueba APARTE: sus filas llevan otro conjunto.
validacion_c <- metricas_colectivo(prueba_c, "Notas de medios")
if (!is.null(prueba_c_x) && nrow(prueba_c_x) > 0) {
  validacion_c <- bind_rows(validacion_c, metricas_colectivo(prueba_c_x, "Posts de X"))
}
write_csv(validacion_c, salida_modelo_c)
auc_c <- roc_auc(prueba_c, truth = colectivo_real, prob_si_c)

message("== 1b. Pregunta sí/no 'colectivo' (notas de medios y, aparte, posts de X) ==")
print(tidyr::pivot_wider(validacion_c, names_from = metrica, values_from = valor))
message("Validación cruzada del modelo C (5 pliegues, por hallazgo):")
print(read_csv(archivo_cv_c, show_col_types = FALSE))

# Curva ROC del modelo C: cada punto es un corte de probabilidad distinto.
# Entre más se acerque a la esquina de arriba a la izquierda, mejor. Una curva
# por conjunto; los puntos se guardan en CSV para el reporte interactivo.
puntos_roc <- roc_curve(prueba_c, truth = colectivo_real, prob_si_c) %>%
  mutate(conjunto = "Notas de medios")
if (!is.null(prueba_c_x) && n_distinct(prueba_c_x$colectivo_real) == 2) {
  puntos_roc <- bind_rows(puntos_roc, roc_curve(prueba_c_x, truth = colectivo_real, prob_si_c) %>%
                            mutate(conjunto = "Posts de X"))
}
puntos_roc <- puntos_roc %>%
  transmute(conjunto, corte = round(.threshold, 3), especificidad = round(specificity, 3),
            sensibilidad = round(sensitivity, 3))
write_csv(puntos_roc, salida_roc_csv)

curva_roc <- puntos_roc %>%
  ggplot(aes(x = 1 - especificidad, y = sensibilidad, color = conjunto)) +
  geom_path(linewidth = 1) +
  geom_abline(linetype = "dashed", color = "grey60") +
  scale_color_manual(values = c("Notas de medios" = "#1baf7a", "Posts de X" = "#22202b")) +
  coord_equal() +
  labs(title = "Curva ROC del modelo C (TF-IDF + regresión logística)",
       subtitle = paste0("Notas de prueba: ", nrow(prueba_c), " | AUC = ", round(auc_c$.estimate, 2)),
       x = "1 - especificidad (falsos colectivos)", y = "Sensibilidad (colectivos encontrados)",
       color = NULL) +
  theme_minimal() +
  theme(legend.position = "top")
ggsave(salida_roc, curva_roc, width = 6, height = 6.4, dpi = 150, bg = "white")

# ---- 1c. Fosas, cuerpos y fecha contra la base de reportajes ----
# La base también trae, hecho a mano, cuántas fosas y cuerpos hubo y la
# fecha del hallazgo. Se compara con lo que sacaron la regex de 03 y los
# modelos D y E, en las notas con la misma liga que la base (nota_completa:
# la etiqueta es de esa misma nota) y, como referencia, en otras notas del
# mismo hallazgo (otra nota puede dar una cifra de otro día).
#   fosas y cuerpos: acierto = el mismo número;
#   fecha: acierto = 3 días o menos de diferencia (la regla de 05).
base_cifras <- read_csv(archivo_base, col_types = cols(.default = col_character())) %>%
  transmute(id_base = id, fosas_real = num_fosas, cuerpos_real = num_cuerpos,
            fecha_real = as.Date(fecha_hallazgo))
cifras <- prueba %>%
  filter(texto_usado %in% c("nota_completa", "mismo_hallazgo")) %>%
  distinct(texto_usado, medio, id, id_base) %>%
  left_join(base_cifras, by = "id_base") %>%
  left_join(read_csv(archivo_notas_clas, col_types = cols(.default = col_character())) %>%
              select(medio, id, num_fosas, num_cuerpos, fecha_hallazgo), by = c("medio", "id")) %>%
  left_join(claude, by = c("medio", "id")) %>%
  left_join(opus, by = c("medio", "id"))

filas_cifras <- list()
for (texto in c("nota_completa", "mismo_hallazgo")) {
  for (modelo in c("regex 03", "D", "E")) {
    sufijo <- c("regex 03" = "", D = "_d", E = "_e")[[modelo]]
    datos  <- cifras %>% filter(texto_usado == texto)
    fosas_pred   <- datos[[paste0("num_fosas", sufijo)]]
    cuerpos_pred <- datos[[paste0("num_cuerpos", sufijo)]]
    fecha_pred   <- as.Date(datos[[paste0("fecha_hallazgo", sufijo)]])
    con_fosas   <- !is.na(datos$fosas_real)
    con_cuerpos <- !is.na(datos$cuerpos_real)
    con_fecha   <- !is.na(datos$fecha_real)
    filas_cifras[[length(filas_cifras) + 1]] <- tibble(
      texto_usado = texto, modelo = modelo,
      variable  = c("num_fosas", "num_cuerpos", "fecha_hallazgo (3 días o menos)"),
      notas     = c(sum(con_fosas), sum(con_cuerpos), sum(con_fecha)),
      aciertos  = c(sum(coalesce(fosas_pred[con_fosas] == datos$fosas_real[con_fosas], FALSE)),
                    sum(coalesce(cuerpos_pred[con_cuerpos] == datos$cuerpos_real[con_cuerpos], FALSE)),
                    sum(coalesce(abs(as.numeric(fecha_pred[con_fecha] - datos$fecha_real[con_fecha])) <= 3,
                                 FALSE)))) %>%
      mutate(exactitud = round(aciertos / pmax(1, notas), 2))
  }
}
validacion_cifras <- do.call(rbind, filas_cifras)
write_csv(validacion_cifras, salida_cifras)
message("== 1c. Fosas, cuerpos y fecha contra la base (hecha a mano) ==")
print(validacion_cifras, n = Inf)

# ---- 1d. Etiquetado manual (plantilla de 07b) ----
# Solo cuenta las notas donde el equipo ya llenó cuenta_hallazgo. A las
# columnas que llenó el equipo se les pone "real_" adelante para no
# confundirlas con lo que predijo cada modelo.
etiquetas <- tibble()
if (file.exists(archivo_etiquetado)) {
  etiquetas <- read_csv(archivo_etiquetado, col_types = cols(.default = col_character())) %>%
    filter(!is.na(cuenta_hallazgo)) %>%
    rename_with(~ paste0("real_", .x), c(habla_de_fosas, cuenta_hallazgo, quien_encontro,
                                         respuesta_autoridad, num_fosas, num_cuerpos))
}
if (nrow(etiquetas) == 0) {
  message("== 1d. Etiquetado manual: la plantilla todavía no tiene etiquetas. ",
          "Correr 07b y llenar data/raw/etiquetas/etiquetado_manual.csv ==")
} else {
  # Lo que dijo cada modelo en esas notas. La regla de 03 (menciona_hallazgo)
  # y D y E dicen TRUE/FALSE; se pasan a "si"/"no" como la plantilla.
  si_no <- function(x) if_else(is.na(x), NA_character_, if_else(x == "TRUE", "si", "no"))
  revisadas <- etiquetas %>%
    left_join(read_csv(archivo_notas_clas, col_types = cols(.default = col_character())) %>%
                select(medio, id, menciona_hallazgo, num_fosas, num_cuerpos, quien_a, respuesta_a),
              by = c("medio", "id")) %>%
    left_join(claude, by = c("medio", "id")) %>%
    left_join(opus, by = c("medio", "id")) %>%
    mutate(cuenta_03 = si_no(menciona_hallazgo), cuenta_d = si_no(cuenta_hallazgo_d),
           cuenta_e = si_no(cuenta_hallazgo_e))

  # Cada fila compara una etiqueta real con lo que predijo un modelo.
  comparaciones <- tibble::tribble(
    ~variable,             ~modelo,     ~real,                     ~predicho,
    "cuenta_hallazgo",     "regla 03",  "real_cuenta_hallazgo",    "cuenta_03",
    "cuenta_hallazgo",     "D",         "real_cuenta_hallazgo",    "cuenta_d",
    "cuenta_hallazgo",     "E",         "real_cuenta_hallazgo",    "cuenta_e",
    "quien_encontro",      "A",         "real_quien_encontro",     "quien_a",
    "quien_encontro",      "D",         "real_quien_encontro",     "quien_d",
    "quien_encontro",      "E",         "real_quien_encontro",     "quien_e",
    "respuesta_autoridad", "A",         "real_respuesta_autoridad", "respuesta_a",
    "respuesta_autoridad", "D",         "real_respuesta_autoridad", "respuesta_d",
    "respuesta_autoridad", "E",         "real_respuesta_autoridad", "respuesta_e",
    "num_fosas",           "regex 03",  "real_num_fosas",          "num_fosas",
    "num_fosas",           "D",         "real_num_fosas",          "num_fosas_d",
    "num_fosas",           "E",         "real_num_fosas",          "num_fosas_e",
    "num_cuerpos",         "regex 03",  "real_num_cuerpos",        "num_cuerpos",
    "num_cuerpos",         "D",         "real_num_cuerpos",        "num_cuerpos_d",
    "num_cuerpos",         "E",         "real_num_cuerpos",        "num_cuerpos_e"
  )
  # Solo cuentan las notas con etiqueta en esa variable. Si el modelo no
  # contestó (NA), cuenta como error: coalesce() lo cambia por "".
  filas_etiq <- lapply(seq_len(nrow(comparaciones)), function(i) {
    real     <- revisadas[[comparaciones$real[i]]]
    predicho <- coalesce(revisadas[[comparaciones$predicho[i]]], "")
    con_dato <- !is.na(real) & real != ""
    tibble(variable = comparaciones$variable[i], modelo = comparaciones$modelo[i],
           notas = sum(con_dato), aciertos = sum(real[con_dato] == predicho[con_dato]),
           exactitud = round(aciertos / max(1, notas), 2))
  })
  validacion_etiquetado <- bind_rows(
    tibble(variable = "habla_de_fosas", modelo = "filtro 02",
           notas = sum(!is.na(revisadas$real_habla_de_fosas)),
           aciertos = sum(revisadas$real_habla_de_fosas == "si", na.rm = TRUE)) %>%
      mutate(exactitud = round(aciertos / max(1, notas), 2)),
    do.call(rbind, filas_etiq)
  )
  write_csv(validacion_etiquetado, salida_etiquetado)
  message("== 1d. Etiquetado manual: ", nrow(etiquetas), " notas etiquetadas ==")
  message("(habla_de_fosas: de las notas que dejó pasar 02, cuántas sí tratan de fosas)")
  print(validacion_etiquetado, n = Inf)
}

# ---- 1e. Colectivo sí/no en las notas del mismo hallazgo, con intervalos ----
# La prueba más grande son las notas de los siete medios que cuentan un
# hallazgo de la base (texto_usado = "mismo_hallazgo"). Varias notas cuentan
# el mismo hallazgo, así que no son independientes. Por eso los intervalos
# salen de un bootstrap agrupado: group_bootstraps() (rsample) sortea
# hallazgos completos con reemplazo, 1,000 veces, y en cada sorteo se
# recalcula todo. El intervalo del 95% va del percentil 2.5 al 97.5.
es_colectivo <- function(x) x %in% c("colectivo", "conjunto")
binaria <- prueba %>%
  filter(texto_usado == "mismo_hallazgo", !is.na(quien_d), !is.na(quien_e)) %>%
  mutate(real = es_colectivo(quien_real), pred_a = es_colectivo(quien_a),
         pred_d = es_colectivo(quien_d), pred_e = es_colectivo(quien_e),
         ok_quien_a = quien_a == quien_real, ok_quien_d = quien_d == quien_real,
         ok_resp_a = respuesta_a == respuesta_real, ok_resp_d = respuesta_d == respuesta_real)

# % de colectivos en la base revisada y en el scraper (cifras del reporte)
mapa_1e <- read_csv(archivo_mapa, col_types = cols(.default = col_character())) %>%
  filter(fuente != "x")
pct_base    <- mean(es_colectivo(mapa_1e$quien_encontro[mapa_1e$fuente == "base_reportajes"]))
pct_scraper <- mean(es_colectivo(mapa_1e$quien_encontro[mapa_1e$fuente == "scraper"]))

# Recibe: una tabla de notas como binaria (la completa o un sorteo).
# Regresa: una fila por cifra: precisión, sensibilidad, especificidad y
#          exactitud de A, D y E; diferencia de aciertos D - A en quién y en
#          respuesta; y la corrección del % de colectivos del scraper.
# Corrección: como D casi nunca marca un colectivo que no lo es (precisión
# cerca de 1), el % real del scraper es más o menos observado / sensibilidad.
# Se topa en 100%. Solo se sortean las notas de prueba: el % observado del
# scraper y el de la base se dejan fijos, así que el intervalo refleja lo que
# no sabemos de la sensibilidad, no el tamaño de la muestra de hallazgos.
cifras_1e <- function(datos) {
  filas <- lapply(c("a", "d", "e"), function(m) {
    pred <- datos[[paste0("pred_", m)]]
    tibble(cifra = paste0(c("precision_", "sensibilidad_", "especificidad_", "exactitud_"), m),
           valor = c(sum(pred & datos$real) / sum(pred), sum(pred & datos$real) / sum(datos$real),
                     sum(!pred & !datos$real) / sum(!datos$real), mean(pred == datos$real)))
  })
  sens_d <- sum(datos$pred_d & datos$real) / sum(datos$real)
  corregido <- min(1, pct_scraper / sens_d)
  bind_rows(filas, tibble(
    cifra = c("dif_quien_d_menos_a", "dif_respuesta_d_menos_a", "pct_scraper_corregido",
              "explica_modelo", "explica_fuente"),
    valor = c(mean(datos$ok_quien_d) - mean(datos$ok_quien_a),
              mean(datos$ok_resp_d) - mean(datos$ok_resp_a),
              corregido, corregido - pct_scraper, pct_base - corregido)))
}

puntual <- cifras_1e(binaria)
set.seed(semilla_boot)
sorteos <- group_bootstraps(binaria, group = id_base, times = repeticiones_boot)
boot <- bind_rows(lapply(sorteos$splits, function(sp) cifras_1e(analysis(sp))))
intervalos <- boot %>%
  group_by(cifra) %>%
  summarise(li = quantile(valor, 0.025, na.rm = TRUE), ls = quantile(valor, 0.975, na.rm = TRUE))
resultado_1e <- puntual %>% left_join(intervalos, by = "cifra")

# Tabla 1: métricas sí/no de A, D y E, con los conteos que las forman.
conteos <- bind_rows(lapply(c("a", "d", "e"), function(m) {
  pred <- binaria[[paste0("pred_", m)]]
  tibble(modelo = toupper(m),
         metrica = c("precision", "sensibilidad", "especificidad", "exactitud"),
         aciertos = c(sum(pred & binaria$real), sum(pred & binaria$real),
                      sum(!pred & !binaria$real), sum(pred == binaria$real)),
         total = c(sum(pred), sum(binaria$real), sum(!binaria$real), nrow(binaria)))
}))
validacion_binaria <- resultado_1e %>%
  filter(str_detect(cifra, "^(precision|sensibilidad|especificidad|exactitud)_")) %>%
  mutate(modelo = toupper(str_extract(cifra, "[ade]$")),
         metrica = str_remove(cifra, "_[ade]$")) %>%
  left_join(conteos, by = c("modelo", "metrica")) %>%
  transmute(modelo, metrica, aciertos, total, notas = nrow(binaria),
            hallazgos = n_distinct(binaria$id_base),
            valor = round(valor, 3), li = round(li, 3), ls = round(ls, 3))
write_csv(validacion_binaria, salida_binaria)

# Tabla 2: D contra A. McNemar compara los dos modelos en las mismas notas
# usando solo las notas donde uno acierta y el otro no (mcnemar.test()).
# Como trata las notas como independientes, al lado va el intervalo de la
# diferencia de aciertos sacado del bootstrap por hallazgo.
d_vs_a <- tibble(
  variable = c("quien", "respuesta"),
  notas = nrow(binaria),
  aciertos_d = c(sum(binaria$ok_quien_d), sum(binaria$ok_resp_d)),
  aciertos_a = c(sum(binaria$ok_quien_a), sum(binaria$ok_resp_a)),
  mcnemar_p = c(mcnemar.test(table(binaria$ok_quien_d, binaria$ok_quien_a))$p.value,
                mcnemar.test(table(binaria$ok_resp_d, binaria$ok_resp_a))$p.value)) %>%
  left_join(resultado_1e %>%
              filter(cifra %in% c("dif_quien_d_menos_a", "dif_respuesta_d_menos_a")) %>%
              mutate(variable = if_else(str_detect(cifra, "quien"), "quien", "respuesta")) %>%
              select(variable, diferencia = valor, li, ls), by = "variable") %>%
  mutate(across(c(mcnemar_p, diferencia, li, ls), ~ round(.x, 3)))
write_csv(d_vs_a, salida_d_vs_a)

# Tabla 3: corrección del % de colectivos del scraper y descomposición de la
# diferencia con la base: cuántos puntos explica el modelo (lo que deja
# pasar) y cuántos la fuente (las notas cuentan otros hallazgos).
correccion <- tibble(
  cifra = c("pct_base", "pct_scraper_observado", "sensibilidad_d", "pct_scraper_corregido",
            "diferencia_base_scraper", "explica_modelo", "explica_fuente"),
  valor = c(pct_base, pct_scraper, puntual$valor[puntual$cifra == "sensibilidad_d"],
            puntual$valor[puntual$cifra == "pct_scraper_corregido"], pct_base - pct_scraper,
            puntual$valor[puntual$cifra == "explica_modelo"],
            puntual$valor[puntual$cifra == "explica_fuente"])) %>%
  left_join(intervalos, by = "cifra") %>%
  mutate(across(c(valor, li, ls), ~ round(.x, 3)),
         medida_en = "notas del mismo hallazgo que la base (prueba de 04)")
write_csv(correccion, salida_correccion)

message("== 1e. Colectivo sí/no en ", nrow(binaria), " notas de ", n_distinct(binaria$id_base),
        " hallazgos, con intervalos del 95% (bootstrap por hallazgo) ==")
print(validacion_binaria, n = Inf)
print(d_vs_a)
print(correccion)

# ---- 2. Cobertura por estado y Spearman ----
# Hallazgos por estado en 2024 + 2025: base de reportajes sola (como el Excel)
# y muestra completa (base + scraper). Fosas de la Plataforma en los mismos años.
base  <- read_csv(archivo_base, col_types = cols(.default = col_character()))
pcdf  <- read_csv(archivo_pcdf_est, col_types = cols(cve_ent = col_character()))
# Los hallazgos que solo vienen de X (fuente = "x") no entran a las cifras:
# nadie los confirmó. La comparación con X va en la sección 5.
mapa_todo <- read_csv(archivo_mapa, col_types = cols(.default = col_character()))
mapa  <- mapa_todo %>% filter(fuente != "x")

estados <- pcdf %>%
  filter(anio %in% c(2024, 2025)) %>%
  group_by(cve_ent, estado) %>%
  summarise(fosas_prensa   = sum(fosas_prensa_bajo),
            fosas_fiscalia = sum(fosas_fiscalia_estatal), .groups = "drop") %>%
  left_join(base %>% filter(anio %in% c("2024", "2025")) %>% count(cve_ent, name = "hallazgos_base"),
            by = "cve_ent") %>%
  left_join(mapa %>% filter(anio %in% c("2024", "2025")) %>% count(cve_ent, name = "hallazgos_muestra"),
            by = "cve_ent") %>%
  mutate(hallazgos_base    = coalesce(hallazgos_base, 0L),
         hallazgos_muestra = coalesce(hallazgos_muestra, 0L))
write_csv(estados, salida_estados)

spearman <- tibble::tribble(
  ~comparacion,                                      ~referencia_excel, ~x,                  ~y,
  "Base de reportajes vs prensa de la Plataforma",   0.81,              "hallazgos_base",    "fosas_prensa",
  "Base de reportajes vs fiscalías estatales",       0.68,              "hallazgos_base",    "fosas_fiscalia",
  "Prensa vs fiscalías (referencia)",                0.66,              "fosas_prensa",      "fosas_fiscalia",
  "Muestra completa vs prensa de la Plataforma",     NA,                "hallazgos_muestra", "fosas_prensa",
  "Muestra completa vs fiscalías estatales",         NA,                "hallazgos_muestra", "fosas_fiscalia"
)
spearman$calculado <- NA_real_
for (i in seq_len(nrow(spearman))) {
  spearman$calculado[i] <- round(cor(estados[[spearman$x[i]]], estados[[spearman$y[i]]],
                                     method = "spearman"), 2)
}
message("== 2. Correlación de Spearman por estado (2024 + 2025, 32 estados) ==")
print(spearman %>% select(comparacion, referencia_excel, calculado))

# Figura: cada punto es un estado. Si la muestra cubre bien, los puntos suben
# juntos (más hallazgos en la muestra donde la prensa registra más fosas).
grafica <- ggplot(estados, aes(x = fosas_prensa, y = hallazgos_muestra)) +
  geom_point(color = "#2a78d6", size = 2) +
  geom_text(aes(label = estado), size = 2.6, vjust = -0.8, check_overlap = TRUE) +
  labs(title = "Hallazgos en la muestra vs. fosas registradas por la prensa (2024-2025)",
       subtitle = "Cada punto es un estado. La muestra no es un censo.",
       x = "Fosas según la prensa (Plataforma Ciudadana de Fosas, cifra baja)",
       y = "Hallazgos en la muestra (base + scraper)") +
  theme_minimal(base_size = 11)
ggsave(salida_figura, grafica, width = 8, height = 5.5, dpi = 150)

# ---- 3. Totales contra Causa en Común ----
# Fosas de la muestra en cada periodo (suma de las que dan cifra) y hallazgos
# que son fosas clandestinas.
mapa <- mapa %>% mutate(fecha_hallazgo = as.Date(fecha_hallazgo), num_fosas = as.integer(num_fosas))
causa_en_comun$fosas_base <- NA_integer_
causa_en_comun$fosas_muestra <- NA_integer_
causa_en_comun$hallazgos_fosa_muestra <- NA_integer_
for (i in seq_len(nrow(causa_en_comun))) {
  en_periodo <- mapa %>% filter(fecha_hallazgo >= as.Date(causa_en_comun$desde[i]),
                                fecha_hallazgo <= as.Date(causa_en_comun$hasta[i]))
  causa_en_comun$fosas_base[i]    <- sum(en_periodo$num_fosas[en_periodo$fuente == "base_reportajes"], na.rm = TRUE)
  causa_en_comun$fosas_muestra[i] <- sum(en_periodo$num_fosas, na.rm = TRUE)
  causa_en_comun$hallazgos_fosa_muestra[i] <- sum(en_periodo$tipo_sitio == "fosa_clandestina")
}
message("== 3. Totales nacionales contra Causa en Común ==")
print(causa_en_comun %>% mutate(cobertura_muestra = round(fosas_muestra / fosas_referencia, 2)) %>%
        select(-desde, -hasta))

# ---- 4. Control de 01a ----
# La suma por municipio (pcdf_desde_2024) debe dar lo mismo que la tabla por
# estado (pcdf_estatal) para fiscalías y prensa (cifra baja).
pcdf_mun <- read_csv(archivo_pcdf_mun, col_types = cols(cve_ent = col_character(), cve_mun = col_character()))
suma_mun <- pcdf_mun %>%
  group_by(fuente, anio = year) %>%
  summarise(fosas = sum(fosas_bajo), .groups = "drop")
suma_est <- pcdf %>%
  group_by(anio) %>%
  summarise(fiscalia_estatal = sum(fosas_fiscalia_estatal), fgr = sum(fosas_fgr),
            prensa = sum(fosas_prensa_bajo))
message("== 4. Plataforma: suma por municipio (01a) vs tabla por estado ==")
print(suma_mun)
print(suma_est)

# ---- 5. Antes y después de agregar X ----
# Por estado: hallazgos antes (sin X), hallazgos en las cifras ahora (base +
# medios, incluidos los que X confirmó), cuántos confirmó X y cuántos son
# solo de X. full_join() junta las cuatro cuentas por estado; coalesce() pone
# 0 donde un estado no tiene ninguno.
if (file.exists(archivo_sin_x)) {
  sin_x <- read_csv(archivo_sin_x, col_types = cols(.default = col_character()))
  comparacion_estado <- sin_x %>% count(estado, name = "antes") %>%
    full_join(mapa %>% count(estado, name = "despues_en_cifras"), by = "estado") %>%
    full_join(mapa_todo %>% filter(verificacion == "confirmado") %>% count(estado, name = "confirmados_por_x"),
              by = "estado") %>%
    full_join(mapa_todo %>% filter(fuente == "x") %>% count(estado, name = "solo_x"), by = "estado") %>%
    mutate(across(-estado, ~ coalesce(.x, 0L)),
           despues_con_solo_x = despues_en_cifras + solo_x,
           cambio             = despues_con_solo_x - antes) %>%
    arrange(desc(solo_x + confirmados_por_x))
  write_csv(comparacion_estado, salida_x_estado)

  # Por tipo de fuente: un hallazgo puede tener varios tipos ("institucional;
  # medio"); separate_longer_delim() pone cada tipo en su fila para contarlos.
  comparacion_tipo <- mapa_todo %>%
    filter(verificacion %in% c("confirmado", "solo_x")) %>%
    tidyr::separate_longer_delim(tipo_fuente, delim = "; ") %>%
    count(tipo_fuente, verificacion) %>%
    tidyr::pivot_wider(names_from = verificacion, values_from = n, values_fill = 0)
  write_csv(comparacion_tipo, salida_x_tipo)

  message("== 5. Antes y después de X ==")
  message("Hallazgos antes: ", nrow(sin_x), " | en las cifras ahora: ", nrow(mapa),
          " | confirmados por X: ", sum(mapa_todo$verificacion == "confirmado"),
          " | solo X (aparte): ", sum(mapa_todo$fuente == "x"))
  print(comparacion_estado, n = Inf)
  print(comparacion_tipo)
}

# ---- 6. Criterios de investigación ----
# Cifras para revisar si los criterios con los que juntamos los datos hacen
# lo que dicen. Solo notas de los siete medios (X va aparte). Cada bloque
# agrega filas a una tabla con tres columnas: criterio, indicador y valor.
notas_clas <- read_csv(archivo_notas_clas,
                       col_types = cols(.default = col_character(), fecha = col_date(),
                                        fecha_hallazgo = col_date())) %>%
  filter(fuente != "x")
criterios <- list()

# 6.1 Periodo: la pregunta es de 2024 a la fecha.
mapa_fechas <- as.Date(mapa$fecha_hallazgo)
criterios$periodo <- tibble(
  criterio  = "Periodo (2024 a la fecha)",
  indicador = c("Nota más vieja", "Nota más nueva", "Notas publicadas antes de 2024",
                "Hallazgos en las cifras con fecha antes de 2024"),
  valor     = c(as.character(min(notas_clas$fecha)), as.character(max(notas_clas$fecha)),
                sum(notas_clas$fecha < as.Date("2024-01-01")),
                sum(mapa_fechas < as.Date("2024-01-01"), na.rm = TRUE)))

# 6.2 Cuántas notas deja pasar cada paso. Las notas bajadas se cuentan con
# col_select (solo medio e id, sin leer el texto). Las de Claude: notas que
# la regla de 03 cuenta como hallazgo y que D no descartó.
bajadas <- do.call(rbind, lapply(list.files(dir_notas_raw, pattern = "^notas_wp_.*\\.csv$",
                                            full.names = TRUE), function(f) {
  read_csv(f, col_select = c(medio, id), col_types = cols(.default = col_character()))
})) %>% distinct(medio, id)
relevantes <- read_csv(archivo_notas_02, col_select = c(medio, id, fuente),
                       col_types = cols(.default = col_character())) %>%
  filter(fuente != "x")
cuentan_03 <- notas_clas %>% filter(menciona_hallazgo == "TRUE")
cuentan_d  <- cuentan_03 %>% filter(coalesce(cuenta_hallazgo_d, "TRUE") != "FALSE")
criterios$embudo <- tibble(
  criterio  = "Embudo de notas (siete medios)",
  indicador = c("Bajadas por las 5 búsquedas (01b)", "Pasan el filtro de relevancia (02)",
                "Cuentan un hallazgo según la regla de 03", "Siguen contando un hallazgo según D (05)",
                "Hallazgos del scraper en las cifras (06)"),
  valor     = c(nrow(bajadas), nrow(relevantes), nrow(cuentan_03), nrow(cuentan_d),
                sum(mapa$fuente != "base_reportajes")))

# 6.3 Cada término del filtro de 02. Para cada término: cuántas notas lo
# traen y cuántas lo traen SOLO a él (sin ninguno de los otros cuatro). De
# esas últimas, qué porcentaje cuenta un hallazgo según la regla de 03 y,
# de las que la regla de 03 sí cuenta, cuántas confirma D (D solo lee las
# notas que la regla de 03 deja pasar). Un término que casi nunca trae notas
# de un hallazgo concreto mete ruido al filtro, aunque luego 03 y D lo limpien.
coincidencias <- sapply(terminos_relevancia, function(t) str_detect(notas_clas$texto_min, t))
solo_uno <- rowSums(coincidencias) == 1
criterios$terminos <- do.call(rbind, lapply(seq_along(terminos_relevancia), function(j) {
  solo_este <- coincidencias[, j] & solo_uno
  leidas_d  <- solo_este & notas_clas$menciona_hallazgo == "TRUE" &
    !is.na(notas_clas$cuenta_hallazgo_d)
  tibble(criterio  = paste0("Filtro de 02: término \"", terminos_relevancia[j], "\""),
         indicador = c("Notas que lo traen", "Notas que solo traen este término",
                       "De esas, % que cuentan un hallazgo (regla 03)",
                       "De las que la regla 03 cuenta, % que D confirma"),
         valor     = c(sum(coincidencias[, j]), sum(solo_este),
                       round(100 * mean(notas_clas$menciona_hallazgo[solo_este] == "TRUE"), 1),
                       if (sum(leidas_d) == 0) NA else
                         round(100 * mean(notas_clas$cuenta_hallazgo_d[leidas_d] == "TRUE"), 1)))
}))

# 6.4 Ventana de la regla "mismo hallazgo" (05: mismo municipio y 3 días o
# menos). Se repite la misma agrupación de 05 con otras ventanas para ver
# cuánto cambia el número de hallazgos del scraper. Igual que en 05: la fecha
# es la que leyó D si es creíble; con municipio las notas se encadenan, y sin
# municipio se juntan por estado con una ventana fija desde la primera nota.
# No incluye el paso de cifras repetidas de 05 (junta unos 5 hallazgos).
# Recibe: fechas ordenadas y la ventana en días. Regresa: el número de grupo,
# midiendo cada grupo desde su primera fecha (igual que ventana_fija() en 05).
ventana_fija <- function(fechas, dias) {
  grupo  <- integer(length(fechas))
  inicio <- fechas[1]
  actual <- 1L
  for (i in seq_along(fechas)) {
    if (as.numeric(fechas[i] - inicio) > dias) {
      actual <- actual + 1L
      inicio <- fechas[i]
    }
    grupo[i] <- actual
  }
  grupo
}
para_agrupar <- cuentan_d %>%
  filter(!is.na(cve_ent)) %>%
  mutate(fecha_d   = as.Date(fecha_hallazgo_d, format = "%Y-%m-%d"),
         creible   = !is.na(fecha_d) & fecha_d >= as.Date("2023-01-01") & fecha_d <= fecha,
         fecha_h   = if_else(creible, fecha_d, fecha_hallazgo),
         lugar     = if_else(is.na(cve_mun), paste0(cve_ent, "-sin-municipio"), cve_mun)) %>%
  filter(!is.na(fecha_h)) %>%
  arrange(lugar, fecha_h)
criterios$ventana <- do.call(rbind, lapply(ventanas_dias, function(d) {
  grupos <- para_agrupar %>%
    group_by(lugar) %>%
    mutate(cadena = cumsum(is.na(lag(fecha_h)) | as.numeric(fecha_h - lag(fecha_h)) > d),
           numero = if (is.na(first(cve_mun))) ventana_fija(fecha_h, d) else cadena) %>%
    ungroup()
  tibble(criterio = "Regla de mismo hallazgo (05)",
         indicador = paste0("Hallazgos del scraper con ventana de ", d, " días"),
         valor = nrow(distinct(grupos, lugar, numero)))
}))

criterios_revision <- bind_rows(lapply(criterios, function(x) mutate(x, valor = as.character(valor))))
write_csv(criterios_revision, salida_criterios)
message("== 6. Criterios de investigación ==")
print(criterios_revision, n = Inf)

# ---- Revisión ----
message("Filas en validacion_modelo.csv: ", nrow(validacion_modelo),
        " | NA en precisión (categorías que el modelo nunca predijo): ",
        sum(is.na(validacion_modelo$precision)))
message("Filas en validacion_estados.csv: ", nrow(estados), " | NA: ", sum(is.na(estados)))
set.seed(2026)
estados %>% slice_sample(n = 5) %>% print()
