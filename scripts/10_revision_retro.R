# 10_revision_retro.R
# Revisa, con los datos que ya tenemos, las cifras que citó el profesor en su
# retroalimentación. No cambia nada: solo compara su cifra con la nuestra.
# Se corrió ANTES de hacer los cambios de la retroalimentación; su salida es
# la foto de "antes". Si se vuelve a correr después, las cifras de duplicados
# y cuerpos ya no van a coincidir (05 cambió), y es lo esperado.
#
# Entradas: data/final/hallazgos_mapa.csv, data/processed/hallazgos.csv,
#           data/processed/notas_clasificadas.csv, prueba_modelo.csv,
#           notas_claude.csv, modelo_c_validacion_cruzada.csv,
#           outputs/validacion_negativas.csv, outputs/texto_topicos_por_nota.csv,
#           data/raw/reportajes/hallazgos_reportajes_2024_2026.csv
# Salida:   outputs/revision_retro.csv (cifra, valor del profe, valor nuestro, coincide)
#
# Estado: LISTO.

library(tidyverse)
library(here)

# ---- Leer ----
leer <- function(...) read_csv(here(...), col_types = cols(.default = col_character()))
mapa      <- leer("data", "final", "hallazgos_mapa.csv") %>% filter(fuente != "x")
hallazgos <- leer("data", "processed", "hallazgos.csv")
notas     <- leer("data", "processed", "notas_clasificadas.csv")
prueba    <- leer("data", "processed", "prueba_modelo.csv")
claude    <- leer("data", "processed", "notas_claude.csv") %>% filter(version_prompt == "v1")
cv_c      <- read_csv(here("data", "processed", "modelo_c_validacion_cruzada.csv"), show_col_types = FALSE)
negativas <- read_csv(here("outputs", "validacion_negativas.csv"), show_col_types = FALSE)
topicos   <- read_csv(here("outputs", "texto_topicos_por_nota.csv"), show_col_types = FALSE)
base      <- leer("data", "raw", "reportajes", "hallazgos_reportajes_2024_2026.csv")

es_colectivo <- function(x) x %in% c("colectivo", "conjunto")
filas <- list()
# Recibe: el nombre de la cifra, el valor del profe y el nuestro (texto).
# Regresa: nada; agrega una fila a la lista filas.
agregar <- function(cifra, profe, nuestro) {
  filas[[length(filas) + 1]] <<- tibble(cifra = cifra, valor_profe = as.character(profe),
                                         valor_nuestro = as.character(nuestro),
                                         coincide = if_else(as.character(profe) == as.character(nuestro), "sí", "no"))
}

# ---- Quién encontró, por fuente ----
b <- mapa %>% filter(fuente == "base_reportajes")
s <- mapa %>% filter(fuente == "scraper")
agregar("Colectivos en la base", "171 de 262", paste(sum(es_colectivo(b$quien_encontro)), "de", nrow(b)))
agregar("Colectivos en el scraper", "150 de 418", paste(sum(es_colectivo(s$quien_encontro)), "de", nrow(s)))
agregar("Colectivos en total", "321 de 680", paste(sum(es_colectivo(mapa$quien_encontro)), "de", nrow(mapa)))

# ---- Modelo D contra A en las 123 notas del mismo hallazgo ----
p <- prueba %>%
  filter(texto_usado == "mismo_hallazgo") %>%
  inner_join(claude %>% select(medio, id, quien_d, respuesta_d), by = c("medio", "id"))
agregar("Notas de prueba (mismo hallazgo)", 123, nrow(p))
agregar("Hallazgos de los que vienen esas notas", 56, n_distinct(p$id_base))
ok_qa <- p$quien_a == p$quien_real
ok_qd <- p$quien_d == p$quien_real
ok_ra <- p$respuesta_a == p$respuesta_real
ok_rd <- p$respuesta_d == p$respuesta_real
# McNemar: compara dos modelos en las mismas notas, usando solo las notas
# donde uno acierta y el otro no.
mc_q <- mcnemar.test(table(ok_qd, ok_qa))$p.value
mc_r <- mcnemar.test(table(ok_rd, ok_ra))$p.value
agregar("Quién: aciertos de D", 75, sum(ok_qd))
agregar("Quién: aciertos de A", 65, sum(ok_qa))
agregar("Quién: McNemar p", 0.089, round(mc_q, 3))
agregar("Respuesta: aciertos de D", 78, sum(ok_rd))
agregar("Respuesta: aciertos de A", 61, sum(ok_ra))
agregar("Respuesta: McNemar p", 0.012, round(mc_r, 3))
real_si <- es_colectivo(p$quien_real)
pred_si <- es_colectivo(p$quien_d)
agregar("D binaria: precisión", "75 de 75", paste(sum(real_si & pred_si), "de", sum(pred_si)))
agregar("D binaria: sensibilidad", "75 de 95", paste(sum(real_si & pred_si), "de", sum(real_si)))
agregar("D binaria: exactitud", "103 de 123", paste(sum(real_si == pred_si), "de", nrow(p)))
nd <- negativas %>% filter(texto_usado == "mismo_hallazgo", modelo == "D")
agregar("D: respuestas negativas encontradas", "12 de 31", paste(nd$aciertos, "de", nd$negativas_reales))

# ---- Cobertura por estado ----
mich_b <- b %>% filter(cve_ent == "16")
mich_s <- s %>% filter(cve_ent == "16")
agregar("Michoacán: hallazgos en la base (% colectivos)", "12 (58%)",
        paste0(nrow(mich_b), " (", round(100 * mean(es_colectivo(mich_b$quien_encontro))), "%)"))
agregar("Michoacán: hallazgos en el scraper (% colectivos)", "86 (12%)",
        paste0(nrow(mich_s), " (", round(100 * mean(es_colectivo(mich_s$quien_encontro))), "%)"))
agregar("Baja California: hallazgos en la base", 20, sum(b$cve_ent == "02"))
agregar("Baja California: hallazgos en total", 140, sum(mapa$cve_ent == "02"))
agregar("Hallazgos del scraper en 2 o más medios", "21 de 418",
        paste(sum(as.integer(s$n_medios) >= 2, na.rm = TRUE), "de", nrow(s)))

# ---- Filtros ----
medios <- notas %>% filter(fuente != "x")
posts  <- notas %>% filter(fuente == "x")
agregar("Notas que descarta la regla de 03", 1103, sum(medios$menciona_hallazgo == "FALSE"))
agregar("Notas que descarta cuenta_hallazgo de D", 113,
        sum(medios$menciona_hallazgo == "TRUE" & medios$cuenta_hallazgo_d %in% "FALSE"))
agregar("Posts que descarta cuenta_hallazgo de D", 470,
        sum(posts$menciona_hallazgo == "TRUE" & posts$cuenta_hallazgo_d %in% "FALSE"))

# ---- Duplicados y cuerpos ----
h <- hallazgos %>% mutate(n_notas = as.integer(n_notas), num_cuerpos = as.integer(num_cuerpos))
teuch <- h %>% filter(str_detect(coalesce(municipio, ""), "Teuchitl")) %>% slice_max(n_notas, n = 1, with_ties = FALSE)
agregar("Teuchitlán: notas en un solo hallazgo", 102, teuch$n_notas)
cdmx <- h %>% filter(cve_ent == "09", is.na(cve_mun)) %>% slice_max(n_notas, n = 1, with_ties = FALSE)
agregar("CDMX sin municipio: notas en un solo hallazgo", 41, cdmx$n_notas)
juarez <- s %>% filter(cve_ent == "08", str_detect(coalesce(municipio, ""), "Juárez"),
                       tipo_sitio == "crematorio_clandestino")
agregar("Crematorio de Ciudad Juárez: hallazgos con 386 cuerpos", 3, sum(juarez$num_cuerpos == "386", na.rm = TRUE))
agregar("Cuerpos en el scraper", 8441, sum(as.integer(s$num_cuerpos), na.rm = TRUE))
agregar("Cuerpos en la base", 1391, sum(as.integer(b$num_cuerpos), na.rm = TRUE))
izta <- s %>% filter(str_detect(coalesce(municipio, ""), "Iztapalapa"))
agregar("Iztapalapa: mayor cifra de cuerpos en un hallazgo", 2700, max(as.integer(izta$num_cuerpos), na.rm = TRUE))

# ---- Revisión humana, modelo C y tópicos ----
agregar("Segundo revisor: filas confirmadas", "43 de 50",
        paste(sum(base$revision_independiente == "confirmado"), "de",
              sum(base$revision_independiente %in% c("confirmado", "corregido"))))
agregar("Modelo C: exactitud en validación cruzada", 0.757, cv_c$promedio[cv_c$metrica == "accuracy"])
agregar("Modelo C: AUC en validación cruzada (lo que dice el reporte)", 0.76,
        round(cv_c$promedio[cv_c$metrica == "roc_auc"], 2))
agregar("Exactitud de contestar siempre sí", 0.786, cv_c$linea_base_siempre_si[cv_c$metrica == "accuracy"])
agregar("Notas en el tópico T02", "468 de 1925",
        paste(sum(topicos$topico == 2), "de", nrow(topicos)))

# ---- Guardar y revisión ----
revision <- bind_rows(filas)
write_csv(revision, here("outputs", "revision_retro.csv"))
message("Cifras revisadas: ", nrow(revision), " | coinciden: ", sum(revision$coincide == "sí"))
print(revision, n = Inf)
