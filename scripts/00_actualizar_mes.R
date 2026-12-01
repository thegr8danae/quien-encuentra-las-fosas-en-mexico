# 00_actualizar_mes.R
# Corre el flujo completo para el mes nuevo. Se ejecuta una vez al mes.
#
# Pasos:
#   1. Calcula las fechas: desde el primer día del mes ANTERIOR hasta hoy. Así
#      se recogen también las notas publicadas tarde; las repetidas se quitan
#      en 02. Las fechas se mandan a 01b con variables de entorno.
#   2. Corre 01b, 01e, 01d, 01f, 02, 03, 04b, 04, 05, 05b, 05c y 06 en orden.
#      Cada uno en un ambiente nuevo: no ve los objetos de los demás, igual
#      que si se abriera solo en RStudio.
#        01e revisa que los posts de X guardados sigan existiendo y quita los
#            borrados (antes de bajar los nuevos);
#        01d baja los posts de X del mes, con un tope de x_max_posts.
#      Los dos usan twitterapi.io (proveedor externo, no la API oficial de X)
#      y necesitan TWITTERAPI_IO_KEY en .Renviron; sin llave no hacen nada.
#      Claude Sonnet 5.5 (API de Anthropic,
#      ANTHROPIC_API_KEY en .Renviron; sin llave se saltan):
#        01f segunda revisión de privacidad de los posts nuevos de X;
#        04b modelo D: clasifica las notas y posts nuevos (va antes de 04,
#            que lo usa como columna final);
#        05b triage de las pistas que solo vienen de X;
#        05c revisa si las ligas nuevas traen nombres antes de publicarlas.
#      Los cuatro mandan solo lo pendiente, en lote (50% más barato), y
#      anotan su gasto en data/processed/bitacora_claude.csv. Un lote puede
#      tardar de minutos a horas; si se corta, se vuelve a correr 00 y se
#      recogen los resultados sin pagar de nuevo.
#   3. Vuelve a renderizar reporte/reporte.qmd.
#
# 01a (Plataforma) y 01c (INEGI) no se corren cada mes: solo cuando esas
# fuentes publiquen datos nuevos. 07 (validación) tampoco.
#
# Tiempo aproximado: 01b unos 5 minutos; 04 cerca de 1 minuto por cada nota
# nueva que clasifica el LLM (máximo max_notas_llm, ver 04).
#
# Estado: LISTO.

library(here)

# ---- Parámetros ----
# Primer día del mes anterior y hoy, como texto "AAAA-MM-DD".
# format(hoy, "%Y-%m-01") = primer día de este mes; menos 1 día = último día
# del mes anterior; y de ahí otra vez el primer día de ese mes.
hoy                 <- Sys.Date()
primero_de_este_mes <- as.Date(format(hoy, "%Y-%m-01"))
fecha_inicio        <- format(primero_de_este_mes - 1, "%Y-%m-01")
fecha_fin           <- as.character(hoy)

scripts_mes <- c("01b_descarga_notas.R", "01e_borrados_x.R", "01d_descarga_x.R",
                 "01f_privacidad_x.R", "02_limpieza.R", "03_extraccion.R",
                 "04b_modelo_claude.R", "04_clasificacion.R", "05_duplicados.R",
                 "05b_triage_x.R", "05c_ligas_claude.R", "06_brecha.R")
scripts_x      <- c("01d_descarga_x.R", "01e_borrados_x.R")
scripts_claude <- c("01f_privacidad_x.R", "04b_modelo_claude.R", "05b_triage_x.R",
                    "05c_ligas_claude.R")

# Tope de posts de X por mes (USD 0.15 por cada 1,000). Un mes normal trae
# unos 150 posts de las cuentas de la lista.
x_max_posts <- 1000

renderizar_reporte <- TRUE

# ---- Fechas para 01b y 01d ----
# 01b y 01d leen FECHA_INICIO y FECHA_FIN con Sys.getenv(); si no existen,
# usan sus propias fechas. Así no hay que editarlos cada mes.
Sys.setenv(FECHA_INICIO = fecha_inicio, FECHA_FIN = fecha_fin,
           X_MAX_POSTS = x_max_posts)
# 04b y 05b en modo "todo": mandan en lote todo lo pendiente.
Sys.setenv(CLAUDE_MODO = "todo", TRIAGE_MODO = "todo")
message("Mes a actualizar: del ", fecha_inicio, " al ", fecha_fin)

# ---- Correr los scripts ----
# source() corre cada script; local = new.env() le da un espacio limpio.
for (s in scripts_mes) {
  message("\n==== ", s, " ====")
  # Sin llave de twitterapi.io se saltan los scripts de X, y sin la de
  # Anthropic los de Claude (el resto sigue igual; 04 usa A donde no hay D).
  if (s %in% scripts_x && Sys.getenv("TWITTERAPI_IO_KEY") == "") {
    message("Sin TWITTERAPI_IO_KEY en .Renviron: se salta ", s)
    next
  }
  if (s %in% scripts_claude && Sys.getenv("ANTHROPIC_API_KEY") == "") {
    message("Sin ANTHROPIC_API_KEY en .Renviron: se salta ", s)
    next
  }
  source(here("scripts", s), encoding = "UTF-8", local = new.env())
}

# Se borran las variables de entorno para que una corrida a mano de 01b
# vuelva a usar sus fechas de siempre.
Sys.unsetenv(c("FECHA_INICIO", "FECHA_FIN", "X_MAX_POSTS", "CLAUDE_MODO", "TRIAGE_MODO"))

# ---- Reporte ----
# quarto_render() convierte reporte.qmd en un HTML. En RStudio Quarto ya viene
# instalado; fuera de RStudio hay que decirle dónde está con QUARTO_PATH.
if (renderizar_reporte) {
  message("\n==== reporte.qmd ====")
  quarto::quarto_render(here("reporte", "reporte.qmd"))
}

# ---- Revisión ----
message("\nListo. Archivos actualizados:")
print(file.info(c(here("data", "final", "panel_mes_entidad.csv"),
                  here("data", "final", "hallazgos_mapa.csv"),
                  here("reporte", "reporte.html")))[, c("size", "mtime")])
