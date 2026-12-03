# Reto fosas: quién las encuentra y qué hace la autoridad

Reto de Ciencia de Datos 2 con Global Fund for Women.

📊 **Ver el reporte:** https://thegr8danae.github.io/quien-encuentra-las-fosas-en-mexico/

Pregunta: ¿cuántos hallazgos de fosas y restos humanos se reportaron en México de 2024 a la fecha, dónde se concentran, qué proporción hicieron los colectivos de familias buscadoras y cómo respondieron las autoridades?

La idea es un mapa como el de la Plataforma Ciudadana de Fosas o el de A dónde van los desaparecidos, pero con cuatro cosas que esos mapas no tienen:

1. Quién encuentra las fosas (% colectivos y % autoridad).
2. Qué hace la autoridad después.
3. La brecha con las cifras oficiales, separando "cero" de "no respondió".
4. Datos recientes que se actualizan cada mes.

## Estructura

```
reto-fosas/
├── reto-fosas.Rproj
├── README.md
├── explicacion_general.md    qué hace cada archivo, paso por paso
├── .Renviron                 llaves de API (no viene con el proyecto; se crea con usethis::edit_r_environ("project"))
├── data/
│   ├── raw/
│   │   ├── reportajes/       base verificada de hallazgos 2024-2026 y sus anexos
│   │   ├── correcciones_lemas.csv  errores de udpipe que corrige 08 (lo único de raw que se sube)
│   │   ├── pcdf/             base de la Plataforma Ciudadana de Fosas (la baja 01a)
│   │   ├── notas/            notas de WordPress (01b) y posts de X (01d), un archivo por corrida
│   │   ├── x/                lista cerrada de cuentas de X y bitácora de descargas
│   │   ├── inegi/            datos de INEGI (crisis forense, catálogo y contornos de municipios, 01c)
│   │   ├── etiquetas/        plantilla de etiquetado manual que llena el equipo (07b; no se sube)
│   │   └── udpipe/           modelo de udpipe para lematizar en español (lo baja 08; no se sube)
│   ├── processed/            tablas intermedias
│   └── final/                panel entidad × mes y hallazgos para el mapa
├── scripts/
│   ├── 00_actualizar_mes.R   corre 01b, 01e, 01d, 01f, 02 a 06 y el reporte cada mes
│   ├── 01a_descarga_pcdf.R   baja la base de la Plataforma
│   ├── 01b_descarga_notas.R  baja las notas de los siete medios (API de WordPress)
│   ├── 01c_descarga_inegi.R  catálogo de municipios y contornos de municipios y estados
│   ├── 01d_descarga_x.R      posts de X con twitterapi.io
│   ├── 01e_borrados_x.R      quita cada mes los posts de X que sus autores borraron
│   ├── 01f_privacidad_x.R    segunda revisión de privacidad de los posts de X
│   ├── 02_limpieza.R         limpia el HTML y se queda con las notas que hablan de fosas
│   ├── 03_extraccion.R       saca con regex estado, municipio, fecha, cifras y tipo de sitio
│   ├── 04b_modelo_claude.R   modelos D (Claude Sonnet 5.5) y E (Claude Opus 5.5); va antes de 04
│   ├── 04_clasificacion.R    modelos A (regex), B (LLM local) y C (regresión logística)
│   ├── 04c_ml_clasico.R      árbol, random forest, XGBoost, glmnet y stacking (sesión 20)
│   ├── 05_duplicados.R       junta las notas del mismo hallazgo y cuenta fosas
│   ├── 05b_triage_x.R        revisa las pistas que solo vienen de X
│   ├── 05c_ligas_claude.R    revisa si las ligas traen nombres antes de publicarlas
│   ├── 06_brecha.R           suma la base de reportajes y arma el panel y el mapa
│   ├── 07_validacion.R       compara los modelos contra las etiquetas hechas a mano y revisa los criterios
│   ├── 07b_plantilla_etiquetado.R  100 notas al azar para etiquetar
│   ├── 07c_propuesta_etiquetas.R   propuesta de etiqueta del modelo E para esas notas (la revisa el equipo)
│   ├── 08_analisis_texto.R   lematización, frecuencias, TF-IDF y tópicos LDA
│   ├── 08b_numero_topicos.R  métricas y estabilidad para el número de tópicos (no es mensual)
│   └── 09_figuras_presentacion.R portada y mapa de calor de la presentación (outputs/figuras/ppt_*.png)
├── reporte/
│   ├── reporte.qmd           el reporte con el mapa de calor (sale reporte.html)
│   ├── estilos.scss          colores y cajas del reporte
│   └── guion_presentacion.md lo que decimos en cada diapositiva de la presentación
└── outputs/
    └── figuras/
```

## Datos incluidos

| Archivo | Qué es | Periodo | Fuente |
|---|---|---|---|
| data/raw/reportajes/Base_fosas_Mexico_2024-2026.xlsx | Libro completo con todas las hojas, fórmulas y verificación | 2024-2026 | Varias (ver fuentes.csv) |
| data/raw/reportajes/hallazgos_reportajes_2024_2026.csv | 262 hallazgos, uno por fila, con quién encontró, respuesta de la autoridad, liga y cita | ene 2024 a nov 2026 | Reportajes de medios serios |
| data/raw/reportajes/cifras_estatales.csv | 210 cifras por estado (oficiales, de colectivos y de sociedad civil) | 2006-2026 | Ver columna url |
| data/raw/reportajes/fuentes.csv | Catálogo de fuentes: qué miden, acceso y limitaciones | - | - |
| data/raw/reportajes/contexto_opacidad.csv | Hechos documentados sobre la falta de registros oficiales | 2023-2026 | Ver columna url |
| data/raw/reportajes/diccionario.csv | Definición de variables y categorías | - | - |
| data/processed/pcdf_estatal_2024_2025.csv | Fosas y cuerpos por estado según fiscalías, FGR y prensa, con brecha | 2024-2025 | Plataforma Ciudadana de Fosas |
| data/raw/inegi/inegi_cnpje2025_forense_2024.csv | Cuerpos no identificados en servicios forenses por estado | 2024 | INEGI, CNPJE 2025 |

El catálogo de municipios del INEGI (con su centroide), el contorno de los municipios y el de los estados los baja `01c_descarga_inegi.R` a data/raw/inegi/.

En GitHub, de `data/raw/` solo está `correcciones_lemas.csv` (ver `.gitignore`): los demás archivos de esta tabla vienen en la carpeta del proyecto que entregamos.

## Cómo correrlo

1. Abrir `reto-fosas.Rproj` en RStudio. Las rutas usan `here()`.
   - `renv.lock` guarda la versión de cada paquete con la que corrió el proyecto (208 paquetes, R 4.6.1). En otra computadora, `renv::restore()` instala esas mismas versiones. El proyecto no activa renv solo: lo registramos con `renv::snapshot(type = "implicit")` para no reinstalar nada aquí.
2. Instalar los paquetes:
   - `install.packages(c("httr", "jsonlite", "dplyr", "readr", "tidyr", "stringr", "here", "sf", "ggplot2", "leaflet", "classInt", "plotly", "DT", "ellmer", "quarto"))`. DT hace las tablas del reporte que se ordenan con un clic.
   - Para el NLP (04, 04c y 08): `install.packages(c("tidyverse", "tidymodels", "textrecipes", "themis", "glmnet", "stopwords", "SnowballC", "tm", "tidytext", "topicmodels", "udpipe", "ranger", "xgboost", "stacks"))`. Para 08b hace falta ldatuning, que ya no está en CRAN para R 4.6: `install.packages("Rmpfr")` y después `install.packages("https://cran.r-project.org/src/contrib/Archive/ldatuning/ldatuning_1.0.2.tar.gz", repos = NULL, type = "source")`.
3. Descargas (una vez): `01a_descarga_pcdf.R`, `01b_descarga_notas.R` y `01c_descarga_inegi.R`.
4. Correr `02` a `08` en orden (`04b` antes de `04`; `04c` y `07b` después de `04`; `07c` después de `07b`) y renderizar `reporte/reporte.qmd`. La primera vez, 08 tarda unos 25 minutos en lematizar; después usa lo que ya guardó.
5. Cada mes, correr `00_actualizar_mes.R`. Para rehacer las imágenes de la presentación con los datos nuevos, correr también `09_figuras_presentacion.R`.
6. Opcional: el modelo B de `04` usa un LLM local con [Ollama](https://ollama.com) (`ollama pull gemma3:4b`, unos 3 GB). Sin Ollama, 04 se salta el modelo B.
7. Opcional, X: ver la sección siguiente. Sin la llave, 00 se salta 01d y 01e y lo demás funciona igual.
8. Opcional, Claude (modelo D y revisiones): ver la sección de Claude Sonnet 5.5. Sin la llave, 00 se salta 01f, 04b, 05b y 05c, y 04 usa el modelo A.

## Fuente X (twitterapi.io)

El profesor nos pidió agregar redes sociales, así que el proyecto también lee posts de X.

- Usamos [twitterapi.io](https://twitterapi.io), un proveedor externo. No es la API oficial de X. Se paga por resultado: unos USD 0.15 por cada 1,000 posts, con un mínimo de USD 0.00015 por llamada.
- La llave va en el `.Renviron` del proyecto como `TWITTERAPI_IO_KEY` (`usethis::edit_r_environ("project")`). Los scripts la leen con `Sys.getenv()` y la mandan en el encabezado `X-API-Key`. Nunca va en el código.
- Solo leemos una lista cerrada de cuentas: `data/raw/x/cuentas_x.csv`, con las columnas `cuenta`, `nombre`, `tipo` (medio, institucional o ambito), estado de cobertura y prioridad. No hay búsquedas abiertas ni cuentas de colectivos o de familias. Las fiscalías tienen prioridad baja porque solo sirven para verificar.
- Privacidad:
  - no guardamos fotos, ligas ni @menciones;
  - las fichas de búsqueda se descartan;
  - los nombres de personas se cambian por "[nombre]";
  - cada mes, `01e_borrados_x.R` quita los posts que sus autores borraron, y `01f_privacidad_x.R` tapa los nombres que se le escaparon a 01d y quita fichas. Son las dos excepciones a la regla de no sobrescribir `data/raw`.
- Un hallazgo de X que también reportó uno de los siete medios queda como `confirmado`. Uno que solo viene de X queda como `solo_x`: no se mezcla con los 262 verificados ni entra a las cifras principales.
- Para correrlo a mano:
  - piloto: definir `FECHA_INICIO`, `FECHA_FIN`, `X_CUENTAS` y `X_MAX_POSTS` como variables de entorno y después `source("scripts/01d_descarga_x.R")`;
  - para reproducir los resultados sin X: `Sys.setenv(INCLUIR_X = "FALSE")` antes de correr 02 a 06.

## Claude Sonnet 5.5 (API de Anthropic)

Usamos Claude Sonnet 5.5 (`claude-sonnet-5-5`, modelo D) y, para compararlo, Claude Opus 5.5 (`claude-opus-5-5`, modelo E) con `ellmer`, que vimos en clase: `chat_anthropic()` y, para mandar muchos textos, `batch_chat_structured()` (la Batch API, que cuesta la mitad).

- La llave va en el `.Renviron` del proyecto como `ANTHROPIC_API_KEY`; ellmer la lee sola. Nunca va en el código.
- Lo usamos en cinco scripts:
  - `04b_modelo_claude.R` (modelos D y E) lee cada nota o post y contesta en JSON quién encontró el sitio, qué hizo la autoridad, si reporta un hallazgo concreto, cuántas fosas y cuerpos, si la cifra es acumulada y la fecha. D es la columna final: en la prueba gana con claridad en la respuesta de la autoridad (McNemar p = 0.012); en quién encontró la ventaja va en la misma dirección pero no es significativa con una prueba tan pequeña (p = 0.089). E (Opus) lee los mismos textos con las mismas instrucciones (`CLAUDE_MODELO=E`) y se compara con D en 07.
  - `05b_triage_x.R` revisa las pistas que solo vienen de X (hallazgo nuevo, seguimiento, ficha, etc.).
  - `05c_ligas_claude.R` revisa si las ligas de las notas traen el nombre de una víctima antes de publicarlas.
  - `01f_privacidad_x.R` hace una segunda revisión de privacidad de los posts de X.
  - `07c_propuesta_etiquetas.R` usa E para proponer la etiqueta de las 100 notas de 07b; el equipo la revisa y 07 solo cuenta las filas revisadas. Costó USD 1.39.
- Privacidad: mandamos el texto de notas y posts, que ya son públicos. De las respuestas solo guardamos categorías, números y fechas, nunca nombres ni texto.
- Gasto: cada corrida anota tokens y USD en `data/processed/bitacora_claude.csv`. 04b no manda nada si la corrida haría que ese modelo pase de su tope (`CLAUDE_TOPE_USD`, USD 30 por omisión, el tope que pidió el profesor para Opus). La primera corrida completa (piloto, prueba, unas 4,000 notas y posts, 1,400 pistas, 860 ligas y 4,500 posts) costó menos de USD 10. Cada mes solo se manda lo nuevo.
- Para correrlo a mano: `Sys.setenv(CLAUDE_MODO = "piloto")` (20 textos), `"prueba"` (los textos con etiqueta hecha a mano) o `"todo"`; `TRIAGE_MODO = "piloto"` o `"todo"`. Si un lote se corta (por ejemplo, sin internet), se vuelve a correr el script y recoge los resultados sin pagar otra vez.

## Verificación de la base de reportajes

- Un segundo revisor comparó 50 filas contra sus fuentes: 43 estaban bien, 7 se corrigieron y ninguna estaba mal.
- Correlación de Spearman por estado contra la prensa de la Plataforma: 0.81; contra fiscalías: 0.68.
- La base cubre cerca del 31% (2024) y el 41% (2025) de las fosas que registró la prensa según la Plataforma. Es una muestra de los casos mejor documentados, no un censo.
- 17 filas tienen alerta_calidad (hallazgo disputado, fuente débil o posible traslape).

## Reglas del equipo

- Nada de datos personales de víctimas: ni nombres, ni fichas de búsqueda, ni coordenadas exactas. Tampoco ligas cuya dirección traiga el nombre de una víctima.
- Solo publicamos cifras agregadas y ligas a las notas, nunca el texto completo.
- Respetamos los términos de uso de cada medio. No usamos el RSS de Google Noticias.
- X solo por twitterapi.io y solo de la lista cerrada de cuentas. Nunca cuentas de colectivos ni de familias.
- Un cero de fiscalía no es cero fosas: puede ser que no respondió.
