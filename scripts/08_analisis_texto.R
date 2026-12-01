# 08_analisis_texto.R
# Análisis de texto (NLP) de las notas: de qué hablan y qué temas aparecen.
# Sigue las sesiones 13 (lematización y TF-IDF) y 17 (modelado de tópicos).
#
# Entrada: data/processed/notas_clasificadas.csv  (salida de 04)
# Salidas: data/processed/notas_lemas.csv          palabras de cada nota ya lematizadas
#                                                  (caché: no se vuelve a calcular)
#          outputs/texto_palabras_por_topico.csv   las 10 palabras de cada tópico
#          outputs/texto_topicos_por_nota.csv      tópico dominante de cada nota (sin texto)
#          outputs/figuras/texto_*.png             siete gráficas
#          outputs/texto_0*.csv                    los datos de cada gráfica (cifras
#                                                  agregadas, sin texto), para que el
#                                                  reporte las dibuje interactivas
#
# Pasos:
#   1. Lematizar con udpipe: cada palabra se vuelve su forma de diccionario
#      ("hallaron" -> "hallar", "fosas" -> "fosa") y se etiqueta su tipo
#      (sustantivo, verbo, adjetivo, nombre propio...). Solo se quedan
#      sustantivos, adjetivos y verbos: así salen los NOMBRES PROPIOS, y con
#      ellos los nombres de víctimas, que nunca deben aparecer en las gráficas.
#   2. Palabras y pares de palabras (bigramas) más frecuentes.
#   3. TF-IDF por medio: qué palabras distinguen a cada medio de los demás.
#   4. Tópicos con LDA: se elige el número de tópicos con la perplejidad, se
#      leen sus palabras (beta) y el tópico dominante de cada nota (gamma).
#   5. Mapa de calor de tópicos por estado y peso de cada tópico por año.
#
# No es parte de la corrida mensual (como 07): se corre cuando se quiera
# actualizar el análisis. La primera vez tarda unos 12 minutos en lematizar.
# OJO: si cambian las notas, k o la semilla, los tópicos cambian de orden y
# de contenido; sus etiquetas se arman solas con sus palabras principales.
#
# Estado: LISTO.

library(tidyverse)    # dplyr, stringr, ggplot2, readr...
library(tidytext)     # bind_tf_idf(), reorder_within(), cast_dtm(), tidy()
library(topicmodels)  # LDA() y perplexity()
library(udpipe)       # lematización y tipo de palabra
library(here)

# ---- Parámetros ----
archivo_notas    <- here("data", "processed", "notas_clasificadas.csv")
archivo_lemas    <- here("data", "processed", "notas_lemas.csv")
# Errores de udpipe que se corrigen (dos columnas: lema_malo y lema_bueno).
# Se edita a mano: si aparece otro error, se agrega una fila.
archivo_correcciones <- here("data", "raw", "correcciones_lemas.csv")
dir_udpipe       <- here("data", "raw", "udpipe")     # el modelo de udpipe (29 MB)
archivo_topicos  <- here("outputs", "texto_topicos_por_nota.csv")
archivo_palabras <- here("outputs", "texto_palabras_por_topico.csv")
dir_figuras      <- here("outputs", "figuras")
dir_outputs      <- here("outputs")   # los datos de cada gráfica, en CSV (sin texto)

# Tipos de palabra que se conservan (etiquetas universales de udpipe):
# NOUN = sustantivo, ADJ = adjetivo, VERB = verbo. Se excluye PROPN (nombre
# propio) a propósito.
tipos_conservar <- c("NOUN", "ADJ", "VERB")

# Palabras que aparecen en casi cualquier nota y no dicen nada del tema
# (verbos de declaración y de tiempo). Se suman a las stopwords de la clase.
palabras_vacias_extra <- c("ser", "haber", "estar", "tener", "hacer", "decir",
                           "poder", "ir", "dar", "ver", "señalar", "indicar",
                           "informar", "mencionar", "agregar", "explicar",
                           "comentar", "asegurar", "añadir", "detallar",
                           "año", "día", "mes", "vez", "semana", "hora")

# Palabras de plantilla que los medios pegan a muchas notas y que no son de la
# nota (salían como lo "más distintivo" en el TF-IDF):
#   - aviso de republicación: "Este material puede ser libremente reproducido,
#     siempre y cuando se respete el crédito... sobre las lógicas de la
#     desaparición" -> "reproducido", "lógica". (udpipe lematizaba "respete"
#     como "respeter"; ahora se corrige a "respetar" y cuenta como esa palabra.)
#   - créditos y biografías: "Foto de portada", "Laboratorio de Estudios...",
#     "divulgación científica"
#   - hashtags: "#MediosAliados", "#AlianzaTerritorial"; "alio" es un error del
#     lematizador
palabras_plantilla <- c("reproducido", "lógica", "portada", "estudios",
                        "divulgación", "mediosaliados", "alianzaterritorial", "alio")

# Por ética: palabras que pueden ser un nombre de pila ("Dolores") o que van
# justo antes de un nombre ("doña"). Se quitan aunque udpipe las marque como
# sustantivo.
palabras_nombre <- c("dolores", "doña")

# Filtro por frecuencia documental, como en la sesión 17: una palabra debe
# estar en al menos 10 notas (quita ruido y nombres sueltos) y en no más de la
# mitad (las que están en todas no distinguen temas).
min_notas  <- 10
max_parte  <- 0.5

# TF-IDF por medio: una palabra entra solo si sale en 5 notas o más de ese
# medio (si no, la sube una sola nota larga), y no entran los nombres
# propios que udpipe dejó pasar como sustantivo: si la palabra aparece con
# mayúscula a mitad de oración más de la mitad de las veces, es un nombre.
min_notas_medio   <- 5
parte_mayusculas  <- 0.5

# El número de tópicos se revisa aparte, en 08b_numero_topicos.R.
# Números de tópicos que se prueban y semilla para que todo salga igual
valores_k <- c(4, 6, 8, 10, 12)
semilla   <- 2026

# Tamaño del lote para lematizar (de 200 en 200 para no llenar la memoria)
tamano_lote <- 200

# ---- Leer ----
notas <- read_csv(archivo_notas, col_types = cols(.default = col_character(),
                                                  fecha = col_date()))
notas <- notas %>%
  mutate(doc = paste(medio, id, sep = "|")) %>%   # identificador único de la nota
  select(doc, medio, id, fecha, cve_ent, estado, menciona_hallazgo, texto, fuente)

# ---- 1. Lematizar con udpipe (con caché) ----
# Si ya existe notas_lemas.csv, solo se lematizan las notas que falten.
if (file.exists(archivo_lemas)) {
  lemas <- read_csv(archivo_lemas, col_types = cols(.default = col_character(),
                                                    orden = col_integer()))
} else {
  lemas <- tibble(doc = character(), oracion = character(), orden = integer(),
                  lema = character(), tipo = character())
}
pendientes <- notas %>% filter(!doc %in% lemas$doc)
message("Notas por lematizar: ", nrow(pendientes))

if (nrow(pendientes) > 0) {
  # El modelo de udpipe para español se baja una sola vez (como en la sesión 13)
  dir.create(dir_udpipe, showWarnings = FALSE)
  archivo_modelo <- list.files(dir_udpipe, pattern = "spanish.*\\.udpipe$", full.names = TRUE)
  if (length(archivo_modelo) == 0) {
    archivo_modelo <- udpipe_download_model(language = "spanish", model_dir = dir_udpipe)$file_model
  }
  modelo_ud <- udpipe_load_model(archivo_modelo[1])

  # Un for recorre las notas de 200 en 200; udpipe_annotate() + as.data.frame()
  # regresa una fila por palabra con su lema (lemma), su tipo (upos), la
  # oración (sentence_id) y su lugar en la oración (token_id).
  lista <- list()
  inicios <- seq(1, nrow(pendientes), by = tamano_lote)
  for (i in inicios) {
    lote <- pendientes[i:min(i + tamano_lote - 1, nrow(pendientes)), ]
    anotado <- udpipe_annotate(modelo_ud, x = lote$texto, doc_id = lote$doc,
                               parser = "none") %>%
      as.data.frame() %>%
      filter(upos %in% tipos_conservar, !is.na(lemma)) %>%
      transmute(doc = doc_id, oracion = as.character(sentence_id),
                orden = as.integer(token_id),
                lema = str_to_lower(lemma), tipo = upos)
    lista[[length(lista) + 1]] <- anotado
    message("  lematizadas ", min(i + tamano_lote - 1, nrow(pendientes)), " de ", nrow(pendientes))
  }
  lemas <- bind_rows(lemas, do.call(rbind, lista))
  write_csv(lemas, archivo_lemas)
}

# ---- Corregir lemas ----
# udpipe se equivoca con algunas palabras: a "fosas" le pone "foso" (unas
# 2,000 veces), a "narcofosa" le pone "narcofoso" y divide "clandestina" y
# "clandestino", así que "fosa clandestina" salía como dos bigramas. La caché
# (notas_lemas.csv) guarda lo que dio udpipe tal cual; aquí, justo después de
# leerla, cada lema_malo se cambia por su lema_bueno. left_join() trae la
# corrección de cada lema (NA si no tiene) y coalesce() se queda con la
# corrección o, si no hay, con el lema original.
correcciones <- read_csv(archivo_correcciones, col_types = cols(.default = col_character()))
lemas <- lemas %>%
  left_join(correcciones, by = c("lema" = "lema_malo")) %>%
  mutate(lema = coalesce(lema_bueno, lema)) %>%
  select(-lema_bueno)

# ---- Limpiar las palabras ----
# Se quitan: stopwords de la clase (tm), las extra, las de plantilla, las que
# pueden ser nombres, palabras de menos de 3 letras y lo que no sean solo
# letras (números, símbolos). Solo notas que siguen en la base.
stopwords_es <- tm::stopwords(kind = "es")

palabras <- lemas %>%
  filter(doc %in% notas$doc,
         !lema %in% stopwords_es,
         !lema %in% palabras_vacias_extra,
         !lema %in% palabras_plantilla,
         !lema %in% palabras_nombre,
         str_length(lema) >= 3,
         str_detect(lema, "^[a-záéíóúüñ]+$")) %>%
  left_join(notas %>% select(doc, medio, cve_ent, estado, fecha, menciona_hallazgo, fuente),
            by = "doc")

# Los posts de X (01d) se analizan APARTE, en la sección 6. Todo lo de las
# secciones 2 a 5 (palabras, TF-IDF y tópicos) usa solo las notas de los
# siete medios, igual que sin X. En X se quitan además
# "[nombre]", "[cuenta]" e "[iniciales]", que puso 01d al borrar datos.
palabras_x <- palabras %>% filter(fuente == "x", !lema %in% c("nombre", "cuenta", "iniciales"))
palabras   <- palabras %>% filter(fuente != "x")

# Frecuencia documental: en cuántas notas aparece cada palabra
n_notas <- n_distinct(palabras$doc)
frecuencia_documental <- palabras %>%
  distinct(doc, lema) %>%
  count(lema, name = "num_notas") %>%
  arrange(-num_notas)

vocabulario <- frecuencia_documental %>%
  filter(num_notas >= min_notas, num_notas <= max_parte * n_notas)

message("Palabras distintas: ", nrow(frecuencia_documental),
        " | vocabulario después del filtro: ", nrow(vocabulario))

# ---- 2. Palabras y bigramas más frecuentes ----
# En cuántas notas que cuentan un hallazgo aparece cada palabra.
frecuentes <- palabras %>%
  filter(menciona_hallazgo == "TRUE") %>%
  distinct(doc, lema) %>%
  count(lema, name = "notas") %>%
  slice_max(notas, n = 20, with_ties = FALSE)
write_csv(frecuentes, file.path(dir_outputs, "texto_01_palabras_frecuentes.csv"))

grafica_frecuentes <- frecuentes %>%
  ggplot(aes(x = notas, y = fct_reorder(lema, notas))) +
  geom_col(fill = "#2a78d6") +
  labs(title = "Palabras más frecuentes en las notas que cuentan un hallazgo",
       subtitle = "Número de notas en que aparece cada palabra (lematizada)",
       x = "Notas", y = NULL) +
  theme_minimal()
ggsave(file.path(dir_figuras, "texto_01_palabras_frecuentes.png"), grafica_frecuentes,
       width = 8, height = 5.5, dpi = 150, bg = "white")

# Bigramas: dos palabras de contenido seguidas dentro de la misma oración
# (lead() trae la palabra siguiente). Se cuentan en cuántas notas aparecen.
bigramas <- palabras %>%
  filter(menciona_hallazgo == "TRUE") %>%
  arrange(doc, oracion, orden) %>%
  group_by(doc, oracion) %>%
  mutate(siguiente = lead(lema)) %>%
  ungroup() %>%
  filter(!is.na(siguiente)) %>%
  mutate(bigrama = paste(lema, siguiente)) %>%
  distinct(doc, bigrama) %>%
  count(bigrama, name = "notas") %>%
  filter(notas >= min_notas) %>%
  slice_max(notas, n = 15, with_ties = FALSE)
write_csv(bigramas, file.path(dir_outputs, "texto_02_bigramas.csv"))

grafica_bigramas <- bigramas %>%
  ggplot(aes(x = notas, y = fct_reorder(bigrama, notas))) +
  geom_col(fill = "#2a78d6") +
  labs(title = "Pares de palabras (bigramas) más frecuentes",
       subtitle = "Notas que cuentan un hallazgo",
       x = "Notas", y = NULL) +
  theme_minimal()
ggsave(file.path(dir_figuras, "texto_02_bigramas.png"), grafica_bigramas,
       width = 8, height = 5, dpi = 150, bg = "white")

# ---- 3. TF-IDF por medio ----
# Como en la sesión 13: cada medio es un "documento". bind_tf_idf() da peso
# alto a las palabras frecuentes en un medio y raras en los demás.
# Antes se quedaban arriba palabras de una sola nota larga ("software") y
# algunos nombres. Ahora:
#   1. una palabra solo cuenta en un medio si sale en 5 notas o más de él;
#   2. de las 25 con más peso en cada medio se quitan las que parecen nombre
#      propio (ver mayusculas()), y se quedan las 10 primeras.
notas_por_medio <- palabras %>%
  distinct(medio, doc, lema) %>%
  count(medio, lema, name = "notas_medio")
candidatas <- palabras %>%
  semi_join(vocabulario, by = "lema") %>%
  count(medio, lema) %>%
  bind_tf_idf(term = lema, document = medio, n = n) %>%
  left_join(notas_por_medio, by = c("medio", "lema")) %>%
  filter(notas_medio >= min_notas_medio) %>%
  group_by(medio) %>%
  slice_max(tf_idf, n = 25, with_ties = FALSE) %>%
  ungroup()

# Recibe: una palabra en minúsculas y los textos originales de las notas.
# Regresa: qué parte de sus apariciones va con mayúscula sin estar al inicio
#          de una oración (más de la mitad = se usa como nombre propio).
# Regex: (?<![.!?¿¡]\\s) = que lo de antes no sea fin de oración y un espacio;
#        \\b...\\b = la palabra completa. "Debate" a mitad de oración cuenta
#        como mayúscula; "Debate" después de un punto, no.
mayusculas <- function(palabra, textos) {
  con_mayuscula <- str_c(str_to_upper(str_sub(palabra, 1, 1)), str_sub(palabra, 2))
  n_mayuscula <- sum(str_count(textos, str_c("(?<![.!?¿¡]\\s)\\b", con_mayuscula, "\\b")))
  n_minuscula <- sum(str_count(textos, str_c("\\b", palabra, "\\b")))
  n_mayuscula / max(1, n_mayuscula + n_minuscula)
}
textos_medios <- notas %>% filter(fuente != "x") %>% pull(texto)
revisar <- distinct(candidatas, lema)
revisar$parte_mayuscula <- sapply(revisar$lema, mayusculas, textos = textos_medios)
nombres_propios <- revisar %>% filter(parte_mayuscula > parte_mayusculas) %>% pull(lema)
message("TF-IDF: se quitan por parecer nombre propio: ", str_c(nombres_propios, collapse = ", "))

tfidf_medio <- candidatas %>%
  filter(!lema %in% nombres_propios) %>%
  group_by(medio) %>%
  slice_max(tf_idf, n = 10, with_ties = FALSE) %>%
  ungroup()
write_csv(tfidf_medio, file.path(dir_outputs, "texto_03_tfidf_por_medio.csv"))

grafica_tfidf <- tfidf_medio %>%
  ggplot(aes(x = tf_idf, y = reorder_within(lema, tf_idf, medio))) +
  geom_col(fill = "#2a78d6") +
  scale_y_reordered() +
  facet_wrap(~ str_wrap(medio, 22), scales = "free", ncol = 4) +
  labs(title = "Palabras que distinguen a cada medio (TF-IDF)",
       x = "TF-IDF", y = NULL) +
  theme_minimal() +
  theme(axis.text.x = element_text(size = 6))
ggsave(file.path(dir_figuras, "texto_03_tfidf_por_medio.png"), grafica_tfidf,
       width = 12, height = 7, dpi = 150, bg = "white")

# ---- 4. Tópicos con LDA ----
# Matriz documento-término (sesión 17): una fila por nota, una columna por
# palabra del vocabulario, y en cada celda cuántas veces aparece.
conteo <- palabras %>%
  semi_join(vocabulario, by = "lema") %>%
  count(doc, lema)
dtm <- conteo %>% cast_dtm(document = doc, term = lema, value = n)

# ¿Cuántos tópicos? Perplejidad en el 20% de notas que el modelo no vio:
# entre más baja, mejor generaliza. Mismo patrón de tabla vacía + rbind().
set.seed(semilla)
docs_prueba <- sample(unique(conteo$doc), size = round(0.2 * n_distinct(conteo$doc)))
dtm_entrenamiento <- conteo %>% filter(!doc %in% docs_prueba) %>%
  cast_dtm(document = doc, term = lema, value = n)
dtm_prueba <- conteo %>% filter(doc %in% docs_prueba) %>%
  cast_dtm(document = doc, term = lema, value = n)

tabla_perplejidad <- tibble()
for (k in valores_k) {
  modelo_k <- LDA(dtm_entrenamiento, k = k, control = list(seed = semilla))
  tabla_perplejidad <- rbind(tabla_perplejidad,
                             tibble(k = k, perplejidad = perplexity(modelo_k, newdata = dtm_prueba)))
  message("  listo el modelo con k = ", k)
}
k_final <- tabla_perplejidad %>% slice_min(perplejidad) %>% pull(k)
write_csv(tabla_perplejidad, file.path(dir_outputs, "texto_04_perplejidad.csv"))

grafica_perplejidad <- tabla_perplejidad %>%
  ggplot(aes(x = k, y = perplejidad)) +
  geom_line(color = "#2a78d6") +
  geom_point(color = "#2a78d6", size = 3) +
  geom_point(data = tabla_perplejidad %>% slice_min(perplejidad), color = "#eb6834", size = 5) +
  scale_x_continuous(breaks = valores_k) +
  labs(title = str_c("Perplejidad por número de tópicos: se usa k = ", k_final),
       subtitle = str_c("Calculada en el 20% de notas que no se usó para entrenar. Baja siempre al subir k;\n",
                        "no se prueban más de ", max(valores_k), " tópicos para que se puedan leer"),
       x = "Número de tópicos (k)", y = "Perplejidad (menor es mejor)") +
  theme_minimal()
ggsave(file.path(dir_figuras, "texto_04_perplejidad.png"), grafica_perplejidad,
       width = 8, height = 5, dpi = 150, bg = "white")

# Modelo final con el k elegido y todas las notas
lda_modelo <- LDA(dtm, k = k_final, control = list(seed = semilla))

# Beta: probabilidad de cada palabra en cada tópico. La etiqueta de cada
# tópico son sus 4 palabras principales (el nombre "humano" se pone al leerlas).
# El número va con dos dígitos (T01, T02... T12) para que las gráficas los
# ordenen bien: si no, R pone T10 antes de T2.
beta <- tidy(lda_modelo, matrix = "beta")
top_palabras <- beta %>%
  group_by(topic) %>%
  slice_max(beta, n = 10, with_ties = FALSE) %>%
  ungroup()
etiquetas <- top_palabras %>%
  group_by(topic) %>%
  summarise(etiqueta = str_c("T", sprintf("%02d", first(topic)), ": ",
                             str_c(head(term, 4), collapse = ", ")))
write_csv(top_palabras %>% left_join(etiquetas, by = "topic") %>%
            mutate(beta = round(beta, 4)), archivo_palabras)

grafica_beta <- top_palabras %>%
  left_join(etiquetas, by = "topic") %>%
  ggplot(aes(x = beta, y = reorder_within(term, beta, etiqueta))) +
  geom_col(fill = "#2a78d6") +
  scale_y_reordered() +
  facet_wrap(~ str_wrap(etiqueta, 30), scales = "free_y", ncol = 4) +
  labs(title = "Las 10 palabras más probables de cada tópico",
       x = "beta: P(palabra | tópico)", y = NULL) +
  theme_minimal() +
  theme(axis.text.x = element_text(size = 6))
ggsave(file.path(dir_figuras, "texto_05_palabras_por_topico.png"), grafica_beta,
       width = 13, height = 7, dpi = 150, bg = "white")

# Gamma: proporción de cada tópico en cada nota. El tópico dominante es el de
# mayor gamma.
gamma <- tidy(lda_modelo, matrix = "gamma") %>%
  rename(doc = document) %>%
  left_join(etiquetas, by = "topic") %>%
  left_join(notas %>% select(doc, medio, id, fecha, cve_ent, estado), by = "doc")

topico_dominante <- gamma %>%
  group_by(doc) %>%
  slice_max(gamma, n = 1, with_ties = FALSE) %>%
  ungroup()

write_csv(topico_dominante %>%
            transmute(medio, id, fecha, cve_ent, estado, topico = topic,
                      topico_dominante = etiqueta, gamma = round(gamma, 3)),
          archivo_topicos)

# ---- 5. Mapa de calor de tópicos por estado y tópicos por año ----
# Para los 12 estados con más notas: qué parte de sus notas tiene a cada
# tópico como dominante. geom_tile() pinta cada celda según esa proporción.
estados_top <- topico_dominante %>%
  filter(!is.na(estado)) %>%
  count(estado, sort = TRUE) %>%
  slice_head(n = 12)

topicos_estado <- topico_dominante %>%
  filter(estado %in% estados_top$estado) %>%
  count(estado, etiqueta) %>%
  group_by(estado) %>%
  mutate(proporcion = round(n / sum(n), 3)) %>%
  ungroup()
write_csv(topicos_estado, file.path(dir_outputs, "texto_06_topicos_por_estado.csv"))

grafica_calor <- topicos_estado %>%
  ggplot(aes(x = str_wrap(etiqueta, 18), y = fct_rev(estado), fill = proporcion)) +
  geom_tile(color = "white") +
  scale_fill_gradient(low = "#F4F6F8", high = "#b2182b", labels = scales::percent) +
  labs(title = "Mapa de calor: tópico dominante de las notas en cada estado",
       subtitle = "12 estados con más notas; cada fila suma 100%",
       x = NULL, y = NULL, fill = "Notas") +
  theme_minimal() +
  theme(axis.text.x = element_text(size = 7))
ggsave(file.path(dir_figuras, "texto_06_mapa_calor_topicos_estado.png"), grafica_calor,
       width = 12, height = 6, dpi = 150, bg = "white")

# Peso de cada tópico por año: suma de gamma del año convertida en proporción
topicos_anio <- gamma %>%
  mutate(anio = format(fecha, "%Y")) %>%
  group_by(anio, etiqueta) %>%
  summarise(gamma_total = sum(gamma), .groups = "drop") %>%
  group_by(anio) %>%
  mutate(proporcion = round(gamma_total / sum(gamma_total), 3)) %>%
  ungroup()
write_csv(topicos_anio, file.path(dir_outputs, "texto_07_topicos_por_anio.csv"))

grafica_anio <- topicos_anio %>%
  ggplot(aes(x = anio, y = proporcion, fill = str_wrap(etiqueta, 30))) +
  geom_col() +
  scale_y_continuous(labels = scales::percent) +
  labs(title = "Peso de cada tópico en las notas de cada año",
       x = NULL, y = NULL, fill = NULL) +
  theme_minimal() +
  theme(legend.text = element_text(size = 7))
ggsave(file.path(dir_figuras, "texto_07_topicos_por_anio.png"), grafica_anio,
       width = 10, height = 5.5, dpi = 150, bg = "white")

# ---- 6. Posts de X, aparte ----
# Lo mismo que en la sección 2, pero en los posts de X que cuentan un hallazgo:
# palabras y pares de palabras más frecuentes. Y en qué tópicos caen: los
# tópicos NO se vuelven a calcular; posterior() usa el modelo LDA de la
# sección 4 (entrenado solo con notas de medios) para dar la mezcla de
# tópicos de cada post, y de ahí su tópico dominante.
if (nrow(palabras_x) > 0) {
  frecuentes_x <- palabras_x %>%
    filter(menciona_hallazgo == "TRUE") %>%
    distinct(doc, lema) %>%
    count(lema, name = "notas") %>%
    slice_max(notas, n = 20, with_ties = FALSE)
  write_csv(frecuentes_x, file.path(dir_outputs, "texto_01b_palabras_frecuentes_x.csv"))

  bigramas_x <- palabras_x %>%
    filter(menciona_hallazgo == "TRUE") %>%
    arrange(doc, oracion, orden) %>%
    group_by(doc, oracion) %>%
    mutate(siguiente = lead(lema)) %>%
    ungroup() %>%
    filter(!is.na(siguiente)) %>%
    mutate(bigrama = paste(lema, siguiente)) %>%
    distinct(doc, bigrama) %>%
    count(bigrama, name = "notas") %>%
    slice_max(notas, n = 15, with_ties = FALSE)
  write_csv(bigramas_x, file.path(dir_outputs, "texto_02b_bigramas_x.csv"))

  # Matriz documento-término de los posts, solo con palabras del vocabulario
  # del modelo (las demás no las conoce).
  dtm_x <- palabras_x %>%
    filter(lema %in% vocabulario$lema) %>%
    count(doc, lema) %>%
    cast_dtm(document = doc, term = lema, value = n)
  dominante_x <- as_tibble(posterior(lda_modelo, newdata = dtm_x)$topics, rownames = "doc") %>%
    pivot_longer(-doc, names_to = "topic", values_to = "gamma") %>%
    mutate(topic = as.integer(topic)) %>%
    group_by(doc) %>%
    slice_max(gamma, n = 1, with_ties = FALSE) %>%
    ungroup() %>%
    left_join(etiquetas, by = "topic")

  # Qué parte de las notas de medios y de los posts de X tiene a cada tópico
  # como dominante.
  topicos_fuente <- bind_rows(
    topico_dominante %>% count(etiqueta) %>% mutate(fuente = "Notas de medios"),
    dominante_x %>% count(etiqueta) %>% mutate(fuente = "Posts de X")) %>%
    group_by(fuente) %>%
    mutate(proporcion = round(n / sum(n), 3)) %>%
    ungroup()
  write_csv(topicos_fuente, file.path(dir_outputs, "texto_08_topicos_por_fuente.csv"))

  grafica_fuente <- topicos_fuente %>%
    ggplot(aes(x = proporcion, y = fct_rev(etiqueta), fill = fuente)) +
    geom_col(position = position_dodge(width = 0.8), width = 0.75) +
    scale_fill_manual(values = c("Notas de medios" = "#2a78d6", "Posts de X" = "#22202b")) +
    scale_x_continuous(labels = scales::percent) +
    labs(title = "Tópico dominante: notas de medios y posts de X",
         x = "Parte de las notas o posts", y = NULL, fill = NULL) +
    theme_minimal() +
    theme(legend.position = "top")
  ggsave(file.path(dir_figuras, "texto_08_topicos_por_fuente.png"), grafica_fuente,
         width = 10, height = 6.5, dpi = 150, bg = "white")
  message("Posts de X analizados aparte: ", n_distinct(palabras_x$doc),
          " | con tópico dominante: ", nrow(dominante_x))
}

# ---- Revisión ----
message("Notas analizadas: ", n_notas, " | palabras (lemas) conservadas: ", nrow(palabras))
message("Tópicos (k): ", k_final)
print(tabla_perplejidad)
print(etiquetas, n = Inf)

# Notas por tópico dominante
topico_dominante %>% count(etiqueta, sort = TRUE) %>% print()

# NA por columna de la tabla de tópicos (estado puede faltar en pocas notas)
print(colSums(is.na(read_csv(archivo_topicos, show_col_types = FALSE))))

# Muestra de 5 notas (sin texto)
set.seed(semilla)
read_csv(archivo_topicos, show_col_types = FALSE) %>% slice_sample(n = 5) %>% print()
