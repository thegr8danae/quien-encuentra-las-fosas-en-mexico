# 03_extraccion.R
# Saca de cada nota los datos del hallazgo con regex.
#
# Entradas: data/processed/notas.csv             (salida de 02)
#           data/raw/inegi/municipios_inegi.csv  (catálogo de municipios, 01c)
# Salida:   data/processed/notas_extraidas.csv
#
# Variables que extrae (mismos nombres que la base de reportajes):
#   cve_ent, estado      el estado que más se menciona en la nota. Si no se
#                        menciona ninguno y el medio es estatal, el de su
#                        cobertura (columna cobertura de 01b). En los posts de
#                        X, el estado que cubre la cuenta (cve_cobertura de
#                        data/raw/x/cuentas_x.csv).
#   cve_mun, municipio   el municipio de ese estado que más se menciona, contra
#                        el catálogo del INEGI. Vacío si no se menciona ninguno.
#   fecha_hallazgo       si una oración de hallazgo da fecha ("el pasado 12 de
#   fecha_tipo           marzo"), esa (fecha_tipo = hallazgo); si no, la de la
#                        nota (fecha_tipo = publicacion).
#   num_fosas            primer número antes de "fosas" / "cuerpos" /
#   num_cuerpos          "osamentas" en una oración de hallazgo. Vacío = no lo
#                        dice (no es cero).
#   tipo_sitio           fosa_clandestina | crematorio_clandestino |
#                        campo_exterminio | restos_superficie | otro
#   menciona_hallazgo    TRUE si el título o el primer párrafo cuentan un
#                        hallazgo. Las demás notas son contexto, juicios u
#                        opinión; 05 solo arma hallazgos con las TRUE.
#
# Validación: al final se compara contra la base de reportajes en las notas
# que están en las dos (mismo link).
#
# Estado: LISTO.

library(readr)
library(dplyr)
library(stringr)
library(here)

# ---- Parámetros ----
# Archivos de entrada y salida.
archivo_notas      <- here("data", "processed", "notas.csv")
archivo_municipios <- here("data", "raw", "inegi", "municipios_inegi.csv")
archivo_base       <- here("data", "raw", "reportajes", "hallazgos_reportajes_2024_2026.csv")
archivo_salida     <- here("data", "processed", "notas_extraidas.csv")

# Estado que cubre cada medio estatal, con su clave INEGI. Los nacionales no van.
cobertura_medios <- tibble::tribble(
  ~medio,                ~cve_cobertura,
  "Zona Docs",           "14",
  "Zeta Tijuana",        "02",
  "La Voz de Michoacán", "16",
  "Revista Espejo",      "25",
  "Proyecto Puente",     "26"
)

# Cómo se nombra cada estado en texto_min (minúsculas, sin acentos).
#   \\b     = borde de palabra: "\\bcolima\\b" no atrapa "colimense".
#   s?      = la "s" es opcional: "sinaloenses?" atrapa sinaloense y sinaloenses.
#   (?! sur)= "que NO siga ' sur'": así "baja california sur" no cuenta para BC.
# Casos especiales:
#   Estado de México: "mexico" solo sería el país; se pide "estado de mexico".
#   Hidalgo y Morelos también son calles y apellidos ("calle Hidalgo"); solo
#   cuentan "estado de hidalgo", "hidalguense" o después de coma ("tula, hidalgo").
#   Guerrero: "guerrero\\b" no atrapa "guerreros buscadores" (es un colectivo).
estados <- tibble::tribble(
  ~cve_ent, ~patron,
  "01", "\\baguascalientes\\b",
  "02", "\\bbaja california\\b(?! sur)|\\bbajacalifornian[oa]s?\\b",
  "03", "\\bbaja california sur\\b|\\bsudcalifornian[oa]s?\\b",
  "04", "\\bcampeche\\b",
  "05", "\\bcoahuila\\b|\\bcoahuilenses?\\b",
  "06", "\\bcolima\\b",
  "07", "\\bchiapas\\b",
  "08", "\\bchihuahua\\b|\\bchihuahuenses?\\b",
  "09", "\\bciudad de mexico\\b|\\bcdmx\\b",
  "10", "\\bdurango\\b|\\bduranguenses?\\b",
  "11", "\\bguanajuato\\b|\\bguanajuatenses?\\b",
  "12", "\\bguerrero\\b|\\bguerrerenses?\\b",
  "13", "\\bestado de hidalgo\\b|\\bhidalguenses?\\b|, hidalgo\\b",
  "14", "\\bjalisco\\b|\\bjaliscienses?\\b",
  "15", "\\bestado de mexico\\b|\\bedomex\\b|\\bmexiquenses?\\b",
  "16", "\\bmichoacan\\b",
  "17", "\\bestado de morelos\\b|\\bmorelenses?\\b|, morelos\\b",
  "18", "\\bnayarit\\b",
  "19", "\\bnuevo leon\\b|\\bneoleoneses?\\b",
  "20", "\\boaxaca\\b|\\boaxaqueñ[oa]s?\\b",
  "21", "\\bpuebla\\b",
  "22", "\\bqueretaro\\b|\\bqueretan[oa]s?\\b",
  "23", "\\bquintana roo\\b",
  "24", "\\bsan luis potosi\\b|\\bpotosin[oa]s?\\b",
  "25", "\\bsinaloa\\b|\\bsinaloenses?\\b",
  "26", "\\bsonora\\b|\\bsonorenses?\\b",
  "27", "\\btabasco\\b|\\btabasqueñ[oa]s?\\b",
  "28", "\\btamaulipas\\b|\\btamaulipec[oa]s?\\b",
  "29", "\\btlaxcala\\b",
  "30", "\\bveracruz\\b|\\bveracruzan[oa]s?\\b",
  "31", "\\byucatan\\b|\\byucatec[oa]s?\\b",
  "32", "\\bzacatecas\\b|\\bzacatecan[oa]s?\\b"
)

# Nombres de cárteles que traen un estado: "Cártel de Sinaloa" o "Cártel
# Jalisco Nueva Generación" no dicen dónde fue el hallazgo, así que se borran
# antes de contar estados. Atrapa: "cartel de sinaloa", "carteles de jalisco
# nueva generacion". No atrapa: "en sinaloa".
patron_carteles <- "\\bcarteles? (de |del )?(jalisco|sinaloa)( nueva generacion)?"

# Otros nombres con que la prensa llama a algunos municipios (clave INEGI de
# 5 dígitos). Se buscan además del nombre oficial.
alias_municipios <- tibble::tribble(
  ~cve_mun, ~alias,
  "08037",  "ciudad juarez",   # Juárez, Chihuahua
  "26018",  "ciudad obregon",  # Cajeme, Sonora
  "25001",  "los mochis",      # Ahome, Sinaloa
  "28041",  "ciudad victoria", # Victoria, Tamaulipas
  "14098",  "tlaquepaque",     # San Pedro Tlaquepaque, Jalisco
  "14097",  "tlajomulco",      # Tlajomulco de Zúñiga, Jalisco
  "02005",  "rosarito",        # Playas de Rosarito, Baja California
  "15033",  "ecatepec",        # Ecatepec de Morelos
  "15104",  "tlalnepantla",    # Tlalnepantla de Baz
  "15057",  "naucalpan",       # Naucalpan de Juárez
  "23005",  "cancun",          # Benito Juárez, Quintana Roo
  "12001",  "acapulco",        # Acapulco de Juárez, Guerrero
  "12029",  "chilpancingo",    # Chilpancingo de los Bravo, Guerrero
  "12035",  "iguala",          # Iguala de la Independencia, Guerrero
  "30131",  "poza rica"        # Poza Rica de Hidalgo, Veracruz
)

# Municipios cuyo nombre es una palabra común ("centro", "tala", "mina",
# "madera", "suma"), un apellido ("garcia", "lopez", "ruiz") o una calle o
# héroe ("hidalgo", "morelos"). Buscarlos daría falsos positivos, así que no
# se buscan por su nombre oficial (sí por su alias, si tiene).
municipios_ambiguos <- c("centro", "reforma", "progreso", "victoria", "libres",
                         "union", "juarez", "hidalgo", "morelos", "allende",
                         "guerrero", "zaragoza", "ocampo", "madero", "aldama",
                         "abasolo", "galeana", "jimenez", "bravo", "obregon",
                         "carranza", "independencia", "general",
                         "garcia", "lopez", "ruiz", "mendez", "nava", "casas",
                         "carmen", "china", "colon", "isla", "madera", "mama",
                         "mier", "mina", "rodeo", "tala", "venado", "suma",
                         "altar", "honey", "moris", "monjas")

# Verbos que indican un hallazgo. "\\w*" = el resto de la palabra, así
# "hall" atrapa hallan, hallaron, hallazgo; "localiz" atrapa localizan.
# No atrapa: "buscan", "investigan".
verbos_hallazgo <- "\\b(hall|localiz|encontr|descubr|exhum|ubic|desenterr)\\w*"

# Palabras de sitio para decidir si una nota cuenta un hallazgo.
palabras_sitio <- "\\b(fosas?|restos|osamentas?|crematorios?|exterminio|cuerpos?|cadaveres)\\b"

# Meses para leer fechas escritas con palabras ("12 de marzo").
meses <- c(enero = 1, febrero = 2, marzo = 3, abril = 4, mayo = 5, junio = 6,
           julio = 7, agosto = 8, septiembre = 9, setiembre = 9, octubre = 10,
           noviembre = 11, diciembre = 12)

# Fecha: día (1 o 2 dígitos) + " de " + mes + opcional " de 2025" o " del 2025".
# Atrapa: "12 de marzo", "3 de enero de 2025". No atrapa: "marzo de 2025" (sin día).
patron_fecha <- paste0("\\b([0-9]{1,2}) de (", paste(names(meses), collapse = "|"),
                       ")( del? ([0-9]{4}))?")

# Una fecha de hallazgo debe ser anterior a la nota y no más de 90 días antes;
# si no, probablemente es otra fecha (la desaparición de alguien, por ejemplo).
dias_max <- 90

# Números escritos con letra.
numeros_palabra <- c(un = 1, una = 1, uno = 1, dos = 2, tres = 3, cuatro = 4,
                     cinco = 5, seis = 6, siete = 7, ocho = 8, nueve = 9,
                     diez = 10, once = 11, doce = 12, trece = 13, catorce = 14,
                     quince = 15, dieciseis = 16, diecisiete = 17,
                     dieciocho = 18, diecinueve = 19, veinte = 20,
                     veintiun = 21, veintiuno = 21, veintiuna = 21,
                     veintidos = 22, veintitres = 23, veinticuatro = 24,
                     veinticinco = 25, veintiseis = 26, veintisiete = 27,
                     veintiocho = 28, veintinueve = 29, treinta = 30,
                     cuarenta = 40, cincuenta = 50, sesenta = 60, cien = 100)

# Un número: con dígitos o con letra. Los dígitos aceptan comas de miles
# ("1,200"): ([0-9]+ = uno o más dígitos; (,[0-9]{3})* = grupos de ",000").
# Atrapa: "12", "1,200", "tres". No atrapa la coma de "2024, en fosas".
patron_numero <- paste0("\\b([0-9]+(,[0-9]{3})*|", paste(names(numeros_palabra), collapse = "|"), ")")

# Palabras de cifras acumuladas o nacionales: una oración con ellas no da el
# número del hallazgo. Atrapa: "suman", "en lo que va", "acumulado", "a la
# fecha", "desde 2023", "entre 2023 y 2024", "se han localizado", "en el pais",
# "a nivel nacional", "sexenio". No atrapa: "localizaron tres fosas en el predio".
palabras_acumulado <- paste0(
  "\\b(suman|en lo que va|acumulad\\w*|a la fecha|desde (el )?(19|20)[0-9]{2}|",
  "entre (19|20)[0-9]{2} y|se han (localizado|hallado|encontrado)|",
  "en (el|un|todo el) pais|a nivel nacional|sexenio)\\b")

# Tope de credibilidad: en la base verificada el hallazgo más grande tiene 44
# fosas y 60 cuerpos. Un número mayor a estos topes casi siempre es una cifra
# nacional o acumulada que se coló, así que se deja vacío (no reportado).
max_fosas   <- 150
max_cuerpos <- 300

# Vocales con acento -> sin acento (igual que en 02, para comparar nombres).
acentos <- c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u", "ü" = "u")

# ---- Funciones ----
# Recibe: el texto_min de una nota.
# Regresa: solo sus oraciones con un verbo de hallazgo. Se corta el texto en
#          cada punto, signo de cierre o interrogación seguido de un espacio.
oraciones_hallazgo <- function(texto) {
  oraciones <- str_split(texto, "[.!?] ")[[1]]
  oraciones[str_detect(oraciones, verbos_hallazgo)]
}

# Recibe: las oraciones de hallazgo de una nota y su fecha de publicación.
# Regresa: la primera fecha creíble que aparece en ellas (no después de la
#          publicación y no más de dias_max antes). Si no hay, NA.
buscar_fecha <- function(oraciones, fecha_pub) {
  m <- str_match(oraciones, patron_fecha)    # columnas: todo, día, mes, " de 2025", año
  m <- m[!is.na(m[, 1]), , drop = FALSE]     # solo oraciones que sí traen fecha
  if (nrow(m) == 0) return(as.Date(NA))
  anio  <- if_else(is.na(m[, 5]), format(fecha_pub, "%Y"), m[, 5])
  fecha <- as.Date(paste(anio, meses[m[, 3]], m[, 2], sep = "-"), format = "%Y-%m-%d")
  # Si no dice el año y queda después de la nota, fue el año anterior
  # ("el 28 de diciembre" en una nota del 3 de enero).
  antes <- is.na(m[, 5]) & !is.na(fecha) & fecha > fecha_pub
  fecha[antes] <- as.Date(paste(as.integer(anio[antes]) - 1, meses[m[antes, 3]],
                                m[antes, 2], sep = "-"), format = "%Y-%m-%d")
  creibles <- fecha[!is.na(fecha) & fecha <= fecha_pub & fecha >= fecha_pub - dias_max]
  if (length(creibles) == 0) return(as.Date(NA))
  creibles[1]
}

# Recibe: las oraciones de hallazgo y el patrón de lo que se cuenta, por
#         ejemplo "fosas?" o "(cuerpos?|cadaveres|osamentas?)".
# Regresa: el primer número escrito justo antes (puede haber una palabra en
#          medio: "tres nuevas fosas"). NA si no hay.
buscar_numero <- function(oraciones, objeto) {
  # Las oraciones con cifras acumuladas ("en lo que va del año suman 200
  # fosas") no hablan de este hallazgo.
  oraciones <- oraciones[!str_detect(oraciones, palabras_acumulado)]
  patron <- paste0(patron_numero, " (\\w+ )?", objeto, "\\b")
  encontrados <- unlist(str_extract_all(oraciones, patron))
  # Fuera "5 mil fosas" o "miles de cuerpos" (cifras nacionales) y los años
  # ("de 2025 las fosas" no son 2025 fosas): 4 dígitos que empiezan con 19 o 20.
  encontrados <- encontrados[!str_detect(encontrados, "\\bmil(es)?\\b|^(19|20)[0-9]{2} ")]
  if (length(encontrados) == 0) return(NA_integer_)
  numero <- str_match(encontrados[1], patron_numero)[, 2]
  if (str_detect(numero, "^[0-9]")) {
    as.integer(str_remove_all(numero, ","))   # "1,200" -> 1200
  } else {
    as.integer(numeros_palabra[numero])       # "tres" -> 3
  }
}

# ---- Leer ----
# id como texto y cve como texto (con ceros a la izquierda).
notas <- read_csv(archivo_notas,
                  col_types = cols(.default = col_character(), fecha = col_date()))
municipios <- read_csv(archivo_municipios,
                       col_types = cols(cve_ent = col_character(), cve_mun = col_character()))

# Nombre oficial de cada estado, unido después por clave.
nombres_estados <- municipios %>% distinct(cve_ent, estado = nom_ent)

# Control: todas las claves de los alias deben existir en el catálogo.
if (!all(alias_municipios$cve_mun %in% municipios$cve_mun)) {
  stop("Hay un alias con una clave que no está en el catálogo del INEGI.")
}

# ---- Nombres de municipios ----
# Nombres del catálogo escritos como texto_min: minúsculas, sin acentos y sin
# "Heroica" ("Heroica Nogales" se escribe "Nogales" en la prensa).
nombres_mun <- municipios %>%
  transmute(cve_ent, cve_mun, pob_total,
            nombre = str_to_lower(nom_mun) %>%
              str_replace_all(fixed(acentos)) %>%
              str_remove("^heroica (ciudad de )?"),
            estado_min = str_to_lower(nom_ent) %>% str_replace_all(fixed(acentos)))

# Si el municipio se llama igual que su estado (Chihuahua, Durango, Zacatecas,
# Colima...), "chihuahua" casi siempre es el estado. Para esos solo cuenta
# "ciudad de chihuahua" o "municipio de chihuahua".
nombres_mun <- nombres_mun %>%
  mutate(patron = if_else(str_detect(estado_min, paste0("^", nombre, "\\b")),
                          paste0("\\b(ciudad|municipio) de ", nombre, "\\b"),
                          paste0("\\b", nombre, "\\b"))) %>%
  filter(!nombre %in% municipios_ambiguos)

# Se agregan los alias, con su clave de estado (los dos primeros dígitos) y la
# población de su municipio (unida por clave).
alias_completos <- alias_municipios %>%
  transmute(cve_ent = str_sub(cve_mun, 1, 2), cve_mun,
            nombre = alias, patron = paste0("\\b", alias, "\\b")) %>%
  left_join(municipios %>% select(cve_mun, pob_total), by = "cve_mun")

nombres_mun <- bind_rows(
  nombres_mun %>% select(cve_ent, cve_mun, pob_total, nombre, patron),
  alias_completos
)

# ---- Estado ----
# Se cuenta cuántas veces cada nota menciona cada estado (sin los nombres de
# cárteles). lapply() recorre los 32 estados y do.call(rbind, ...) junta todo
# en una tabla larga: una fila por nota y estado.
texto_estados <- str_remove_all(notas$texto_min, patron_carteles)

# Recibe: el número de fila k de la tabla estados.
# Regresa: una tabla con cuántas veces cada nota menciona ese estado.
contar_estado <- function(k) {
  tibble(medio = notas$medio, id = notas$id, cve_ent = estados$cve_ent[k],
         menciones = str_count(texto_estados, estados$patron[k]))
}
menciones_estado <- do.call(rbind, lapply(seq_len(nrow(estados)), contar_estado))

# También cuentan las ciudades grandes (100 mil habitantes o más) cuyo nombre
# existe en un solo estado: una nota de Zeta que dice "Tecate" cinco veces y
# nunca "Baja California" es de Baja California. cross_join() junta cada nota
# con cada ciudad; luego se filtra rápido con fixed() y se cuenta con la regex.
ciudades <- nombres_mun %>%
  filter(pob_total >= 100000) %>%
  group_by(nombre) %>%
  filter(n_distinct(cve_ent) == 1) %>%
  ungroup()

menciones_ciudad <- notas %>%
  transmute(medio, id, texto = texto_estados) %>%
  cross_join(ciudades) %>%
  filter(str_detect(texto, fixed(nombre))) %>%
  mutate(menciones = str_count(texto, patron)) %>%
  select(medio, id, cve_ent, menciones)

# Puntaje = menciones del estado + de sus ciudades + 0.5 si es el estado que
# cubre el medio. El medio solo desempata: si una nota de Zeta (BC) habla 5
# veces de Sinaloa y nada de BC, gana Sinaloa; si no menciona ningún estado,
# gana el del medio (0.5). Empate sin el estado del medio: el de clave menor.
# Las cuentas de X traen el estado que cubren en cve_cobertura (de
# data/raw/x/cuentas_x.csv, por clave); se suman a la tabla de los medios.
cobertura_x <- notas %>%
  filter(fuente == "x", !is.na(cve_cobertura)) %>%
  distinct(medio, cve_cobertura)
cobertura_todas <- bind_rows(cobertura_medios, cobertura_x)

estado_nota <- bind_rows(menciones_estado, menciones_ciudad) %>%
  group_by(medio, id, cve_ent) %>%
  summarise(menciones = sum(menciones), .groups = "drop") %>%
  left_join(cobertura_todas, by = "medio") %>%
  mutate(puntaje = menciones + if_else(cve_ent == cve_cobertura, 0.5, 0, missing = 0)) %>%
  filter(puntaje > 0) %>%
  arrange(medio, id, desc(puntaje), cve_ent) %>%
  group_by(medio, id) %>%
  slice(1) %>%
  ungroup() %>%
  select(medio, id, cve_ent)

notas <- notas %>%
  left_join(estado_nota, by = c("medio", "id")) %>%
  left_join(nombres_estados, by = "cve_ent")

# ---- Municipio ----
# Cada nota se cruza con los municipios de SU estado (unidos por cve_ent).
# Primero un filtro rápido con fixed() (¿aparece el nombre tal cual?) y luego
# la regex con bordes de palabra: "\\bleon\\b" atrapa "en leon" pero no
# "napoleon". Se guarda cuántas veces aparece y en qué posición la primera vez.
municipio_nota <- notas %>%
  filter(!is.na(cve_ent)) %>%
  select(medio, id, cve_ent, texto_min) %>%
  inner_join(nombres_mun, by = "cve_ent", relationship = "many-to-many") %>%
  filter(str_detect(texto_min, fixed(nombre))) %>%
  mutate(menciones = str_count(texto_min, patron),
         posicion  = str_locate(texto_min, patron)[, 1]) %>%
  filter(menciones > 0)

# Gana el más mencionado; si empatan, el que aparece primero. Si un municipio
# salió por nombre y por alias, se suman sus menciones.
municipio_nota <- municipio_nota %>%
  group_by(medio, id, cve_mun) %>%
  summarise(menciones = sum(menciones), posicion = min(posicion), .groups = "drop") %>%
  arrange(medio, id, desc(menciones), posicion) %>%
  group_by(medio, id) %>%
  slice(1) %>%
  ungroup() %>%
  left_join(municipios %>% select(cve_mun, municipio = nom_mun), by = "cve_mun") %>%
  select(medio, id, cve_mun, municipio)

notas <- notas %>% left_join(municipio_nota, by = c("medio", "id"))

# ---- Fecha y cifras ----
# Para cada nota: se toman sus oraciones de hallazgo y en ellas se busca la
# fecha y los números. Un for recorre las notas una por una.
fecha_hallazgo <- rep(as.Date(NA), nrow(notas))
num_fosas      <- rep(NA_integer_, nrow(notas))
num_cuerpos    <- rep(NA_integer_, nrow(notas))
for (i in seq_len(nrow(notas))) {
  oraciones         <- oraciones_hallazgo(notas$texto_min[i])
  fecha_hallazgo[i] <- buscar_fecha(oraciones, notas$fecha[i])
  num_fosas[i]      <- buscar_numero(oraciones, "fosas?")
  num_cuerpos[i]    <- buscar_numero(oraciones, "(cuerpos?|cadaveres|osamentas?)")
}

# Si no hubo fecha en el texto, se usa la de publicación y se anota.
# Las cifras por encima del tope de credibilidad se dejan vacías.
notas <- notas %>%
  mutate(fecha_tipo     = if_else(is.na(fecha_hallazgo), "publicacion", "hallazgo"),
         fecha_hallazgo = if_else(is.na(fecha_hallazgo), fecha, fecha_hallazgo),
         num_fosas      = if_else(num_fosas > max_fosas, NA_integer_, num_fosas),
         num_cuerpos    = if_else(num_cuerpos > max_cuerpos, NA_integer_, num_cuerpos))

# ---- Tipo de sitio y ¿cuenta un hallazgo? ----
# Reglas en orden (case_when usa la primera que se cumpla):
#   campo de exterminio o crematorio: si está en el título o se menciona 2+ veces
#   (una sola mención suele ser contexto, como "como en Teuchitlán");
#   después fosa; después restos u osamentas sueltos; si nada, "otro".
# menciona_hallazgo: el título + primer párrafo (primeros 600 caracteres)
# tienen un verbo de hallazgo y una palabra de sitio.
p_campo  <- "\\b(campos?|centros?) de exterminio\\b"
p_crema  <- "\\bcrematorios?\\b|\\bhornos? clandestinos?\\b"
p_fosa   <- "fosas?\\b"
p_restos <- "\\bosamentas?\\b|\\brestos (humanos|oseos)\\b"

notas <- notas %>%
  mutate(
    titulo_min = str_to_lower(titulo) %>% str_replace_all(fixed(acentos)),
    tipo_sitio = case_when(
      str_detect(titulo_min, p_campo) | str_count(texto_min, p_campo) >= 2 ~ "campo_exterminio",
      str_detect(titulo_min, p_crema) | str_count(texto_min, p_crema) >= 2 ~ "crematorio_clandestino",
      str_detect(texto_min, p_fosa)                                         ~ "fosa_clandestina",
      str_detect(texto_min, p_restos)                                       ~ "restos_superficie",
      TRUE                                                                  ~ "otro"
    ),
    inicio            = str_sub(texto_min, 1, 600),
    menciona_hallazgo = str_detect(inicio, verbos_hallazgo) & str_detect(inicio, palabras_sitio)
  )

# ---- Guardar ----
# Se guardan los datos extraídos y el texto (04 lo necesita para clasificar).
notas_extraidas <- notas %>%
  select(medio, cobertura, id, fecha, link, cve_ent, estado, cve_mun, municipio,
         fecha_hallazgo, fecha_tipo, num_fosas, num_cuerpos, tipo_sitio,
         menciona_hallazgo, titulo, texto, texto_min, fuente, tipo_fuente, cuenta) %>%
  arrange(fecha, medio, id)

write_csv(notas_extraidas, archivo_salida)

# ---- Revisión ----
message("Notas: ", nrow(notas_extraidas))
message("Con estado: ", sum(!is.na(notas_extraidas$cve_ent)),
        " | con municipio: ", sum(!is.na(notas_extraidas$cve_mun)),
        " | con fecha del hallazgo en el texto: ", sum(notas_extraidas$fecha_tipo == "hallazgo"),
        " | con número de fosas: ", sum(!is.na(notas_extraidas$num_fosas)),
        " | con número de cuerpos: ", sum(!is.na(notas_extraidas$num_cuerpos)))
message("Notas que cuentan un hallazgo (menciona_hallazgo): ", sum(notas_extraidas$menciona_hallazgo))

# Lo mismo por fuente (WordPress y X)
notas_extraidas %>%
  group_by(fuente) %>%
  summarise(notas = n(), con_estado = sum(!is.na(cve_ent)), con_municipio = sum(!is.na(cve_mun)),
            cuentan_hallazgo = sum(menciona_hallazgo)) %>%
  print()

# Estados con más notas
notas_extraidas %>% count(estado, sort = TRUE) %>% print(n = 8)

# Tipo de sitio
notas_extraidas %>% count(tipo_sitio, sort = TRUE) %>% print()

# NA por columna. Se esperan NA en cve_mun/municipio (no todas lo dicen) y en
# num_fosas/num_cuerpos (vacío = no reportado, no es cero).
print(colSums(is.na(notas_extraidas)))

# Muestra de 5 notas (sin título, texto ni liga: pueden traer nombres)
set.seed(2026)
notas_extraidas %>%
  slice_sample(n = 5) %>%
  select(medio, fecha, estado, municipio, fecha_hallazgo, num_fosas, num_cuerpos, tipo_sitio) %>%
  print()

# ---- Validación contra la base de reportajes ----
# Notas que también están en la base (mismo link, sin "https://www." ni "/"
# final). Se compara lo extraído con lo capturado a mano.
quitar_inicio <- function(u) str_remove(str_remove(u, "^https?://(www\\.)?"), "/$")

base <- read_csv(archivo_base, col_types = cols(cve_ent = col_character()))
comparar <- notas_extraidas %>%
  mutate(liga = quitar_inicio(link)) %>%
  inner_join(base %>% mutate(liga = quitar_inicio(url)) %>%
               select(liga, cve_ent_b = cve_ent, municipio_b = municipio,
                      fecha_b = fecha_hallazgo, fosas_b = num_fosas,
                      cuerpos_b = num_cuerpos, tipo_b = tipo_sitio),
             by = "liga")

# Para comparar municipios se quitan acentos y mayúsculas de los dos lados.
sin_acentos <- function(x) str_replace_all(str_to_lower(x), fixed(acentos))
comparar %>%
  summarise(
    notas_en_base    = n(),
    estado_igual     = sum(cve_ent == cve_ent_b, na.rm = TRUE),
    municipio_igual  = sum(sin_acentos(municipio) == sin_acentos(municipio_b), na.rm = TRUE),
    fecha_3_dias     = sum(abs(as.numeric(fecha_hallazgo - fecha_b)) <= 3, na.rm = TRUE),
    fosas_igual      = sum(num_fosas == fosas_b | (is.na(num_fosas) & is.na(fosas_b)), na.rm = TRUE),
    cuerpos_igual    = sum(num_cuerpos == cuerpos_b | (is.na(num_cuerpos) & is.na(cuerpos_b)), na.rm = TRUE),
    tipo_sitio_igual = sum(tipo_sitio == tipo_b),
    cuenta_hallazgo  = sum(menciona_hallazgo)
  ) %>%
  print(width = Inf)
