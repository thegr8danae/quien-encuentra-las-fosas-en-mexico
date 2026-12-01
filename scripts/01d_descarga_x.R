# 01d_descarga_x.R
# Baja posts de X (antes Twitter) de una LISTA CERRADA de cuentas: medios,
# instituciones (fiscalías, comisiones de búsqueda y de derechos humanos) y
# organizaciones o periodistas del ámbito. Usa twitterapi.io, un PROVEEDOR
# EXTERNO (no es la API oficial de X), por petición del profesor. Mismo patrón
# que 01b: se pide con una URL y regresa un JSON.
#
# Para qué: detectar hallazgos más rápido y con fecha exacta, y cubrir los
# estados donde los siete medios de 01b casi no llegan.
#
# Entrada: data/raw/x/cuentas_x.csv (lista editable: cuenta, nombre, tipo,
#          estado de cobertura y su clave, prioridad)
# Salida:  data/raw/notas/notas_x_<inicio>_a_<fin>.csv, con las mismas columnas
#          que 01b más fuente, cuenta, tipo_fuente, cve_cobertura y fecha_hora.
#          02_limpieza.R la junta con las notas de WordPress.
#          data/raw/x/bitacora_descargas.csv: una fila por corrida con llamadas,
#          posts leídos y costo (se agrega al final, no se borra nada).
#
# Llave: TWITTERAPI_IO_KEY en el .Renviron del proyecto, nunca en el código.
#        Se manda en el encabezado X-API-Key (no hay OAuth ni bearer token).
# Costo: USD 0.15 por cada 1,000 posts (15 créditos por post; USD 1 = 100,000
#        créditos) y un mínimo de 15 créditos por llamada. max_posts detiene
#        la descarga al llegar a ese número.
#
# Privacidad (los posts pueden traer fichas, nombres y ubicaciones):
#   - No se guardan fotos, videos, ligas externas ni @menciones.
#   - Los posts que son fichas de búsqueda se descartan completos.
#   - Los nombres de personas se cambian por "[nombre]" antes de guardar:
#     primero con pistas de texto ("identificado como ...") y después con
#     udpipe (nombres propios que no son lugares ni instituciones).
#
# Variables de entorno (para el piloto y para 00_actualizar_mes.R):
#   FECHA_INICIO, FECHA_FIN  periodo (por defecto, de 2024-01-01 a hoy)
#   X_MAX_POSTS              tope de posts de la corrida
#   X_PRIORIDADES            prioridades a bajar, en orden: "alta,media,baja"
#   X_CUENTAS                (opcional) solo estas cuentas: "cuenta1,cuenta2"
#
# Estado: LISTO.

library(httr)
library(jsonlite)
library(dplyr)
library(readr)
library(stringr)
library(udpipe)
library(here)

# ---- Parámetros ----
fecha_inicio <- Sys.getenv("FECHA_INICIO", "2024-01-01")
fecha_fin    <- Sys.getenv("FECHA_FIN", as.character(Sys.Date()))
max_posts    <- as.integer(Sys.getenv("X_MAX_POSTS", "2000"))
prioridades  <- str_split(Sys.getenv("X_PRIORIDADES", "alta,media,baja"), ",")[[1]]
solo_cuentas <- Sys.getenv("X_CUENTAS", "")

archivo_cuentas  <- here("data", "raw", "x", "cuentas_x.csv")
archivo_bitacora <- here("data", "raw", "x", "bitacora_descargas.csv")
dir_salida       <- here("data", "raw", "notas")
dir_udpipe       <- here("data", "raw", "udpipe")
archivo_inegi    <- here("data", "raw", "inegi", "municipios_inegi.csv")

url_api <- "https://api.twitterapi.io/twitter/tweet/advanced_search"
llave   <- Sys.getenv("TWITTERAPI_IO_KEY")

# Búsqueda: estos términos, en español, sin respuestas a otros posts.
terminos <- c('"fosa clandestina"', '"fosas clandestinas"', '"restos humanos"',
              '"crematorio clandestino"', '"hallazgo de cuerpos"', '"punto de inhumación"')
filtros  <- "lang:es -filter:replies"
largo_maximo <- 512          # la API rechaza consultas más largas

creditos_por_post   <- 15
creditos_minimos    <- 15
creditos_por_dolar  <- 100000

# Posts que son fichas de búsqueda: se descartan completos (texto en
# minúsculas y sin acentos). Atrapa "FICHA DE BÚSQUEDA", "#SeBusca",
# "ayúdanos a localizar". No atrapa "búsqueda en campo" ni "#HastaEncontrarles".
patron_ficha <- "ficha de busqueda|#sebusca|\\bse busca a\\b|ayudanos a (localizar|encontrar)|alerta amber|protocolo alba"

# Pistas de que sigue un nombre. Se escriben con su mayúscula opcional
# ([Dd]) porque las palabras del nombre sí deben empezar con mayúscula.
pistas_nombre  <- "([Dd]e nombre|[Ii]dentificad[oa]s? como|[Rr]espond[eií]a? al nombre de|[Ll]levaba por nombre|[Ss]e llamaba)"
# Una palabra de nombre: mayúscula y luego minúsculas. Atrapa "Juan", "Pérez";
# no atrapa "de", "FGR" ni "23".
palabra_nombre <- "[A-ZÁÉÍÓÚÑ][a-záéíóúñ]+"

# Nombres de pila comunes. Muchos apellidos también son municipios (García,
# López, Juárez, Hidalgo...), así que "José García" pasaría como lugar. Una
# secuencia que empieza con uno de estos nombres y no es el nombre completo de
# un lugar del INEGI se cambia por "[nombre]". "Miguel Hidalgo" (alcaldía) y
# "José María Morelos" (municipio) se respetan.
nombres_pila <- c("Juan", "José", "Jose", "María", "Maria", "Luis", "Carlos", "Jorge", "Miguel",
                  "Pedro", "Francisco", "Antonio", "Manuel", "Jesús", "Javier", "Alejandro",
                  "Fernando", "Ricardo", "Roberto", "Eduardo", "Daniel", "David", "Alberto",
                  "Sergio", "Raúl", "Arturo", "Héctor", "Óscar", "Mario", "Martín", "Ana", "Rosa",
                  "Guadalupe", "Patricia", "Laura", "Teresa", "Leticia", "Claudia", "Gabriela",
                  "Verónica", "Silvia", "Martha", "Elena", "Adriana", "Alejandra", "Karla", "Diana",
                  "Alma", "Ceci", "Cecilia", "Delia", "Lucía", "Andrés", "Ángel", "Gustavo",
                  "Enrique", "Pablo", "Rafael", "Ignacio", "Salvador", "Vicente")

# Palabras que udpipe puede marcar como nombre propio pero que se dejan:
# instituciones, colectivos y términos del tema. Los lugares (estados y
# municipios) se agregan del catálogo del INEGI más abajo.
palabras_permitidas <- c(
  "fiscalía", "fiscalia", "fiscal", "general", "estado", "república", "comisión",
  "nacional", "estatal", "local", "búsqueda", "busqueda", "personas", "guardia",
  "ejército", "marina", "defensa", "sedena", "semar", "fgr", "fge", "cnb", "cndh",
  "cedh", "semefo", "servicio", "médico", "forense", "gobierno", "secretaría",
  "seguridad", "pública", "ministerio", "público", "policía", "investigación",
  "municipal", "colectivo", "colectivos", "madres", "buscadoras", "buscadores",
  "guerreros", "guerreras", "rastreadoras", "familias", "unidas", "méxico",
  "mexicana", "mexicano", "cártel", "cjng", "x", "twitter", "rancho", "predio",
  "panteón", "ciudad", "centro", "norte", "sur", "oriente", "poniente",
  # meses y días: 03 los necesita para la fecha ("19 de Octubre")
  "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
  "septiembre", "octubre", "noviembre", "diciembre",
  "lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo")

# ---- Funciones ----
# Recibe: la consulta y el cursor de la página ("" en la primera).
# Regresa: la respuesta como lista (tweets, has_next_page, next_cursor), o NULL.
# Si hay error 429 (demasiadas llamadas) o 5xx (falla del servidor) espera
# 2, 4, 8, 16 y 32 segundos antes de reintentar. Si la consulta, la llave o
# los créditos fallan (400, 401, 402, 403, 404) regresa list(error = código):
# reintentar no sirve, y la descarga se detiene guardando lo que ya bajó.
pedir_pagina <- function(consulta, cursor) {
  for (intento in 1:5) {
    r <- tryCatch(GET(url_api, add_headers(`X-API-Key` = llave),
                      query = list(query = consulta, queryType = "Latest", cursor = cursor),
                      timeout(60)),
                  error = function(e) NULL)
    codigo <- if (is.null(r)) 0 else status_code(r)
    if (codigo == 200) return(fromJSON(content(r, as = "text", encoding = "UTF-8")))
    if (codigo %in% c(400, 401, 402, 403, 404)) {
      message("  twitterapi.io respondió HTTP ", codigo, ": ", content(r, as = "text", encoding = "UTF-8"))
      return(list(error = codigo))
    }
    message("  HTTP ", codigo, "; se reintenta en ", 2^intento, " segundos")
    Sys.sleep(2^intento)
  }
  NULL
}

# Recibe: la respuesta de una página. Regresa: una tabla con un post por fila.
# El id se guarda como texto: tiene 19 dígitos y como número perdería los últimos.
parsear <- function(x) {
  t <- x$tweets
  if (length(t) == 0 || nrow(t) == 0) return(NULL)
  tibble(id = as.character(t$id), creado = t$createdAt,
         cuenta = t$author$userName, link = t$url, texto = t$text)
}

# Recibe: las cuentas de un nivel de prioridad y cuántos caracteres quedan
# libres en la consulta. Regresa: los bloques "from:a OR from:b OR ...", cada
# uno de un largo que cabe en la consulta.
armar_bloques <- function(cuentas, largo_libre) {
  bloques <- c()
  actual  <- ""
  for (cta in cuentas) {
    pieza  <- paste0("from:", cta)
    prueba <- if (actual == "") pieza else paste(actual, "OR", pieza)
    if (nchar(prueba) > largo_libre && actual != "") {
      bloques <- c(bloques, actual)
      actual  <- pieza
    } else {
      actual <- prueba
    }
  }
  c(bloques, actual)
}

# Recibe: un bloque de cuentas y el inicio y fin de la ventana (Unix).
# Regresa: la consulta completa.
armar_consulta <- function(bloque, desde, hasta) {
  paste0("(", paste(terminos, collapse = " OR "), ") ", filtros,
         " (", bloque, ") since_time:", desde, " until_time:", hasta)
}

# Recibe: fechas. Regresa: la medianoche de la Ciudad de México (UTC-6, sin
# horario de verano desde 2022) en segundos Unix. 2024-01-01 -> 1704088800.
a_unix <- function(fecha) {
  as.integer(as.POSIXct(paste(fecha, "06:00:00"), tz = "UTC"))
}

# Recibe: textos de posts. Regresa: los mismos sin ligas, sin @menciones y
# sin los nombres que siguen a una pista ("identificado como Juan Pérez, de
# 23 años" -> "identificado como [nombre], de 23 años").
limpiar_post <- function(x) {
  x <- str_remove_all(x, "https?://\\S+")              # ligas
  x <- str_replace_all(x, "@\\w+", "[cuenta]")          # @menciones
  # Hashtags: se quita "#" y se separan las palabras pegadas, para que 03
  # encuentre el lugar: "#CiudadJuárez" -> "Ciudad Juárez". La regex busca una
  # minúscula seguida de una mayúscula ("dJ") y pone un espacio en medio.
  x <- str_replace_all(x, "#(\\w+)", "\\1")
  x <- str_replace_all(x, "([a-záéíóúñ])([A-ZÁÉÍÓÚÑ])", "\\1 \\2")
  patron <- paste0(pistas_nombre, "\\s+", palabra_nombre,
                   "(\\s+(de |del |de la )?", palabra_nombre, "){0,4}")
  x <- str_replace_all(x, patron, "\\1 [nombre]")
  # Iniciales como "J.A.M.R." o "J. P. L.": dos a cinco letras con punto
  x <- str_replace_all(x, "\\b([A-ZÑ]\\. ?){2,5}", "[iniciales] ")
  str_squish(x)
}

# Recibe: textos, el modelo de udpipe, las palabras permitidas (minúsculas) y
# las que pueden ir justo antes de "[nombre]" sin ser parte de un nombre.
# Regresa: los textos con los nombres propios (PROPN) que no son lugares ni
# instituciones cambiados por "[nombre]". Si después de "[nombre]" siguen
# más palabras con mayúscula ("[nombre] Juárez"), también se quitan.
# Al inicio de una oración udpipe a veces marca como nombre propio una palabra
# común ("Hallan"); si esa palabra sale en otros posts como palabra común
# (verbo, sustantivo...), no se toca.
quitar_nombres <- function(textos, modelo, permitidas, conservar) {
  anotado <- as.data.frame(udpipe_annotate(modelo, x = textos, doc_id = seq_along(textos),
                                           parser = "none"))
  comunes <- unique(str_to_lower(anotado$token[anotado$upos != "PROPN"]))
  quitar <- anotado %>%
    filter(upos == "PROPN", str_length(token) > 1,
           !str_to_lower(token) %in% c(permitidas, comunes)) %>%
    distinct(doc_id, token)
  for (k in seq_len(nrow(quitar))) {
    i <- as.integer(quitar$doc_id[k])
    textos[i] <- str_replace_all(textos[i], paste0("\\b", str_escape(quitar$token[k]), "\\b"), "[nombre]")
  }
  textos <- str_replace_all(textos, paste0("\\[nombre\\](\\s+", palabra_nombre, ")+"), "[nombre]")
  # Nombres de pila que también son parte de un lugar ("Juan" de San Juan,
  # "María") se quedaban: "el presidente municipal, Juan [nombre]". Si una
  # palabra con mayúscula va pegada antes de "[nombre]" y no es palabra común,
  # institución, estado ni artículo, también se cambia. Se repite 3 veces
  # para nombres dobles: "José Luis [nombre]" -> "José [nombre]" -> "[nombre]".
  # (?=\\s+\\[nombre\\]) = "seguida de espacio y [nombre]", sin tomarlo.
  for (vuelta in 1:3) {
    pegadas <- unique(unlist(str_extract_all(textos, paste0("\\b", palabra_nombre, "(?=\\s+\\[nombre\\])"))))
    pegadas <- pegadas[!str_to_lower(pegadas) %in% c(conservar, comunes)]
    for (w in pegadas) {
      textos <- str_replace_all(textos, paste0("\\b", w, "\\s+\\[nombre\\]"), "[nombre]")
    }
  }
  str_replace_all(textos, "(\\[nombre\\]\\s*)+", "[nombre] ") %>% str_squish()
}

# Recibe: textos y los nombres completos de estados y municipios del INEGI.
# Regresa: los textos con cada "Nombre Apellido" que empieza con un nombre de
# pila (nombres_pila) cambiado por "[nombre]", salvo que sea parte del nombre
# de un lugar. "José García" -> "[nombre]"; "José María Morelos" se queda.
quitar_nombre_completo <- function(textos, lugares_completos) {
  patron <- paste0("\\b(", paste(nombres_pila, collapse = "|"), ")(\\s+(de |del |de la )?",
                   palabra_nombre, ")+")
  encontradas <- unique(unlist(str_extract_all(textos, patron)))
  for (s in encontradas) {
    es_lugar <- any(str_detect(lugares_completos, stringr::fixed(s)))
    if (!es_lugar) textos <- str_replace_all(textos, stringr::fixed(s), "[nombre]")
  }
  textos
}

# ---- Cuentas ----
if (llave == "") stop("Falta TWITTERAPI_IO_KEY en .Renviron (ver README).")

cuentas <- read_csv(archivo_cuentas, col_types = cols(.default = col_character())) %>%
  filter(prioridad %in% prioridades)
if (solo_cuentas != "") {
  cuentas <- cuentas %>% filter(cuenta %in% str_split(solo_cuentas, ",")[[1]])
}
message("Cuentas a buscar: ", nrow(cuentas), " | del ", fecha_inicio, " al ", fecha_fin,
        " | tope: ", max_posts, " posts")

# ---- Bloques y ventanas ----
# Cuánto mide la consulta sin las cuentas (los Unix siempre tienen 10 dígitos)
largo_fijo  <- nchar(armar_consulta("", a_unix(fecha_inicio), a_unix(fecha_fin)))
largo_libre <- largo_maximo - largo_fijo

# Los bloques se arman por prioridad (alta primero): si se llega a max_posts,
# lo que queda sin bajar es lo de menor prioridad.
bloques <- c()
for (p in prioridades) {
  ctas <- cuentas$cuenta[cuentas$prioridad == p]
  if (length(ctas) > 0) bloques <- c(bloques, armar_bloques(ctas, largo_libre))
}

# Ventanas de un mes (la API pierde resultados en periodos largos).
inicio <- as.Date(fecha_inicio)
fin    <- as.Date(fecha_fin) + 1          # until_time no incluye ese día
cortes <- seq(as.Date(format(inicio, "%Y-%m-01")), fin, by = "month")
cortes <- sort(unique(c(inicio, cortes[cortes > inicio & cortes < fin], fin)))
ventanas <- tibble(desde = a_unix(head(cortes, -1)), hasta = a_unix(tail(cortes, -1)))
message("Bloques de cuentas: ", length(bloques), " | ventanas de un mes: ", nrow(ventanas))

# ---- Descarga ----
# Un for recorre bloques y meses; un while recorre las páginas de cada
# consulta mientras haya más (has_next_page) y no se llegue al tope.
resultados <- list()
posts_leidos <- 0
llamadas <- 0
creditos <- 0
detener <- FALSE          # TRUE si la API rechaza la llave o no hay créditos
for (b in bloques) {
  for (v in seq_len(nrow(ventanas))) {
    if (posts_leidos >= max_posts || detener) break
    consulta <- armar_consulta(b, ventanas$desde[v], ventanas$hasta[v])
    if (nchar(consulta) > largo_maximo) stop("Consulta de más de 512 caracteres")
    cursor  <- ""
    hay_mas <- TRUE
    while (hay_mas && posts_leidos < max_posts) {
      x <- pedir_pagina(consulta, cursor)
      llamadas <- llamadas + 1
      if (is.null(x)) break
      if (!is.null(x$error)) {
        detener <- TRUE
        break
      }
      p <- parsear(x)
      n <- if (is.null(p)) 0 else nrow(p)
      creditos <- creditos + max(creditos_minimos, creditos_por_post * n)
      if (n > 0) {
        resultados[[length(resultados) + 1]] <- p
        posts_leidos <- posts_leidos + n
      }
      hay_mas <- isTRUE(x$has_next_page) && n > 0
      cursor  <- x$next_cursor
    }
  }
}
message("Llamadas: ", llamadas, " | posts leídos: ", posts_leidos,
        " | costo aprox.: USD ", round(creditos / creditos_por_dolar, 4))
if (detener) message("OJO: la descarga se detuvo antes de terminar (ver el error de arriba). ",
                     "Se guarda lo que se alcanzó a bajar.")

# ---- Fecha exacta ----
# createdAt viene como "Thu Jan 30 03:20:15 +0000 2025" (hora UTC). Se separa
# con una regex: \\w{3} = tres letras (día y mes), \\d{2} = dos dígitos.
# Los meses vienen en inglés; se traducen con un vector y no con el idioma
# de la computadora (en español "Jan" no se reconoce).
meses_ingles <- c(Jan = "01", Feb = "02", Mar = "03", Apr = "04", May = "05", Jun = "06",
                  Jul = "07", Aug = "08", Sep = "09", Oct = "10", Nov = "11", Dec = "12")
posts <- bind_rows(resultados)
if (nrow(posts) == 0) {
  posts <- tibble(id = character(), creado = character(), cuenta = character(),
                  link = character(), texto = character())
}
partes <- str_match(posts$creado, "^\\w{3} (\\w{3}) (\\d{2}) (\\d{2}:\\d{2}:\\d{2}) \\+0000 (\\d{4})$")
utc <- as.POSIXct(paste0(partes[, 5], "-", meses_ingles[partes[, 2]], "-", partes[, 3], " ",
                         partes[, 4]), tz = "UTC")
posts <- posts %>%
  mutate(fecha_hora = format(utc, tz = "America/Mexico_City"),
         fecha      = as.Date(substr(fecha_hora, 1, 10))) %>%
  distinct(id, .keep_all = TRUE)        # un post puede salir en dos ventanas

# ---- Privacidad ----
# 1. Se quitan retuits y fichas de búsqueda.
acentos <- c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u", "ü" = "u")
posts <- posts %>%
  mutate(texto_min = str_to_lower(texto) %>% str_replace_all(fixed(acentos)),
         es_ficha  = str_detect(texto_min, patron_ficha),
         es_rt     = str_detect(texto, "^RT @"))
n_fichas <- sum(posts$es_ficha)
posts <- posts %>% filter(!es_ficha, !es_rt)

# 2. Pistas de nombre, ligas y @menciones.
posts <- posts %>% mutate(texto = limpiar_post(texto))

# 3. Nombres propios con udpipe (el mismo modelo que usa 08).
dir.create(dir_udpipe, showWarnings = FALSE)
archivo_modelo <- list.files(dir_udpipe, pattern = "spanish.*\\.udpipe$", full.names = TRUE)
if (length(archivo_modelo) == 0) {
  archivo_modelo <- udpipe_download_model(language = "spanish", model_dir = dir_udpipe)$file_model
}
modelo_ud <- udpipe_load_model(archivo_modelo[1])
lugares <- read_csv(archivo_inegi, col_types = cols(.default = col_character())) %>%
  select(nom_ent, nom_mun)
lugares_completos <- unique(c(lugares$nom_ent, lugares$nom_mun))
# Palabras que pueden ir antes de "[nombre]" sin ser nombre: las permitidas,
# los nombres de los estados y artículos o preposiciones ("la [nombre]").
# Se quitan "luis" (San Luis Potosí) e "ignacio" (Veracruz de Ignacio de la
# Llave), que también son nombres de pila.
conservar <- c(palabras_permitidas,
               setdiff(unique(str_to_lower(unlist(str_split(lugares$nom_ent, "\\s+")))),
                       c("luis", "ignacio")),
               "el", "la", "los", "las", "en", "de", "del", "por", "con", "y", "a", "al", "para")
lugares <- unique(str_to_lower(unlist(str_split(c(lugares$nom_ent, lugares$nom_mun), "\\s+"))))
permitidas <- c(palabras_permitidas, lugares)
if (nrow(posts) > 0) {
  antes <- str_count(posts$texto, "\\[nombre\\]")
  posts$texto <- quitar_nombres(posts$texto, modelo_ud, permitidas, conservar)
  posts$texto <- quitar_nombre_completo(posts$texto, lugares_completos)
  n_nombres <- sum(str_count(posts$texto, "\\[nombre\\]") - antes)
} else {
  n_nombres <- 0
}

# ---- Formato de 01b ----
# Mismas columnas que las notas de WordPress. El post completo va en "titulo"
# (es corto, como un encabezado) y extracto y contenido quedan vacíos.
# La cuenta se une sin importar mayúsculas ("milenio" = "Milenio").
notas_x <- posts %>%
  mutate(cuenta_min = str_to_lower(cuenta)) %>%
  left_join(cuentas %>% transmute(cuenta_min = str_to_lower(cuenta), tipo, estado_cobertura,
                                  cve_cobertura),
            by = "cuenta_min") %>%
  transmute(medio = paste0("X @", cuenta), cobertura = estado_cobertura, id, fecha, link,
            titulo = texto, extracto_html = "", contenido_html = "", terminos = "x",
            fuente = "x", cuenta, tipo_fuente = tipo, cve_cobertura, fecha_hora) %>%
  arrange(fecha, medio, id)

# ---- Guardar ----
archivo <- file.path(dir_salida, paste0("notas_x_", fecha_inicio, "_a_", fecha_fin, ".csv"))
write_csv(notas_x, archivo)

bitacora <- tibble(fecha_corrida = as.character(Sys.time()), inicio = fecha_inicio, fin = fecha_fin,
                   cuentas = nrow(cuentas), llamadas = llamadas, posts_leidos = posts_leidos,
                   posts_guardados = nrow(notas_x), creditos = creditos,
                   usd = round(creditos / creditos_por_dolar, 4))
write_csv(bitacora, archivo_bitacora, append = file.exists(archivo_bitacora))

# ---- Revisión ----
message("\nPosts guardados: ", nrow(notas_x), " en ", archivo)
message("Fichas de búsqueda descartadas: ", n_fichas, " | nombres cambiados por [nombre]: ", n_nombres)
notas_x %>% count(tipo_fuente, cobertura, sort = TRUE) %>% print(n = Inf)
notas_x %>% count(cuenta, sort = TRUE) %>% print(n = 15)
print(colSums(is.na(notas_x)))
# Muestra de 5 posts sin texto ni liga
set.seed(2026)
notas_x %>% slice_sample(n = min(5, nrow(notas_x))) %>%
  transmute(medio, fecha, fecha_hora, tipo_fuente, cobertura,
            n_palabras = str_count(titulo, "\\S+")) %>%
  print()
