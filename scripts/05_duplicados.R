# 05_duplicados.R
# Junta las notas que hablan del mismo hallazgo en una sola fila.
#
# Entrada: data/processed/notas_clasificadas.csv  (salida de 04)
# Salida:  data/processed/hallazgos.csv           (una fila por hallazgo)
#
# Solo entran las notas que cuentan un hallazgo (menciona_hallazgo) y tienen
# estado. Regla: mismo cve_ent + municipio (clave) y fechas a 3 días o menos =
# mismo hallazgo. Las notas se ordenan por fecha y se encadenan: si un sitio
# sale en la prensa cada 2 o 3 días durante semanas, queda en una sola fila con
# la cifra más reciente. Las notas sin municipio se juntan por estado, pero sin
# encadenar: una nota entra al grupo solo si está a 3 días o menos de la
# primera nota del grupo.
# Después, dos hallazgos del mismo municipio, a 30 días o menos y con las
# mismas fosas y los mismos cuerpos (mayores que cero) se juntan en uno: son
# el mismo sitio contado dos veces (el crematorio de Ciudad Juárez salía tres
# veces con 386 cuerpos).
#
# Para revisar a mano: outputs/revision_duplicados.csv trae los 15 hallazgos
# con más notas y los pares con cifras repetidas (sin ligas; las ligas de
# cada hallazgo están en data/processed/hallazgos.csv, que no se publica).
#
# num_cuerpos NO es confiable: muchas notas dan cifras acumuladas de varios
# días o de toda una zona (un registro de Iztapalapa decía 2,700 cuerpos).
# Se queda aquí solo como referencia; 06 no la pasa a data/final y nada de lo
# que se publica la usa.
#
# Se guardan n_medios y las ligas de todas las notas del hallazgo (la
# Plataforma Ciudadana de Fosas exige al menos dos medios; aquí se puede
# aplicar la misma regla con n_medios >= 2).
#
# La base de reportajes (data/raw) no se modifica: 06_brecha.R la une con
# estos hallazgos y quita los que ya estaban en ella.
#
# Posts de X (01d): entran a la misma regla de 3 días. Cada hallazgo lleva
#   verificacion = "confirmado"   si junta posts de X y notas de los siete medios
#                  "solo_x"       si solo viene de X (sin confirmar por un medio)
#                  "solo_medios"  si solo viene de los siete medios
#   tipo_fuente  = los tipos de fuente que lo reportaron ("medio",
#                  "institucional", "ambito"), para filtrar en el reporte.
#   n_medios cuenta solo los siete medios; n_cuentas_x, las cuentas de X.
#
# Límite: no distingue dos sitios distintos en el mismo municipio y la misma
# semana (no hay coordenadas ni nombre de predio, a propósito).
#
# Estado: LISTO.

library(readr)
library(dplyr)
library(here)

# ---- Parámetros ----
archivo_entrada <- here("data", "processed", "notas_clasificadas.csv")
archivo_salida  <- here("data", "processed", "hallazgos.csv")
dias_maximos    <- 3    # notas a 3 días o menos = mismo hallazgo
# Cifras repetidas: mismo municipio, 30 días o menos, mismas fosas y cuerpos
dias_cifra_repetida       <- 30
# Solo se juntan cifras de 3 cuerpos o más: con 1 o 2 cuerpos la cifra se
# repite muy seguido en ciudades grandes (Tijuana, Culiacán, Morelia) y casi
# siempre son hallazgos distintos. Con 1 cuerpo se habrían juntado 16 así.
# Todos los candidatos, se junten o no, quedan en revision_duplicados.csv.
cuerpos_minimos_repetidos <- 3
salida_revision <- here("outputs", "revision_duplicados.csv")
# A qué hallazgo quedó cada nota (sin texto); lo usa 07b para la plantilla.
salida_nota_hallazgo <- here("data", "processed", "nota_hallazgo.csv")

# Cifras que leyó Claude (modelo D, 04b).
# Con TRUE, en las notas que Claude leyó:
#   - se quitan las que, según Claude, no reportan un hallazgo concreto
#     (cuenta_hallazgo_d = FALSE: opinión, aniversarios, cifras generales);
#   - la fecha del hallazgo es la que leyó Claude, si la dio y es creíble
#     (desde fecha_minima y no después de la publicación);
#   - fosas y cuerpos son los que leyó Claude: la regex de 03 sobreestimaba.
# Las notas que Claude no leyó se quedan como estaban.
usar_cifras_claude <- TRUE
fecha_minima       <- as.Date("2023-01-01")

# ---- Funciones ----
# Recibe: un vector de categorías (por ejemplo quien_encontro de varias notas)
#         y la categoría que no cuenta ("no_especificado" u "otro").
# Regresa: la más frecuente sin contar la ignorada; si solo hay esa, la
#          ignorada. Empate: la primera en orden alfabético (así lo hace table()).
mas_frecuente <- function(x, ignorar) {
  x <- x[x != ignorar]
  if (length(x) == 0) return(ignorar)
  conteo <- table(x)
  names(conteo)[which.max(conteo)]
}

# Recibe: un vector de números ya ordenado por fecha (puede traer NA).
# Regresa: el último que no es NA: la cifra acumulada más reciente. NA si no hay.
# Recibe: fechas ya ordenadas de un mismo lugar y la ventana en días.
# Regresa: el número de grupo de cada fecha. A diferencia de la cadena, el
#          grupo se mide desde su PRIMERA fecha: si una fecha queda a más de
#          `dias` de la primera, empieza un grupo nuevo. Así no se encadenan
#          semanas de notas sin municipio en un solo hallazgo.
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

ultimo_valor <- function(x) {
  x <- x[!is.na(x)]
  if (length(x) == 0) return(NA_integer_)
  x[length(x)]
}

# Recibe: las cifras de fosas de las notas de un hallazgo, si es fosa
#         clandestina (TRUE/FALSE) y la función que se aplica (min o max).
# Regresa: la cifra con la regla de la Plataforma Ciudadana de Fosas: la
#          menor (bajo) o la mayor (alto) que reportaron las notas; si ninguna
#          da cifra, 1 si es fosa clandestina y 0 si no (restos en superficie).
cifra_fosas <- function(x, es_fosa, funcion) {
  x <- x[!is.na(x)]
  if (length(x) == 0) return(if (es_fosa) 1L else 0L)
  as.integer(funcion(x))
}

# ---- Leer ----
notas <- read_csv(archivo_entrada,
                  col_types = cols(.default = col_character(), fecha = col_date(),
                                   fecha_hallazgo = col_date(),
                                   num_fosas = col_integer(), num_cuerpos = col_integer(),
                                   menciona_hallazgo = col_logical()))

# ---- Cifras de Claude ----
# as.Date(format = ...) deja NA lo que no tenga forma AAAA-MM-DD.
# coalesce(cuenta_hallazgo_d != "FALSE", TRUE): si Claude no leyó la nota
# (NA), la nota se queda.
n_antes <- sum(notas$menciona_hallazgo)
if (usar_cifras_claude && "quien_d" %in% names(notas)) {
  fecha_d <- as.Date(notas$fecha_hallazgo_d, format = "%Y-%m-%d")
  creible <- !is.na(fecha_d) & fecha_d >= fecha_minima & fecha_d <= notas$fecha
  leida   <- !is.na(notas$quien_d)
  notas <- notas %>%
    mutate(menciona_hallazgo = menciona_hallazgo & coalesce(cuenta_hallazgo_d != "FALSE", TRUE),
           fecha_hallazgo    = if_else(creible, fecha_d, fecha_hallazgo),
           fecha_tipo        = if_else(creible, "hallazgo", fecha_tipo),
           num_fosas         = if_else(leida, as.integer(num_fosas_d), num_fosas),
           num_cuerpos       = if_else(leida, as.integer(num_cuerpos_d), num_cuerpos))
  message("Cifras de Claude: notas que cuentan un hallazgo ", n_antes, " -> ",
          sum(notas$menciona_hallazgo), " | fechas tomadas de Claude: ", sum(creible))
}

# Solo notas que cuentan un hallazgo y tienen estado. Las notas sin municipio
# llevan una clave de grupo "<estado>-sin-municipio" para juntarse por estado.
notas <- notas %>%
  filter(menciona_hallazgo, !is.na(cve_ent)) %>%
  mutate(clave_lugar = if_else(is.na(cve_mun), paste0(cve_ent, "-sin-municipio"), cve_mun))

# ---- Agrupar notas del mismo hallazgo ----
# Con municipio (cadena): dentro de cada lugar, ordenadas por fecha, lag()
# trae la fecha de la nota anterior; si pasaron más de 3 días (o es la
# primera), empieza un hallazgo nuevo. cumsum() va numerando: 1, 1, 2, 2, 3...
# Sin municipio (ventana fija): ventana_fija() mide desde la primera nota del
# grupo, para no juntar semanas de notas de todo un estado.
notas <- notas %>%
  arrange(clave_lugar, fecha_hallazgo, fecha, medio, id) %>%
  group_by(clave_lugar) %>%
  mutate(dias_desde_anterior = as.numeric(fecha_hallazgo - lag(fecha_hallazgo)),
         empieza_nuevo       = is.na(dias_desde_anterior) | dias_desde_anterior > dias_maximos,
         numero              = if (is.na(first(cve_mun))) ventana_fija(fecha_hallazgo, dias_maximos)
                               else cumsum(empieza_nuevo)) %>%
  ungroup()

# ---- Juntar cifras repetidas ----
# Primero, un resumen chico de cada grupo: municipio, primera fecha y la
# última cifra de fosas y de cuerpos que dieron sus notas.
previos <- notas %>%
  group_by(clave_lugar, numero) %>%
  summarise(cve_mun = first(cve_mun), estado = first(estado), municipio = first(municipio),
            fecha = min(fecha_hallazgo), num_fosas = ultimo_valor(num_fosas),
            num_cuerpos = ultimo_valor(num_cuerpos), n_notas = n(), .groups = "drop")

# Candidatos: mismo municipio, mismas fosas (las dos vacías también cuentan
# como iguales) y mismos cuerpos, mayores que cero. Ordenados por fecha, si un
# hallazgo está a 30 días o menos del anterior con la misma cifra, se le une;
# first(numero) le da el número del primero de su bloque.
candidatos <- previos %>%
  filter(!is.na(cve_mun), coalesce(num_cuerpos, 0L) > 0) %>%
  arrange(cve_mun, num_fosas, num_cuerpos, fecha) %>%
  group_by(cve_mun, num_fosas, num_cuerpos) %>%
  mutate(dias_desde_anterior = as.numeric(fecha - lag(fecha)),
         bloque = cumsum(is.na(dias_desde_anterior) | dias_desde_anterior > dias_cifra_repetida)) %>%
  group_by(cve_mun, num_fosas, num_cuerpos, bloque) %>%
  filter(n() > 1) %>%
  mutate(numero_final = first(numero),
         se_juntan = num_cuerpos >= cuerpos_minimos_repetidos) %>%
  ungroup()
uniones <- candidatos %>% filter(se_juntan) %>% select(clave_lugar, numero, numero_final)

notas_antes_de_unir <- notas
notas <- notas %>%
  left_join(uniones, by = c("clave_lugar", "numero")) %>%
  mutate(numero_original = numero, numero = coalesce(numero_final, numero)) %>%
  select(-numero_final)
message("Cifras repetidas: ", nrow(candidatos), " hallazgos candidatos | se juntan ",
        sum(uniones$numero != uniones$numero_final), " en otro (cuerpos >= ",
        cuerpos_minimos_repetidos, ")")

# ---- Una fila por hallazgo ----
# Fecha: la primera. Cifras: la más reciente que se reportó. Quién encontró y
# respuesta de la autoridad: lo que dice la mayoría de las notas que sí lo dicen.
hallazgos <- notas %>%
  group_by(clave_lugar, numero) %>%
  summarise(
    cve_ent             = first(cve_ent),
    estado              = first(estado),
    cve_mun             = first(cve_mun),
    municipio           = first(municipio),
    fecha_hallazgo      = min(fecha_hallazgo),
    fecha_tipo          = if_else(any(fecha_tipo == "hallazgo"), "hallazgo", "publicacion"),
    fecha_publicacion   = min(fecha),
    tipo_sitio          = mas_frecuente(tipo_sitio, "otro"),
    # Fosas con la regla de la Plataforma, para comparar en la misma unidad.
    # Van ANTES de num_fosas: dentro de summarise(), una columna ya resumida
    # tapa a la original, y aquí se necesitan las cifras de todas las notas.
    # tipo_sitio ya es el resumido (una sola categoría por hallazgo).
    fosas_bajo          = cifra_fosas(num_fosas, tipo_sitio == "fosa_clandestina", min),
    fosas_alto          = cifra_fosas(num_fosas, tipo_sitio == "fosa_clandestina", max),
    num_fosas           = ultimo_valor(num_fosas),
    num_cuerpos         = ultimo_valor(num_cuerpos),
    quien_encontro      = mas_frecuente(quien_encontro, "no_especificado"),
    respuesta_autoridad = mas_frecuente(respuesta_autoridad, "no_especificado"),
    n_notas             = n(),
    n_medios            = n_distinct(medio[fuente != "x"]),
    n_cuentas_x         = n_distinct(medio[fuente == "x"]),
    verificacion        = case_when(all(fuente == "x") ~ "solo_x",
                                    any(fuente == "x") ~ "confirmado",
                                    TRUE               ~ "solo_medios"),
    tipo_fuente         = paste(sort(unique(tipo_fuente)), collapse = "; "),
    medios              = paste(unique(medio), collapse = "; "),
    urls                = paste(unique(link), collapse = " | "),
    .groups = "drop"
  ) %>%
  arrange(fecha_hallazgo, cve_ent, clave_lugar) %>%
  mutate(id_hallazgo = sprintf("N%04d", row_number()),   # N0001, N0002...
         anio        = as.integer(format(fecha_hallazgo, "%Y")),
         mes         = as.integer(format(fecha_hallazgo, "%m")))
# Clave de grupo de cada hallazgo, para la revisión de duplicados.
hallazgos_claves <- hallazgos %>% select(clave_lugar, numero, id_hallazgo)
hallazgos <- hallazgos %>%
  select(id_hallazgo, fecha_hallazgo, anio, mes, fecha_tipo, fecha_publicacion,
         cve_ent, estado, cve_mun, municipio, tipo_sitio, num_fosas, num_cuerpos,
         fosas_bajo, fosas_alto,
         quien_encontro, respuesta_autoridad, n_notas, n_medios, n_cuentas_x,
         verificacion, tipo_fuente, medios, urls)

# ---- Validaciones ----
# Si algo de esto falla, el script se detiene antes de guardar. Aquí todavía
# puede haber hallazgos de 2023 (fecha_minima); 06 deja solo desde 2024.
stopifnot(
  "Hay un id_hallazgo repetido" = !anyDuplicated(hallazgos$id_hallazgo),
  "Hay un hallazgo antes de la fecha mínima" = all(hallazgos$fecha_hallazgo >= fecha_minima),
  "La salida trae columnas de texto o nombres" =
    !any(c("texto", "texto_min", "titulo", "nombre") %in% names(hallazgos))
)

# ---- Guardar ----
write_csv(hallazgos, archivo_salida)

# ---- Para revisar a mano ----
# Los 15 hallazgos con más notas y los candidatos de cifras repetidas, con el
# id final de cada uno (sin ligas). id_final sale de unir cada grupo previo
# con el hallazgo al que terminó perteneciendo.
id_de_grupo <- notas %>%
  distinct(clave_lugar, numero_original, numero) %>%
  left_join(hallazgos_claves, by = c("clave_lugar", "numero"))
revision_dup <- bind_rows(
  hallazgos %>%
    slice_max(n_notas, n = 15, with_ties = FALSE) %>%
    transmute(motivo = "15 con más notas", id_hallazgo, estado, municipio,
              fecha = fecha_hallazgo, n_notas, n_medios, num_fosas, num_cuerpos, se_juntan = NA),
  candidatos %>%
    left_join(id_de_grupo, by = c("clave_lugar", "numero" = "numero_original")) %>%
    transmute(motivo = "cifras repetidas a 30 días o menos", id_hallazgo, estado, municipio,
              fecha, n_notas, n_medios = NA_integer_, num_fosas, num_cuerpos, se_juntan)
)
write_csv(revision_dup, salida_revision)

# A qué hallazgo quedó cada nota (medio, id y fuente; sin texto ni liga)
notas %>%
  left_join(hallazgos_claves, by = c("clave_lugar", "numero")) %>%
  select(medio, id, fuente, id_hallazgo) %>%
  write_csv(salida_nota_hallazgo)

# ---- Revisión ----
message("Notas que cuentan un hallazgo: ", nrow(notas))
message("Hallazgos (después de juntar): ", nrow(hallazgos))
message("Hallazgos con 2 o más medios (regla de la Plataforma): ", sum(hallazgos$n_medios >= 2))
message("Hallazgos sin municipio: ", sum(is.na(hallazgos$cve_mun)))

# Verificación con X: confirmados (X + medios), solo X y solo medios
print(table(verificacion = hallazgos$verificacion))

# Hallazgos por año y quién los encontró (de las notas; la muestra no es un censo)
print(table(anio = hallazgos$anio, quien = hallazgos$quien_encontro))

# Notas por hallazgo
print(table(notas_por_hallazgo = pmin(hallazgos$n_notas, 5)))   # 5 = "5 o más"

# NA por columna (cve_mun, municipio, num_fosas y num_cuerpos pueden ir vacíos)
print(colSums(is.na(hallazgos)))

# Muestra de 5 hallazgos (sin ligas)
set.seed(2026)
hallazgos %>%
  slice_sample(n = 5) %>%
  select(id_hallazgo, fecha_hallazgo, estado, municipio, tipo_sitio, num_fosas,
         num_cuerpos, quien_encontro, n_medios) %>%
  print()
