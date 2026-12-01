# 04_clasificacion.R
# El modelo de texto del reto: clasifica cada nota en
#   quien_encontro:      colectivo | conjunto | autoridad | ciudadano_denuncia | no_especificado
#   respuesta_autoridad: acudio_proceso | acudio_con_retraso | no_acudio |
#                        colectivo_proceso_solo | amenazas_criminalizacion |
#                        minimizo_nego | no_especificado
#
# Entradas: data/processed/notas_extraidas.csv                    (salida de 03)
#           data/raw/reportajes/hallazgos_reportajes_2024_2026.csv (etiquetas a mano)
#           data/raw/inegi/municipios_inegi.csv                    (claves de municipio)
# Salidas:  data/processed/notas_clasificadas.csv  (cada nota con su clasificación)
#           data/processed/prueba_modelo.csv       (predicciones en el conjunto de
#                                                   prueba; 07 calcula precisión y recall)
#           data/processed/prueba_modelo_c.csv     (A, B y C en las notas de prueba
#                                                   del modelo C; sin texto)
#           data/processed/prueba_modelo_c_x.csv   (lo mismo en posts de X: prueba aparte)
#
# Tres modelos para comparar:
#   A. Diccionario con regex (stringr): palabras de colectivo, autoridad o
#      vecinos CERCA de un verbo de hallazgo, y frases de lo que hizo la autoridad.
#   B. LLM con salida JSON (ellmer, sesiones 07-08). Corre en esta computadora
#      con Ollama (modelo gemma3:4b, unos 3 GB), así que no necesita llave de
#      API y el texto de las notas no sale de la máquina. En una computadora
#      sin Ollama el script sigue: B queda vacío y se usa A.
#      (Antes se usaba gemma4:e4b, pero ocupa cerca de 10 GB de memoria y la
#      computadora se quedaba sin memoria; se cambió por uno más chico.)
#   C. Modelo supervisado de aprendizaje automático, como en las sesiones 14 y
#      15: el texto se convierte en una matriz TF-IDF (textrecipes) y una
#      regresión logística con glmnet (tidymodels) aprende de las notas
#      etiquetadas a mano. Responde una pregunta sí/no: ¿lo encontró un
#      colectivo (solo o con la autoridad)?
#
# Posts de X (01d): A, B y C los clasifican igual que a las notas, pero no
# entran al conjunto de prueba ni al entrenamiento de C (usar_x_en_prueba).
# Los posts de X del mismo hallazgo que la base forman una prueba APARTE
# (texto_usado = "x_mismo_hallazgo"), con métricas propias en 07. El LLM (B)
# los clasifica primero cuando Ollama está prendido y hay memoria.
#
# El LLM tarda varios segundos por nota en esta computadora, así que:
#   - primero clasifica las notas del conjunto de prueba; después, como máximo
#     max_notas_llm notas que cuentan un hallazgo, de la más nueva a la más vieja;
#   - lo que ya clasificó en corridas anteriores CON EL MISMO MODELO se
#     reutiliza (se lee de la salida anterior; la columna modelo_b dice qué
#     modelo dio cada respuesta) y guarda su avance cada 10 notas. Así cada mes
#     solo clasifica las notas nuevas. Si se cambia de modelo, todo se vuelve a
#     clasificar, para no comparar respuestas de modelos distintos.
#
# Conjunto de prueba: la base de reportajes trae 262 hallazgos etiquetados a
# mano. Se comparan contra tres tipos de texto:
#   1. nota_completa: notas descargadas cuya liga está en la base (pocas,
#      porque la base usa sobre todo otros medios).
#   2. mismo_hallazgo: notas de otros medios que cuentan el mismo hallazgo
#      (mismo municipio y fechas a 3 días o menos). Etiqueta aproximada: otro
#      medio puede contar la historia distinto.
#   3. cita: la frase de la nota que guardó la base (mediana de 10 palabras).
#      Solo con el modelo A: casi nunca dice quién encontró (10 de 262 nombran
#      a un colectivo), así que no sirve para comparar modelos.
#
# Estado: LISTO.

# tidymodels va primero: el paquete recipes (que viene con tidymodels) también
# tiene una función fixed(), y al cargar stringr después se usa la de stringr.
# Pero si stringr ya estaba cargado (00_actualizar_mes.R corre 02 y 03 antes en
# la misma sesión), recipes la tapa. Por eso abajo se escribe stringr::fixed().
library(tidymodels)   # modelo C: partición, receta, modelo y métricas
library(textrecipes)  # modelo C: pasos de texto (tokenizar, TF-IDF)
library(themis)       # modelo C: balancear clases (step_downsample)
library(glmnet)       # modelo C: motor de la regresión logística
library(readr)
library(dplyr)
library(stringr)
library(httr)
library(ellmer)
library(here)

# ---- Parámetros ----
archivo_entrada    <- here("data", "processed", "notas_extraidas.csv")
archivo_base       <- here("data", "raw", "reportajes", "hallazgos_reportajes_2024_2026.csv")
archivo_municipios <- here("data", "raw", "inegi", "municipios_inegi.csv")
archivo_salida     <- here("data", "processed", "notas_clasificadas.csv")
archivo_prueba     <- here("data", "processed", "prueba_modelo.csv")
archivo_prueba_c   <- here("data", "processed", "prueba_modelo_c.csv")
archivo_cv_c       <- here("data", "processed", "modelo_c_validacion_cruzada.csv")
archivo_prueba_c_x <- here("data", "processed", "prueba_modelo_c_x.csv")   # C en posts de X
archivo_coef_c     <- here("outputs", "modelo_c_coeficientes.csv")         # peso de cada palabra en C
# Vocabulario de C: los lemas que udpipe reconoció como sustantivo, adjetivo o
# verbo en 08. No trae nombres propios, así que sirve para quitarlos de C.
archivo_lemas      <- here("data", "processed", "notas_lemas.csv")

# Modelo C: 70% de las notas etiquetadas para entrenar y 30% para probar
# (como en la sesión 15), validación cruzada de 5 pliegues y una semilla para
# que todo salga igual cada vez.
proporcion_entrenamiento <- 0.7
pliegues_cv <- 5
semilla <- 2026

# Posts de X (01d): por ahora NO entran al conjunto de prueba ni al
# entrenamiento del modelo C, para que las métricas y los modelos queden igual
# que sin X. Con TRUE entrarían como ejemplos "mismo_hallazgo";
# la revisión del final dice cuántos serían.
usar_x_en_prueba <- FALSE

# LLM: si usar_llm es FALSE o Ollama no responde, solo se usa el modelo A.
# Se puede apagar sin editar el script con la variable de entorno USAR_LLM=FALSE
# (por ejemplo, cuando la computadora no tiene memoria libre). Las respuestas
# del LLM que ya estaban guardadas se reutilizan igual.
usar_llm      <- Sys.getenv("USAR_LLM", "TRUE") == "TRUE"
modelo_llm    <- "gemma3:4b"   # se baja una vez con: ollama pull gemma3:4b
max_notas_llm <- 50     # notas fuera de la prueba que clasifica el LLM por corrida
palabras_llm  <- 250    # el LLM lee el título y las primeras 250 palabras

# Qué modelo se usa en la columna final: "A" = regex; "B" = el LLM local
# cuando tiene respuesta; "D" = Claude Sonnet 5.5 (04b) cuando tiene
# respuesta. Si el modelo elegido no tiene respuesta para una nota, se usa A.
# Se decide con los resultados de 07_validacion.R.
# Usamos "D" porque cumplió la regla que fijamos antes de correrlo (ganarle
# a A en quién, en respuesta y en las negativas). B no sirvió: empataba con A
# en quién encontró y casi nunca reconocía las respuestas negativas. En las
# 123 notas del mismo hallazgo: quién 61% (A 53%), respuesta 63% (A 50%) y
# encontró 12 de 31 respuestas negativas (A 8), con 80% de precisión.
# Con McNemar (07, sección 1e) la ventaja es clara en la respuesta
# (p = 0.012); en quién va en la misma dirección, pero no es significativa
# con 123 notas (p = 0.089).
# También probamos E (Claude Opus 5.5, 04b) con la misma regla contra D:
# acertó un poco más en quién (64%) y en negativas (13 de 31), pero empató
# en la respuesta (63%), así que no reemplazó a D. Este script solo sabe
# usar A, B o D como columna final.
modelo_final <- "D"
archivo_claude <- here("data", "processed", "notas_claude.csv")   # respuestas de D (04b)
version_claude <- "v1"

# Misma regla que 05 para decir que dos textos hablan del mismo hallazgo.
dias_mismo_hallazgo <- 3

# Categorías permitidas (data/raw/reportajes/diccionario.csv).
categorias_quien <- c("colectivo", "conjunto", "autoridad",
                      "ciudadano_denuncia", "no_especificado")
categorias_respuesta <- c("acudio_proceso", "acudio_con_retraso", "no_acudio",
                          "colectivo_proceso_solo", "amenazas_criminalizacion",
                          "minimizo_nego", "no_especificado")

# ---- Diccionario del modelo A ----
# Todas se buscan en texto_min (minúsculas, sin acentos; la ñ se queda).
# Quién: grupos de palabras.
colectivos  <- "colectivos?|madres buscadoras|buscadoras|buscadores|familias buscadoras|rastreadoras|sabuesos|madres en busqueda"
autoridades <- "fiscalia|fge|fgr|guardia nacional|ejercito|sedena|marina|semar|policias?|comision (estatal |local |nacional )?de busqueda|autoridades|agentes|militares|peritos|seguridad publica"
ciudadanos  <- "vecinos|trabajadores|pobladores|campesinos|jornaleros|albañiles|pescadores|lugareños|transeuntes?|denuncia anonima|reporte ciudadano|llamada anonima"
verbos      <- "hall\\w*|localiz\\w*|encontr\\w*|descubr\\w*|ubicaron"

# Búsqueda coordinada entre colectivo y autoridad.
# Atrapa: "en coordinacion con la fiscalia", "acompañadas por la guardia nacional".
coordinacion <- "en coordinacion con|de manera coordinada|busqueda (conjunta|coordinada)|en conjunto con|acompañad[oa]s? (por|de)"

# Qué hizo la autoridad (en orden de prioridad, de la más grave a la más común).
# minimizo atrapa: "la fiscalia nego", "no se trata de un crematorio", "no era una fosa".
minimizo   <- "\\b(nego|negaron|descarto|descartaron|desmintio|minimizo|magnificad\\w*|no se trata de|restos de animales)\\b|\\bno (es|era|son|eran) (un |una )?(fosas?|crematorios?|campo)\\b"
amenazas   <- "amenaz\\w*|criminaliz\\w*|intimid\\w*|hostig\\w*"
no_acudio  <- "\\b(no|nunca) (acudio|acudieron|llego|llegaron|se presento|se presentaron|atendio|atendieron)\\b|\\bsin presencia de (la )?autoridad|\\bninguna autoridad\\b"
retraso    <- "\\b(horas|dias) despues\\b|\\btard(o|aron)\\b|\\bdemor\\w*|\\bretraso\\b|\\bhasta el dia siguiente\\b"
solas      <- "\\b(ellas|las buscadoras|el colectivo|las madres|los familiares) (mismas? |mismos? )?(exhumaron|desenterraron|sacaron|levantaron)\\b"
acudio     <- "\\b(acudi\\w*|arrib\\w*|se presentaron|tomo conocimiento|procesamiento|procesar|peritos|periciales|servicios forenses|semefo|cadena de custodia|acordon\\w*|resguard\\w*|carpeta de investigacion|levantamiento)\\b"

# ---- Funciones del modelo A ----
# Recibe: dos grupos de palabras (regex), por ejemplo colectivos y verbos.
# Regresa: una regex que se cumple si una palabra de cada grupo aparece a 80
#          caracteres o menos, sin un punto en medio, en cualquier orden.
#          [^.]{0,80} = hasta 80 caracteres que no son punto.
# Ejemplo: cerca(colectivos, verbos) atrapa "el colectivo sabuesos localizo"
#          y "fueron localizados por madres buscadoras"; no atrapa "el colectivo
#          marcho. despues se localizo..." (hay un punto en medio).
cerca <- function(a, b) {
  paste0("\\b(", a, ")\\b[^.]{0,80}\\b(", b, ")|\\b(", b, ")[^.]{0,80}\\b(", a, ")\\b")
}

# Recibe: un vector de textos en minúsculas sin acentos.
# Regresa: una tabla con quien_a y respuesta_a (modelo A). case_when() usa la
#          primera regla que se cumpla, por eso el orden importa.
clasificar_regex <- function(t) {
  hay_colectivo <- str_detect(t, cerca(colectivos, verbos))
  hay_autoridad <- str_detect(t, cerca(autoridades, verbos))
  tibble(
    quien_a = case_when(
      hay_colectivo & hay_autoridad & str_detect(t, coordinacion) ~ "conjunto",
      hay_colectivo                                               ~ "colectivo",
      str_detect(t, cerca(ciudadanos, verbos))                    ~ "ciudadano_denuncia",
      hay_autoridad                                               ~ "autoridad",
      TRUE                                                        ~ "no_especificado"),
    respuesta_a = case_when(
      str_detect(t, minimizo)                    ~ "minimizo_nego",
      str_detect(t, cerca(amenazas, colectivos)) ~ "amenazas_criminalizacion",
      str_detect(t, no_acudio)                   ~ "no_acudio",
      str_detect(t, cerca(retraso, autoridades)) ~ "acudio_con_retraso",
      str_detect(t, solas)                       ~ "colectivo_proceso_solo",
      str_detect(t, acudio)                      ~ "acudio_proceso",
      TRUE                                       ~ "no_especificado")
  )
}

# ---- Funciones del modelo B (LLM) ----
# Instrucciones para el LLM: las mismas definiciones del diccionario.
instrucciones <- paste(
  "Clasificas notas periodísticas mexicanas sobre hallazgos de fosas y restos humanos.",
  "Responde solo con lo que dice el texto; si no lo dice, usa no_especificado.",
  "quien_encontro: colectivo = un colectivo de familias buscadoras hizo el hallazgo;",
  "conjunto = búsqueda coordinada entre colectivo y autoridad; autoridad = fiscalía,",
  "policía, ejército, Guardia Nacional o comisión de búsqueda sin colectivo;",
  "ciudadano_denuncia = vecinos, trabajadores o denuncia anónima.",
  "respuesta_autoridad: acudio_proceso = la autoridad acudió y procesó el sitio;",
  "acudio_con_retraso = acudió tarde; no_acudio = no acudió; colectivo_proceso_solo =",
  "el colectivo procesó el sitio sin autoridad; amenazas_criminalizacion = hubo",
  "amenazas o criminalización a las buscadoras; minimizo_nego = la autoridad negó o",
  "minimizó el hallazgo."
)

# Forma de la respuesta del LLM: un JSON con dos campos que solo pueden tomar
# los valores permitidos (type_enum).
tipo_respuesta <- type_object(
  quien_encontro      = type_enum(categorias_quien, "Quién hizo el hallazgo"),
  respuesta_autoridad = type_enum(categorias_respuesta, "Qué hizo la autoridad")
)

# Recibe: el texto de una nota.
# Regresa: una tabla de una fila con quien_b y respuesta_b. El LLM lee solo las
#          primeras palabras_llm palabras. Si el modelo falla, NA (no detiene el
#          script). think = FALSE apaga el "razonamiento" del modelo, que lo
#          hacía mucho más lento.
clasificar_llm <- function(texto) {
  texto <- word(texto, 1, min(palabras_llm, str_count(texto, "\\S+")))
  chat  <- chat_ollama(model = modelo_llm, system_prompt = instrucciones,
                       params = params(temperature = 0),
                       api_args = list(think = FALSE), echo = "none")
  # Si falla, se escribe el error (antes se callaba y no se notaba que el LLM
  # no estaba funcionando) y la nota queda sin respuesta de B.
  r <- tryCatch(chat$chat_structured(texto, type = tipo_respuesta),
                error = function(e) {
                  message("  LLM: ", str_sub(conditionMessage(e), 1, 150))
                  NULL
                })
  if (is.null(r)) return(tibble(quien_b = NA_character_, respuesta_b = NA_character_))
  tibble(quien_b = r$quien_encontro, respuesta_b = r$respuesta_autoridad)
}

# Recibe: la tabla de notas. Hace: agrega la clasificación final y guarda el
# archivo de salida. Con modelo_final = "B" o "D" usa la respuesta de ese
# modelo si la hay; si no, la de A (coalesce() toma el primer valor que no
# sea NA).
guardar_notas <- function(notas) {
  quien_elegido     <- if (modelo_final == "D") notas$quien_d else if (modelo_final == "B") notas$quien_b else NA
  respuesta_elegida <- if (modelo_final == "D") notas$respuesta_d else if (modelo_final == "B") notas$respuesta_b else NA
  notas %>%
    mutate(
      quien_encontro      = coalesce(quien_elegido, quien_a),
      respuesta_autoridad = coalesce(respuesta_elegida, respuesta_a),
      modelo_usado        = if_else(!is.na(quien_elegido), modelo_final, "A")
    ) %>%
    write_csv(archivo_salida)
}

# Vocales con acento -> sin acento, y liga sin "https://www." ni "/" final.
acentos <- c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u", "ü" = "u")
normalizar    <- function(x) str_to_lower(x) %>% str_replace_all(stringr::fixed(acentos)) %>% str_remove("^heroica (ciudad de )?")
quitar_inicio <- function(u) str_remove(str_remove(u, "^https?://(www\\.)?"), "/$")

# ---- Leer ----
notas <- read_csv(archivo_entrada,
                  col_types = cols(.default = col_character(), fecha = col_date(),
                                   fecha_hallazgo = col_date(),
                                   num_fosas = col_integer(), num_cuerpos = col_integer(),
                                   menciona_hallazgo = col_logical()))
# En la base, id y medio se renombran para no confundirlos con los de las notas.
base <- read_csv(archivo_base, col_types = cols(.default = col_character())) %>%
  rename(id_base = id, medio_base = medio) %>%
  mutate(fecha_hallazgo = as.Date(fecha_hallazgo))
municipios <- read_csv(archivo_municipios,
                       col_types = cols(cve_ent = col_character(), cve_mun = col_character()))

# ¿Está Ollama prendido? Se pregunta a su dirección local con GET(); si no
# responde en 5 segundos, se sigue sin LLM.
llm_disponible <- usar_llm &&
  !is.null(tryCatch(GET("http://localhost:11434/api/tags", timeout(5)),
                    error = function(e) NULL))
message("LLM disponible: ", llm_disponible)

# ---- Modelo A en todas las notas ----
notas <- bind_cols(notas, clasificar_regex(notas$texto_min))

# ---- Modelo D: respuestas de Claude (04b) ----
# 04b corre antes que 04 y guarda sus respuestas por medio e id. Aquí solo se
# unen; también pasan a 05 las cifras que leyó Claude (idea 2): si la nota
# cuenta un hallazgo, fosas, cuerpos, si la cifra es acumulada y la fecha.
columnas_d <- c("quien_d", "respuesta_d", "cuenta_hallazgo_d", "num_fosas_d",
                "num_cuerpos_d", "cifra_acumulada_d", "fecha_hallazgo_d")
if (file.exists(archivo_claude)) {
  claude <- read_csv(archivo_claude, col_types = cols(.default = col_character())) %>%
    filter(version_prompt == version_claude) %>%
    select(medio, id, all_of(columnas_d))
} else {
  claude <- tibble(medio = character(), id = character())
  for (k in columnas_d) claude[[k]] <- character()
}
notas <- notas %>% left_join(claude, by = c("medio", "id"))
message("Notas con respuesta de Claude (modelo D): ", sum(!is.na(notas$quien_d)), " de ", nrow(notas))

# ---- Conjunto de prueba ----
# La base trae el nombre del municipio, no su clave. Se busca ese nombre
# (sin acentos ni "Heroica") en el catálogo del INEGI dentro del mismo estado
# para obtener la clave; después todo se une por clave. Los que no aparecen
# así ("Jacona / Zamora", "Región de Cuitzeo") quedan fuera de esta prueba.
claves_mun <- municipios %>% transmute(cve_ent, cve_mun, nombre = normalizar(nom_mun))
base <- base %>%
  mutate(nombre = normalizar(municipio)) %>%
  left_join(claves_mun, by = c("cve_ent", "nombre"))

# 1. nota_completa: misma liga en la base y en las notas.
prueba_notas <- base %>%
  mutate(liga = quitar_inicio(url)) %>%
  inner_join(notas %>% transmute(medio, id, liga = quitar_inicio(link)), by = "liga") %>%
  transmute(medio, id, id_base, texto_usado = "nota_completa",
            quien_real = quien_encontro, respuesta_real = respuesta_autoridad)

# 2. mismo_hallazgo: nota que cuenta un hallazgo en el mismo municipio (clave)
#    y a 3 días o menos de un hallazgo de la base. Una fila por nota.
#    Los posts de X solo entran si usar_x_en_prueba es TRUE.
mismo_todas <- base %>%
  filter(!is.na(cve_mun)) %>%
  select(id_base, cve_mun, fecha_base = fecha_hallazgo,
         quien_real = quien_encontro, respuesta_real = respuesta_autoridad) %>%
  inner_join(notas %>% filter(menciona_hallazgo) %>% select(medio, id, fuente, cve_mun, fecha_hallazgo),
             by = "cve_mun", relationship = "many-to-many") %>%
  filter(abs(as.numeric(fecha_hallazgo - fecha_base)) <= dias_mismo_hallazgo) %>%
  anti_join(prueba_notas, by = c("medio", "id")) %>%
  distinct(medio, id, .keep_all = TRUE)
prueba_mismo <- mismo_todas %>%
  filter(usar_x_en_prueba | fuente != "x") %>%
  transmute(medio, id, id_base, texto_usado = "mismo_hallazgo", quien_real, respuesta_real)
ejemplos_x <- sum(mismo_todas$fuente == "x")

# 3. x_mismo_hallazgo: posts de X del mismo hallazgo que la base (misma regla
#    que mismo_hallazgo). Es una prueba APARTE: sus métricas salen en filas
#    propias y no cambian las de arriba ni entrenan al modelo C.
prueba_x <- mismo_todas %>%
  filter(fuente == "x", !usar_x_en_prueba) %>%
  transmute(medio, id, id_base, texto_usado = "x_mismo_hallazgo", quien_real, respuesta_real)

# Notas que están en la prueba (el LLM las clasifica primero), incluidos los
# posts de X de la prueba aparte
en_prueba <- bind_rows(prueba_notas, prueba_mismo, prueba_x) %>%
  distinct(medio, id) %>%
  mutate(en_prueba = TRUE)
notas <- notas %>%
  left_join(en_prueba, by = c("medio", "id")) %>%
  mutate(en_prueba = coalesce(en_prueba, FALSE))

# ---- Modelo B: reutilizar lo ya clasificado ----
# Si existe una salida anterior, se toman sus respuestas del LLM (por medio +
# id), pero solo las que dio el MISMO modelo (columna modelo_b). Si la salida
# anterior no trae esa columna, se crea vacía y no se reutiliza nada.
if (file.exists(archivo_salida)) {
  anteriores <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
  if (!"modelo_b" %in% names(anteriores)) anteriores$modelo_b <- NA_character_
  anteriores <- anteriores %>%
    filter(!is.na(quien_b), modelo_b == modelo_llm) %>%
    select(medio, id, quien_b, respuesta_b, modelo_b)
} else {
  anteriores <- tibble(medio = character(), id = character(), quien_b = character(),
                       respuesta_b = character(), modelo_b = character())
}
notas <- notas %>% left_join(anteriores, by = c("medio", "id"))

# ---- Modelo B: clasificar lo que falta ----
# Pendientes: las de la prueba sin respuesta, y luego hasta max_notas_llm notas
# que cuentan un hallazgo, de la más nueva a la más vieja. Un for las manda una
# por una y cada 10 guarda el avance.
if (llm_disponible) {
  pendientes <- bind_rows(
    notas %>% filter(en_prueba, is.na(quien_b)),
    notas %>% filter(!en_prueba, menciona_hallazgo, is.na(quien_b)) %>%
      arrange(desc(fecha)) %>% head(max_notas_llm)
  )
  message("Notas que va a clasificar el LLM: ", nrow(pendientes))
  for (i in seq_len(nrow(pendientes))) {
    r <- clasificar_llm(pendientes$texto[i])
    # Si las primeras 5 fallan todas, el LLM no está funcionando (por ejemplo,
    # Ollama prendido pero mal instalado): se avisa y se sigue sin B.
    if (i == 5 && all(is.na(notas$quien_b[notas$id %in% pendientes$id[1:4]])) && is.na(r$quien_b)) {
      message("OJO: el LLM no respondió en las primeras 5 notas. Se sigue sin el modelo B. ",
              "Revisar que Ollama funcione: ollama run ", modelo_llm, " \"hola\"")
      break
    }
    fila <- notas$medio == pendientes$medio[i] & notas$id == pendientes$id[i]
    notas$quien_b[fila]     <- r$quien_b
    notas$respuesta_b[fila] <- r$respuesta_b
    notas$modelo_b[fila]    <- modelo_llm
    if (i %% 10 == 0) {                 # %% = residuo: cada 10 notas
      guardar_notas(notas)
      message("  ", i, " de ", nrow(pendientes))
    }
  }
}

# ---- Modelo C: datos etiquetados ----
# Las notas del conjunto de prueba (misma nota o mismo hallazgo que la base)
# con la etiqueta hecha a mano. Una fila por nota. La variable a predecir es
# sí/no: ¿lo encontró un colectivo (colectivo o conjunto)?
etiquetadas <- bind_rows(prueba_notas, prueba_mismo) %>%
  distinct(medio, id, .keep_all = TRUE) %>%
  left_join(notas %>% select(medio, id, texto, quien_a, quien_b), by = c("medio", "id")) %>%
  mutate(colectivo = factor(if_else(quien_real %in% c("colectivo", "conjunto"), "si", "no"),
                            levels = c("si", "no")))

# ---- Modelo C: partición ----
# Separa 70% para entrenar y 30% para probar. Ojo: varias notas cuentan el
# mismo hallazgo de la base. Si unas quedaran en entrenamiento y otras en
# prueba, el modelo "reconocería" el caso (mismo municipio, mismo colectivo) y
# la prueba saldría demasiado optimista. group_initial_split() mantiene juntas
# todas las notas de un mismo hallazgo (group = id_base).
set.seed(semilla)
particion     <- group_initial_split(etiquetadas, group = id_base,
                                     prop = proporcion_entrenamiento)
entrenamiento <- training(particion)
prueba_c      <- testing(particion)

# ---- Modelo C: receta ----
# Los mismos pasos de la sesión 15: minúsculas, sin números, sin acentos, sin
# puntuación; luego tokenizar en palabras, quitar stopwords, recortar cada
# palabra a su raíz (step_stem: "localizaron" y "localizó" -> "localiz"),
# quedarse con las 500 palabras más frecuentes que aparecen 3 veces o más, y
# convertir cada nota en su vector TF-IDF. (No se usa el paso que junta letras
# repetidas de la sesión 15: en español rompería "ll" y "rr".)
# Al final, step_downsample() balancea las clases como en la sesión 19: casi
# 8 de cada 10 notas etiquetadas son de colectivos, y sin balancear el modelo
# aprende a decir casi siempre "si" (solo reconocía 20% de los "no"). Quita
# notas de "si" al azar hasta igualar a las de "no", solo al entrenar.
# Vocabulario: las palabras vacías (stopwords) se quitan sin acentos, igual
# que el texto; también se quitan los días y los meses, que no dicen nada de
# quién encontró el sitio (antes "miercol" y "septiembr" pesaban mucho).
# Para quitar nombres propios ("juan" pesaba a favor de colectivo) solo se
# dejan las raíces de las palabras que udpipe reconoció como sustantivo,
# adjetivo o verbo en 08 (notas_lemas.csv): step_stopwords(keep = TRUE)
# conserva solo las palabras de esa lista. Si 08 no se ha corrido, no se filtra.
sin_acentos <- function(x) str_replace_all(x, c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u"))
dias_meses <- c("lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo",
                "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
                "septiembre", "setiembre", "octubre", "noviembre", "diciembre")
stopwords_es <- tibble(palabras = unique(c(sin_acentos(tm::stopwords(kind = "es")), dias_meses)))
if (file.exists(archivo_lemas)) {
  raices_comunes <- read_csv(archivo_lemas, col_select = lema, show_col_types = FALSE) %>%
    distinct(lema) %>%
    mutate(raiz = SnowballC::wordStem(sin_acentos(str_to_lower(lema)), language = "spanish")) %>%
    distinct(raiz) %>%
    pull(raiz)
} else {
  raices_comunes <- NULL
  message("No está notas_lemas.csv (08): el modelo C no filtra nombres propios.")
}

receta <- recipe(colectivo ~ texto, data = entrenamiento) %>%
  step_mutate(texto = str_to_lower(texto)) %>%
  step_mutate(texto = str_remove_all(texto, pattern = "\\d+")) %>%
  step_mutate(texto = str_replace_all(texto, c("á" = "a", "é" = "e", "í" = "i",
                                               "ó" = "o", "ú" = "u"))) %>%
  step_mutate(texto = str_remove_all(texto, pattern = "[:punct:]")) %>%
  step_mutate(texto = str_squish(texto)) %>%
  step_tokenize(texto, token = "words") %>%
  step_stopwords(texto, custom_stopword_source = stopwords_es$palabras) %>%
  step_stem(texto, options = list(language = "spanish"))
if (!is.null(raices_comunes)) {
  receta <- receta %>% step_stopwords(texto, custom_stopword_source = raices_comunes, keep = TRUE)
}
receta <- receta %>%
  step_tokenfilter(texto, min_times = 3, max_tokens = 500) %>%
  step_tfidf(texto) %>%
  step_downsample(colectivo)

# ---- Modelo C: modelo, flujo y entrenamiento ----
# Regresión logística con penalización (glmnet), como en la sesión 15.
modelo_c <- logistic_reg(penalty = 0.01, mixture = 0.5) %>%
  set_engine("glmnet") %>%
  set_mode("classification")

flujo_c <- workflow() %>%
  add_recipe(receta) %>%
  add_model(modelo_c)

ajuste_c <- fit(flujo_c, data = entrenamiento)

# ---- Modelo C: validación cruzada ----
# Con tan pocas notas, una sola partición puede salir con suerte. La
# validación cruzada entrena y prueba 5 veces, cada vez con otro pedazo como
# prueba (group_vfold_cv: también por hallazgo), y promedia las métricas.
# fit_resamples() hace las 5 corridas. Métricas:
#   accuracy      exactitud: % de notas bien clasificadas
#   bal_accuracy  exactitud balanceada: promedio de acertar "si" y acertar
#                 "no"; decir siempre "si" saca 0.5, aunque su exactitud sea alta
#   roc_auc       qué tan bien ordena las notas por probabilidad (0.5 = al azar)
#   sensitivity   de las notas de colectivo, cuántas encuentra
#   specificity   de las que no son de colectivo, cuántas encuentra
set.seed(semilla)
pliegues <- group_vfold_cv(etiquetadas, group = id_base, v = pliegues_cv)
cv_c <- fit_resamples(flujo_c, resamples = pliegues,
                      metrics = metric_set(accuracy, bal_accuracy, roc_auc,
                                           sensitivity, specificity))
# Línea base: qué sacaría un modelo tonto que dice "si" a todas las notas.
# Su exactitud es la proporción de notas de colectivo; en las demás métricas
# saca 0.5 (bal_accuracy y roc_auc), 1 (sensitivity) y 0 (specificity).
proporcion_si <- round(mean(etiquetadas$colectivo == "si"), 3)
metricas_cv <- collect_metrics(cv_c) %>%
  transmute(metrica = .metric, promedio = round(mean, 3), error_estandar = round(std_err, 3),
            pliegues = n,
            linea_base_siempre_si = case_when(metrica == "accuracy"    ~ proporcion_si,
                                              metrica == "sensitivity" ~ 1,
                                              metrica == "specificity" ~ 0,
                                              TRUE                     ~ 0.5))
write_csv(metricas_cv, archivo_cv_c)

# ---- Modelo C: evaluación y comparación con A y B ----
# augment() agrega a las notas de prueba la clase predicha (.pred_class) y la
# probabilidad de "si" (.pred_si). A y B se pasan a la misma pregunta sí/no
# para compararlos en exactamente las mismas notas.
a_si_no <- function(x) if_else(x %in% c("colectivo", "conjunto"), "si", "no")

predicciones_c <- augment(ajuste_c, new_data = prueba_c) %>%
  transmute(medio, id, texto_usado, colectivo_real = colectivo,
            prob_si_c = round(.pred_si, 3), pred_c = .pred_class,
            pred_a = a_si_no(quien_a),
            pred_b = if_else(is.na(quien_b), NA_character_, a_si_no(quien_b)))
write_csv(predicciones_c, archivo_prueba_c)

# Modelo C en los posts de X (prueba aparte). Solo entran los posts de
# hallazgos que quedaron en la parte de PRUEBA de la partición: el modelo
# nunca vio notas de esos hallazgos al entrenar. Mismas columnas que arriba.
prueba_c_x <- prueba_x %>%
  filter(id_base %in% prueba_c$id_base) %>%
  left_join(notas %>% select(medio, id, texto, quien_a, quien_b), by = c("medio", "id")) %>%
  mutate(colectivo = factor(if_else(quien_real %in% c("colectivo", "conjunto"), "si", "no"),
                            levels = c("si", "no")))
predicciones_c_x <- augment(ajuste_c, new_data = prueba_c_x) %>%
  transmute(medio, id, texto_usado, colectivo_real = colectivo,
            prob_si_c = round(.pred_si, 3), pred_c = .pred_class,
            pred_a = a_si_no(quien_a),
            pred_b = if_else(is.na(quien_b), NA_character_, a_si_no(quien_b)))
write_csv(predicciones_c_x, archivo_prueba_c_x)

# ---- Modelo C: clasificar todas las notas ----
# Ya evaluado, se vuelve a entrenar con TODAS las notas etiquetadas (más datos,
# mejor modelo) y se usa para clasificar el resto. predict(type = "prob")
# regresa la probabilidad de "si" y "no" en el mismo orden que las notas. Se
# guarda la probabilidad y la clase (0.5 de corte).
ajuste_final_c <- fit(flujo_c, data = etiquetadas)

# ---- Modelo C: peso de cada palabra ----
# tidy() regresa el coeficiente (estimate) de cada raíz de palabra en la
# regresión final. glmnet modela el SEGUNDO nivel de la variable ("no"), así
# que se le cambia el signo: peso positivo = la palabra sube la probabilidad
# de "colectivo"; negativo = la baja; cero = la penalización la sacó.
# str_remove() quita el prefijo que le pone step_tfidf():
#   "tfidf_texto_busqued" -> "busqued"
coeficientes_c <- tidy(ajuste_final_c) %>%
  filter(term != "(Intercept)", estimate != 0) %>%
  transmute(raiz = str_remove(term, "^tfidf_texto_"),
            peso_colectivo = round(-estimate, 3)) %>%
  arrange(desc(peso_colectivo))
write_csv(coeficientes_c, archivo_coef_c)

probabilidades <- predict(ajuste_final_c, new_data = notas, type = "prob")
notas <- notas %>%
  mutate(prob_colectivo_c = round(probabilidades$.pred_si, 3),
         colectivo_c      = if_else(prob_colectivo_c >= 0.5, "si", "no"))

# ---- Guardar ----
guardar_notas(notas)

# Predicciones en la prueba: notas (A y B) y citas (solo A; la cita se pasa a
# minúsculas sin acentos, igual que texto_min).
predicciones <- notas %>% select(medio, id, quien_a, respuesta_a, quien_b, respuesta_b)
prueba_citas <- base %>%
  transmute(id_base, texto_usado = "cita",
            quien_real = quien_encontro, respuesta_real = respuesta_autoridad) %>%
  bind_cols(clasificar_regex(normalizar(base$cita)))

prueba <- bind_rows(
  bind_rows(prueba_notas, prueba_mismo) %>% left_join(predicciones, by = c("medio", "id")),
  prueba_citas,
  prueba_x %>% left_join(predicciones, by = c("medio", "id"))
) %>%
  select(texto_usado, id_base, medio, id, quien_real, quien_a, quien_b,
         respuesta_real, respuesta_a, respuesta_b)
write_csv(prueba, archivo_prueba)

# ---- Revisión ----
notas_final <- read_csv(archivo_salida, col_types = cols(.default = col_character()))
message("Notas clasificadas: ", nrow(notas_final),
        " | cuentan un hallazgo: ", sum(notas_final$menciona_hallazgo == "TRUE"),
        " | con respuesta del LLM: ", sum(!is.na(notas_final$quien_b)),
        " | en la prueba: ", sum(notas_final$en_prueba == "TRUE"))

# Clasificación final en las notas que cuentan un hallazgo
notas_final %>% filter(menciona_hallazgo == "TRUE") %>% count(quien_encontro, sort = TRUE) %>% print()
notas_final %>% filter(menciona_hallazgo == "TRUE") %>% count(respuesta_autoridad, sort = TRUE) %>% print()

# NA por columna (quien_b y respuesta_b quedan vacías donde no corrió el LLM;
# cve_mun, num_fosas y num_cuerpos vienen de 03)
print(colSums(is.na(notas_final %>% select(-texto, -texto_min, -titulo))))

# Muestra de 5 notas (sin título, texto ni liga)
set.seed(2026)
notas_final %>%
  filter(menciona_hallazgo == "TRUE") %>%
  slice_sample(n = 5) %>%
  select(medio, fecha, estado, quien_a, quien_b, respuesta_a, respuesta_b) %>%
  print()

# Acierto rápido en la prueba (la precisión y el recall por categoría van en 07).
prueba %>%
  group_by(texto_usado) %>%
  summarise(filas       = n(),
            con_llm     = sum(!is.na(quien_b)),
            quien_A     = round(mean(quien_a == quien_real), 2),
            quien_B     = round(mean(quien_b == quien_real, na.rm = TRUE), 2),
            respuesta_A = round(mean(respuesta_a == respuesta_real), 2),
            respuesta_B = round(mean(respuesta_b == respuesta_real, na.rm = TRUE), 2)) %>%
  print()

# Modelo C: matriz de confusión y exactitud de A, B y C en las mismas notas
# de prueba (la evaluación completa, con la curva ROC, va en 07).
message("Modelo C: ", nrow(entrenamiento), " notas para entrenar y ",
        nrow(prueba_c), " para probar (", sum(prueba_c$colectivo == "si"),
        " de colectivos)")
predicciones_c %>% conf_mat(truth = colectivo_real, estimate = pred_c) %>% print()
predicciones_c %>%
  summarise(exactitud_A = round(mean(pred_a == colectivo_real), 2),
            exactitud_B = round(mean(pred_b == colectivo_real, na.rm = TRUE), 2),
            exactitud_C = round(mean(pred_c == colectivo_real), 2)) %>%
  print()
message("Modelo C en validación cruzada (", pliegues_cv, " pliegues por hallazgo):")
print(metricas_cv)
message("Modelo C: ", nrow(coeficientes_c), " raíces con peso distinto de cero. ",
        "Las 8 que más suben y las 8 que más bajan la probabilidad de colectivo:")
print(bind_rows(head(coeficientes_c, 8), tail(coeficientes_c, 8)))
message("Notas que el modelo C marca como de colectivo: ", sum(notas$colectivo_c == "si"),
        " de ", nrow(notas), " (", sum(notas$colectivo_c == "si" & notas$menciona_hallazgo),
        " de las ", sum(notas$menciona_hallazgo), " que cuentan un hallazgo)")

# Posts de X: cuántos hay y cuántos ejemplos etiquetados agregarían al modelo C
# si usar_x_en_prueba fuera TRUE (mismo municipio y a 3 días o menos de un
# hallazgo de la base).
message("Posts de X: ", sum(notas$fuente == "x"), " | cuentan un hallazgo: ",
        sum(notas$fuente == "x" & notas$menciona_hallazgo),
        " | ejemplos que agregarían al modelo C: ", ejemplos_x,
        if (usar_x_en_prueba) " (ya incluidos)" else " (no incluidos: usar_x_en_prueba = FALSE)")
message("Prueba aparte con posts de X: ", nrow(prueba_x), " posts | con respuesta del LLM: ",
        sum(!is.na(notas$quien_b[notas$id %in% prueba_x$id])),
        " | modelo C (hallazgos de la parte de prueba): ", nrow(predicciones_c_x), " posts")
