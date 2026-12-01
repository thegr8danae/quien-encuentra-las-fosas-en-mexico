# 02_limpieza.R
# Junta todas las notas descargadas y limpia el texto.
#
# Entrada: data/raw/notas/notas_wp_*.csv (salida de 01b, WordPress)
#          data/raw/notas/notas_x_*.csv  (salida de 01d, posts de X ya limpios)
# Salida:  data/processed/notas.csv  (una fila por nota, texto limpio)
#
# X: con INCLUIR_X = "FALSE" (variable de entorno) solo se leen las notas de
# WordPress y todo sale igual que sin X. Cada nota lleva fuente
# ("wordpress" o "x") y tipo_fuente ("medio", "institucional" o "ambito").
#
# Pasos:
#   1. Leer y unir todos los archivos de data/raw/notas/.
#   2. Quitar duplicados por medio + id.
#   3. Quitar del HTML los bloques que no son la nota: código, publicaciones
#      de redes sociales y titulares de otras notas ("Lee también", "Más notas
#      sobre..."). Después quitar las etiquetas, las direcciones web y las
#      entidades (&amp; &#8220; etc.), y los espacios sobrantes con str_squish().
#   4. Crear texto = titulo + extracto + contenido, y texto_min = minúsculas
#      sin acentos (para regex).
#   5. Filtro de relevancia: quedarse con notas que mencionen fosa, restos
#      humanos, osamenta, crematorio o exterminio en el texto de la nota (no
#      solo en los titulares de otras notas que el sitio pega en la página).
#
# Ética: el texto de una nota puede traer nombres de víctimas. Por eso
# data/processed/notas.csv no se sube a GitHub (.gitignore) y la revisión del
# final no muestra título, texto ni liga.
#
# Estado: LISTO.

library(readr)
library(dplyr)
library(stringr)
library(here)

# ---- Parámetros ----
# Carpeta de donde se leen las notas y archivo donde se guarda el resultado.
dir_notas      <- here("data", "raw", "notas")
archivo_salida <- here("data", "processed", "notas.csv")

# ¿Se juntan los posts de X (01d)? Sys.getenv() lee la variable de entorno;
# si no existe, se usa "TRUE".
incluir_x <- Sys.getenv("INCLUIR_X", "TRUE") == "TRUE"

# Columnas de los archivos de data/raw/notas/, en este orden. Las de WordPress
# no traen las cinco últimas: se agregan al leer.
columnas <- c("medio", "cobertura", "id", "fecha", "link", "titulo", "extracto_html",
              "contenido_html", "terminos", "fuente", "cuenta", "tipo_fuente",
              "cve_cobertura", "fecha_hora")

# Bloques de HTML que NO son el texto de la nota. Se quitan completos (las
# etiquetas y lo que hay adentro) antes de quitar las demás etiquetas.
#   dotall = TRUE      -> el punto "." también cruza saltos de línea
#   ignore_case = TRUE -> no importa si viene en mayúsculas o minúsculas
#   .*?                -> "lo menos posible": se detiene en el PRIMER cierre
bloques_a_quitar <- list(
  # Código de la página (JavaScript y estilos).
  # Atrapa:    <script async src="...">window.x = 1;</script>
  # No atrapa: <p>texto normal de la nota</p>
  codigo = regex("<(script|style).*?</(script|style)>",
                 dotall = TRUE, ignore_case = TRUE),

  # Publicaciones de redes sociales incrustadas (tuits, Instagram, TikTok,
  # Facebook). Suelen ser fichas de búsqueda con nombres: no se guardan.
  # Atrapa:    <blockquote class="twitter-tweet">...</blockquote>
  # No atrapa: <blockquote class="wp-block-quote"> (una cita dentro de la nota)
  redes = regex('<blockquote class="(twitter-tweet|instagram-media|tiktok-embed|fb-xfbml-parse-ignore).*?</blockquote>',
                dotall = TRUE),

  # Tarjeta con el titular de otra nota del mismo medio (Zeta, Pie de Página).
  # Atrapa:    <blockquote class="wp-embedded-content"><a>Titular</a></blockquote>
  # No atrapa: <blockquote class="td_pull_quote"> (una cita dentro de la nota)
  otra_nota = regex('<blockquote class="wp-embedded-content.*?</blockquote>',
                    dotall = TRUE),

  # Párrafo que EMPIEZA con "Lee también" o "Leer también" (aunque venga en
  # negritas), desde <p> hasta su cierre </p>.
  # Atrapa:    <p><strong>Lee también: <a href="...">Titular</a></strong></p>
  # No atrapa: <p>Su madre lee también los boletines...</p> (no empieza así)
  lee_tambien = regex("<p[^>]*>(<[^>]+>)*le(e|er) tambi(e|é)n.*?</p>",
                      dotall = TRUE, ignore_case = TRUE),

  # Revista Espejo cierra sus notas con un encabezado "Más notas sobre..." o
  # "Más información sobre..." y una lista de titulares. Se corta desde ese
  # encabezado hasta el final ($), porque después ya no sigue la nota.
  # Atrapa:    <h2><strong>MÁS INFORMACIÓN SOBRE SEGURIDAD:</strong></h2><ul>...
  # No atrapa: <p>...esperaba más información de la FGR</p> (no es encabezado <h>)
  mas_notas = regex("<h[1-6][^>]*>(<[^>]+>)*m(a|á)s (notas|informaci(o|ó)n) (sobre|de).*$",
                    dotall = TRUE, ignore_case = TRUE),

  # "Contenidos relacionados" de La Voz de Michoacán: se quita cada titular.
  # Aquí no se corta hasta el final porque a veces la nota sigue después.
  # Atrapa:    <div class="crp-list-item-title"><a href="...">Titular</a></div>
  # No atrapa: <div class="crp-list-item-image"> (la foto, no trae texto)
  crp = regex('<div class="crp-list-item-title.*?</div>', dotall = TRUE)
)

# Entidades HTML: así escribe el HTML algunos caracteres. Son las 21 que
# aparecen en las notas. Son texto literal, por eso se usan con fixed().
# "&amp;" va primero para que "&amp;nbsp;" pase a "&nbsp;" y luego a " ".
entidades_html <- c(
  "&amp;"    = "&",
  "&#038;"   = "&",
  "&nbsp;"   = " ",
  "&quot;"   = "\"",
  "&#8220;"  = "“",
  "&#8221;"  = "”",
  "&#8216;"  = "‘",
  "&#8217;"  = "’",
  "&#039;"   = "'",
  "&#39;"    = "'",
  "&#8242;"  = "'",
  "&#8243;"  = "\"",
  "&hellip;" = "…",
  "&#8230;"  = "…",
  "&#8211;"  = "–",
  "&#8212;"  = "—",
  "&mdash;"  = "—",
  "&#215;"   = "×",
  "&oacute;" = "ó",
  "&lt;"     = "<",
  "&gt;"     = ">"
)

# Vocales con acento y su versión sin acento (para texto_min). La ñ se queda:
# "año" no es lo mismo que "ano".
acentos <- c("á" = "a", "é" = "e", "í" = "i", "ó" = "o", "ú" = "u", "ü" = "u")

# Términos que hacen relevante una nota. Se buscan en texto_min (sin acentos).
#   "fosas?\\b" -> "fosa" con o sin "s", y luego fin de palabra (\\b).
#                  Atrapa: fosa, fosas, narcofosas, megafosa.
#                  No atrapa: glifosato (después de "fosa" sigue una letra).
#   "osamenta" también atrapa "osamentas"; "crematorio", "crematorios".
terminos_relevancia <- c("fosas?\\b", "restos humanos", "osamenta",
                         "crematorio", "exterminio")

# Solo para posts de X (la búsqueda de 01d también los incluye). No se aplican
# a WordPress para que sus resultados no cambien (agregarían 4 notas).
#   "puntos? de inhumacion" atrapa "punto de inhumación" y "puntos de inhumación".
terminos_solo_x <- c("hallazgo de cuerpos", "puntos? de inhumacion")

# ---- Función para limpiar HTML ----
# Recibe: un vector de texto con HTML (títulos, extractos o contenidos).
# Regresa: el mismo vector, solo con el texto de la nota.
limpiar_html <- function(x) {
  # 1. Quitar los bloques que no son la nota (ver bloques_a_quitar)
  for (patron in bloques_a_quitar) {
    x <- str_remove_all(x, patron)
  }
  # 2. Quitar etiquetas: "<", uno o más caracteres que no son ">", y ">".
  #    Atrapa <p>, </strong>, <a href="...">. Se cambian por un espacio para
  #    no pegar palabras ("fosa</p><p>Hallan" no debe quedar "fosaHallan").
  x <- str_replace_all(x, "<[^>]+>", " ")
  # 3. Quitar direcciones web: "http" o "https", "://" y todo hasta un espacio
  #    (\\S = cualquier cosa que no sea espacio). La dirección de una nota
  #    puede traer el nombre de una víctima. No atrapa "www.sitio.org".
  x <- str_remove_all(x, "https?://\\S+")
  # 4. Traducir entidades (&amp; -> &). Va después del paso 2 para que
  #    "&lt;p&gt;" no se convierta en una etiqueta nueva.
  x <- str_replace_all(x, fixed(entidades_html))
  # 5. Quitar espacios dobles, al inicio y al final
  str_squish(x)
}

# ---- Leer y unir ----
# Recibe: el nombre de un archivo de data/raw/notas/.
# Regresa: sus notas con las mismas columnas (en el mismo orden) y una columna
# "archivo" que dice de dónde salió cada una. Las de WordPress no traen
# fuente, cuenta, tipo_fuente, cve_cobertura ni fecha_hora: se agregan aquí.
# Todas las columnas se leen como texto (y fecha como fecha) para que todos
# los archivos tengan los mismos tipos y rbind() los pueda unir.
leer_notas <- function(archivo) {
  x <- read_csv(file.path(dir_notas, archivo),
                col_types = cols(.default = col_character(), fecha = col_date()))
  if (!"fuente" %in% names(x)) {
    x <- x %>% mutate(fuente = "wordpress", cuenta = NA_character_, tipo_fuente = "medio",
                      cve_cobertura = NA_character_, fecha_hora = NA_character_)
  }
  x %>% select(all_of(columnas)) %>% mutate(archivo = archivo)
}

# Los CSV que dejaron 01b y 01d. "^notas_(wp|x)_.*\\.csv$" = empieza (^) con
# "notas_wp_" o "notas_x_", luego cualquier cosa (.*), y termina ($) en ".csv"
# (el punto se escapa: \\.). Atrapa: notas_wp_2024-01-01_a_2026-11-03.csv y
# notas_x_2026-10-01_a_2026-11-24.csv. No atrapa: .gitkeep
patron_archivos <- if (incluir_x) "^notas_(wp|x)_.*\\.csv$" else "^notas_wp_.*\\.csv$"
archivos <- list.files(dir_notas, pattern = patron_archivos)
if (length(archivos) == 0) {
  stop("No hay notas en data/raw/notas/. Corre primero 01b_descarga_notas.R")
}

# Se lee cada archivo con lapply() y se apilan todos con do.call(rbind, ...)
notas_crudas <- do.call(rbind, lapply(archivos, leer_notas))

# ---- Quitar duplicados ----
# Si 01b corrió varias veces, la misma nota (mismo medio + id) puede venir en
# varios archivos. El nombre del archivo empieza con sus fechas, así que al
# ordenarlo de mayor a menor queda primero el más reciente; distinct() se
# queda con la primera vez que ve cada nota, es decir, su versión más nueva.
notas <- notas_crudas %>%
  arrange(desc(archivo)) %>%
  distinct(medio, id, .keep_all = TRUE)

# ---- Limpiar texto ----
# Se limpian las tres partes con la misma función y se juntan en "texto".
# texto_min es la versión para buscar con regex: en minúsculas y sin acentos,
# así "Fosa", "FOSA" y "fosa" se encuentran igual, y "exhumación" = "exhumacion".
# coalesce(x, ""): los posts de X traen extracto y contenido vacíos; sin esto
# paste() escribiría "NA". (Las notas de WordPress no tienen vacíos.)
notas <- notas %>%
  mutate(
    titulo    = limpiar_html(coalesce(titulo, "")),
    extracto  = limpiar_html(coalesce(extracto_html, "")),
    contenido = limpiar_html(coalesce(contenido_html, "")),
    texto     = str_squish(paste(titulo, extracto, contenido)),
    texto_min = str_to_lower(texto) %>% str_replace_all(fixed(acentos))
  )

# ---- Filtro de relevancia ----
# Se unen los términos con "|", que en regex significa "o":
# "fosas?\\b|restos humanos|osamenta|crematorio|exterminio".
# Como ya se quitaron los titulares de otras notas, una nota solo pasa si el
# término aparece en su propio texto.
patron_relevancia <- paste(terminos_relevancia, collapse = "|")
patron_solo_x     <- paste(terminos_solo_x, collapse = "|")

notas <- notas %>%
  mutate(relevante = str_detect(texto_min, patron_relevancia) |
           (fuente == "x" & str_detect(texto_min, patron_solo_x)))

# Se guarda cuántas se descartan por medio, para la revisión del final
descartadas <- notas %>%
  filter(!relevante) %>%
  count(medio, name = "descartadas")

# Notas que sí hablan de fosas o restos, con las columnas que usa 03.
# Se ordenan por fecha, medio e id para que el archivo salga igual cada vez.
notas_final <- notas %>%
  filter(relevante) %>%
  select(medio, cobertura, id, fecha, link, terminos, titulo, texto, texto_min,
         fuente, tipo_fuente, cuenta, cve_cobertura) %>%
  arrange(fecha, medio, id)

# ---- Guardar ----
write_csv(notas_final, archivo_salida)

# ---- Revisión ----
# Cuántas notas hay en cada etapa
message("Archivos leídos: ", length(archivos))
message("Notas leídas: ", nrow(notas_crudas))
message("Después de quitar duplicados: ", nrow(notas))
message("Notas relevantes guardadas: ", nrow(notas_final), " en ", archivo_salida)

# Notas descartadas por no hablar de fosas o restos, por medio
print(descartadas)

# Notas guardadas por medio y año
print(table(medio = notas_final$medio, anio = format(notas_final$fecha, "%Y")))

# Notas por fuente y tipo de fuente
print(table(fuente = notas_final$fuente, tipo = notas_final$tipo_fuente))

# NA por columna (deben ser 0, salvo cuenta y cve_cobertura, que solo traen
# los posts de X; cve_cobertura también va vacía en las cuentas nacionales)
print(colSums(is.na(notas_final)))

# Controles de limpieza. Deben salir en 0 o casi: pueden quedar unas pocas
# "etiquetas" que en realidad son texto que el medio escribió entre < >.
message("Notas con algo como etiqueta HTML: ",
        sum(str_detect(notas_final$texto, "<[a-zA-Z/][^>]*>")))
message("Notas con entidades HTML sin traducir: ",
        sum(str_detect(notas_final$texto, "&#?[a-zA-Z0-9]+;")))
message("Notas con 'lee también' sobrante: ",
        sum(str_detect(notas_final$texto_min, "le(e|er) tambien")))

# Muestra de 5 notas. set.seed() hace que salgan las mismas 5 cada vez.
# No se muestran título, texto ni liga porque pueden traer nombres de víctimas.
# n_palabras cuenta los pedazos sin espacios (\\S+ = uno o más no-espacios).
set.seed(2026)
notas_final %>%
  slice_sample(n = 5) %>%
  transmute(medio, fecha, id, terminos, n_palabras = str_count(texto, "\\S+")) %>%
  print()
