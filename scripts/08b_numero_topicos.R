# 08b_numero_topicos.R
# Revisa si k = 12 tópicos (el que usa 08) tiene sustento. No cambia nada de
# 08: solo guarda evidencia. Tarda más de una hora, así que no es parte de la
# corrida mensual; se corre cuando cambian mucho las notas.
#
# 1. Métricas: FindTopicsNumber() (paquete ldatuning) entrena un LDA para cada
#    k de 4 a 20 y calcula tres métricas que comparan los tópicos entre sí:
#      CaoJuan2009 y Arun2010: menor es mejor (tópicos menos parecidos);
#      Deveaud2014: mayor es mejor (tópicos más distintos).
# 2. Estabilidad: el LDA depende de dónde empieza. Se entrena k = 12 con tres
#    semillas y cada tópico de la corrida de 08 (semilla 2026) se empareja con
#    el tópico de cada otra corrida con el que comparte más de sus 10 palabras
#    principales. Un tópico "se repite" si comparte 5 o más con las dos.
#
# La matriz documento-término se arma igual que en 08 (mismos filtros y las
# mismas correcciones de lemas), desde la caché notas_lemas.csv. Si se cambia
# la limpieza en 08, hay que cambiarla aquí también.
#
# Entradas: data/processed/notas_clasificadas.csv, data/processed/notas_lemas.csv
#           (08) y data/raw/correcciones_lemas.csv
# Salidas:  outputs/texto_09_metricas_k.csv y outputs/figuras/texto_09_metricas_k.png
#           outputs/texto_10_estabilidad_k12.csv
#
# Estado: LISTO.

library(tidyverse)
library(tidytext)     # cast_dtm(), tidy()
library(topicmodels)  # LDA()
library(ldatuning)    # FindTopicsNumber()
library(parallel)     # varios LDA a la vez (makeCluster, parLapply)
library(here)

# ---- Parámetros ----
archivo_notas        <- here("data", "processed", "notas_clasificadas.csv")
archivo_lemas        <- here("data", "processed", "notas_lemas.csv")
archivo_correcciones <- here("data", "raw", "correcciones_lemas.csv")
dir_outputs          <- here("outputs")
dir_figuras          <- here("outputs", "figuras")
valores_k            <- 4:20
k_actual             <- 12
semilla              <- 2026
semillas_estabilidad <- c(2026, 1, 2)
parte_compartida_min <- 0.5
nucleos              <- 6    # procesos de R a la vez (la computadora tiene 16)

# Los mismos filtros de 08 (ver sus comentarios)
palabras_vacias_extra <- c("ser", "haber", "estar", "tener", "hacer", "decir",
                           "poder", "ir", "dar", "ver", "señalar", "indicar",
                           "informar", "mencionar", "agregar", "explicar",
                           "comentar", "asegurar", "añadir", "detallar",
                           "año", "día", "mes", "vez", "semana", "hora")
palabras_plantilla <- c("reproducido", "lógica", "portada", "estudios",
                        "divulgación", "mediosaliados", "alianzaterritorial", "alio")
palabras_nombre <- c("dolores", "doña")
min_notas <- 10
max_parte <- 0.5

# ---- Matriz documento-término (igual que en 08) ----
notas <- read_csv(archivo_notas, col_types = cols(.default = col_character())) %>%
  mutate(doc = paste(medio, id, sep = "|")) %>%
  filter(fuente != "x") %>%
  select(doc)
correcciones <- read_csv(archivo_correcciones, col_types = cols(.default = col_character()))
palabras <- read_csv(archivo_lemas, col_types = cols(.default = col_character())) %>%
  left_join(correcciones, by = c("lema" = "lema_malo")) %>%
  mutate(lema = coalesce(lema_bueno, lema)) %>%
  filter(doc %in% notas$doc,
         !lema %in% tm::stopwords(kind = "es"),
         !lema %in% palabras_vacias_extra,
         !lema %in% palabras_plantilla,
         !lema %in% palabras_nombre,
         str_length(lema) >= 3,
         str_detect(lema, "^[a-záéíóúüñ]+$"))
n_notas <- n_distinct(palabras$doc)
vocabulario <- palabras %>%
  distinct(doc, lema) %>%
  count(lema, name = "num_notas") %>%
  filter(num_notas >= min_notas, num_notas <= max_parte * n_notas)
dtm <- palabras %>%
  semi_join(vocabulario, by = "lema") %>%
  count(doc, lema) %>%
  cast_dtm(document = doc, term = lema, value = n)
message("Matriz: ", nrow(dtm), " notas y ", ncol(dtm), " palabras")

# ---- 1. Métricas de ldatuning ----
# mc.cores = nucleos: FindTopicsNumber() reparte los 17 valores de k entre
# varios procesos de R para que no tarde horas.
metricas_k <- FindTopicsNumber(dtm, topics = valores_k,
                               metrics = c("CaoJuan2009", "Arun2010", "Deveaud2014"),
                               method = "VEM", control = list(seed = semilla),
                               mc.cores = nucleos, verbose = TRUE)
metricas_k <- metricas_k %>% arrange(topics)
write_csv(metricas_k, file.path(dir_outputs, "texto_09_metricas_k.csv"))

# Para la gráfica cada métrica se pasa a una escala de 0 a 1 (su mínimo queda
# en 0 y su máximo en 1), así caben las tres en el mismo eje.
grafica_metricas <- metricas_k %>%
  pivot_longer(-topics, names_to = "metrica", values_to = "valor") %>%
  group_by(metrica) %>%
  mutate(escala = (valor - min(valor)) / (max(valor) - min(valor)),
         tipo = if_else(metrica == "Deveaud2014", "Mayor es mejor", "Menor es mejor")) %>%
  ungroup() %>%
  ggplot(aes(x = topics, y = escala, color = metrica)) +
  geom_line() +
  geom_point() +
  geom_vline(xintercept = k_actual, linetype = "dashed", color = "grey50") +
  facet_wrap(~ tipo, ncol = 1) +
  scale_x_continuous(breaks = valores_k) +
  labs(title = "Métricas para elegir el número de tópicos (ldatuning)",
       subtitle = str_c("La línea punteada es el k que usamos (", k_actual, ")"),
       x = "Número de tópicos (k)", y = "Valor reescalado (0 a 1)", color = NULL) +
  theme_minimal()
ggsave(file.path(dir_figuras, "texto_09_metricas_k.png"), grafica_metricas,
       width = 8, height = 6, dpi = 150, bg = "white")

# ---- 2. Estabilidad de k = 12 con tres semillas ----
# Los tres LDA se entrenan a la vez con parLapply() (como lapply(), pero en
# varios procesos). Después se sacan las 10 palabras principales de cada tópico.
grupo <- makeCluster(length(semillas_estabilidad))
clusterEvalQ(grupo, library(topicmodels))
modelos <- parLapply(grupo, semillas_estabilidad, function(s_, dtm, k) {
  LDA(dtm, k = k, control = list(seed = s_))
}, dtm = dtm, k = k_actual)
stopCluster(grupo)

palabras_semilla <- bind_rows(lapply(seq_along(modelos), function(i) {
  tidy(modelos[[i]], matrix = "beta") %>%
    group_by(topic) %>%
    slice_max(beta, n = 10, with_ties = FALSE) %>%
    ungroup() %>%
    mutate(semilla = semillas_estabilidad[i])
}))
referencia <- palabras_semilla %>% filter(semilla == semillas_estabilidad[1])
# Para cada tópico de la referencia y cada otra semilla: la mayor parte de sus
# 10 palabras que comparte con algún tópico de esa semilla.
estabilidad <- bind_rows(lapply(sort(unique(referencia$topic)), function(t_) {
  palabras_t <- referencia$term[referencia$topic == t_]
  bind_rows(lapply(semillas_estabilidad[-1], function(s_) {
    otra <- palabras_semilla %>% filter(semilla == s_)
    compartida <- sapply(unique(otra$topic), function(u) mean(palabras_t %in% otra$term[otra$topic == u]))
    tibble(topico = t_, palabras = str_c(head(palabras_t, 4), collapse = ", "), semilla = s_,
           mejor_topico = unique(otra$topic)[which.max(compartida)], parte_compartida = max(compartida))
  }))
})) %>%
  group_by(topico) %>%
  mutate(se_repite = all(parte_compartida >= parte_compartida_min)) %>%
  ungroup()
write_csv(estabilidad, file.path(dir_outputs, "texto_10_estabilidad_k12.csv"))

# ---- Revisión ----
mejor <- tibble(
  metrica = c("CaoJuan2009", "Arun2010", "Deveaud2014"),
  mejor_k = c(metricas_k$topics[which.min(metricas_k$CaoJuan2009)],
              metricas_k$topics[which.min(metricas_k$Arun2010)],
              metricas_k$topics[which.max(metricas_k$Deveaud2014)]))
print(mejor)
print(metricas_k)
message("Estabilidad de k = ", k_actual, ": ", n_distinct(estabilidad$topico[estabilidad$se_repite]),
        " de ", k_actual, " tópicos se repiten con las tres semillas")
print(estabilidad %>% select(topico, palabras, semilla, parte_compartida), n = Inf)
