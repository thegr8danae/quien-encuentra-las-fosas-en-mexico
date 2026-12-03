# 06_brecha.R
# Une la base de reportajes con los hallazgos nuevos del scraper y arma el
# panel por entidad y mes para el mapa, con la brecha frente a las cifras oficiales.
#
# Entradas:
#   data/raw/reportajes/hallazgos_reportajes_2024_2026.csv (base verificada a mano)
#   data/processed/hallazgos.csv                           (05: hallazgos del scraper)
#   data/processed/pcdf_estatal_2024_2025.csv              (Plataforma por estado y año)
#   data/raw/inegi/municipios_inegi.csv                    (01c: claves y centroides)
# Salidas:
#   data/final/panel_mes_entidad.csv  una fila por estado y mes (enero 2024 a hoy)
#   data/final/hallazgos_mapa.csv     una fila por hallazgo con el centroide de su
#                                     municipio, para el mapa del reporte
#
# Reglas:
#   - La base de reportajes manda: un hallazgo del scraper que ya está en la
#     base (misma liga, o mismo municipio y a 3 días o menos) no se vuelve a contar.
#   - % por colectivos = (colectivo + conjunto) / hallazgos.
#     % respuesta negativa = (no_acudio + minimizo_nego + colectivo_proceso_solo
#     + amenazas_criminalizacion) / hallazgos.
#   - Un 0 de hallazgos en el panel quiere decir "ningún hallazgo en la muestra",
#     no "cero fosas". La muestra no es un censo.
#   - Un 0 de fiscalía no es cero fosas: en 2025 Veracruz no respondió y
#     Morelos se declaró incompetente (respuesta_fiscalia_documentada). La
#     columna fiscalia_cero_con_prensa marca dónde la fiscalía dice 0 y la
#     prensa sí registró fosas.
#   - Ética: el mapa usa el centroide del municipio, nunca coordenadas exactas,
#     y publica ligas de la base de reportajes (revisadas a mano) y las del
#     scraper que Claude revisó (05c) y que no traen el nombre de una
#     víctima. Las demás no se publican.
#   - Fosas: fosas_bajo y fosas_alto siguen la regla de la Plataforma (05),
#     para comparar fosas con fosas.
#   - Cuerpos: no se pasan a data/final. La cifra de cuerpos de las notas no
#     es confiable (mezcla cifras acumuladas de varios días o de toda una
#     zona), así que se queda solo en data/processed/hallazgos.csv.
#   - Pistas de X: veredicto_modelo y confianza_modelo vienen del triage con
#     Claude (05b). Solo sirven para ordenar las pistas; no las meten a las cifras.
#   - X (01d): lo que viene de X no se mezcla con los hallazgos verificados a
#     mano. Un hallazgo que solo viene de X (verificacion = "solo_x") lleva
#     fuente = "x": queda en hallazgos_mapa.csv, pero NO entra a las cifras
#     principales del panel (va aparte en hallazgos_solo_x), porque ningún
#     medio lo confirmó. Los "confirmado" (X + medios) cuentan como "scraper".
#     La base lleva verificacion = "base_verificada" y tipo_fuente = "base".
#
# Estado: LISTO.

library(readr)
library(dplyr)
library(tidyr)
library(stringr)
library(here)

# ---- Parámetros ----
archivo_base       <- here("data", "raw", "reportajes", "hallazgos_reportajes_2024_2026.csv")
archivo_hallazgos  <- here("data", "processed", "hallazgos.csv")
archivo_pcdf       <- here("data", "processed", "pcdf_estatal_2024_2025.csv")
archivo_municipios <- here("data", "raw", "inegi", "municipios_inegi.csv")
archivo_panel      <- here("data", "final", "panel_mes_entidad.csv")
archivo_mapa       <- here("data", "final", "hallazgos_mapa.csv")
archivo_ligas      <- here("data", "processed", "revision_ligas.csv")    # 05c (Claude)
archivo_triage     <- here("data", "processed", "triage_pistas_x.csv")   # 05b (Claude)
version_claude     <- "v1"

fecha_inicio <- as.Date("2024-01-01")   # primer mes del panel
dias_maximos <- 3                       # misma regla que 05 para "mismo hallazgo"

quien_colectivo    <- c("colectivo", "conjunto")
respuesta_negativa <- c("no_acudio", "minimizo_nego", "colectivo_proceso_solo",
                        "amenazas_criminalizacion")

# ---- Funciones ----
# Se escribe stringr::fixed() porque en la corrida mensual (00) 04 carga
# tidymodels antes, y recipes trae otra función fixed() que tapa a la de stringr.
# Recibe: nombres o ligas. Regresan el texto listo para comparar:
# normalizar() -> minúsculas, sin acentos y sin "Heroica";
# quitar_inicio() -> liga sin "https://www." ni "/" final.
acentos <- c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u", "ü" = "u")
normalizar    <- function(x) str_to_lower(x) %>% str_replace_all(stringr::fixed(acentos)) %>% str_remove("^heroica (ciudad de )?")
quitar_inicio <- function(u) str_remove(str_remove(u, "^https?://(www\\.)?"), "/$")

# ---- Leer ----
base <- read_csv(archivo_base, col_types = cols(.default = col_character())) %>%
  mutate(fecha_hallazgo = as.Date(fecha_hallazgo),
         num_fosas      = as.integer(num_fosas),
         num_cuerpos    = as.integer(num_cuerpos))
nuevos <- read_csv(archivo_hallazgos,
                   col_types = cols(.default = col_character(), fecha_hallazgo = col_date(),
                                    num_fosas = col_integer(), num_cuerpos = col_integer(),
                                    fosas_bajo = col_integer(), fosas_alto = col_integer(),
                                    n_medios = col_integer()))

# Ligas del scraper que Claude revisó y no traen el nombre de una víctima (05c).
if (file.exists(archivo_ligas)) {
  ligas_ok <- read_csv(archivo_ligas, col_types = cols(.default = col_character())) %>%
    filter(publicable == "TRUE") %>%
    pull(link)
} else {
  ligas_ok <- character()
}

# Veredicto del triage de las pistas de X (05b). Se pega por las ligas de los
# posts de cada pista, no por su id: 05 numera los hallazgos en orden, y si
# cambia una regla o llegan notas nuevas los números se recorren. Si una pista
# cambió de posts, ya no se pega y queda sin revisar.
# La llave de 05b es "id ligas"; str_remove() quita el id del principio:
#   "N0005 https://x.com/... | https://x.com/..." -> "https://x.com/... | https://x.com/..."
if (file.exists(archivo_triage)) {
  triage <- read_csv(archivo_triage, col_types = cols(.default = col_character())) %>%
    filter(version_prompt == version_claude) %>%
    transmute(ligas_pista = str_remove(llave, "^\\S+ "), veredicto_modelo = veredicto,
              confianza_modelo = confianza) %>%
    distinct(ligas_pista, .keep_all = TRUE)
} else {
  triage <- tibble(ligas_pista = character(), veredicto_modelo = character(), confianza_modelo = character())
}
nuevos <- nuevos %>%
  mutate(ligas_pista = urls) %>%
  left_join(triage, by = "ligas_pista") %>%
  select(-ligas_pista)
pcdf <- read_csv(archivo_pcdf, col_types = cols(cve_ent = col_character(),
                                                respuesta_fiscalia_documentada = col_character()))
municipios <- read_csv(archivo_municipios,
                       col_types = cols(cve_ent = col_character(), cve_mun = col_character()))
estados <- municipios %>% distinct(cve_ent, estado = nom_ent)

# ---- Clave de municipio para la base ----
# La base trae el nombre del municipio, no su clave. Se busca el nombre (sin
# acentos) en el catálogo del INEGI dentro del mismo estado. Segundo intento:
# el nombre oficial empieza con el de la base ("Silao" -> "Silao de la
# Victoria"), solo si hay un único municipio así. Después todo se une por clave.
claves <- municipios %>% transmute(cve_ent, cve_mun, nombre = normalizar(nom_mun))

base <- base %>%
  mutate(nombre = normalizar(municipio)) %>%
  left_join(claves, by = c("cve_ent", "nombre"))

segundo_intento <- base %>%
  filter(is.na(cve_mun), !is.na(nombre)) %>%
  select(id, cve_ent, nombre) %>%
  inner_join(claves %>% rename(nombre_oficial = nombre), by = "cve_ent",
             relationship = "many-to-many") %>%
  filter(str_starts(nombre_oficial, stringr::fixed(paste0(nombre, " ")))) %>%
  group_by(id) %>%
  filter(n() == 1) %>%
  ungroup() %>%
  select(id, cve_mun_2 = cve_mun)

base <- base %>%
  left_join(segundo_intento, by = "id") %>%
  mutate(cve_mun = coalesce(cve_mun, cve_mun_2))

# ---- Base en el formato común ----
# n_medios: 1, o 2 si la base guardó una segunda liga (url_2).
# Fosas de la base: la cifra capturada a mano; si no la hay, la regla de la
# Plataforma (1 si es fosa clandestina, 0 si no).
base_comun <- base %>%
  transmute(id_hallazgo = id, fuente = "base_reportajes", fecha_hallazgo,
            cve_ent, cve_mun, tipo_sitio, num_fosas, num_cuerpos,
            fosas_bajo = coalesce(num_fosas, if_else(coalesce(tipo_sitio == "fosa_clandestina", FALSE), 1L, 0L)),
            fosas_alto = fosas_bajo,
            quien_encontro, respuesta_autoridad,
            n_medios = if_else(is.na(url_2), 1L, 2L),
            liga = url, alerta_calidad,
            verificacion = "base_verificada", tipo_fuente = "base")

# ---- Hallazgos nuevos que no están en la base ----
# 1. Por liga: separate_longer_delim() pone cada liga del hallazgo en su
#    propia fila; si alguna está en la base (url o url_2), ya estaba.
ligas_base <- quitar_inicio(c(base$url, base$url_2))
ya_por_liga <- nuevos %>%
  select(id_hallazgo, urls) %>%
  separate_longer_delim(urls, delim = " | ") %>%
  filter(quitar_inicio(urls) %in% ligas_base) %>%
  distinct(id_hallazgo)

# 2. Por lugar y fecha: mismo municipio (clave) y a 3 días o menos.
ya_por_lugar <- nuevos %>%
  filter(!is.na(cve_mun)) %>%
  select(id_hallazgo, cve_mun, fecha_hallazgo) %>%
  inner_join(base %>% filter(!is.na(cve_mun)) %>% select(cve_mun, fecha_base = fecha_hallazgo),
             by = "cve_mun", relationship = "many-to-many") %>%
  filter(abs(as.numeric(fecha_hallazgo - fecha_base)) <= dias_maximos) %>%
  distinct(id_hallazgo)

# Liga publicable de cada hallazgo nuevo: la primera de sus ligas que Claude
# revisó y no trae nombres (05c). Si no hay, no se publica (NA). Las de X nunca.
liga_publicable <- nuevos %>%
  select(id_hallazgo, urls) %>%
  separate_longer_delim(urls, delim = " | ") %>%
  filter(urls %in% ligas_ok) %>%
  group_by(id_hallazgo) %>%
  summarise(liga = first(urls), .groups = "drop")

# Los que quedan son nuevos.
nuevos_comun <- nuevos %>%
  anti_join(ya_por_liga, by = "id_hallazgo") %>%
  anti_join(ya_por_lugar, by = "id_hallazgo") %>%
  left_join(liga_publicable, by = "id_hallazgo") %>%
  transmute(id_hallazgo, fuente = if_else(verificacion == "solo_x", "x", "scraper"),
            fecha_hallazgo, cve_ent, cve_mun,
            tipo_sitio, num_fosas, num_cuerpos, fosas_bajo, fosas_alto,
            quien_encontro, respuesta_autoridad,
            n_medios, liga, alerta_calidad = NA_character_,
            verificacion, tipo_fuente, veredicto_modelo, confianza_modelo)

# ---- Todos los hallazgos ----
# Desde enero de 2024. Se agregan año, mes, nombres oficiales (por clave) y el
# centroide del municipio (lon, lat) para el mapa.
todos <- bind_rows(base_comun, nuevos_comun) %>%
  filter(fecha_hallazgo >= fecha_inicio) %>%
  mutate(anio = as.integer(format(fecha_hallazgo, "%Y")),
         mes  = as.integer(format(fecha_hallazgo, "%m"))) %>%
  left_join(estados, by = "cve_ent") %>%
  left_join(municipios %>% select(cve_mun, municipio = nom_mun, lon, lat), by = "cve_mun") %>%
  select(id_hallazgo, fuente, fecha_hallazgo, anio, mes, cve_ent, estado, cve_mun,
         municipio, lon, lat, tipo_sitio, num_fosas, quien_encontro,
         respuesta_autoridad, n_medios, liga, alerta_calidad, verificacion, tipo_fuente,
         fosas_bajo, fosas_alto, veredicto_modelo, confianza_modelo) %>%
  arrange(fecha_hallazgo, id_hallazgo)

# ---- Validaciones del mapa ----
# Si algo de esto falla, el script se detiene antes de guardar.
#   - cada hallazgo tiene un id distinto;
#   - nada es de antes de 2024;
#   - base + scraper = total de las cifras (sin solo X);
#   - los porcentajes de cada categoría suman 100;
#   - no hay columnas de nombres, texto o ligas sin revisar, ni coordenadas
#     que no sean el centroide del municipio (lon y lat deben ser
#     exactamente las del catálogo del INEGI).
en_cifras <- todos %>% filter(fuente != "x")
centroides <- todos %>%
  left_join(municipios %>% select(cve_mun, lon_inegi = lon, lat_inegi = lat), by = "cve_mun")
stopifnot(
  "Hay un id_hallazgo repetido" = !anyDuplicated(todos$id_hallazgo),
  "Hay un hallazgo antes de 2024" = all(todos$fecha_hallazgo >= fecha_inicio),
  "Base + scraper no da el total" =
    sum(en_cifras$fuente == "base_reportajes") + sum(en_cifras$fuente == "scraper") == nrow(en_cifras),
  "Los porcentajes de quién encontró no suman 100" =
    abs(sum(100 * prop.table(table(en_cifras$quien_encontro))) - 100) < 1e-9,
  "Los porcentajes de la respuesta no suman 100" =
    abs(sum(100 * prop.table(table(en_cifras$respuesta_autoridad))) - 100) < 1e-9,
  "El mapa trae columnas de nombres, texto o ligas sin revisar" =
    !any(str_detect(names(todos), "texto|titulo|nombre|victima|link|url|cuerpo")),
  "El mapa trae coordenadas que no son el centroide del municipio" =
    all((is.na(centroides$lon) & is.na(centroides$lon_inegi)) |
          (centroides$lon == centroides$lon_inegi & centroides$lat == centroides$lat_inegi), na.rm = FALSE),
  "El mapa trae otras columnas de coordenadas" =
    !any(str_detect(setdiff(names(todos), c("lon", "lat")), "^(lat|lon|coord|x_|y_)"))
)

write_csv(todos, archivo_mapa)

# ---- Panel por entidad y mes ----
# Las cifras principales usan la base y los hallazgos confirmados por los
# siete medios; los "solo_x" (fuente = "x") se cuentan aparte.
cifras <- todos %>% filter(fuente != "x")
por_mes_x <- todos %>%
  filter(fuente == "x") %>%
  count(cve_ent, anio, mes, name = "hallazgos_solo_x")

# 1. Conteos por estado y mes. sum() de TRUE/FALSE cuenta los TRUE.
#    Fosas: suma de los hallazgos que dan cifra (vacío = no reportado). Los
#    cuerpos no se suman: la cifra no es confiable (ver arriba).
por_mes <- cifras %>%
  group_by(cve_ent, anio, mes) %>%
  summarise(hallazgos                    = n(),
            hallazgos_base               = sum(fuente == "base_reportajes"),
            hallazgos_scraper            = sum(fuente == "scraper"),
            fosas                        = sum(num_fosas, na.rm = TRUE),
            hallazgos_colectivo          = sum(quien_encontro %in% quien_colectivo),
            hallazgos_quien_no_dicho     = sum(quien_encontro == "no_especificado"),
            hallazgos_respuesta_negativa = sum(respuesta_autoridad %in% respuesta_negativa),
            .groups = "drop")

# 2. Rejilla completa: los 32 estados por todos los meses desde enero de 2024
#    hasta el mes actual. expand_grid() hace todas las combinaciones.
meses <- seq(fecha_inicio, as.Date(format(Sys.Date(), "%Y-%m-01")), by = "month")
rejilla <- expand_grid(cve_ent = estados$cve_ent, mes_inicio = meses) %>%
  mutate(anio = as.integer(format(mes_inicio, "%Y")),
         mes  = as.integer(format(mes_inicio, "%m"))) %>%
  select(-mes_inicio)

# 3. Fosas de la muestra por estado y año (para comparar con la Plataforma).
#    fosas_muestra_bajo / alto: con la regla de la Plataforma (fosas con fosas).
por_anio <- cifras %>%
  group_by(cve_ent, anio) %>%
  summarise(hallazgos_muestra_anio = n(),
            fosas_muestra_anio     = sum(num_fosas, na.rm = TRUE),
            fosas_muestra_bajo     = sum(fosas_bajo, na.rm = TRUE),
            fosas_muestra_alto     = sum(fosas_alto, na.rm = TRUE),
            .groups = "drop")

# 4. Se unen por clave. Los meses sin hallazgos quedan en 0 (no NA): en la
#    muestra no hubo ninguno. Los porcentajes quedan NA si no hubo hallazgos.
#    Las cifras de la Plataforma son por año (se repiten en los 12 meses) y
#    no existen para 2026 (NA: todavía no se publican).
panel <- rejilla %>%
  left_join(estados, by = "cve_ent") %>%
  left_join(por_mes, by = c("cve_ent", "anio", "mes")) %>%
  left_join(por_mes_x, by = c("cve_ent", "anio", "mes")) %>%
  mutate(across(c(hallazgos, hallazgos_base, hallazgos_scraper, fosas,
                  hallazgos_colectivo, hallazgos_quien_no_dicho,
                  hallazgos_respuesta_negativa, hallazgos_solo_x), ~ coalesce(.x, 0L))) %>%
  mutate(pct_colectivos         = if_else(hallazgos > 0, round(100 * hallazgos_colectivo / hallazgos, 1), NA_real_),
         pct_respuesta_negativa = if_else(hallazgos > 0, round(100 * hallazgos_respuesta_negativa / hallazgos, 1), NA_real_),
         periodo                = sprintf("%d-%02d", anio, mes)) %>%
  left_join(por_anio, by = c("cve_ent", "anio")) %>%
  left_join(pcdf %>% select(cve_ent, anio, fosas_fiscalia_estatal, fosas_fgr,
                            fosas_prensa_bajo, fosas_prensa_alto,
                            brecha_prensa_menos_fiscalia, respuesta_fiscalia_documentada),
            by = c("cve_ent", "anio")) %>%
  mutate(hallazgos_muestra_anio   = coalesce(hallazgos_muestra_anio, 0L),
         fosas_muestra_anio       = coalesce(fosas_muestra_anio, 0L),
         fosas_muestra_bajo       = coalesce(fosas_muestra_bajo, 0L),
         fosas_muestra_alto       = coalesce(fosas_muestra_alto, 0L),
         fiscalia_cero_con_prensa = fosas_fiscalia_estatal == 0 & fosas_prensa_bajo > 0) %>%
  select(cve_ent, estado, anio, mes, periodo, hallazgos, hallazgos_base,
         hallazgos_scraper, fosas, hallazgos_colectivo, pct_colectivos,
         hallazgos_quien_no_dicho, hallazgos_respuesta_negativa,
         pct_respuesta_negativa, hallazgos_muestra_anio, fosas_muestra_anio,
         fosas_fiscalia_estatal, fosas_fgr, fosas_prensa_bajo, fosas_prensa_alto,
         brecha_prensa_menos_fiscalia, fiscalia_cero_con_prensa,
         respuesta_fiscalia_documentada, hallazgos_solo_x,
         fosas_muestra_bajo, fosas_muestra_alto) %>%
  arrange(cve_ent, anio, mes)

# El panel tampoco puede traer nombres, texto, ligas, cuerpos ni coordenadas.
stopifnot(
  "El panel trae columnas que no se publican" =
    !any(str_detect(names(panel), "texto|titulo|nombre|victima|link|url|liga|cuerpo|^lon$|^lat$"))
)

write_csv(panel, archivo_panel)

# ---- Revisión ----
message("Base de reportajes: ", nrow(base_comun), " hallazgos | sin clave de municipio: ",
        sum(is.na(base$cve_mun)))
message("Hallazgos del scraper: ", nrow(nuevos), " | ya estaban en la base: ",
        nrow(nuevos) - nrow(nuevos_comun), " | nuevos: ", nrow(nuevos_comun))
message("Hallazgos en el mapa (desde 2024): ", nrow(todos),
        " | sin municipio (no salen como punto): ", sum(is.na(todos$lon)))
message("Panel: ", nrow(panel), " filas = ", n_distinct(panel$cve_ent), " estados x ",
        n_distinct(panel$periodo), " meses")

# Hallazgos por año y fuente, y por verificación
print(table(anio = todos$anio, fuente = todos$fuente))
print(table(verificacion = todos$verificacion))

# Porcentajes nacionales por año (sin los solo_x). La muestra no es un censo:
# son porcentajes de los hallazgos documentados en prensa, no de todas las fosas.
cifras %>%
  group_by(anio) %>%
  summarise(hallazgos              = n(),
            pct_colectivos         = round(100 * mean(quien_encontro %in% quien_colectivo), 1),
            pct_quien_no_dicho     = round(100 * mean(quien_encontro == "no_especificado"), 1),
            pct_respuesta_negativa = round(100 * mean(respuesta_autoridad %in% respuesta_negativa), 1)) %>%
  print()
message("OJO: es una muestra de hallazgos documentados en prensa, no un censo.")

# Control: la suma del panel coincide con el total de hallazgos (sin y con X)
message("Suma de hallazgos en el panel = hallazgos del mapa sin solo_x: ",
        sum(panel$hallazgos) == nrow(cifras),
        " | solo_x en el panel = en el mapa: ", sum(panel$hallazgos_solo_x) == sum(todos$fuente == "x"))

# NA por columna del panel. Se esperan NA en los porcentajes (meses sin
# hallazgos) y en las cifras de la Plataforma para 2026 (no publicadas).
print(colSums(is.na(panel)))

# Muestra de 5 filas del panel
set.seed(2026)
panel %>%
  filter(hallazgos > 0) %>%
  slice_sample(n = 5) %>%
  select(estado, periodo, hallazgos, fosas, pct_colectivos, pct_respuesta_negativa,
         fosas_fiscalia_estatal, fosas_prensa_bajo) %>%
  print()
