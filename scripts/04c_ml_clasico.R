# 04c_ml_clasico.R
# Modelos clásicos de machine learning (sesión 20): árbol de decisión, random
# forest, XGBoost y regresión logística regularizada, y un ensamble por
# stacking que los combina. Se comparan con los modelos A a E en 07.
#
# Variable a predecir (Y): colectivo, sí o no. ¿Lo encontró un colectivo de
#   familias buscadoras, solo o con la autoridad? Sale de la etiqueta hecha a
#   mano en la base de reportajes (quien_encontro = colectivo o conjunto).
#   Es la misma pregunta que responde el modelo C.
# Variables predictoras (X): las palabras de la nota. Cada nota se convierte
#   en un vector TF-IDF de las 500 raíces de palabra más frecuentes (la misma
#   receta que el modelo C). Nada más: ni el medio, ni el estado, ni la fecha.
#
# Lo programamos con vibe coding, como en las sesiones 17 y 20: llenamos la
# plantilla de prompt de la sesión 20 con nuestros datos, revisamos el código
# que salió y lo corrimos. El prompt está en explicacion_general.md (04c).
#
# Entradas: data/processed/prueba_modelo.csv     (04: notas con etiqueta)
#           data/processed/prueba_modelo_c.csv   (04: las notas de prueba de C)
#           data/processed/notas_extraidas.csv   (03: el texto de cada nota)
# Salidas:  data/processed/prueba_ml_clasico.csv (probabilidad y clase de cada
#                                                 modelo en las notas de prueba)
#           outputs/ml_clasico_validacion_cruzada.csv (métricas en validación cruzada)
#           outputs/ml_clasico_comparacion.csv   (métricas en las notas de prueba)
#           outputs/ml_clasico_importancia.csv   (palabras que más usa el random forest)
#           outputs/ml_clasico_pesos_stack.csv   (qué modelos entraron al stack)
#
# Estado: LISTO.

options(scipen = 999)

# Librerías (todas al inicio, como pide la sesión 20)
library(tidyverse)
library(tidymodels)
library(textrecipes)  # pasos de texto: tokenizar, stopwords, raíces, TF-IDF
library(themis)       # step_downsample(): balancear clases (sesión 19)
library(stacks)       # ensamble por stacking
library(rpart)        # motor del árbol de decisión
library(ranger)       # motor del random forest
library(xgboost)      # motor de XGBoost
library(glmnet)       # motor de la regresión logística regularizada
library(here)
tidymodels_prefer()

# ---- Parámetros ----
archivo_prueba   <- here("data", "processed", "prueba_modelo.csv")
archivo_prueba_c <- here("data", "processed", "prueba_modelo_c.csv")
archivo_notas    <- here("data", "processed", "notas_extraidas.csv")
archivo_lemas    <- here("data", "processed", "notas_lemas.csv")   # vocabulario sin nombres propios (08)
salida_pred      <- here("data", "processed", "prueba_ml_clasico.csv")
salida_cv        <- here("outputs", "ml_clasico_validacion_cruzada.csv")
salida_prueba    <- here("outputs", "ml_clasico_comparacion.csv")
salida_import    <- here("outputs", "ml_clasico_importancia.csv")
salida_pesos     <- here("outputs", "ml_clasico_pesos_stack.csv")

semilla     <- 2026  # la misma de 04: todo sale igual cada vez
pliegues_cv <- 5     # validación cruzada de 5 pliegues
tamano_grid <- 6     # candidatos de hiperparámetros por modelo (grilla chica)
arboles     <- 500   # árboles del random forest y de XGBoost

# ---- 1. Cargar los datos ----
# Las notas con etiqueta hecha a mano: la misma nota que la base o una nota
# de otro medio sobre el mismo hallazgo (04 explica cómo se juntan). La
# variable objetivo se convierte a factor con "si" primero: yardstick toma el
# primer nivel como la clase que se busca.
prueba <- read_csv(archivo_prueba, col_types = cols(.default = col_character()))
textos <- read_csv(archivo_notas, col_types = cols(.default = col_character())) %>%
  select(medio, id, texto)

etiquetadas <- prueba %>%
  filter(texto_usado %in% c("nota_completa", "mismo_hallazgo")) %>%
  distinct(medio, id, .keep_all = TRUE) %>%
  left_join(textos, by = c("medio", "id")) %>%
  filter(!is.na(texto)) %>%
  mutate(colectivo = if_else(quien_real %in% c("colectivo", "conjunto"),
                             "si", "no"),
         colectivo = factor(colectivo, levels = c("si", "no"))) %>%
  select(id_base, medio, id, texto, colectivo)

# Balance de clases: casi 8 de cada 10 notas son de colectivo.
etiquetadas %>%
  count(colectivo) %>%
  mutate(porcentaje = round(100 * n / sum(n), 1)) %>%
  print()

# ---- 2. Partición entrenamiento / prueba ----
# La prueba son exactamente las mismas notas que la del modelo C (04), para
# comparar todos los modelos en las mismas notas. Esas notas salieron de
# group_initial_split(): las notas de un mismo hallazgo quedan todas del mismo
# lado. Si no, el modelo "reconocería" el caso al probar y saldría optimista.
notas_prueba_c <- read_csv(archivo_prueba_c,
                           col_types = cols(.default = col_character())) %>%
  distinct(medio, id)
datos_prueba <- etiquetadas %>%
  semi_join(notas_prueba_c, by = c("medio", "id"))
datos_entrenamiento <- etiquetadas %>%
  filter(!id_base %in% datos_prueba$id_base)

# Comprobación: ningún hallazgo puede estar en los dos lados.
stopifnot(length(intersect(datos_entrenamiento$id_base,
                           datos_prueba$id_base)) == 0)
message("Notas para entrenar: ", nrow(datos_entrenamiento),
        " | notas de prueba: ", nrow(datos_prueba))

# ---- 3. Receta (la misma para los cinco modelos) ----
# Son los pasos del modelo C (sesión 15): minúsculas, sin números, sin
# acentos y sin puntuación; tokenizar en palabras, quitar stopwords, recortar
# cada palabra a su raíz ("localizaron" -> "localiz") y quedarse con las 500
# raíces más frecuentes que aparecen 3 veces o más. step_tfidf() convierte
# cada nota en su vector TF-IDF: estas 500 columnas son las variables X.
# step_downsample() balancea las clases solo al entrenar (sesión 19). Quita
# notas de "si" al azar, así que lleva su propia semilla: sin ella, cada
# corrida quitaría otras notas y los resultados cambiarían.
# Una sola receta para todos: así son comparables y el stack combina modelos
# que vieron exactamente las mismas variables.
# Igual que C: stopwords sin acentos, sin días ni meses, y solo las raíces
# de sustantivos, adjetivos y verbos que reconoció udpipe en 08, para que no
# entren nombres propios. step_stopwords(keep = TRUE) conserva solo esa lista.
dias_meses <- c("lunes", "martes", "miercoles", "jueves", "viernes", "sabado", "domingo",
                "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
                "septiembre", "setiembre", "octubre", "noviembre", "diciembre")
acentos <- c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u")
stopwords_es <- tibble(palabras = unique(c(str_replace_all(tm::stopwords(kind = "es"), acentos),
                                           dias_meses)))
raices_comunes <- read_csv(archivo_lemas, col_select = lema, show_col_types = FALSE) %>%
  distinct(lema) %>%
  mutate(raiz = SnowballC::wordStem(str_replace_all(str_to_lower(lema), acentos),
                                    language = "spanish")) %>%
  distinct(raiz) %>%
  pull(raiz)

receta <- recipe(colectivo ~ texto, data = datos_entrenamiento) %>%
  step_mutate(texto = str_to_lower(texto)) %>%
  step_mutate(texto = str_remove_all(texto, pattern = "\\d+")) %>%
  step_mutate(texto = str_replace_all(texto, c("á" = "a", "é" = "e",
                                               "í" = "i", "ó" = "o",
                                               "ú" = "u"))) %>%
  step_mutate(texto = str_remove_all(texto, pattern = "[:punct:]")) %>%
  step_mutate(texto = str_squish(texto)) %>%
  step_tokenize(texto, token = "words") %>%
  step_stopwords(texto, custom_stopword_source = stopwords_es$palabras) %>%
  step_stem(texto, options = list(language = "spanish")) %>%
  step_stopwords(texto, custom_stopword_source = raices_comunes, keep = TRUE) %>%
  step_tokenfilter(texto, min_times = 3, max_tokens = 500) %>%
  step_tfidf(texto) %>%
  step_downsample(colectivo, seed = semilla)

# ---- 4. Los modelos ----
# 4.1 Árbol de decisión (rpart). Un solo árbol que parte las notas con reglas
#     como "si el peso de 'colect' es mayor que X, entonces...". Se lee fácil,
#     pero es inestable: cambia mucho con pocos datos distintos.
#     cost_complexity poda el árbol; tree_depth es su profundidad máxima.
modelo_arbol <- decision_tree(cost_complexity = tune(),
                              tree_depth = tune()) %>%
  set_engine("rpart") %>%
  set_mode("classification")

# 4.2 Random forest (ranger). Ensamble por BAGGING: muchos árboles, cada uno
#     entrenado con una muestra al azar de las notas (bootstrap) y con un
#     subconjunto al azar de palabras en cada corte; al final votan. Promediar
#     muchos árboles ruidosos baja la varianza sin subir el sesgo.
#     mtry = cuántas palabras se prueban en cada corte; min_n = notas mínimas
#     por hoja. importance = "impurity" guarda qué palabras usó más.
modelo_bosque <- rand_forest(mtry = tune(), min_n = tune(),
                             trees = arboles) %>%
  set_engine("ranger", importance = "impurity") %>%
  set_mode("classification")

# 4.3 XGBoost. Ensamble por BOOSTING: los árboles se construyen uno tras otro
#     y cada uno corrige los errores de los anteriores. Baja sobre todo el
#     sesgo, pero tiene más hiperparámetros y se sobreajusta más fácil.
#     learn_rate = qué tanto corrige cada árbol; loss_reduction = cuánto debe
#     mejorar un corte para hacerse.
modelo_xgb <- boost_tree(trees = arboles, tree_depth = tune(),
                         learn_rate = tune(),
                         loss_reduction = tune()) %>%
  set_engine("xgboost") %>%
  set_mode("classification")

# 4.4 Regresión logística regularizada (glmnet). La familia del modelo C, pero
#     aquí se tunean penalty (cuánto se encogen los coeficientes) y mixture
#     (la mezcla: 1 = lasso o L1, que puede dejar palabras en cero; 0 = ridge
#     o L2, que encoge sin quitar). En C están fijos (0.01 y 0.5).
modelo_glmnet <- logistic_reg(penalty = tune(), mixture = tune()) %>%
  set_engine("glmnet") %>%
  set_mode("classification")

# ---- 5. Workflows: la receta común + cada modelo ----
flujo_arbol <- workflow() %>% add_recipe(receta) %>% add_model(modelo_arbol)
flujo_bosque <- workflow() %>% add_recipe(receta) %>% add_model(modelo_bosque)
flujo_xgb <- workflow() %>% add_recipe(receta) %>% add_model(modelo_xgb)
flujo_glmnet <- workflow() %>% add_recipe(receta) %>% add_model(modelo_glmnet)

# ---- 6. Validación cruzada y control para el stacking ----
# 5 pliegues SOLO con las notas de entrenamiento, agrupados por hallazgo
# (group_vfold_cv), por la misma razón que la partición. Sirven para elegir
# los hiperparámetros y para que el stack aprenda a combinar los modelos.
# La prueba no se toca hasta el final: si se usara para elegir, sus métricas
# saldrían optimistas.
# control_stack_grid() guarda las predicciones de cada pliegue, que stacks
# necesita para entrenar el meta-modelo.
set.seed(semilla)
pliegues <- group_vfold_cv(datos_entrenamiento, group = id_base,
                           v = pliegues_cv)
metricas <- metric_set(roc_auc, accuracy, bal_accuracy, sensitivity,
                       specificity)
control_stack <- control_stack_grid()

# ---- 7. Tuning de cada modelo (grilla chica) ----
# tune_grid() prueba tamano_grid combinaciones de hiperparámetros en los 5
# pliegues. lapply() recorre los cuatro workflows con el mismo código.
flujos <- list(arbol = flujo_arbol, random_forest = flujo_bosque,
               xgboost = flujo_xgb, glmnet = flujo_glmnet)
tuning <- lapply(flujos, function(flujo) {
  set.seed(semilla)
  tune_grid(flujo, resamples = pliegues, grid = tamano_grid,
            metrics = metricas, control = control_stack)
})

# ---- 8. Mejor candidato de cada modelo (validación cruzada) ----
# select_best() elige la combinación con mejor roc_auc promedio en los
# pliegues. roc_auc mide qué tan bien ordena las notas por probabilidad, sin
# depender del corte de 0.5 (0.5 = al azar; 1 = perfecto).
mejores <- lapply(tuning, select_best, metric = "roc_auc")

metricas_cv <- bind_rows(lapply(names(tuning), function(nombre) {
  collect_metrics(tuning[[nombre]]) %>%
    filter(.config == mejores[[nombre]]$.config) %>%
    transmute(modelo = nombre, metrica = .metric,
              promedio = round(mean, 3), error_estandar = round(std_err, 3),
              pliegues = n)
}))
write_csv(metricas_cv, salida_cv)
message("Validación cruzada (mejor candidato de cada modelo):")
metricas_cv %>%
  select(modelo, metrica, promedio) %>%
  pivot_wider(names_from = metrica, values_from = promedio) %>%
  print()

# ---- 9. Finalizar y entrenar con todo el entrenamiento ----
# finalize_workflow() fija los mejores hiperparámetros y fit() entrena con
# todas las notas de entrenamiento.
ajustes <- lapply(names(flujos), function(nombre) {
  flujos[[nombre]] %>%
    finalize_workflow(mejores[[nombre]]) %>%
    fit(data = datos_entrenamiento)
})
names(ajustes) <- names(flujos)

# ---- 10. Ensamble por stacking ----
# En vez de quedarnos con un solo ganador, un META-MODELO (una regresión
# lasso) aprende cuánto peso darle a la probabilidad que da cada candidato.
# Usa las predicciones de los pliegues que guardó control_stack_grid().
#   stacks() -> add_candidates() -> blend_predictions() -> fit_members()
# blend_predictions() elige los candidatos y sus pesos; fit_members()
# vuelve a entrenar los que quedaron con todas las notas de entrenamiento.
set.seed(semilla)
stack <- stacks() %>%
  add_candidates(tuning$arbol, name = "arbol") %>%
  add_candidates(tuning$random_forest, name = "random_forest") %>%
  add_candidates(tuning$xgboost, name = "xgboost") %>%
  add_candidates(tuning$glmnet, name = "glmnet")
set.seed(semilla)
stack <- stack %>%
  blend_predictions() %>%
  fit_members()

# Pesos del meta-modelo: tidy() saca sus coeficientes. Los candidatos con
# peso cero quedaron fuera del ensamble. Cada término se llama como la
# probabilidad que aporta, el modelo y el número de candidato, por ejemplo
# ".pred_no_glmnetpre0_mod3_post0". Dos regex lo dejan legible:
#   "^\\.pred_(si|no)_"        quita el inicio ".pred_no_";
#   "pre0_mod(\\d+)_post0$"    cambia el final por " (candidato 3)": \\d+
#                              atrapa el número y \\1 lo vuelve a escribir.
pesos_stack <- tidy(stack$coefs) %>%
  filter(term != "(Intercept)", estimate != 0) %>%
  transmute(candidato = str_remove(term, "^\\.pred_(si|no)_"),
            candidato = str_replace(candidato, "pre0_mod(\\d+)_post0$",
                                    " (candidato \\1)"),
            peso = round(estimate, 3)) %>%
  arrange(desc(abs(peso)))
write_csv(pesos_stack, salida_pesos)

# ---- 11. Evaluación en las notas de prueba ----
# Cada modelo predice la probabilidad de "si" (.pred_si) y la clase. Con
# lapply() se juntan los cinco en una sola tabla.
modelos_finales <- c(ajustes, list(stack = stack))
predicciones <- bind_rows(lapply(names(modelos_finales), function(nombre) {
  probabilidad <- predict(modelos_finales[[nombre]], new_data = datos_prueba,
                          type = "prob")
  datos_prueba %>%
    select(medio, id, colectivo_real = colectivo) %>%
    mutate(modelo = nombre,
           prob_si = round(probabilidad$.pred_si, 3),
           pred = factor(if_else(prob_si >= 0.5, "si", "no"),
                         levels = c("si", "no")))
}))
write_csv(predicciones, salida_pred)

# Métricas por modelo en las mismas notas de prueba que el modelo C.
metricas_clase <- metric_set(accuracy, bal_accuracy, sensitivity,
                             specificity)
comparacion <- bind_rows(lapply(names(modelos_finales), function(nombre) {
  datos <- predicciones %>% filter(modelo == nombre)
  bind_rows(
    metricas_clase(datos, truth = colectivo_real, estimate = pred),
    roc_auc(datos, truth = colectivo_real, prob_si)
  ) %>%
    transmute(modelo = nombre, notas = nrow(datos), metrica = .metric,
              valor = round(.estimate, 3))
}))
write_csv(comparacion, salida_prueba)
message("Notas de prueba (las mismas que el modelo C), de mejor a peor AUC:")
comparacion %>%
  pivot_wider(names_from = metrica, values_from = valor) %>%
  arrange(desc(roc_auc)) %>%
  print()

# ---- 12. Palabras que más usa el random forest ----
# extract_fit_engine() saca el modelo de ranger; variable.importance dice
# cuánto ayudó cada raíz a separar las notas (más = más útil). No dice hacia
# qué lado empuja (eso sí lo dicen los pesos del modelo C).
importancia <- extract_fit_engine(ajustes$random_forest)$variable.importance
importancia <- tibble(raiz = str_remove(names(importancia), "^tfidf_texto_"),
                      importancia = round(importancia, 4)) %>%
  arrange(desc(importancia)) %>%
  slice_head(n = 30)
write_csv(importancia, salida_import)

# ---- Revisión ----
message("Filas en prueba_ml_clasico.csv: ", nrow(predicciones),
        " (", n_distinct(predicciones$modelo), " modelos x ",
        nrow(datos_prueba), " notas)")
print(colSums(is.na(predicciones)))
message("Pesos del stack:")
print(pesos_stack)
message("Raíces más importantes del random forest:")
print(head(importancia, 10))
# Muestra de 5 filas (sin texto ni liga)
set.seed(semilla)
predicciones %>% slice_sample(n = 5) %>% print()
